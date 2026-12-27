using Microsoft.EntityFrameworkCore;
using Toybolt.Api.Data;
using Toybolt.Api.Groups;
using Toybolt.Api.Matches;
using Toybolt.Api.Realtime;
using Toybolt.Domain;

namespace Toybolt.Api;

public sealed record SchedulerSettings(TimeSpan BotFill, PresenceSettings Presence, bool Enabled);

/// <summary>Cada segundo: presencia, emparejamiento, carreras vencidas y limpieza.</summary>
public sealed class Scheduler(
    IServiceScopeFactory scopes, Presence presence, Limits limits, Hub hub, Launcher launcher,
    SchedulerSettings settings, TimeProvider clock, ILogger<Scheduler> logger) : BackgroundService
{
    private static readonly TimeSpan MaximumRace = TimeSpan.FromMinutes(30);
    private static readonly TimeSpan HostCheck = TimeSpan.FromSeconds(30);
    private static readonly TimeSpan Cleanup = TimeSpan.FromHours(1);
    private static readonly TimeSpan ChatRetention = TimeSpan.FromDays(30);

    private readonly SemaphoreSlim _gate = new(1, 1);
    private DateTimeOffset _nextHostCheck = DateTimeOffset.MinValue;
    private DateTimeOffset _nextCleanup = DateTimeOffset.MinValue;

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        if (!settings.Enabled)
            return;
        using var timer = new PeriodicTimer(TimeSpan.FromSeconds(1), clock);
        while (await timer.WaitForNextTickAsync(stoppingToken))
        {
            try
            {
                await TickAsync(stoppingToken);
            }
            catch (Exception e) when (!stoppingToken.IsCancellationRequested)
            {
                logger.LogError(e, "Falló una tarea periódica.");
            }
        }
    }

    public async Task TickAsync(CancellationToken ct)
    {
        await _gate.WaitAsync(ct);
        try
        {
            await StepAsync<GroupService>((_, groups) => PresenceAsync(groups, ct));
            await StepAsync<ToyboltDbContext>((services, db) => MatchmakeAsync(services, db, ct));

            var now = clock.GetUtcNow();
            var askHost = now >= _nextHostCheck;
            if (askHost)
                _nextHostCheck = now + HostCheck;
            await StepAsync<MatchService>((_, matches) => matches.SweepAsync(MaximumRace, askHost, ct));
            await StepAsync<ToyboltDbContext>((services, db) => CleanAsync(services, db, ct));
        }
        finally
        {
            _gate.Release();
        }
    }

    private async Task StepAsync<T>(Func<IServiceProvider, T, Task> step)
        where T : notnull
    {
        await using var scope = scopes.CreateAsyncScope();
        await step(scope.ServiceProvider, scope.ServiceProvider.GetRequiredService<T>());
    }

    private async Task PresenceAsync(GroupService groups, CancellationToken ct)
    {
        await using var scope = scopes.CreateAsyncScope();
        var db = scope.ServiceProvider.GetRequiredService<ToyboltDbContext>();
        var members = await db.PartyMembers.AsNoTracking().ToDictionaryAsync(m => m.PlayerId, m => m.GroupId, ct);
        presence.Watch(members.Keys);

        foreach (var absence in presence.Absent())
        {
            var id = absence.PlayerId;
            if (!absence.Announced)
            {
                presence.MarkAnnounced(id);
                await groups.PresenceChangedAsync(id, ct);
                var friends = await db.Friendships.AsNoTracking()
                    .Where(f => f.Accepted && (f.LowId == id || f.HighId == id))
                    .Select(f => f.LowId == id ? f.HighId : f.LowId)
                    .ToListAsync(ct);
                friends.ForEach(friend => hub.Send(friend, new FriendsMessage()));
            }

            if (!members.TryGetValue(id, out var party))
            {
                presence.Forget(id);
                continue;
            }

            await groups.CancelOfflineAsync(party, ct);
            if (absence.Away >= settings.Presence.Leave)
                await groups.ExpireMemberAsync(id, ct);
        }
    }

    private async Task MatchmakeAsync(IServiceProvider services, ToyboltDbContext db, CancellationToken ct)
    {
        if (launcher.Paused)
            return;
        var parties = await db.Parties.AsNoTracking().Where(p => p.State == PartyState.Searching).ToListAsync(ct);
        if (parties.Count == 0)
            return;
        var ids = parties.ConvertAll(p => p.Id);
        var members = await (
                from member in db.PartyMembers
                join party in db.Parties on member.GroupId equals party.Id
                where ids.Contains(party.Id)
                from rating in db.Ratings
                    .Where(r => r.PlayerId == member.PlayerId && r.Category == party.Category).DefaultIfEmpty()
                select new { member.GroupId, Mu = rating == null ? Rating.DefaultMu : rating.Mu })
            .ToListAsync(ct);
        var byParty = members.ToLookup(m => m.GroupId, m => m.Mu);
        var queue = parties.Where(p => byParty[p.Id].Any()).Select(p => new QueueEntry(
            p.Id, p.Protocol, p.Category, byParty[p.Id].Count(), byParty[p.Id].Average(),
            p.SearchStartedAt ?? p.CreatedAt));

        var races = Matchmaking.Form(queue, clock.GetUtcNow().UtcDateTime, settings.BotFill, PublicRace.Participants);
        var matches = services.GetRequiredService<MatchService>();
        foreach (var race in races)
            await matches.CreatePublicAsync(race, ct);
    }

    private async Task CleanAsync(IServiceProvider services, ToyboltDbContext db, CancellationToken ct)
    {
        var now = clock.GetUtcNow();
        var expired = await db.PartyInvites.Where(i => i.ExpiresAt <= now.UtcDateTime)
            .Select(i => new { i.Id, i.ToId }).ToListAsync(ct);
        if (expired.Count > 0)
        {
            var ids = expired.ConvertAll(i => i.Id);
            await db.PartyInvites.Where(i => ids.Contains(i.Id)).ExecuteDeleteAsync(ct);
            var notifier = services.GetRequiredService<Notifier>();
            foreach (var to in expired.Select(i => i.ToId).OfType<Guid>().Distinct())
                await notifier.InvitesAsync(to, ct);
        }

        if (now < _nextCleanup)
            return;
        _nextCleanup = now + Cleanup;
        var oldest = (now - ChatRetention).UtcDateTime;
        await db.ChatMessages.Where(m => m.SentAt < oldest).ExecuteDeleteAsync(ct);
        limits.Prune();
    }
}
