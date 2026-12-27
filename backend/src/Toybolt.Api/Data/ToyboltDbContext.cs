using System.Text.RegularExpressions;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;
using Toybolt.Domain;

namespace Toybolt.Api.Data;

public sealed partial class ToyboltDbContext(DbContextOptions<ToyboltDbContext> options) : DbContext(options)
{
    public DbSet<Player> Players => Set<Player>();
    public DbSet<Identity> Identities => Set<Identity>();
    public DbSet<RefreshToken> RefreshTokens => Set<RefreshToken>();
    public DbSet<Order> Orders => Set<Order>();
    public DbSet<InventoryItem> Inventory => Set<InventoryItem>();

    /// <summary>
    /// Bloquea la fila del jugador hasta el fin de la transacción en curso. Serializa compras,
    /// entregas y renovaciones de un mismo jugador.
    /// </summary>
    public Task LockPlayerAsync(Guid playerId, CancellationToken ct) =>
        Database.ExecuteSqlAsync($"SELECT 1 FROM players WHERE id = {playerId} FOR UPDATE", ct);

    protected override void OnModelCreating(ModelBuilder model)
    {
        model.Entity<Player>(e => e.ToTable("players"));

        model.Entity<Identity>(e =>
        {
            e.ToTable("identities");
            e.HasOne<Player>().WithMany().HasForeignKey(x => x.PlayerId);
            e.HasIndex(x => new { x.Provider, x.ExternalId }).IsUnique();
        });

        model.Entity<RefreshToken>(e =>
        {
            e.ToTable("refresh_tokens");
            e.HasKey(x => x.Hash);
            e.HasOne<Player>().WithMany().HasForeignKey(x => x.PlayerId);
            e.HasIndex(x => x.Family);
        });

        model.Entity<Order>(e =>
        {
            e.ToTable("orders");
            e.HasOne<Player>().WithMany().HasForeignKey(x => x.PlayerId);
            e.Property(x => x.IdempotencyKey).HasMaxLength(64);
            e.Property(x => x.Status).HasConversion(
                status => status.ToString().ToLowerInvariant(),
                text => Enum.Parse<OrderStatus>(text, true));
            e.HasIndex(x => new { x.PlayerId, x.IdempotencyKey }).IsUnique();
            e.HasIndex(x => new { x.PlayerId, x.ProductId })
                .IsUnique()
                .HasDatabaseName("ix_orders_open")
                .HasFilter("status IN ('created', 'authorized', 'paid')");
            e.HasIndex(x => x.Status);
        });

        model.Entity<InventoryItem>(e =>
        {
            e.ToTable("inventory");
            e.HasOne<Player>().WithMany().HasForeignKey(x => x.PlayerId);
            e.HasOne<Order>().WithMany().HasForeignKey(x => x.OrderId);
            e.HasIndex(x => new { x.PlayerId, x.ProductId, x.Origin, x.OrderId }).IsUnique();
        });

        // Columnas en snake_case.
        foreach (var property in model.Model.GetEntityTypes().SelectMany(type => type.GetProperties()))
            property.SetColumnName(WordStart().Replace(property.Name, "_").ToLowerInvariant());
    }

    [GeneratedRegex("(?<=[a-z0-9])(?=[A-Z])")]
    private static partial Regex WordStart();
}

/// <summary>Solo para generar migraciones; no abre ninguna conexión.</summary>
public sealed class DesignTimeDbContextFactory : IDesignTimeDbContextFactory<ToyboltDbContext>
{
    public ToyboltDbContext CreateDbContext(string[] args) =>
        new(new DbContextOptionsBuilder<ToyboltDbContext>()
            .UseNpgsql("Host=localhost;Database=toybolt_design")
            .Options);
}
