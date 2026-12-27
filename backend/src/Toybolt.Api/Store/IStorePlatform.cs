namespace Toybolt.Api.Store;

public sealed record StoreUser(string UserId, string DisplayName);

public enum StoreTransactionStatus
{
    Pending,
    Authorized,
    Completed,
    Cancelled,
    Refunded,
}

public sealed record StoreTransaction(string Id, Guid OrderId, StoreTransactionStatus Status);

public sealed record StoreTransactionRequest(
    Guid OrderId, string UserId, string ProductId, string ProductName, int AmountMinor, string Currency);

/// <summary>La tienda no respondió o respondió algo inesperado.</summary>
public sealed class StoreUnavailableException(string message, Exception? inner = null) : Exception(message, inner);

/// <summary>Lo que el backend necesita de una tienda. Las órdenes se identifican con su id propio.</summary>
public interface IStorePlatform
{
    string Provider { get; }

    /// <summary>Null si el ticket no es válido.</summary>
    Task<StoreUser?> VerifyTicketAsync(string ticket, CancellationToken ct);

    /// <summary>Repetir el mismo id de orden devuelve la transacción existente.</summary>
    Task<StoreTransaction> CreateTransactionAsync(StoreTransactionRequest request, CancellationToken ct);

    /// <summary>Null si la tienda no conoce la orden.</summary>
    Task<StoreTransaction?> GetTransactionAsync(Guid orderId, CancellationToken ct);

    Task<StoreTransaction> FinalizeTransactionAsync(Guid orderId, CancellationToken ct);

    Task<IReadOnlyList<Guid>> ListRefundsAsync(CancellationToken ct);
}
