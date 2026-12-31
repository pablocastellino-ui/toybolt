# Levanta un servidor de carrera, un intermediario UDP y N clientes sin pantalla, y resume.
# Uso: tools/net_test.ps1 [-Clients 8] [-Participants 8] [-DelayMs 60] [-JitterMs 10] [-Loss 2]
#      [-CutAt 20 -CutSeconds 10] [-Laps 1] [-Track kitchen] [-Category ground|air|space] [-Godot <ruta>]
#      [-Contact] [-Image toybolt-server] [-Match]
# -Match: modo partida (backend/SOCIAL.md): DTLS, un asiento y un pase por cliente.
# -Contact: los clientes conducen pegados para forzar choques.
# -Image: el servidor corre en un contenedor de esa imagen (ver tools/build_server.ps1).
# Retraso y variacion son por sentido; -CutAt cuenta desde el primer datagrama.
# Codigo 1 si algun cliente no termina la carrera con su vehiculo o si falla un proceso
# (con -Match, tambien si falta el resultado para el GameHost).
param(
    [ValidateRange(1, 16)][int]$Clients = 8,
    [ValidateRange(2, 16)][int]$Participants = 8,
    [double]$DelayMs = 0,
    [double]$JitterMs = 0,
    [ValidateRange(0, 100)][double]$Loss = 0,
    [double]$CutAt = 0,
    [double]$CutSeconds = 0,
    [ValidateRange(1, 20)][int]$Laps = 1,
    [string]$Track = "kitchen",
    [ValidateSet("ground", "air", "space")][string]$Category = "ground",
    [string]$Godot = $env:GODOT,
    [switch]$Contact,
    [string]$Image = "",
    [switch]$Match
)

if (-not $Godot) {
    $Godot = "E:/Godot 4.7/Godot_v4.7.2-stable_win64_console.exe"
}
# El ejecutable de consola de Windows lanza otro proceso: se usa el principal para medirlo.
$plain = $Godot -replace "_console\.exe$", ".exe"
if (Test-Path -LiteralPath $plain) { $Godot = $plain }
if (-not (Test-Path -LiteralPath $Godot)) {
    Write-Host "FALLO: no existe '$Godot'."
    exit 1
}
if ($Clients -gt $Participants) { $Participants = $Clients }
$project = Join-Path (Split-Path -Parent $PSScriptRoot) "client"
$work = Join-Path ([IO.Path]::GetTempPath()) ("toybolt-net-" + [Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $work | Out-Null
$culture = [Globalization.CultureInfo]::InvariantCulture

function Get-FreePort {
    $socket = New-Object System.Net.Sockets.UdpClient(0)
    $port = $socket.Client.LocalEndPoint.Port
    $socket.Close()
    return $port
}

function Start-Godot {
    param([string]$Name, [string]$Arguments)

    $process = Start-Process -FilePath $Godot -PassThru -NoNewWindow `
        -ArgumentList "--headless --no-header --path `"$project`" $Arguments" `
        -RedirectStandardOutput "$work/$Name.out" -RedirectStandardError "$work/$Name.err"
    # Sin pedir el identificador, PowerShell 5.1 no conserva el codigo de salida.
    $null = $process.Handle
    $script:processes += $process
    return $process
}

function Read-Events {
    param([string]$Name)

    Get-Content "$work/$Name.out" -ErrorAction SilentlyContinue |
        Where-Object { $_.StartsWith("{") -and $_.EndsWith("}") } |
        ForEach-Object { $_ | ConvertFrom-Json }
}

function Wait-Line {
    param([string]$Name, [string]$Pattern, $Process)

    for ($i = 0; $i -lt 300; $i++) {
        if (Select-String -Path "$work/$Name.out" -Pattern $Pattern -Quiet -ErrorAction SilentlyContinue) {
            return $true
        }
        if ($Process.HasExited) { return $false }
        Start-Sleep -Milliseconds 100
    }
    return $false
}

function Get-ContainerCpu {
    # Microsegundos de CPU usados por el contenedor y memoria maxima, segun su cgroup.
    $lines = docker exec $container sh -c "grep usage_usec /sys/fs/cgroup/cpu.stat; cat /sys/fs/cgroup/memory.peak" 2>$null
    if ($LASTEXITCODE -ne 0 -or @($lines).Count -lt 2) { return $null }
    return @(([double]($lines[0] -split " ")[1] / 1e6), [double]$lines[1])
}

$secretNames = "TOYBOLT_MATCH_ID", "TOYBOLT_TICKET_KEY", "TOYBOLT_TLS_KEY", "TOYBOLT_TLS_CERT"
$container = ""
$processes = @()
$failures = @()
$peakMemory = 0
$cpuStart = $null
$cpuEnd = $null
$nextSample = 0
try {
    $serverPort = Get-FreePort
    $proxyPort = Get-FreePort
    $serverArguments = "--track=$Track --category=$Category --participants=$Participants --laps=$Laps"
    $dockerOptions = ""
    $tickets = @()
    if ($Match) {
        $setup = Start-Godot "setup" "--script res://tools/net_match_setup.gd -- `"--out=$work`" --players=$Clients"
        if (-not $setup.WaitForExit(60000) -or $setup.ExitCode -ne 0) { throw "no se pudo preparar la partida" }
        $data = Get-Content "$work/match.json" -Raw | ConvertFrom-Json
        $tickets = @($data.tickets)
        # El servidor hereda los secretos por el entorno, nunca por argumentos.
        $env:TOYBOLT_MATCH_ID = $data.matchId
        $env:TOYBOLT_TICKET_KEY = $data.ticketKey
        $env:TOYBOLT_TLS_KEY = [IO.File]::ReadAllText("$work/key.pem")
        $env:TOYBOLT_TLS_CERT = [IO.File]::ReadAllText("$work/cert.pem")
        foreach ($name in $secretNames) { $dockerOptions += "-e $name " }
        $serverArguments = "--match --players=$Clients " + $serverArguments
    } else {
        $serverArguments = "--once --min-players=$Clients " + $serverArguments
    }
    if ($Image) {
        $container = "toybolt-test-" + [Guid]::NewGuid().ToString("N").Substring(0, 8)
        # Solo en esta maquina; el proceso "docker run" termina junto con el contenedor.
        $server = Start-Process -FilePath "docker" -PassThru -NoNewWindow `
            -ArgumentList "run --rm --name $container $dockerOptions-p 127.0.0.1:${serverPort}:24565/udp $Image --port=24565 --bind=* $serverArguments" `
            -RedirectStandardOutput "$work/server.out" -RedirectStandardError "$work/server.err"
        $null = $server.Handle
        $processes += $server
    } else {
        $server = Start-Godot "server" ("res://server/net_server_main.tscn -- --port=$serverPort " + $serverArguments)
    }
    foreach ($name in $secretNames) { Remove-Item "Env:$name" -ErrorAction SilentlyContinue }
    if (-not (Wait-Line "server" "server_started" $server)) { throw "el servidor no arranco" }
    $proxyArguments = "--script res://tools/net_proxy.gd -- --listen=$proxyPort --target=127.0.0.1:$serverPort " +
        "--delay-ms=$($DelayMs.ToString($culture)) --jitter-ms=$($JitterMs.ToString($culture)) " +
        "--loss=$($Loss.ToString($culture))"
    if ($CutSeconds -gt 0) {
        $proxyArguments += " --cut=$($CutAt.ToString($culture)),$($CutSeconds.ToString($culture))"
    }
    $proxy = Start-Godot "proxy" $proxyArguments
    if (-not (Wait-Line "proxy" "proxy_started" $proxy)) { throw "el intermediario no arranco" }
    $timeout = [int](90 + $Laps * 150 + $CutSeconds)
    $clientProcesses = @()
    for ($i = 0; $i -lt $Clients; $i++) {
        $credential = if ($Match) { " `"--cert=$work/cert.pem`" --ticket=$($tickets[$i])" } else { "" }
        $clientProcesses += Start-Godot "client$i" ("--script res://tools/net_bot_client.gd -- " +
            "--port=$proxyPort --archetype=$($i % 4) --color=$i --timeout=$timeout --category=$Category --contact=$([int][bool]$Contact)" + $credential)
    }

    $clock = [Diagnostics.Stopwatch]::StartNew()
    while ($clock.Elapsed.TotalSeconds -lt $timeout + 30) {
        if (@($clientProcesses | Where-Object { -not $_.HasExited }).Count -eq 0) { break }
        if (-not $server.HasExited) {
            $server.Refresh()
            if (-not $Image) { $peakMemory = [Math]::Max($peakMemory, $server.WorkingSet64) }
            $finished = Select-String -Path "$work/server.out" -Pattern '"race_finished"' -Quiet
            if (-not $finished -and (Select-String -Path "$work/server.out" -Pattern '"race_started"' -Quiet)) {
                if ($Image -and $clock.Elapsed.TotalSeconds -ge $nextSample) {
                    $nextSample = $clock.Elapsed.TotalSeconds + 5
                    $used = Get-ContainerCpu
                    if ($used) { $peakMemory = [Math]::Max($peakMemory, $used[1]) }
                    $sample = if ($used) { @($clock.Elapsed.TotalSeconds, $used[0]) } else { $null }
                } elseif ($Image) {
                    $sample = $null
                } else {
                    $sample = @($clock.Elapsed.TotalSeconds, $server.TotalProcessorTime.TotalSeconds)
                }
                if ($sample) {
                    if ($null -eq $cpuStart) { $cpuStart = $sample }
                    $cpuEnd = $sample
                }
            }
        }
        Start-Sleep -Milliseconds 500
    }
    # Sin jugadores la carrera sigue con bots hasta el final.
    if (-not $server.WaitForExit((60 + $Laps * 150) * 1000)) { $failures += "el servidor no termino" }
    elseif ($server.ExitCode -ne 0) { $failures += "servidor con codigo $($server.ExitCode)" }
    for ($i = 0; $i -lt $Clients; $i++) {
        if (-not $clientProcesses[$i].HasExited) { $failures += "cliente $i no termino" }
        elseif ($clientProcesses[$i].ExitCode -ne 0) { $failures += "cliente $i con codigo $($clientProcesses[$i].ExitCode)" }
    }
}
catch {
    $failures += "$_"
}
finally {
    # Ni la clave privada ni la de los pases quedan en disco o en el entorno.
    foreach ($name in $secretNames) { Remove-Item "Env:$name" -ErrorAction SilentlyContinue }
    Remove-Item "$work/key.pem", "$work/match.json" -Force -ErrorAction SilentlyContinue
    # Solo los procesos y el contenedor iniciados por este script.
    if ($container -and -not $server.HasExited) { $null = docker rm -f $container }
    foreach ($process in $processes) {
        if (-not $process.HasExited) {
            Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
            $null = $process.WaitForExit(5000)
        }
    }
}

$errorLines = @(Get-ChildItem $work -File | ForEach-Object { Get-Content $_.FullName } |
    Where-Object { $_ -match "^\s*(SCRIPT |USER )?(ERROR|WARNING):" })
if ($errorLines.Count -gt 0) {
    $failures += "$($errorLines.Count) lineas de error o advertencia"
    $errorLines | Select-Object -First 10 | ForEach-Object { Write-Host "  $_" }
}

$log = @(Read-Events "server")
$reports = @(0..($Clients - 1) | ForEach-Object { Read-Events "client$_" } |
    Where-Object { $_.event -eq "client_report" })
$race = $log | Where-Object { $_.event -eq "race_finished" } | Select-Object -First 1
$raceSeconds = if ($race) { $race.tick / 60.0 } else { 0 }

Write-Host "Condicion: $Clients clientes, $Participants participantes, $Track/$Category, $Laps vuelta(s), retraso $DelayMs ms +/- $JitterMs por sentido, perdida $Loss %, corte $CutSeconds s desde $CutAt s"
Write-Host ("Carrera: {0:N1} s" -f $raceSeconds)
foreach ($row in $reports) {
    $down = 0; $up = 0
    if ($raceSeconds -gt 0) {
        # 28 bytes de cabeceras IP y UDP por datagrama.
        $down = ($row.received_bytes + 28 * $row.received_packets) * 8 / 1000 / $raceSeconds
        $up = ($row.sent_bytes + 28 * $row.sent_packets) * 8 / 1000 / $raceSeconds
    }
    Write-Host ("  id {0}: llegada {1}, bot {2}, rtt {3} ms, margen {4} (min {5}), estados {6} perdidos {7}, bajada {8:N1} kbit/s, subida {9:N1} kbit/s, cortes {10}, reconexiones {11}, saltos {12}, cierre {13}" -f
        $row.id, $row.own_finish_tick, $row.own_bot, $row.rtt_ms, $row.margin_mean, $row.margin_min,
        $row.states_received, $row.states_lost, $down, $up, $row.losses, $row.reconnections, $row.clock_jumps, $row.closed)
    if (-not $row.result) { $failures += "cliente $($row.id) sin resultado ($($row.closed))" }
    elseif ($row.own_bot -or $row.own_finish_tick -lt 0) { $failures += "cliente $($row.id) no llego con su vehiculo" }
}
if ($reports.Count -ne $Clients) { $failures += "faltan informes: $($reports.Count) de $Clients" }

if ($Match) {
    $results = @($log | Where-Object { $_.event -eq "match_result" })
    if ($results.Count -ne 1) { $failures += "match_result emitido $($results.Count) veces" }
    else {
        $rows = @($results[0].players)
        Write-Host "match_result: $($results[0].outcome), $(($rows | ForEach-Object { "asiento $($_.seat) puesto $($_.position) paso $($_.finish_tick) $($_.status)" }) -join '; ')"
        if ($results[0].outcome -ne "finished" -or $rows.Count -ne $Clients -or
            @($rows | Where-Object { $_.status -ne "finished" -or $_.finish_tick -lt 0 }).Count -gt 0) {
            $failures += "match_result inesperado"
        }
    }
    if (@($log | Where-Object { $_.event -eq "player_gone" }).Count -gt 0) { $failures += "player_gone inesperado" }
}
# Lo que viajo por UDP, medido en el intermediario; incluye el cifrado y 28 bytes por datagrama.
$wire = @(Read-Events "proxy" | Where-Object { $_.event -eq "proxy_stats" }) | Select-Object -Last 1
if ($wire -and $wire.seconds -gt 0) {
    Write-Host ("UDP en el intermediario ({0:N1} s, {1} clientes): bajada {2:N1} kbit/s ({3} datagramas, {4} bytes), subida {5:N1} kbit/s ({6} datagramas, {7} bytes), por cliente" -f
        $wire.seconds, $Clients,
        (($wire.down_bytes + 28 * $wire.down_packets) * 8 / 1000 / $wire.seconds / $Clients), $wire.down_packets, $wire.down_bytes,
        (($wire.up_bytes + 28 * $wire.up_packets) * 8 / 1000 / $wire.seconds / $Clients), $wire.up_packets, $wire.up_bytes)
}

$metrics = @($log | Where-Object { $_.event -eq "metrics" })
if ($metrics.Count -gt 0) {
    $steps = ($metrics | Measure-Object steps -Sum).Sum
    $mean = ($metrics | ForEach-Object { $_.step_mean_ms * $_.steps } | Measure-Object -Sum).Sum / $steps
    $slow = ($metrics | Measure-Object slow_steps -Sum).Sum
    Write-Host "Pasos del servidor por encima de 16,6 ms: $slow de $steps"
    Write-Host ("Paso del servidor: medio {0:N3} ms, peor p99 {1:N3} ms, maximo {2:N3} ms" -f $mean,
        ($metrics | Measure-Object step_p99_ms -Maximum).Maximum, ($metrics | Measure-Object step_max_ms -Maximum).Maximum)
    Write-Host ("Entradas: tardias {0}, perdidas {1}; paquetes invalidos {2}, descartados {3}" -f
        ($metrics | Measure-Object late_inputs -Sum).Sum, ($metrics | Measure-Object missed_inputs -Sum).Sum,
        $metrics[-1].invalid_packets, $metrics[-1].dropped_packets)
}
# Prediccion (P2): totales de todos los clientes.
$predicted = @($reports | Where-Object { $_.predict } | ForEach-Object { $_.predict })
if ($predicted.Count -gt 0) {
    $minutes = ($predicted | Measure-Object minutes -Sum).Sum
    function Get-Weighted {
        param([string]$Name)
        $count = 0; $total = 0.0
        foreach ($item in $predicted) { $count += $item.$Name.count; $total += $item.$Name.mean * $item.$Name.count }
        $p99 = ($predicted | ForEach-Object { $_.$Name.p99 } | Measure-Object -Maximum).Maximum
        $max = ($predicted | ForEach-Object { $_.$Name.max } | Measure-Object -Maximum).Maximum
        return "n {0}, medio {1:N4}, peor p99 {2:N3}, maximo {3:N3}" -f $count, ($total / [Math]::Max(1, $count)), $p99, $max
    }
    function Get-PerMinute {
        param([string]$Name)
        return ($predicted | Measure-Object $Name -Sum).Sum / [Math]::Max($minutes, 0.001)
    }
    Write-Host ("Prediccion, {0:N1} min-vehiculo (por minuto y vehiculo):" -f $minutes)
    Write-Host "  error propio sin contacto (u): $(Get-Weighted 'own_error')"
    Write-Host "  error propio con contacto (u): $(Get-Weighted 'own_error_contact')"
    Write-Host "  error de rivales al llegar (u): $(Get-Weighted 'rival_error')"
    Write-Host "  ajuste de obstaculos sueltos (u): $(Get-Weighted 'movable_error')"
    Write-Host ("  repeticiones {0:N1} (con contacto {1:N1}); visibles > 0,3 u {2:N2} (con contacto {3:N2})" -f
        (Get-PerMinute "corrections"), (Get-PerMinute "corrections_contact"), (Get-PerMinute "visible"), (Get-PerMinute "visible_contact"))
    $apart = ($predicted | ForEach-Object { $_.own_error.count } | Measure-Object -Sum).Sum
    $near = ($predicted | ForEach-Object { $_.own_error_contact.count } | Measure-Object -Sum).Sum
    Write-Host ("  tiempo sin rival cercano: {0:N0} %" -f (100 * $apart / [Math]::Max(1, $apart + $near)))
    # Cada cliente observa a todos los vehiculos: los saltos se reparten entre ellos.
    $snaps = ($predicted | Measure-Object own_snaps -Sum).Sum + ($predicted | Measure-Object rival_snaps -Sum).Sum
    Write-Host ("  saltos > 15 u por minuto y vehiculo: {0:N2} (propio {1:N2}, rivales {2:N2} cada uno)" -f
        ($snaps / [Math]::Max($minutes, 0.001) / $Participants), (Get-PerMinute "own_snaps"), ((Get-PerMinute "rival_snaps") / ($Participants - 1)))
    Write-Host ("  saltos por reaparicion {0}, por resincronizar {1} (totales); resimulaciones de rivales por minuto {2:N0}" -f
        ($predicted | Measure-Object respawn_snaps -Sum).Sum, ($predicted | Measure-Object resync_snaps -Sum).Sum, (Get-PerMinute "rival_resimulations"))
    Write-Host "  prediccion por fotograma (ms): $(Get-Weighted 'update_ms')"
}

$counts = $log | Where-Object { $_.event -in "bot_takeover", "control_recovered", "reconnected", "reservation_expired", "kicked" } |
    Group-Object event | ForEach-Object { "$($_.Name)=$($_.Count)" }
Write-Host "Servidor: $($counts -join ', ')"
$cpu = "sin datos"
if ($cpuStart -and $cpuEnd[0] - $cpuStart[0] -gt 1) {
    $cpu = "{0:N1} % de un nucleo" -f (100 * ($cpuEnd[1] - $cpuStart[1]) / ($cpuEnd[0] - $cpuStart[0]))
}
Write-Host ("Proceso servidor: memoria maxima {0:N0} MB, CPU {1}" -f ($peakMemory / 1MB), $cpu)

if ($failures.Count -gt 0) {
    $failures | ForEach-Object { Write-Host "FALLO: $_" }
    Write-Host "Registros en $work"
    exit 1
}
Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
Write-Host "OK"
exit 0
