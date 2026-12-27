using System.Net.WebSockets;
using System.Text.Json;
using System.Threading.Channels;

namespace Toybolt.Api.Realtime;

/// <summary>
/// Una conexión: cola acotada y un solo escritor. Encolar nunca bloquea; si la cola se llena, la
/// conexión se corta y el cliente se resincroniza con `state`.
/// </summary>
public sealed class ClientConnection(WebSocket socket)
{
    public const int QueueLimit = 64;
    public const int MaxClientBytes = 4096;
    public const int ReplacedCode = 4000;
    private static readonly TimeSpan SendTimeout = TimeSpan.FromSeconds(10);
    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);

    private readonly Channel<Message> _queue = Channel.CreateBounded<Message>(
        new BoundedChannelOptions(QueueLimit) { SingleReader = true });
    private volatile int _closeCode;

    public void Send(Message message)
    {
        if (!_queue.Writer.TryWrite(message) && _closeCode == 0)
            socket.Abort();
    }

    /// <summary>Descarta lo pendiente y cierra con ese código.</summary>
    public void Close(int code)
    {
        _closeCode = code;
        _queue.Writer.TryComplete();
    }

    /// <summary>Atiende la conexión hasta que se cierre. `first` se envía antes que la cola.</summary>
    public async Task RunAsync(Func<Task<Message>> first, CancellationToken ct)
    {
        var receiving = ReceiveAsync(ct);
        try
        {
            await WriteAsync(await first());
            await foreach (var message in _queue.Reader.ReadAllAsync(ct))
            {
                if (_closeCode != 0)
                    break;
                await WriteAsync(message);
            }

            using var timeout = new CancellationTokenSource(SendTimeout);
            if (socket.State is WebSocketState.Open or WebSocketState.CloseReceived)
            {
                var code = _closeCode == 0 ? (int)WebSocketCloseStatus.NormalClosure : _closeCode;
                await socket.CloseOutputAsync((WebSocketCloseStatus)code, null, timeout.Token);
            }

            // Espera la respuesta del cliente al cierre.
            await receiving.WaitAsync(timeout.Token);
        }
        catch (Exception e) when (e is WebSocketException or OperationCanceledException or IOException
            or ObjectDisposedException or InvalidOperationException)
        {
            socket.Abort();
        }
        finally
        {
            _queue.Writer.TryComplete();
            if (!receiving.IsCompleted)
                socket.Abort();
            await receiving;
        }
    }

    private async Task WriteAsync(Message message)
    {
        using var timeout = new CancellationTokenSource(SendTimeout);
        var bytes = JsonSerializer.SerializeToUtf8Bytes(message, message.GetType(), Json);
        await socket.SendAsync(bytes.AsMemory(), WebSocketMessageType.Text, true, timeout.Token);
    }

    /// <summary>Lo que manda el cliente se descarta; solo se limita su tamaño.</summary>
    private async Task ReceiveAsync(CancellationToken ct)
    {
        await Task.Yield();
        var buffer = new byte[1024];
        var size = 0;
        try
        {
            while (true)
            {
                var result = await socket.ReceiveAsync(buffer.AsMemory(), ct);
                if (result.MessageType == WebSocketMessageType.Close)
                    break;
                size += result.Count;
                if (size > MaxClientBytes)
                {
                    Close((int)WebSocketCloseStatus.MessageTooBig);
                    size = 0;
                }

                if (result.EndOfMessage)
                    size = 0;
            }
        }
        catch (Exception e) when (e is WebSocketException or OperationCanceledException or IOException
            or ObjectDisposedException or InvalidOperationException)
        {
            // Conexión perdida.
        }

        _queue.Writer.TryComplete();
    }
}

/// <summary>Conexiones abiertas, una por jugador.</summary>
public sealed class Hub(Presence presence)
{
    private readonly Lock _gate = new();
    private readonly Dictionary<Guid, ClientConnection> _connections = [];
    private bool _closed;

    /// <summary>Registra la conexión y reemplaza la anterior. Devuelve true si el jugador no estaba conectado.</summary>
    public bool Add(Guid playerId, ClientConnection connection)
    {
        lock (_gate)
        {
            if (_closed)
                connection.Close((int)WebSocketCloseStatus.EndpointUnavailable);
            if (_connections.TryGetValue(playerId, out var previous))
                previous.Close(ClientConnection.ReplacedCode);
            _connections[playerId] = connection;
            return presence.Connected(playerId);
        }
    }

    public void Remove(Guid playerId, ClientConnection connection)
    {
        lock (_gate)
        {
            if (_connections.TryGetValue(playerId, out var current) && current == connection)
            {
                _connections.Remove(playerId);
                presence.Disconnected(playerId);
            }
        }
    }

    public bool IsConnected(Guid playerId)
    {
        lock (_gate)
            return _connections.ContainsKey(playerId);
    }

    public void Send(Guid playerId, Message message)
    {
        ClientConnection? connection;
        lock (_gate)
            _connections.TryGetValue(playerId, out connection);
        connection?.Send(message);
    }

    /// <summary>Al detener la API.</summary>
    public void CloseAll()
    {
        lock (_gate)
        {
            _closed = true;
            foreach (var connection in _connections.Values)
                connection.Close((int)WebSocketCloseStatus.EndpointUnavailable);
        }
    }
}
