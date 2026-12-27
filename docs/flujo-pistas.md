# Toybolt: flujo para saltos y rampas de Cocina

Cómo están hechos los saltos de la Cocina y cómo agregar otro. Los nombres de nodos y parámetros están en inglés, como en Blender 5.3 y Godot 4.7.

**Estado (27/12/2026):** hay tres saltos en la pista: `repasador`, `fuente` y `tabla`. Falta `mesada_mesa`, que baja de la mesada a la mesa y obliga a cambiar el trazado.

| Pieza | Archivo |
|---|---|
| Medidas y lugar de cada salto; colisión | `RAMPS` en `kitchen_road.gd`, `TrackBuilder.jump_profile()` y `add_jump()` |
| Modelos de rampas, objetos que se saltan y objetos grandes (`bpy`) | `art/kitchen/build_jumps.py` → `client/assets/kitchen/props/jumps.glb` |
| Textura del plástico: rayones, roces y polvo | `plastic()` en `art/kitchen/build_textures.py` |
| Lugar y colisión de los objetos grandes | `GIANTS` en `kitchen_props.gd` |
| Guía virtual sobre las rampas | `track_guide.gd` |
| Luz y horneado | `add_lights()` en `kitchen_track.gd`, `client/tools/bake_track.gd` |
| Luz que varía, detección de saltos y recorrido | `client/presentation/kitchen_ambience.gd` |

## Decisiones

| Tema | En Toybolt |
|---|---|
| Protecciones laterales | Ninguna, ni sólida ni decorativa. El recorrido lo marca solo la guía virtual (RF-85), también sobre rampas y recepciones |
| Salirse de la pista | Permitido, sin acortar camino (RF-91) |
| Pista de plástico completa | Plástico solo en rampas y recepciones. El resto es guía virtual sobre el mueble |
| Colisión | Se arma por código: el servidor no lleva arte. `test_jump_models_match_their_collision` comprueba que el modelo coincida |
| Quien no llega al otro lado | Cae sobre el objeto y sube por la nariz de la recepción. No se traba ni reaparece |
| Autos detectados con `body_entered` | Los autos no son cuerpos físicos (DT-05). Cada uno lleva un `Area3D` como sensor |
| Luz global en tiempo real | `LightmapGI` (DT-08) |

---

## 1. Los saltos

1 m real = 40 unidades. Se modela en unidades del juego y no se escala en Godot.

| Salto | Lugar | Rampa (largo × alto) | Hueco | Objeto que se salta (alto) |
|---|---|---:|---:|---|
| `repasador` | Piso, recta de salida | 23,5 × 2,06 | 10 (25 cm) | Repasador doblado (0,9) |
| `fuente` | Mesa, tercera pasada | 32,5 × 3,97 | 16 (40 cm) | Fuente de horno con agua (1,2) |
| `tabla` | Mesada, recta norte | 28 × 2,93 | 14 (35 cm) | Tabla de cortar (1,6) |
| `mesada_mesa` (pendiente) | De mesada a mesa | 23,5 × 2,06 | 24 (60 cm), con caída de 6 | Vacío |

La mesada tiene una sola recta donde entra un salto, así que `fuente` va en la mesa y `repasador` en el piso. `fuente` es más baja que en el primer diseño (4,60) porque los aviones pasan a 6 unidades.

Distancia del labio al apoyo, medida con la simulación del juego y el auto equilibrado:

| Salto | A 60 u/s | Con turbo (90 u/s) |
|---|---:|---:|
| `repasador` | 22 | 39 |
| `fuente` | 39 | 73 |
| `tabla` | 32 | 64 |

### Reglas de la rampa

- **Un solo arco, sin quiebre.** La cara de rodar es un arco tangente al suelo. No hay tramo recto ni bisel en el pie.
- **Radio de 135 unidades.** Bajarlo hace que el auto golpee con el cuerpo.
- **Tramos de 2 unidades** (`TrackBuilder.SEGMENT`).
- **Recepción espejada,** desde la altura del labio hasta quedar tangente al mueble.
- **Altura máxima de 4 unidades** donde pasan aviones.
- **80 unidades rectas antes y después,** sin obstáculos sueltos (`LOOSE_ZONES`).
- **Ningún punto de control sobre el salto.**

En 5 de 329 pasadas simuladas el auto se frenaba cerca del labio. Se corrigió en `SimWorld.sweep_sphere`; lo cubre `test_grazing_a_curved_ramp_never_stops_the_car`.

---

## 2. Blender: modelos y desgaste

```powershell
blender --background --factory-startup --python art/kitchen/build_jumps.py -- --render C:/temp/kit.png
```

Escribe `jumps.glb` y, con `--render`, una vista de control. No hornea texturas: cada material lleva el nombre de una familia de `bake_track.gd` (`plastic`, `wood`, `steel`, `cloth`, `ceramic`, `painted`, `water`), que pone las texturas. El color va por vértice y las UV están en unidades.

| Efecto | Dónde | Cómo |
|---|---|---|
| Goma | Últimas 17 unidades antes del labio y primeras 26 de la recepción | Color por vértice: pares de líneas al ancho entre ruedas |
| Polvo | Pie de la rampa y bordes por donde no pasan ruedas | Color por vértice |
| Rayones y roces | Toda la cara, a lo largo del avance | Textura `plastic`: color, rugosidad y normal |
| Migas | Mueble y piso, a los costados | `kitchen_dressing.gd`, nunca sobre la calzada (RF-81) |

Los objetos grandes (taza, jarra, frasco, tostadora, pava, cuchara, pote de utensilios, salero y pimentero) van a tamaño real, porque dan la escala. El ambiente es más grande que una cocina real para que entre la vuelta.

---

## 3. Godot: luz y cámara

`Light Temperature` solo funciona con `Use Physical Light Units`, que el proyecto no usa. La temperatura va en `Light Color`.

| Luz | Nodo | Color | `Energy` | `Bake Mode` |
|---|---|---|---:|---|
| Sol por la ventana, 4.500 K | `DirectionalLight3D` (-48°, 62°) | `(1.0, 0.89, 0.77)` | 0,7 | `Dynamic` |
| Relleno de cielo | `DirectionalLight3D` (-30°, -120°) | `(0.8, 0.86, 1.0)` | 0,22 | `Static` |
| Bajo cada alacena, 2.700 K (2) | `SpotLight3D`, `Range` 45, `Angle` 70° | `(1.0, 0.66, 0.34)` | 7 | `Static` |
| Lámpara de mesa, 3.000 K | `OmniLight3D`, `Range` 90 | `(1.0, 0.71, 0.42)` | 2 | `Static` |

- Las lámparas cálidas solo se hornean: no cuestan nada por fotograma y los autos las reciben por las sondas. De día se notan bajo las alacenas y en la pantalla de la lámpara; más energía sobre la mesa lava la madera.
- **`LightmapGI`, no `SDFGI` ni `VoxelGI`.** El escenario no se mueve y el horneado da rebote de calidad. `SDFGI` filtra luz por láminas finas y `VoxelGI` cubriría 680 unidades con vóxeles demasiado grandes.
- `Tonemap Mode` sigue en `Reinhard`, que conserva los colores que distinguen a los autos.
- En carrera no hay desenfoque ni corte lateral: tapan rivales y quitan el control (RF-81).

`kitchen_ambience.gd` solo existe en el cliente y no toca la simulación. La pista lo crea junto con la escena horneada y la vista de carrera lo encuentra por el grupo `track_ambience`.

| Función | Cómo |
|---|---|
| Luz | El sol varía ±4 % con ruido lento. La luz indirecta horneada no acompaña: no subirlo |
| Saltos | Un `Area3D` por labio detecta el sensor de cada auto y emite `jump_started` y `jump_finished(vehicle, air_time, distance)`. Al caer se levanta polvo |
| Cámara de salto | `jump_camera`, apagada en carrera |
| Recorrido | `start_tour()` recorre el trazado; `ui_accept` pausa y `ui_cancel` sale. Para verlo: `tools/visual_bench.tscn -- --tour --no-hud --seconds=60` |

El tiempo en el aire es para efectos y cámara. Si algún día da puntos o turbo, debe salir de `VehicleState.air_ticks` en el servidor.

---

## 4. Agregar un salto

1. Sumar la rampa a `RAMPS`, con `gap`, `bottom` (alto del objeto), `rise` (largo de la nariz) y `model`.
2. Revisar que `CHECKPOINTS` y `LOOSE_ZONES` no caigan sobre el salto ni en las 80 unidades siguientes.
3. Repetir las medidas en `JUMPS` de `build_jumps.py`, agregar el objeto que se salta y generar el `.glb`.
4. Correr `tools/check.ps1` y `tools/simulate.ps1 -Races 40`: 0 vehículos sin terminar y 0 atascos.
5. Hornear con `tools/bake_track.ps1` y mirar el salto en pantalla.
