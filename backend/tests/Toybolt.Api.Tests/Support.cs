using System.Collections.Concurrent;
using System.Diagnostics;
using System.Net;
using System.Net.WebSockets;
using System.Security.Claims;
using System.Text;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Tokens;
using Toybolt.Api.Auth;
using Toybolt.Api.Matches;
using Toybolt.Domain;

namespace Toybolt.Api.Tests;

/// <summary>GameHost en memoria.</summary>
public sealed class MemoryGameHost : IGameHost
{
    private TaskCompletionSource? _release;

    public ConcurrentQueue<HostRequest> Requests { get; } = new();
    public ConcurrentQueue<Guid> Stopped { get; } = new();
    public ConcurrentDictionary<Guid, bool> Forgotten { get; } = new();
    public bool Fail { get; set; }
    public bool Held => _release is { Task.IsCompleted: false };
    public bool Available => true;

    /// <summary>Los próximos lanzamientos esperan a <see cref="Release"/>.</summary>
    public void Hold() => _release = new(TaskCreationOptions.RunContinuationsAsynchronously);

    public void Release() => _release?.TrySetResult();

    public async Task<HostedRace?> StartAsync(HostRequest request, CancellationToken ct)
    {
        Requests.Enqueue(request);
        if (_release is { } release)
            await release.Task.WaitAsync(TimeSpan.FromSeconds(30), ct);
        return Fail ? null : new("127.0.0.1", 7777, "CERTIFICADO");
    }

    public Task StopAsync(Guid matchId, CancellationToken ct)
    {
        Stopped.Enqueue(matchId);
        return Task.CompletedTask;
    }

    public Task<bool?> KnowsAsync(Guid matchId, CancellationToken ct) =>
        Task.FromResult<bool?>(!Forgotten.ContainsKey(matchId));
}

/// <summary>El WebSocket de un jugador; guarda lo que llega.</summary>
public sealed class Socket : IAsyncDisposable
{
    private readonly WebSocket _socket;
    private readonly List<JsonElement> _messages = [];
    private readonly SemaphoreSlim _arrived = new(0);
    private readonly Task _reading;
    private int _next;

    public Socket(WebSocket socket)
    {
        _socket = socket;
        _reading = ReadAsync();
    }

    public WebSocketCloseStatus? CloseStatus => _socket.CloseStatus;
    public Task Closed => _reading.WaitAsync(TimeSpan.FromSeconds(10));

    public IReadOnlyList<JsonElement> All
    {
        get
        {
            lock (_messages)
                return [.. _messages];
        }
    }

    /// <summary>El siguiente mensaje de ese tipo que cumpla la condición; los anteriores se saltan.</summary>
    public async Task<JsonElement> NextAsync(string type, Func<JsonElement, bool>? condition = null)
    {
        var waited = Stopwatch.StartNew();
        while (true)
        {
            lock (_messages)
            {
                while (_next < _messages.Count)
                {
                    var message = _messages[_next++];
                    if (message.GetProperty("type").GetString() == type && (condition?.Invoke(message) ?? true))
                        return message;
                }
            }

            Assert.True(waited.Elapsed < TimeSpan.FromSeconds(10), $"No llegó '{type}'.");
            await _arrived.WaitAsync(TimeSpan.FromMilliseconds(100));
        }
    }

    public Task SendAsync(string text) => _socket.SendAsync(
        Encoding.UTF8.GetBytes(text), WebSocketMessageType.Text, true, CancellationToken.None);

    private async Task ReadAsync()
    {
        var buffer = new byte[16 * 1024];
        using var message = new MemoryStream();
        try
        {
            while (true)
            {
                var result = await _socket.ReceiveAsync(buffer.AsMemory(), CancellationToken.None);
                if (result.MessageType == WebSocketMessageType.Close)
                    break;
                message.Write(buffer, 0, result.Count);
                if (!result.EndOfMessage)
                    continue;
                lock (_messages)
                    _messages.Add(JsonDocument.Parse(message.ToArray()).RootElement.Clone());
                message.SetLength(0);
                _arrived.Release();
            }

            if (_socket.State == WebSocketState.CloseReceived)
                await _socket.CloseOutputAsync(WebSocketCloseStatus.NormalClosure, null, CancellationToken.None);
        }
        catch (Exception e) when (e is WebSocketException or IOException or ObjectDisposedException
            or OperationCanceledException or InvalidOperationException)
        {
            // Conexión cortada.
        }
    }

    public async ValueTask DisposeAsync()
    {
        if (_socket.State == WebSocketState.Open)
            await _socket.CloseOutputAsync(WebSocketCloseStatus.NormalClosure, null, CancellationToken.None);
        await Task.WhenAny(_reading, Task.Delay(2000));
        _socket.Dispose();
    }
}

/// <summary>
/// Un jugador creado directamente en la base, con su acceso firmado por la propia API: las tiendas de
/// prueba solo tienen tres usuarios.
/// </summary>
public sealed class Gamer(TestApp app, Guid id, string name, string friendCode)
{
    public const int Protocol = 9;

    public Guid Id => id;
    public string Name => name;
    public string FriendCode => friendCode;
    public int Version { get; set; } = Protocol;

    public string Token
    {
        get
        {
            var now = app.Clock.GetUtcNow().UtcDateTime;
            return new JsonWebTokenHandler().CreateToken(new SecurityTokenDescriptor
            {
                Issuer = JwtSettings.Issuer,
                Audience = JwtSettings.Audience,
                Subject = new ClaimsIdentity(
                    [new Claim("sub", id.ToString()), new Claim(JwtSettings.ProviderClaim, "fake")]),
                IssuedAt = now,
                NotBefore = now,
                Expires = now.AddMinutes(15),
                SigningCredentials = new SigningCredentials(
                    app.Service<JwtSettings>().Key, SecurityAlgorithms.HmacSha256),
            });
        }
    }

    public Task<Reply> CallAsync(HttpMethod method, string path, object? body = null) =>
        app.Api.CallAsync(method, "/v1/" + path, body, Token, ("X-Toybolt-Protocol", Version.ToString()));

    public async Task<Reply> OkAsync(HttpMethod method, string path, object? body = null)
    {
        var reply = await CallAsync(method, path, body);
        Assert.True((int)reply.Status < 300, $"{method} {path}: {reply.Status} {reply.Body}");
        return reply;
    }

    public Task<Reply> GetAsync(string path) => OkAsync(HttpMethod.Get, path);

    public Task<Reply> PostAsync(string path, object? body = null) => OkAsync(HttpMethod.Post, path, body);

    public async Task FailsAsync(HttpMethod method, string path, int status, string code, object? body = null)
    {
        var reply = await CallAsync(method, path, body);
        Assert.True((int)reply.Status == status && reply.ErrorCode == code,
            $"{method} {path}: se esperaba {status} {code} y llegó {(int)reply.Status} {reply.Body}");
    }

    public async Task<Socket> ConnectAsync()
    {
        var client = app.Server.CreateWebSocketClient();
        var token = Token;
        client.ConfigureRequest = request =>
        {
            request.Headers.Authorization = "Bearer " + token;
            request.Headers["X-Toybolt-Protocol"] = Version.ToString();
        };
        var socket = new Socket(await client.ConnectAsync(new Uri(app.Server.BaseAddress, "v1/ws"), default));
        await socket.NextAsync("state");
        return socket;
    }

    public async Task<JsonElement> GroupAsync() =>
        (await GetAsync("groups/current")).Body.GetProperty("group");

    public async Task<string> CreateGroupAsync() => (await PostAsync("groups")).Text("code");

    public Task JoinAsync(string code) => PostAsync("groups/join", new { code });

    public Task ReadyAsync(bool ready = true) => OkAsync(HttpMethod.Put, "groups/ready", new { ready });

    public Task SettingsAsync(object settings) => OkAsync(HttpMethod.Put, "groups/settings", settings);

    public async Task BefriendAsync(Gamer other)
    {
        await PostAsync("friends/requests", new { playerId = other.Id });
        await other.PostAsync($"friends/{Id}/accept");
    }
}

public static class Gaming
{
    private static int _count;

    public static async Task<Gamer> GamerAsync(this TestApp app, string? name = null)
    {
        var number = Interlocked.Increment(ref _count);
        var player = new Player
        {
            Id = Guid.NewGuid(),
            DisplayName = name ?? $"Jugador {number}",
            FriendCode = Toybolt.Api.Social.Codes.New(8),
            CreatedAt = app.Clock.GetUtcNow().UtcDateTime,
        };
        await app.QueryAsync(db =>
        {
            db.Players.Add(player);
            return db.SaveChangesAsync();
        });
        return new(app, player.Id, player.DisplayName, player.FriendCode);
    }

    public static async Task<Gamer[]> GamersAsync(this TestApp app, int count)
    {
        var gamers = new Gamer[count];
        for (var i = 0; i < count; i++)
            gamers[i] = await app.GamerAsync();
        return gamers;
    }

    /// <summary>Grupo del primero con todos dentro y listos.</summary>
    public static async Task ReadyGroupAsync(params Gamer[] gamers)
    {
        var code = await gamers[0].CreateGroupAsync();
        foreach (var gamer in gamers.Skip(1))
            await gamer.JoinAsync(code);
        foreach (var gamer in gamers)
            await gamer.ReadyAsync();
    }

    public static Task<Reply> InternalAsync(this TestApp app, string path, object body, string? key = null) =>
        app.Api.CallAsync(HttpMethod.Post, "/internal/matches/" + path, body, null,
            ("X-Internal-Key", key ?? app.InternalKey));

    public static object Result(string outcome, params (int Seat, int Position, string Status)[] seats) => new
    {
        outcome,
        players = seats.Select(s => new
        {
            seat = s.Seat,
            position = s.Position,
            finishTick = s.Status == "finished" ? 1000 + s.Position : -1,
            status = s.Status,
        }),
    };

    /// <summary>Carrera en marcha de un grupo, pública (con bots) o privada.</summary>
    public static async Task<Guid> RaceAsync(this TestApp app, string mode, params Gamer[] gamers)
    {
        await ReadyGroupAsync(gamers);
        if (mode == "private")
            await gamers[0].SettingsAsync(new { mode });
        var before = app.GameHost.Requests.Count;
        await gamers[0].PostAsync("groups/start");
        if (mode == "public")
        {
            app.Clock.Advance(TimeSpan.FromSeconds(45));
            await app.TickAsync();
        }
        else
        {
            await app.LaunchesAsync();
        }

        Assert.Equal(before + 1, app.GameHost.Requests.Count);
        return app.GameHost.Requests.Last().MatchId;
    }

    public static string Status(this JsonElement group) => group.GetProperty("status").GetString()!;

    public static List<Guid> Members(this JsonElement group) =>
        group.GetProperty("members").EnumerateArray().Select(m => m.GetProperty("playerId").GetGuid()).ToList();

    public static async Task<List<string>> MatchStatusesAsync(this TestApp app) =>
        await app.QueryAsync(db => db.Races.OrderBy(r => r.CreatedAt).Select(r => r.Status).ToListAsync());
}
