# Levanta el backend local: PostgreSQL descartable en Docker, la tienda de prueba y la API.
# Uso: tools/dev_backend.ps1 [-ApiPort 5080] [-StorePort 5081] [-Run { <bloque> }]
# Sin -Run queda en primer plano hasta Ctrl+C. Con -Run ejecuta el bloque con el backend listo y
# termina con su codigo de salida; el bloque ve TOYBOLT_API_URL, TOYBOLT_STORE_URL y
# TOYBOLT_PUBLISHER_KEY. Claves y contrasena son aleatorias en cada ejecucion y no se muestran.
param(
    [ValidateRange(1, 65535)][int]$ApiPort = 5080,
    [ValidateRange(1, 65535)][int]$StorePort = 5081,
    [scriptblock]$Run
)

$backend = Join-Path (Split-Path -Parent $PSScriptRoot) "backend"
$work = Join-Path ([IO.Path]::GetTempPath()) ("toybolt-backend-" + [Guid]::NewGuid().ToString("N"))
$apiUrl = "http://127.0.0.1:$ApiPort"
$storeUrl = "http://127.0.0.1:$StorePort"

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
    foreach ($port in @($ApiPort, $StorePort)) {
        if ($listeners | Where-Object { $_.Port -eq $port }) { throw "el puerto $port ya esta en uso" }
    }

    dotnet build (Join-Path $backend "Toybolt.slnx") --nologo -v quiet
    if ($LASTEXITCODE -ne 0) { throw "la compilacion fallo" }
    New-Item -ItemType Directory -Path $work | Out-Null

    $password = New-Secret
    $publisherKey = New-Secret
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

    Set-ProcessVariable "ConnectionStrings__Default" `
        "Host=127.0.0.1;Port=$databasePort;Database=toybolt;Username=postgres;Password=$password"
    Set-ProcessVariable "Jwt__Key" (New-Secret)
    Set-ProcessVariable "Database__AutoMigrate" "true"
    Set-ProcessVariable "Stores__Fake__Enabled" "true"
    Set-ProcessVariable "Stores__Fake__Url" $storeUrl
    $api = Start-Service "api" "Toybolt.Api" $apiUrl
    Wait-Port $ApiPort $api "la API"
    $null = Invoke-WebRequest "$apiUrl/health" -UseBasicParsing -TimeoutSec 30 -ErrorAction Stop

    Write-Host "LISTO api=$apiUrl tienda=$storeUrl"

    if ($Run) {
        Set-ProcessVariable "TOYBOLT_API_URL" $apiUrl
        Set-ProcessVariable "TOYBOLT_STORE_URL" $storeUrl
        Set-ProcessVariable "TOYBOLT_PUBLISHER_KEY" $publisherKey
        $global:LASTEXITCODE = 0
        $ErrorActionPreference = "Stop"
        & $Run
        $code = $global:LASTEXITCODE
    } else {
        Write-Host "Ctrl+C para detener. Registros en $work"
        while (-not $api.HasExited -and -not $store.HasExited) { Start-Sleep -Milliseconds 500 }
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
            Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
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
