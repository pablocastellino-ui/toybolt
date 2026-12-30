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
| Trazado de los otros dos recorridos | `kitchen_layouts.gd`; hornear con `tools/bake_track.ps1 -Track kitchen_2` (o `kitchen_3`) |
| Luz y horneado | `add_lights()` en `kitchen_track.gd`, `client/tools/bake_track.gd` |
| Tonos, resplandor, niebla, sombras, agua y cáusticas | `client/presentation/render_pipeline_fixer.gd` |
| Reflejo del agua | `planar_reflection.gd` y `.gdshader`; cáusticas en `caustics.gdshader` |
| Luz que varía, detección de saltos y recorrido | `client/presentation/kitchen_ambience.gd` |

## Decisiones

| Tema | En Toybolt |
|---|---|
| Protecciones laterales | Ninguna, ni sólida ni decorativa. El recorrido lo marca solo la guía virtual (RF-85), también sobre rampas y recepciones |
| Salirse de la pista | Permitido, sin acortar camino (RF-91) |
| Pista de plástico completa | Plástico solo en rampas y recepciones. El resto es guía virtual sobre el mueble |
| Colisión | Se arma por código: el servidor no lleva arte. `test_jump_models_match_their_collision` comprueba que el modelo coincida. En todas las pistas, piso, paredes y muebles son cajas y cilindros, y rampas y saltos son prismas convexos macizos. Un macizo tiene interior: si un choque mete a un vehículo, `SimWorld` usa la normal del cuerpo para sacarlo, y una prueba lo comprueba en cada salto. La calzada de los puentes y las pendientes sigue siendo de triángulos. `test_track_collisions.gd` comprueba formas, alturas e impactos pesados en las 36 pistas, y la escala de la Cocina. Los sufijos `-col` y `-convcol` de Blender no se usan: crearían cuerpos solo en el cliente |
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
| `repasador` | 28 | 52 |
| `fuente` | 39 | 73 |
| `tabla` | 34 | 64 |

### Reglas de la rampa

- **Un solo arco, sin quiebre.** La cara de rodar es un arco tangente al suelo. No hay tramo recto ni bisel en el pie.
- **Radio de 135 unidades.** Bajarlo hace que el auto golpee con el cuerpo.
- **Tramos de 2 unidades** (`TrackBuilder.SEGMENT`).
- **Recepción espejada,** desde la altura del labio hasta quedar tangente al mueble.
- **Altura máxima de 4 unidades** donde pasan aviones.
- **80 unidades rectas antes y después,** sin obstáculos sueltos (`LOOSE_ZONES`).
- **Escalón del labio al objeto de más de 0,6 unidades** (`height` menos `bottom`). Con menos, el auto se pega al objeto y choca con la recepción.
- **Ningún punto de control sobre el salto.**

En 5 de 329 pasadas simuladas el auto se frenaba cerca del labio. Se corrigió en `SimWorld.sweep_sphere`; lo cubre `test_grazing_a_curved_ramp_never_stops_the_car`.

---

## 2. Blender: modelos y desgaste

```powershell
blender --background --factory-startup --python art/kitchen/build_jumps.py -- --render C:/temp/kit.png
```

Escribe `jumps.glb` y, con `--render`, una vista de control. No hornea texturas: cada material lleva el nombre de una familia de `bake_track.gd` (`plastic`, `wood`, `steel`, `cloth`, `ceramic`, `painted`, `water`), que pone las texturas. La fuente se exporta en tres mallas con el mismo origen: `jump_fuente` (rampas), `WaterBasin_fuente` (recipiente) y `ReflectionPlane_fuente` (lámina de agua plana, normales hacia +Y en Godot). El color va por vértice y las UV están en unidades.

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
| Sol por la ventana, 4.500 K | `DirectionalLight3D` (-48°, 62°) | `(1.0, 0.89, 0.77)` | 1,6; `Indirect Energy` 0,6 | `Dynamic` |
| Relleno de cielo | `DirectionalLight3D` (-30°, -120°) | `(0.8, 0.86, 1.0)` | 0,15 | `Static` |
| Bajo cada alacena, 2.700 K (2) | `SpotLight3D`, `Range` 45, `Angle` 70° | `(1.0, 0.66, 0.34)` | 7 | `Static` |
| Lámpara de mesa, 3.000 K | `OmniLight3D`, `Range` 90 | `(1.0, 0.71, 0.42)` | 2 | `Static` |

- Las lámparas cálidas solo se hornean: no cuestan nada por fotograma y los autos las reciben por las sondas. De día se notan bajo las alacenas y en la pantalla de la lámpara; más energía sobre la mesa lava la madera.
- **Sol fuerte y relleno bajo.** El ambiente del horneado va en 1,5 (antes 2,2): con más relleno, las sombras bajo los autos y los objetos desaparecen. Bajo la mesa, el rebote horneado va en 1,8 para que la calzada no quede negra.
- **Sondas de reflejo:** `kitchen_probes.gd` reparte 19 cajas por piso, mesa y mesada, y una prueba comprueba que cubran los tres recorridos. Se dibujan una sola vez y solo capturan la capa 19 (la escena horneada), sin autos, cápsulas ni guía. Fuera de ellas los autos reflejan un cielo genérico y la pintura se ve lavada.
- **Techo:** `kitchen_ceiling.gd` agrega cielorraso, molduras y plafón. Es solo visual: no choca, no da sombra y no se hornea, porque el relleno del horneado entra desde arriba. Su claridad está pintada por vértice, y el plafón brilla pero no ilumina.
- **Guía:** en la Cocina lleva 1,4 veces la opacidad normal (`GUIDE_CONTRAST`), porque la madera y la piedra claras la lavan (RF-85).
- **`LightmapGI`, no `SDFGI` ni `VoxelGI`.** El escenario no se mueve y el horneado da rebote de calidad. `SDFGI` filtra luz por láminas finas y `VoxelGI` cubriría 680 unidades con vóxeles demasiado grandes. Probado el 29/12/2026: con `SDFGI` encendido la imagen no cambia a simple vista (las mallas con mapa de luz no lo usan) y cuesta unos 1,2 ms más de GPU.
- `Tonemap Mode` es `ACES`, con `Exposure` 0,85 y `White` 6. No se hornea: lo asigna `render_pipeline_fixer.gd`.
- **Cámara de carrera macro** (`diecast_macro_camera.gd`), en todas las pistas con escena propia. La pista de prueba usa `chase_camera.gd`:
  - Campo de 38° en reposo a 45° a alta velocidad. Se aleja 1,65 veces y sube 1,2 para ver la misma pista.
  - Nítido desde 4,7 unidades antes del vehículo hasta 110 más allá: más de un segundo de carrera con turbo (RF-81). El foco lo sigue en cada cuadro.
  - Más lejos, el desenfoque es leve (`dof_blur_amount` 0,06) y crece a lo largo de 300 unidades. Con 8 unidades nítidas y 0,12 no se veía bien a lo lejos: no volver a acercarlo. Los números de los rivales escriben profundidad y se enfocan con su auto.
  - En Baja no hay desenfoque.
- En carrera no hay corte lateral: quita el control.

`kitchen_ambience.gd` solo existe en el cliente y no toca la simulación. La pista lo crea junto con la escena horneada y la vista de carrera lo encuentra por el grupo `track_ambience`.

| Función | Cómo |
|---|---|
| Luz | El sol varía ±4 % con ruido lento. La luz indirecta horneada no acompaña: no subirlo |
| Saltos | Un `Area3D` por labio detecta el sensor de cada auto y emite `jump_started` y `jump_finished(vehicle, air_time, distance)`. Al caer se levanta polvo |
| Cámara de salto | `jump_camera`, apagada en carrera |
| Recorrido | `start_tour()` recorre el trazado; `ui_accept` pausa y `ui_cancel` sale. Para verlo: `tools/visual_bench.tscn -- --tour --no-hud --seconds=60` |

El tiempo en el aire es para efectos y cámara. Si algún día da puntos o turbo, debe salir de `VehicleState.air_ticks` en el servidor.

### Ajustes de `render_pipeline_fixer.gd`

`kitchen_track.gd` lo crea al mostrar la escena horneada y llama a `apply(root)`. No existe en el servidor.

| Ajuste | Valor |
|---|---|
| Sombras del sol | 4 divisiones con `blend_splits`, distancia 220, `shadow_bias` 0,03, `shadow_normal_bias` 1,5, `light_angular_distance` 0,5, `shadow_blur` 1. La Cocina usa 1,5 y 1,5 (`RENDER_OVERRIDES`) para una penumbra de ventana más ancha; las otras pistas llevan sus valores en `render` ([flujo-escenarios.md](flujo-escenarios.md)) |
| Rebote de luz en pantalla (SSIL) | Solo en calidad Alta y si la pista lo pide con `ssil`: radio 4, intensidad 0,6 |
| Resplandor | Umbral 1,2, intensidad 0,25, mezcla `Screen` |
| Niebla volumétrica | Densidad 0,0008, anisotropía 0,5, largo 260, solo en Alta |
| Fondo | `BG_SKY` con el cielo del ambiente y `volumetric_fog_sky_affect` 0: con niebla, Godot 4.7.2 oscurece un fondo `BG_COLOR` |
| Oclusión en la luz directa | `ao_light_affect` 0,2 |

### Agua, reflejo y cáusticas

El fixer reconoce las mallas por el comienzo del nombre:

| Nombre | Qué recibe |
|---|---|
| `ReflectionPlane…` | Material de agua y un hijo `PlanarReflection` |
| `WaterBasin…` | Cáusticas como `material_overlay`. Toma la altura del agua del `ReflectionPlane` con el mismo final de nombre |

- **Cámara espejo:** copia la cámara activa en cada fotograma. Godot no tiene plano cercano oblicuo, así que se corta a la profundidad de la esquina más cercana del agua. Lo que queda debajo del agua va en la capa 18, que la cámara espejo no dibuja; `bake_track.gd` la asigna.
- **Resolución:** `resolution_scale`, de 0,5 a 1, sobre la de la vista principal. Se ajusta sola al cambiar la ventana. La calidad gráfica la fija al cargar y al cambiar de nivel.
- **Actualización:** `UPDATE_ALWAYS` mientras el agua está en pantalla y `UPDATE_DISABLED` fuera de ella.
- **Costo:** es un segundo dibujo de la escena. Con el agua a la vista en Alta, el fotograma mide 10,4 ms a 1080p en el equipo recomendado (en Media, 5,9 ms). Conviene una sola superficie reflectante a la vista.

**Agregar otra superficie:** exportar una lámina horizontal `ReflectionPlane_nombre` y, si tiene fondo, `WaterBasin_nombre`; y hornear. Si `nombre` es el `model` de un salto, `bake_track.gd` las encuentra solo; para otro objeto hay que agregarlas allí con `_add_water()` y `_add_basin()`.

La validación en pantalla está en [checklist-visual.md](checklist-visual.md).

---

## 4. Agregar un salto

1. Sumar la rampa a `RAMPS`, con `gap`, `bottom` (alto del objeto), `rise` (largo de la nariz) y `model`.
2. Revisar que `CHECKPOINTS` y `LOOSE_ZONES` no caigan sobre el salto ni en las 80 unidades siguientes.
3. Repetir las medidas en `JUMPS` de `build_jumps.py`, agregar el objeto que se salta y generar el `.glb`.
4. Correr `tools/check.ps1` y `tools/simulate.ps1 -Races 40`: 0 vehículos sin terminar y 0 atascos.
5. Hornear con `tools/bake_track.ps1` y mirar el salto en pantalla.
