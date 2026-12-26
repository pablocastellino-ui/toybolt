# Exporta el servidor de carrera para Linux y construye su imagen de Docker.
# Uso: tools/build_server.ps1 [-Godot <ruta>] [-Tag toybolt-server] [-SkipImage]
# Requiere las plantillas de exportacion de Godot y Docker en marcha. No publica la imagen.
param(
    [string]$Godot = $env:GODOT,
    [string]$Tag = "toybolt-server",
    [switch]$SkipImage
)

if (-not $Godot) {
    $Godot = "E:/Godot 4.7/Godot_v4.7.2-stable_win64_console.exe"
}
$root = Split-Path -Parent $PSScriptRoot
$project = Join-Path $root "client"
$output = Join-Path $root "builds/server"
$binary = Join-Path $output "toybolt_server.x86_64"

New-Item -ItemType Directory -Force $output | Out-Null
# Los productos de una exportacion anterior no deben pasar por nuevos.
foreach ($file in $binary, (Join-Path $output "toybolt_server.pck")) {
    if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
}

& $Godot --headless --no-header --path $project --import
if ($LASTEXITCODE -ne 0) { Write-Host "FALLO: importacion."; exit 1 }
& $Godot --headless --no-header --path $project --export-release "Linux Server" $binary
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $binary)) {
    Write-Host "FALLO: exportacion."
    exit 1
}
if ($SkipImage) { Write-Host "OK: $output"; exit 0 }

docker build -t $Tag -f (Join-Path $root "deploy/game-server/Dockerfile") $output
if ($LASTEXITCODE -ne 0) { Write-Host "FALLO: imagen."; exit 1 }
Write-Host "OK: imagen $Tag"
exit 0
