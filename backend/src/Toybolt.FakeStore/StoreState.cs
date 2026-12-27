using System.Buffers.Text;
using System.Security.Cryptography;

namespace Toybolt.FakeStore;

public sealed record User(string Id, string DisplayName);

public sealed record Invite(string Id, string FromUserId, string ToUserId, string Connect, DateTimeOffset ExpiresAt);

public sealed class Transaction
{
    public required string Id { get; init; }
    public required Guid OrderId { get; init; }
    public required string UserId { get; init; }
    public required string ProductName { get; init; }
    public required int AmountMinor { get; init; }
    public required string Currency { get; init; }
    public string Status { get; set; } = "pending";
}

/// <summary>Todo en memoria. Quien lo usa toma <see cref="Gate"/> durante cada pedido.</summary>
public sealed class StoreState(TimeProvider clock)
{
    private static readonly TimeSpan TicketLifetime = TimeSpan.FromMinutes(2);
    private static readonly TimeSpan InviteLifetime = TimeSpan.FromMinutes(5);
    private static readonly TimeSpan OnlineWindow = TimeSpan.FromSeconds(10);

    public static IReadOnlyList<User> Users { get; } = [new("ana", "Ana"), new("beto", "Beto"), new("carla", "Carla")];

    private readonly Dictionary<string, string> _sdkTokens = [];
    private readonly Dictionary<string, DateTimeOffset> _lastSeen = [];
    private readonly Dictionary<string, (string UserId, DateTimeOffset ExpiresAt)> _tickets = [];
    private readonly List<Invite> _invites = [];

    public Lock Gate { get; } = new();

    public Dictionary<Guid, Transaction> Transactions { get; } = [];

    public static User? FindUser(string? id) => Users.FirstOrDefault(user => user.Id == id);

    private static string Secret() => Base64Url.EncodeToString(RandomNumberGenerator.GetBytes(24));

    public string SignIn(User user)
    {
        var token = Secret();
        _sdkTokens[token] = user.Id;
        _lastSeen[user.Id] = clock.GetUtcNow();
        return token;
    }

    /// <summary>Usuario del token; además lo marca como conectado.</summary>
    public User? Authenticate(string token)
    {
        if (!_sdkTokens.TryGetValue(token, out var userId))
            return null;
        _lastSeen[userId] = clock.GetUtcNow();
        return FindUser(userId);
    }

    public bool IsOnline(string userId) =>
        _lastSeen.TryGetValue(userId, out var seen) && clock.GetUtcNow() - seen <= OnlineWindow;

    public string IssueTicket(User user)
    {
        var ticket = Secret();
        _tickets[ticket] = (user.Id, clock.GetUtcNow() + TicketLifetime);
        return ticket;
    }

    /// <summary>Un solo uso.</summary>
    public User? ConsumeTicket(string ticket) =>
        _tickets.Remove(ticket, out var entry) && clock.GetUtcNow() < entry.ExpiresAt ? FindUser(entry.UserId) : null;

    public Invite AddInvite(User from, User to, string connect)
    {
        var invite = new Invite(
            Guid.NewGuid().ToString(), from.Id, to.Id, connect, clock.GetUtcNow() + InviteLifetime);
        _invites.Add(invite);
        return invite;
    }

    public IEnumerable<Invite> InvitesFor(User user)
    {
        _invites.RemoveAll(invite => invite.ExpiresAt <= clock.GetUtcNow());
        return _invites.Where(invite => invite.ToUserId == user.Id);
    }

    public void RemoveInvite(User recipient, string id) =>
        _invites.RemoveAll(invite => invite.Id == id && invite.ToUserId == recipient.Id);
}
