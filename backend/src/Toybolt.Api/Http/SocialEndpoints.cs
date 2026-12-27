using System.Net.WebSockets;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Toybolt.Api.Data;
using Toybolt.Api.Groups;
using Toybolt.Api.Matches;
using Toybolt.Api.Realtime;
using Toybolt.Api.Social;

namespace Toybolt.Api.Http;

public sealed record FriendRequest(string? FriendCode, Guid? PlayerId);

public sealed record ReportRequest(Guid? PlayerId, string? Reason, string? Comment, Guid? MatchId);

public sealed record ReadyRequest(bool? Ready);

public sealed record PlayerRequest(Guid? PlayerId);

public sealed record ChatRequest(string? Text);

public sealed record GoneRequest(string? Status);

public static class SocialEndpoints
{
    private const string ProtocolHeader = "X-Toybolt-Protocol";
    private const string KeyHeader = "X-Internal-Key";

    public static void MapSocialEndpoints(this WebApplication app)
    {
        var v1 = app.MapGroup("/v1").RequireAuthorization();
        MapFriends(v1);
        MapGroups(v1.MapGroup("/groups").AddEndpointFilter(async (context, next) =>
        {
            Protocol(context.HttpContext);
            return await next(context);
        }));

        v1.MapGet("/matches/current", async (ClaimsPrincipal user, MatchService matches, CancellationToken ct) =>
            new { match = await matches.CurrentAsync(user.PlayerId(), ct) });
        v1.MapPost("/matches/{id:guid}/ticket",
            async (Guid id, ClaimsPrincipal user, MatchService matches, CancellationToken ct) =>
                new { ticket = await matches.TicketAsync(user.PlayerId(), id, ct) });

        v1.MapGet("/ws", WebSocketAsync);
    }

    /// <summary>Lo que avisa el GameHost. Sin clave configurada, nadie pasa.</summary>
    public static void MapInternalEndpoints(this WebApplication app, string? key)
    {
        var expected = key is null ? null : SHA256.HashData(Encoding.UTF8.GetBytes(key));
        var matches = app.MapGroup("/internal/matches/{id:guid}").AddEndpointFilter(async (context, next) =>
        {
            var given = SHA256.HashData(Encoding.UTF8.GetBytes(context.HttpContext.Request.Headers[KeyHeader].ToString()));
            return expected is not null && CryptographicOperations.FixedTimeEquals(given, expected)
                ? await next(context)
                : throw ApiException.Unauthorized();
        });
        matches.MapPost("/players/{seat:int}/gone",
            async (Guid id, int seat, GoneRequest request, MatchService service, CancellationToken ct) =>
            {
                await service.GoneAsync(id, seat, request.Status, ct);
                return Results.NoContent();
            });
        matches.MapPost("/result", async (Guid id, ResultRequest request, MatchService service, CancellationToken ct) =>
        {
            await service.ResultAsync(id, request, ct);
            return Results.NoContent();
        });
    }

    private static void MapFriends(RouteGroupBuilder v1)
    {
        v1.MapGet("/friends",
            (HttpRequest http, ClaimsPrincipal user, SocialService social, CancellationToken ct) =>
                social.ListAsync(user.PlayerId(),
                    int.TryParse(http.Headers[ProtocolHeader], out var protocol) ? protocol : null, ct));
        v1.MapPost("/friends/requests",
            async (FriendRequest request, ClaimsPrincipal user, SocialService social, CancellationToken ct) =>
            {
                await social.RequestAsync(user.PlayerId(), request.FriendCode, request.PlayerId, ct);
                return Results.NoContent();
            });
        v1.MapPost("/friends/{playerId:guid}/accept",
            async (Guid playerId, ClaimsPrincipal user, SocialService social, CancellationToken ct) =>
            {
                await social.AcceptAsync(user.PlayerId(), playerId, ct);
                return Results.NoContent();
            });
        v1.MapDelete("/friends/{playerId:guid}",
            async (Guid playerId, ClaimsPrincipal user, SocialService social, CancellationToken ct) =>
            {
                await social.RemoveAsync(user.PlayerId(), playerId, ct);
                return Results.NoContent();
            });
        v1.MapGet("/blocks", async (ClaimsPrincipal user, SocialService social, CancellationToken ct) =>
            new { players = await social.BlocksAsync(user.PlayerId(), ct) });
        v1.MapPut("/blocks/{playerId:guid}",
            async (Guid playerId, ClaimsPrincipal user, SocialService social, CancellationToken ct) =>
            {
                await social.BlockAsync(user.PlayerId(), playerId, ct);
                return Results.NoContent();
            });
        v1.MapDelete("/blocks/{playerId:guid}",
            async (Guid playerId, ClaimsPrincipal user, SocialService social, CancellationToken ct) =>
            {
                await social.UnblockAsync(user.PlayerId(), playerId, ct);
                return Results.NoContent();
            });
        v1.MapPost("/reports",
            async (ReportRequest r, ClaimsPrincipal user, SocialService social, CancellationToken ct) =>
            {
                await social.ReportAsync(user.PlayerId(), r.PlayerId, r.Reason, r.Comment, r.MatchId, ct);
                return Results.NoContent();
            });
    }

    private static void MapGroups(RouteGroupBuilder groups)
    {
        groups.MapPost("", async (HttpContext http, ClaimsPrincipal user, GroupService service, CancellationToken ct) =>
            Results.Json(await service.CreateAsync(user.PlayerId(), Protocol(http), ct), statusCode: 201));
        groups.MapGet("/current", async (ClaimsPrincipal user, Notifier notifier, CancellationToken ct) =>
            new { group = await notifier.GroupOfAsync(user.PlayerId(), ct) });
        groups.MapPost("/join",
            (JoinRequest request, HttpContext http, ClaimsPrincipal user, GroupService service, CancellationToken ct) =>
                service.JoinAsync(user.PlayerId(), Protocol(http), request, ct));
        groups.MapPost("/leave", async (ClaimsPrincipal user, GroupService service, CancellationToken ct) =>
        {
            await service.LeaveAsync(user.PlayerId(), ct);
            return Results.NoContent();
        });
        groups.MapPut("/ready",
            async (ReadyRequest request, ClaimsPrincipal user, GroupService service, CancellationToken ct) =>
            {
                await service.ReadyAsync(user.PlayerId(), request.Ready ?? throw ApiException.InvalidRequest(), ct);
                return Results.NoContent();
            });
        groups.MapPut("/settings",
            (SettingsRequest request, ClaimsPrincipal user, GroupService service, CancellationToken ct) =>
                service.SettingsAsync(user.PlayerId(), request, ct));
        groups.MapPost("/leader",
            async (PlayerRequest request, ClaimsPrincipal user, GroupService service, CancellationToken ct) =>
            {
                await service.TransferAsync(user.PlayerId(), Target(request), ct);
                return Results.NoContent();
            });
        groups.MapPost("/kick",
            async (PlayerRequest request, ClaimsPrincipal user, GroupService service, CancellationToken ct) =>
            {
                await service.KickAsync(user.PlayerId(), Target(request), ct);
                return Results.NoContent();
            });
        groups.MapPost("/invites",
            async (PlayerRequest request, ClaimsPrincipal user, GroupService service, CancellationToken ct) =>
            {
                await service.InviteAsync(user.PlayerId(), Target(request), ct);
                return Results.NoContent();
            });
        groups.MapDelete("/invites/{id:guid}",
            async (Guid id, ClaimsPrincipal user, GroupService service, CancellationToken ct) =>
            {
                await service.DeclineAsync(user.PlayerId(), id, ct);
                return Results.NoContent();
            });
        groups.MapPost("/invite-tokens", async (ClaimsPrincipal user, GroupService service, CancellationToken ct) =>
            Results.Json(new { token = await service.InviteTokenAsync(user.PlayerId(), ct) }, statusCode: 201));
        groups.MapPost("/messages",
            async (ChatRequest request, ClaimsPrincipal user, GroupService service, CancellationToken ct) =>
            {
                await service.ChatAsync(user.PlayerId(), request.Text, ct);
                return Results.NoContent();
            });
        groups.MapPost("/start", async (ClaimsPrincipal user, GroupService service, CancellationToken ct) =>
        {
            await service.StartAsync(user.PlayerId(), ct);
            return Results.StatusCode(202);
        });
        groups.MapPost("/cancel", async (ClaimsPrincipal user, GroupService service, CancellationToken ct) =>
        {
            await service.CancelAsync(user.PlayerId(), ct);
            return Results.NoContent();
        });
    }

    private static async Task WebSocketAsync(
        HttpContext http, ClaimsPrincipal user, Hub hub, IServiceScopeFactory scopes, IHostApplicationLifetime lifetime)
    {
        Protocol(http);
        var id = user.PlayerId();
        await using (var scope = scopes.CreateAsyncScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<ToyboltDbContext>();
            if (!await db.Players.AnyAsync(p => p.Id == id, http.RequestAborted))
                throw ApiException.Unauthorized();
        }

        if (!http.WebSockets.IsWebSocketRequest)
            throw ApiException.InvalidRequest();

        using var socket = await http.WebSockets.AcceptWebSocketAsync();
        var connection = new ClientConnection(socket);
        var cameOnline = hub.Add(id, connection);
        try
        {
            // Ámbitos cortos: la conexión no retiene ninguno de base de datos.
            await connection.RunAsync(async () =>
            {
                await using var scope = scopes.CreateAsyncScope();
                var services = scope.ServiceProvider;
                var ct = lifetime.ApplicationStopping;
                if (cameOnline)
                    await AnnounceAsync(services, hub, id, ct);
                var notifier = services.GetRequiredService<Notifier>();
                return new StateMessage(
                    await notifier.GroupOfAsync(id, ct),
                    await notifier.ListInvitesAsync(id, ct),
                    await services.GetRequiredService<MatchService>().CurrentAsync(id, ct));
            }, http.RequestAborted);
        }
        finally
        {
            hub.Remove(id, connection);
        }
    }

    private static async Task AnnounceAsync(IServiceProvider services, Hub hub, Guid id, CancellationToken ct)
    {
        await services.GetRequiredService<GroupService>().PresenceChangedAsync(id, ct);
        var friends = await services.GetRequiredService<ToyboltDbContext>().Friendships.AsNoTracking()
            .Where(f => f.Accepted && (f.LowId == id || f.HighId == id))
            .Select(f => f.LowId == id ? f.HighId : f.LowId)
            .ToListAsync(ct);
        friends.ForEach(friend => hub.Send(friend, new FriendsMessage()));
    }

    private static int Protocol(HttpContext http) =>
        int.TryParse(http.Request.Headers[ProtocolHeader], out var protocol) && protocol > 0
            ? protocol
            : throw ApiException.InvalidRequest();

    private static Guid Target(PlayerRequest request) => request.PlayerId ?? throw ApiException.InvalidRequest();
}
