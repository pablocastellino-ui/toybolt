using System.Net;
using System.Text.Json;

namespace Toybolt.Api.Matches;

public sealed record HostRequest(
    Guid MatchId, string Category, string Track, int Laps, int Participants, int Players, string TicketKey);

/// <summary>Dónde quedó escuchando la carrera.</summary>
public sealed record HostedRace(string Host, int Port, string Certificate);

public interface IGameHost
{
    /// <summary>Sin configurar no se pueden empezar carreras.</summary>
    bool Available { get; }

    /// <summary>Null si no hay lugar o no arrancó.</summary>
    Task<HostedRace?> StartAsync(HostRequest request, CancellationToken ct);

    Task StopAsync(Guid matchId, CancellationToken ct);

    /// <summary>False solo si el GameHost responde que no la conoce; null si no se pudo saber.</summary>
    Task<bool?> KnowsAsync(Guid matchId, CancellationToken ct);
}

public sealed class NoGameHost : IGameHost
{
    public bool Available => false;
    public Task<HostedRace?> StartAsync(HostRequest request, CancellationToken ct) => Task.FromResult<HostedRace?>(null);
    public Task StopAsync(Guid matchId, CancellationToken ct) => Task.CompletedTask;
    public Task<bool?> KnowsAsync(Guid matchId, CancellationToken ct) => Task.FromResult<bool?>(null);
}

public sealed class HttpGameHost(HttpClient http, ILogger<HttpGameHost> logger) : IGameHost
{
    /// <summary>Lanzar puede tardar hasta que el servidor escucha (30 s).</summary>
    public static readonly TimeSpan LaunchTimeout = TimeSpan.FromSeconds(35);
    private static readonly TimeSpan QueryTimeout = TimeSpan.FromSeconds(5);

    public bool Available => true;

    public async Task<HostedRace?> StartAsync(HostRequest request, CancellationToken ct)
    {
        try
        {
            using var response = await http.PostAsJsonAsync("matches", request, ct);
            if (response.StatusCode == HttpStatusCode.Created)
                return await response.Content.ReadFromJsonAsync<HostedRace>(ct);
            logger.LogWarning("El GameHost no lanzó {MatchId}: {Status}.", request.MatchId, (int)response.StatusCode);
        }
        catch (Exception e) when (e is HttpRequestException or JsonException or OperationCanceledException
            && !ct.IsCancellationRequested)
        {
            logger.LogWarning("El GameHost no respondió al lanzar {MatchId}: {Error}", request.MatchId, e.Message);
        }

        return null;
    }

    public async Task StopAsync(Guid matchId, CancellationToken ct) => await SendAsync(HttpMethod.Delete, matchId, ct);

    public async Task<bool?> KnowsAsync(Guid matchId, CancellationToken ct) =>
        await SendAsync(HttpMethod.Get, matchId, ct) switch
        {
            HttpStatusCode.OK => true,
            HttpStatusCode.NotFound => false,
            _ => null,
        };

    private async Task<HttpStatusCode?> SendAsync(HttpMethod method, Guid matchId, CancellationToken ct)
    {
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(ct);
        timeout.CancelAfter(QueryTimeout);
        try
        {
            using var request = new HttpRequestMessage(method, $"matches/{matchId}");
            using var response = await http.SendAsync(request, timeout.Token);
            return response.StatusCode;
        }
        catch (Exception e) when (e is HttpRequestException or OperationCanceledException && !ct.IsCancellationRequested)
        {
            logger.LogWarning("El GameHost no respondió sobre {MatchId}: {Error}", matchId, e.Message);
            return null;
        }
    }
}
