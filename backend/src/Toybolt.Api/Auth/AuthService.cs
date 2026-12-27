using System.Buffers.Text;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Tokens;
using Npgsql;
using Toybolt.Api.Data;
using Toybolt.Api.Http;
using Toybolt.Api.Orders;
using Toybolt.Api.Social;
using Toybolt.Api.Store;
using Toybolt.Domain;

namespace Toybolt.Api.Auth;

public sealed record ProfileDto(Guid PlayerId, string DisplayName, string Provider, string FriendCode);

public sealed record SessionDto(string AccessToken, int ExpiresInSeconds, string RefreshToken, ProfileDto Profile);

public sealed record JwtSettings(SymmetricSecurityKey Key)
{
    public const string Issuer = "toybolt";
    public const string Audience = "toybolt-client";
    public const string ProviderClaim = "provider";
}

public sealed class AuthService(
    ToyboltDbContext db, ReconciliationService reconciliation, JwtSettings jwt, TimeProvider clock)
{
    private static readonly TimeSpan AccessLifetime = TimeSpan.FromMinutes(15);
    private static readonly TimeSpan RefreshLifetime = TimeSpan.FromDays(30);

    public async Task<SessionDto> LoginAsync(IStorePlatform platform, string ticket, CancellationToken ct)
    {
        var user = await platform.VerifyTicketAsync(ticket, ct) ?? throw ApiException.InvalidTicket();
        var player = await FindOrCreatePlayerAsync(platform.Provider, user, ct);
        await reconciliation.ReconcileAsync(player.Id, ct);

        db.ChangeTracker.Clear();
        var session = NewSession(player, platform.Provider, Guid.NewGuid());
        await db.SaveChangesAsync(ct);
        return session;
    }

    public async Task<SessionDto> RefreshAsync(string refreshToken, CancellationToken ct)
    {
        var hash = Hash(refreshToken);
        var known = await db.RefreshTokens.AsNoTracking().SingleOrDefaultAsync(t => t.Hash == hash, ct)
            ?? throw ApiException.InvalidRefreshToken();

        await using var tx = await db.Database.BeginTransactionAsync(ct);
        await db.LockPlayerAsync(known.PlayerId, ct);
        var token = await db.RefreshTokens.SingleAsync(t => t.Hash == hash, ct);
        var now = clock.GetUtcNow().UtcDateTime;
        if (token.UsedAt is not null || token.RevokedAt is not null)
        {
            // Reuso: se revoca la familia y se confirma antes de responder 401.
            await db.RefreshTokens
                .Where(t => t.Family == token.Family && t.RevokedAt == null)
                .ExecuteUpdateAsync(set => set.SetProperty(t => t.RevokedAt, now), ct);
            await tx.CommitAsync(ct);
            throw ApiException.InvalidRefreshToken();
        }

        if (token.ExpiresAt <= now)
            throw ApiException.InvalidRefreshToken();

        token.UsedAt = now;
        var player = await db.Players.SingleAsync(p => p.Id == token.PlayerId, ct);
        var session = NewSession(player, token.Provider, token.Family);
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
        return session;
    }

    private async Task<Player> FindOrCreatePlayerAsync(string provider, StoreUser user, CancellationToken ct)
    {
        var existing = await FindPlayerAsync(provider, user.UserId, ct);
        if (existing is not null)
            return existing;

        var player = new Player
        {
            Id = Guid.NewGuid(),
            DisplayName = Names.Visible(user.DisplayName),
            FriendCode = Codes.New(8),
            CreatedAt = clock.GetUtcNow().UtcDateTime,
        };
        db.Players.Add(player);
        db.Identities.Add(new Identity
        {
            Id = Guid.NewGuid(),
            PlayerId = player.Id,
            Provider = provider,
            ExternalId = user.UserId,
        });
        try
        {
            await db.SaveChangesAsync(ct);
            return player;
        }
        catch (DbUpdateException e) when (e.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
        {
            // Otro inicio de sesión simultáneo creó la cuenta primero.
            db.ChangeTracker.Clear();
            return await FindPlayerAsync(provider, user.UserId, ct) ?? throw new InvalidOperationException(
                "La identidad no existe tras el conflicto.", e);
        }
    }

    private Task<Player?> FindPlayerAsync(string provider, string externalId, CancellationToken ct) =>
        db.Identities
            .Where(i => i.Provider == provider && i.ExternalId == externalId)
            .Join(db.Players, i => i.PlayerId, p => p.Id, (_, p) => p)
            .AsNoTracking()
            .SingleOrDefaultAsync(ct);

    /// <summary>Agrega la renovación al contexto; quien llama guarda los cambios.</summary>
    private SessionDto NewSession(Player player, string provider, Guid family)
    {
        var now = clock.GetUtcNow().UtcDateTime;
        var refreshToken = Base64Url.EncodeToString(RandomNumberGenerator.GetBytes(32));
        db.RefreshTokens.Add(new RefreshToken
        {
            Hash = Hash(refreshToken),
            Family = family,
            PlayerId = player.Id,
            Provider = provider,
            ExpiresAt = now + RefreshLifetime,
        });

        var accessToken = new JsonWebTokenHandler().CreateToken(new SecurityTokenDescriptor
        {
            Issuer = JwtSettings.Issuer,
            Audience = JwtSettings.Audience,
            Subject = new ClaimsIdentity(
            [
                new Claim(JwtRegisteredClaimNames.Sub, player.Id.ToString()),
                new Claim(JwtSettings.ProviderClaim, provider),
            ]),
            IssuedAt = now,
            NotBefore = now,
            Expires = now + AccessLifetime,
            SigningCredentials = new SigningCredentials(jwt.Key, SecurityAlgorithms.HmacSha256),
        });

        return new(accessToken, (int)AccessLifetime.TotalSeconds, refreshToken,
            new(player.Id, player.DisplayName, provider, player.FriendCode));
    }

    private static string Hash(string token) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(token)));
}
