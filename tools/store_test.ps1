# Prueba de punta a punta de la tienda: el cliente de Godot contra el backend real y la tienda de
# prueba. Cubre inicio de sesion, invitacion, compra, cancelacion, compra interrumpida y reembolso.
# Uso: tools/store_test.ps1 [-Godot <ruta>] [-ApiPort 5090] [-StorePort 5091]
# Requiere Docker y el proyecto importado. Codigo 1 si falla algun paso.
param(
    [string]$Godot = $env:GODOT,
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
    $output = & $Godot --headless --no-header --path $project --script res://tools/store_probe.gd -- `
        "--scenario=$Name" "--api-url=$env:TOYBOLT_API_URL" "--store-url=$env:TOYBOLT_STORE_URL" 2>&1 |
        ForEach-Object { "$_" }
    $exit = $LASTEXITCODE
    $output | ForEach-Object { Write-Host $_ }
    if ($exit -ne 0) { throw "escenario $Name (codigo $exit)" }
    if ($output -match "^\s*(SCRIPT |USER )?(ERROR|WARNING):") { throw "escenario $Name informo errores" }
    if (-not ($output -match '"step"')) { throw "escenario $Name no ejecuto ningun paso" }
}

function Invoke-AnaRefund {
    # Reembolsa la compra de ana como lo haria la tienda.
    $json = @{ ContentType = "application/json"; Method = "Post" }
    $sdk = Invoke-RestMethod "$env:TOYBOLT_STORE_URL/sdk/login" -Body '{"user":"ana"}' @json
    $ticket = Invoke-RestMethod "$env:TOYBOLT_STORE_URL/sdk/ticket" -Method Post `
        -Headers @{ Authorization = "Bearer $($sdk.sdkToken)" }
    $session = Invoke-RestMethod "$env:TOYBOLT_API_URL/v1/auth/fake" `
        -Body (@{ ticket = $ticket.ticket } | ConvertTo-Json) @json
    $orders = Invoke-RestMethod "$env:TOYBOLT_API_URL/v1/store/orders" `
        -Headers @{ Authorization = "Bearer $($session.accessToken)" }
    $order = @($orders.orders | Where-Object { $_.status -eq "delivered" })
    if ($order.Count -ne 1) { throw "se esperaba una orden entregada de ana y hay $($order.Count)" }
    $null = Invoke-RestMethod "$env:TOYBOLT_STORE_URL/web/transactions/by-order/$($order[0].id)/refund" `
        -Method Post -Headers @{ "X-Publisher-Key" = $env:TOYBOLT_PUBLISHER_KEY }
}

& (Join-Path $PSScriptRoot "dev_backend.ps1") -ApiPort $ApiPort -StorePort $StorePort -Run {
    Invoke-Scenario "flow"
    Invoke-Scenario "interrupt"
    Invoke-Scenario "recover"
    Invoke-AnaRefund
    Invoke-Scenario "refunded"
}
$code = $LASTEXITCODE
if ($code -eq 0) { Write-Host "OK" }
exit $code
