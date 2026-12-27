using System.Text;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using Toybolt.Api.Auth;
using Toybolt.Api;
using Toybolt.Api.Data;
using Toybolt.Api.Groups;
using Toybolt.Api.Http;
using Toybolt.Api.Matches;
using Toybolt.Api.Orders;
using Toybolt.Api.Realtime;
using Toybolt.Api.Social;
using Toybolt.Api.Store;

var builder = WebApplication.CreateBuilder(args);
var config = builder.Configuration;

// Sin valores por defecto: si falta algo, no arranca.
string Required(string key) => config[key] is { Length: > 0 } value
    ? value
    : throw new InvalidOperationException($"Falta la configuración obligatoria '{key}'.");

var connectionString = Required("ConnectionStrings:Default");
var jwtKey = Encoding.UTF8.GetBytes(Required("Jwt:Key"));
if (jwtKey.Length < 32)
    throw new InvalidOperationException("'Jwt:Key' debe tener al menos 32 bytes.");
var jwt = new JwtSettings(new SymmetricSecurityKey(jwtKey));

var fakeStores = new HashSet<string>();
foreach (var (provider, section) in FakeStorePlatform.All)
{
    if (!config.GetValue($"{section}:Enabled", false))
        continue;
    if (builder.Environment.IsProduction())
        throw new InvalidOperationException("La tienda de prueba no puede activarse en Production.");

    var url = new Uri(Required($"{section}:Url").TrimEnd('/') + "/");
    var publisherKey = Required($"{section}:PublisherKey");
    builder.Services.AddHttpClient(provider, http =>
    {
        http.BaseAddress = url;
        http.DefaultRequestHeaders.Add("X-Publisher-Key", publisherKey);
        http.Timeout = TimeSpan.FromSeconds(5);
    });
    builder.Services.AddTransient<IStorePlatform>(services => new FakeStorePlatform(
        provider, services.GetRequiredService<IHttpClientFactory>().CreateClient(provider)));
    fakeStores.Add(provider);
}

// La dirección y la clave del GameHost van juntas; sin ellas no se pueden empezar carreras.
string? gameHostKey = null;
if (config["GameHost:Url"] is { Length: > 0 } || config["GameHost:Key"] is { Length: > 0 })
{
    var url = new Uri(Required("GameHost:Url").TrimEnd('/') + "/");
    gameHostKey = Required("GameHost:Key");
    if (gameHostKey.Length < 32)
        throw new InvalidOperationException("'GameHost:Key' debe tener al menos 32 caracteres.");
    builder.Services.AddHttpClient<IGameHost, HttpGameHost>(http =>
    {
        http.BaseAddress = url;
        http.DefaultRequestHeaders.Add("X-Internal-Key", gameHostKey);
        http.Timeout = HttpGameHost.LaunchTimeout;
    });
}
else
{
    builder.Services.AddSingleton<IGameHost, NoGameHost>();
}

var presence = new PresenceSettings(
    TimeSpan.FromSeconds(config.GetValue("Presence:GraceSeconds", 10)),
    TimeSpan.FromSeconds(config.GetValue("Presence:LeaveSeconds", 60)));
var scheduler = new SchedulerSettings(
    TimeSpan.FromSeconds(config.GetValue("Matchmaking:BotFillSeconds", 45)),
    presence,
    config.GetValue("Scheduler:Enabled", true));

var interval = TimeSpan.FromSeconds(config.GetValue("Reconciliation:IntervalSeconds", 60));
var authPerMinute = config.GetValue("RateLimit:AuthPerMinute", 30);

builder.Services.AddDbContext<ToyboltDbContext>(options => options.UseNpgsql(connectionString));
builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddSingleton(jwt);
builder.Services.AddScoped<ReconciliationService>();
builder.Services.AddScoped<OrderService>();
builder.Services.AddScoped<AuthService>();
builder.Services.AddSingleton(presence);
builder.Services.AddSingleton(scheduler);
builder.Services.AddSingleton<Presence>();
builder.Services.AddSingleton<Limits>();
builder.Services.AddSingleton<Hub>();
builder.Services.AddSingleton<Launcher>();
builder.Services.AddSingleton<Scheduler>();
builder.Services.AddHostedService(services => services.GetRequiredService<Scheduler>());
builder.Services.AddScoped<Notifier>();
builder.Services.AddScoped<SocialService>();
builder.Services.AddScoped<GroupService>();
builder.Services.AddScoped<MatchService>();
builder.Services.AddHostedService(services =>
    ActivatorUtilities.CreateInstance<ReconciliationWorker>(services, interval));
builder.Services.Configure<RouteHandlerOptions>(options => options.ThrowOnBadRequest = true);

builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme).AddJwtBearer();
builder.Services.AddOptions<JwtBearerOptions>(JwtBearerDefaults.AuthenticationScheme)
    .Configure<TimeProvider>((options, clock) =>
    {
        options.MapInboundClaims = false;
        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidIssuer = JwtSettings.Issuer,
            ValidAudience = JwtSettings.Audience,
            IssuerSigningKey = jwt.Key,
            ValidAlgorithms = [SecurityAlgorithms.HmacSha256],
            // El vencimiento se mide con el mismo reloj que emite el acceso.
            LifetimeValidator = (_, expires, _, _) => expires > clock.GetUtcNow().UtcDateTime,
        };
        options.Events = new JwtBearerEvents
        {
            OnChallenge = context =>
            {
                context.HandleResponse();
                var error = ApiException.Unauthorized();
                return Errors.WriteAsync(context.HttpContext, error.Status, error.Code, error.Message);
            },
        };
    });
builder.Services.AddAuthorization();

builder.Services.AddRateLimiter(options =>
{
    options.OnRejected = async (context, _) => await Errors.WriteAsync(
        context.HttpContext, 429, "rate_limited", "Demasiados pedidos. Espera un momento.");
    options.AddPolicy(Endpoints.AuthRateLimit, context => RateLimitPartition.GetFixedWindowLimiter(
        context.Connection.RemoteIpAddress?.ToString() ?? "unknown",
        _ => new FixedWindowRateLimiterOptions { PermitLimit = authPerMinute, Window = TimeSpan.FromMinutes(1) }));
});

var app = builder.Build();

if (config.GetValue("Database:AutoMigrate", false))
{
    await using var scope = app.Services.CreateAsyncScope();
    await scope.ServiceProvider.GetRequiredService<ToyboltDbContext>().Database.MigrateAsync();
}

try
{
    await using var scope = app.Services.CreateAsyncScope();
    await scope.ServiceProvider.GetRequiredService<MatchService>().RecoverAsync(CancellationToken.None);
}
catch (Exception e)
{
    // Sin base de datos la API arranca igual y /health lo informa.
    app.Logger.LogError(e, "No se pudo revisar lo que quedó a medias.");
}

app.Lifetime.ApplicationStopping.Register(app.Services.GetRequiredService<Hub>().CloseAll);

app.UseApiErrors();
app.UseWebSockets(new WebSocketOptions
{
    KeepAliveInterval = TimeSpan.FromSeconds(15),
    KeepAliveTimeout = TimeSpan.FromSeconds(30),
});
app.UseRouting();
app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();
app.MapToyboltEndpoints(fakeStores);
app.MapSocialEndpoints();
app.MapInternalEndpoints(gameHostKey);
app.Run();
