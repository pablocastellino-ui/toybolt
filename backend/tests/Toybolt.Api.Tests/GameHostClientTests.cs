using System.Net;
using System.Text.Json;
using Microsoft.Extensions.Logging.Abstractions;
using Toybolt.Api.Matches;

namespace Toybolt.Api.Tests;

public sealed class GameHostClientTests
{
    private sealed class Stub(Func<HttpRequestMessage, Task<HttpResponseMessage>> answer) : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct) =>
            answer(request);
    }

    private static HttpGameHost Client(Func<HttpRequestMessage, Task<HttpResponseMessage>> answer) => new(
        new HttpClient(new Stub(answer)) { BaseAddress = new Uri("http://host.test/") },
        NullLogger<HttpGameHost>.Instance);

    [Fact]
    public async Task SendsTheContractRequestAndReadsTheAnswer()
    {
        var sent = "";
        var host = Client(async request =>
        {
            sent = $"{request.Method} {request.RequestUri!.AbsolutePath} {await request.Content!.ReadAsStringAsync()}";
            return new(HttpStatusCode.Created)
            {
                Content = new StringContent(
                    """{"host":"h","port":7777,"certificate":"c"}""", null, "application/json"),
            };
        });
        var id = Guid.NewGuid();

        var hosted = await host.StartAsync(new(id, "air", "kitchen", 3, 8, 2, "ab"), default);

        Assert.Equal(new HostedRace("h", 7777, "c"), hosted);
        Assert.StartsWith("POST /matches ", sent);
        var body = JsonDocument.Parse(sent["POST /matches ".Length..]).RootElement;
        Assert.Equal(id, body.GetProperty("matchId").GetGuid());
        Assert.Equal(
            ["matchId", "category", "track", "laps", "participants", "players", "ticketKey"],
            body.EnumerateObject().Select(p => p.Name));
    }

    [Theory]
    [InlineData(HttpStatusCode.ServiceUnavailable, null)]
    [InlineData(HttpStatusCode.BadGateway, null)]
    [InlineData(HttpStatusCode.NotFound, false)]
    [InlineData(HttpStatusCode.OK, true)]
    public async Task OnlyA404MeansTheRaceIsUnknown(HttpStatusCode status, bool? known)
    {
        var host = Client(_ => Task.FromResult(new HttpResponseMessage(status)));

        Assert.Equal(known, await host.KnowsAsync(Guid.NewGuid(), default));
        if (status != HttpStatusCode.OK)
            Assert.Null(await host.StartAsync(new(Guid.NewGuid(), "air", "kitchen", 3, 8, 2, "ab"), default));
    }

    [Fact]
    public async Task AnUnreachableHostIsNotAnError()
    {
        var host = Client(_ => throw new HttpRequestException("caído"));

        Assert.Null(await host.StartAsync(new(Guid.NewGuid(), "air", "kitchen", 3, 8, 2, "ab"), default));
        Assert.Null(await host.KnowsAsync(Guid.NewGuid(), default));
        await host.StopAsync(Guid.NewGuid(), default);
    }
}
