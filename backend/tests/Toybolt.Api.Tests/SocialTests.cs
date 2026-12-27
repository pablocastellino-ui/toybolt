using System.Net;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using Toybolt.Api.Data;
using Toybolt.Api.Social;

namespace Toybolt.Api.Tests;

public sealed class SocialTests
{
    [Fact]
    public async Task FriendRequestsAreAcceptedRemovedAndCrossed()
    {
        await using var app = await TestApp.StartAsync();
        var (ana, beto, carla) =
            (await app.GamerAsync("Ana"), await app.GamerAsync("Beto"), await app.GamerAsync("Carla"));
        await using var socket = await beto.ConnectAsync();

        await ana.PostAsync("friends/requests", new { friendCode = beto.FriendCode.ToLowerInvariant() });
        await socket.NextAsync("friends");
        Assert.Equal(["Ana"], await NamesAsync(beto, "incoming"));
        Assert.Equal(["Beto"], await NamesAsync(ana, "outgoing"));
        await ana.FailsAsync(HttpMethod.Post, $"friends/{beto.Id}/accept", 404, "request_not_found");
        await carla.FailsAsync(HttpMethod.Post, $"friends/{ana.Id}/accept", 404, "request_not_found");
        await beto.PostAsync($"friends/{ana.Id}/accept");
        Assert.Equal(["Beto"], await NamesAsync(ana, "friends"));
        await ana.FailsAsync(HttpMethod.Post, "friends/requests", 409, "already_friends", new { playerId = beto.Id });

        var online = (await ana.GetAsync("friends")).Body.GetProperty("friends")[0];
        Assert.True(online.GetProperty("online").GetBoolean());

        await ana.OkAsync(HttpMethod.Delete, $"friends/{beto.Id}");
        Assert.Empty(await NamesAsync(beto, "friends"));

        // Cruzadas: quedan como amigos.
        await ana.PostAsync("friends/requests", new { playerId = carla.Id });
        await carla.PostAsync("friends/requests", new { friendCode = ana.FriendCode });
        Assert.Equal(["Carla"], await NamesAsync(ana, "friends"));

        foreach (var friendCode in new[] { "ZZZZ", "ZZZZZZZZ", "A\0AAAAAA" })
            await ana.FailsAsync(HttpMethod.Post, "friends/requests", 404, "player_not_found", new { friendCode });
        await ana.FailsAsync(HttpMethod.Post, "friends/requests", 400, "invalid_request", new { playerId = ana.Id });
        await ana.FailsAsync(HttpMethod.Post, "friends/requests", 400, "invalid_request", new { });

        static async Task<List<string>> NamesAsync(Gamer gamer, string list) =>
            (await gamer.GetAsync("friends")).Body.GetProperty(list).EnumerateArray()
                .Select(p => p.GetProperty("displayName").GetString()!).ToList();
    }

    [Fact]
    public async Task SimultaneousCrossedRequestsLeaveOneFriendship()
    {
        await using var app = await TestApp.StartAsync();
        var (ana, beto) = (await app.GamerAsync(), await app.GamerAsync());

        await Task.WhenAll(
            ana.PostAsync("friends/requests", new { playerId = beto.Id }),
            beto.PostAsync("friends/requests", new { playerId = ana.Id }));

        var friendship = Assert.Single(await app.QueryAsync(db => db.Friendships.ToListAsync()));
        Assert.True(friendship.Accepted);
    }

    [Fact]
    public async Task BlockingEndsFriendshipInvitesAndRequests()
    {
        await using var app = await TestApp.StartAsync();
        var (ana, beto) = (await app.GamerAsync(), await app.GamerAsync("Beto"));
        await ana.BefriendAsync(beto);
        await beto.CreateGroupAsync();
        await beto.PostAsync("groups/invites", new { playerId = ana.Id });

        await ana.OkAsync(HttpMethod.Put, $"blocks/{beto.Id}");
        await ana.OkAsync(HttpMethod.Put, $"blocks/{beto.Id}");

        var blocked = (await ana.GetAsync("blocks")).Body.GetProperty("players");
        Assert.Equal("Beto", Assert.Single(blocked.EnumerateArray()).GetProperty("displayName").GetString());
        Assert.Equal(0, await app.QueryAsync(db => db.PartyInvites.CountAsync()));
        Assert.Equal(0, await app.QueryAsync(db => db.Friendships.CountAsync()));
        (await beto.PostAsync("friends/requests", new { playerId = ana.Id })).Expect(HttpStatusCode.NoContent);
        Assert.Equal(0, await app.QueryAsync(db => db.Friendships.CountAsync()));
        await beto.FailsAsync(HttpMethod.Post, "groups/invites", 404, "player_not_found", new { playerId = ana.Id });

        await ana.OkAsync(HttpMethod.Delete, $"blocks/{beto.Id}");
        Assert.Empty((await ana.GetAsync("blocks")).Body.GetProperty("players").EnumerateArray());
        await ana.FailsAsync(HttpMethod.Put, $"blocks/{ana.Id}", 400, "invalid_request");
        await ana.FailsAsync(HttpMethod.Put, $"blocks/{Guid.NewGuid()}", 404, "player_not_found");
    }

    [Fact]
    public async Task ReportsAreStoredAndValidated()
    {
        await using var app = await TestApp.StartAsync();
        var (ana, beto) = (await app.GamerAsync(), await app.GamerAsync());

        await ana.PostAsync("reports", new { playerId = beto.Id, reason = "abuse", comment = "insultos" });

        var report = Assert.Single(await app.QueryAsync(db => db.Reports.ToListAsync()));
        Assert.Equal(("abuse", "insultos", beto.Id), (report.Reason, report.Comment!, report.TargetId));
        foreach (var bad in new object[]
        {
            new { reason = "abuse" }, new { playerId = beto.Id, reason = "x" },
            new { playerId = ana.Id, reason = "abuse" },
            new { playerId = beto.Id, reason = "other", comment = new string('a', 501) },
        })
        {
            await ana.FailsAsync(HttpMethod.Post, "reports", 400, "invalid_request", bad);
        }

        await ana.FailsAsync(HttpMethod.Post, "reports", 404, "player_not_found",
            new { playerId = Guid.NewGuid(), reason = "name" });
    }

    [Fact]
    public async Task ChatIsFilteredLimitedKeptThirtyDaysAndRespectsBlocks()
    {
        await using var app = await TestApp.StartAsync();
        var (ana, beto, carla) = (await app.GamerAsync("Ana"), await app.GamerAsync(), await app.GamerAsync());
        await Gaming.ReadyGroupAsync(ana, beto, carla);
        await using var anaSocket = await ana.ConnectAsync();
        await using var betoSocket = await beto.ConnectAsync();
        await using var carlaSocket = await carla.ConnectAsync();
        await carla.OkAsync(HttpMethod.Put, $"blocks/{ana.Id}");

        await ana.PostAsync("groups/messages", new { text = "hola mierda" });

        var chat = await betoSocket.NextAsync("chat");
        Assert.Equal("hola ******", chat.GetProperty("text").GetString());
        Assert.Equal("Ana", chat.GetProperty("displayName").GetString());
        Assert.Equal(ana.Id, chat.GetProperty("playerId").GetGuid());
        await anaSocket.NextAsync("chat");
        // Lo que escribe el bloqueado no llega, ni al revés.
        await carla.PostAsync("groups/messages", new { text = "chau" });
        await betoSocket.NextAsync("chat", m => m.GetProperty("text").GetString() == "chau");
        await ana.PostAsync("groups/messages", new { text = "fin" });
        await betoSocket.NextAsync("chat", m => m.GetProperty("text").GetString() == "fin");
        await anaSocket.NextAsync("chat", m => m.GetProperty("text").GetString() == "fin");
        Assert.DoesNotContain(anaSocket.All, Chat("chau"));
        Assert.DoesNotContain(carlaSocket.All, Chat("fin"));
        Assert.DoesNotContain(carlaSocket.All, Chat("hola ******"));

        await ana.FailsAsync(HttpMethod.Post, "groups/messages", 400, "invalid_request", new { text = "  " });
        await ana.FailsAsync(
            HttpMethod.Post, "groups/messages", 400, "invalid_request", new { text = new string('a', 201) });
        for (var i = 0; i < 3; i++)
            await ana.PostAsync("groups/messages", new { text = "x" });
        await ana.FailsAsync(HttpMethod.Post, "groups/messages", 429, "rate_limited", new { text = "x" });
        app.Clock.Advance(TimeSpan.FromSeconds(10));
        await ana.PostAsync("groups/messages", new { text = "x" });

        app.Clock.Advance(TimeSpan.FromDays(30) - TimeSpan.FromSeconds(5));
        await app.TickAsync();
        Assert.Equal(1, await app.QueryAsync(db => db.ChatMessages.CountAsync()));

        static Predicate<JsonElement> Chat(string text) => m =>
            m.GetProperty("type").GetString() == "chat" && m.GetProperty("text").GetString() == text;
    }

    [Theory]
    [InlineData("sos un PUTO", "sos un ****")]
    [InlineData("qué Mierda!", "qué ******!")]
    [InlineData("m1erda y put@", "****** y ****")]
    [InlineData("puuuuta, idiota.", "*******, ******.")]
    [InlineData("imbécil coño", "******* ****")]
    [InlineData("sh1t a$$ 455", "**** *** 455")]
    public void TheFilterMasksWords(string text, string expected) => Assert.Equal(expected, LanguageFilter.Mask(text));

    [Theory]
    [InlineData("computadora disputa reputación")]
    [InlineData("assassin class as bass")]
    [InlineData("cono de helado, Scunthorpe, pollo")]
    [InlineData("año 2024, 100 vueltas!!")]
    public void TheFilterLeavesInnocentWords(string text) => Assert.Equal(text, LanguageFilter.Mask(text));

    [Theory]
    [InlineData("Ana", "Ana")]
    [InlineData("  Be‮to\u0007  ", "Beto")]
    [InlineData("abcdefghijklmnopqrstuvwxyz0123", "abcdefghijklmnopqrstuvwx")]
    public void VisibleNamesAreCleaned(string name, string expected) => Assert.Equal(expected, Names.Visible(name));

    [Theory]
    [InlineData("")]
    [InlineData("‎‏ ")]
    [InlineData("el puto amo")]
    public void BadNamesAreReplaced(string name) => Assert.Matches("^Jugador-[2-9A-Z]{4}$", Names.Visible(name));

    [Fact]
    public async Task ExistingPlayersGetAFriendCodeInTheMigration()
    {
        var options = new DbContextOptionsBuilder<ToyboltDbContext>()
            .UseNpgsql(await Postgres.NewDatabaseAsync()).Options;
        await using var db = new ToyboltDbContext(options);
        var migrator = db.GetService<IMigrator>();
        await migrator.MigrateAsync("InitialCreate");
        await db.Database.ExecuteSqlRawAsync("""
            INSERT INTO players (id, display_name, created_at)
            SELECT gen_random_uuid(), 'viejo', now() FROM generate_series(1, 50);
            """);

        await migrator.MigrateAsync();

        var codes = await db.Players.Select(p => p.FriendCode).ToListAsync();
        Assert.Equal(50, codes.Distinct().Count());
        Assert.All(codes, code => Assert.Matches("^[2-9A-HJ-NP-Z]{8}$", code));
        Npgsql.NpgsqlConnection.ClearPool((Npgsql.NpgsqlConnection)db.Database.GetDbConnection());
    }
}
