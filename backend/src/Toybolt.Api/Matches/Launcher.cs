namespace Toybolt.Api.Matches;

/// <summary>Lanzamientos en segundo plano: ningún pedido espera al GameHost.</summary>
public sealed class Launcher(
    IServiceScopeFactory scopes, IHostApplicationLifetime lifetime, TimeProvider clock, ILogger<Launcher> logger)
{
    private static readonly TimeSpan FailurePause = TimeSpan.FromSeconds(10);

    private readonly Lock _gate = new();
    private readonly HashSet<Task> _running = [];
    private DateTimeOffset _pausedUntil = DateTimeOffset.MinValue;

    /// <summary>Tras un fallo se espera: sin lugar, reintentar cada segundo dejaría una carrera fallida por intento.</summary>
    public bool Paused
    {
        get
        {
            lock (_gate)
                return clock.GetUtcNow() < _pausedUntil;
        }
    }

    public void Pause()
    {
        lock (_gate)
            _pausedUntil = clock.GetUtcNow() + FailurePause;
    }

    public void Start(Guid matchId)
    {
        var task = Task.Run(async () =>
        {
            try
            {
                await using var scope = scopes.CreateAsyncScope();
                await scope.ServiceProvider.GetRequiredService<MatchService>()
                    .RunLaunchAsync(matchId, lifetime.ApplicationStopping);
            }
            catch (Exception e) when (!lifetime.ApplicationStopping.IsCancellationRequested)
            {
                logger.LogError(e, "Falló el lanzamiento de {MatchId}.", matchId);
            }
            catch (OperationCanceledException)
            {
                // La API se detiene: al arrancar se cierra lo que quedó a medias.
            }
        });
        lock (_gate)
            _running.Add(task);
        _ = task.ContinueWith(done =>
        {
            lock (_gate)
                _running.Remove(done);
        }, TaskScheduler.Default);
    }

    /// <summary>Espera los lanzamientos en curso.</summary>
    public Task IdleAsync()
    {
        lock (_gate)
            return Task.WhenAll(_running.ToArray());
    }
}
