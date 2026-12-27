using Microsoft.EntityFrameworkCore;
using Toybolt.Api.Data;
using Toybolt.Api.Store;
using Toybolt.Domain;

namespace Toybolt.Api.Orders;

/// <summary>
/// Único camino que cambia el estado de una orden según la tienda: lo usan confirm, el inicio de
/// sesión y el trabajo en segundo plano. Nunca hay una transacción de base abierta durante una
/// llamada a la tienda.
/// </summary>
public sealed class ReconciliationService(
    ToyboltDbContext db,
    IEnumerable<IStorePlatform> platforms,
    TimeProvider clock,
    ILogger<ReconciliationService> logger)
{
    /// <summary>Margen antes de dar por fallida una orden que la tienda no conoce.</summary>
    private static readonly TimeSpan MissingTransactionGrace = TimeSpan.FromMinutes(10);

    public IStorePlatform Platform(string provider) =>
        platforms.FirstOrDefault(platform => platform.Provider == provider)
        ?? throw new StoreUnavailableException($"La tienda '{provider}' no está activa.");

    /// <summary>Lleva una orden abierta al estado que indique la tienda.</summary>
    public async Task ReconcileOrderAsync(Guid orderId, CancellationToken ct)
    {
        var order = await db.Orders.AsNoTracking().SingleAsync(o => o.Id == orderId, ct);
        if (!order.IsOpen)
            return;

        var platform = Platform(order.Provider);
        var transaction = await platform.GetTransactionAsync(orderId, ct);
        if (transaction is null)
        {
            // Una orden pagada ya se cobró: se entrega aunque la tienda no la encuentre.
            if (order.Status == OrderStatus.Paid)
                await ApplyAsync(order, StoreTransactionStatus.Completed, null, ct);
            else if (clock.GetUtcNow().UtcDateTime - order.CreatedAt > MissingTransactionGrace)
                await ApplyAsync(order, null, null, ct);
            return;
        }

        await ApplyAsync(order, transaction.Status, transaction.Id, ct);
        if (transaction.Status == StoreTransactionStatus.Authorized)
        {
            var finalized = await platform.FinalizeTransactionAsync(orderId, ct);
            await ApplyAsync(order, finalized.Status, finalized.Id, ct);
        }
    }

    /// <summary>Órdenes abiertas y reembolsos; con jugador nulo, de todos. Un fallo no frena al resto.</summary>
    public async Task ReconcileAsync(Guid? playerId, CancellationToken ct)
    {
        var open = await db.Orders.AsNoTracking()
            .Where(o => (playerId == null || o.PlayerId == playerId)
                && (o.Status == OrderStatus.Created || o.Status == OrderStatus.Authorized || o.Status == OrderStatus.Paid))
            .OrderBy(o => o.CreatedAt)
            .Select(o => o.Id)
            .ToListAsync(ct);
        foreach (var orderId in open)
            await TryAsync(() => ReconcileOrderAsync(orderId, ct), orderId, ct);

        foreach (var platform in platforms)
        {
            try
            {
                var refunded = (await platform.ListRefundsAsync(ct)).ToList();
                var pending = await db.Orders.AsNoTracking()
                    .Where(o => refunded.Contains(o.Id) && o.Provider == platform.Provider
                        && o.Status != OrderStatus.Refunded && (playerId == null || o.PlayerId == playerId))
                    .ToListAsync(ct);
                foreach (var order in pending)
                    await TryAsync(() => ApplyAsync(order, StoreTransactionStatus.Refunded, null, ct), order.Id, ct);
            }
            catch (Exception e) when (!ct.IsCancellationRequested)
            {
                logger.LogWarning(e, "No se pudieron revisar los reembolsos de {Provider}.", platform.Provider);
            }
        }
    }

    private async Task TryAsync(Func<Task> action, Guid orderId, CancellationToken ct)
    {
        try
        {
            await action();
        }
        catch (Exception e) when (!ct.IsCancellationRequested)
        {
            db.ChangeTracker.Clear();
            logger.LogWarning(e, "No se pudo reconciliar la orden {OrderId}.", orderId);
        }
    }

    /// <summary>
    /// Aplica lo que dice la tienda (nulo: no conoce la transacción) con la fila del jugador
    /// bloqueada, releyendo la orden. Repetirlo no tiene efectos.
    /// </summary>
    private async Task ApplyAsync(
        Order snapshot, StoreTransactionStatus? storeStatus, string? transactionId, CancellationToken ct)
    {
        db.ChangeTracker.Clear();
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        await db.LockPlayerAsync(snapshot.PlayerId, ct);
        var order = await db.Orders.SingleAsync(o => o.Id == snapshot.Id, ct);
        var now = clock.GetUtcNow().UtcDateTime;
        var previousStatus = order.Status;
        order.StoreTransactionId ??= transactionId;

        switch (storeStatus)
        {
            case StoreTransactionStatus.Refunded when order.Status != OrderStatus.Refunded:
                var items = await db.Inventory.Where(i => i.OrderId == order.Id && i.RevokedAt == null).ToListAsync(ct);
                items.ForEach(item => item.RevokedAt = now);
                order.Status = OrderStatus.Refunded;
                order.RefundAcknowledged = false;
                break;
            case StoreTransactionStatus.Completed when order.IsOpen:
                // Cobro y entrega van en la misma transacción (RF-63).
                if (!await db.Inventory.AnyAsync(i => i.OrderId == order.Id, ct))
                {
                    db.Inventory.Add(new InventoryItem
                    {
                        Id = Guid.NewGuid(),
                        PlayerId = order.PlayerId,
                        ProductId = order.ProductId,
                        Origin = InventoryItem.PurchaseOrigin,
                        OrderId = order.Id,
                        GrantedAt = now,
                    });
                }

                order.Status = OrderStatus.Delivered;
                break;
            case StoreTransactionStatus.Authorized when order.Status == OrderStatus.Created:
                order.Status = OrderStatus.Authorized;
                break;
            case StoreTransactionStatus.Cancelled when order.Status is OrderStatus.Created or OrderStatus.Authorized:
                order.Status = OrderStatus.Cancelled;
                break;
            case null when order.Status is OrderStatus.Created or OrderStatus.Authorized:
                order.Status = OrderStatus.Failed;
                break;
        }

        if (order.Status != previousStatus)
            order.UpdatedAt = now;
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
        db.ChangeTracker.Clear();
    }
}

public sealed class ReconciliationWorker(
    IServiceScopeFactory scopes,
    TimeProvider clock,
    TimeSpan interval,
    ILogger<ReconciliationWorker> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        using var timer = new PeriodicTimer(interval, clock);
        while (await timer.WaitForNextTickAsync(stoppingToken))
        {
            try
            {
                await using var scope = scopes.CreateAsyncScope();
                await scope.ServiceProvider.GetRequiredService<ReconciliationService>()
                    .ReconcileAsync(null, stoppingToken);
            }
            catch (Exception e) when (!stoppingToken.IsCancellationRequested)
            {
                logger.LogError(e, "Falló la reconciliación en segundo plano.");
            }
        }
    }
}
