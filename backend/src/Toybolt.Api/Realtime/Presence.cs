namespace Toybolt.Api.Realtime;

public sealed record PresenceSettings(TimeSpan Grace, TimeSpan Leave);

public sealed record Absence(Guid PlayerId, TimeSpan Away, bool Announced);

/// <summary>Quién está conectado. "Conectado" incluye un margen de gracia tras cortarse.</summary>
public sealed class Presence(PresenceSettings settings, TimeProvider clock)
{
    private sealed class Entry
    {
        public bool Connected;
        public DateTimeOffset Since;
        /// <summary>Estuvo conectado y aún no se anunció que se fue.</summary>
        public bool Visible;
        public bool Announced;
    }

    private readonly Lock _gate = new();
    private readonly Dictionary<Guid, Entry> _entries = [];

    /// <summary>True si no se lo veía conectado.</summary>
    public bool Connected(Guid playerId)
    {
        lock (_gate)
        {
            var entry = Get(playerId);
            var cameOnline = !entry.Visible;
            entry.Connected = entry.Visible = true;
            entry.Announced = false;
            return cameOnline;
        }
    }

    public void Disconnected(Guid playerId)
    {
        lock (_gate)
        {
            var entry = Get(playerId);
            entry.Connected = false;
            entry.Since = clock.GetUtcNow();
        }
    }

    public bool IsOnline(Guid playerId)
    {
        lock (_gate)
        {
            return _entries.TryGetValue(playerId, out var entry) && entry.Visible
                && (entry.Connected || clock.GetUtcNow() - entry.Since < settings.Grace);
        }
    }

    /// <summary>Empieza a contar la ausencia de quien nunca abrió una conexión.</summary>
    public void Watch(IEnumerable<Guid> playerIds)
    {
        lock (_gate)
        {
            foreach (var id in playerIds)
                Get(id);
        }
    }

    /// <summary>Ausentes que ya superaron la gracia.</summary>
    public IReadOnlyList<Absence> Absent()
    {
        var now = clock.GetUtcNow();
        lock (_gate)
        {
            return _entries.Where(e => !e.Value.Connected && now - e.Value.Since >= settings.Grace)
                .Select(e => new Absence(e.Key, now - e.Value.Since, e.Value.Announced))
                .ToList();
        }
    }

    public void MarkAnnounced(Guid playerId)
    {
        lock (_gate)
        {
            if (_entries.TryGetValue(playerId, out var entry) && !entry.Connected)
            {
                entry.Announced = true;
                entry.Visible = false;
            }
        }
    }

    public void Forget(Guid playerId)
    {
        lock (_gate)
        {
            if (_entries.TryGetValue(playerId, out var entry) && !entry.Connected)
                _entries.Remove(playerId);
        }
    }

    private Entry Get(Guid playerId)
    {
        if (!_entries.TryGetValue(playerId, out var entry))
            _entries[playerId] = entry = new Entry { Since = clock.GetUtcNow() };
        return entry;
    }
}

/// <summary>Límites de frecuencia en memoria, con ventana deslizante.</summary>
public sealed class Limits(TimeProvider clock)
{
    private readonly Lock _gate = new();
    private readonly Dictionary<(string, Guid), Queue<DateTimeOffset>> _hits = [];

    public bool TryCodeAttempt(Guid playerId) => Try("code", playerId, 10, TimeSpan.FromMinutes(1));

    public bool TryChat(Guid playerId) => Try("chat", playerId, 5, TimeSpan.FromSeconds(10));

    /// <summary>Descarta lo que ya no limita a nadie.</summary>
    public void Prune()
    {
        var old = clock.GetUtcNow() - TimeSpan.FromMinutes(1);
        lock (_gate)
        {
            foreach (var key in _hits.Where(h => h.Value.All(at => at <= old)).Select(h => h.Key).ToList())
                _hits.Remove(key);
        }
    }

    private bool Try(string kind, Guid playerId, int limit, TimeSpan window)
    {
        var now = clock.GetUtcNow();
        lock (_gate)
        {
            if (!_hits.TryGetValue((kind, playerId), out var hits))
                _hits[(kind, playerId)] = hits = new();
            while (hits.Count > 0 && now - hits.Peek() >= window)
                hits.Dequeue();
            if (hits.Count >= limit)
                return false;
            hits.Enqueue(now);
            return true;
        }
    }
}
