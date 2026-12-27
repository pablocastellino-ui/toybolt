using Toybolt.Api.Store;

namespace Toybolt.Api.Http;

public sealed class ApiException(int status, string code, string message, int? retryAfterSeconds = null)
    : Exception(message)
{
    public int Status { get; } = status;
    public string Code { get; } = code;
    public int? RetryAfterSeconds { get; } = retryAfterSeconds;

    public static ApiException NotFound() => new(404, "not_found", "No existe.");
    public static ApiException Unauthorized() => new(401, "unauthorized", "Hace falta iniciar sesión.");
    public static ApiException InvalidRequest() => new(400, "invalid_request", "El pedido no es válido.");
    public static ApiException OrderNotFound() => new(404, "order_not_found", "La orden no existe.");
    public static ApiException ProductNotFound() => new(404, "product_not_found", "El producto no existe.");
    public static ApiException AlreadyOwned() => new(409, "already_owned", "Ya tienes este artículo.");
    public static ApiException IdempotencyConflict() =>
        new(409, "idempotency_conflict", "Esa clave ya se usó con otro producto.");
    public static ApiException InvalidTicket() => new(401, "invalid_ticket", "La credencial de la tienda no es válida.");
    public static ApiException InvalidRefreshToken() =>
        new(401, "invalid_refresh_token", "La sesión venció. Inicia sesión de nuevo.");

    public static ApiException PlayerNotFound() => new(404, "player_not_found", "No existe ese jugador.");
    public static ApiException RequestNotFound() => new(404, "request_not_found", "No existe esa solicitud.");
    public static ApiException AlreadyFriends() => new(409, "already_friends", "Ya son amigos.");
    public static ApiException AlreadyInGroup() => new(409, "already_in_group", "Ya estás en un grupo.");
    public static ApiException NotInGroup() => new(409, "not_in_group", "No estás en un grupo.");
    public static ApiException NotLeader() => new(403, "not_leader", "Solo el líder puede hacerlo.");
    public static ApiException MemberNotFound() => new(404, "member_not_found", "No está en el grupo.");
    public static ApiException GroupBusy() => new(409, "group_busy", "El grupo está ocupado.");
    public static ApiException GroupFull() => new(409, "group_full", "El grupo está lleno.");
    public static ApiException GroupPrivate() => new(403, "group_private", "El grupo es privado.");
    public static ApiException GroupTooLarge() =>
        new(409, "group_too_large", "Una partida pública admite grupos de hasta 4.");
    public static ApiException NotReady() => new(409, "not_ready", "Falta que todos estén listos.");
    public static ApiException VersionMismatch() =>
        new(409, "version_mismatch", "Las versiones del juego no coinciden. Actualiza.");
    public static ApiException InvalidCode() => new(404, "invalid_code", "El código no es válido.");
    public static ApiException InviteExpired() => new(404, "invite_expired", "La invitación venció.");
    public static ApiException RateLimited() => new(429, "rate_limited", "Demasiados pedidos. Espera un momento.");
    public static ApiException MatchNotFound() => new(404, "match_not_found", "La carrera no está disponible.");
    public static ApiException NoCapacity() => new(503, "no_capacity", "No hay servidores disponibles.");
    public static ApiException Cooldown(int seconds) =>
        new(403, "cooldown", "Abandonaste varias carreras. Espera para volver a buscar.", seconds);
}

public static class Errors
{
    public static Task WriteAsync(
        HttpContext context, int status, string code, string message, int? retryAfterSeconds = null)
    {
        context.Response.StatusCode = status;
        object error = retryAfterSeconds is null
            ? new { code, message }
            : new { code, message, retryAfterSeconds };
        return context.Response.WriteAsJsonAsync(new { error });
    }

    public static void UseApiErrors(this WebApplication app) => app.Use(async (context, next) =>
    {
        try
        {
            await next(context);
        }
        catch (ApiException e)
        {
            await WriteAsync(context, e.Status, e.Code, e.Message, e.RetryAfterSeconds);
        }
        catch (StoreUnavailableException e)
        {
            app.Logger.LogWarning(e, "La tienda no respondió.");
            await WriteAsync(context, 503, "store_unavailable", "La tienda no está disponible. Intenta más tarde.");
        }
        catch (BadHttpRequestException)
        {
            await WriteAsync(context, 400, "invalid_request", "El pedido no es válido.");
        }
        catch (Exception e) when (!context.RequestAborted.IsCancellationRequested && !context.Response.HasStarted)
        {
            app.Logger.LogError(e, "Error no controlado.");
            await WriteAsync(context, 500, "internal_error", "Ocurrió un error inesperado.");
        }
    });
}
