using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Time.Testing;
using Npgsql;
using Testcontainers.PostgreSql;
using Toybolt.Api.Data;
using Toybolt.Api.Matches;
using Toybolt.Api.Store;
using Toybolt.FakeStore;

namespace Toybolt.Api.Tests;

/// <summary>Un solo PostgreSQL para toda la suite; cada prueba usa su propia base.</summary>
public static class Postgres
{
    private static readonly Lazy<Task<PostgreSqlContainer>> Container = new(async () =>
    {
        var container = new PostgreSqlBuilder("postgres:17").WithCommand("-c", "max_connections=300").Build();
        await container.StartAsync();
        return container;
    });

    public static async Task<string> NewDatabaseAsync() =>
        new NpgsqlConnectionStringBuilder((await Container.Value).GetConnectionString())
        {
            Database = "test_" + Guid.NewGuid().ToString("N"),
        }.ConnectionString;
}

/// <summary>Corta o altera la comunicación del backend con la tienda.</summary>
public sealed class Faults
{
    /// <summary>La tienda no responde.</summary>
    public Func<HttpRequestMessage, bool> Down { get; set; } = _ => false;

    /// <summary>La tienda hace el trabajo, pero la respuesta se pierde.</summary>
    public Func<HttpRequestMessage, bool> LoseResponse { get; set; } = _ => false;
}

internal sealed class FaultHandler(Faults faults, HttpMessageHandler inner) : DelegatingHandler(inner)
{
    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
    {
        if (faults.Down(request))
            throw new HttpRequestException("tienda caída (prueba)");
        var response = await base.SendAsync(request, ct);
        return faults.LoseResponse(request) ? throw new HttpRequestException("respuesta perdida (prueba)") : response;
    }
}

public sealed record Reply(HttpStatusCode Status, JsonElement Body)
{
    public string? ErrorCode =>
        Body.ValueKind == JsonValueKind.Object && Body.TryGetProperty("error", out var error)
            ? error.GetProperty("code").GetString()
            : null;

    public string Text(string property) => Body.GetProperty(property).GetString()!;

    public Reply Expect(HttpStatusCode status)
    {
        Assert.True(Status == status, $"Se esperaba {status} y llegó {Status}: {Body}");
        return this;
    }
}

public static class Http
{
    public static async Task<Reply> CallAsync(
        this HttpClient client, HttpMethod method, string path, object? body = null,
        string? bearer = null, params (string Name, string Value)[] headers)
    {
        using var request = new HttpRequestMessage(method, path);
        if (body is not null)
            request.Content = JsonContent.Create(body);
        if (bearer is not null)
            request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", bearer);
        foreach (var (name, value) in headers)
            request.Headers.Add(name, value);
        using var response = await client.SendAsync(request);
        var text = await response.Content.ReadAsStringAsync();
        return new(response.StatusCode, text.Length == 0 ? default : JsonDocument.Parse(text).RootElement.Clone());
    }
}

public sealed class TestApp : IAsyncDisposable
{
    public const string Star = "test_sticker_star";
    public const string Bubbles = "test_trail_bubbles";

    private readonly WebApplicationFactory<StoreState> _store;
    private readonly WebApplicationFactory<StoreState> _store2;
    private readonly WebApplicationFactory<ToyboltDbContext> _api;
    private readonly string _connectionString;

    public FakeTimeProvider Clock { get; } = new(DateTimeOffset.UtcNow);
    public Faults Faults { get; } = new();
    public string PublisherKey { get; } = Convert.ToHexString(RandomNumberGenerator.GetBytes(16));
    public string InternalKey { get; } = Convert.ToHexString(RandomNumberGenerator.GetBytes(32));
    public MemoryGameHost GameHost { get; } = new();
    public HttpClient Store2 { get; }
    public HttpClient Store { get; }
    public HttpClient Api { get; }

    private TestApp(string connectionString, Dictionary<string, string> settings, string environment)
    {
        _connectionString = connectionString;
        _store = NewStore();
        Store = _store.CreateClient();
        _store2 = NewStore();
        Store2 = _store2.CreateClient();

        var config = new Dictionary<string, string>
        {
            ["ConnectionStrings:Default"] = connectionString,
            ["Database:AutoMigrate"] = "true",
            ["Jwt:Key"] = Convert.ToHexString(RandomNumberGenerator.GetBytes(32)),
            ["Stores:Fake:Enabled"] = "true",
            ["Stores:Fake:Url"] = "http://127.0.0.1:5081",
            ["Stores:Fake:PublisherKey"] = PublisherKey,
            ["Stores:Fake2:Enabled"] = "true",
            ["Stores:Fake2:Url"] = "http://127.0.0.1:5083",
            ["Stores:Fake2:PublisherKey"] = PublisherKey,
            ["GameHost:Url"] = "http://127.0.0.1:5082",
            ["GameHost:Key"] = InternalKey,
            // Las pruebas llaman a TickAsync cuando quieren.
            ["Scheduler:Enabled"] = "false",
            // Sin trabajo en segundo plano salvo en la prueba que lo pide.
            ["Reconciliation:IntervalSeconds"] = "86400",
            ["RateLimit:AuthPerMinute"] = "1000",
        };
        foreach (var (key, value) in settings)
            config[key] = value;

        _api = new WebApplicationFactory<ToyboltDbContext>().WithWebHostBuilder(builder =>
        {
            builder.UseEnvironment(environment);
            foreach (var (key, value) in config)
                builder.UseSetting(key, value);
            builder.ConfigureLogging(logging => logging.ClearProviders());
            builder.ConfigureTestServices(services =>
            {
                services.AddSingleton<TimeProvider>(Clock);
                // El cliente con nombre de cada adaptador; no se vuelve a registrar el adaptador.
                services.AddHttpClient("fake")
                    .ConfigurePrimaryHttpMessageHandler(() => new FaultHandler(Faults, _store.Server.CreateHandler()));
                services.AddHttpClient("fake2")
                    .ConfigurePrimaryHttpMessageHandler(() => new FaultHandler(Faults, _store2.Server.CreateHandler()));
                if (config["GameHost:Url"].Length > 0)
                    services.AddSingleton<IGameHost>(GameHost);
            });
        });
        Api = _api.CreateClient();
    }

    private WebApplicationFactory<StoreState> NewStore() =>
        new WebApplicationFactory<StoreState>().WithWebHostBuilder(builder =>
        {
            builder.UseEnvironment("Development");
            builder.UseSetting("Stores:Fake:PublisherKey", PublisherKey);
            builder.ConfigureLogging(logging => logging.ClearProviders());
            builder.ConfigureTestServices(services => services.AddSingleton<TimeProvider>(Clock));
        });

    public static async Task<TestApp> StartAsync(
        Dictionary<string, string>? settings = null, string environment = "Development") =>
        new(await Postgres.NewDatabaseAsync(), settings ?? [], environment);

    public T Service<T>()
        where T : notnull => _api.Services.GetRequiredService<T>();

    public TestServer Server => _api.Server;

    /// <summary>Una pasada de las tareas periódicas y, salvo que estén retenidos, sus lanzamientos.</summary>
    public async Task TickAsync()
    {
        await Service<Scheduler>().TickAsync(CancellationToken.None);
        await LaunchesAsync();
    }

    public Task LaunchesAsync() => GameHost.Held ? Task.CompletedTask : Service<Launcher>().IdleAsync();

    public async Task<T> QueryAsync<T>(Func<ToyboltDbContext, Task<T>> query)
    {
        await using var scope = _api.Services.CreateAsyncScope();
        return await query(scope.ServiceProvider.GetRequiredService<ToyboltDbContext>());
    }

    public Task<Reply> WebAsync(HttpMethod method, string path, object? body = null) =>
        Store.CallAsync(method, "/web/" + path, body, null, ("X-Publisher-Key", PublisherKey));

    public async Task<string> SdkLoginAsync(string user) =>
        (await Store.CallAsync(HttpMethod.Post, "/sdk/login", new { user })).Expect(HttpStatusCode.OK).Text("sdkToken");

    public async Task<string> TicketAsync(string sdkToken) =>
        (await Store.CallAsync(HttpMethod.Post, "/sdk/ticket", bearer: sdkToken)).Expect(HttpStatusCode.OK).Text("ticket");

    public Task<Reply> LoginWithAsync(string ticket) => Api.CallAsync(HttpMethod.Post, "/v1/auth/fake", new { ticket });

    public Task<Reply> RefreshAsync(string refreshToken) =>
        Api.CallAsync(HttpMethod.Post, "/v1/auth/refresh", new { refreshToken });

    public async Task<Client> SignInAsync(string user = "ana")
    {
        var sdkToken = await SdkLoginAsync(user);
        var session = (await LoginWithAsync(await TicketAsync(sdkToken))).Expect(HttpStatusCode.OK);
        return new(this, sdkToken, session.Text("accessToken"), session.Text("refreshToken"),
            session.Body.GetProperty("profile").GetProperty("playerId").GetGuid());
    }

    public async ValueTask DisposeAsync()
    {
        await _api.DisposeAsync();
        await _store.DisposeAsync();
        await _store2.DisposeAsync();
        await using var connection = new NpgsqlConnection(_connectionString);
        NpgsqlConnection.ClearPool(connection);
    }
}

/// <summary>Un jugador con sesión en la tienda de prueba y en el backend.</summary>
public sealed record Client(TestApp App, string SdkToken, string AccessToken, string RefreshToken, Guid PlayerId)
{
    public Task<Reply> GetAsync(string path) => App.Api.CallAsync(HttpMethod.Get, "/v1/" + path, bearer: AccessToken);

    public Task<Reply> PostAsync(string path) => App.Api.CallAsync(HttpMethod.Post, "/v1/" + path, bearer: AccessToken);

    public Task<Reply> OrderAsync(string productId, string key) => App.Api.CallAsync(
        HttpMethod.Post, "/v1/store/orders", new { productId }, AccessToken, ("Idempotency-Key", key));

    public async Task<Reply> ConfirmAsync(Reply order) =>
        (await PostAsync($"store/orders/{order.Text("id")}/confirm")).Expect(HttpStatusCode.OK);

    public async Task DecideAsync(Reply order, string decision = "authorize") =>
        (await App.Store.CallAsync(HttpMethod.Post,
            $"/sdk/transactions/{order.Text("storeTransactionId")}/{decision}", bearer: SdkToken))
        .Expect(HttpStatusCode.NoContent);

    public async Task<int> ItemCountAsync() =>
        (await GetAsync("inventory")).Expect(HttpStatusCode.OK).Body.GetProperty("items").GetArrayLength();

    public async Task<JsonElement> OnlyOrderAsync() =>
        Assert.Single((await GetAsync("store/orders")).Body.GetProperty("orders").EnumerateArray());

    /// <summary>Compra completa: orden, autorización y entrega.</summary>
    public async Task<Reply> BuyAsync(string productId = TestApp.Star)
    {
        var order = (await OrderAsync(productId, Guid.NewGuid().ToString("N"))).Expect(HttpStatusCode.Created);
        await DecideAsync(order);
        return await ConfirmAsync(order);
    }
}
