using System.Security.Cryptography;
using System.Text;

namespace Toybolt.GameHost;

/// <summary>
/// Lanza un servidor de carrera por pedido de la API. Solo debe ser accesible desde la red interna;
/// hacia fuera se abren únicamente los puertos UDP de las carreras.
/// </summary>
public static class GameHostApp
{
    private const string KeyHeader = "X-Internal-Key";
    private const string DefaultUrl = "http://127.0.0.1:5082";

    public static void Main(string[] args)
    {
        var builder = WebApplication.CreateBuilder(args);
        // En loopback salvo que se configure otra dirección.
        if (builder.Configuration["urls"] is not { Length: > 0 }
            && builder.Configuration["http_ports"] is not { Length: > 0 }
            && !builder.Configuration.GetSection("Kestrel:Endpoints").GetChildren().Any())
            builder.WebHost.UseUrls(DefaultUrl);

        // Se valida al construir los servicios: así las pruebas pueden configurar el host.
        builder.Services.AddSingleton(services => GameHostOptions.From(services.GetRequiredService<IConfiguration>()));
        builder.Services.AddHttpClient(ApiReporter.ClientName, (services, http) =>
        {
            var options = services.GetRequiredService<GameHostOptions>();
            http.BaseAddress = new Uri(options.ApiUrl.TrimEnd('/') + "/");
            http.DefaultRequestHeaders.Add(KeyHeader, options.InternalKey);
            http.Timeout = TimeSpan.FromSeconds(10);
        });
        builder.Services.AddSingleton(TimeProvider.System);
        builder.Services.AddSingleton<ApiReporter>();
        builder.Services.AddSingleton<MatchSupervisor>();
        builder.Services.AddHostedService(services => services.GetRequiredService<MatchSupervisor>());

        var app = builder.Build();
        var options = app.Services.GetRequiredService<GameHostOptions>();
        var expected = SHA256.HashData(Encoding.UTF8.GetBytes(options.InternalKey));

        static IResult Error(int status, string code, string message) =>
            Results.Json(new { error = new { code, message } }, statusCode: status);

        app.Use(async (context, next) =>
        {
            var given = SHA256.HashData(Encoding.UTF8.GetBytes(context.Request.Headers[KeyHeader].ToString()));
            if (!CryptographicOperations.FixedTimeEquals(given, expected))
            {
                await Error(401, "unauthorized", "Clave incorrecta.").ExecuteAsync(context);
                return;
            }

            await next(context);
        });

        app.MapGet("/health", (MatchSupervisor supervisor) =>
            new { status = "healthy", running = supervisor.Count, max = options.MaxMatches });

        app.MapPost("/matches", async (MatchRequest request, MatchSupervisor supervisor) =>
        {
            if (!request.IsValid)
                return Error(400, "invalid_request", "El pedido no es válido.");
            var (outcome, hosted) = await supervisor.StartAsync(request);
            return outcome switch
            {
                StartOutcome.Started => Results.Json(hosted, statusCode: 201),
                StartOutcome.NoCapacity => Error(503, "no_capacity", "No hay lugar para otra carrera."),
                _ => Error(502, "start_failed", "El servidor de carrera no arrancó."),
            };
        });

        app.MapGet("/matches/{id:guid}", async (Guid id, MatchSupervisor supervisor) =>
            await supervisor.FindAsync(id) is { } hosted
                ? Results.Ok(hosted)
                : Error(404, "match_not_found", "La carrera no está."));

        app.MapDelete("/matches/{id:guid}", async (Guid id, MatchSupervisor supervisor) =>
        {
            await supervisor.StopMatchAsync(id);
            return Results.NoContent();
        });

        app.Run();
    }
}
