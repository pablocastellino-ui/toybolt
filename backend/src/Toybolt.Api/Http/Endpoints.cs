using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using Toybolt.Api.Auth;
using Toybolt.Api.Data;
using Toybolt.Api.Orders;
using Toybolt.Api.Store;

namespace Toybolt.Api.Http;

public sealed record LoginRequest(string? Ticket);

public sealed record RefreshRequest(string? RefreshToken);

public sealed record OrderRequest(string? ProductId);

public static class Endpoints
{
    public const string AuthRateLimit = "auth";

    public static void MapToyboltEndpoints(this WebApplication app, IReadOnlySet<string> fakeStores)
    {
        app.MapGet("/health", async (ToyboltDbContext db, CancellationToken ct) =>
            await db.Database.CanConnectAsync(ct)
                ? Results.Ok(new { status = "healthy" })
                : Results.Json(new { status = "degraded" }, statusCode: 503));

        var auth = app.MapGroup("/v1/auth").RequireRateLimiting(AuthRateLimit);
        foreach (var (provider, _) in FakeStorePlatform.All)
        {
            auth.MapPost("/" + provider, async (
                LoginRequest request, AuthService sessions, IEnumerable<IStorePlatform> platforms,
                CancellationToken ct) =>
            {
                if (!fakeStores.Contains(provider))
                    throw ApiException.NotFound();
                var platform = platforms.Single(p => p.Provider == provider);
                return await sessions.LoginAsync(platform, Required(request.Ticket), ct);
            });
        }

        auth.MapPost("/refresh", (RefreshRequest request, AuthService sessions, CancellationToken ct) =>
            sessions.RefreshAsync(Required(request.RefreshToken), ct));

        var v1 = app.MapGroup("/v1").RequireAuthorization();

        v1.MapGet("/profile", async (ClaimsPrincipal user, ToyboltDbContext db, CancellationToken ct) =>
        {
            var id = PlayerId(user);
            var player = await db.Players.AsNoTracking().SingleOrDefaultAsync(p => p.Id == id, ct)
                ?? throw ApiException.Unauthorized();
            return new ProfileDto(player.Id, player.DisplayName, Provider(user), player.FriendCode);
        });

        v1.MapGet("/inventory", async (ClaimsPrincipal user, ToyboltDbContext db, CancellationToken ct) =>
        {
            var id = PlayerId(user);
            var items = await db.Inventory
                .Where(i => i.PlayerId == id && i.RevokedAt == null)
                .OrderBy(i => i.GrantedAt)
                .Select(i => new { i.ProductId, i.OrderId, i.GrantedAt })
                .ToListAsync(ct);
            return new { items };
        });

        v1.MapGet("/store", async (ClaimsPrincipal user, ToyboltDbContext db, CancellationToken ct) =>
        {
            var id = PlayerId(user);
            var owned = await db.Inventory
                .Where(i => i.PlayerId == id && i.RevokedAt == null)
                .Select(i => i.ProductId)
                .ToListAsync(ct);
            return new
            {
                products = Catalog.Products.Select(p => new
                {
                    p.Id,
                    p.Name,
                    p.Description,
                    p.AmountMinor,
                    p.Currency,
                    Owned = owned.Contains(p.Id),
                }),
            };
        });

        v1.MapPost("/store/orders", async (
            OrderRequest request, HttpRequest http, ClaimsPrincipal user, OrderService orders, CancellationToken ct) =>
        {
            var key = http.Headers["Idempotency-Key"].ToString();
            if (key.Length is < 1 or > 64)
                throw ApiException.InvalidRequest();
            var (order, created) = await orders.CreateAsync(
                PlayerId(user), Provider(user), Required(request.ProductId), key, ct);
            return Results.Json(order, statusCode: created ? 201 : 200);
        });

        v1.MapGet("/store/orders", async (ClaimsPrincipal user, OrderService orders, CancellationToken ct) =>
            new { orders = await orders.ListAsync(PlayerId(user), ct) });

        v1.MapPost("/store/orders/{id:guid}/confirm",
            (Guid id, ClaimsPrincipal user, OrderService orders, CancellationToken ct) =>
                orders.ConfirmAsync(PlayerId(user), id, ct));

        v1.MapPost("/store/orders/{id:guid}/acknowledge",
            async (Guid id, ClaimsPrincipal user, OrderService orders, CancellationToken ct) =>
            {
                await orders.AcknowledgeAsync(PlayerId(user), id, ct);
                return Results.NoContent();
            });
    }

    private static string Required(string? value) =>
        string.IsNullOrWhiteSpace(value) ? throw ApiException.InvalidRequest() : value;

    internal static Guid PlayerId(this ClaimsPrincipal user) =>
        Guid.TryParse(user.FindFirstValue("sub"), out var id) ? id : throw ApiException.Unauthorized();

    private static string Provider(ClaimsPrincipal user) =>
        user.FindFirstValue(JwtSettings.ProviderClaim) ?? throw ApiException.Unauthorized();
}
