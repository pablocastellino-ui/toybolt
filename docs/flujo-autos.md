# Toybolt: flujo para autos de metal a escala

Cómo se hizo el auto "hatch" y cómo repetirlo con otro modelo. Los nombres de nodos y parámetros están en inglés, como en Blender 5.3 y Godot 4.7.

| Pieza | Archivo |
|---|---|
| Malla, UV, texturas y exportación (`bpy`) | `art/vehicles/build_hatch.py` |
| Los otros tres autos (`bpy`) | `build_buggy.py`, `build_roadster.py`, `build_pickup.py` y sus piezas comunes en `car_kit.py` (sección 5) |
| Funciones comunes de los vehículos (`bpy`) | `art/vehicles/toy_kit.py` |
| Modelo y texturas | `client/assets/vehicles/hatch/` |
| Pintura, cristal y luces | `client/presentation/toy_vehicle.gdshader`, `toy_glass.gdshader`, `toy_lamp.gdshader` |
| Conversión a escala die-cast | `art/vehicles/diecast.py`; la llama cada `build_*.py` de autos al terminar |
| Autos con física de cuerpo rígido | `client/scenes/vehicles/` (`hatch`, `buggy`, `roadster` y `pickup`), `client/scripts/vehicles/heavy_scale_vehicle.gd` |
| Montaje en el juego | `client/presentation/hatch_model.gd`, `car_model.gd`, `toy_model.gd`, `vehicle_models.gd`, `vehicle_view.gd` |
| Vitrina con lente macro | `client/presentation/vehicle_showcase.tscn` y `.gd`, `studio_sky.gdshader` |

```powershell
blender --background --factory-startup --python art/vehicles/build_hatch.py
blender --background --factory-startup --python art/vehicles/build_hatch.py -- --preview C:/temp/hatch.png --blend C:/temp/hatch.blend
godot --path client res://presentation/vehicle_showcase.tscn
```

`--preview` dibuja cuatro vistas en Cycles con el material de la sección 2; `--blend` guarda esa escena para abrirla en Blender.

---

## 1. Blender: modelado

### Medidas

Se modela en unidades del juego, con **Unit Scale** 1, y no se escala en Godot: a 6 cm reales, los sesgos de sombra, el plano `near` y la física pierden precisión. La silueta es de un compacto de tres puertas inventado: trompa caída con cuatro faros redondos, techo largo con alerón y portón casi vertical.

| Medida | Miniatura 1:64 | En Blender y Godot |
|---|---:|---:|
| Largo de la carrocería | 58,3 mm (0,0583 m) | 3,30 |
| Largo con paragolpes | 62 mm | 3,51 |
| Ancho sin espejos | 29 mm | 1,66 |
| Alto desde el suelo | 25 mm | 1,42 |
| Entre ejes | 35 mm | 2,00 |
| Diámetro de rueda | 12,7 mm | 0,72 |

- 1 unidad equivale a 17,7 mm de miniatura. En la escala de las pistas (1 m = 40 unidades) el auto mide 8 cm: algo más que un 1:64, para conservar el tamaño de choque existente.
- El ancho supera en cerca de un 15 % la proporción de un auto real, y la rueda en un 40 %. Es la deformación habitual de una miniatura.
- Origen en el centro del vehículo y suelo en Z = -1,15. La rueda tiene su origen en el eje, para poder girarla.

### Escala die-cast

Los `.glb` de los cuatro autos no están en unidades del juego: miden 1 m de largo, con el origen a nivel del suelo y los nodos `Body`, `Glass` y `Wheel_FL/FR/RL/RR`. El modelado sigue en las unidades de la tabla; `diecast.py` aplica la escala al final.

- **En la carrera:** `car_model.gd` devuelve las mallas a las unidades del juego al cargarlas; si cambia el largo de un modelo, actualizar el valor que su `*_model.gd` pasa a `_setup_car()`. Usa las texturas `<auto>_*.png` y los sombreadores de siempre.
- **En `scenes/vehicles/`:** usan los mapas `<auto>_diecast_*.png`, incluidos en el `.glb`: `Metallic` 0,85, `Roughness` de 0,18 a 0,25 y barniz 1,0 con rugosidad 0,03 en la chapa pintada. Godot no importa el barniz de glTF (`KHR_materials_clearcoat`), por eso cada escena aplica `<auto>_paint.tres`.
- **Física:** el origen está en el suelo, así que la altura de `low_cg_offset` debe ser positiva.

  | Auto | Masa | Empuje | Centro de masa (altura; adelante −) | `suspension_sag` | Rolido a 1 g |
  |---|---:|---:|---|---:|---:|
  | `hatch` | 1.250 kg | 8.500 N | 0,12; −0,03 m | 0,025 | 5° |
  | `buggy` | 1.200 kg | 8.200 N | 0,135; +0,03 m | 0,030 | 6° |
  | `roadster` | 1.300 kg | 10.000 N | 0,10; −0,01 m | 0,020 | 3° |
  | `pickup` | 2.000 kg | 11.600 N | 0,145; −0,04 m | 0,030 | 7° |

- **Suspensión:** un rayo por rueda, con resorte, amortiguador y agarre limitado por la carga. Se ajusta con `suspension_sag` (más alto, más blando y con más rolido), `suspension_damping`, `tire_grip` y `thrust_force`. `turn_torque` no actúa si hay ruedas asignadas en `wheels`. Lo prueba `client/tests/test_heavy_vehicle.gd`.

### Detalles exagerados

| Detalle | Valor (unidades) | Cómo se hace |
|---|---|---|
| Uniones de puertas, capó y portón | 0,026 de ancho, 0,014 de hondo (0,46 mm; a escala real serían 3 cm) | Mapa de normales, con fondo redondeado por la pintura gruesa |
| Espesor de la chapa | 0,055 | Habitáculo hueco (`Boolean`, solver `Exact`) y ventanillas recortadas |
| Bordes de la carrocería | Radio de 0,05 a 0,10 | Geometría. Las normales vienen de la malla sin cortar (`Data Transfer`) |
| Base | Placa de metal sin pintar, 2 remaches, 2 tornillos, texto en relieve y punto de colada | Geometría y normales |
| Ejes | Alambre de 0,064 de diámetro, visible desde abajo; cabeza aplastada en la llanta | Geometría |
| Líneas de molde | 0,004 a 0,006 de alto en paragolpes y banda de rodadura | Mapa de normales |
| Burletes y franja superior | Borde irregular de 0,001 | Pintados, como una tampografía |

### Ruedas y cristales

- **Ruedas:** neumático de goma mate (`Roughness` 0,82) con surcos simples y llanta de plástico duro brillante, con cinco agujeros reales. Un neumático de plástico brillante se lee como juguete económico, no como miniatura de colección.
- **Cristales:** una pieza de plástico detrás de la chapa, apenas curva. En Cycles lleva `Transmission Weight` 1 e `IOR` 1,49 (acrílico). En Godot es un tinte transparente con el reflejo de ese índice, sin refracción: desviar el fondo exige leer la pantalla y apenas se nota en una pieza tan fina.

- **Luces:** faros, luces traseras y ámbar son una segunda superficie de `Body`, con el material `Lamp`. `split_lamps()` de `toy_kit.py` la separa después de hornear, así que comparte UV y texturas.

Presupuesto: 13.762 triángulos con cuatro ruedas (máximo 15.000) y 2 materiales, más el de las luces.

---

## 2. Blender: materiales y texturas

### Pintura con `Principled BSDF`

La función `principled()` de `toy_kit.py` arma estos nodos:

| Entrada | Valor | Motivo |
|---|---|---|
| `Base Color` | Color de la paleta, mezclado con la franja por máscara | Un solo juego de texturas para los 8 colores |
| `Metallic` | 0,25 a 0,60, distinto en cada escama | Más alto parece cromo de color |
| `Roughness` | 0,35 ± 0,07 desde el mapa | La capa de color es satinada; el brillo lo da la laca |
| `Coat Weight` | 1; baja en uniones y rayones | Laca transparente gruesa |
| `Coat Roughness` | 0,06 | Un auto real pulido tiene cerca de 0,02 |
| `Coat IOR` | 1,5 | |

**Escamas (metal flake):** `Voronoi Texture` con `Scale` 160 en coordenadas `Object`. Su `Color` varía `Metallic`. Las escamas reales no se achican con el auto: a 1:64 el grano se ve grande, pero el contraste debe ser bajo. Con contraste alto parece camuflaje.

### Micro-imperfecciones

| Efecto | Dónde | Valor |
|---|---|---|
| Huellas en cristales | `Roughness`: crestas curvas dentro de un óvalo | Hasta +0,16; solo se ven en el reflejo |
| Polvo en hendiduras | Color bajo la pintura, donde la máscara baja | Hasta 35 % de `#8C8272` |
| Laca irregular | `Roughness`, ruido en dos escalas | ±0,05 y ±0,02 |
| Laca ondulada | Normales, ruido amplio | 0,0012 de alto |
| Pelos de lustrado | Quitan barniz y suben `Roughness` | 26 trazos de hasta 0,30 de largo |

### Exportación a `.glb`

El script ya hace estos pasos; la lista sirve para un modelo hecho a mano.

- [ ] Escala y rotación aplicadas (`Ctrl+A` > **Rotation & Scale**); escala 1 en todos los objetos.
- [ ] Modificadores aplicados, o **Apply Modifiers** activo. `Triangulate` al final, con **Keep Normals**.
- [ ] Malla cerrada: un triángulo nulo o un borde abierto hace fallar `Boolean`.
- [ ] Normales hacia afuera (**Face Orientation** en azul). **Normals** y **Tangents** activos al exportar.
- [ ] Frente hacia +Y en Blender: con **+Y Up** queda en -Z, el frente de Godot.
- [ ] Objetos `Body`, `Wheel` y `Glass`; un solo mapa UV, sin superposiciones.
- [ ] Pivotes: carrocería en el centro del vehículo y rueda en su eje, con la cara exterior hacia +X.
- [ ] Materiales en **Export**, sin texturas, con los nombres `Opaque`, `Glass` y `Lamp`: los de Godot los asigna `toy_model.gd` por superficie. En Blender 5.3, **Placeholder** no escribe los nombres.
- [ ] Texturas: albedo en sRGB; ORM (oclusión, rugosidad, metálico), normales (OpenGL, +Y) y máscara en **Non-Color**.

### Desgaste, borde y luces en Godot

| Parámetro | Archivo | Valor | Efecto |
|---|---|---:|---|
| `grain_strength` | `toy_vehicle.gdshader` | 0,15 | Micrograno en rugosidad y color; se apaga de lejos para no titilar |
| `grime_strength` | `toy_vehicle.gdshader` | 0,2 | Motas mates en menos del 10 % de la superficie |
| `rim_amount`, `rim_tint` | `toy_vehicle.gdshader` | 0,25 y 0,6 | Luz de borde |
| `lamp_energy` | `toy_lamp.gdshader` | 1,3 | Emisión de las luces |
| `scattering` | `toy_lamp.gdshader` | 0,35 | Dispersión bajo la superficie |

---

## 3. Godot: luz, cámara y reflejos

Valores de la vitrina. **En carrera no hay desenfoque**, porque reduce la legibilidad (RF-81).

| Nodo | Parámetros |
|---|---|
| `WorldEnvironment` | `tonemap_mode` AgX; `glow_intensity` 0,3, `glow_hdr_threshold` 1,4, mezcla Screen; `ssao_radius` 0,35; `ssr_enabled`; SDFGI apagado |
| Cielo | `studio_sky.gdshader`: habitación, ventana y dos softboxes con energía mayor que 1. Cumple el papel de un HDRI, sin archivos de terceros |
| `Camera3D` | `fov` 24, `near` 0,05, `far` 200, a 9,5 unidades |
| `CameraAttributesPractical` | `dof_blur_amount` 0,13; transición de 2 (cerca) y 3 (lejos); bokeh hexagonal, calidad alta |
| `DirectionalLight3D` | `light_angular_distance` 1,5; `shadow_bias` 0,02; `shadow_normal_bias` 2; `light_specular` 0 |
| `OmniLight3D` | Relleno con `light_size` 0,8 y `light_specular` 0 |
| `ReflectionProbe` | `box_projection`, `intensity` 0,8, `UPDATE_ONCE`, sin el auto (`cull_mask`) |

- **Foco:** las distancias se recalculan en cada fotograma según la órbita. El auto queda casi todo nítido y la mesa se desenfoca adelante y atrás. Desenfocar también el auto se ve bien en una foto fija, pero molesta al inspeccionarlo.
- **FOV corto y cámara cerca:** aplana la perspectiva como un lente macro. Un FOV de 60 o más hace que parezca un auto real.
- **Brillo del sol en 0:** sobre laca lisa y cristal, el reflejo directo quema el portón. La ventana del cielo ya refleja esa fuente con su forma.
- **`shadow_normal_bias` bajo:** con penumbra ancha deja una trama visible en la madera y la pintura.
- **SDFGI:** no aporta en una escena de un objeto sobre una mesa, y ensucia los reflejos.

---

## 4. Vitrina

| Control | Efecto |
|---|---|
| Arrastrar con botón izquierdo | Órbita suave; inclinación de 4° a 75° |
| Rueda | Acercamiento, de 5,5 a 16 unidades |
| Un dedo / dos dedos | Órbita / acercamiento en pantalla táctil |
| Tab | Cambia entre auto y avión ([flujo-aviones.md](flujo-aviones.md)) |
| V | Cambia entre los cuatro vehículos de la categoría |
| L | Cambia la luz: Mañana, Estudio, Velador |
| Izquierda / Derecha | Cambia entre los 8 colores |
| Escape | Sale |

Tiene un balanceo leve y gira sola tras 3 segundos sin uso. Admite `--category=ground|air`, `--archetype=0..3`, `--turbo`, `--paint=N`, `--light=N`, `--yaw=GRADOS`, `--pitch=GRADOS`, `--distance=N` y `--shot=RUTA.png`, que guarda una captura y termina. Todavía no se abre desde los menús.

---

## 5. Los otros autos

Hechos con `car_kit.py`: cada script define solo la forma, las uniones y la decoración. Cada uno parte de una clase de auto real y se aleja en estos rasgos:

| Auto | Arquetipo | Base | Cómo se aleja |
|---|---|---|---|
| `buggy` | Ligero | Playero de los años sesenta con carrocería de fibra | Trompa corta facetada, faros chicos en un marco negro horizontal, aletas planas separadas de canto grueso, techo pintado sobre la jaula, barra de cuatro luces, parabrisas recto en dos paños y escapes gemelos verticales |
| `roadster` | Ágil | Deportivo descubierto de dos plazas y motor delantero | Faros finos en diagonal, toma trapezoidal dividida, dos jorobas con arco grueso, tomas detrás de la puerta, cola recta con luces en dos bloques, difusor con salida central doble, cola de pato y llantas de rayos dobles |
| `pickup` | Pesado | Camioneta de cabina simple de los años setenta | Tres ranuras verticales, faros rectangulares apilados, capó con toma ancha, techo más alto atrás, guardabarros traseros ensanchados, defensa de tubo, barra con dos faros, cajones de herramientas y portón en X |

| Medida | `buggy` | `roadster` | `pickup` |
|---|---:|---:|---:|
| Largo | 3,47 | 3,47 | 3,56 |
| Ancho sin espejos | 1,85 | 1,72 | 1,85 |
| Alto desde el suelo | 1,65 | 1,20 | 1,64 |
| Radio de rueda | 0,44 | 0,37 | 0,43 |
| Triángulos con cuatro ruedas | 14.394 | 12.496 | 14.378 |

**Envolvente común.** El volumen de choque es el mismo para los cuatro, así que todo auto nuevo debe medir de 3,2 a 3,6 de largo, hasta 1,85 de ancho sin espejos y hasta 1,65 de alto, con unas 2 unidades entre ejes. Lo comprueba `client/tests/test_vehicle_models.gd`, que también revisa el presupuesto de triángulos y que los golpes caigan sobre la chapa.
