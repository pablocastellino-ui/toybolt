using System.Net;
using Microsoft.EntityFrameworkCore;

namespace Toybolt.Api.Tests;

public sealed class AuthTests
{
    [Fact]
    public async Task FirstLoginCreatesTheAccountAndTheSecondReusesIt()
    {
        await using var app = await TestApp.StartAsync();

        var first = await app.SignInAsync();
        var second = await app.SignInAsync();

        Assert.Equal(first.PlayerId, second.PlayerId);
        Assert.Equal(1, await app.QueryAsync(db => db.Players.CountAsync()));
        var profile = (await second.GetAsync("profile")).Expect(HttpStatusCode.OK);
        Assert.Equal("Ana", profile.Text("displayName"));
        Assert.Equal("fake", profile.Text("provider"));
    }

    [Fact]
    public async Task SimultaneousFirstLoginsCreateOneAccount()
    {
        await using var app = await TestApp.StartAsync();
        var sdk = await app.SdkLoginAsync("ana");
        var tickets = new List<string>();
        for (var i = 0; i < 6; i++)
            tickets.Add(await app.TicketAsync(sdk));

        var replies = await Task.WhenAll(tickets.Select(app.LoginWithAsync));

        var ids = replies
            .Select(r => r.Expect(HttpStatusCode.OK).Body.GetProperty("profile").GetProperty("playerId").GetGuid());
        Assert.Single(ids.Distinct());
        Assert.Equal(1, await app.QueryAsync(db => db.Players.CountAsync()));
        Assert.Equal(1, await app.QueryAsync(db => db.Identities.CountAsync()));
    }

    [Fact]
    public async Task ReusedExpiredAndUnknownTicketsAreRejected()
    {
        await using var app = await TestApp.StartAsync();
        var sdk = await app.SdkLoginAsync("ana");

        var used = await app.TicketAsync(sdk);
        (await app.LoginWithAsync(used)).Expect(HttpStatusCode.OK);
        var expired = await app.TicketAsync(sdk);
        app.Clock.Advance(TimeSpan.FromMinutes(2));

        foreach (var ticket in new[] { used, expired, "no-existe" })
        {
            var reply = (await app.LoginWithAsync(ticket)).Expect(HttpStatusCode.Unauthorized);
            Assert.Equal("invalid_ticket", reply.ErrorCode);
        }
    }

    [Fact]
    public async Task RefreshRotatesAndReuseRevokesTheFamily()
    {
        await using var app = await TestApp.StartAsync();
        var player = await app.SignInAsync();
        var otherSession = await app.SignInAsync();

        var rotated = (await app.RefreshAsync(player.RefreshToken)).Expect(HttpStatusCode.OK);
        Assert.NotEqual(player.RefreshToken, rotated.Text("refreshToken"));
        Assert.Equal(900, rotated.Body.GetProperty("expiresInSeconds").GetInt32());

        var reused = (await app.RefreshAsync(player.RefreshToken)).Expect(HttpStatusCode.Unauthorized);
        Assert.Equal("invalid_refresh_token", reused.ErrorCode);
        (await app.RefreshAsync(rotated.Text("refreshToken"))).Expect(HttpStatusCode.Unauthorized);
        // Otra familia sigue viva.
        (await app.RefreshAsync(otherSession.RefreshToken)).Expect(HttpStatusCode.OK);
    }

    [Fact]
    public async Task SimultaneousReuseIssuesOneSessionAndRevokesIt()
    {
        await using var app = await TestApp.StartAsync();
        var player = await app.SignInAsync();

        var replies = await Task.WhenAll(Enumerable.Range(0, 6).Select(_ => app.RefreshAsync(player.RefreshToken)));

        var winner = Assert.Single(replies, r => r.Status == HttpStatusCode.OK);
        Assert.Equal(5, replies.Count(r => r.Status == HttpStatusCode.Unauthorized));
        (await app.RefreshAsync(winner.Text("refreshToken"))).Expect(HttpStatusCode.Unauthorized);
    }

    [Fact]
    public async Task AccessAndRefreshExpire()
    {
        await using var app = await TestApp.StartAsync();
        var player = await app.SignInAsync();

        app.Clock.Advance(TimeSpan.FromMinutes(16));
        (await player.GetAsync("profile")).Expect(HttpStatusCode.Unauthorized);
        app.Clock.Advance(TimeSpan.FromDays(30));
        (await app.RefreshAsync(player.RefreshToken)).Expect(HttpStatusCode.Unauthorized);
    }

    [Theory]
    [InlineData("GET", "/v1/profile")]
    [InlineData("GET", "/v1/inventory")]
    [InlineData("GET", "/v1/store")]
    [InlineData("GET", "/v1/store/orders")]
    [InlineData("POST", "/v1/store/orders")]
    [InlineData("POST", "/v1/store/orders/00000000-0000-0000-0000-000000000001/confirm")]
    [InlineData("POST", "/v1/store/orders/00000000-0000-0000-0000-000000000001/acknowledge")]
    public async Task ProtectedRoutesRequireAToken(string method, string path)
    {
        await using var app = await TestApp.StartAsync();

        var reply = await app.Api.CallAsync(new HttpMethod(method), path);

        Assert.Equal("unauthorized", reply.Expect(HttpStatusCode.Unauthorized).ErrorCode);
    }

    [Fact]
    public async Task HealthAnswersHealthy()
    {
        await using var app = await TestApp.StartAsync();

        var reply = await app.Api.CallAsync(HttpMethod.Get, "/health");

        Assert.Equal("healthy", reply.Expect(HttpStatusCode.OK).Text("status"));
    }

    [Fact]
    public async Task AuthRoutesAreRateLimited()
    {
        await using var app = await TestApp.StartAsync(new() { ["RateLimit:AuthPerMinute"] = "2" });

        (await app.RefreshAsync("x")).Expect(HttpStatusCode.Unauthorized);
        (await app.RefreshAsync("x")).Expect(HttpStatusCode.Unauthorized);

        Assert.Equal("rate_limited", (await app.RefreshAsync("x")).Expect(HttpStatusCode.TooManyRequests).ErrorCode);
    }
}
