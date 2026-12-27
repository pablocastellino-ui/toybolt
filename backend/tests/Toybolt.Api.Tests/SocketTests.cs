using System.Net;
using System.Net.WebSockets;
using System.Text.Json;
using Toybolt.Api.Realtime;

namespace Toybolt.Api.Tests;

public sealed class SocketTests
{
    [Fact]
    public async Task ConnectingSendsTheCurrentState()
    {
        await using var app = await TestApp.StartAsync();
        var (ana, beto) = (await app.GamerAsync(), await app.GamerAsync());
        await ana.BefriendAsync(beto);
        await ana.CreateGroupAsync();
        await ana.PostAsync("groups/invites", new { playerId = beto.Id });
        await using var socket = await ana.ConnectAsync();
        await using var other = await beto.ConnectAsync();

        var state = socket.All[0];
        Assert.Equal("state", state.GetProperty("type").GetString());
        Assert.Equal([ana.Id], state.GetProperty("group").Members());
        Assert.True(state.GetProperty("group").GetProperty("members")[0].GetProperty("online").GetBoolean());
        Assert.Equal(JsonValueKind.Null, state.GetProperty("match").ValueKind);
        Assert.Equal(JsonValueKind.Null, other.All[0].GetProperty("group").ValueKind);
        Assert.Equal(1, other.All[0].GetProperty("invites").GetArrayLength());
    }

    [Fact]
    public async Task ANewConnectionReplacesTheOldOneWith4000()
    {
        await using var app = await TestApp.StartAsync();
        var ana = await app.GamerAsync();
        await using var first = await ana.ConnectAsync();

        await using var second = await ana.ConnectAsync();

        await first.Closed;
        Assert.Equal((WebSocketCloseStatus)4000, first.CloseStatus);
        await ana.PostAsync("groups");
        await second.NextAsync("group");
    }

    [Fact]
    public async Task RevisionsOnlyGrow()
    {
        await using var app = await TestApp.StartAsync();
        var (ana, beto) = (await app.GamerAsync(), await app.GamerAsync());
        await using var socket = await ana.ConnectAsync();
        var code = await ana.CreateGroupAsync();
        await beto.JoinAsync(code);
        await beto.ReadyAsync();
        await ana.SettingsAsync(new { category = "air" });
        await beto.PostAsync("groups/leave");
        await socket.NextAsync("group", m => m.GetProperty("group").GetProperty("revision").GetInt64() >= 5);

        var revisions = socket.All.Where(m => m.GetProperty("type").GetString() == "group")
            .Select(m => m.GetProperty("group").GetProperty("revision").GetInt64()).ToList();
        Assert.Equal(revisions.Order(), revisions);
        Assert.Equal(revisions.Distinct(), revisions);
    }

    [Fact]
    public async Task ClientDataIsLimited()
    {
        await using var app = await TestApp.StartAsync();
        var ana = await app.GamerAsync();
        await using var socket = await ana.ConnectAsync();

        await socket.SendAsync("ping");
        await socket.SendAsync(new string('a', 5000));

        await socket.Closed;
        Assert.Equal(WebSocketCloseStatus.MessageTooBig, socket.CloseStatus);
    }

    [Fact]
    public async Task StoppingTheApiClosesTheConnections()
    {
        var app = await TestApp.StartAsync();
        await using var socket = await (await app.GamerAsync()).ConnectAsync();

        app.Service<Hub>().CloseAll();

        await socket.Closed;
        Assert.Equal(WebSocketCloseStatus.EndpointUnavailable, socket.CloseStatus);
        await app.DisposeAsync();
    }

    [Fact]
    public async Task PresenceCancelsTheSearchAfterTheGraceAndLeavesAfterAMinute()
    {
        await using var app = await TestApp.StartAsync();
        var (ana, beto) = (await app.GamerAsync(), await app.GamerAsync());
        await using var socket = await ana.ConnectAsync();
        var other = await beto.ConnectAsync();
        await Gaming.ReadyGroupAsync(ana, beto);
        await ana.PostAsync("groups/start");

        await other.DisposeAsync();
        await DisconnectedAsync(app, beto);
        app.Clock.Advance(TimeSpan.FromSeconds(9));
        await app.TickAsync();
        Assert.Equal("searching", (await ana.GroupAsync()).Status());

        app.Clock.Advance(TimeSpan.FromSeconds(1));
        await app.TickAsync();

        var message = await socket.NextAsync("search", m => m.GetProperty("status").GetString() == "cancelled");
        Assert.Equal("member_offline", message.GetProperty("reason").GetString());
        var group = await ana.GroupAsync();
        Assert.Equal("menu", group.Status());
        Assert.False(Member(group, beto).GetProperty("online").GetBoolean());

        app.Clock.Advance(TimeSpan.FromSeconds(49));
        await app.TickAsync();
        Assert.Equal(2, (await ana.GroupAsync()).Members().Count);
        app.Clock.Advance(TimeSpan.FromSeconds(1));
        await app.TickAsync();
        Assert.Equal([ana.Id], (await ana.GroupAsync()).Members());
    }

    [Fact]
    public async Task ReconnectingWithinTheGraceChangesNothing()
    {
        await using var app = await TestApp.StartAsync();
        var ana = await app.GamerAsync();
        var first = await ana.ConnectAsync();
        await Gaming.ReadyGroupAsync(ana);
        await ana.PostAsync("groups/start");
        var revision = (await ana.GroupAsync()).GetProperty("revision").GetInt64();

        await first.DisposeAsync();
        await DisconnectedAsync(app, ana);
        app.Clock.Advance(TimeSpan.FromSeconds(5));
        await using var second = await ana.ConnectAsync();
        app.Clock.Advance(TimeSpan.FromSeconds(30));
        await app.TickAsync();

        var group = await ana.GroupAsync();
        Assert.Equal("searching", group.Status());
        Assert.Equal(revision, group.GetProperty("revision").GetInt64());
    }

    [Fact]
    public async Task ARacingPlayerIsNotRemovedForBeingOffline()
    {
        await using var app = await TestApp.StartAsync();
        var ana = await app.GamerAsync();
        var id = await app.RaceAsync("private", ana);
        await app.TickAsync();

        app.Clock.Advance(TimeSpan.FromMinutes(2));
        await app.TickAsync();
        Assert.Equal([ana.Id], (await ana.GroupAsync()).Members());

        await app.InternalAsync($"{id}/result", Gaming.Result("abandoned"));
        await app.TickAsync();
        Assert.Equal(JsonValueKind.Null, (await ana.GroupAsync()).ValueKind);
    }

    [Fact]
    public async Task ASlowClientIsCutWithoutHoldingBackTheRest()
    {
        var stuck = new StuckSocket();
        var connection = new ClientConnection(stuck);
        var running = connection.RunAsync(() => Task.FromResult<Message>(new FriendsMessage()), default);

        for (var i = 0; i <= ClientConnection.QueueLimit; i++)
            connection.Send(new FriendsMessage());

        await running.WaitAsync(TimeSpan.FromSeconds(5));
        Assert.Equal(WebSocketState.Aborted, stuck.State);
    }

    /// <summary>El cliente ve el cierre antes de que el servidor lo anote.</summary>
    private static async Task DisconnectedAsync(TestApp app, Gamer gamer)
    {
        var hub = app.Service<Hub>();
        for (var i = 0; i < 500 && hub.IsConnected(gamer.Id); i++)
            await Task.Delay(10);
        Assert.False(hub.IsConnected(gamer.Id));
    }

    private static JsonElement Member(JsonElement group, Gamer gamer) => group.GetProperty("members")
        .EnumerateArray().Single(m => m.GetProperty("playerId").GetGuid() == gamer.Id);

    /// <summary>Un cliente que no lee: el envío nunca termina.</summary>
    private sealed class StuckSocket : WebSocket
    {
        private readonly TaskCompletionSource _aborted = new(TaskCreationOptions.RunContinuationsAsynchronously);
        private WebSocketState _state = WebSocketState.Open;

        public override WebSocketCloseStatus? CloseStatus => null;
        public override string? CloseStatusDescription => null;
        public override WebSocketState State => _state;
        public override string? SubProtocol => null;

        public override void Abort()
        {
            _state = WebSocketState.Aborted;
            _aborted.TrySetResult();
        }

        public override Task SendAsync(
            ArraySegment<byte> buffer, WebSocketMessageType messageType, bool endOfMessage, CancellationToken ct) =>
            BlockAsync(ct);

        public override async Task<WebSocketReceiveResult> ReceiveAsync(
            ArraySegment<byte> buffer, CancellationToken ct)
        {
            await BlockAsync(ct);
            throw new WebSocketException();
        }

        private async Task BlockAsync(CancellationToken ct)
        {
            await _aborted.Task.WaitAsync(ct);
            throw new WebSocketException("cortado");
        }

        public override Task CloseAsync(WebSocketCloseStatus status, string? description, CancellationToken ct) =>
            Task.CompletedTask;

        public override Task CloseOutputAsync(
            WebSocketCloseStatus status, string? description, CancellationToken ct) => Task.CompletedTask;

        public override void Dispose()
        {
        }
    }
}
