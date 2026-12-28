namespace Toybolt.GameHost;

public sealed record MatchRequest(
    Guid MatchId, string? Category, string? Track, int Laps, int Participants, int Players, string? TicketKey)
{
    public bool IsValid => MatchId != Guid.Empty
        && Category is "ground" or "air" or "space"
        && Track is { Length: > 0 and <= 64 } && Track.All(c => char.IsAsciiLetterOrDigit(c) || c == '_')
        && Laps is >= 1 and <= 10
        && Participants is >= 2 and <= 16
        && Players >= 1 && Players <= Participants
        && TicketKey is { Length: 64 } && TicketKey.All(char.IsAsciiHexDigit);
}

public sealed record Hosted(string Host, int Port, string Certificate);

public sealed record SeatReport(int Seat, int Position, int FinishTick, string Status);

public sealed record GoneReport(string Status);

public sealed record ResultReport(string Outcome, IReadOnlyList<SeatReport> Players);
