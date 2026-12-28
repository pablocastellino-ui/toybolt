# Importa el proyecto, corre las pruebas, las carreras headless y dos carreras cortas en red: una
# directa y otra con pases y DTLS.
# Uso: tools/check.ps1 [-Godot <ruta>]   (o variable de entorno GODOT)
param(
    [string]$Godot = $env:GODOT
)

if (-not $Godot) {
    $Godot = "E:/Godot 4.7/Godot_v4.7.2-stable_win64_console.exe"
}
$project = Join-Path (Split-Path -Parent $PSScriptRoot) "client"

function Invoke-Step {
    param([string]$Name, [string[]]$Arguments)

    Write-Host "== $Name"
    $global:LASTEXITCODE = $null
    # Godot escribe los errores en stderr; no deben cortar la ejecucion aqui.
    $output = & $Godot --headless --no-header --path $project @Arguments 2>&1 | ForEach-Object { "$_" }
    $code = $LASTEXITCODE
    $output | ForEach-Object { Write-Host $_ }

    if ($null -eq $code) {
        Write-Host "FALLO: no se pudo ejecutar '$Godot'."
        exit 1
    }
    if ($code -ne 0) {
        Write-Host "FALLO: $Name (codigo $code)."
        exit $code
    }
    # Godot puede terminar con codigo 0 aunque un script no compile.
    if ($output -match "^\s*(SCRIPT |USER )?(ERROR|WARNING):") {
        Write-Host "FALLO: $Name informo errores o advertencias."
        exit 1
    }
}

Invoke-Step "Importacion" @("--import")
Invoke-Step "Pruebas" @("--script", "res://tests/run_tests.gd")
Invoke-Step "Carrera headless" @("res://server/server_main.tscn", "--", "--participants=16", "--ticks=14400")
Invoke-Step "Carrera de autos con piloto automatico" @("res://server/server_main.tscn", "--", "--participants=16", "--ticks=3600", "--category=ground", "--autopilot")
Invoke-Step "Carrera de aviones con piloto automatico" @("res://server/server_main.tscn", "--", "--participants=16", "--ticks=3600", "--category=air", "--autopilot")
Invoke-Step "Carrera de naves con piloto automatico" @("res://server/server_main.tscn", "--", "--participants=16", "--ticks=3600", "--category=space", "--autopilot")
Invoke-Step "Carrera entre bots" @("res://server/server_main.tscn", "--", "--participants=16", "--bots", "--laps=1")

Write-Host "== Carrera corta en red"
& (Join-Path $PSScriptRoot "net_test.ps1") -Godot $Godot -Clients 2 -Participants 4 -Track test_track -DelayMs 30 -JitterMs 5 -Loss 1
if ($LASTEXITCODE -ne 0) {
    Write-Host "FALLO: Carrera corta en red (codigo $LASTEXITCODE)."
    exit $LASTEXITCODE
}

Write-Host "== Carrera con pases y DTLS"
& (Join-Path $PSScriptRoot "net_test.ps1") -Godot $Godot -Match -Clients 2 -Participants 4 -Track test_track -DelayMs 30 -JitterMs 5 -Loss 1
if ($LASTEXITCODE -ne 0) {
    Write-Host "FALLO: Carrera con pases y DTLS (codigo $LASTEXITCODE)."
    exit $LASTEXITCODE
}

Write-Host "OK"
exit 0
