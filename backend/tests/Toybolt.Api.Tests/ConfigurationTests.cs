using System.Net;
using Microsoft.Extensions.Configuration;
using Toybolt.FakeStore;

namespace Toybolt.Api.Tests;

public sealed class ConfigurationTests
{
    [Fact]
    public async Task DisabledFakeStoreAnswers404()
    {
        await using var app = await TestApp.StartAsync(new() { ["Stores:Fake:Enabled"] = "false" });

        (await app.LoginWithAsync("x")).Expect(HttpStatusCode.NotFound);
    }

    [Fact]
    public async Task ProductionRefusesTheFakeStore()
    {
        var error = await Assert.ThrowsAsync<InvalidOperationException>(
            () => TestApp.StartAsync(environment: "Production"));

        Assert.Contains("Production", error.Message);
    }

    [Theory]
    [InlineData("ConnectionStrings:Default", "")]
    [InlineData("Jwt:Key", "corta")]
    [InlineData("Stores:Fake:Url", "")]
    [InlineData("Stores:Fake:PublisherKey", "")]
    [InlineData("Stores:Fake2:PublisherKey", "")]
    [InlineData("GameHost:Url", "")]
    [InlineData("GameHost:Key", "")]
    public async Task MissingSettingsStopTheStartup(string key, string value)
    {
        var error = await Assert.ThrowsAsync<InvalidOperationException>(
            () => TestApp.StartAsync(new() { [key] = value }));

        Assert.Contains(key, error.Message);
    }

    [Theory]
    [InlineData("urls", "http://0.0.0.0:5081")]
    [InlineData("urls", "http://*:5081")]
    [InlineData("urls", "http://127.0.0.1:5081;http://192.168.1.10:5081")]
    [InlineData("http_ports", "8080")]
    [InlineData("Kestrel:Endpoints:Http:Url", "http://+:5081")]
    public void FakeStoreRefusesNonLoopbackAddresses(string key, string value)
    {
        var config = new ConfigurationBuilder().AddInMemoryCollection([new(key, value)]).Build();

        Assert.Throws<InvalidOperationException>(() => LoopbackGuard.Urls(config));
    }

    [Theory]
    [InlineData(null)]
    [InlineData("http://localhost:6000")]
    [InlineData("http://[::1]:6000")]
    public void FakeStoreAcceptsLoopbackAddresses(string? urls)
    {
        var config = new ConfigurationBuilder().AddInMemoryCollection([new("urls", urls)]).Build();

        Assert.Equal(urls ?? LoopbackGuard.DefaultUrl, Assert.Single(LoopbackGuard.Urls(config)));
    }
}
