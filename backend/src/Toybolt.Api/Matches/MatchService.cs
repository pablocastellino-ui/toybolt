using System.Security.Cryptography;
using Microsoft.EntityFrameworkCore;
using Toybolt.Api.Data;
using Toybolt.Api.Groups;
using Toybolt.Api.Http;
using Toybolt.Api.Realtime;
using Toybolt.Domain;

namespace Toybolt.Api.Matches;

public sealed record SeatDto(int Seat, Guid PlayerId, string DisplayName);

public sealed record MatchDto(
    Guid Id, string Mode, string Category, string Track, int Laps, int Participants, string Host, int Port,
    string Certificate, string Ticket, int Seat, IReadOnlyList<SeatDto> Players);

public sealed record SeatResult(int Seat, int Position, int FinishTick, string Status);

public sealed record ResultRequest(string? Outcome, List<SeatResult>? Players);

public sealed class MatchService(
    ToyboltDbContext db, IGameHost host, Launcher launcher, Notifier notifier, Hub hub, TimeProvider clock,
    ILogger<MatchService> logger)
{
    private static readonly string[] GoneStatuses = ["left", "disconnected"];
    private static readonly string[] SeatStatuses = ["finished", "left", "disconnected"];
    private static readonly string[] Outcomes = [RaceStatus.Finished, RaceStatus.Abandoned, RaceStatus.Failed];

    private DateTime Now => clock.GetUtcNow().UtcDateTime;

    public bool HasGameHost => host.Available;

    public void Launch(Guid matchId) => launcher.Start(matchId);

    /// <summary>
    /// Agrega al contexto una carrera a medio lanzar. Los grupos deben estar bloqueados; quien llama
    /// guarda, incrementa las revisiones y después lanza.
    /// </summary>
    public Race AddRace(IReadOnlyList<Party> parties, IReadOnlyList<PartyMember> members)
    {
        var first = parties[0];
        var isPublic = first.Mode == PublicRace.Mode;
        var race = new Race
        {
            Id = Guid.NewGuid(),
            Mode = first.Mode,
            Category = first.Category,
            Track = isPublic ? PublicRace.Track : first.Track,
            Laps = isPublic ? PublicRace.Laps : first.Laps,
            Participants = isPublic ? PublicRace.Participants : Math.Max(first.Participants, members.Count),
            Protocol = first.Protocol,
            Status = RaceStatus.Starting,
            TicketKey = RandomNumberGenerator.GetBytes(32),
            CreatedAt = Now,
        };
        db.Races.Add(race);
        var seat = 0;
        foreach (var member in members.OrderBy(m => m.GroupId).ThenBy(m => m.JoinedAt).ThenBy(m => m.PlayerId))
        {
            db.RacePlayers.Add(new RacePlayer
            {
                MatchId = race.Id,
                PlayerId = member.PlayerId,
                Seat = seat++,
                Active = true,
            });
        }

        foreach (var party in parties)
        {
            party.State = PartyState.Starting;
            party.PendingMatchId = race.Id;
        }

        return race;
    }

    /// <summary>Junta a los grupos elegidos por el emparejador, si todos siguen buscando.</summary>
    public async Task CreatePublicAsync(IReadOnlyList<QueueEntry> entries, CancellationToken ct)
    {
        var ids = entries.Select(e => e.PartyId).ToList();
        Guid matchId;
        db.ChangeTracker.Clear();
        await using (var tx = await db.Database.BeginTransactionAsync(ct))
        {
            await db.LockPartiesAsync(ids, ct);
            var parties = await db.Parties.Where(p => ids.Contains(p.Id)).OrderBy(p => p.Id).ToListAsync(ct);
            var members = await db.PartyMembers.Where(m => ids.Contains(m.GroupId)).ToListAsync(ct);
            var players = members.ConvertAll(m => m.PlayerId);
            if (parties.Count != ids.Count || members.Count > PublicRace.Participants
                || parties.Any(p => p.State != PartyState.Searching || p.Protocol != entries[0].Protocol
                    || p.Category != entries[0].Category)
                || await db.RacePlayers.AnyAsync(p => p.Active && players.Contains(p.PlayerId), ct))
                return;
            matchId = AddRace(parties, members).Id;
            parties.ForEach(p => p.Revision++);
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
        }

        foreach (var id in ids)
        {
            await notifier.SearchAsync(id, PartyState.Starting, null, ct);
            await notifier.PartyChangedAsync(id, ct);
        }

        Launch(matchId);
    }

    /// <summary>Pide la carrera al GameHost, sin transacciones abiertas, y aplica lo que pasó.</summary>
    public async Task RunLaunchAsync(Guid matchId, CancellationToken ct)
    {
        var race = await db.Races.AsNoTracking().SingleAsync(r => r.Id == matchId, ct);
        if (race is not { Status: RaceStatus.Starting, TicketKey: { } key })
            return;
        var players = await db.RacePlayers.CountAsync(p => p.MatchId == matchId, ct);
        var hosted = await host.StartAsync(new(
            race.Id, race.Category, race.Track, race.Laps, race.Participants, players,
            Convert.ToHexString(key).ToLowerInvariant()), ct);
        if (hosted is null)
            launcher.Pause();

        List<Guid> parties;
        string status;
        db.ChangeTracker.Clear();
        await using (var tx = await db.Database.BeginTransactionAsync(ct))
        {
            parties = await LockPendingAsync(matchId, ct);
            await db.LockRaceAsync(matchId, ct);
            var current = await db.Races.SingleAsync(r => r.Id == matchId, ct);
            status = current.Status;
            var started = hosted is not null && status == RaceStatus.Starting;
            if (status == RaceStatus.Starting)
            {
                if (started)
                {
                    current.Status = RaceStatus.Running;
                    current.Host = hosted!.Host;
                    current.Port = hosted.Port;
                    current.Certificate = hosted.Certificate;
                    current.StartedAt = Now;
                }
                else
                {
                    await CloseAsync(current, RaceStatus.Failed, ct);
                }
            }

            // Si la carrera empezó (o ya terminó) los grupos vuelven al menú; si falló, ver abajo.
            var requeue = current.Status == RaceStatus.Failed && !started && current.Mode == PublicRace.Mode;
            await SettleAsync(parties, started, requeue, ct);
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
        }

        // Cancelada o no confirmada: se pide detenerla, por si llegó a arrancar.
        var launched = status == RaceStatus.Starting && hosted is not null;
        if (!launched && status is RaceStatus.Starting or RaceStatus.Aborted)
            await host.StopAsync(matchId, ct);

        foreach (var party in parties)
        {
            if (!launched && status == RaceStatus.Starting)
            {
                if (race.Mode == PublicRace.Mode)
                    await notifier.SearchAsync(party, PartyState.Searching, null, ct);
                else
                    await notifier.SearchAsync(party, "cancelled", "no_capacity", ct);
            }

            await notifier.PartyChangedAsync(party, ct);
        }

        if (launched)
        {
            var ids = await db.RacePlayers.Where(p => p.MatchId == matchId && p.Active)
                .Select(p => p.PlayerId).ToListAsync(ct);
            foreach (var id in ids)
            {
                if (await CurrentAsync(id, ct) is { } match)
                    hub.Send(id, new MatchMessage(match));
            }

            logger.LogInformation("Carrera {MatchId} en marcha.", matchId);
        }
    }

    /// <summary>Marca como cancelada una carrera a medio lanzar. Requiere un grupo suyo bloqueado.</summary>
    public async Task<bool> AbortAsync(Guid matchId, CancellationToken ct)
    {
        await db.LockRaceAsync(matchId, ct);
        var race = await db.Races.SingleAsync(r => r.Id == matchId, ct);
        if (race.Status != RaceStatus.Starting)
            return false;
        await CloseAsync(race, RaceStatus.Aborted, ct);
        return true;
    }

    /// <summary>Devuelve a la cola a los demás grupos de una carrera cancelada.</summary>
    public async Task ReleaseAsync(Guid matchId, CancellationToken ct)
    {
        List<Guid> parties;
        db.ChangeTracker.Clear();
        await using (var tx = await db.Database.BeginTransactionAsync(ct))
        {
            parties = await LockPendingAsync(matchId, ct);
            await SettleAsync(parties, false, true, ct);
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
        }

        foreach (var party in parties)
        {
            await notifier.SearchAsync(party, PartyState.Searching, null, ct);
            await notifier.PartyChangedAsync(party, ct);
        }
    }

    public async Task<MatchDto?> CurrentAsync(Guid playerId, CancellationToken ct)
    {
        var found = await (
                from player in db.RacePlayers.AsNoTracking()
                join race in db.Races.AsNoTracking() on player.MatchId equals race.Id
                where player.PlayerId == playerId && player.Active && race.Status == RaceStatus.Running
                select new { player.Seat, race })
            .SingleOrDefaultAsync(ct);
        if (found is null)
            return null;
        var (match, seat) = (found.race, found.Seat);
        var seats = await (
                from player in db.RacePlayers
                join profile in db.Players on player.PlayerId equals profile.Id
                where player.MatchId == match.Id
                orderby player.Seat
                select new SeatDto(player.Seat, profile.Id, profile.DisplayName))
            .ToListAsync(ct);
        return new(match.Id, match.Mode, match.Category, match.Track, match.Laps, match.Participants, match.Host!,
            match.Port, match.Certificate!, NewTicket(match, seat), seat, seats);
    }

    public async Task<string> TicketAsync(Guid playerId, Guid matchId, CancellationToken ct)
    {
        var found = await (
                from player in db.RacePlayers.AsNoTracking()
                join race in db.Races.AsNoTracking() on player.MatchId equals race.Id
                where race.Id == matchId && player.PlayerId == playerId && player.Active
                    && race.Status == RaceStatus.Running
                select new { player.Seat, race })
            .SingleOrDefaultAsync(ct) ?? throw ApiException.MatchNotFound();
        return NewTicket(found.race, found.Seat);
    }

    /// <summary>Espera en segundos por abandonos en públicas de las últimas 24 h, o null.</summary>
    public async Task<int?> CooldownAsync(IEnumerable<Guid> playerIds, CancellationToken ct)
    {
        var ids = playerIds.ToList();
        var since = Now - TimeSpan.FromHours(24);
        var gone = await (
                from player in db.RacePlayers
                join race in db.Races on player.MatchId equals race.Id
                where ids.Contains(player.PlayerId) && race.Mode == PublicRace.Mode && player.GoneAt > since
                    && GoneStatuses.Contains(player.Status)
                select new { player.PlayerId, player.GoneAt })
            .ToListAsync(ct);
        var left = gone.GroupBy(g => g.PlayerId)
            .Where(g => g.Count() >= 2)
            .Select(g => g.Max(x => x.GoneAt!.Value) + TimeSpan.FromMinutes(g.Count() == 2 ? 5 : 15) - Now)
            .DefaultIfEmpty(TimeSpan.Zero)
            .Max();
        return left > TimeSpan.Zero ? (int)Math.Ceiling(left.TotalSeconds) : null;
    }

    /// <summary>Un jugador dejó la carrera. Repetido o tardío no tiene efectos.</summary>
    public async Task GoneAsync(Guid matchId, int seat, string? status, CancellationToken ct)
    {
        if (!GoneStatuses.Contains(status))
            throw ApiException.InvalidRequest();
        List<Guid> parties;
        db.ChangeTracker.Clear();
        await using (var tx = await db.Database.BeginTransactionAsync(ct))
        {
            parties = await LockPartiesOfAsync(matchId, ct);
            await db.LockRaceAsync(matchId, ct);
            var race = await db.Races.SingleOrDefaultAsync(r => r.Id == matchId, ct)
                ?? throw ApiException.MatchNotFound();
            var player = await db.RacePlayers.SingleOrDefaultAsync(p => p.MatchId == matchId && p.Seat == seat, ct)
                ?? throw ApiException.MatchNotFound();
            if (race.Status is not (RaceStatus.Starting or RaceStatus.Running) || !player.Active)
                return;
            player.Active = false;
            player.Status = status;
            player.GoneAt = Now;
            await BumpAsync(parties, ct);
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
        }

        foreach (var party in parties)
            await notifier.PartyChangedAsync(party, ct);
    }

    /// <summary>Cierra la carrera. Repetido o sobre una carrera cerrada no tiene efectos.</summary>
    public async Task ResultAsync(Guid matchId, ResultRequest result, CancellationToken ct)
    {
        var seats = result.Players ?? [];
        if (!Outcomes.Contains(result.Outcome) || seats.Any(s => s is null || !SeatStatuses.Contains(s.Status) || s.Position < 0)
            || seats.Select(s => s.Seat).Distinct().Count() != seats.Count)
            throw ApiException.InvalidRequest();

        List<Guid> parties;
        List<Guid> players;
        db.ChangeTracker.Clear();
        await using (var tx = await db.Database.BeginTransactionAsync(ct))
        {
            parties = await LockPartiesOfAsync(matchId, ct);
            await db.LockRaceAsync(matchId, ct);
            var race = await db.Races.SingleOrDefaultAsync(r => r.Id == matchId, ct)
                ?? throw ApiException.MatchNotFound();
            if (race.Status is not (RaceStatus.Starting or RaceStatus.Running))
                return;
            var rows = await db.RacePlayers.Where(p => p.MatchId == matchId).OrderBy(p => p.Seat).ToListAsync(ct);
            foreach (var row in rows)
            {
                if (seats.FirstOrDefault(s => s.Seat == row.Seat) is not { } seat)
                    continue;
                row.Position = seat.Position;
                row.FinishTick = seat.FinishTick;
                // Quien ya se había ido conserva su estado.
                if (row.Status is null)
                {
                    row.Status = seat.Status;
                    if (GoneStatuses.Contains(seat.Status))
                        row.GoneAt = Now;
                }
            }

            players = rows.ConvertAll(r => r.PlayerId);
            await CloseAsync(race, result.Outcome!, ct);
            if (race.Mode == PublicRace.Mode && race.Status == RaceStatus.Finished)
                await RateAsync(race.Category, rows, ct);
            await BumpAsync(parties, ct);
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
        }

        foreach (var id in players)
            hub.Send(id, new ResultMessage(matchId, result.Outcome!, seats));
        foreach (var party in parties)
            await notifier.PartyChangedAsync(party, ct);
        logger.LogInformation("Carrera {MatchId} cerrada: {Outcome}.", matchId, result.Outcome);
    }

    /// <summary>Cierra como fallidas las carreras sin resultado y las que el GameHost ya no conoce.</summary>
    public async Task SweepAsync(TimeSpan maximum, bool askHost, CancellationToken ct)
    {
        var running = await db.Races.AsNoTracking()
            .Where(r => r.Status == RaceStatus.Running)
            .Select(r => new { r.Id, r.StartedAt })
            .ToListAsync(ct);
        foreach (var race in running)
        {
            var expired = Now - race.StartedAt >= maximum;
            if (!expired && (!askHost || await host.KnowsAsync(race.Id, ct) != false))
                continue;
            await ResultAsync(race.Id, new(RaceStatus.Failed, []), ct);
            if (expired)
                await host.StopAsync(race.Id, ct);
        }
    }

    /// <summary>Al arrancar: lo que quedó a medio lanzar falla y nadie sigue buscando.</summary>
    public async Task RecoverAsync(CancellationToken ct)
    {
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        var parties = await db.Parties.Where(p => p.State != PartyState.Menu).Select(p => p.Id).ToListAsync(ct);
        await db.LockPartiesAsync(parties, ct);
        await db.Parties.Where(p => parties.Contains(p.Id)).ExecuteUpdateAsync(set => set
            .SetProperty(p => p.State, PartyState.Menu)
            .SetProperty(p => p.PendingMatchId, (Guid?)null)
            .SetProperty(p => p.SearchStartedAt, (DateTime?)null)
            .SetProperty(p => p.Revision, p => p.Revision + 1), ct);
        var now = Now;
        await db.RacePlayers
            .Where(p => p.Active && db.Races.Any(r => r.Id == p.MatchId && r.Status == RaceStatus.Starting))
            .ExecuteUpdateAsync(set => set.SetProperty(p => p.Active, false), ct);
        await db.Races.Where(r => r.Status == RaceStatus.Starting).ExecuteUpdateAsync(set => set
            .SetProperty(r => r.Status, RaceStatus.Failed)
            .SetProperty(r => r.TicketKey, (byte[]?)null)
            .SetProperty(r => r.EndedAt, now), ct);
        await tx.CommitAsync(ct);
    }

    private string NewTicket(Race race, int seat)
    {
        var expires = (uint)(clock.GetUtcNow() + Tickets.Lifetime).ToUnixTimeSeconds();
        return Convert.ToBase64String(Tickets.Create(race.TicketKey!, race.Id, (byte)seat, expires));
    }

    private async Task CloseAsync(Race race, string status, CancellationToken ct)
    {
        race.Status = status;
        race.TicketKey = null;
        race.EndedAt = Now;
        var players = await db.RacePlayers.Where(p => p.MatchId == race.Id && p.Active).ToListAsync(ct);
        players.ForEach(p => p.Active = false);
    }

    private async Task<List<Guid>> LockPendingAsync(Guid matchId, CancellationToken ct)
    {
        var ids = await db.Parties.Where(p => p.PendingMatchId == matchId).Select(p => p.Id).ToListAsync(ct);
        await db.LockPartiesAsync(ids, ct);
        // Alguno pudo dejar de esperar mientras se tomaban los bloqueos.
        return await db.Parties.Where(p => p.PendingMatchId == matchId).Select(p => p.Id).ToListAsync(ct);
    }

    /// <summary>Grupos donde están hoy los jugadores de la carrera, ya bloqueados.</summary>
    private async Task<List<Guid>> LockPartiesOfAsync(Guid matchId, CancellationToken ct)
    {
        var ids = await db.PartyMembers
            .Where(m => db.RacePlayers.Any(p => p.MatchId == matchId && p.PlayerId == m.PlayerId))
            .Select(m => m.GroupId)
            .Distinct()
            .ToListAsync(ct);
        await db.LockPartiesAsync(ids, ct);
        return ids;
    }

    private async Task BumpAsync(List<Guid> partyIds, CancellationToken ct)
    {
        var parties = await db.Parties.Where(p => partyIds.Contains(p.Id)).ToListAsync(ct);
        parties.ForEach(p => p.Revision++);
    }

    /// <summary>Saca a los grupos del lanzamiento: en marcha, de vuelta a la cola o al menú.</summary>
    private async Task SettleAsync(List<Guid> partyIds, bool started, bool requeue, CancellationToken ct)
    {
        var parties = await db.Parties.Where(p => partyIds.Contains(p.Id)).ToListAsync(ct);
        foreach (var party in parties)
        {
            party.State = requeue ? PartyState.Searching : PartyState.Menu;
            party.PendingMatchId = null;
            // La espera se conserva al volver a la cola.
            if (!requeue)
                party.SearchStartedAt = null;
            party.Revision++;
        }

        if (!started)
            return;
        var members = await db.PartyMembers.Where(m => partyIds.Contains(m.GroupId)).ToListAsync(ct);
        members.ForEach(m => m.Ready = false);
    }

    private async Task RateAsync(string category, List<RacePlayer> players, CancellationToken ct)
    {
        if (players.Count < 2 || players.All(p => p.Position is null))
            return;
        var ids = players.ConvertAll(p => p.PlayerId);
        var ratings = await db.Ratings.Where(r => r.Category == category && ids.Contains(r.PlayerId))
            .ToDictionaryAsync(r => r.PlayerId, ct);
        foreach (var id in ids.Where(id => !ratings.ContainsKey(id)))
        {
            var rating = new Rating { PlayerId = id, Category = category, Mu = Rating.DefaultMu, Sigma = Rating.DefaultSigma };
            db.Ratings.Add(rating);
            ratings[id] = rating;
        }

        var updated = PlackettLuce.Update(
            players.ConvertAll(p => new Skill(ratings[p.PlayerId].Mu, ratings[p.PlayerId].Sigma)),
            // Sin posición, último.
            players.ConvertAll(p => p.Position is > 0 ? p.Position.Value : int.MaxValue));
        for (var i = 0; i < players.Count; i++)
            (ratings[players[i].PlayerId].Mu, ratings[players[i].PlayerId].Sigma) = (updated[i].Mu, updated[i].Sigma);
    }
}
