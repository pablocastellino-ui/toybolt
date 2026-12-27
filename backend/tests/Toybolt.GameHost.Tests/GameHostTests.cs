using System.Collections.Concurrent;
using System.Diagnostics;
using System.Net;
using System.Net.Http.Json;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Time.Testing;

namespace Toybolt.GameHost.Tests;

/// <summary>La API vista desde el GameHost: anota los avisos y puede fallar.</summary>
internal sealed class FakeApi : HttpMessageHandler
{
    public ConcurrentQueue<(string Path, string Key, JsonElement Body)> Received { get; } = new();
    public int Failures;

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
    {
        if (Interlocked.Decrement(ref Failures) >= 0)
            return new(HttpStatusCode.ServiceUnavailable);
        var body = await request.Content!.ReadFromJsonAsync<JsonElement>(ct);
        Received.Enqueue((request.RequestUri!.AbsolutePath,
            request.Headers.GetValues("X-Internal-Key").Single(), body));
        return new(HttpStatusCode.NoContent);
    }
}

internal sealed class Host : IAsyncDisposable
{
    private readonly WebApplicationFactory<MatchSupervisor> _factory;

    public string Folder { get; } = Directory.CreateTempSubdirectory("toybolt-host-").FullName;
    public string Key { get; } = Convert.ToHexString(RandomNumberGenerator.GetBytes(32));
    public FakeApi Api { get; } = new();
    public HttpClient Client { get; }

    public Host(string mode = "ok", int maxMatches = 4, string? ports = null, TimeProvider? clock = null,
        double startTimeoutSeconds = 30)
    {
        File.WriteAllText(Path.Combine(Folder, "mode.txt"), mode);
        var server = Path.Combine(AppContext.BaseDirectory,
            "Toybolt.FakeGameServer" + (OperatingSystem.IsWindows() ? ".exe" : ""));
        var free = FreeUdpPort();
        _factory = new WebApplicationFactory<MatchSupervisor>().WithWebHostBuilder(builder =>
        {
            builder.UseSetting("Godot:Executable", server);
            builder.UseSetting("Godot:Project", Folder);
            builder.UseSetting("Ports", ports ?? $"{free}-{Math.Min(free + 20, 65535)}");
            builder.UseSetting("MaxMatches", maxMatches.ToString());
            builder.UseSetting("ApiUrl", "http://api.test");
            builder.UseSetting("InternalKey", Key);
            builder.UseSetting("StartTimeoutSeconds", startTimeoutSeconds.ToString());
            builder.ConfigureLogging(logging => logging.ClearProviders());
            builder.ConfigureTestServices(services =>
            {
                if (clock is not null)
                    services.AddSingleton(clock);
                services.AddHttpClient(ApiReporter.ClientName).ConfigurePrimaryHttpMessageHandler(() => Api);
            });
        });
        Client = _factory.CreateClient();
        Client.DefaultRequestHeaders.Add("X-Internal-Key", Key);
    }

    public static int FreeUdpPort()
    {
        using var socket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        return ((IPEndPoint)socket.Client.LocalEndPoint!).Port;
    }

    public static object Request(Guid id, string? ticketKey = null) => new
    {
        matchId = id,
        category = "ground",
        track = "kitchen",
        laps = 3,
        participants = 8,
        players = 2,
        ticketKey = ticketKey ?? new string('a', 64),
    };

    public Task<HttpResponseMessage> StartAsync(Guid id) => Client.PostAsJsonAsync("/matches", Request(id));

    public async Task<JsonElement> DumpAsync(Guid id)
    {
        var path = Path.Combine(Folder, $"{id}.json");
        await Until(() => File.Exists(path));
        return JsonDocument.Parse(await File.ReadAllTextAsync(path)).RootElement.Clone();
    }

    public void Emit(Guid id, params string[] lines) =>
        File.AppendAllLines(Path.Combine(Folder, $"{id}.emit"), lines);

    public async Task<int> RunningAsync() =>
        (await Client.GetFromJsonAsync<JsonElement>("/health")).GetProperty("running").GetInt32();

    public static async Task Until(Func<bool> condition)
    {
        var limit = Stopwatch.StartNew();
        while (!condition())
        {
            Assert.True(limit.Elapsed < TimeSpan.FromSeconds(20), "No ocurrió a tiempo.");
            await Task.Delay(20);
        }
    }

    public static bool Alive(int pid)
    {
        try
        {
            using var process = Process.GetProcessById(pid);
            return !process.HasExited;
        }
        catch (ArgumentException)
        {
            return false;
        }
    }

    public async ValueTask DisposeAsync()
    {
        await _factory.DisposeAsync();
        for (var attempt = 0; ; attempt++)
        {
            try
            {
                Directory.Delete(Folder, true);
                return;
            }
            catch (Exception e) when (attempt < 50 && e is IOException or UnauthorizedAccessException)
            {
                await Task.Delay(100);
            }
        }
    }
}

public sealed class GameHostTests
{
    private const string Result =
        """{"event":"match_result","outcome":"finished","players":[{"seat":0,"position":1,"finish_tick":900,"status":"finished"},{"seat":1,"position":2.0,"finish_tick":-1,"status":"left"}]}""";

    [Theory]
    [InlineData("ground", true)]
    [InlineData("air", true)]
    [InlineData("space", true)]
    [InlineData("water", false)]
    public void OnlyKnownCategoriesAreAccepted(string category, bool valid) =>
        Assert.Equal(valid,
            new MatchRequest(Guid.NewGuid(), category, "kitchen", 3, 8, 2, new string('a', 64)).IsValid);

    [Fact]
    public async Task LaunchesAServerWithSecretsOnlyInItsEnvironment()
    {
        await using var host = new Host();
        var id = Guid.NewGuid();

        var reply = await host.StartAsync(id);

        Assert.Equal(HttpStatusCode.Created, reply.StatusCode);
        var hosted = await reply.Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal("127.0.0.1", hosted.GetProperty("host").GetString());
        var port = hosted.GetProperty("port").GetInt32();
        using var certificate = X509Certificate2.CreateFromPem(hosted.GetProperty("certificate").GetString());
        Assert.Equal("CN=toybolt-race", certificate.Subject);
        Assert.Equal("toybolt-race", certificate.GetNameInfo(X509NameType.DnsName, false));
        Assert.Equal(2049, certificate.NotAfter.ToUniversalTime().Year);
        Assert.NotNull(certificate.GetECDsaPublicKey());

        var dump = await host.DumpAsync(id);
        var args = dump.GetProperty("args").EnumerateArray().Select(a => a.GetString()!).ToList();
        Assert.Equal(
            ["--headless", "--no-header", "--path", host.Folder, "res://server/net_server_main.tscn", "--", "--match",
                "--bind=127.0.0.1", $"--port={port}", "--track=kitchen", "--category=ground", "--participants=8",
                "--laps=3", "--players=2"],
            args);
        var environment = dump.GetProperty("environment");
        Assert.Equal(id.ToString(), environment.GetProperty("TOYBOLT_MATCH_ID").GetString());
        Assert.Equal(new string('a', 64), environment.GetProperty("TOYBOLT_TICKET_KEY").GetString());
        Assert.Contains("PRIVATE KEY", environment.GetProperty("TOYBOLT_TLS_KEY").GetString());
        Assert.Equal(hosted.GetProperty("certificate").GetString(),
            environment.GetProperty("TOYBOLT_TLS_CERT").GetString());
        Assert.DoesNotContain(args, a => a.Contains(new string('a', 64)) || a.Contains("PRIVATE") || a.Contains(host.Key));
        Assert.False(environment.TryGetProperty("InternalKey", out _));
        Assert.Equal(1, await host.RunningAsync());

        // Repetir devuelve lo mismo sin lanzar otro.
        var again = await host.StartAsync(id);
        Assert.Equal(HttpStatusCode.Created, again.StatusCode);
        Assert.Equal(port, (await again.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("port").GetInt32());
        Assert.Equal(1, await host.RunningAsync());
        Assert.Equal(HttpStatusCode.OK, (await host.Client.GetAsync($"/matches/{id}")).StatusCode);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("otra-clave-distinta-de-la-configurada-000")]
    public async Task RejectsABadKey(string? key)
    {
        await using var host = new Host();
        host.Client.DefaultRequestHeaders.Remove("X-Internal-Key");
        if (key is not null)
            host.Client.DefaultRequestHeaders.Add("X-Internal-Key", key);

        Assert.Equal(HttpStatusCode.Unauthorized, (await host.StartAsync(Guid.NewGuid())).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await host.Client.GetAsync("/health")).StatusCode);
    }

    [Fact]
    public async Task RejectsBadRequests()
    {
        await using var host = new Host();

        var reply = await host.Client.PostAsJsonAsync("/matches", Host.Request(Guid.NewGuid(), "corta"));

        Assert.Equal(HttpStatusCode.BadRequest, reply.StatusCode);
    }

    [Fact]
    public async Task AnswersNoCapacityWhenFull()
    {
        await using var host = new Host(maxMatches: 1);
        Assert.Equal(HttpStatusCode.Created, (await host.StartAsync(Guid.NewGuid())).StatusCode);

        var reply = await host.StartAsync(Guid.NewGuid());

        Assert.Equal(HttpStatusCode.ServiceUnavailable, reply.StatusCode);
        Assert.Contains("no_capacity", await reply.Content.ReadAsStringAsync());
    }

    [Fact]
    public async Task DoesNotReuseAPortInUse()
    {
        using var taken = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        var port = ((IPEndPoint)taken.Client.LocalEndPoint!).Port;
        await using var host = new Host(ports: $"{port}-{port}");

        Assert.Equal(HttpStatusCode.ServiceUnavailable, (await host.StartAsync(Guid.NewGuid())).StatusCode);
    }

    [Theory]
    [InlineData("crash", 30)]
    [InlineData("hang", 3)]
    public async Task AnswersStartFailedWhenTheServerDoesNotStart(string mode, double timeout)
    {
        await using var host = new Host(mode, startTimeoutSeconds: timeout);
        var id = Guid.NewGuid();

        var reply = await host.StartAsync(id);

        Assert.Equal(HttpStatusCode.BadGateway, reply.StatusCode);
        Assert.Contains("start_failed", await reply.Content.ReadAsStringAsync());
        Assert.Equal(0, await host.RunningAsync());
        if (mode == "hang")
        {
            var pid = (await host.DumpAsync(id)).GetProperty("pid").GetInt32();
            await Host.Until(() => !Host.Alive(pid));
        }

        Assert.Empty(host.Api.Received);
    }

    [Fact]
    public async Task ForwardsEventsInOrderRetryingUntilTheApiAnswers()
    {
        await using var host = new Host();
        var id = Guid.NewGuid();
        await host.StartAsync(id);
        host.Api.Failures = 2;

        host.Emit(id, """{"event":"metrics"}""", "no es json",
            """{"event":"player_gone","seat":1,"status":"left"}""", Result, "exit");

        await Host.Until(() => host.Api.Received.Count == 2);
        var received = host.Api.Received.ToArray();
        Assert.Equal($"/internal/matches/{id}/players/1/gone", received[0].Path);
        Assert.Equal("left", received[0].Body.GetProperty("status").GetString());
        Assert.Equal(host.Key, received[0].Key);
        Assert.Equal($"/internal/matches/{id}/result", received[1].Path);
        Assert.Equal("finished", received[1].Body.GetProperty("outcome").GetString());
        var second = received[1].Body.GetProperty("players")[1];
        Assert.Equal(2, second.GetProperty("position").GetInt32());
        Assert.Equal(-1, second.GetProperty("finishTick").GetInt32());
        // Entregado todo, la carrera se olvida.
        await Host.Until(() => host.Client.GetAsync($"/matches/{id}").Result.StatusCode == HttpStatusCode.NotFound);
        Assert.Equal(2, host.Api.Received.Count);
    }

    [Fact]
    public async Task ReportsFailedWhenTheProcessDiesWithoutAResult()
    {
        await using var host = new Host("die");
        var id = Guid.NewGuid();

        await host.StartAsync(id);

        await Host.Until(() => !host.Api.Received.IsEmpty);
        var (path, _, body) = Assert.Single(host.Api.Received);
        Assert.Equal($"/internal/matches/{id}/result", path);
        Assert.Equal("failed", body.GetProperty("outcome").GetString());
        Assert.Empty(body.GetProperty("players").EnumerateArray());
    }

    [Fact]
    public async Task KillsAServerThatLastsTooLong()
    {
        var clock = new FakeTimeProvider(DateTimeOffset.UtcNow);
        await using var host = new Host(clock: clock);
        var id = Guid.NewGuid();
        await host.StartAsync(id);
        var pid = (await host.DumpAsync(id)).GetProperty("pid").GetInt32();

        clock.Advance(TimeSpan.FromMinutes(29));
        Assert.True(Host.Alive(pid));
        clock.Advance(TimeSpan.FromMinutes(1));

        await Host.Until(() => !host.Api.Received.IsEmpty);
        Assert.Equal("failed", Assert.Single(host.Api.Received).Body.GetProperty("outcome").GetString());
        await Host.Until(() => !Host.Alive(pid));
    }

    [Fact]
    public async Task DeleteStopsTheWholeProcessTreeWithoutReporting()
    {
        await using var host = new Host("spawn");
        var id = Guid.NewGuid();
        await host.StartAsync(id);
        var dump = await host.DumpAsync(id);

        var reply = await host.Client.DeleteAsync($"/matches/{id}");

        Assert.Equal(HttpStatusCode.NoContent, reply.StatusCode);
        await Host.Until(() => !Host.Alive(dump.GetProperty("pid").GetInt32())
            && !Host.Alive(dump.GetProperty("childPid").GetInt32()));
        Assert.Equal(HttpStatusCode.NotFound, (await host.Client.GetAsync($"/matches/{id}")).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await host.Client.DeleteAsync($"/matches/{id}")).StatusCode);
        Assert.Empty(host.Api.Received);
    }

    [Fact]
    public async Task ClosingTheHostKillsItsServers()
    {
        int pid, childPid;
        await using (var host = new Host("spawn"))
        {
            var id = Guid.NewGuid();
            await host.StartAsync(id);
            var dump = await host.DumpAsync(id);
            pid = dump.GetProperty("pid").GetInt32();
            childPid = dump.GetProperty("childPid").GetInt32();
        }

        await Host.Until(() => !Host.Alive(pid) && !Host.Alive(childPid));
    }

    [Theory]
    [InlineData("InternalKey", "")]
    [InlineData("Ports", "10-5")]
    [InlineData("Godot:Executable", "")]
    public void RefusesBadSettings(string key, string value)
    {
        var error = Assert.ThrowsAny<Exception>(() =>
        {
            using var factory = new WebApplicationFactory<MatchSupervisor>().WithWebHostBuilder(builder =>
            {
                builder.UseSetting("Godot:Executable", "godot");
                builder.UseSetting("Ports", "40000-40001");
                builder.UseSetting("ApiUrl", "http://api.test");
                builder.UseSetting("InternalKey", new string('k', 32));
                builder.UseSetting(key, value);
                builder.ConfigureLogging(logging => logging.ClearProviders());
            });
            factory.CreateClient();
        });

        Assert.Contains(key, error.Message);
    }
}
