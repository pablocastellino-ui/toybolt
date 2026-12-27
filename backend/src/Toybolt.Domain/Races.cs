namespace Toybolt.Domain;

public static class RaceStatus
{
    public const string Starting = "starting";
    public const string Running = "running";
    public const string Finished = "finished";
    public const string Abandoned = "abandoned";
    public const string Failed = "failed";
    /// <summary>Se canceló durante el lanzamiento.</summary>
    public const string Aborted = "aborted";
}

public sealed class Race
{
    public Guid Id { get; set; }
    public required string Mode { get; set; }
    public required string Category { get; set; }
    public required string Track { get; set; }
    public int Laps { get; set; }
    public int Participants { get; set; }
    public int Protocol { get; set; }
    public required string Status { get; set; }
    public string? Host { get; set; }
    public int Port { get; set; }
    public string? Certificate { get; set; }
    /// <summary>Solo mientras la carrera está activa.</summary>
    public byte[]? TicketKey { get; set; }
    public DateTime CreatedAt { get; set; }
    public DateTime? StartedAt { get; set; }
    public DateTime? EndedAt { get; set; }
}

public sealed class RacePlayer
{
    public Guid MatchId { get; set; }
    public Guid PlayerId { get; set; }
    public int Seat { get; set; }
    /// <summary>Sigue en la carrera.</summary>
    public bool Active { get; set; }
    /// <summary>Nulo mientras no se sabe: finished, left o disconnected.</summary>
    public string? Status { get; set; }
    public int? Position { get; set; }
    public int? FinishTick { get; set; }
    public DateTime? GoneAt { get; set; }
}

public sealed class Rating
{
    public const double DefaultMu = 25;
    public const double DefaultSigma = 25.0 / 3;

    public Guid PlayerId { get; set; }
    public required string Category { get; set; }
    public double Mu { get; set; }
    public double Sigma { get; set; }
}
