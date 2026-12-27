# Prueba de punta a punta entre tiendas: jugadores de las dos tiendas de prueba, el backend, el
# GameHost y los servidores de carrera reales. Cubre grupo y carrera compartidos, reconexion con un
# pase nuevo, busqueda publica con bots, y amigos, invitaciones, chat y bloqueos.
# Uso: tools/social_test.ps1 [-Godot <ruta>] [-Scenario cross,reconnect,public,social]
#      [-ApiPort 5090] [-StorePort 5091]
# Requiere Docker y el proyecto importado. Codigo 1 si falla algun paso.
param(
    [string]$Godot = $env:GODOT,
    [ValidateSet("cross", "reconnect", "public", "social")]
    [string[]]$Scenario = @("cross", "reconnect", "public", "social"),
    [ValidateRange(1, 65535)][int]$ApiPort = 5090,
    [ValidateRange(1, 65535)][int]$StorePort = 5091
)

if (-not $Godot) {
    $Godot = "E:/Godot 4.7/Godot_v4.7.2-stable_win64_console.exe"
}
if (-not (Test-Path -LiteralPath $Godot)) {
    Write-Host "FALLO: no existe '$Godot'."
    exit 1
}
$project = Join-Path (Split-Path -Parent $PSScriptRoot) "client"

function Invoke-Scenario {
    param([string]$Name)

    Write-Host "== $Name"
    # Godot escribe en stderr; no debe cortar la ejecucion aqui.
    $ErrorActionPreference = "Continue"
    $output = & $Godot --headless --no-header --path $project --script res://tools/social_probe.gd -- `
        "--scenario=$Name" "--api-url=$env:TOYBOLT_API_URL" "--store-url=$env:TOYBOLT_STORE_URL" `
        "--store2-url=$env:TOYBOLT_STORE2_URL" 2>&1 | ForEach-Object { "$_" }
    $exit = $LASTEXITCODE
    $output | ForEach-Object { Write-Host $_ }
    if ($exit -ne 0) { throw "escenario $Name (codigo $exit)" }
    if ($output -match "^\s*(SCRIPT |USER )?(ERROR|WARNING):") { throw "escenario $Name informo errores" }
    if (-not ($output -match '"step"')) { throw "escenario $Name no ejecuto ningun paso" }
}

# Los bots completan la carrera publica a los 8 s, en lugar de 45, para no alargar la prueba.
& (Join-Path $PSScriptRoot "dev_backend.ps1") -Godot $Godot -ApiPort $ApiPort -StorePort $StorePort `
    -BotFillSeconds 8 -Run {
    foreach ($name in $Scenario) { Invoke-Scenario $name }
}
$code = $LASTEXITCODE
if ($code -eq 0) { Write-Host "OK" }
exit $code
