using System.Net;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Toybolt.Api.Matches;
using Toybolt.Domain;

namespace Toybolt.Api.Tests;

public sealed class MatchmakingTests
{
    [Fact]
    public async Task SixteenPlayersStartAtOnceWithoutSplittingGroups()
    {
        await using var app = await TestApp.StartAsync();
        var gamers = await app.GamersAsync(18);
        var groups = new[] { gamers[..4], gamers[4..8], gamers[8..11], gamers[11..14], gamers[14..18] };
        foreach (var group in groups)
        {
            await Gaming.ReadyGroupAsync(group);
            await group[0].PostAsync("groups/start");
            app.Clock.Advance(TimeSpan.FromSeconds(1));
        }

        await app.TickAsync();
        // 4 + 4 + 3 + 3 no llegan a 16 y los 4 últimos no caben enteros.
        Assert.Empty(app.GameHost.Requests);

        var two = await app.GamersAsync(2);
        await Gaming.ReadyGroupAsync(two);
        await two[0].PostAsync("groups/start");
        await app.TickAsync();

        var request = Assert.Single(app.GameHost.Requests);
        Assert.Equal((16, 16, 3, "kitchen", "ground"),
            (request.Players, request.Participants, request.Laps, request.Track, request.Category));
        Assert.Equal(64, request.TicketKey.Length);
        foreach (var gamer in gamers[..14].Concat(two))
            Assert.NotEqual(JsonValueKind.Null, (await MatchAsync(gamer)).ValueKind);
        foreach (var gamer in gamers[14..])
            Assert.Equal(JsonValueKind.Null, (await MatchAsync(gamer)).ValueKind);
        Assert.Equal("searching", (await gamers[14].GroupAsync()).Status());
        var racing = await gamers[0].GroupAsync();
        Assert.Equal("racing", racing.Status());
        Assert.All(racing.GetProperty("members").EnumerateArray(), m =>
        {
            Assert.False(m.GetProperty("ready").GetBoolean());
            Assert.True(m.GetProperty("racing").GetBoolean());
        });

        static async Task<JsonElement> MatchAsync(Gamer gamer) =>
            (await gamer.GetAsync("matches/current")).Body.GetProperty("match");
    }

    [Fact]
    public async Task BotsFillAfterFortyFiveSeconds()
    {
        await using var app = await TestApp.StartAsync();
        var ana = await app.GamerAsync();
        await using var socket = await ana.ConnectAsync();
        await Gaming.ReadyGroupAsync(ana);
        await ana.PostAsync("groups/start");
        await socket.NextAsync("search", m => m.GetProperty("status").GetString() == "searching");

        app.Clock.Advance(TimeSpan.FromSeconds(44));
        await app.TickAsync();
        Assert.Empty(app.GameHost.Requests);
        Assert.Equal(44, (await ana.GroupAsync()).GetProperty("searchSeconds").GetInt32());

        app.Clock.Advance(TimeSpan.FromSeconds(1));
        await app.TickAsync();

        Assert.Equal(1, Assert.Single(app.GameHost.Requests).Players);
        var match = (await socket.NextAsync("match")).GetProperty("match");
        Assert.Equal(0, match.GetProperty("seat").GetInt32());
        Assert.Equal("CERTIFICADO", match.GetProperty("certificate").GetString());
    }

    [Fact]
    public async Task ProtocolsAndCategoriesDoNotMix()
    {
        await using var app = await TestApp.StartAsync();
        var gamers = await app.GamersAsync(3);
        gamers[1].Version = 10;
        foreach (var gamer in gamers)
            await Gaming.ReadyGroupAsync(gamer);
        await gamers[2].SettingsAsync(new { category = "air" });
        foreach (var gamer in gamers)
            await gamer.PostAsync("groups/start");

        app.Clock.Advance(TimeSpan.FromSeconds(45));
        await app.TickAsync();

        Assert.Equal(3, app.GameHost.Requests.Count);
        Assert.All(app.GameHost.Requests, r => Assert.Equal(1, r.Players));
    }

    [Fact]
    public void TheSkillMarginGrowsWithTheWait()
    {
        var now = DateTime.UtcNow;
        QueueEntry Entry(double skill, int waited, int size = 1) =>
            new(Guid.NewGuid(), 9, "ground", size, skill, now - TimeSpan.FromSeconds(waited));
        int[] Sizes(params QueueEntry[] entries) => Matchmaking
            .Form(entries, now, TimeSpan.FromSeconds(45), 8)
            .Select(race => race.Sum(e => e.Size)).ToArray();

        Assert.Equal([8], Sizes(Entry(25, 9, 4), Entry(29, 0, 4)));
        Assert.Empty(Sizes(Entry(25, 9, 4), Entry(29.5, 0, 4)));
        Assert.Equal([8], Sizes(Entry(25, 10, 4), Entry(33, 0, 4)));
        Assert.Empty(Sizes(Entry(25, 10, 4), Entry(34, 0, 4)));
        // Vencida la espera, quien queda fuera del margen corre aparte con bots.
        Assert.Equal([1], Sizes(Entry(25, 45), Entry(60, 0)));
        Assert.Equal([1, 1], Sizes(Entry(25, 45), Entry(60, 45)));
        Assert.Empty(Sizes(Entry(25, 44, 4), Entry(25, 0, 3)));
    }

    [Fact]
    public async Task LeavingJoiningCancellingAndUnreadyingStopTheSearch()
    {
        await using var app = await TestApp.StartAsync();
        var (ana, beto, carla) = (await app.GamerAsync(), await app.GamerAsync(), await app.GamerAsync());
        await using var socket = await ana.ConnectAsync();
        await Gaming.ReadyGroupAsync(ana, beto);
        var code = (await ana.GroupAsync()).GetProperty("code").GetString()!;

        await SearchAsync();
        await beto.PostAsync("groups/leave");
        await CancelledAsync("member_left");

        await SearchAsync();
        await carla.JoinAsync(code);
        await CancelledAsync("member_joined");

        await carla.ReadyAsync();
        await SearchAsync();
        await carla.PostAsync("groups/cancel");
        await CancelledAsync("by_player");

        await SearchAsync();
        await carla.ReadyAsync(false);
        await CancelledAsync("by_player");

        app.Clock.Advance(TimeSpan.FromSeconds(5));
        await carla.PostAsync("groups/cancel");
        Assert.Equal("menu", (await ana.GroupAsync()).Status());

        async Task SearchAsync()
        {
            await ana.PostAsync("groups/start");
            Assert.Equal("searching", (await ana.GroupAsync()).Status());
            await ana.FailsAsync(HttpMethod.Post, "groups/start", 409, "group_busy");
            await ana.FailsAsync(HttpMethod.Put, "groups/settings", 409, "group_busy", new { mode = "private" });
            await ana.FailsAsync(HttpMethod.Post, "groups/leader", 409, "group_busy", new { playerId = ana.Id });
            await ana.FailsAsync(HttpMethod.Post, "groups/kick", 409, "group_busy", new { playerId = beto.Id });
        }

        async Task CancelledAsync(string reason)
        {
            await socket.NextAsync("search", m =>
                m.GetProperty("status").GetString() == "cancelled" && m.GetProperty("reason").GetString() == reason);
            Assert.Equal("menu", (await ana.GroupAsync()).Status());
        }
    }

    [Fact]
    public async Task StartChecksReadinessAndSize()
    {
        await using var app = await TestApp.StartAsync();
        var gamers = await app.GamersAsync(5);
        var code = await gamers[0].CreateGroupAsync();
        await gamers[0].FailsAsync(HttpMethod.Post, "groups/start", 409, "not_ready");
        foreach (var gamer in gamers.Skip(1))
            await gamer.JoinAsync(code);
        await gamers[0].FailsAsync(HttpMethod.Post, "groups/start", 409, "group_too_large");

        await gamers[0].SettingsAsync(new { mode = "private" });
        await gamers[0].FailsAsync(HttpMethod.Post, "groups/start", 409, "not_ready");
        foreach (var gamer in gamers)
            await gamer.ReadyAsync();
        (await gamers[0].PostAsync("groups/start")).Expect(HttpStatusCode.Accepted);
        await app.LaunchesAsync();
        Assert.Equal((5, 16), (app.GameHost.Requests.Single().Players, app.GameHost.Requests.Single().Participants));
    }

    [Fact]
    public async Task WithoutAGameHostStartAnswersNoCapacity()
    {
        await using var app = await TestApp.StartAsync(new() { ["GameHost:Url"] = "", ["GameHost:Key"] = "" });
        var ana = await app.GamerAsync();
        await Gaming.ReadyGroupAsync(ana);

        await ana.FailsAsync(HttpMethod.Post, "groups/start", 503, "no_capacity");
        await ana.SettingsAsync(new { mode = "private" });
        await ana.FailsAsync(HttpMethod.Post, "groups/start", 503, "no_capacity");
        (await app.InternalAsync($"{Guid.NewGuid()}/result", Gaming.Result("failed"), "x"))
            .Expect(HttpStatusCode.Unauthorized);
    }
}

public sealed class MatchTests
{
    [Fact]
    public async Task APrivateRaceFillsWithBotsAndHandsOutTickets()
    {
        await using var app = await TestApp.StartAsync();
        var (ana, beto) = (await app.GamerAsync("Ana"), await app.GamerAsync("Beto"));
        await using var socket = await beto.ConnectAsync();
        await Gaming.ReadyGroupAsync(ana, beto);
        await ana.SettingsAsync(new { mode = "private", track = "test_track", laps = 2, participants = 4 });

        await ana.PostAsync("groups/start");
        await app.LaunchesAsync();

        var request = Assert.Single(app.GameHost.Requests);
        Assert.Equal((2, 4, 2, "test_track"), (request.Players, request.Participants, request.Laps, request.Track));
        var match = (await socket.NextAsync("match")).GetProperty("match");
        Assert.Equal(request.MatchId, match.GetProperty("id").GetGuid());
        Assert.Equal(("127.0.0.1", 7777),
            (match.GetProperty("host").GetString(), match.GetProperty("port").GetInt32()));
        Assert.Equal(["Ana", "Beto"], match.GetProperty("players").EnumerateArray()
            .Select(p => p.GetProperty("displayName").GetString()).Order());
        var seat = (byte)match.GetProperty("seat").GetInt32();
        var key = Convert.FromHexString(request.TicketKey);
        Check(match.GetProperty("ticket").GetString()!);

        app.Clock.Advance(TimeSpan.FromMinutes(1));
        Check((await beto.PostAsync($"matches/{request.MatchId}/ticket")).Text("ticket"));
        Check((await beto.GetAsync("matches/current")).Body.GetProperty("match").GetProperty("ticket").GetString()!);

        var outsider = await app.GamerAsync();
        await outsider.FailsAsync(HttpMethod.Post, $"matches/{request.MatchId}/ticket", 404, "match_not_found");
        await ana.FailsAsync(HttpMethod.Put, "groups/settings", 409, "group_busy", new { laps = 3 });
        await ana.FailsAsync(HttpMethod.Post, "groups/leader", 409, "group_busy", new { playerId = beto.Id });
        await ana.FailsAsync(HttpMethod.Post, "groups/start", 409, "group_busy");
        // En carrera sí se puede expulsar, y quien sigue corriendo conserva su carrera.
        await ana.PostAsync("groups/kick", new { playerId = beto.Id });
        await beto.PostAsync($"matches/{request.MatchId}/ticket");
        Assert.NotNull((await app.QueryAsync(db => db.Races.SingleAsync())).TicketKey);

        void Check(string ticket)
        {
            var bytes = Convert.FromBase64String(ticket);
            var expires = (uint)app.Clock.GetUtcNow().ToUnixTimeSeconds() + 120;
            Assert.Equal(Tickets.Create(key, request.MatchId, seat, expires), bytes);
        }
    }

    [Fact]
    public void TicketsMatchTheSharedSamples()
    {
        var folder = new DirectoryInfo(AppContext.BaseDirectory);
        while (!File.Exists(Path.Combine(folder!.FullName, "samples", "ticket.json")))
            folder = folder.Parent;
        var sample = JsonDocument.Parse(File.ReadAllText(Path.Combine(folder.FullName, "samples", "ticket.json")))
            .RootElement;
        var key = Convert.FromHexString(sample.GetProperty("ticketKey").GetString()!);
        var id = sample.GetProperty("matchId").GetGuid();

        foreach (var ticket in sample.GetProperty("tickets").EnumerateArray())
        {
            var made = Tickets.Create(
                key, id, ticket.GetProperty("seat").GetByte(), ticket.GetProperty("expires").GetUInt32());
            Assert.Equal(ticket.GetProperty("ticket").GetString(), Convert.ToBase64String(made));
        }
    }

    [Theory]
    [InlineData("public")]
    [InlineData("private")]
    public async Task AFailedLaunchGoesBackToTheQueueOrTheMenu(string mode)
    {
        await using var app = await TestApp.StartAsync();
        var ana = await app.GamerAsync();
        await using var socket = await ana.ConnectAsync();
        app.GameHost.Fail = true;

        await app.RaceAsync(mode, ana);

        Assert.Equal(["failed"], await app.MatchStatusesAsync());
        Assert.Null((await app.QueryAsync(db => db.Races.SingleAsync())).TicketKey);
        var group = await ana.GroupAsync();
        if (mode == "private")
        {
            Assert.Equal("menu", group.Status());
            var message = await socket.NextAsync("search", m => m.GetProperty("status").GetString() == "cancelled");
            Assert.Equal("no_capacity", message.GetProperty("reason").GetString());
        }
        else
        {
            Assert.Equal("searching", group.Status());
            // Conserva la espera y se reintenta.
            Assert.Equal(45, group.GetProperty("searchSeconds").GetInt32());
            app.GameHost.Fail = false;
            await app.TickAsync();
            Assert.Single(app.GameHost.Requests);
            app.Clock.Advance(TimeSpan.FromSeconds(10));
            await app.TickAsync();
            Assert.Equal("racing", (await ana.GroupAsync()).Status());
        }
    }

    [Theory]
    [InlineData("leave", "member_left")]
    [InlineData("cancel", "by_player")]
    [InlineData("join", "member_joined")]
    public async Task ChangingTheGroupWhileLaunchingAbortsTheRace(string action, string reason)
    {
        await using var app = await TestApp.StartAsync();
        var (ana, beto, carla) = (await app.GamerAsync(), await app.GamerAsync(), await app.GamerAsync());
        var other = await app.GamerAsync();
        await using var socket = await ana.ConnectAsync();
        await Gaming.ReadyGroupAsync(ana, beto);
        await Gaming.ReadyGroupAsync(other);
        await ana.PostAsync("groups/start");
        await other.PostAsync("groups/start");
        app.GameHost.Hold();
        app.Clock.Advance(TimeSpan.FromSeconds(45));
        await app.TickAsync();
        Assert.Equal("starting", (await ana.GroupAsync()).Status());
        await ana.FailsAsync(HttpMethod.Post, "groups/kick", 409, "group_busy", new { playerId = beto.Id });

        if (action == "leave")
            await beto.PostAsync("groups/leave");
        else if (action == "cancel")
            await beto.PostAsync("groups/cancel");
        else
            await carla.JoinAsync((await ana.GroupAsync()).GetProperty("code").GetString()!);

        await socket.NextAsync("search", m => m.GetProperty("status").GetString() == "cancelled"
            && m.GetProperty("reason").GetString() == reason);
        Assert.Equal("menu", (await ana.GroupAsync()).Status());
        // El otro grupo vuelve a la cola sin esperar al GameHost.
        Assert.Equal("searching", (await other.GroupAsync()).Status());

        app.GameHost.Release();
        await app.LaunchesAsync();

        var matchId = app.GameHost.Requests.Single().MatchId;
        Assert.Equal([matchId], app.GameHost.Stopped);
        Assert.Equal(["aborted"], await app.MatchStatusesAsync());
        Assert.Equal(0, await app.QueryAsync(db => db.RacePlayers.CountAsync(p => p.Active)));
        Assert.Equal("menu", (await ana.GroupAsync()).Status());
        Assert.DoesNotContain(socket.All, m => m.GetProperty("type").GetString() == "match");
    }

    [Fact]
    public async Task GoneRevokesTheTicketAndRepeatsAreHarmless()
    {
        await using var app = await TestApp.StartAsync();
        var (ana, beto) = (await app.GamerAsync(), await app.GamerAsync());
        var id = await app.RaceAsync("private", ana, beto);
        var seat = (await beto.GetAsync("matches/current")).Body.GetProperty("match").GetProperty("seat").GetInt32();

        (await app.InternalAsync($"{id}/players/{seat}/gone", new { status = "left" }, "mala"))
            .Expect(HttpStatusCode.Unauthorized);
        (await app.InternalAsync($"{id}/players/{seat}/gone", new { status = "x" })).Expect(HttpStatusCode.BadRequest);
        (await app.InternalAsync($"{id}/players/7/gone", new { status = "left" })).Expect(HttpStatusCode.NotFound);
        for (var i = 0; i < 2; i++)
            (await app.InternalAsync($"{id}/players/{seat}/gone", new { status = "left" }))
                .Expect(HttpStatusCode.NoContent);
        await beto.FailsAsync(HttpMethod.Post, $"matches/{id}/ticket", 404, "match_not_found");
        Assert.Equal(JsonValueKind.Null, (await beto.GetAsync("matches/current")).Body.GetProperty("match").ValueKind);
        Assert.Equal("racing", (await ana.GroupAsync()).Status());

        var result = Gaming.Result("finished", (1 - seat, 1, "finished"), (seat, 2, "finished"));
        for (var i = 0; i < 2; i++)
            (await app.InternalAsync($"{id}/result", result)).Expect(HttpStatusCode.NoContent);
        // Fuera de orden: después del resultado ya no cambia nada.
        (await app.InternalAsync($"{id}/players/{1 - seat}/gone", new { status = "disconnected" }))
            .Expect(HttpStatusCode.NoContent);
        (await app.InternalAsync($"{id}/result", Gaming.Result("failed"))).Expect(HttpStatusCode.NoContent);

        Assert.Equal(["finished"], await app.MatchStatusesAsync());
        var players = await app.QueryAsync(db => db.RacePlayers.OrderBy(p => p.Seat).ToListAsync());
        Assert.Equal("left", players[seat].Status);
        Assert.Equal("finished", players[1 - seat].Status);
        Assert.Null((await app.QueryAsync(db => db.Races.SingleAsync())).TicketKey);
        await ana.FailsAsync(HttpMethod.Post, $"matches/{id}/ticket", 404, "match_not_found");
        Assert.Equal("menu", (await ana.GroupAsync()).Status());
        (await app.InternalAsync($"{Guid.NewGuid()}/result", Gaming.Result("failed")))
            .Expect(HttpStatusCode.NotFound);
    }

    [Fact]
    public async Task TheResultReachesEveryPlayer()
    {
        await using var app = await TestApp.StartAsync();
        var ana = await app.GamerAsync();
        await using var socket = await ana.ConnectAsync();
        var id = await app.RaceAsync("private", ana);

        await app.InternalAsync($"{id}/result", Gaming.Result("finished", (0, 1, "finished")));

        var message = await socket.NextAsync("result");
        Assert.Equal(id, message.GetProperty("matchId").GetGuid());
        Assert.Equal("finished", message.GetProperty("outcome").GetString());
        Assert.Equal(1001, message.GetProperty("players")[0].GetProperty("finishTick").GetInt32());
        await socket.NextAsync("group", m => m.GetProperty("group").Status() == "menu");
    }

    [Fact]
    public async Task OnlyFinishedPublicRacesChangeSkill()
    {
        await using var app = await TestApp.StartAsync();
        var (ana, beto) = (await app.GamerAsync(), await app.GamerAsync());
        var result = Gaming.Result("finished", (0, 1, "finished"), (1, 2, "finished"));

        var id = await app.RaceAsync("private", ana, beto);
        await app.InternalAsync($"{id}/result", result);
        Assert.Equal(0, await app.QueryAsync(db => db.Ratings.CountAsync()));

        await ana.SettingsAsync(new { mode = "public" });
        await ana.ReadyAsync();
        await beto.ReadyAsync();
        await ana.PostAsync("groups/start");
        app.Clock.Advance(TimeSpan.FromSeconds(45));
        await app.TickAsync();
        id = app.GameHost.Requests.Last().MatchId;
        await app.InternalAsync($"{id}/result", result);

        var seats = await app.QueryAsync(db => db.RacePlayers.Where(p => p.MatchId == id)
            .OrderBy(p => p.Seat).ToListAsync());
        var ratings = await app.QueryAsync(db => db.Ratings.ToDictionaryAsync(r => r.PlayerId));
        var winner = ratings[seats[0].PlayerId];
        var loser = ratings[seats[1].PlayerId];
        Assert.True(winner.Mu > Rating.DefaultMu && loser.Mu < Rating.DefaultMu);
        Assert.True(winner.Sigma < Rating.DefaultSigma && loser.Sigma < Rating.DefaultSigma);
        Assert.Equal("ground", winner.Category);
    }

    [Fact]
    public void PlackettLuceMatchesTheReferenceForTwoPlayers()
    {
        var start = new Skill(25, 25.0 / 3);

        var updated = PlackettLuce.Update([start, start], [1, 2]);

        // Valores de openskill para dos jugadores nuevos.
        Assert.Equal(27.63523138347365, updated[0].Mu, 6);
        Assert.Equal(22.36476861652635, updated[1].Mu, 6);
        Assert.Equal(8.065506316323548, updated[0].Sigma, 6);
    }

    [Fact]
    public async Task RepeatedAbandonsDelayPublicSearch()
    {
        await using var app = await TestApp.StartAsync();
        var (ana, beto) = (await app.GamerAsync(), await app.GamerAsync());
        // Sin conexión, la presencia cortaría las búsquedas.
        await using var anaSocket = await ana.ConnectAsync();
        await using var betoSocket = await beto.ConnectAsync();
        await Gaming.ReadyGroupAsync(ana, beto);

        async Task AbandonAsync()
        {
            await ana.ReadyAsync();
            await beto.ReadyAsync();
            await ana.PostAsync("groups/start");
            app.Clock.Advance(TimeSpan.FromSeconds(45));
            await app.TickAsync();
            var id = app.GameHost.Requests.Last().MatchId;
            var seat = await app.QueryAsync(db => db.RacePlayers
                .Where(p => p.MatchId == id && p.PlayerId == beto.Id).Select(p => p.Seat).SingleAsync());
            await app.InternalAsync($"{id}/players/{seat}/gone", new { status = "disconnected" });
            await app.InternalAsync($"{id}/result", Gaming.Result("abandoned"));
        }

        async Task<int?> WaitAsync()
        {
            await ana.ReadyAsync();
            await beto.ReadyAsync();
            var reply = await ana.CallAsync(HttpMethod.Post, "groups/start");
            if (reply.Status == HttpStatusCode.Accepted)
            {
                await ana.PostAsync("groups/cancel");
                return null;
            }

            Assert.Equal((HttpStatusCode.Forbidden, "cooldown"), (reply.Status, reply.ErrorCode));
            return reply.Body.GetProperty("error").GetProperty("retryAfterSeconds").GetInt32();
        }

        await AbandonAsync();
        Assert.Null(await WaitAsync());
        await AbandonAsync();
        Assert.Equal(300, await WaitAsync());
        // La privada no se penaliza.
        await ana.SettingsAsync(new { mode = "private" });
        await ana.PostAsync("groups/start");
        await app.LaunchesAsync();
        await app.InternalAsync($"{app.GameHost.Requests.Last().MatchId}/result", Gaming.Result("abandoned"));
        await ana.SettingsAsync(new { mode = "public" });

        app.Clock.Advance(TimeSpan.FromMinutes(5));
        await AbandonAsync();
        Assert.Equal(900, await WaitAsync());
        app.Clock.Advance(TimeSpan.FromHours(24));
        Assert.Null(await WaitAsync());
    }

    [Fact]
    public async Task ARaceWithoutResultFailsAtThirtyMinutes()
    {
        await using var app = await TestApp.StartAsync();
        var ana = await app.GamerAsync();
        var id = await app.RaceAsync("private", ana);

        app.Clock.Advance(TimeSpan.FromMinutes(29));
        await app.TickAsync();
        Assert.Equal(["running"], await app.MatchStatusesAsync());
        app.Clock.Advance(TimeSpan.FromMinutes(1));
        await app.TickAsync();

        Assert.Equal(["failed"], await app.MatchStatusesAsync());
        Assert.Contains(id, app.GameHost.Stopped);
    }

    [Fact]
    public async Task ARaceTheGameHostForgotFailsAtTheNextCheck()
    {
        await using var app = await TestApp.StartAsync();
        var ana = await app.GamerAsync();
        var id = await app.RaceAsync("private", ana);
        await app.TickAsync();
        app.GameHost.Forgotten[id] = true;

        app.Clock.Advance(TimeSpan.FromSeconds(29));
        await app.TickAsync();
        Assert.Equal(["running"], await app.MatchStatusesAsync());
        app.Clock.Advance(TimeSpan.FromSeconds(1));
        await app.TickAsync();

        Assert.Equal(["failed"], await app.MatchStatusesAsync());
    }

    [Fact]
    public async Task RestartingClosesWhatWasHalfDone()
    {
        await using var app = await TestApp.StartAsync();
        var (ana, beto) = (await app.GamerAsync(), await app.GamerAsync());
        await Gaming.ReadyGroupAsync(ana);
        await Gaming.ReadyGroupAsync(beto);
        await ana.SettingsAsync(new { mode = "private" });
        app.GameHost.Hold();
        await ana.PostAsync("groups/start");
        await beto.PostAsync("groups/start");

        await app.QueryAsync(async db =>
        {
            await new MatchService(db, app.GameHost, null!, null!, null!, app.Clock, null!)
                .RecoverAsync(CancellationToken.None);
            return 0;
        });

        Assert.Equal(["failed"], await app.MatchStatusesAsync());
        Assert.Equal("menu", (await ana.GroupAsync()).Status());
        Assert.Equal("menu", (await beto.GroupAsync()).Status());
        app.GameHost.Release();
        await app.LaunchesAsync();
        Assert.Equal(["failed"], await app.MatchStatusesAsync());
    }
}
