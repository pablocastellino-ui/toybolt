using System.Buffers.Text;
using System.Security.Cryptography;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Npgsql;
using Toybolt.Api.Data;
using Toybolt.Api.Http;
using Toybolt.Api.Matches;
using Toybolt.Api.Realtime;
using Toybolt.Api.Social;
using Toybolt.Domain;

namespace Toybolt.Api.Groups;

public sealed record JoinRequest(string? Code, Guid? InviteId, string? InviteToken, Guid? GroupId);

public sealed record SettingsRequest(
    string? Privacy, string? Mode, string? Category, string? Track, int? Laps, int? Participants);

/// <summary>
/// Todo cambio de grupo bloquea su fila, incrementa `revision` y avisa después de confirmar.
/// El orden de bloqueos está en <see cref="ToyboltDbContext"/>.
/// </summary>
public sealed class GroupService(
    ToyboltDbContext db, Notifier notifier, MatchService matches, Hub hub, Limits limits, TimeProvider clock)
{
    private static readonly TimeSpan InviteLifetime = TimeSpan.FromMinutes(5);
    private static readonly string[] Privacies = ["invite", "friends", "code"];
    private static readonly string[] Modes = [PublicRace.Mode, "private"];
    private static readonly string[] Categories = ["ground", "air", "space"];
    private static readonly string[] Environments =
    [
        "backyard", "bedroom", "hospital", "school", "playroom", "camping", "park", "sidewalk", "square", "farm",
        "ship",
    ];
    // Cada ambiente tiene tres recorridos: el propio, _2 y _3. La Cocina tiene uno.
    private static readonly string[] Tracks =
    [
        PublicRace.Track, .. Environments.SelectMany(id => new[] { id, $"{id}_2", $"{id}_3" }), "test_track",
    ];

    private sealed record Locked(Party Party, List<PartyMember> Members);

    /// <summary>Lo que hay que hacer tras confirmar cuando se corta una búsqueda o un lanzamiento.</summary>
    private sealed record Stopped(bool WasSearching, Guid? AbortedMatch);

    private DateTime Now => clock.GetUtcNow().UtcDateTime;

    public async Task<GroupDto> CreateAsync(Guid me, int protocol, CancellationToken ct)
    {
        var party = new Party
        {
            Id = Guid.NewGuid(),
            LeaderId = me,
            Code = await NewCodeAsync(ct),
            Privacy = "code",
            Mode = PublicRace.Mode,
            Category = "ground",
            Track = PublicRace.Track,
            Laps = PublicRace.Laps,
            Participants = PublicRace.Participants,
            Protocol = protocol,
            Revision = 1,
            State = PartyState.Menu,
            CreatedAt = Now,
        };
        db.Parties.Add(party);
        db.PartyMembers.Add(new PartyMember { PlayerId = me, GroupId = party.Id, JoinedAt = Now });
        await SaveMembershipAsync(ct);
        await notifier.PartyChangedAsync(party.Id, ct);
        return (await notifier.GroupAsync(party.Id, ct))!;
    }

    public async Task<GroupDto> JoinAsync(Guid me, int protocol, JoinRequest request, CancellationToken ct)
    {
        var given = new object?[] { request.Code, request.InviteId, request.InviteToken, request.GroupId };
        if (given.Count(x => x is not null) != 1)
            throw ApiException.InvalidRequest();
        if (request.Code is not null && !limits.TryCodeAttempt(me))
            throw ApiException.RateLimited();
        if (await db.PartyMembers.AnyAsync(m => m.PlayerId == me, ct))
            throw ApiException.AlreadyInGroup();

        var (partyId, inviteId) = await TargetAsync(me, request, ct);
        Stopped stopped;
        await using (var tx = await db.Database.BeginTransactionAsync(ct))
        {
            var locked = await LockAsync(partyId, ct) ?? throw Gone(request);
            // Con el grupo bloqueado se vuelve a comprobar lo que dejaba entrar.
            if (request.Code is not null && !string.Equals(
                locked.Party.Code, request.Code.Trim(), StringComparison.OrdinalIgnoreCase))
                throw ApiException.InvalidCode();
            if (request.GroupId is not null && !await IsOpenToAsync(locked.Party, me, ct))
                throw ApiException.GroupPrivate();
            if (locked.Party.Protocol != protocol)
                throw ApiException.VersionMismatch();
            if (locked.Members.Count >= Party.MaxMembers)
                throw ApiException.GroupFull();
            // Borrar la invitación aquí garantiza que sirve una sola vez.
            if (inviteId is { } used
                && await db.PartyInvites.Where(i => i.Id == used && i.ExpiresAt > Now).ExecuteDeleteAsync(ct) == 0)
                throw ApiException.InviteExpired();

            stopped = await StopAsync(locked.Party, ct);
            db.PartyMembers.Add(new PartyMember { PlayerId = me, GroupId = partyId, JoinedAt = Now });
            await db.PartyInvites.Where(i => i.GroupId == partyId && i.ToId == me).ExecuteDeleteAsync(ct);
            locked.Party.Revision++;
            await SaveMembershipAsync(ct);
            await tx.CommitAsync(ct);
        }

        await AfterStopAsync(partyId, stopped, "member_joined", ct);
        await notifier.PartyChangedAsync(partyId, ct);
        await notifier.InvitesAsync(me, ct);
        return (await notifier.GroupAsync(partyId, ct))!;
    }

    public async Task LeaveAsync(Guid me, CancellationToken ct)
    {
        Guid partyId;
        Stopped stopped;
        await using (var tx = await db.Database.BeginTransactionAsync(ct))
        {
            var locked = await LockMineAsync(me, ct);
            partyId = locked.Party.Id;
            stopped = await RemoveAsync(locked, me, ct);
            await tx.CommitAsync(ct);
        }

        hub.Send(me, new GroupMessage(null));
        await AfterStopAsync(partyId, stopped, "member_left", ct);
        await notifier.PartyChangedAsync(partyId, ct);
    }

    /// <summary>Saca a quien lleva demasiado tiempo desconectado, salvo que siga en una carrera.</summary>
    public async Task ExpireMemberAsync(Guid playerId, CancellationToken ct)
    {
        Guid partyId;
        Stopped stopped;
        db.ChangeTracker.Clear();
        await using (var tx = await db.Database.BeginTransactionAsync(ct))
        {
            var id = await db.PartyMembers.Where(m => m.PlayerId == playerId)
                .Select(m => (Guid?)m.GroupId).SingleOrDefaultAsync(ct);
            if (id is null || await LockAsync(id.Value, ct) is not { } locked
                || locked.Members.All(m => m.PlayerId != playerId)
                || await db.RacePlayers.AnyAsync(p => p.PlayerId == playerId && p.Active, ct))
                return;
            partyId = locked.Party.Id;
            stopped = await RemoveAsync(locked, playerId, ct);
            await tx.CommitAsync(ct);
        }

        hub.Send(playerId, new GroupMessage(null, "closed"));
        await AfterStopAsync(partyId, stopped, "member_offline", ct);
        await notifier.PartyChangedAsync(partyId, ct);
    }

    /// <summary>Cambió la presencia de un integrante: el grupo sube de revisión.</summary>
    public async Task PresenceChangedAsync(Guid playerId, CancellationToken ct)
    {
        var id = await db.PartyMembers.Where(m => m.PlayerId == playerId)
            .Select(m => (Guid?)m.GroupId).SingleOrDefaultAsync(ct);
        if (id is null)
            return;
        await db.Parties.Where(p => p.Id == id)
            .ExecuteUpdateAsync(set => set.SetProperty(p => p.Revision, p => p.Revision + 1), ct);
        await notifier.PartyChangedAsync(id.Value, ct);
    }

    /// <summary>Corta la búsqueda de un grupo porque un integrante se desconectó.</summary>
    public async Task CancelOfflineAsync(Guid partyId, CancellationToken ct)
    {
        Stopped stopped;
        db.ChangeTracker.Clear();
        await using (var tx = await db.Database.BeginTransactionAsync(ct))
        {
            if (await LockAsync(partyId, ct) is not { Party.State: PartyState.Searching } locked)
                return;
            stopped = await StopAsync(locked.Party, ct);
            locked.Party.Revision++;
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
        }

        await AfterStopAsync(partyId, stopped, "member_offline", ct);
        await notifier.PartyChangedAsync(partyId, ct);
    }

    public async Task ReadyAsync(Guid me, bool ready, CancellationToken ct)
    {
        Guid partyId;
        var stopped = new Stopped(false, null);
        await using (var tx = await db.Database.BeginTransactionAsync(ct))
        {
            var locked = await LockMineAsync(me, ct);
            partyId = locked.Party.Id;
            var member = locked.Members.Single(m => m.PlayerId == me);
            if (member.Ready == ready)
                return;
            // Dejar de estar listo corta la búsqueda.
            if (!ready)
                stopped = await StopAsync(locked.Party, ct);
            member.Ready = ready;
            locked.Party.Revision++;
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
        }

        await AfterStopAsync(partyId, stopped, "by_player", ct);
        await notifier.PartyChangedAsync(partyId, ct);
    }

    public async Task<GroupDto> SettingsAsync(Guid me, SettingsRequest request, CancellationToken ct)
    {
        if (request.Privacy is not null && !Privacies.Contains(request.Privacy)
            || request.Mode is not null && !Modes.Contains(request.Mode)
            || request.Category is not null && !Categories.Contains(request.Category)
            || request.Track is not null && !Tracks.Contains(request.Track)
            || request.Laps is < 1 or > 10
            || request.Participants is < 2 or > Party.MaxParticipants)
            throw ApiException.InvalidRequest();

        Guid partyId;
        await using (var tx = await db.Database.BeginTransactionAsync(ct))
        {
            var locked = await LockMineAsync(me, ct);
            var party = locked.Party;
            partyId = party.Id;
            RequireLeader(party, me);
            await RequireIdleAsync(locked, ct);

            if (request.Privacy is not null && request.Privacy != party.Privacy)
            {
                party.Privacy = request.Privacy;
                party.Code = request.Privacy == "code" ? await NewCodeAsync(ct) : null;
            }

            party.Mode = request.Mode ?? party.Mode;
            party.Category = request.Category ?? party.Category;
            // En pública son fijos: lo que llegue se ignora.
            if (party.Mode != PublicRace.Mode)
            {
                party.Track = request.Track ?? party.Track;
                party.Laps = request.Laps ?? party.Laps;
                party.Participants = request.Participants ?? party.Participants;
            }

            party.Revision++;
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
        }

        await notifier.PartyChangedAsync(partyId, ct);
        return (await notifier.GroupAsync(partyId, ct))!;
    }

    public async Task TransferAsync(Guid me, Guid playerId, CancellationToken ct)
    {
        Guid partyId;
        await using (var tx = await db.Database.BeginTransactionAsync(ct))
        {
            var locked = await LockMineAsync(me, ct);
            partyId = locked.Party.Id;
            RequireLeader(locked.Party, me);
            await RequireIdleAsync(locked, ct);
            if (locked.Members.All(m => m.PlayerId != playerId))
                throw ApiException.MemberNotFound();
            if (playerId == me)
                return;
            locked.Party.LeaderId = playerId;
            locked.Party.Revision++;
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
        }

        await notifier.PartyChangedAsync(partyId, ct);
    }

    public async Task KickAsync(Guid me, Guid playerId, CancellationToken ct)
    {
        Guid partyId;
        await using (var tx = await db.Database.BeginTransactionAsync(ct))
        {
            var locked = await LockMineAsync(me, ct);
            partyId = locked.Party.Id;
            RequireLeader(locked.Party, me);
            // En carrera se permite expulsar; mientras busca o se lanza, no.
            if (locked.Party.State != PartyState.Menu)
                throw ApiException.GroupBusy();
            if (locked.Members.All(m => m.PlayerId != playerId))
                throw ApiException.MemberNotFound();
            if (playerId == me)
                throw ApiException.InvalidRequest();
            await RemoveAsync(locked, playerId, ct);
            await tx.CommitAsync(ct);
        }

        hub.Send(playerId, new GroupMessage(null, "kicked"));
        await notifier.PartyChangedAsync(partyId, ct);
    }

    public async Task InviteAsync(Guid me, Guid playerId, CancellationToken ct)
    {
        var (low, high) = me.CompareTo(playerId) < 0 ? (me, playerId) : (playerId, me);
        await using (var tx = await db.Database.BeginTransactionAsync(ct))
        {
            var locked = await LockMineAsync(me, ct);
            if (!await db.Friendships.AnyAsync(f => f.LowId == low && f.HighId == high && f.Accepted, ct))
                throw ApiException.PlayerNotFound();
            if (locked.Members.Any(m => m.PlayerId == playerId))
                return;
            var partyId = locked.Party.Id;
            var invite = await db.PartyInvites.SingleOrDefaultAsync(i => i.GroupId == partyId && i.ToId == playerId, ct);
            if (invite is null)
                db.PartyInvites.Add(invite = new PartyInvite { Id = Guid.NewGuid(), GroupId = partyId, ToId = playerId });
            invite.FromId = me;
            invite.ExpiresAt = Now + InviteLifetime;
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
        }

        await notifier.InvitesAsync(playerId, ct);
    }

    public async Task DeclineAsync(Guid me, Guid inviteId, CancellationToken ct)
    {
        await db.PartyInvites.Where(i => i.Id == inviteId && i.ToId == me).ExecuteDeleteAsync(ct);
        await notifier.InvitesAsync(me, ct);
    }

    public async Task<string> InviteTokenAsync(Guid me, CancellationToken ct)
    {
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        var locked = await LockMineAsync(me, ct);
        var token = Base64Url.EncodeToString(RandomNumberGenerator.GetBytes(32));
        db.PartyInvites.Add(new PartyInvite
        {
            Id = Guid.NewGuid(),
            GroupId = locked.Party.Id,
            FromId = me,
            TokenHash = Hash(token),
            ExpiresAt = Now + InviteLifetime,
        });
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
        return token;
    }

    public async Task ChatAsync(Guid me, string? text, CancellationToken ct)
    {
        var clean = Names.Clean(text ?? "");
        if (clean.Length == 0 || text!.Length > 200)
            throw ApiException.InvalidRequest();
        var partyId = await db.PartyMembers.Where(m => m.PlayerId == me)
            .Select(m => (Guid?)m.GroupId).SingleOrDefaultAsync(ct) ?? throw ApiException.NotInGroup();
        if (!limits.TryChat(me))
            throw ApiException.RateLimited();

        var message = new ChatMessage
        {
            Id = Guid.NewGuid(),
            GroupId = partyId,
            PlayerId = me,
            Text = LanguageFilter.Mask(clean),
            SentAt = Now,
        };
        db.ChatMessages.Add(message);
        await db.SaveChangesAsync(ct);

        var name = await db.Players.Where(p => p.Id == me).Select(p => p.DisplayName).SingleAsync(ct);
        var listeners = await db.PartyMembers
            .Where(m => m.GroupId == partyId && !db.Blocks.Any(b =>
                b.PlayerId == me && b.BlockedId == m.PlayerId || b.PlayerId == m.PlayerId && b.BlockedId == me))
            .Select(m => m.PlayerId)
            .ToListAsync(ct);
        foreach (var listener in listeners)
            hub.Send(listener, new ChatDelivery(me, name, message.Text, message.SentAt));
    }

    public async Task StartAsync(Guid me, CancellationToken ct)
    {
        Guid partyId;
        Guid? launch = null;
        await using (var tx = await db.Database.BeginTransactionAsync(ct))
        {
            var locked = await LockMineAsync(me, ct);
            var party = locked.Party;
            partyId = party.Id;
            RequireLeader(party, me);
            await RequireIdleAsync(locked, ct);
            var isPublic = party.Mode == PublicRace.Mode;
            if (isPublic && locked.Members.Count > Party.MaxPublicMembers)
                throw ApiException.GroupTooLarge();
            if (locked.Members.Any(m => !m.Ready))
                throw ApiException.NotReady();
            if (isPublic && await matches.CooldownAsync(locked.Members.Select(m => m.PlayerId), ct) is { } wait)
                throw ApiException.Cooldown(wait);
            if (!matches.HasGameHost)
                throw ApiException.NoCapacity();

            if (isPublic)
            {
                party.State = PartyState.Searching;
                party.SearchStartedAt = Now;
            }
            else
            {
                launch = matches.AddRace([party], locked.Members).Id;
            }

            party.Revision++;
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
        }

        await notifier.SearchAsync(partyId, launch is null ? PartyState.Searching : PartyState.Starting, null, ct);
        await notifier.PartyChangedAsync(partyId, ct);
        if (launch is { } id)
            matches.Launch(id);
    }

    public async Task CancelAsync(Guid me, CancellationToken ct)
    {
        Guid partyId;
        Stopped stopped;
        await using (var tx = await db.Database.BeginTransactionAsync(ct))
        {
            var locked = await LockMineAsync(me, ct);
            partyId = locked.Party.Id;
            stopped = await StopAsync(locked.Party, ct);
            if (!stopped.WasSearching)
                return;
            locked.Party.Revision++;
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
        }

        await AfterStopAsync(partyId, stopped, "by_player", ct);
        await notifier.PartyChangedAsync(partyId, ct);
    }

    // --- Piezas comunes ---

    private async Task<Locked?> LockAsync(Guid partyId, CancellationToken ct)
    {
        await db.LockPartiesAsync([partyId], ct);
        var party = await db.Parties.SingleOrDefaultAsync(p => p.Id == partyId, ct);
        if (party is null)
            return null;
        var members = await db.PartyMembers.Where(m => m.GroupId == partyId).ToListAsync(ct);
        return new(party, members);
    }

    private async Task<Locked> LockMineAsync(Guid me, CancellationToken ct)
    {
        var partyId = await db.PartyMembers.AsNoTracking().Where(m => m.PlayerId == me)
            .Select(m => (Guid?)m.GroupId).SingleOrDefaultAsync(ct) ?? throw ApiException.NotInGroup();
        var locked = await LockAsync(partyId, ct);
        return locked is not null && locked.Members.Any(m => m.PlayerId == me)
            ? locked
            : throw ApiException.NotInGroup();
    }

    private static void RequireLeader(Party party, Guid me)
    {
        if (party.LeaderId != me)
            throw ApiException.NotLeader();
    }

    /// <summary>Ni buscando, ni lanzando, ni con alguien en carrera.</summary>
    private async Task RequireIdleAsync(Locked locked, CancellationToken ct)
    {
        var ids = locked.Members.Select(m => m.PlayerId).ToList();
        if (locked.Party.State != PartyState.Menu
            || await db.RacePlayers.AnyAsync(p => p.Active && ids.Contains(p.PlayerId), ct))
            throw ApiException.GroupBusy();
    }

    /// <summary>Corta la búsqueda o el lanzamiento en curso. Requiere el grupo bloqueado.</summary>
    private async Task<Stopped> StopAsync(Party party, CancellationToken ct)
    {
        if (party.State == PartyState.Menu)
            return new(false, null);
        var aborted = party.PendingMatchId is { } pending && await matches.AbortAsync(pending, ct)
            ? party.PendingMatchId
            : null;
        party.State = PartyState.Menu;
        party.PendingMatchId = null;
        party.SearchStartedAt = null;
        return new(true, aborted);
    }

    private async Task AfterStopAsync(Guid partyId, Stopped stopped, string reason, CancellationToken ct)
    {
        if (!stopped.WasSearching)
            return;
        await notifier.SearchAsync(partyId, "cancelled", reason, ct);
        // Los demás grupos de esa carrera vuelven a la cola.
        if (stopped.AbortedMatch is { } match)
            await matches.ReleaseAsync(match, ct);
    }

    /// <summary>Saca a un integrante; pasa el liderazgo o elimina el grupo. Guarda los cambios.</summary>
    private async Task<Stopped> RemoveAsync(Locked locked, Guid playerId, CancellationToken ct)
    {
        var (party, members) = locked;
        var stopped = await StopAsync(party, ct);
        var leaving = members.Single(m => m.PlayerId == playerId);
        db.PartyMembers.Remove(leaving);
        var rest = members.Where(m => m != leaving).OrderBy(m => m.JoinedAt).ThenBy(m => m.PlayerId).ToList();
        var invited = new List<Guid>();
        if (rest.Count == 0)
        {
            invited = await db.PartyInvites.Where(i => i.GroupId == party.Id && i.ToId != null)
                .Select(i => i.ToId!.Value).ToListAsync(ct);
            db.Parties.Remove(party);
        }
        else
        {
            if (party.LeaderId == playerId)
                party.LeaderId = rest[0].PlayerId;
            party.Revision++;
        }

        await db.SaveChangesAsync(ct);
        foreach (var id in invited)
            hub.Send(id, new InvitesMessage(await notifier.ListInvitesAsync(id, ct)));
        return stopped;
    }

    private async Task<(Guid PartyId, Guid? InviteId)> TargetAsync(Guid me, JoinRequest request, CancellationToken ct)
    {
        if (request.Code is { } code)
        {
            var upper = code.Trim().ToUpperInvariant();
            var id = Codes.IsCode(upper, 6)
                ? await db.Parties.Where(p => p.Code == upper).Select(p => (Guid?)p.Id).SingleOrDefaultAsync(ct)
                : null;
            return (id ?? throw ApiException.InvalidCode(), null);
        }

        if (request.GroupId is { } groupId)
        {
            var exists = await db.Parties.AnyAsync(p => p.Id == groupId, ct);
            return (exists ? groupId : throw ApiException.GroupPrivate(), null);
        }

        var invites = db.PartyInvites.AsNoTracking().Where(i => i.ExpiresAt > Now);
        var hash = request.InviteToken is { } token ? Hash(token) : null;
        var invite = await (hash is null
                ? invites.Where(i => i.Id == request.InviteId && i.ToId == me)
                : invites.Where(i => i.TokenHash == hash))
            .SingleOrDefaultAsync(ct) ?? throw ApiException.InviteExpired();
        // Un bloqueo en cualquier sentido anula la invitación.
        if (await db.Blocks.AnyAsync(b => b.PlayerId == me && b.BlockedId == invite.FromId
            || b.PlayerId == invite.FromId && b.BlockedId == me, ct))
            throw ApiException.InviteExpired();
        return (invite.GroupId, invite.Id);
    }

    private static ApiException Gone(JoinRequest request) =>
        request.Code is not null ? ApiException.InvalidCode()
        : request.GroupId is not null ? ApiException.GroupPrivate()
        : ApiException.InviteExpired();

    private async Task<bool> IsOpenToAsync(Party party, Guid me, CancellationToken ct)
    {
        var leader = party.LeaderId;
        var (low, high) = me.CompareTo(leader) < 0 ? (me, leader) : (leader, me);
        return party.Privacy == "friends"
            && await db.Friendships.AnyAsync(f => f.LowId == low && f.HighId == high && f.Accepted, ct);
    }

    private async Task<string> NewCodeAsync(CancellationToken ct)
    {
        while (true)
        {
            var code = Codes.New(6);
            if (!await db.Parties.AnyAsync(p => p.Code == code, ct))
                return code;
        }
    }

    /// <summary>La base garantiza un solo grupo por jugador, también con pedidos simultáneos.</summary>
    private async Task SaveMembershipAsync(CancellationToken ct)
    {
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (e.InnerException is PostgresException
        { SqlState: PostgresErrorCodes.UniqueViolation, ConstraintName: "PK_group_members" })
        {
            throw ApiException.AlreadyInGroup();
        }
    }

    private static string Hash(string token) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(token)));
}
