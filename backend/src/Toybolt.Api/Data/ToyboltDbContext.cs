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
    public DbSet<Friendship> Friendships => Set<Friendship>();
    public DbSet<Block> Blocks => Set<Block>();
    public DbSet<Report> Reports => Set<Report>();
    public DbSet<Party> Parties => Set<Party>();
    public DbSet<PartyMember> PartyMembers => Set<PartyMember>();
    public DbSet<PartyInvite> PartyInvites => Set<PartyInvite>();
    public DbSet<ChatMessage> ChatMessages => Set<ChatMessage>();
    public DbSet<Race> Races => Set<Race>();
    public DbSet<RacePlayer> RacePlayers => Set<RacePlayer>();
    public DbSet<Rating> Ratings => Set<Rating>();

    /// <summary>
    /// Bloquea la fila del jugador hasta el fin de la transacción en curso. Serializa compras,
    /// entregas y renovaciones de un mismo jugador.
    /// </summary>
    public Task LockPlayerAsync(Guid playerId, CancellationToken ct) =>
        Database.ExecuteSqlAsync($"SELECT 1 FROM players WHERE id = {playerId} FOR UPDATE", ct);

    // Orden de bloqueos, igual en todo el código para no provocar interbloqueos:
    //   1. filas de `groups`, de menor a mayor id;
    //   2. la fila de `matches` (una sola por transacción);
    //   3. las filas que cuelgan de ellas (integrantes, jugadores de la carrera).
    // Los bloqueos de `players` (compras, amistades, bloqueos) nunca se combinan con los de
    // grupos o carreras: quien bloquea un jugador no bloquea después ninguna de esas filas.

    /// <summary>Bloquea dos jugadores, siempre en el mismo orden.</summary>
    public async Task LockPairAsync(Guid first, Guid second, CancellationToken ct)
    {
        foreach (var id in new[] { first, second }.Order())
            await Database.ExecuteSqlAsync($"SELECT 1 FROM players WHERE id = {id} FOR NO KEY UPDATE", ct);
    }

    public async Task LockPartiesAsync(IEnumerable<Guid> partyIds, CancellationToken ct)
    {
        foreach (var id in partyIds.Distinct().Order().ToList())
            await Database.ExecuteSqlAsync($"SELECT 1 FROM groups WHERE id = {id} FOR UPDATE", ct);
    }

    public Task LockRaceAsync(Guid raceId, CancellationToken ct) =>
        Database.ExecuteSqlAsync($"SELECT 1 FROM matches WHERE id = {raceId} FOR UPDATE", ct);

    protected override void OnModelCreating(ModelBuilder model)
    {
        model.Entity<Player>(e =>
        {
            e.ToTable("players");
            e.HasIndex(x => x.FriendCode).IsUnique();
        });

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

        model.Entity<Friendship>(e =>
        {
            e.ToTable("friendships");
            e.HasKey(x => new { x.LowId, x.HighId });
            e.HasOne<Player>().WithMany().HasForeignKey(x => x.LowId);
            e.HasOne<Player>().WithMany().HasForeignKey(x => x.HighId);
            e.HasIndex(x => x.HighId);
        });

        model.Entity<Block>(e =>
        {
            e.ToTable("blocks");
            e.HasKey(x => new { x.PlayerId, x.BlockedId });
            e.HasOne<Player>().WithMany().HasForeignKey(x => x.PlayerId);
            e.HasOne<Player>().WithMany().HasForeignKey(x => x.BlockedId);
            e.HasIndex(x => x.BlockedId);
        });

        model.Entity<Report>(e =>
        {
            e.ToTable("reports");
            e.HasOne<Player>().WithMany().HasForeignKey(x => x.ReporterId);
            e.HasOne<Player>().WithMany().HasForeignKey(x => x.TargetId);
            e.Property(x => x.Comment).HasMaxLength(500);
        });

        model.Entity<Party>(e =>
        {
            e.ToTable("groups");
            e.HasOne<Player>().WithMany().HasForeignKey(x => x.LeaderId);
            e.HasIndex(x => x.Code).IsUnique();
            e.HasIndex(x => x.State);
            e.HasIndex(x => x.PendingMatchId);
        });

        model.Entity<PartyMember>(e =>
        {
            e.ToTable("group_members");
            // La clave es el jugador: nadie puede estar en dos grupos.
            e.HasKey(x => x.PlayerId);
            e.HasOne<Player>().WithMany().HasForeignKey(x => x.PlayerId);
            e.HasOne<Party>().WithMany().HasForeignKey(x => x.GroupId).OnDelete(DeleteBehavior.Cascade);
        });

        model.Entity<PartyInvite>(e =>
        {
            e.ToTable("group_invites");
            e.HasOne<Party>().WithMany().HasForeignKey(x => x.GroupId).OnDelete(DeleteBehavior.Cascade);
            e.HasOne<Player>().WithMany().HasForeignKey(x => x.FromId);
            e.HasOne<Player>().WithMany().HasForeignKey(x => x.ToId);
            e.HasIndex(x => x.TokenHash).IsUnique();
            e.HasIndex(x => new { x.GroupId, x.ToId }).IsUnique();
            e.HasIndex(x => x.ExpiresAt);
        });

        model.Entity<ChatMessage>(e =>
        {
            // Sin clave foránea al grupo: el historial dura más que él.
            e.ToTable("chat_messages");
            e.HasOne<Player>().WithMany().HasForeignKey(x => x.PlayerId);
            e.Property(x => x.Text).HasMaxLength(200);
            e.HasIndex(x => x.SentAt);
        });

        model.Entity<Race>(e =>
        {
            e.ToTable("matches");
            e.HasIndex(x => x.Status);
        });

        model.Entity<RacePlayer>(e =>
        {
            e.ToTable("match_players");
            e.HasKey(x => new { x.MatchId, x.PlayerId });
            e.HasOne<Race>().WithMany().HasForeignKey(x => x.MatchId);
            e.HasOne<Player>().WithMany().HasForeignKey(x => x.PlayerId);
            e.HasIndex(x => new { x.MatchId, x.Seat }).IsUnique();
            // Nadie corre dos carreras a la vez.
            e.HasIndex(x => x.PlayerId, "ix_match_players_active").IsUnique().HasFilter("active");
            e.HasIndex(x => new { x.PlayerId, x.GoneAt });
        });

        model.Entity<Rating>(e =>
        {
            e.ToTable("ratings");
            e.HasKey(x => new { x.PlayerId, x.Category });
            e.HasOne<Player>().WithMany().HasForeignKey(x => x.PlayerId);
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
