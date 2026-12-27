using System.Threading.Channels;

namespace Toybolt.GameHost;

/// <summary>Envía a la API, en orden y con reintentos crecientes, lo que pasa en una carrera.</summary>
public sealed class ApiReporter(IHttpClientFactory clients, TimeProvider clock, ILogger<ApiReporter> logger)
{
    public const string ClientName = "api";
    private static readonly TimeSpan FirstRetry = TimeSpan.FromMilliseconds(500);
    private static readonly TimeSpan LongestRetry = TimeSpan.FromSeconds(30);

    public async Task SendAsync(ChannelReader<(string Path, object Body)> reports, CancellationToken ct)
    {
        await foreach (var (path, body) in reports.ReadAllAsync(ct))
        {
            var wait = FirstRetry;
            while (!await TryAsync(path, body, ct))
            {
                await Task.Delay(wait, clock, ct);
                wait = wait * 2 < LongestRetry ? wait * 2 : LongestRetry;
            }
        }
    }

    /// <summary>True si no hay que repetirlo.</summary>
    private async Task<bool> TryAsync(string path, object body, CancellationToken ct)
    {
        try
        {
            using var http = clients.CreateClient(ClientName);
            using var content = JsonContent.Create(body, body.GetType());
            using var response = await http.PostAsync(path, content, ct);
            if (response.IsSuccessStatusCode)
                return true;
            // Un rechazo no cambia al repetirlo.
            var rejected = (int)response.StatusCode is >= 400 and < 500;
            logger.LogWarning("La API respondió {Status} a {Path}.", (int)response.StatusCode, path);
            return rejected;
        }
        catch (Exception e) when (e is HttpRequestException or OperationCanceledException && !ct.IsCancellationRequested)
        {
            logger.LogWarning("La API no respondió a {Path}: {Error}", path, e.Message);
            return false;
        }
    }
}
