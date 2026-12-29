using System.Net;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;

namespace Toybolt.Api.Tests;

public sealed class GroupTests
{
    [Fact]
    public async Task ANewGroupHasTheDefaultsAndACode()
    {
        await using var app = await TestApp.StartAsync();
        var ana = await app.GamerAsync("Ana");
        Assert.Equal(JsonValueKind.Null, (await ana.GroupAsync()).ValueKind);

        var group = (await ana.PostAsync("groups")).Expect(HttpStatusCode.Created).Body;

        Assert.Matches("^[2-9A-HJ-NP-Z]{6}$", group.GetProperty("code").GetString());
        Assert.Equal("code", group.GetProperty("privacy").GetString());
        Assert.Equal("public", group.GetProperty("mode").GetString());
        Assert.Equal("ground", group.GetProperty("category").GetString());
        Assert.Equal("kitchen", group.GetProperty("track").GetString());
        Assert.Equal(3, group.GetProperty("laps").GetInt32());
        Assert.Equal(16, group.GetProperty("participants").GetInt32());
        Assert.Equal("menu", group.Status());
        Assert.Equal(1, group.GetProperty("revision").GetInt64());
        Assert.Equal(ana.Id, group.GetProperty("leaderId").GetGuid());
        var member = group.GetProperty("members")[0];
        Assert.Equal("Ana", member.GetProperty("displayName").GetString());
        Assert.False(member.GetProperty("ready").GetBoolean());
        await ana.FailsAsync(HttpMethod.Post, "groups", 409, "already_in_group");
    }

    [Fact]
    public async Task GroupRoutesNeedAProtocolAndAToken()
    {
        await using var app = await TestApp.StartAsync();
        var ana = await app.GamerAsync();

        foreach (var value in new string?[] { null, "x", "0", "-1", "1.5" })
        {
            (string, string)[] headers = value is null ? [] : [("X-Toybolt-Protocol", value)];
            var reply = await app.Api.CallAsync(HttpMethod.Post, "/v1/groups", bearer: ana.Token, headers: headers);
            Assert.Equal("invalid_request", reply.Expect(HttpStatusCode.BadRequest).ErrorCode);
        }

        (await app.Api.CallAsync(HttpMethod.Post, "/v1/groups")).Expect(HttpStatusCode.Unauthorized);
        (await app.Api.CallAsync(HttpMethod.Get, "/v1/friends")).Expect(HttpStatusCode.Unauthorized);
        (await app.Api.CallAsync(HttpMethod.Get, "/v1/ws")).Expect(HttpStatusCode.Unauthorized);
    }

    [Theory]
    [InlineData("POST", "groups/leave")]
    [InlineData("PUT", "groups/ready")]
    [InlineData("PUT", "groups/settings")]
    [InlineData("POST", "groups/leader")]
    [InlineData("POST", "groups/kick")]
    [InlineData("POST", "groups/invites")]
    [InlineData("POST", "groups/invite-tokens")]
    [InlineData("POST", "groups/messages")]
    [InlineData("POST", "groups/start")]
    [InlineData("POST", "groups/cancel")]
    public async Task ActionsWithoutAGroupAnswerNotInGroup(string method, string path)
    {
        await using var app = await TestApp.StartAsync();
        var ana = await app.GamerAsync();

        await ana.FailsAsync(new(method), path, 409, "not_in_group",
            new { ready = true, playerId = Guid.NewGuid(), text = "hola" });
    }

    [Fact]
    public async Task OnlyTheLeaderChangesTheGroup()
    {
        await using var app = await TestApp.StartAsync();
        var (ana, beto) = (await app.GamerAsync(), await app.GamerAsync());
        await beto.JoinAsync(await ana.CreateGroupAsync());

        await beto.FailsAsync(HttpMethod.Put, "groups/settings", 403, "not_leader", new { mode = "private" });
        await beto.FailsAsync(HttpMethod.Post, "groups/leader", 403, "not_leader", new { playerId = beto.Id });
        await beto.FailsAsync(HttpMethod.Post, "groups/kick", 403, "not_leader", new { playerId = ana.Id });
        await beto.FailsAsync(HttpMethod.Post, "groups/start", 403, "not_leader");
        await ana.FailsAsync(HttpMethod.Post, "groups/leader", 404, "member_not_found", new { playerId = Guid.NewGuid() });
        await ana.FailsAsync(HttpMethod.Post, "groups/kick", 404, "member_not_found", new { playerId = Guid.NewGuid() });
        await ana.FailsAsync(HttpMethod.Post, "groups/kick", 400, "invalid_request", new { playerId = ana.Id });
        await ana.FailsAsync(HttpMethod.Post, "groups/kick", 400, "invalid_request", new { });
    }

    [Fact]
    public async Task SettingsAreValidatedAndFixedInPublic()
    {
        await using var app = await TestApp.StartAsync();
        var ana = await app.GamerAsync();
        await ana.CreateGroupAsync();

        foreach (var bad in new object[]
        {
            new { privacy = "open" }, new { mode = "x" }, new { category = "water" }, new { track = "luna" },
            new { laps = 0 }, new { laps = 11 }, new { participants = 1 }, new { participants = 17 },
        })
        {
            await ana.FailsAsync(HttpMethod.Put, "groups/settings", 400, "invalid_request", bad);
        }

        var fixedValues = (await ana.OkAsync(HttpMethod.Put, "groups/settings",
            new { track = "test_track", laps = 5, participants = 4, category = "air" })).Body;
        Assert.Equal("kitchen", fixedValues.GetProperty("track").GetString());
        Assert.Equal(3, fixedValues.GetProperty("laps").GetInt32());
        Assert.Equal("air", fixedValues.GetProperty("category").GetString());

        var ships = (await ana.OkAsync(HttpMethod.Put, "groups/settings", new { category = "space" })).Body;
        Assert.Equal("space", ships.GetProperty("category").GetString());

        var own = (await ana.OkAsync(HttpMethod.Put, "groups/settings",
            new { mode = "private", track = "test_track", laps = 10, participants = 2 })).Body;
        Assert.Equal("test_track", own.GetProperty("track").GetString());
        Assert.Equal(10, own.GetProperty("laps").GetInt32());
        Assert.Equal(2, own.GetProperty("participants").GetInt32());

        var yard = (await ana.OkAsync(HttpMethod.Put, "groups/settings", new { track = "backyard" })).Body;
        Assert.Equal("backyard", yard.GetProperty("track").GetString());
        foreach (var track in new[] { "bedroom", "hospital", "school", "playroom", "camping", "park", "sidewalk",
            "square", "farm", "ship", "kitchen_2", "kitchen_3", "backyard_2", "bedroom_3", "ship_2", "ship_3" })
        {
            var chosen = (await ana.OkAsync(HttpMethod.Put, "groups/settings", new { track })).Body;
            Assert.Equal(track, chosen.GetProperty("track").GetString());
        }
        Assert.True(own.GetProperty("revision").GetInt64() > fixedValues.GetProperty("revision").GetInt64());

        // Los integrantes marcan el mínimo.
        var code = own.GetProperty("code").GetString()!;
        foreach (var gamer in await app.GamersAsync(2))
            await gamer.JoinAsync(code);
        Assert.Equal(3, (await ana.GroupAsync()).GetProperty("participants").GetInt32());
    }

    [Fact]
    public async Task JoinErrorsFollowTheContract()
    {
        await using var app = await TestApp.StartAsync();
        var ana = await app.GamerAsync();
        var code = await ana.CreateGroupAsync();
        var groupId = (await ana.GroupAsync()).GetProperty("id").GetGuid();
        var beto = await app.GamerAsync();

        await beto.FailsAsync(HttpMethod.Post, "groups/join", 400, "invalid_request", new { });
        await beto.FailsAsync(HttpMethod.Post, "groups/join", 400, "invalid_request", new { code, groupId });
        await beto.FailsAsync(HttpMethod.Post, "groups/join", 404, "invalid_code", new { code = "ZZZZZZ" });
        await beto.FailsAsync(HttpMethod.Post, "groups/join", 404, "invite_expired", new { inviteId = Guid.NewGuid() });
        await beto.FailsAsync(HttpMethod.Post, "groups/join", 404, "invite_expired", new { inviteToken = "no" });
        await beto.FailsAsync(HttpMethod.Post, "groups/join", 403, "group_private", new { groupId });
        await beto.FailsAsync(HttpMethod.Post, "groups/join", 403, "group_private", new { groupId = Guid.NewGuid() });
        beto.Version = 8;
        await beto.FailsAsync(HttpMethod.Post, "groups/join", 409, "version_mismatch", new { code });
        beto.Version = Gamer.Protocol;

        await beto.JoinAsync(code.ToLowerInvariant());
        await beto.FailsAsync(HttpMethod.Post, "groups/join", 409, "already_in_group", new { code });

        foreach (var gamer in await app.GamersAsync(6))
            await gamer.JoinAsync(code);
        var late = await app.GamerAsync();
        await late.FailsAsync(HttpMethod.Post, "groups/join", 409, "group_full", new { code });
    }

    [Fact]
    public async Task CodeAttemptsAreLimited()
    {
        await using var app = await TestApp.StartAsync();
        var ana = await app.GamerAsync();

        for (var i = 0; i < 10; i++)
            await ana.FailsAsync(HttpMethod.Post, "groups/join", 404, "invalid_code", new { code = "ZZZZZZ" });
        await ana.FailsAsync(HttpMethod.Post, "groups/join", 429, "rate_limited", new { code = "ZZZZZZ" });
        app.Clock.Advance(TimeSpan.FromMinutes(1));
        await ana.FailsAsync(HttpMethod.Post, "groups/join", 404, "invalid_code", new { code = "ZZZZZZ" });
    }

    [Fact]
    public async Task SimultaneousJoinsFillOnlyTheLastSeat()
    {
        await using var app = await TestApp.StartAsync();
        var members = await app.GamersAsync(7);
        var code = await members[0].CreateGroupAsync();
        foreach (var gamer in members.Skip(1))
            await gamer.JoinAsync(code);
        var candidates = await app.GamersAsync(6);

        var replies = await Task.WhenAll(
            candidates.Select(c => c.CallAsync(HttpMethod.Post, "groups/join", new { code })));

        Assert.Single(replies, r => r.Status == HttpStatusCode.OK);
        Assert.Equal(5, replies.Count(r => r.ErrorCode == "group_full"));
        Assert.Equal(8, (await members[0].GroupAsync()).Members().Count);
    }

    [Fact]
    public async Task TheSamePlayerCannotEndInTwoGroups()
    {
        await using var app = await TestApp.StartAsync();
        var leaders = await app.GamersAsync(6);
        var codes = new List<string>();
        foreach (var leader in leaders)
            codes.Add(await leader.CreateGroupAsync());
        var ana = await app.GamerAsync();

        var replies = await Task.WhenAll(codes
            .Select(code => ana.CallAsync(HttpMethod.Post, "groups/join", new { code }))
            .Append(ana.CallAsync(HttpMethod.Post, "groups")));

        Assert.Single(replies, r => (int)r.Status < 300);
        Assert.All(replies.Where(r => (int)r.Status >= 300), r => Assert.Equal("already_in_group", r.ErrorCode));
        Assert.Equal(1, await app.QueryAsync(db => db.PartyMembers.CountAsync(m => m.PlayerId == ana.Id)));
    }

    [Fact]
    public async Task TheOldestMemberSucceedsTheLeaderAndAnEmptyGroupDisappears()
    {
        await using var app = await TestApp.StartAsync();
        var gamers = await app.GamersAsync(3);
        var code = await gamers[0].CreateGroupAsync();
        foreach (var gamer in gamers.Skip(1))
        {
            app.Clock.Advance(TimeSpan.FromSeconds(1));
            await gamer.JoinAsync(code);
        }

        await gamers[0].PostAsync("groups/leave");
        var group = await gamers[2].GroupAsync();
        Assert.Equal(gamers[1].Id, group.GetProperty("leaderId").GetGuid());
        Assert.Equal([gamers[1].Id, gamers[2].Id], group.Members());

        await gamers[1].PostAsync("groups/leader", new { playerId = gamers[2].Id });
        Assert.Equal(gamers[2].Id, (await gamers[1].GroupAsync()).GetProperty("leaderId").GetGuid());

        await gamers[2].PostAsync("groups/leave");
        await gamers[1].PostAsync("groups/leave");
        Assert.Equal(0, await app.QueryAsync(db => db.Parties.CountAsync()));
    }

    [Fact]
    public async Task SimultaneousLeavesKeepOneLeader()
    {
        await using var app = await TestApp.StartAsync();
        var gamers = await app.GamersAsync(8);
        await Gaming.ReadyGroupAsync(gamers);

        await Task.WhenAll(gamers.Take(7).Select(g => g.PostAsync("groups/leave")));

        var group = await gamers[7].GroupAsync();
        Assert.Equal([gamers[7].Id], group.Members());
        Assert.Equal(gamers[7].Id, group.GetProperty("leaderId").GetGuid());
    }

    [Fact]
    public async Task KickingRemovesTheMemberAndTellsThem()
    {
        await using var app = await TestApp.StartAsync();
        var (ana, beto) = (await app.GamerAsync(), await app.GamerAsync());
        await using var socket = await beto.ConnectAsync();
        await beto.JoinAsync(await ana.CreateGroupAsync());

        await ana.PostAsync("groups/kick", new { playerId = beto.Id });

        var message = await socket.NextAsync("group", m => m.GetProperty("group").ValueKind == JsonValueKind.Null);
        Assert.Equal("kicked", message.GetProperty("reason").GetString());
        Assert.Equal([ana.Id], (await ana.GroupAsync()).Members());
    }

    [Fact]
    public async Task PrivacyDecidesHowOthersGetIn()
    {
        await using var app = await TestApp.StartAsync();
        var (ana, beto, carla) = (await app.GamerAsync(), await app.GamerAsync(), await app.GamerAsync());
        await ana.BefriendAsync(beto);
        var first = await ana.CreateGroupAsync();
        var groupId = (await ana.GroupAsync()).GetProperty("id").GetGuid();

        await ana.SettingsAsync(new { privacy = "invite" });
        Assert.Equal(JsonValueKind.Null, (await ana.GroupAsync()).GetProperty("code").ValueKind);
        await carla.FailsAsync(HttpMethod.Post, "groups/join", 404, "invalid_code", new { code = first });
        await beto.FailsAsync(HttpMethod.Post, "groups/join", 403, "group_private", new { groupId });
        Assert.Equal(JsonValueKind.Null, (await FriendGroupAsync(beto)).ValueKind);

        await ana.SettingsAsync(new { privacy = "friends" });
        Assert.Equal(groupId, (await FriendGroupAsync(beto)).GetGuid());
        await carla.FailsAsync(HttpMethod.Post, "groups/join", 403, "group_private", new { groupId });
        await beto.PostAsync("groups/join", new { groupId });
        await beto.PostAsync("groups/leave");

        await ana.SettingsAsync(new { privacy = "code" });
        var second = (await ana.GroupAsync()).GetProperty("code").GetString()!;
        Assert.NotEqual(first, second);
        await carla.FailsAsync(HttpMethod.Post, "groups/join", 404, "invalid_code", new { code = first });
        await carla.JoinAsync(second);

        static async Task<JsonElement> FriendGroupAsync(Gamer gamer) =>
            (await gamer.GetAsync("friends")).Body.GetProperty("friends")[0].GetProperty("groupId");
    }

    [Fact]
    public async Task InvitesGoToFriendsAndWorkOnce()
    {
        await using var app = await TestApp.StartAsync();
        var (ana, beto, carla) =
            (await app.GamerAsync("Ana"), await app.GamerAsync(), await app.GamerAsync());
        await using var socket = await beto.ConnectAsync();
        await ana.CreateGroupAsync();
        await ana.SettingsAsync(new { privacy = "invite" });

        await ana.FailsAsync(HttpMethod.Post, "groups/invites", 404, "player_not_found", new { playerId = beto.Id });
        await ana.BefriendAsync(beto);
        await ana.PostAsync("groups/invites", new { playerId = beto.Id });

        var invite = (await socket.NextAsync("invites")).GetProperty("invites")[0];
        Assert.Equal("Ana", invite.GetProperty("fromDisplayName").GetString());
        var inviteId = invite.GetProperty("id").GetGuid();
        await carla.FailsAsync(HttpMethod.Post, "groups/join", 404, "invite_expired", new { inviteId });
        await beto.PostAsync("groups/join", new { inviteId });
        await beto.PostAsync("groups/leave");
        await beto.FailsAsync(HttpMethod.Post, "groups/join", 404, "invite_expired", new { inviteId });

        // Rechazar.
        await ana.PostAsync("groups/invites", new { playerId = beto.Id });
        var another = (await socket.NextAsync("invites", m => m.GetProperty("invites").GetArrayLength() == 1))
            .GetProperty("invites")[0].GetProperty("id").GetGuid();
        await beto.OkAsync(HttpMethod.Delete, $"groups/invites/{another}");
        await socket.NextAsync("invites", m => m.GetProperty("invites").GetArrayLength() == 0);

        // Vencida.
        await ana.PostAsync("groups/invites", new { playerId = beto.Id });
        var last = (await socket.NextAsync("invites", m => m.GetProperty("invites").GetArrayLength() == 1))
            .GetProperty("invites")[0].GetProperty("id").GetGuid();
        app.Clock.Advance(TimeSpan.FromMinutes(5));
        await beto.FailsAsync(HttpMethod.Post, "groups/join", 404, "invite_expired", new { inviteId = last });
        await app.TickAsync();
        await socket.NextAsync("invites", m => m.GetProperty("invites").GetArrayLength() == 0);
        Assert.Equal(0, await app.QueryAsync(db => db.PartyInvites.CountAsync()));
    }

    [Fact]
    public async Task AStoreTokenInvitesAnyoneOnceForFiveMinutes()
    {
        await using var app = await TestApp.StartAsync();
        var gamers = await app.GamersAsync(4);
        await gamers[0].CreateGroupAsync();
        await gamers[0].SettingsAsync(new { privacy = "invite" });
        var token = await TokenAsync(gamers[0]);

        // Dos a la vez: solo entra uno.
        var replies = await Task.WhenAll(gamers.Skip(1).Take(2).Select(g =>
            g.CallAsync(HttpMethod.Post, "groups/join", new { inviteToken = token })));
        Assert.Single(replies, r => r.Status == HttpStatusCode.OK);
        Assert.Single(replies, r => r.ErrorCode == "invite_expired");

        var expiring = await TokenAsync(gamers[0]);
        app.Clock.Advance(TimeSpan.FromMinutes(5));
        await gamers[3].FailsAsync(
            HttpMethod.Post, "groups/join", 404, "invite_expired", new { inviteToken = expiring });

        var blocked = await TokenAsync(gamers[0]);
        await gamers[3].OkAsync(HttpMethod.Put, $"blocks/{gamers[0].Id}");
        await gamers[3].FailsAsync(HttpMethod.Post, "groups/join", 404, "invite_expired", new { inviteToken = blocked });

        static async Task<string> TokenAsync(Gamer gamer) =>
            (await gamer.PostAsync("groups/invite-tokens")).Expect(HttpStatusCode.Created).Text("token");
    }

    [Fact]
    public async Task PlayersFromBothStoresShareAGroupAndARace()
    {
        await using var app = await TestApp.StartAsync();
        var first = await StoreLoginAsync(app.Store, app, "fake");
        var second = await StoreLoginAsync(app.Store2, app, "fake2");
        Assert.NotEqual(first.Id, second.Id);
        Assert.Matches("^[2-9A-HJ-NP-Z]{8}$", first.FriendCode);

        var code = (await CallAsync(first.Token, HttpMethod.Post, "groups")).Text("code");
        await CallAsync(second.Token, HttpMethod.Post, "groups/join", new { code });
        await CallAsync(first.Token, HttpMethod.Put, "groups/ready", new { ready = true });
        await CallAsync(second.Token, HttpMethod.Put, "groups/ready", new { ready = true });
        await CallAsync(first.Token, HttpMethod.Put, "groups/settings", new { mode = "private" });
        await CallAsync(first.Token, HttpMethod.Post, "groups/start");
        await app.LaunchesAsync();

        foreach (var (player, provider) in new[] { (first, "fake"), (second, "fake2") })
        {
            var match = (await CallAsync(player.Token, HttpMethod.Get, "matches/current")).Body.GetProperty("match");
            Assert.Equal(2, match.GetProperty("players").GetArrayLength());
            var profile = await CallAsync(player.Token, HttpMethod.Get, "profile");
            Assert.Equal(provider, profile.Text("provider"));
            Assert.Equal(player.FriendCode, profile.Text("friendCode"));
        }

        async Task<Reply> CallAsync(string token, HttpMethod method, string path, object? body = null)
        {
            var reply = await app.Api.CallAsync(method, "/v1/" + path, body, token, ("X-Toybolt-Protocol", "9"));
            Assert.True((int)reply.Status < 300, $"{path}: {reply.Body}");
            return reply;
        }

        static async Task<(Guid Id, string Token, string FriendCode)> StoreLoginAsync(
            HttpClient store, TestApp app, string provider)
        {
            var sdk = (await store.CallAsync(HttpMethod.Post, "/sdk/login", new { user = "ana" })).Text("sdkToken");
            var ticket = (await store.CallAsync(HttpMethod.Post, "/sdk/ticket", bearer: sdk)).Text("ticket");
            var session = (await app.Api.CallAsync(HttpMethod.Post, $"/v1/auth/{provider}", new { ticket }))
                .Expect(HttpStatusCode.OK);
            var profile = session.Body.GetProperty("profile");
            return (profile.GetProperty("playerId").GetGuid(), session.Text("accessToken"),
                profile.GetProperty("friendCode").GetString()!);
        }
    }
}
