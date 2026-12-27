using System.Diagnostics;

namespace Toybolt.GameHost;

/// <summary>Servidor de Godot de una carrera. Los secretos van solo en su entorno.</summary>
public static class GodotProcess
{
    private const string Scene = "res://server/net_server_main.tscn";
    /// <summary>Configuración que el juego no necesita y no debe heredar.</summary>
    private static readonly string[] Secrets = ["InternalKey", "ConnectionStrings", "Jwt", "Stores", "GameHost"];

    public static Process Start(GameHostOptions options, MatchRequest request, int port, MatchCertificate certificate)
    {
        var info = new ProcessStartInfo(options.Executable)
        {
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardInput = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
        };
        info.ArgumentList.Add("--headless");
        info.ArgumentList.Add("--no-header");
        if (options.Project is { } project)
        {
            info.ArgumentList.Add("--path");
            info.ArgumentList.Add(project);
        }

        foreach (var argument in new[]
        {
            Scene, "--", "--match", $"--bind={options.Bind}", $"--port={port}", $"--track={request.Track}",
            $"--category={request.Category}", $"--participants={request.Participants}", $"--laps={request.Laps}",
            $"--players={request.Players}",
        })
        {
            info.ArgumentList.Add(argument);
        }

        foreach (var name in info.Environment.Keys.ToList())
        {
            if (Secrets.Any(s => name.Equals(s, StringComparison.OrdinalIgnoreCase)
                || name.StartsWith(s + "__", StringComparison.OrdinalIgnoreCase)))
                info.Environment.Remove(name);
        }

        info.Environment["TOYBOLT_MATCH_ID"] = request.MatchId.ToString();
        info.Environment["TOYBOLT_TICKET_KEY"] = request.TicketKey;
        info.Environment["TOYBOLT_TLS_KEY"] = certificate.PrivateKeyPem;
        info.Environment["TOYBOLT_TLS_CERT"] = certificate.CertificatePem;
        return Process.Start(info) ?? throw new InvalidOperationException("El servidor de carrera no arrancó.");
    }

    /// <summary>En Windows el ejecutable de consola lanza otro proceso: se termina el árbol entero.</summary>
    public static void Kill(Process process)
    {
        try
        {
            process.Kill(entireProcessTree: true);
        }
        catch (Exception e) when (e is InvalidOperationException or System.ComponentModel.Win32Exception
            or AggregateException)
        {
            // Ya había terminado.
        }
    }
}
