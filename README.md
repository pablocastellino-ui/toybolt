# Toybolt

Juego de carreras con combate entre vehículos en miniatura. Las especificaciones están en `docs/`.

## Requisitos

- Godot 4.7.2 estable (versión estándar, sin .NET).
- Git LFS para los archivos de arte y audio.
- PowerShell 5.1 o posterior para `tools/check.ps1`.

## Abrir

En el administrador de proyectos de Godot, importar `client/project.godot`.

## Jugar

Carrera rápida contra bots en la pista Cocina (piso, mesa puesta y mesada). Desde el editor, ejecutar el proyecto (F5); o desde la terminal, tras importar:

```powershell
godot --path client
godot --path client -- --category=air
godot --path client -- --autopilot --track=test_track
godot --path client -- --drive-test
```

En la preparación se eligen categoría (auto o avión), vehículo, bots (1 a 7) y color. Los menús se recorren con flechas o cruceta y se confirman con Enter o A. Al terminar se puede repetir o cambiar de vehículo.

| Argumento | Efecto |
|---|---|
| `--category=ground` o `air` | Categoría preseleccionada |
| `--autopilot` | El vehículo del jugador conduce solo |
| `--track=kitchen` o `test_track` | Pista (por defecto, `kitchen`) |
| `--drive-test` | Prueba de manejo: un vehículo en la pista de prueba, sin carrera. Admite `--category` y `--autopilot` |

| Acción | Teclado | Mando (Xbox) |
|---|---|---|
| Acelerar / frenar | W / S | RT / LT |
| Girar | A / D | Stick izquierdo |
| Subir / bajar (avión) | Flecha arriba / abajo | Stick derecho |
| Derrapar (auto); soltar da turbo | Espacio | A |
| Usar powerup | E | X |
| Mirar atrás | C | RB |
| Reaparecer | R (mantener) | Y (mantener) |
| Pausa | Escape | Start |
| Cambiar entre auto y avión (solo prueba de manejo) | Tab | — |

Los valores de manejo están en `client/content/vehicles/tuning/`; las pistas, en `client/content/tracks/`.

## Probar

```powershell
tools/check.ps1 -Godot "ruta/al/ejecutable_console.exe"
```

Importa el proyecto, corre las pruebas y simula cuatro carreras (sin entradas, con piloto automático para autos y aviones, y entre bots). La ruta también puede definirse en la variable `GODOT`.

## Carrera headless

Requiere haber importado el proyecto (`godot --headless --path client --import`).

```powershell
godot --headless --no-header --path client res://server/server_main.tscn -- --seed=1 --participants=8 --ticks=14400 --category=ground --autopilot
```

`--category` admite `ground` o `air`; `--track`, `kitchen` (por defecto) o `test_track`; `--laps` cambia las vueltas (3 por defecto). Con `--bots` todos los participantes son bots; sin `--bots` ni `--autopilot` los vehículos avanzan sin entradas. Con `--realtime` avanza a 60 pasos por segundo. Imprime una línea JSON con clasificación, paso de llegada, reapariciones y powerups usados; el código de salida es 0 al terminar y 2 si un argumento no es válido.

## Simular muchas carreras

```powershell
tools/simulate.ps1 -Races 30 -Jobs 4 -Category ground
```

Corre carreras completas de 8 bots, con semillas consecutivas desde `-SeedStart` y sin cuenta final, repartidas en `-Jobs` procesos de Godot. Resume carreras completas, vehículos que no terminan, reapariciones, tiempos, victorias y puesto medio por arquetipo, y uso de powerups. Los arquetipos rotan entre los puestos de salida según la semilla. El código de salida es 1 si algún vehículo no termina. Admite `-Track` y `-Godot`; requiere el proyecto importado.
