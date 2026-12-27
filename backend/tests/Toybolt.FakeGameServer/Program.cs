using System.Diagnostics;
using System.Text.Json;

// Imita al servidor de carrera de Godot en las pruebas del GameHost. La carpeta que llega en
// `--path` dice cómo comportarse (mode.txt), recibe lo que se le pasó (<id>.json) y permite
// dictarle la salida (<id>.emit, una línea por vez; "exit" termina).
var folder = args[Array.IndexOf(args, "--path") + 1];
var id = Environment.GetEnvironmentVariable("TOYBOLT_MATCH_ID") ?? "child";
var modeFile = Path.Combine(folder, "mode.txt");
var mode = args.Contains("child") ? "child" : File.Exists(modeFile) ? File.ReadAllText(modeFile).Trim() : "ok";

var childPid = 0;
if (mode == "spawn")
{
    var info = new ProcessStartInfo(Environment.ProcessPath!) { UseShellExecute = false };
    info.ArgumentList.Add("child");
    info.ArgumentList.Add("--path");
    info.ArgumentList.Add(folder);
    childPid = Process.Start(info)!.Id;
}

if (mode != "child")
{
    var environment = Environment.GetEnvironmentVariables().Keys.Cast<string>()
        .ToDictionary(name => name, name => Environment.GetEnvironmentVariable(name)!);
    var dump = Path.Combine(folder, id + ".json");
    File.WriteAllText(dump + ".tmp", JsonSerializer.Serialize(new
    {
        args,
        environment,
        pid = Environment.ProcessId,
        childPid,
    }));
    File.Move(dump + ".tmp", dump, true);
}

if (mode == "crash")
    return 1;
if (mode is "ok" or "spawn" or "die")
{
    Console.WriteLine("Godot Engine - línea que se ignora");
    Console.WriteLine("""{"event":"server_started"}""");
}

if (mode == "die")
    return 1;

var emit = Path.Combine(folder, id + ".emit");
var sent = 0;
// Un huérfano no dura para siempre.
for (var tick = 0; tick < 1200; tick++)
{
    if (mode != "child" && File.Exists(emit))
    {
        try
        {
            var lines = File.ReadAllLines(emit);
            for (; sent < lines.Length; sent++)
            {
                if (lines[sent] == "exit")
                    return 0;
                Console.WriteLine(lines[sent]);
            }
        }
        catch (IOException)
        {
            // La prueba todavía lo está escribiendo.
        }
    }

    Thread.Sleep(50);
}

return 0;
