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

En la preparación se eligen categoría (auto, avión o nave), vehículo, bots (1 a 7) y color, y se corre con "Un jugador" o se entra a un servidor con "En línea". Los menús se recorren con flechas o cruceta y se confirman con Enter o A. Al terminar se puede repetir o cambiar de vehículo.

| Argumento | Efecto |
|---|---|
| `--category=ground`, `air` o `space` | Categoría preseleccionada |
| `--autopilot` | El vehículo del jugador conduce solo |
| `--track=kitchen` o `test_track` | Pista (por defecto, `kitchen`) |
| `--connect=host:puerto` | Entra directo a un servidor, sin pasar por los menús |
| `--ready` | Con `--connect`, se marca listo solo (la primera vez) |
| `--store=fake` o `fake2` | Activa una de las dos tiendas de prueba (ver "Tiendas de prueba"). Admite `--store-user=ana`, `beto` o `carla`, `--api-url` y `--store-url` |
| `--drive-test` | Prueba de manejo: un vehículo en la pista de prueba, sin carrera. Admite `--category` y `--autopilot` |

| Acción | Teclado | Mando (Xbox) |
|---|---|---|
| Acelerar / frenar | W / S | RT / LT |
| Girar | A / D | Stick izquierdo |
| Subir / bajar (avión) | Flecha arriba / abajo | Stick derecho |
| Derrapar (auto); soltar da turbo. Esquivar (nave), junto con girar | Espacio | A |
| Usar powerup | E | X |
| Tirar hacia atrás (misil y banda) | Q + E | LB + X |
| Mirar atrás | C | RB |
| Reaparecer | R (mantener) | Y (mantener) |
| Pausa | Escape | Start |
| Cambiar entre auto, avión y nave (solo prueba de manejo) | Tab | — |

Los valores de manejo están en `client/content/vehicles/tuning/`; las pistas, en `client/content/tracks/`.

## Probar

```powershell
tools/check.ps1 -Godot "ruta/al/ejecutable_console.exe"
```

Importa el proyecto, corre las pruebas, simula cinco carreras (sin entradas, con piloto automático para autos, aviones y naves, y entre bots) y corre dos carreras cortas en red: una directa y otra con pases y DTLS. La ruta también puede definirse en la variable `GODOT`.

## Tiendas de prueba y grupos

Cuentas, compras, amigos, grupos y emparejamiento sin Steam ni Epic y sin cobrar dinero. Requiere .NET 11, Docker y el proyecto importado. En una terminal, el backend (Ctrl+C lo detiene; los datos se descartan):

```powershell
tools/dev_backend.ps1
```

En otra, el juego:

```powershell
godot --path client -- --store=fake --store-user=ana
```

Y en una tercera, un jugador de la otra tienda:

```powershell
godot --path client -- --store=fake2 --store-user=beto
```

Con "Grupo", ana crea uno y beto entra con el código de 6 caracteres. Cuando ambos están listos, el líder empieza una privada o busca una pública; a los 45 segundos los lugares libres se completan con bots (`-BotFillSeconds` lo cambia). El backend abre un servidor por carrera, y al terminar el grupo sigue unido. Desde "Amigos e invitar" se agregan amigos del juego con su código y se invita también a los de la misma tienda.

```powershell
dotnet test backend/Toybolt.slnx
tools/store_test.ps1
tools/social_test.ps1
```

El primero prueba el backend; el segundo, las compras del cliente contra el backend; el tercero, dos tiendas en el mismo grupo y carrera, con reconexión, búsqueda pública y amigos. Los contratos están en `backend/README.md` y `backend/SOCIAL.md`.

## Regenerar el arte y la luz

Los modelos y texturas se generan con Blender 5.3 (`blender` en el PATH o su ruta completa):

```powershell
blender --background --factory-startup --python art/vehicles/build_hatch.py
blender --background --factory-startup --python art/vehicles/build_plane.py
blender --background --factory-startup --python art/kitchen/build_props.py
blender --background --factory-startup --python art/powerups/build_powerups.py
blender --background --factory-startup --python art/effects/build_flipbooks.py
blender --background --factory-startup --python art/kitchen/build_textures.py
```

Tras cambiar la geometría, los materiales o la luz de la Cocina hay que hornear de nuevo (cerca de un minuto; abre el editor de Godot con ventana y necesita GPU):

```powershell
tools/bake_track.ps1
```

El flujo completo, con medidas y materiales, está en `docs/flujo-autos.md`, `docs/flujo-aviones.md` y `docs/flujo-naves.md`. Para inspeccionar los vehículos en una vitrina (`Tab` cambia entre auto, avión y nave; `V`, de vehículo; `K` recorre las etapas de daño):

```powershell
godot --path client res://presentation/vehicle_showcase.tscn
```

## Medir el dibujo

Corre una carrera fija a 1080p e imprime una línea JSON con tiempos de GPU y CPU, llamadas de dibujo y memoria. `--shots` guarda capturas en esos pasos de la simulación; `--no-hud` oculta la interfaz.

```powershell
godot --path client res://tools/visual_bench.tscn -- --quality=high --seconds=14 --shots=100,330 --out=C:/temp/capturas
```

`--quality` admite `low`, `medium` y `high`; `--category`, `ground` y `air`.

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

## Jugar en línea

Hace falta un servidor de carrera en marcha (ver más abajo). En "En línea" se indican dirección y puerto (por defecto `127.0.0.1` y 24565), vehículo y color; la pista y la categoría las define el servidor. En la sala, cada jugador pulsa "Listo" y los lugares libres los ocupan bots, marcados como `BOT`. Con la carrera en marcha, Escape o Start abre el menú sin detenerla. Si se corta la conexión, un bot toma el vehículo y el juego reintenta durante 60 segundos.

```powershell
godot --path client -- --connect=127.0.0.1:24565 --ready --autopilot
```

## Servidor de carrera en red

Carrera en línea por dirección y puerto, sin cuentas ni cifrado: usar solo en una red de confianza. Las carreras de los grupos las abre el GameHost, con cifrado y un pase por jugador (`--match`). El servidor decide todo; los clientes solo envían entradas. Requiere el proyecto importado.

```powershell
godot --headless --no-header --path client res://server/net_server_main.tscn -- --port=24565 --participants=8 --laps=3
```

| Argumento | Efecto |
|---|---|
| `--port=N` | Puerto UDP (24565) |
| `--bind=DIRECCIÓN` | `127.0.0.1` por defecto; `*` lo abre a la red local |
| `--track`, `--category` | Pista (`kitchen`) y categoría de todos los vehículos (`ground`) |
| `--participants=2..8` | Participantes; los lugares libres los ocupan bots |
| `--laps=N` | Vueltas (1 a 20) |
| `--min-players=N` | Jugadores necesarios para empezar (1); todos los conectados deben estar listos |
| `--once` | Termina al acabar una carrera |
| `--seed=N` | Semilla fija; no se envía a los clientes |

Escribe un registro JSON por línea, con métricas cada 10 segundos (duración del paso y pasos por encima de 16,6 ms, conexiones, bytes por segundo, entradas tardías y perdidas). A los 3 segundos sin paquetes un bot toma el vehículo; el lugar se reserva 60 segundos.

Un cliente sin pantalla, con predicción, que conduce solo (`--contact=1` se pega a los demás para forzar choques):

```powershell
godot --headless --no-header --path client --script res://tools/net_bot_client.gd -- --port=24565
```

## Versión de Windows para probar

Requiere las plantillas de exportación de Godot 4.7.2.

```powershell
tools/build_windows.ps1
```

Exporta con el preset "Windows" y deja `builds/windows/Toybolt-windows.zip`, fuera de git: el juego, `LEEME.txt` con los controles, `LICENCIAS.txt` (Godot y sus componentes) y `medir.cmd`, que mide las tres calidades en el equipo de quien prueba y escribe `medicion.txt`. El ejecutable no está firmado, así que Windows muestra un aviso al abrirlo.

El juego exportado admite los argumentos de la sección "Jugar" y no puede abrir otra escena; para medir se usa `--bench`, seguido de los argumentos de `visual_bench.gd`:

```powershell
builds/windows/Toybolt/Toybolt.exe -- --bench --quality=low --seconds=14
```

## Servidor Linux en contenedor

Requiere las plantillas de exportación de Godot 4.7.2 y Docker.

```powershell
tools/build_server.ps1
docker run --rm -p 127.0.0.1:24565:24565/udp toybolt-server
```

El script exporta con el preset "Linux Server" (`client/export_presets.cfg`) a `builds/server/`, fuera de git, y construye la imagen de `deploy/game-server/Dockerfile`: Debian mínimo y usuario sin privilegios. Los argumentos tras el nombre de la imagen son los del servidor y reemplazan a `--bind=*`, así que hay que repetirlo:

```powershell
docker run --rm -p 127.0.0.1:24565:24565/udp toybolt-server --bind=* --category=air --laps=1
```

El ejemplo publica el puerto solo en este equipo. Quitar `127.0.0.1:` lo abre a la red: este modo no tiene cuentas ni cifrado.

## Probar la red

```powershell
tools/net_test.ps1 -Clients 8 -DelayMs 60 -JitterMs 10 -Loss 2 -CutAt 30 -CutSeconds 10
```

Levanta un servidor, un intermediario UDP (`client/tools/net_proxy.gd`) que retrasa y pierde datagramas, y los clientes. Resume llegada, latencia, margen de las entradas, ancho de banda, duración del paso, memoria y CPU del servidor. Retraso y variación son por sentido; el corte es total. Admite además `-Participants`, `-Laps`, `-Track`, `-Category`, `-Godot`, `-Match` (partida con pases y DTLS), `-Contact` (clientes pegados, para forzar choques) e `-Image toybolt-server` (servidor en contenedor; CPU y memoria se miden en su cgroup). También resume la predicción: error del vehículo propio y de los rivales, correcciones y saltos por minuto, y coste por fotograma. El código de salida es 1 si algún cliente no llega con su vehículo o si falla un proceso. Usa puertos libres y cierra solo los procesos que inicia.
