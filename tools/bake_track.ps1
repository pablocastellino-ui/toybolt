# Genera la escena visual de una pista (por defecto la Cocina) y hornea su luz. Abre el editor con ventana (necesita GPU).
# Uso: tools/bake_track.ps1 [-Track <id>] [-Godot <ruta>] [-TimeoutSeconds 300]   (o variable de entorno GODOT)
param(
    [string]$Track = "kitchen",
    [string]$Godot = $env:GODOT,
    [int]$TimeoutSeconds = 300
)

if (-not $Godot) {
    $Godot = "E:/Godot 4.7/Godot_v4.7.2-stable_win64_console.exe"
}
$project = Join-Path (Split-Path -Parent $PSScriptRoot) "client"
$folder = Join-Path $project "content/tracks/$Track"
$tool = if ($Track -match "^kitchen(_(\d|arena))?$") { "bake_track" } else { "bake_theme" }
$log = Join-Path ([IO.Path]::GetTempPath()) "toybolt_bake_$PID"

function Invoke-Step {
    param([string]$Name, [string]$Arguments, [string]$ErrorPattern = "^\s*(SCRIPT |USER )?ERROR:")

    Write-Host "== $Name"
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $process = Start-Process -FilePath $Godot -PassThru -NoNewWindow `
        -ArgumentList "--no-header --path `"$project`" $Arguments" `
        -RedirectStandardOutput "$log.out" -RedirectStandardError "$log.err"
    # Sin leer Handle, ExitCode puede quedar vacio.
    $null = $process.Handle
    $finished = $process.WaitForExit($TimeoutSeconds * 1000)
    if (-not $finished) {
        # Solo el proceso lanzado y sus hijos.
        & taskkill /T /F /PID $process.Id | Out-Null
    }
    $output = @(Get-Content "$log.out", "$log.err" -ErrorAction SilentlyContinue)
    Remove-Item "$log.out", "$log.err" -ErrorAction SilentlyContinue
    $output | ForEach-Object { Write-Host $_ }

    if (-not $finished) {
        Write-Host "FALLO: $Name supero $TimeoutSeconds s."
        exit 1
    }
    if ($process.ExitCode -ne 0) {
        Write-Host "FALLO: $Name (codigo $($process.ExitCode))."
        exit 1
    }
    if ($output -match $ErrorPattern) {
        Write-Host "FALLO: $Name informo errores."
        exit 1
    }
    Write-Host ("   {0:N0} s" -f $watch.Elapsed.TotalSeconds)
}

$total = [Diagnostics.Stopwatch]::StartNew()
Invoke-Step "Importacion" "--headless --import"
Invoke-Step "Generacion de la escena" "--resolution 320x180 --script res://tools/$tool.gd -- --track=$Track"
Invoke-Step "Importacion" "--headless --import"
# El editor reescribe project.godot al guardar (pierde secciones y comentarios): se restaura.
$settings = Join-Path $project "project.godot"
$original = [IO.File]::ReadAllBytes($settings)
$started = Get-Date
# El editor emite errores propios al pulsar el boton y al cerrar: solo cuentan los de scripts.
try {
    Invoke-Step "Horneado" "--editor -- --bake-track --track=$Track" "^\s*SCRIPT ERROR:"
} finally {
    [IO.File]::WriteAllBytes($settings, $original)
}

$data = Get-Item (Join-Path $folder "${Track}_baked.lmbake") -ErrorAction SilentlyContinue
if (-not $data -or $data.LastWriteTime -lt $started) {
    Write-Host "FALLO: no se genero el mapa de luz."
    exit 1
}
Write-Host ("OK en {0:N0} s" -f $total.Elapsed.TotalSeconds)
exit 0
