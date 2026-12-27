using System.Text;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using Toybolt.Api.Auth;
using Toybolt.Api.Data;
using Toybolt.Api.Http;
using Toybolt.Api.Orders;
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

var fakeStoreEnabled = config.GetValue("Stores:Fake:Enabled", false);
if (fakeStoreEnabled)
{
    if (builder.Environment.IsProduction())
        throw new InvalidOperationException("La tienda de prueba no puede activarse en Production.");

    var url = new Uri(Required("Stores:Fake:Url").TrimEnd('/') + "/");
    var publisherKey = Required("Stores:Fake:PublisherKey");
    builder.Services.AddHttpClient<IStorePlatform, FakeStorePlatform>(http =>
    {
        http.BaseAddress = url;
        http.DefaultRequestHeaders.Add("X-Publisher-Key", publisherKey);
        http.Timeout = TimeSpan.FromSeconds(5);
    });
}

var interval = TimeSpan.FromSeconds(config.GetValue("Reconciliation:IntervalSeconds", 60));
var authPerMinute = config.GetValue("RateLimit:AuthPerMinute", 30);

builder.Services.AddDbContext<ToyboltDbContext>(options => options.UseNpgsql(connectionString));
builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddSingleton(jwt);
builder.Services.AddScoped<ReconciliationService>();
builder.Services.AddScoped<OrderService>();
builder.Services.AddScoped<AuthService>();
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

app.UseApiErrors();
app.UseRouting();
app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();
app.MapToyboltEndpoints(fakeStoreEnabled);
app.Run();
