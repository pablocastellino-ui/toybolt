using System.Diagnostics;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Text.Json;
using System.Threading.Channels;

namespace Toybolt.GameHost;

public enum StartOutcome
{
    Started,
    NoCapacity,
    Failed,
}

/// <summary>Un proceso por carrera, cada uno en su puerto UDP.</summary>
public sealed class MatchSupervisor(
    GameHostOptions options, ApiReporter reporter, TimeProvider clock, ILogger<MatchSupervisor> logger)
    : IHostedService
{
    private sealed class Running
    {
        public required int Port { get; init; }
        public TaskCompletionSource<(StartOutcome, Hosted?)> Started { get; } =
            new(TaskCreationOptions.RunContinuationsAsynchronously);
        /// <summary>Se cancela al pedir que se detenga: no se avisa nada más.</summary>
        public CancellationTokenSource Stop { get; } = new();
        public bool Alive { get; set; } = true;
        public Task Work { get; set; } = Task.CompletedTask;
    }

    private readonly Lock _gate = new();
    /// <summary>Incluye las terminadas cuyo resultado aún no llegó a la API.</summary>
    private readonly Dictionary<Guid, Running> _matches = [];
    private readonly CancellationTokenSource _stopping = new();
    private int _lastPort = options.FirstPort - 1;

    public int Count
    {
        get
        {
            lock (_gate)
                return _matches.Values.Count(m => m.Alive);
        }
    }

    public Task<(StartOutcome Outcome, Hosted? Hosted)> StartAsync(MatchRequest request)
    {
        lock (_gate)
        {
            // Repetir el pedido devuelve lo mismo.
            if (_matches.TryGetValue(request.MatchId, out var existing))
                return existing.Started.Task;
            if (_stopping.IsCancellationRequested || _matches.Values.Count(m => m.Alive) >= options.MaxMatches
                || NextPort() is not { } port)
                return Task.FromResult<(StartOutcome, Hosted?)>((StartOutcome.NoCapacity, null));
            var match = new Running { Port = port };
            _matches[request.MatchId] = match;
            match.Work = Task.Run(() => RunAsync(request, match));
            return match.Started.Task;
        }
    }

    public async Task<Hosted?> FindAsync(Guid matchId)
    {
        Running? match;
        lock (_gate)
            _matches.TryGetValue(matchId, out match);
        return match is null ? null : (await match.Started.Task).Item2;
    }

    public async Task StopMatchAsync(Guid matchId)
    {
        Running? match;
        lock (_gate)
        {
            if (!_matches.Remove(matchId, out match))
                return;
        }

        await match.Stop.CancelAsync();
        await match.Work;
    }

    public Task StartAsync(CancellationToken ct) => Task.CompletedTask;

    /// <summary>Al detener el servicio se cierran todos los procesos.</summary>
    public async Task StopAsync(CancellationToken ct)
    {
        await _stopping.CancelAsync();
        Task[] work;
        lock (_gate)
            work = [.. _matches.Values.Select(m => m.Work)];
        await Task.WhenAny(Task.WhenAll(work), Task.Delay(Timeout.Infinite, ct));
    }

    /// <summary>Rota por el rango y salta los ocupados. Se llama con el candado tomado.</summary>
    private int? NextPort()
    {
        var listeners = IPGlobalProperties.GetIPGlobalProperties().GetActiveUdpListeners();
        for (var tried = 0; tried <= options.LastPort - options.FirstPort; tried++)
        {
            _lastPort = _lastPort >= options.LastPort ? options.FirstPort : _lastPort + 1;
            if (!_matches.Values.Any(m => m.Alive && m.Port == _lastPort)
                && listeners.All(l => l.Port != _lastPort) && CanBind(_lastPort))
                return _lastPort;
        }

        return null;
    }

    private bool CanBind(int port)
    {
        var address = IPAddress.TryParse(options.Bind, out var parsed) ? parsed : IPAddress.Any;
        try
        {
            using var socket = new Socket(address.AddressFamily, SocketType.Dgram, ProtocolType.Udp);
            socket.ExclusiveAddressUse = true;
            socket.Bind(new IPEndPoint(address, port));
            return true;
        }
        catch (SocketException)
        {
            return false;
        }
    }

    private async Task RunAsync(MatchRequest request, Running match)
    {
        var id = request.MatchId;
        var reports = Channel.CreateUnbounded<(string, object)>();
        using var cancel = CancellationTokenSource.CreateLinkedTokenSource(_stopping.Token, match.Stop.Token);
        Process? process = null;
        var sending = Task.CompletedTask;
        var started = false;
        var finished = false;
        try
        {
            var certificate = MatchCertificate.Create();
            process = GodotProcess.Start(options, request, match.Port, certificate);
            process.StandardInput.Close();
            // Se vacía la salida de error para que el proceso no se bloquee; no se registra.
            process.ErrorDataReceived += (_, _) => { };
            process.BeginErrorReadLine();
            sending = reporter.SendAsync(reports.Reader, cancel.Token);

            // Vencido el plazo o cancelada, se termina el proceso: así se cierra la salida que se está leyendo.
            var running = process;
            var expired = false;
            await using var limit = clock.CreateTimer(_ =>
            {
                expired = true;
                GodotProcess.Kill(running);
            }, null, options.StartTimeout, Timeout.InfiniteTimeSpan);
            await using (cancel.Token.Register(() => GodotProcess.Kill(running)))
            {
                while (await process.StandardOutput.ReadLineAsync(CancellationToken.None) is { } line)
                {
                    if (Parse(line) is not { } message)
                        continue;
                    var name = Text(message, "event");
                    if (!started)
                    {
                        if (name != "server_started" || expired || cancel.IsCancellationRequested)
                            continue;
                        started = true;
                        limit.Change(options.MaxMatchTime, Timeout.InfiniteTimeSpan);
                        match.Started.TrySetResult((StartOutcome.Started,
                            new(options.PublicHost, match.Port, certificate.CertificatePem)));
                        logger.LogInformation("Carrera {MatchId} en el puerto {Port}.", id, match.Port);
                    }
                    else if (name == "player_gone" && Gone(message) is { } gone)
                    {
                        reports.Writer.TryWrite(($"internal/matches/{id}/players/{gone.Seat}/gone",
                            new GoneReport(gone.Status)));
                    }
                    else if (name == "match_result" && !finished && Result(message) is { } result)
                    {
                        finished = true;
                        reports.Writer.TryWrite(($"internal/matches/{id}/result", result));
                    }
                }

                await process.WaitForExitAsync(cancel.Token);
                if (expired)
                    logger.LogWarning("Carrera {MatchId}: se cerró el proceso por tiempo.", id);
            }
        }
        catch (OperationCanceledException)
        {
            // Se pidió detenerla.
        }
        catch (Exception e)
        {
            logger.LogError(e, "Falló la carrera {MatchId}.", id);
        }

        if (process is not null)
        {
            GodotProcess.Kill(process);
            process.Dispose();
        }

        lock (_gate)
            match.Alive = false;
        match.Started.TrySetResult((StartOutcome.Failed, null));

        // Murió o se pasó de tiempo sin resultado. Lo detenido a pedido no se informa.
        if (started && !finished && !cancel.IsCancellationRequested)
            reports.Writer.TryWrite(($"internal/matches/{id}/result", new ResultReport("failed", [])));
        reports.Writer.TryComplete();
        try
        {
            await sending;
        }
        catch (OperationCanceledException)
        {
            // Detenida o apagando: la API la cerrará sola.
        }

        lock (_gate)
        {
            if (_matches.TryGetValue(id, out var current) && current == match)
                _matches.Remove(id);
        }

        logger.LogInformation("Carrera {MatchId} cerrada.", id);
    }

    private static JsonElement? Parse(string line)
    {
        if (!line.StartsWith('{'))
            return null;
        try
        {
            using var document = JsonDocument.Parse(line);
            return document.RootElement.Clone();
        }
        catch (JsonException)
        {
            return null;
        }
    }

    private static string? Text(JsonElement element, string name) =>
        element.ValueKind == JsonValueKind.Object && element.TryGetProperty(name, out var value)
        && value.ValueKind == JsonValueKind.String ? value.GetString() : null;

    /// <summary>Godot puede escribir los enteros como 3 o 3.0.</summary>
    private static int? Number(JsonElement element, string name) =>
        element.TryGetProperty(name, out var value) && value.ValueKind == JsonValueKind.Number
        && value.GetDouble() is var number && number is >= int.MinValue and <= int.MaxValue ? (int)number : null;

    private static (int Seat, string Status)? Gone(JsonElement message) =>
        Number(message, "seat") is { } seat && Text(message, "status") is { } status ? (seat, status) : null;

    private static ResultReport? Result(JsonElement message)
    {
        if (Text(message, "outcome") is not { } outcome
            || !message.TryGetProperty("players", out var players) || players.ValueKind != JsonValueKind.Array)
            return null;
        var seats = new List<SeatReport>();
        foreach (var player in players.EnumerateArray())
        {
            if (player.ValueKind != JsonValueKind.Object || Number(player, "seat") is not { } seat
                || Number(player, "position") is not { } position || Number(player, "finish_tick") is not { } tick
                || Text(player, "status") is not { } status)
                return null;
            seats.Add(new(seat, position, tick, status));
        }

        return new(outcome, seats);
    }
}
