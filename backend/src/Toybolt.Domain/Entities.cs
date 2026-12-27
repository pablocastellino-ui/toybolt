namespace Toybolt.Domain;

public sealed class Player
{
    public Guid Id { get; set; }
    public required string DisplayName { get; set; }
    public required string FriendCode { get; set; }
    public DateTime CreatedAt { get; set; }
}

public sealed class Identity
{
    public Guid Id { get; set; }
    public Guid PlayerId { get; set; }
    public required string Provider { get; set; }
    public required string ExternalId { get; set; }
}

/// <summary>Solo se guarda el hash. Cada uso la cambia por otra de la misma familia.</summary>
public sealed class RefreshToken
{
    public required string Hash { get; set; }
    public Guid Family { get; set; }
    public Guid PlayerId { get; set; }
    public required string Provider { get; set; }
    public DateTime ExpiresAt { get; set; }
    public DateTime? UsedAt { get; set; }
    public DateTime? RevokedAt { get; set; }
}

public enum OrderStatus
{
    Created,
    Authorized,
    Paid,
    Delivered,
    Refunded,
    Cancelled,
    Failed,
}

public sealed class Order
{
    public Guid Id { get; set; }
    public Guid PlayerId { get; set; }
    public required string Provider { get; set; }
    public required string ProductId { get; set; }
    public required string ProductName { get; set; }
    public int AmountMinor { get; set; }
    public required string Currency { get; set; }
    public required string IdempotencyKey { get; set; }
    public string? StoreTransactionId { get; set; }
    public OrderStatus Status { get; set; }
    public DateTime CreatedAt { get; set; }
    public DateTime UpdatedAt { get; set; }
    public bool RefundAcknowledged { get; set; }

    public bool IsOpen => Status is OrderStatus.Created or OrderStatus.Authorized or OrderStatus.Paid;
}

public sealed class InventoryItem
{
    public const string PurchaseOrigin = "purchase";

    public Guid Id { get; set; }
    public Guid PlayerId { get; set; }
    public required string ProductId { get; set; }
    public required string Origin { get; set; }
    public Guid OrderId { get; set; }
    public DateTime GrantedAt { get; set; }
    public DateTime? RevokedAt { get; set; }
}
