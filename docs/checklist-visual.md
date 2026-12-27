# Toybolt: validación visual en PC

Qué revisar en pantalla para cada una de las 12 correcciones visuales, y cómo repetirlas. Complementa a la [dirección visual](direccion-visual.md), que define el aspecto, y a [flujo-pistas.md](flujo-pistas.md) y [flujo-autos.md](flujo-autos.md), que explican cómo se hace.

**Estado (27/12/2026):** revisado con capturas fijas en una RTX 3060, a 1080p. Lo que depende del movimiento (titileo, bordes que saltan) y el equipo mínimo siguen pendientes.

---

## 1. Cómo mirar

Carrera con piloto automático en la pantalla. `--quality` admite `low`, `medium` y `high`; `--category=air` muestra los aviones:

```powershell
godot --path client res://tools/visual_bench.tscn -- --quality=high --seconds=60
```

Cámara fija frente a la fuente con agua (reflejo, cáusticas y niebla):

```powershell
godot --path client res://tools/visual_bench.tscn -- --no-hud --seconds=30 --view=-63.8,34,238,-61.8,31,223
```

Vitrina, para mirar cada vehículo de cerca (`V` cambia de modelo y `Tab` de categoría; `--integrity=N` muestra el daño):

```powershell
godot --path client res://presentation/vehicle_showcase.tscn
```

La vitrina usa AgX y su propia luz. Sirve para las correcciones 1 a 4, 6 y 9; las demás se miran en carrera. Para guardar una captura, agregar `--shots=TICK --out=CARPETA` al banco. Al terminar, el banco imprime tiempos y memoria.

---

## 2. Las 12 correcciones

| # | Corrección | Dónde mirar | Está bien si | Está mal si | Estado |
|---:|---|---|---|---|---|
| 1 | Ruido y desgaste | Vitrina, cámara al mínimo; después en carrera | El grano se nota solo de cerca y el color sigue siendo el del participante | Hay cortes en las uniones UV, el grano titila al alejarse o las motas cubren más del 10 % | Capturas bien. Falta mirar el titileo en movimiento |
| 2 | Mapas de normales | Vitrina con luz Velador, girando | Uniones y tornillos se hunden desde cualquier lado y el reflejo cruza las uniones sin quebrarse | El relieve se invierte al girar (Y al revés) o hay una línea de luz en una unión UV | Mapas y tangentes comprobados por script. Falta la revisión girando |
| 3 | Rugosidad | Vitrina: laca, goma, cromo y plástico juntos | Cada material se distingue por el brillo, sin mirar el color | La goma brilla o la pintura parece mate | Bien |
| 4 | Oclusión ambiental | Pasos de rueda, uniones, debajo del auto | Oscurece huecos sin ensuciar superficies abiertas | Aparecen halos o las zonas al sol quedan grises | Bien |
| 5 | Sombras suaves | Salida y borde de la mesa, siguiendo a un auto | La sombra toca las ruedas y se ablanda con la distancia; no se ven los cambios de división | Hay rayas en superficies planas, la sombra se despega del auto o una línea avanza con la cámara | Capturas bien. Falta mirar los cambios de división en movimiento |
| 6 | Dispersión bajo la superficie | Faros, luces traseras, naranja, terrón de azúcar | Se ve luz dentro del material | Una carrocería, un fuselaje o la madera parecen de cera | Luces bien. Falta mirar de cerca la naranja y el azúcar |
| 7 | Reflejo plano | Vista fija del agua; después, un salto sobre la fuente | Rampas y autos se reflejan alineados con el objeto y se deforman con las ondas | El reflejo está corrido o invertido, titila, muestra lo que hay bajo el agua o se congela | Alineación, cambio de tamaño y niveles comprobados. Falta el titileo durante un salto |
| 8 | Cáusticas | Vista fija del agua | Líneas curvas y nítidas que se mueven despacio, solo dentro de la fuente | Parecen vidrio rajado, se ven afuera de la fuente o están borrosas | Captura bien. Falta mirar el movimiento |
| 9 | Luz de borde | Auto oscuro (violeta) sobre fondo oscuro | La silueta se separa del fondo con el color de la pintura | Parece un contorno blanco dibujado | Bien |
| 10 | Niebla volumétrica | Bajo la mesa, mirando a la ventana; solo en Alta | Haces de luz tenues; rivales y curvas se leen igual que en Media | El fondo queda gris, hay bandas o la niebla deja rastros al girar | Capturas bien. Faltan los rastros al girar |
| 11 | Resplandor | Ventana, lámpara, faros, explosión | Solo brilla lo que emite luz; el rojo trasero sigue siendo rojo | Brilla la mesa o la pintura, o los faros se ven blancos | Bien |
| 12 | Tonos ACES | Mesada y mesa al sol, con la guía encima | La guía celeste se lee en toda la pista y los 8 colores se distinguen | Los blancos se lavan, las sombras se cierran o el rojo y el naranja se confunden | Guía bien. Falta comparar los 8 colores con jugadores |

**En los tres niveles de calidad** el color general y el fondo deben coincidir. Baja no tiene niebla ni reflejo plano; Media tiene reflejo a media resolución.

---

## 3. Blender: regenerar los modelos

Cada script crea la malla, revisa las UV, hornea, nombra los materiales y exporta el `.glb`. Conviene mirar la vista previa antes de abrir Godot:

```powershell
blender --background --factory-startup --python art/vehicles/build_hatch.py -- --preview C:/temp/hatch.png --blend C:/temp/hatch.blend
```

```powershell
blender --background --factory-startup --python art/kitchen/build_jumps.py -- --render C:/temp/kit.png
```

Revisar en cada `.glb`:

- [ ] Un solo mapa UV, sin superposiciones y con margen entre islas.
- [ ] Normales y tangentes exportadas; mapa de normales OpenGL (+Y).
- [ ] Materiales `Opaque`, `Glass` y, si hay luces, `Lamp`.
- [ ] Lámina de agua `ReflectionPlane_nombre` y recipiente `WaterBasin_nombre`, con el mismo origen que el resto.

Si cambia `jumps.glb`, la geometría o la luz de la pista, hornear otra vez:

```powershell
tools/bake_track.ps1
```

---

## 4. Godot 4.7: propiedades que conviene verificar

Nombres comprobados en 4.7.2. Varios pedidos y tutoriales usan otros.

| Tema | En Godot 4.7.2 |
|---|---|
| ACES | `Environment.TONE_MAPPER_ACES` sigue vigente, con `tonemap_exposure` y `tonemap_white`. AgX tiene los suyos: `tonemap_agx_white` y `tonemap_agx_contrast` |
| Resplandor | Los valores iniciales no son los de versiones 4.x anteriores: mezcla `Screen` e intensidad 0,3. Por eso el fixer asigna todos |
| Mapa de normales | En `StandardMaterial3D` es `normal_enabled` y `normal_texture`, no `normal_map` |
| Luz de borde | `rim_enabled`, `rim` y `rim_tint`; en un sombreador, `RIM` y `RIM_TINT` |
| `SubViewport` en HDR | `use_hdr_2d` |
| Plano cercano oblicuo | `Camera3D` no lo tiene: se usa `near` y una capa de dibujo excluida |
| Filtro de sombras y calidad de SSS | Son globales: `RenderingServer.directional_soft_shadow_filter_set_quality()` y `sub_surface_scattering_set_quality()` |
| Reloj del sombreador | GDScript no puede leer `TIME`: agua y cáusticas reciben `water_time` |
| Fondo con niebla volumétrica | Un fondo `BG_COLOR` se oscurece al activarla; con `BG_SKY` no ocurre |
| Materiales sin luz | `unshaded` ignora la emisión: el brillo va en el color, por encima de 1 |

---

## 5. Problema conocido

Cerca de la salida, desde una cámara fija y a ras del piso, se ven bloques grises de unos 32 píxeles en el piso y las patas de la mesa. Los causan las sondas de reflexión y ya estaban antes de estas correcciones. No aparecen en las capturas de carrera.
