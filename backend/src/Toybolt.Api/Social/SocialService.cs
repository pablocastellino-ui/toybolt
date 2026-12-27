using Microsoft.EntityFrameworkCore;
using Toybolt.Api.Data;
using Toybolt.Api.Groups;
using Toybolt.Api.Http;
using Toybolt.Api.Realtime;
using Toybolt.Domain;

namespace Toybolt.Api.Social;

public sealed record PersonDto(Guid PlayerId, string DisplayName, bool Online, Guid? GroupId);

public sealed record BlockedDto(Guid PlayerId, string DisplayName);

public sealed record FriendsDto(
    IReadOnlyList<PersonDto> Friends, IReadOnlyList<PersonDto> Incoming, IReadOnlyList<PersonDto> Outgoing);

public sealed class SocialService(
    ToyboltDbContext db, Presence presence, Hub hub, Notifier notifier, TimeProvider clock)
{
    private static readonly string[] Reasons = ["cheating", "abuse", "name", "other"];

    public async Task<FriendsDto> ListAsync(Guid me, int? protocol, CancellationToken ct)
    {
        var rows = await db.Friendships.AsNoTracking()
            .Where(f => f.LowId == me || f.HighId == me)
            .ToListAsync(ct);
        var others = rows.ConvertAll(f => f.LowId == me ? f.HighId : f.LowId);
        var names = await db.Players.AsNoTracking()
            .Where(p => others.Contains(p.Id))
            .ToDictionaryAsync(p => p.Id, p => p.DisplayName, ct);
        var friendIds = rows.Where(f => f.Accepted).Select(f => f.LowId == me ? f.HighId : f.LowId).ToHashSet();

        // Grupos a los que puedo entrar sin invitación: de amigos, con líder amigo y con lugar.
        var mine = await db.PartyMembers.Where(m => m.PlayerId == me).Select(m => (Guid?)m.GroupId)
            .SingleOrDefaultAsync(ct);
        var open = await (
                from member in db.PartyMembers
                join party in db.Parties on member.GroupId equals party.Id
                where friendIds.Contains(member.PlayerId) && friendIds.Contains(party.LeaderId)
                    && party.Privacy == "friends" && party.Id != mine
                    && (protocol == null || party.Protocol == protocol)
                    && db.PartyMembers.Count(m => m.GroupId == party.Id) < Party.MaxMembers
                select new { member.PlayerId, party.Id })
            .ToDictionaryAsync(x => x.PlayerId, x => x.Id, ct);

        List<PersonDto> People(Func<Friendship, bool> filter) => rows.Where(filter)
            .Select(f => f.LowId == me ? f.HighId : f.LowId)
            .Select(id => new PersonDto(id, names[id], friendIds.Contains(id) && presence.IsOnline(id),
                open.TryGetValue(id, out var party) ? party : null))
            .OrderBy(p => p.DisplayName, StringComparer.OrdinalIgnoreCase)
            .ToList();

        return new(
            People(f => f.Accepted),
            People(f => !f.Accepted && f.RequesterId != me),
            People(f => !f.Accepted && f.RequesterId == me));
    }

    public async Task RequestAsync(Guid me, string? friendCode, Guid? playerId, CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(friendCode) == (playerId is null))
            throw ApiException.InvalidRequest();
        var code = friendCode?.Trim().ToUpperInvariant();
        if (code is not null && !Codes.IsCode(code, 8))
            throw ApiException.PlayerNotFound();
        var other = await db.Players.AsNoTracking()
            .Where(p => code == null ? p.Id == playerId : p.FriendCode == code)
            .Select(p => (Guid?)p.Id)
            .SingleOrDefaultAsync(ct) ?? throw ApiException.PlayerNotFound();
        if (other == me)
            throw ApiException.InvalidRequest();

        await using (var tx = await db.Database.BeginTransactionAsync(ct))
        {
            await db.LockPairAsync(me, other, ct);
            // Bloqueado en cualquier sentido: se responde bien y no pasa nada.
            if (await db.Blocks.AnyAsync(b => b.PlayerId == me && b.BlockedId == other
                || b.PlayerId == other && b.BlockedId == me, ct))
                return;
            var pair = await FindAsync(me, other, ct);
            if (pair is { Accepted: true })
                throw ApiException.AlreadyFriends();
            if (pair is null)
            {
                var (low, high) = Order(me, other);
                db.Friendships.Add(new Friendship
                {
                    LowId = low,
                    HighId = high,
                    RequesterId = me,
                    CreatedAt = clock.GetUtcNow().UtcDateTime,
                });
            }
            else if (pair.RequesterId != me)
            {
                pair.Accepted = true;
            }

            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
        }

        FriendsChanged(me, other);
    }

    public async Task AcceptAsync(Guid me, Guid other, CancellationToken ct)
    {
        await using (var tx = await db.Database.BeginTransactionAsync(ct))
        {
            await db.LockPairAsync(me, other, ct);
            var pair = await FindAsync(me, other, ct);
            if (pair is null || pair.Accepted || pair.RequesterId == me)
                throw ApiException.RequestNotFound();
            pair.Accepted = true;
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
        }

        FriendsChanged(me, other);
    }

    public async Task RemoveAsync(Guid me, Guid other, CancellationToken ct)
    {
        var (low, high) = Order(me, other);
        if (await db.Friendships.Where(f => f.LowId == low && f.HighId == high).ExecuteDeleteAsync(ct) > 0)
            FriendsChanged(me, other);
    }

    public async Task<IReadOnlyList<BlockedDto>> BlocksAsync(Guid me, CancellationToken ct) => await (
            from block in db.Blocks
            join player in db.Players on block.BlockedId equals player.Id
            where block.PlayerId == me
            orderby block.CreatedAt
            select new BlockedDto(player.Id, player.DisplayName))
        .ToListAsync(ct);

    public async Task BlockAsync(Guid me, Guid other, CancellationToken ct)
    {
        await RequireOtherAsync(me, other, ct);
        await using (var tx = await db.Database.BeginTransactionAsync(ct))
        {
            await db.LockPairAsync(me, other, ct);
            if (!await db.Blocks.AnyAsync(b => b.PlayerId == me && b.BlockedId == other, ct))
            {
                db.Blocks.Add(new Block { PlayerId = me, BlockedId = other, CreatedAt = clock.GetUtcNow().UtcDateTime });
                await db.SaveChangesAsync(ct);
            }

            var (low, high) = Order(me, other);
            await db.Friendships.Where(f => f.LowId == low && f.HighId == high).ExecuteDeleteAsync(ct);
            await db.PartyInvites
                .Where(i => i.FromId == me && i.ToId == other || i.FromId == other && i.ToId == me)
                .ExecuteDeleteAsync(ct);
            await tx.CommitAsync(ct);
        }

        FriendsChanged(me, other);
        await notifier.InvitesAsync(me, ct);
        await notifier.InvitesAsync(other, ct);
    }

    public Task UnblockAsync(Guid me, Guid other, CancellationToken ct) =>
        db.Blocks.Where(b => b.PlayerId == me && b.BlockedId == other).ExecuteDeleteAsync(ct);

    public async Task ReportAsync(
        Guid me, Guid? playerId, string? reason, string? comment, Guid? matchId, CancellationToken ct)
    {
        if (playerId is not { } target || !Reasons.Contains(reason) || comment?.Length > 500
            || comment?.Contains('\0') == true)
            throw ApiException.InvalidRequest();
        await RequireOtherAsync(me, target, ct);
        db.Reports.Add(new Report
        {
            Id = Guid.NewGuid(),
            ReporterId = me,
            TargetId = target,
            Reason = reason!,
            Comment = comment,
            MatchId = matchId,
            CreatedAt = clock.GetUtcNow().UtcDateTime,
        });
        await db.SaveChangesAsync(ct);
    }

    private async Task RequireOtherAsync(Guid me, Guid other, CancellationToken ct)
    {
        if (other == me)
            throw ApiException.InvalidRequest();
        if (!await db.Players.AnyAsync(p => p.Id == other, ct))
            throw ApiException.PlayerNotFound();
    }

    private Task<Friendship?> FindAsync(Guid me, Guid other, CancellationToken ct)
    {
        var (low, high) = Order(me, other);
        return db.Friendships.SingleOrDefaultAsync(f => f.LowId == low && f.HighId == high, ct);
    }

    private static (Guid Low, Guid High) Order(Guid a, Guid b) => a.CompareTo(b) < 0 ? (a, b) : (b, a);

    private void FriendsChanged(Guid a, Guid b)
    {
        hub.Send(a, new FriendsMessage());
        hub.Send(b, new FriendsMessage());
    }
}
