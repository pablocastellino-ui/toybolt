using System.Net;

namespace Toybolt.FakeStore;

/// <summary>La tienda de prueba no pide contraseña: solo puede escuchar en este equipo.</summary>
public static class LoopbackGuard
{
    public const string DefaultUrl = "http://127.0.0.1:5081";

    /// <summary>Devuelve las direcciones donde escuchar, o lanza si alguna no es de loopback.</summary>
    public static string[] Urls(IConfiguration config)
    {
        var urls = config["urls"]?.Split(';', StringSplitOptions.RemoveEmptyEntries) ?? [];
        if (urls.Length == 0 && (config["http_ports"] ?? config["https_ports"]) is { Length: > 0 })
            throw new InvalidOperationException("La tienda de prueba no admite HTTP_PORTS: escucha en todas las redes.");

        var endpoints = config.GetSection("Kestrel:Endpoints").GetChildren().Select(e => e["Url"] ?? "");
        foreach (var url in urls.Concat(endpoints))
        {
            if (!IsLoopback(url))
                throw new InvalidOperationException($"La tienda de prueba solo escucha en loopback, no en '{url}'.");
        }

        return urls.Length > 0 ? urls : [DefaultUrl];
    }

    private static bool IsLoopback(string url)
    {
        if (!Uri.TryCreate(url, UriKind.Absolute, out var uri))
            return false;
        return uri.Host.Equals("localhost", StringComparison.OrdinalIgnoreCase)
            || IPAddress.TryParse(uri.Host.Trim('[', ']'), out var address) && IPAddress.IsLoopback(address);
    }
}
