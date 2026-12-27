# Exporta el juego para Windows y lo empaqueta en un zip para repartir a quienes prueban.
# Uso: tools/build_windows.ps1 [-Godot <ruta>]
# Requiere las plantillas de exportacion de Godot. No firma ni publica nada.
param([string]$Godot = $env:GODOT)

if (-not $Godot) {
    $Godot = "E:/Godot 4.7/Godot_v4.7.2-stable_win64_console.exe"
}
$root = Split-Path -Parent $PSScriptRoot
$project = Join-Path $root "client"
$build = Join-Path $root "builds/windows"
$output = Join-Path $build "Toybolt"
$binary = Join-Path $output "Toybolt.exe"
$zip = Join-Path $build "Toybolt-windows.zip"

New-Item -ItemType Directory -Force $output | Out-Null
# Los productos de una exportacion anterior no deben pasar por nuevos.
$names = "Toybolt.exe", "Toybolt.pck", "LEEME.txt", "LICENCIAS.txt", "medir.cmd"
$files = $names | ForEach-Object { Join-Path $output $_ }
foreach ($file in @($files) + $zip) {
    if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
}

& $Godot --headless --no-header --path $project --import
if ($LASTEXITCODE -ne 0) { Write-Host "FALLO: importacion."; exit 1 }
& $Godot --headless --no-header --path $project --export-release "Windows" $binary
if ($LASTEXITCODE -ne 0) { Write-Host "FALLO: exportacion."; exit 1 }
& $Godot --headless --no-header --path $project --script res://tools/write_licenses.gd -- (Join-Path $output "LICENCIAS.txt")
if ($LASTEXITCODE -ne 0) { Write-Host "FALLO: licencias."; exit 1 }
Copy-Item -Path (Join-Path $root "deploy/windows/*") -Destination $output

foreach ($file in $files) {
    if (-not (Test-Path -LiteralPath $file)) { Write-Host "FALLO: falta $file"; exit 1 }
}
# Solo lo que se reparte: probar el juego puede dejar mediciones en la carpeta.
$staging = Join-Path ([IO.Path]::GetTempPath()) ("toybolt_" + [Guid]::NewGuid().ToString("N"))
$package = Join-Path $staging "Toybolt"
New-Item -ItemType Directory -Force $package | Out-Null
try {
    Copy-Item -LiteralPath $files -Destination $package
    Compress-Archive -Path $package -DestinationPath $zip -ErrorAction Stop
} finally {
    Remove-Item -LiteralPath $staging -Recurse -Force
}
Write-Host ("OK: {0} ({1:N0} MB)" -f $zip, ((Get-Item -LiteralPath $zip).Length / 1MB))
exit 0
