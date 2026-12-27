using Microsoft.EntityFrameworkCore;
using Toybolt.Api.Data;
using Toybolt.Api.Http;
using Toybolt.Api.Store;
using Toybolt.Domain;

namespace Toybolt.Api.Orders;

public sealed record OrderDto(
    Guid Id, string ProductId, string ProductName, int AmountMinor, string Currency, string Status,
    string? StoreTransactionId, DateTime CreatedAt, DateTime UpdatedAt, bool NoticePending)
{
    public static OrderDto From(Order order) => new(
        order.Id, order.ProductId, order.ProductName, order.AmountMinor, order.Currency,
        order.Status.ToString().ToLowerInvariant(), order.StoreTransactionId, order.CreatedAt, order.UpdatedAt,
        order.Status == OrderStatus.Refunded && !order.RefundAcknowledged);
}

public sealed class OrderService(ToyboltDbContext db, ReconciliationService reconciliation, TimeProvider clock)
{
    public async Task<(OrderDto Order, bool Created)> CreateAsync(
        Guid playerId, string provider, string productId, string idempotencyKey, CancellationToken ct)
    {
        var platform = reconciliation.Platform(provider);
        var (order, created) = await SaveAsync(playerId, provider, productId, idempotencyKey, ct);

        // La orden ya está guardada: si la tienda falla aquí, repetir el pedido completa la apertura.
        if (order is { Status: OrderStatus.Created, StoreTransactionId: null })
        {
            var userId = await db.Identities
                .Where(i => i.PlayerId == playerId && i.Provider == provider)
                .Select(i => i.ExternalId)
                .FirstAsync(ct);
            var transaction = await platform.CreateTransactionAsync(
                new(order.Id, userId, order.ProductId, order.ProductName, order.AmountMinor, order.Currency), ct);
            var now = clock.GetUtcNow().UtcDateTime;
            await db.Orders
                .Where(o => o.Id == order.Id && o.StoreTransactionId == null)
                .ExecuteUpdateAsync(set => set
                    .SetProperty(o => o.StoreTransactionId, transaction.Id)
                    .SetProperty(o => o.UpdatedAt, now), ct);
        }

        return (await GetAsync(playerId, order.Id, ct), created);
    }

    private async Task<(Order Order, bool Created)> SaveAsync(
        Guid playerId, string provider, string productId, string idempotencyKey, CancellationToken ct)
    {
        var product = Catalog.Find(productId) ?? throw ApiException.ProductNotFound();
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        await db.LockPlayerAsync(playerId, ct);

        var mine = db.Orders.AsNoTracking().Where(o => o.PlayerId == playerId);
        var sameKey = await mine.SingleOrDefaultAsync(o => o.IdempotencyKey == idempotencyKey, ct);
        if (sameKey is not null)
            return sameKey.ProductId == productId ? (sameKey, false) : throw ApiException.IdempotencyConflict();

        if (await db.Inventory.AnyAsync(
            i => i.PlayerId == playerId && i.ProductId == productId && i.RevokedAt == null, ct))
            throw ApiException.AlreadyOwned();

        var open = await mine.SingleOrDefaultAsync(o => o.ProductId == productId
            && (o.Status == OrderStatus.Created || o.Status == OrderStatus.Authorized || o.Status == OrderStatus.Paid), ct);
        if (open is not null)
            return (open, false);

        var now = clock.GetUtcNow().UtcDateTime;
        var order = new Order
        {
            Id = Guid.NewGuid(),
            PlayerId = playerId,
            Provider = provider,
            ProductId = product.Id,
            ProductName = product.Name,
            AmountMinor = product.AmountMinor,
            Currency = product.Currency,
            IdempotencyKey = idempotencyKey,
            Status = OrderStatus.Created,
            CreatedAt = now,
            UpdatedAt = now,
        };
        db.Orders.Add(order);
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
        return (order, true);
    }

    public async Task<OrderDto> ConfirmAsync(Guid playerId, Guid orderId, CancellationToken ct)
    {
        await GetAsync(playerId, orderId, ct);
        await reconciliation.ReconcileOrderAsync(orderId, ct);
        return await GetAsync(playerId, orderId, ct);
    }

    public async Task<IReadOnlyList<OrderDto>> ListAsync(Guid playerId, CancellationToken ct)
    {
        var orders = await db.Orders.AsNoTracking()
            .Where(o => o.PlayerId == playerId)
            .OrderByDescending(o => o.CreatedAt)
            .ToListAsync(ct);
        return orders.ConvertAll(OrderDto.From);
    }

    public async Task AcknowledgeAsync(Guid playerId, Guid orderId, CancellationToken ct)
    {
        await GetAsync(playerId, orderId, ct);
        await db.Orders
            .Where(o => o.Id == orderId && o.Status == OrderStatus.Refunded)
            .ExecuteUpdateAsync(set => set.SetProperty(o => o.RefundAcknowledged, true), ct);
    }

    /// <summary>Una orden ajena se trata como inexistente.</summary>
    private async Task<OrderDto> GetAsync(Guid playerId, Guid orderId, CancellationToken ct)
    {
        var order = await db.Orders.AsNoTracking()
            .SingleOrDefaultAsync(o => o.Id == orderId && o.PlayerId == playerId, ct);
        return order is null ? throw ApiException.OrderNotFound() : OrderDto.From(order);
    }
}
