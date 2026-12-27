using Toybolt.Api.Store;

namespace Toybolt.Api.Http;

public sealed class ApiException(int status, string code, string message) : Exception(message)
{
    public int Status { get; } = status;
    public string Code { get; } = code;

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
}

public static class Errors
{
    public static Task WriteAsync(HttpContext context, int status, string code, string message)
    {
        context.Response.StatusCode = status;
        return context.Response.WriteAsJsonAsync(new { error = new { code, message } });
    }

    public static void UseApiErrors(this WebApplication app) => app.Use(async (context, next) =>
    {
        try
        {
            await next(context);
        }
        catch (ApiException e)
        {
            await WriteAsync(context, e.Status, e.Code, e.Message);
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
