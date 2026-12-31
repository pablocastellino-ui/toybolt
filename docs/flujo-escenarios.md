# Toybolt: cómo agregar una pista temática

Procedimiento para crear una pista con la base común. La pista de referencia es el **Patio con jardín** (`backyard`): ante una duda, copiarla. La Cocina es anterior y tiene su propio flujo (`flujo-pistas.md`); de esta guía solo comparte el módulo de la curva y el de los sueltos.

`<id>` es el identificador en minúsculas, sin espacios (`bedroom`, `school`, `farm`).

## 1. Qué hay de común

| Pieza | Archivo | Qué hace |
|---|---|---|
| Curva desde vértices | `client/content/tracks/theme/track_path.gd` | Rectas y arcos a partir de `Vector4(x, altura, z, radio)` |
| Pista por datos | `client/content/tracks/theme/themed_track.gd` | Colisiones, cápsulas, sueltos, controles, luces y ambiente, todo desde el JSON |
| Sueltos | `client/content/tracks/theme/track_movables.gd` | Reparte y apoya los obstáculos |
| Materiales | `client/presentation/theme_materials.gd` | Un material por familia |
| Sombreadores | `client/presentation/{foliage,water_surface,puddle}.gdshader` | Hojas recortadas, agua de piletas y bandejas, charcos |
| Texturas | `art/tracks/build_textures.py` → `client/assets/tracks/textures/` | Compartidas por todas las pistas |
| Kit de Blender | `art/tracks/track_kit.py` | Cajas, tubos, tornos, plantas, ladrillos, saltos, sueltos, exportación |
| Piezas de interior | `art/tracks/room_kit.py` | Incluye el kit de Blender. Ventanas, puertas, cuadros, estantes, sillas, luminarias, peluches y cajas de juguetes |
| Piezas de exterior | `art/tracks/outdoor_kit.py` | Incluye el kit de Blender. Casas, cercos, pinos, troncos, piedras, bancos, faroles y bicicleta |
| Escena visual y horneado | `client/tools/bake_theme.gd`, `tools/bake_track.ps1 -Track <id>` | Genera `<id>_baked.tscn` y su mapa de luz |
| Validación del trazado | `client/tools/track_check.gd` | Mide y dibuja el plano |

El servidor no lleva arte: `themed_track.gd` arma las colisiones con los mismos datos que usan Blender y el horneado. Los `.json` se incluyen en las dos exportaciones.

## 2. Archivos que se crean

| Archivo | Contenido |
|---|---|
| `client/content/tracks/<id>/<id>.json` | Todos los datos de la pista |
| `client/content/tracks/<id>/<id>.tscn` | Un `Node3D` con `themed_track.gd` y `track_id = "<id>"` (copiar `backyard.tscn`) |
| `art/tracks/<id>/build_props.py` | Modelos propios |
| `client/content/movables/<tipo>.tres` | Solo los sueltos nuevos |

Y en `client/content/tracks/track_registry.gd` se agrega el id con su nombre visible a `ENVIRONMENTS`; los ids `_2` y `_3` se agregan solos (si el ambiente tiene un único recorrido, va también en `SINGLE`). El menú «Un jugador», la sala, la pantalla de carga, el grupo y el minimapa salen de ahí. No comparar ids en la interfaz.

**Backend:** agregar también el id a `GroupService.Environments` y a `backend/SOCIAL.md`. Sin eso, elegir la pista en un grupo en línea es rechazado.

Se generan solos, y van con Git LFS donde corresponde: `client/assets/tracks/<id>/<id>.glb` y cuatro archivos junto al JSON: `<id>_baked.scn` (escena binaria con todas las mallas y siembras dentro), `.lmbake`, `.exr` y `.exr.import`. No guardar mallas como recursos sueltos: dio 369 archivos por pista.

### Recorridos alternativos de un ambiente

Cada ambiente tiene tres recorridos: `<id>`, `<id>_2` y `<id>_3`. Los dos últimos comparten modelos, muebles, luces y superficies, y cada uno tiene su carpeta con JSON, `.tscn` y horneado:

1. Crear `client/content/tracks/<id>_2/<id>_2.json` con `"base": "<id>"` y sus `vertices`. Todo lo que no se define se toma del JSON del ambiente.
2. Ejecutar `python tools/fill_layout.py client/content/tracks/<id>_2/<id>_2.json`. Valida el trazado, ubica los saltos fuera de las superficies lentas, reparte los tramos de sueltos y escribe en `omit` (x, z) los objetos del ambiente que estorban. En `drop` se anotan a mano otros objetos que haya que quitar, y en `move` los que alcanza con correr o girar: `[x, z, x nueva, z nueva, giro]`.
3. Copiar la escena del ambiente con el `track_id` nuevo.
4. Revisar con `track_check.gd` y hornear con `tools/bake_track.ps1 -Track <id>_2`.
5. Correr las pruebas: `test_scenery_stays_off_the_road` mide la malla de cada objeto horneado y falla si alguno entra en la calzada (`omit` solo mira las colisiones: no ve ramas, raíces ni puertas).

La Cocina se arma por código: sus otros recorridos están en `kitchen/kitchen_layouts.gd` (vértices, saltos, sueltos y sector de salida) y lo que estorba a la calzada se quita solo. `kitchen_2/` y `kitchen_3/` llevan la escena y el horneado, con las mallas dentro del `.scn`.

Un cambio en los muebles, los modelos o las luces del ambiente obliga a hornear otra vez sus tres recorridos.

## 3. Reglas de trazado

1 m real = 40 unidades (u).

| Regla | Valor |
|---|---|
| Largo de la vuelta | 3600 a 4600 u (3 vueltas en 3 a 5 minutos) |
| Radio de curva | 42 como mínimo (46 es cómodo) |
| Pendiente | Suave; 0,25 como máximo |
| Tramos a la misma altura | 34 u o más entre ejes |
| Cruce a distinta altura | 20 u libres o más (los aviones y las naves vuelan hasta 14 sobre la curva) |
| Límites | ±500 u |
| Saltos | Dos o tres; 80 u rectas antes y después; altura 4 como máximo; hueco de 10 a 24; arco de radio 135 |
| Niveles | Al menos dos alturas con sentido (piso, mueble, muro) |
| Barandas | Ninguna |
| Objetos grandes | A más de `half_width + 4` u del eje |
| Curvas sobre tramos elevados sin piso al costado | Radio 58 o más |

### Trazar los vértices

Cada vértice es `[x, altura, z, radio]`, en orden de recorrido y sin repetir el primero. El primer vértice es la línea de salida y debe estar en una recta larga (la parrilla queda detrás). Un radio 0 marca un punto recto que solo sirve para cambiar de altura.

- Un vértice de radio 0 tiene que quedar **más lejos de una esquina que la tangente de su arco** (para un giro de 90 grados, más que el radio). Si no, la curva sale con un radio de 1 u.
- En una curva de radio 46 los autos a 60 u/s se abren unas 10 u. En el piso no importa; en un tablero elevado (12,5 u a cada lado) se caen. Con radio 58 o más el patio pasó de 11 caídas en 4 carreras a ninguna.
- La altura cambia entre dos vértices de radio 0 (o entre esquinas). Con 30 u de subida hacen falta unas 140 u de recorrido.
- Para subir a un mueble, la pendiente termina **antes** de entrar en el rectángulo del mueble: con 45 u de margen alcanza. Si la calzada entra más abajo que la tapa, choca con un escalón.
- Los sueltos solo se apoyan en tramos planos. Reservar rectas y curvas planas de 100 u o más.

## 4. Formato del JSON

Coordenadas de Godot: `x`, altura, `z`. Los rectángulos son `[x0, z0, x1, z1]` en planta. Los círculos, `[x, z, radio]`. No admite comentarios.

| Clave | Contenido |
|---|---|
| `vertices` | Ver arriba |
| `half_width`, `corridor_half_width`, `gate_half_width`, `corridor_min_height`, `corridor_max_height`, `fall_depth`, `checkpoint_spacing` | Opcionales; por defecto 10, 28, 28, 4, 20, 9 y 180 |
| `ground` | `rect`, `family`, `color` y `outer` (media extensión del borde sin mapa de luz; debe superar al `rect`) |
| `jumps` | `model`, `at` (pie de la rampa, sobre la curva), `length`, `height`, `gap`, `bottom` (alto del objeto), `rise` (nariz de la recepción), `half`, `lateral` |
| `platforms` | `name`, `rect`, `top`. Mesa: `thickness` y `legs` `[x, z, radio]`. Muro macizo hasta el piso: `"block": true` |
| `supports` | `kind`, `size` `[ancho, fondo]` y `spacing` de los pilares bajo los tramos elevados |
| `deck_styles` | Aspecto de los tramos elevados: `from` (distancia desde la que rige), `family`, `colors`, `rim`, `block` |
| `patches` | Zonas del piso (las de familia `water`, y las de `sand` con `circle`, se dibujan unidas y con borde irregular): `family`, `color`, `rect` o `circle`, `top` (altura si está sobre un mueble). Con `surface` (`grass`, `sand`, `water`, `carpet`: nombre en `content/tracks/surfaces/`) además frena |
| `walls` | Colisión invisible del borde: `[x0, z0, x1, z1, alto]` |
| `objects` | `model`, `at`, `turn` (grados), `scale`, `boxes` `[cx, cy, cz, ancho, alto, fondo]`, `cylinders` `[cx, cy, cz, radio, alto]` (en el espacio del modelo), `gi: "probe"`, `texel` |
| `rows` | Copias en fila: `model`, `from`, `to`, `spacing`, `jitter`, `gi`. El largo del modelo va en X. Al hornear se saltean las copias que pisarían la calzada |
| `scatter` | Siembra sin sombra: `model`, `count`, `rect`, `seed`, `margin` (desde el borde de la calzada; negativo para sembrar sobre ella), `near` (solo cerca del eje), `scale` `[min, max]`, `on` (familia de la zona; omitido = césped o piso libre; `any` = todo), `top` (altura de la tapa de un mueble o una vereda; omitido = piso), `range` (distancia de dibujo) |
| `capsules` | `seed`, `cells` |
| `loose` | `seed`, `tall` (no se acercan al eje), `narrow` (zonas sin sueltos fuera de la calzada), `kinds` (tipos de cada zona), `zones` `{from, to, zone}` en distancia |
| `lights` | `sun` y `fill` (`rotation`, `color`, `energy` y, opcional, `indirect`: parte de su energía que rebota en el horneado), `ambient`, `ambient_energy`, `haze` (`color`, `begin`, `end`, `amount`: bruma por distancia), `sky` (`top`, `horizon`, `ground`, `ground_horizon`, `cover`, `cover_color`), `omni`; opcionales `sky_energy` y `bounce_energy` del horneado |
| `render` | `exposure`, `white`, `fog` (false al aire libre), `shadow_distance`, `shadow_splits`, `sun_size` y `sun_blur` (penumbra: 1,5 y 1,5 en interiores; 0 y 1,5 al aire libre, donde la penumbra variable es cara), `ssr` (false quita los reflejos en pantalla, cerca de 1 ms), `ssil` (true agrega el rebote de luz en pantalla en Alta; solo en interiores: al aire libre no se nota) |
| `guide_contrast` | Opcional: multiplica la opacidad de la guía. De 1 sobre césped a 1,8 sobre tablas o piedra claras (RF-85) |

Si no hay superficie nueva, crearla como `content/tracks/surfaces/<nombre>.tres` (copiar `sand.tres`).

**Luz.** El sol manda y el relleno es bajo: así los autos y los objetos tienen sombra marcada. Valores de partida: al aire libre, sol 1,6 a 1,7 con `indirect` 0,7, relleno 0,15, `ambient_energy` 0,42 y `sky_energy` 0,95; en interiores, sol 1,4 a 1,5 (1,1 en el Hospital, que es blanco) con `indirect` 0,6, relleno 0,13, `ambient_energy` 0,3 y `sky_energy` 0,55. Donde la calzada pasa bajo una mesa o una cama, `bake_theme.gd` agrega solo luces de relleno horneadas.

**Reflejos.** Las sondas no se cargan a mano: `client/tools/theme_probes.gd` reparte entre 11 y 25 zonas según los muebles y el trazado, y una prueba comprueba que cubran la calzada entera. Se dibujan una sola vez y no capturan autos ni guía.

Para interiores: `walls` es la colisión de las paredes, que necesitan además su modelo en `objects`; `outer` apenas mayor que el `rect`; `fog` puede quedar activa; se sigue usando `sky` (se ve por las ventanas). El techo y las luminarias llevan `"gi": "probe"`, y el modelo del cuarto `"texel": 9`: con más detalle se pasa del peso máximo sin ganar nada.

Hacia dónde miran los modelos: con el frente en +Y de Blender (ventanas, puertas, cuadros, fachadas, casas), la pared norte lleva `turn` 180, la sur 0, la oeste -90 y la este 90. Con el frente en -Y (estantes, sillas, bancos, carpas, puestos), 0 mira a +Z, 180 a -Z, 90 a +X y -90 a -X.

## 5. Modelos en Blender

`art/tracks/<id>/build_props.py` importa `track_kit`, arma una lista de objetos y llama a `export(TRACK, lista)`. Ejecutar siempre sin ventana:

```
blender --background --factory-startup --python art/tracks/<id>/build_props.py -- [--render hoja.png]
```

`--render` saca una hoja con todos los modelos; mirarla antes de seguir. En Blender +X es este, +Y norte y +Z arriba; `world(x, altura, z)` convierte coordenadas de la pista.

Nombres que el juego reconoce:

| Nombre | Origen y ejes |
|---|---|
| `platform_<name>` | En coordenadas de la pista |
| `jump_<model>` | Al pie de la rampa, avance +X. Se arma con `jump(spec, objeto)`; `objeto(model, x0, x1, top, half)` llena el hueco y llega justo a `top` |
| `support_<kind>` | Base; tramo de 3 u de alto (`SEGMENT`) que se apila |
| `loose_<tipo>` | Centro. Terminar con `loose(model)`, que lo ajusta a las medidas del `.tres` |
| cualquier otro | Base apoyada en el origen. Los `bg_` se hornean con menos detalle y no hacen sombra (salvo `bg_house`) |

Piezas del kit: `box`, `grid`, `lathe`, `tube`, `ball`, `ring` (devuelven un `bmesh` para `Model.add(bm, familia, color, bevel, angle, sheet, segments, normals)`), `blade`, `leaf`, `foliage`, `clump`, `cards`, `tree`, `bush`, `hedge`, `tuft`, `flower`, `pot`, `plank_top`, `bricks`, `label_box`, `mottled`, `linear`. Una lámina abierta (`grid` sin cerrar) lleva `facing=(x, y, z)`, el lado que se ve, o `sheet=True` si se ve de los dos lados. `grove` arma la arboleda del horizonte.

`build_props.py` importa `room_kit` o `outdoor_kit` según el escenario; los dos traen el kit completo. Una pieza que sirve a dos pistas va ahí, no copiada.

### Árboles, matas y césped

- Las copas son tarjetas recortadas (familia `foliage`) con ramitos del atlas `leaves_albedo.png`, no polígonos con forma de hoja. `clump()` reparte racimos con tono propio y `cards()` les pone las normales desde el centro de la copa: se sombrean como un volumen. Usar `tree`, `bush`, `hedge` o `foliage`.
- Una hoja mide un quinto del lado de la tarjeta: 15 u de tarjeta dan hojas de 3 u (8 cm). En el fondo, tarjetas de 30 a 40.
- Un modelo que es mayormente follaje no entra al mapa de luz (toma las sondas). Los `bg_` no hacen sombra.
- Las matas de `scatter` son briznas finas del color de `ground`: así salen del suelo sin recortarse. Concentrarlas con `near` junto a la calzada.
- El suelo de familia `grass` varía de color de a poco (ruido por vértice) para que la textura no se repita.

### Agua y horizonte

- El agua de una pileta va en un modelo aparte (`big_poolwater`), con `"gi": "probe"`: en el mapa de luz salían rayos. El sombreador usa la posición en planta, no las UV.
- El mundo se cierra en capas: cerco, matas, árboles, casas vecinas (`bg_neighbor*`), setos (`bg_hedge`), dos anillos de arboleda (`bg_grove`) y bruma (`haze`). Mirar desde la altura de los aviones y desde una mesa.

Criterios: formas reales de cada objeto a escala gigante, con biseles; nada de cajas lisas; sin personas, marcas ni recursos descargados. Color por vértice en lineal, con `mottled` para que no quede plano.

### Familias de material

El material de cada pieza lleva el nombre de la familia; el juego pone la textura y el color sale del vértice.

- Hojas: `foliage` (atlas propio; las UV van de 0 a 1).
- Superficies: `grass`, `soil`, `tiles`, `concrete`, `brick`, `cobble`, `asphalt`, `bark`, `planks`, `vinyl`, `carpet`, `sand`, `hay`.
- Objetos: `wood`, `steel`, `ceramic`, `cloth`, `painted`, `plastic`, `stone`, `paper`, `plaster`.
- Sin textura: `leaf`, `water`, `puddle`, `glass`, `glow` (lo que emite luz: tubos, brasas, pantallas; el color sale sin iluminar).

Una familia nueva requiere: la función en `art/tracks/build_textures.py` (ejecutar con `blender --background --python art/tracks/build_textures.py`), su entrada en `FAMILIES` de `theme_materials.gd` con la media lineal del albedo (`mean`), y el nombre en `FAMILIES` de `track_kit.py`. Ajustar el `.import` de las texturas nuevas como los existentes (VRAM comprimida, mipmaps, `normal_map` en las normales). Máximo 1024 px. El relieve y el contraste de brillo se ajustan en `DETAIL` de ese script: lo saliente brilla más y lo hundido queda mate. No tocan el color, así que alcanza con reimportar, sin hornear.

### Sueltos nuevos

`client/content/movables/<tipo>.tres` (`MovableDef`): `shape` 0 caja, 1 cilindro (eje Y), 2 esfera; `size` es diámetro, alto y diámetro, o ancho, alto y fondo; masa, fricción y rebote creíbles. Entre 6 y 8 tipos por pista, de 1,4 a 8 u. El modelo `loose_<tipo>` va en el `.glb` de la pista. Los tipos de la Cocina ya tienen malla y se pueden usar sin modelarlos.

## 6. Orden de trabajo y comprobaciones

`GODOT` es el ejecutable de consola de Godot 4.7.2. Un proceso pesado por vez.

1. Escribir el JSON (vértices, saltos, muebles) y la escena, y registrar la pista.
2. Validar el trazado y mirar el plano:
   ```
   GODOT --headless --path client -s res://tools/track_check.gd -- --track=<id> --out=plano.png
   ```
   Debe terminar con `0 problemas`. (La Cocina marca dos saltos sin recta: es anterior a la regla.)
3. Modelar y exportar el `.glb`; mirar la hoja. Luego `GODOT --headless --path client --import`.
4. Hornear: `tools/bake_track.ps1 -Track <id>`. Si cambió el `.glb`, el script ya reimporta. Abre ventanas. Al terminar salen dos `ERROR` del editor (`p_I->data != this` y `get_node` con ruta absoluta) que no afectan el resultado.
5. Medir tamaño: `<id>_baked*` (los cuatro archivos) debe pesar **menos de 12 MB**. Si no, subir los téxeles (`TEXELS`, `GROUND_TEXEL`, `DECK_TEXEL` en `bake_theme.gd`, o `"texel"` en el objeto), ojo que afecta a todas las pistas al rehornearlas.
6. Capturas y rendimiento:
   ```
   GODOT --path client res://tools/visual_bench.tscn -- --track=<id> --out=<carpeta> --seconds=10 --shots=200,420,600
   ```
   El informe da `render_gpu_ms`; la mediana en Alta a 1080p debe quedar en unos 6 ms al aire libre (Patio: 5,9) y 7,5 ms en interiores (Escuela: 7,2), que llevan penumbra variable (cerca de 1,3 ms) y SSIL (0,6 ms). Lo que más pesa es el follaje (tarjetas recortadas), las sombras del sol y los reflejos en pantalla. Mirar además cada zona, cada salto y una vista aérea, en las tres categorías. Buscar objetos flotantes, parpadeo entre superficies, calzada tapada, guía ilegible, luz quemada y horizonte vacío.
7. Simular las tres categorías:
   ```
   tools/simulate.ps1 -Races 4 -Jobs 4 -Track <id> -Category ground|air|space
   ```
   4 de 4 completas, 0 sin terminar, `stuck=0` y el primero entre 180 y 300 s.
8. Suite completa desde `client/` (se puede repartir con `TEST_ONLY` y `TEST_SKIP`) y red:
   ```
   GODOT --headless --path . -s res://tests/run_tests.gd
   tools/net_test.ps1 -Track <id> -Clients 4
   ```

Las pruebas de `test_tracks.gd` y `test_themed_tracks.gd` recorren solas todas las pistas del registro: salidas y reapariciones, cápsulas, línea libre, vuelta, saltos, caída, bordes, modelos frente a colisiones, objetos fuera de la calzada, sueltos y escena horneada. No hace falta agregar pruebas por pista.

## 7. Errores ya vistos

| Síntoma | Causa y arreglo |
|---|---|
| Copas facetadas y planas | Hojas como polígonos sólidos; usar las tarjetas del kit |
| Tarjetas cortadas por líneas rectas en el atlas | `sin(pi)` negativo elevado a una potencia da NaN; acotar en 0 |
| Césped lavado con trazos blancos | Textura casi gris con media alta; usar briznas con tono y sombra, y media lineal cercana a 0,35 compensada en `mean` |
| Rayos sobre el agua | Disco de un solo abanico dentro del mapa de luz; grilla de anillos y modelo aparte |
| Charco que parece una mancha de tinta | Sin reflejo: el sombreador `puddle` suma el del cielo, solo al ras (Fresnel); parejo daba un gris plano. Se dibuja debajo de la guía |
| Red blanca de celdas sobre el agua | Una sola capa de cáusticas; `water_surface` multiplica dos y la luz queda en manchas |
| Césped que parece paja de cerca | Briznas grandes con mucho contraste: textura de 1024 px, tonos cercanos y relieve bajo |
| Caídas en curvas elevadas | Radio menor que 58 |
| Radio mínimo de 1 u | Vértice de radio 0 demasiado cerca de una esquina |
| Vuelta corta | Agrandar el recorrido; el radio de las esquinas acorta |
| La calzada choca con un mueble | La subida termina dentro del rectángulo (el validador lo marca) |
| Pocos sueltos (menos de 90) | Zonas en pendiente, sobre saltos o muy cortas |
| El modelo del salto no coincide | El objeto saltado sobresale de `top` (hojas, adornos), o no tiene ningún vértice en el medio del hueco: agregarle una correa o un listón de 1 u de ancho que llegue justo a `top` |
| Fachadas lisas alrededor de la pista | Las casas están de espaldas: ver hacia dónde miran los modelos |
| `test_missing_a_ramp_goes_on_two_wheels` falla | Una zona de sueltos pisa el salto |
| Se ve el cielo entre las tablas de una pared | Falta el fondo oscuro detrás de las juntas |
| Ladrillos con juntas dibujadas sobre ladrillos modelados | Los ladrillos modelados usan `concrete`, no `brick` |
| Demasiados triángulos | `segments=1` y bisel chico en piezas repetidas; el patio quedó en unos 160 000 entre todos los modelos |
| Mancha blanca del sol sobre madera o vinilo | Barniz demasiado liso: `clearcoat_roughness` 0,5 en `theme_materials.gd` |
| GPU por encima del límite | Menos tarjetas en los árboles; `shadow_distance` 130, `shadow_splits` 2, `sun_size` 0 y `ssr` false al aire libre; el piso y el fondo sin sombra |
| Pasto o piedras dentro de la calzada | `margin` chico o negativo; con `near` se concentra junto al borde |
| `Parse Error` con un `for` sin tipo | El proyecto trata las advertencias como errores, también en scripts temporales |

## 8. Arenas del modo batalla

Cada ambiente tiene una arena, `<ambiente>_arena` (RF-101): los mismos muebles, objetos, superficies y luces, sin calzada, tableros, apoyos, saltos ni guía. `TrackRegistry.arenas()` las lista; no están en `ids()` ni `playable()`.

**Archivos.** `content/tracks/<ambiente>_arena/` lleva un `.tscn` y un `.json` con `"base": "<ambiente>"`, `"arena": true` y `"ramps"`. La Cocina usa `kitchen_track.gd` en modo arena y su `.json` solo trae las rampas.

**Rampas (RF-102).** `{"from": [x, altura, z], "to": [x, altura, z], "half": media anchura}`: cuña maciza desde el pie (`from`) hasta el borde del mueble (`to`, a la altura de su tapa). Pendiente de 17 grados como máximo (largo de 3,3 veces la subida o más). Al pie y al llegar tiene que quedar despejado. Se dibujan con el primer `deck_styles` del ambiente; en la Cocina, de madera.

**Lo que se calcula al cargar** (`arena_scatter.gd`, con semilla fija): 48 lugares de aparición (RF-106; separados 30 u, en el piso o la vereda: los muebles quedan sobre el corredor de vuelo), 260 lugares de cápsula en el suelo y 180 en el aire, y 130 sueltos del ambiente. Una inundación en grilla descarta los lugares a los que un auto no llega o de los que no vuelve. `definition.arena` es el piso menos 6 u por lado, o hasta 2 u de los muros interiores. La curva de la simulación es un rectángulo a nivel del piso que nada muestra.

**Horneado.** `tools/bake_track.ps1 -Track <ambiente>_arena`. Las sondas van en grilla sobre todo el rectángulo. Un cambio en un ambiente obliga a hornear también su arena. La prueba es `tests/test_arenas.gd`.
