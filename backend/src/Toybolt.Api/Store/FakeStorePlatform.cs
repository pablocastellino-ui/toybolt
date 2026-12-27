using System.Net;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Toybolt.Api.Store;

/// <summary>Adaptador de una tienda de prueba (proceso Toybolt.FakeStore).</summary>
public sealed class FakeStorePlatform(string provider, HttpClient http) : IStorePlatform
{
    /// <summary>Las dos tiendas de prueba: sirven para jugar entre tiendas.</summary>
    public static IReadOnlyList<(string Provider, string Section)> All { get; } =
        [("fake", "Stores:Fake"), ("fake2", "Stores:Fake2")];

    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web)
    {
        Converters = { new JsonStringEnumConverter(JsonNamingPolicy.CamelCase) },
        RespectRequiredConstructorParameters = true,
    };

    private sealed record ErrorBody(ErrorDetail? Error);
    private sealed record ErrorDetail(string? Code);
    private sealed record Refunds(IReadOnlyList<Guid> OrderIds);

    public string Provider => provider;

    public Task<StoreUser?> VerifyTicketAsync(string ticket, CancellationToken ct) =>
        SendAsync<StoreUser>(HttpMethod.Post, "web/tickets/verify", new { ticket }, "invalid_ticket", ct);

    public async Task<StoreTransaction> CreateTransactionAsync(StoreTransactionRequest request, CancellationToken ct) =>
        (await SendAsync<StoreTransaction>(HttpMethod.Post, "web/transactions", request, null, ct))!;

    public Task<StoreTransaction?> GetTransactionAsync(Guid orderId, CancellationToken ct) =>
        SendAsync<StoreTransaction>(
            HttpMethod.Get, $"web/transactions/by-order/{orderId}", null, "transaction_not_found", ct);

    public async Task<StoreTransaction> FinalizeTransactionAsync(Guid orderId, CancellationToken ct) =>
        (await SendAsync<StoreTransaction>(
            HttpMethod.Post, $"web/transactions/by-order/{orderId}/finalize", null, null, ct))!;

    public async Task<IReadOnlyList<Guid>> ListRefundsAsync(CancellationToken ct) =>
        (await SendAsync<Refunds>(HttpMethod.Get, "web/refunds", null, null, ct))!.OrderIds;

    /// <summary>Devuelve null solo si la tienda respondió con <paramref name="absentCode"/>.</summary>
    private async Task<T?> SendAsync<T>(
        HttpMethod method, string path, object? body, string? absentCode, CancellationToken ct)
        where T : class
    {
        try
        {
            using var request = new HttpRequestMessage(method, path);
            if (body is not null)
                request.Content = JsonContent.Create(body, body.GetType(), options: Json);

            using var response = await http.SendAsync(request, ct);
            if (response.IsSuccessStatusCode)
            {
                return await response.Content.ReadFromJsonAsync<T>(Json, ct)
                    ?? throw new StoreUnavailableException("Respuesta vacía de la tienda.");
            }

            // Se mira el código: un 401 también puede ser una clave de publicador mal configurada.
            if (absentCode is not null && response.StatusCode is HttpStatusCode.NotFound or HttpStatusCode.Unauthorized)
            {
                var error = await response.Content.ReadFromJsonAsync<ErrorBody>(Json, ct);
                if (error?.Error?.Code == absentCode)
                    return null;
            }

            throw new StoreUnavailableException($"La tienda respondió {(int)response.StatusCode}.");
        }
        catch (Exception e) when (e is HttpRequestException or JsonException
            || e is OperationCanceledException && !ct.IsCancellationRequested)
        {
            throw new StoreUnavailableException("No se pudo consultar la tienda.", e);
        }
    }
}
