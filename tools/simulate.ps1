# Corre carreras completas de bots en paralelo y resume los resultados.
# Uso: tools/simulate.ps1 [-Races 30] [-Jobs 4] [-Track kitchen] [-Category ground|air|space]
#      [-SeedStart 1] [-Participants 16] [-Battle] [-Godot <ruta>]
# Con -Battle corre batallas en la arena del ambiente de -Track.
# Codigo 1 si algun vehiculo no termina (o queda trabado en batalla) o si falla un proceso.
param(
    [ValidateRange(1, 100000)][int]$Races = 30,
    [ValidateRange(1, 64)][int]$Jobs = 4,
    [string]$Track = "kitchen",
    [ValidateSet("ground", "air", "space")][string]$Category = "ground",
    [int]$SeedStart = 1,
    [ValidateRange(1, 16)][int]$Participants = 16,
    [switch]$Battle,
    [string]$Godot = $env:GODOT
)

if (-not $Godot) {
    $Godot = "E:/Godot 4.7/Godot_v4.7.2-stable_win64_console.exe"
}
if (-not (Test-Path -LiteralPath $Godot)) {
    Write-Host "FALLO: no existe '$Godot'."
    exit 1
}
$project = Join-Path (Split-Path -Parent $PSScriptRoot) "client"
$Jobs = [Math]::Min($Jobs, $Races)
$work = Join-Path ([IO.Path]::GetTempPath()) ("toybolt-sim-" + [Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $work | Out-Null

$processes = @()
$results = @()
$failed = $false
try {
    for ($job = 0; $job -lt $Jobs; $job++) {
        $count = [Math]::Floor($Races / $Jobs)
        if ($job -lt ($Races % $Jobs)) { $count++ }
        $arguments = "--headless --no-header --path `"$project`" --script res://tools/simulate_races.gd -- " +
            "`"--out=$work/$job.jsonl`" --races=$count --seed-start=$($SeedStart + $job) " +
            "--seed-step=$Jobs --track=$Track --category=$Category --participants=$Participants " +
            "--mode=$(if ($Battle) { 'battle' } else { 'race' })"
        $process = Start-Process -FilePath $Godot -ArgumentList $arguments -PassThru -NoNewWindow `
            -RedirectStandardOutput "$work/$job.out" -RedirectStandardError "$work/$job.err"
        # Sin pedir el identificador, PowerShell 5.1 no conserva el codigo de salida.
        $null = $process.Handle
        $processes += $process
    }
    foreach ($process in $processes) { $process.WaitForExit() }

    for ($job = 0; $job -lt $Jobs; $job++) {
        $errors = @(Get-Content "$work/$job.err", "$work/$job.out" -ErrorAction SilentlyContinue |
            Where-Object { $_ -match "^\s*(SCRIPT |USER )?(ERROR|WARNING):" })
        if ($processes[$job].ExitCode -ne 0 -or $errors.Count -gt 0) {
            $failed = $true
            Write-Host "FALLO: proceso $job (codigo $($processes[$job].ExitCode))."
            Get-Content "$work/$job.err" -ErrorAction SilentlyContinue | Select-Object -First 20
        }
        if (Test-Path "$work/$job.jsonl") {
            $results += Get-Content "$work/$job.jsonl" | ForEach-Object { $_ | ConvertFrom-Json }
        }
    }
}
finally {
    # Solo los procesos iniciados por este script.
    foreach ($process in $processes) {
        if (-not $process.HasExited) { Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue }
    }
    Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}

function Format-Range {
    param($Values)
    if (@($Values).Count -eq 0) { return "sin datos" }
    $m = $Values | Measure-Object -Minimum -Maximum -Average
    return "min {0:N1} s, medio {1:N1} s, max {2:N1} s" -f ($m.Minimum / 60), ($m.Average / 60), ($m.Maximum / 60)
}

if ($Battle) {
    $minutes = @($results | ForEach-Object { $_.ticks / 3600 })
    Write-Host "Batalla en $Track, categoria $Category, $Participants participantes, semillas desde $SeedStart"
    Write-Host "Batallas terminadas: $($results.Count) de $Races"
    if ($results.Count -gt 0) {
        $m = $minutes | Measure-Object -Minimum -Maximum -Average
        Write-Host ("Duracion (min): min {0:N2}, media {1:N2}, max {2:N2}" -f $m.Minimum, $m.Average, $m.Maximum)
        $sorted = @($minutes | Sort-Object)
        Write-Host ("Mediana: {0:N2}; menos de 1,5: {1}; de 1,5 a 3,99: {2}; llegan a 4: {3}" -f $sorted[[int][Math]::Floor($sorted.Count / 2)],
            @($sorted | Where-Object { $_ -lt 1.5 }).Count, @($sorted | Where-Object { $_ -ge 1.5 -and $_ -lt 4 }).Count,
            @($sorted | Where-Object { $_ -ge 4 }).Count)
        Write-Host "Terminan con un solo vehiculo en pie: $(@($results | Where-Object { $_.alive -le 1 }).Count)"
        Write-Host ("En pie al final (media): {0:N1}" -f ($results | Measure-Object -Property alive -Average).Average)
        foreach ($field in "wrecks", "used") {
            $total = @{}
            foreach ($result in $results) {
                foreach ($entry in $result.$field.PSObject.Properties) { $total[$entry.Name] = $entry.Value + $total[$entry.Name] }
            }
            $label = if ($field -eq "wrecks") { "Desarmes por causa" } else { "Usos por arma" }
            Write-Host "${label}: $(($total.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ', ')"
        }
        $stuck = @($results | ForEach-Object { $seed = $_.seed; $_.stuck | ForEach-Object { "semilla ${seed}: $_" } })
        Write-Host "Trabados (10 s sin alejarse 10 u): $($stuck.Count)"
        $stuck | ForEach-Object { Write-Host "  $_" }
        $cost = $results | ForEach-Object { $_.usec_per_tick } | Measure-Object -Average -Maximum
        Write-Host ("Costo por paso: medio {0:N0} us, peor batalla {1:N0} us" -f $cost.Average, $cost.Maximum)
    }
    if ($failed -or $results.Count -ne $Races) { exit 1 }
    exit 0
}

$unfinished = @()
$first = @()
$last = @()
$byArchetype = @{}
$byGrid = @{}
$places = @{}
$totals = @{ respawns = @{}; used = @{}; hits = @{}; absorbed = @{} }
$complete = 0
foreach ($race in $results) {
    $missing = @($race.classification | Where-Object { $_.finish_tick -lt 0 })
    foreach ($row in $missing) {
        $unfinished += "semilla $($race.seed), id $($row.id), puesto $($row.position), controles $($row.checkpoints)"
    }
    $times = @($race.classification | Where-Object { $_.finish_tick -ge 0 } | ForEach-Object { $_.finish_tick })
    if ($times.Count -gt 0) { $first += ($times | Measure-Object -Minimum).Minimum }
    if ($missing.Count -eq 0) {
        $complete++
        $last += ($times | Measure-Object -Maximum).Maximum
    }
    foreach ($row in $race.classification) { $places[$row.archetype] = @($places[$row.archetype]) + $row.position }
    $winner = $race.classification[0]
    $byArchetype[$winner.archetype] = 1 + $byArchetype[$winner.archetype]
    $byGrid[[int]$winner.id + 1] = 1 + $byGrid[[int]$winner.id + 1]
    foreach ($key in @($totals.Keys)) {
        foreach ($entry in $race.$key.PSObject.Properties) {
            $totals[$key][$entry.Name] = $entry.Value + $totals[$key][$entry.Name]
        }
    }
}

Write-Host "Pista $Track, categoria $Category, semillas desde $SeedStart"
Write-Host "Carreras completas: $complete de $Races"
Write-Host "Vehiculos sin terminar: $($unfinished.Count)"
$unfinished | ForEach-Object { Write-Host "  $_" }
Write-Host "Reapariciones: $(($totals.respawns.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ', ')"
Write-Host "Tiempo del primero: $(Format-Range $first)"
Write-Host "Tiempo del ultimo: $(Format-Range $last)"
Write-Host "Victorias por arquetipo: $(($byArchetype.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ', ')"
Write-Host "Puesto medio por arquetipo: $(($places.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)={0:N2}" -f ($_.Value | Where-Object { $_ } | Measure-Object -Average).Average }) -join ", ")"
Write-Host "Victorias por puesto de salida: $(($byGrid.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ', ')"
foreach ($name in @($totals.used.Keys | Sort-Object)) {
    Write-Host "Powerup ${name}: usos=$($totals.used[$name]), impactos=$([int]$totals.hits[$name]), absorbidos=$([int]$totals.absorbed[$name])"
}
if ($results.Count -gt 0) {
    $cost = $results | ForEach-Object { $_.usec_per_tick } | Measure-Object -Average -Maximum
    Write-Host ("Costo por paso: medio {0:N0} us, peor carrera {1:N0} us" -f $cost.Average, $cost.Maximum)
}

if ($failed -or $results.Count -ne $Races -or $unfinished.Count -gt 0) { exit 1 }
exit 0
