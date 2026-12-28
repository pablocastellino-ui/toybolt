using Microsoft.EntityFrameworkCore;
using Toybolt.Api.Data;
using Toybolt.Api.Realtime;
using Toybolt.Domain;

namespace Toybolt.Api.Groups;

public sealed record MemberDto(
    Guid PlayerId, string DisplayName, bool Ready, bool Online, bool Racing, DateTime JoinedAt);

public sealed record GroupDto(
    Guid Id, long Revision, Guid LeaderId, string? Code, string Privacy, string Mode, string Category, string Track,
    int Laps, int Participants, string Status, int SearchSeconds, IReadOnlyList<MemberDto> Members);

public sealed record InviteDto(Guid Id, Guid FromPlayerId, string FromDisplayName, DateTime ExpiresAt);

/// <summary>Valores fijos de las carreras públicas.</summary>
public static class PublicRace
{
    public const string Mode = "public";
    public const string Track = "kitchen";
    public const int Laps = 3;
    public const int Participants = Party.MaxParticipants;
}

/// <summary>Arma las vistas de grupos e invitaciones y las avisa. Llamar después de confirmar.</summary>
public sealed class Notifier(ToyboltDbContext db, Presence presence, Hub hub, TimeProvider clock)
{
    public async Task<GroupDto?> GroupOfAsync(Guid playerId, CancellationToken ct)
    {
        var partyId = await db.PartyMembers.Where(m => m.PlayerId == playerId)
            .Select(m => (Guid?)m.GroupId).SingleOrDefaultAsync(ct);
        return partyId is { } id ? await GroupAsync(id, ct) : null;
    }

    public async Task<GroupDto?> GroupAsync(Guid partyId, CancellationToken ct)
    {
        var party = await db.Parties.AsNoTracking().SingleOrDefaultAsync(p => p.Id == partyId, ct);
        if (party is null)
            return null;
        var members = await (
                from member in db.PartyMembers.AsNoTracking()
                join player in db.Players on member.PlayerId equals player.Id
                where member.GroupId == partyId
                orderby member.JoinedAt, member.PlayerId
                select new { member.PlayerId, player.DisplayName, member.Ready, member.JoinedAt })
            .ToListAsync(ct);
        var ids = members.ConvertAll(m => m.PlayerId);
        var racing = await db.RacePlayers
            .Where(p => p.Active && ids.Contains(p.PlayerId)
                && db.Races.Any(r => r.Id == p.MatchId && r.Status == RaceStatus.Running))
            .Select(p => p.PlayerId)
            .ToListAsync(ct);

        var isPublic = party.Mode == PublicRace.Mode;
        var status = party.State != PartyState.Menu ? party.State : racing.Count > 0 ? "racing" : PartyState.Menu;
        var searching = party is { State: PartyState.Searching, SearchStartedAt: not null }
            ? (int)Math.Max(0, (clock.GetUtcNow().UtcDateTime - party.SearchStartedAt.Value).TotalSeconds)
            : 0;
        return new(
            party.Id, party.Revision, party.LeaderId, party.Code, party.Privacy, party.Mode, party.Category,
            isPublic ? PublicRace.Track : party.Track,
            isPublic ? PublicRace.Laps : party.Laps,
            isPublic ? PublicRace.Participants : Math.Max(party.Participants, members.Count),
            status, searching,
            members.ConvertAll(m => new MemberDto(
                m.PlayerId, m.DisplayName, m.Ready, presence.IsOnline(m.PlayerId), racing.Contains(m.PlayerId),
                m.JoinedAt)));
    }

    public async Task PartyChangedAsync(Guid partyId, CancellationToken ct)
    {
        if (await GroupAsync(partyId, ct) is not { } group)
            return;
        foreach (var member in group.Members)
            hub.Send(member.PlayerId, new GroupMessage(group));
    }

    /// <summary>Envía a todos los integrantes el aviso de búsqueda.</summary>
    public async Task SearchAsync(Guid partyId, string status, string? reason, CancellationToken ct)
    {
        var ids = await db.PartyMembers.Where(m => m.GroupId == partyId).Select(m => m.PlayerId).ToListAsync(ct);
        foreach (var id in ids)
            hub.Send(id, new SearchMessage(status, reason));
    }

    public async Task<IReadOnlyList<InviteDto>> ListInvitesAsync(Guid playerId, CancellationToken ct)
    {
        var now = clock.GetUtcNow().UtcDateTime;
        return await (
                from invite in db.PartyInvites
                join player in db.Players on invite.FromId equals player.Id
                where invite.ToId == playerId && invite.ExpiresAt > now
                orderby invite.ExpiresAt, invite.Id
                select new InviteDto(invite.Id, invite.FromId, player.DisplayName, invite.ExpiresAt))
            .ToListAsync(ct);
    }

    public async Task InvitesAsync(Guid playerId, CancellationToken ct) =>
        hub.Send(playerId, new InvitesMessage(await ListInvitesAsync(playerId, ct)));
}
