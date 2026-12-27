using Toybolt.Api.Groups;
using Toybolt.Api.Matches;

namespace Toybolt.Api.Realtime;

/// <summary>Mensajes del servidor por el WebSocket. Todos llevan `type`.</summary>
public abstract record Message(string Type);

public sealed record StateMessage(GroupDto? Group, IReadOnlyList<InviteDto> Invites, MatchDto? Match)
    : Message("state");

public sealed record GroupMessage(GroupDto? Group, string? Reason = null) : Message("group");

public sealed record InvitesMessage(IReadOnlyList<InviteDto> Invites) : Message("invites");

public sealed record FriendsMessage() : Message("friends");

public sealed record ChatDelivery(Guid PlayerId, string DisplayName, string Text, DateTime SentAt) : Message("chat");

public sealed record SearchMessage(string Status, string? Reason = null) : Message("search");

public sealed record MatchMessage(MatchDto Match) : Message("match");

public sealed record ResultMessage(Guid MatchId, string Outcome, IReadOnlyList<SeatResult> Players)
    : Message("result");
