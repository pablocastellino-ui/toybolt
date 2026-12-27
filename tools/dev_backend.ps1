# Levanta el backend local: PostgreSQL descartable en Docker, dos tiendas de prueba, el GameHost y
# la API.
# Uso: tools/dev_backend.ps1 [-ApiPort 5080] [-StorePort 5081] [-Store2Port 5083]
#      [-GameHostPort 5082] [-Godot <ruta>] [-BotFillSeconds 45] [-Run { <bloque> }]
# Sin -Run queda en primer plano hasta Ctrl+C. Con -Run ejecuta el bloque con el backend listo y
# termina con su codigo de salida; el bloque ve TOYBOLT_API_URL, TOYBOLT_STORE_URL,
# TOYBOLT_STORE2_URL y TOYBOLT_PUBLISHER_KEY (la de la primera tienda). Claves y contrasena son
# aleatorias en cada ejecucion y no se muestran.
# -Store2Port y -GameHostPort: si no se indican y el predeterminado esta ocupado, usan uno libre.
# El GameHost lanza los servidores de carrera con Godot, sobre client/ (debe estar importado).
param(
    [ValidateRange(1, 65535)][int]$ApiPort = 5080,
    [ValidateRange(1, 65535)][int]$StorePort = 5081,
    [ValidateRange(1, 65535)][int]$Store2Port = 5083,
    [ValidateRange(1, 65535)][int]$GameHostPort = 5082,
    [string]$Godot = $env:GODOT,
    [ValidateRange(1, 600)][int]$BotFillSeconds = 45,
    [scriptblock]$Run
)

if (-not $Godot) {
    $Godot = "E:/Godot 4.7/Godot_v4.7.2-stable_win64_console.exe"
}
$root = Split-Path -Parent $PSScriptRoot
$backend = Join-Path $root "backend"
$work = Join-Path ([IO.Path]::GetTempPath()) ("toybolt-backend-" + [Guid]::NewGuid().ToString("N"))
$apiUrl = "http://127.0.0.1:$ApiPort"
$storeUrl = "http://127.0.0.1:$StorePort"
# Los puertos que el usuario no indico se reemplazan si estan ocupados.
$fixedPorts = @($PSBoundParameters.Keys)

function New-Secret {
    $bytes = New-Object byte[] 32
    $random = [Security.Cryptography.RandomNumberGenerator]::Create()
    $random.GetBytes($bytes)
    $random.Dispose()
    return -join ($bytes | ForEach-Object { $_.ToString("x2") })
}

function Set-ProcessVariable {
    param([string]$Name, [string]$Value)

    # Se recuerda el valor anterior para dejar la consola como estaba.
    if (-not $script:previous.ContainsKey($Name)) {
        $script:previous[$Name] = [Environment]::GetEnvironmentVariable($Name)
    }
    [Environment]::SetEnvironmentVariable($Name, $Value)
}

function Start-Service {
    param([string]$Name, [string]$Project, [string]$Url)

    $folder = Join-Path $backend "src/$Project/bin/Debug/net11.0"
    Set-ProcessVariable "ASPNETCORE_URLS" $Url
    $process = Start-Process -FilePath "dotnet" -ArgumentList "`"$folder/$Project.dll`"" `
        -WorkingDirectory $folder -PassThru -NoNewWindow `
        -RedirectStandardOutput "$work/$Name.out" -RedirectStandardError "$work/$Name.err"
    # Sin pedir el identificador, PowerShell 5.1 no conserva el codigo de salida.
    $null = $process.Handle
    $script:processes += $process
    return $process
}

function Get-FreePort {
    $listener = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0)
    $listener.Start()
    $port = $listener.LocalEndpoint.Port
    $listener.Stop()
    return $port
}

function Wait-Port {
    param([int]$Port, $Process, [string]$Name)

    for ($i = 0; $i -lt 300; $i++) {
        if ($Process.HasExited) { throw "$Name termino al arrancar" }
        $client = New-Object Net.Sockets.TcpClient
        try {
            $client.Connect("127.0.0.1", $Port)
            return
        }
        catch {
            Start-Sleep -Milliseconds 200
        }
        finally {
            $client.Close()
        }
    }
    throw "$Name no respondio a tiempo"
}

$previous = @{}
$processes = @()
$container = ""
$code = 1
try {
    $null = docker version --format "{{.Server.Version}}" 2>$null
    if ($LASTEXITCODE -ne 0) { throw "Docker no responde. Abre Docker Desktop y vuelve a intentar." }

    $listeners = [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()
    $used = @($listeners | ForEach-Object { $_.Port })
    if ($fixedPorts -notcontains "Store2Port" -and $used -contains $Store2Port) { $Store2Port = Get-FreePort }
    if ($fixedPorts -notcontains "GameHostPort" -and $used -contains $GameHostPort) { $GameHostPort = Get-FreePort }
    $ports = @($ApiPort, $StorePort, $Store2Port, $GameHostPort)
    foreach ($port in $ports) {
        if ($used -contains $port) { throw "el puerto $port ya esta en uso" }
    }
    if (@($ports | Sort-Object -Unique).Count -ne $ports.Count) { throw "los puertos no pueden repetirse" }
    $store2Url = "http://127.0.0.1:$Store2Port"
    $gameHostUrl = "http://127.0.0.1:$GameHostPort"
    if (-not (Test-Path -LiteralPath $Godot)) {
        Write-Host "AVISO: no existe '$Godot'; las carreras no podran empezar."
    }

    dotnet build (Join-Path $backend "Toybolt.slnx") --nologo -v quiet
    if ($LASTEXITCODE -ne 0) { throw "la compilacion fallo" }
    New-Item -ItemType Directory -Path $work | Out-Null

    $password = New-Secret
    $publisherKey = New-Secret
    $publisher2Key = New-Secret
    $internalKey = New-Secret
    $container = "toybolt-dev-" + [Guid]::NewGuid().ToString("N").Substring(0, 8)
    # La contrasena pasa por el entorno: "-e NOMBRE" sin valor la toma de este proceso.
    Set-ProcessVariable "POSTGRES_PASSWORD" $password
    $null = docker run -d --rm --name $container -e POSTGRES_PASSWORD -e POSTGRES_DB=toybolt `
        -p 127.0.0.1::5432 postgres:17
    if ($LASTEXITCODE -ne 0) { throw "no se pudo iniciar PostgreSQL" }
    $databasePort = (@(docker port $container 5432/tcp)[0] -split ":")[-1]

    # Por TCP: durante la inicializacion el servidor temporal solo atiende por socket.
    $ready = $false
    for ($i = 0; $i -lt 300 -and -not $ready; $i++) {
        $null = docker exec $container pg_isready -h 127.0.0.1 -U postgres -d toybolt 2>$null
        $ready = $LASTEXITCODE -eq 0
        if (-not $ready) { Start-Sleep -Milliseconds 200 }
    }
    if (-not $ready) { throw "PostgreSQL no respondio a tiempo" }

    Set-ProcessVariable "ASPNETCORE_ENVIRONMENT" "Development"
    Set-ProcessVariable "Stores__Fake__PublisherKey" $publisherKey
    $store = Start-Service "tienda" "Toybolt.FakeStore" $storeUrl
    Wait-Port $StorePort $store "la tienda de prueba"
    Set-ProcessVariable "Stores__Fake__PublisherKey" $publisher2Key
    $store2 = Start-Service "tienda2" "Toybolt.FakeStore" $store2Url
    Wait-Port $Store2Port $store2 "la segunda tienda de prueba"

    # El GameHost arranca antes de definir los secretos de la API: no le hacen falta.
    Set-ProcessVariable "Stores__Fake__PublisherKey" ""
    Set-ProcessVariable "Godot__Executable" $Godot
    Set-ProcessVariable "Godot__Project" (Join-Path $root "client")
    Set-ProcessVariable "PublicHost" "127.0.0.1"
    Set-ProcessVariable "Bind" "127.0.0.1"
    Set-ProcessVariable "Ports" "7777-7792"
    Set-ProcessVariable "MaxMatches" "4"
    Set-ProcessVariable "ApiUrl" $apiUrl
    Set-ProcessVariable "InternalKey" $internalKey
    $gameHost = Start-Service "gamehost" "Toybolt.GameHost" $gameHostUrl
    Wait-Port $GameHostPort $gameHost "el GameHost"
    Set-ProcessVariable "InternalKey" ""
    Set-ProcessVariable "Stores__Fake__PublisherKey" $publisherKey

    Set-ProcessVariable "ConnectionStrings__Default" `
        "Host=127.0.0.1;Port=$databasePort;Database=toybolt;Username=postgres;Password=$password"
    Set-ProcessVariable "Jwt__Key" (New-Secret)
    Set-ProcessVariable "Database__AutoMigrate" "true"
    Set-ProcessVariable "Stores__Fake__Enabled" "true"
    Set-ProcessVariable "Stores__Fake__Url" $storeUrl
    Set-ProcessVariable "Stores__Fake2__Enabled" "true"
    Set-ProcessVariable "Stores__Fake2__Url" $store2Url
    Set-ProcessVariable "Stores__Fake2__PublisherKey" $publisher2Key
    Set-ProcessVariable "GameHost__Url" $gameHostUrl
    Set-ProcessVariable "GameHost__Key" $internalKey
    Set-ProcessVariable "Matchmaking__BotFillSeconds" "$BotFillSeconds"
    $api = Start-Service "api" "Toybolt.Api" $apiUrl
    Wait-Port $ApiPort $api "la API"
    $null = Invoke-WebRequest "$apiUrl/health" -UseBasicParsing -TimeoutSec 30 -ErrorAction Stop

    Write-Host "LISTO api=$apiUrl tienda=$storeUrl tienda2=$store2Url gamehost=$gameHostUrl"

    if ($Run) {
        Set-ProcessVariable "TOYBOLT_API_URL" $apiUrl
        Set-ProcessVariable "TOYBOLT_STORE_URL" $storeUrl
        Set-ProcessVariable "TOYBOLT_STORE2_URL" $store2Url
        Set-ProcessVariable "TOYBOLT_PUBLISHER_KEY" $publisherKey
        $global:LASTEXITCODE = 0
        $ErrorActionPreference = "Stop"
        & $Run
        $code = $global:LASTEXITCODE
    } else {
        Write-Host "Ctrl+C para detener. Registros en $work"
        while (-not ($processes | Where-Object { $_.HasExited })) { Start-Sleep -Milliseconds 500 }
        throw "un proceso del backend termino"
    }
}
catch {
    Write-Host "FALLO: $_"
    $code = 1
}
finally {
    $ErrorActionPreference = "Continue"
    # Solo los procesos y el contenedor iniciados por este script.
    foreach ($process in $processes) {
        if (-not $process.HasExited) {
            # Con sus hijos: el GameHost tiene los servidores de carrera.
            $null = taskkill /T /F /PID $process.Id 2>$null
            $null = $process.WaitForExit(5000)
        }
    }
    if ($container) { $null = docker rm -f -v $container 2>$null }
    foreach ($name in @($previous.Keys)) {
        [Environment]::SetEnvironmentVariable($name, $previous[$name])
    }
    if (Test-Path -LiteralPath $work) {
        if ($code -eq 0) { Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue }
        else { Write-Host "Registros en $work" }
    }
}
exit $code
