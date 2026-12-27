using System.Net;

namespace Toybolt.GameHost;

public sealed record GameHostOptions
{
    /// <summary>Ejecutable de Godot, o el servidor exportado en producción.</summary>
    public required string Executable { get; init; }
    /// <summary>Carpeta del proyecto en desarrollo (`--path`); nulo con el ejecutable exportado.</summary>
    public string? Project { get; init; }
    /// <summary>Dirección que usan los jugadores para llegar a los puertos UDP.</summary>
    public required string PublicHost { get; init; }
    /// <summary>Dirección donde escuchan los servidores de carrera.</summary>
    public required string Bind { get; init; }
    public required int FirstPort { get; init; }
    public required int LastPort { get; init; }
    public required int MaxMatches { get; init; }
    public required string ApiUrl { get; init; }
    public required string InternalKey { get; init; }
    public TimeSpan StartTimeout { get; init; } = TimeSpan.FromSeconds(30);
    public TimeSpan MaxMatchTime { get; init; } = TimeSpan.FromMinutes(30);

    public static GameHostOptions From(IConfiguration config)
    {
        string Required(string key) => config[key] is { Length: > 0 } value
            ? value
            : throw new InvalidOperationException($"Falta la configuración obligatoria '{key}'.");

        var bind = config["Bind"] is { Length: > 0 } address ? address : "127.0.0.1";
        var ports = Required("Ports").Split('-');
        var max = config.GetValue("MaxMatches", 4);
        if (ports.Length != 2 || !int.TryParse(ports[0], out var first) || !int.TryParse(ports[1], out var last)
            || first < 1 || last > IPEndPoint.MaxPort || first > last || max < 1)
            throw new InvalidOperationException("'Ports' debe ser un rango como 7777-7784 y 'MaxMatches', 1 o más.");

        var key = Required("InternalKey");
        if (key.Length < 32)
            throw new InvalidOperationException("'InternalKey' debe tener al menos 32 caracteres.");
        return new()
        {
            Executable = Required("Godot:Executable"),
            Project = config["Godot:Project"] is { Length: > 0 } project ? Path.GetFullPath(project) : null,
            PublicHost = config["PublicHost"] is { Length: > 0 } host ? host : bind,
            Bind = bind,
            FirstPort = first,
            LastPort = last,
            MaxMatches = max,
            ApiUrl = Required("ApiUrl"),
            InternalKey = key,
            StartTimeout = TimeSpan.FromSeconds(config.GetValue("StartTimeoutSeconds", 30.0)),
            MaxMatchTime = TimeSpan.FromMinutes(config.GetValue("MaxMatchMinutes", 30.0)),
        };
    }
}
