namespace Toybolt.Domain;

/// <summary>Un par de jugadores se guarda una sola vez, con el id menor primero.</summary>
public sealed class Friendship
{
    public Guid LowId { get; set; }
    public Guid HighId { get; set; }
    public Guid RequesterId { get; set; }
    public bool Accepted { get; set; }
    public DateTime CreatedAt { get; set; }
}

public sealed class Block
{
    public Guid PlayerId { get; set; }
    public Guid BlockedId { get; set; }
    public DateTime CreatedAt { get; set; }
}

public sealed class Report
{
    public Guid Id { get; set; }
    public Guid ReporterId { get; set; }
    public Guid TargetId { get; set; }
    public required string Reason { get; set; }
    public string? Comment { get; set; }
    public Guid? MatchId { get; set; }
    public DateTime CreatedAt { get; set; }
}

public static class PartyState
{
    public const string Menu = "menu";
    public const string Searching = "searching";
    public const string Starting = "starting";
}

/// <summary>Un grupo. "racing" no se guarda: se deduce de los jugadores de carreras activas.</summary>
public sealed class Party
{
    public const int MaxMembers = 8;
    public const int MaxParticipants = 16;
    public const int MaxPublicMembers = 4;

    public Guid Id { get; set; }
    public Guid LeaderId { get; set; }
    public string? Code { get; set; }
    public required string Privacy { get; set; }
    public required string Mode { get; set; }
    public required string Category { get; set; }
    public required string Track { get; set; }
    public int Laps { get; set; }
    public int Participants { get; set; }
    public int Protocol { get; set; }
    public long Revision { get; set; }
    public required string State { get; set; }
    public DateTime? SearchStartedAt { get; set; }
    public Guid? PendingMatchId { get; set; }
    public DateTime CreatedAt { get; set; }
}

public sealed class PartyMember
{
    public Guid PlayerId { get; set; }
    public Guid GroupId { get; set; }
    public bool Ready { get; set; }
    public DateTime JoinedAt { get; set; }
}

/// <summary>Invitación a un jugador (ToId) o por la tienda (TokenHash). Sirve una vez.</summary>
public sealed class PartyInvite
{
    public Guid Id { get; set; }
    public Guid GroupId { get; set; }
    public Guid FromId { get; set; }
    public Guid? ToId { get; set; }
    public string? TokenHash { get; set; }
    public DateTime ExpiresAt { get; set; }
}

public sealed class ChatMessage
{
    public Guid Id { get; set; }
    public Guid GroupId { get; set; }
    public Guid PlayerId { get; set; }
    public required string Text { get; set; }
    public DateTime SentAt { get; set; }
}
