# Toybolt: flujo para aviones de metal a escala

Cómo se hizo el avión "plane" y cómo repetirlo con otro modelo. Comparte herramientas, materiales, luz y vitrina con el auto: aquí solo está lo propio del avión; lo demás, en [flujo-autos.md](flujo-autos.md). Los nombres de nodos y parámetros están en inglés, como en Blender 5.3 y Godot 4.7.

| Pieza | Archivo |
|---|---|
| Malla, UV y texturas del avión (`bpy`) | `art/vehicles/build_plane.py` |
| Los otros tres aviones (`bpy`) | `build_fighter.py`, `build_biplane.py`, `build_seaplane.py` y sus piezas comunes en `plane_kit.py` (sección 5) |
| Funciones comunes de los vehículos (`bpy`) | `art/vehicles/toy_kit.py` |
| Modelo y texturas | `client/assets/vehicles/plane/` |
| Montaje en el juego | `client/presentation/plane_model.gd`, `aircraft_model.gd`, `toy_model.gd`, `vehicle_models.gd`, `vehicle_view.gd` |
| Vitrina con soporte | `client/presentation/vehicle_showcase.tscn` y `.gd` |

```powershell
blender --background --factory-startup --python art/vehicles/build_plane.py
blender --background --factory-startup --python art/vehicles/build_plane.py -- --preview C:/temp/plane.png --blend C:/temp/plane.blend
godot --path client res://presentation/vehicle_showcase.tscn -- --category=air
```

---

## 1. Blender: modelado

### Forma

Avioneta inventada de ala alta, sin tren de aterrizaje. Parte de las proporciones de una biplaza de escuela (ala alta con montantes, cabina corta, luneta trasera) y se aleja de ella con estos cambios:

| Rasgo | En este modelo |
|---|---|
| Cola | En T, con la deriva en flecha y un carenado en la unión |
| Puntas de ala | Levantadas en curva |
| Hélice | Tres palas anchas y cono grande pulido |
| Capó | Dos tomas ovaladas arriba y una abajo, con rejillas laterales |
| Ventanillas | Dos por lado; la trasera termina en punta |
| Montantes | Uno por lado, con zapatas |

### Medidas

Se modela en unidades del juego, con **Unit Scale** 1, y no se escala en Godot, por las mismas razones que el auto.

| Medida | A escala de las pistas (1 m = 40 unidades) | En Blender y Godot |
|---|---:|---:|
| Envergadura | 113 mm | 4,53 |
| Largo con hélice | 85 mm | 3,4 |
| Alto | 32 mm | 1,26 |
| Diámetro de la hélice | 31 mm | 1,25 |
| Cuerda del ala, raíz y punta | 20 y 15 mm | 0,80 y 0,60 |

- Comparada con una avioneta real de 10 m de envergadura, es una miniatura cercana a 1:88. El fuselaje es más ancho y el ala más corta y gruesa que a escala.
- **Pivote:** en el centro de gravedad, bajo el ala, a cerca de la mitad de la cuerda. El avión cabecea y se inclina sobre ese punto. El choque es la esfera de `air.tres` más un volumen a lo largo de las alas (RF-89).
- **Hélice:** objeto aparte, con el origen en su eje (`hubs`, uno por motor). Gira sobre Y en Blender y sobre Z en Godot.

### Detalles exagerados

| Detalle | Valor (unidades) | Cómo se hace |
|---|---|---|
| Borde de fuga de alas y cola | 0,024 a 0,026 de grosor | Geometría: un filo no se puede fundir en zamak |
| Unión entre ala y fuselaje | 0,024 de ancho, 0,012 de hondo | Mapa de normales |
| Alerones, flaps y timones | 0,020 a 0,024 de ancho, 0,012 a 0,014 de hondo | Mapa de normales, con chapa ondulada |
| Remaches | 0,017 de diámetro cada 0,06 | Mapa de normales |
| Antena y tubo Pitot | 0,022 y 0,028 de grosor | Geometría |
| Palas | 0,018 a 0,040 de grosor, macizas | Geometría |
| Remaches de unión, molde y punto de colada | En la panza | Geometría y normales |

**Ventanillas:** de acrílico ahumado detrás de la chapa, con el habitáculo hueco. En un avión comercial 1:400 convendría pintarlas: miden menos de 1 mm y el acrílico no se distingue. En uno de este tamaño, el espesor de la chapa es lo que delata la miniatura.

Presupuesto: 9.883 triángulos (máximo 15.000) y 2 materiales, más el de la baliza.

---

## 2. Blender: materiales y texturas

La pintura es la del auto (`principled()` en `toy_kit.py`: `Coat Weight` 1, `Coat Roughness` 0,06, `Roughness` 0,35, `Metallic` 0,25 a 0,60 en los colores con escamas). Cambia lo siguiente:

| Zona o efecto | Valor |
|---|---|
| Aluminio pulido: panza, bordes de ataque y cono | `Metallic` 1, `Roughness` 0,15 ± 0,05 con rayado fino, `Coat Weight` 0,25 |
| Piel de naranja | Normales, ruido de 0,0008 de alto; se ve solo en el reflejo |
| Micro-rayones | 34 trazos, la mayoría sobre el ala; quitan barniz y suben `Roughness` hasta 0,1 |
| Polvo en uniones | Color bajo la pintura, donde la máscara baja |
| Calcas: bandas y matrícula | `Roughness` +0,10, barniz -35 % y 0,0008 de relieve |
| Pintura saltada | Menos del 0,2 % de la superficie, en cantos del fuselaje |

- **Matrícula:** `TB-064`, inventada, con la fuente incluida en Blender (`lettering()`).
- **Puntas de ala:** roja a la izquierda y verde a la derecha en los ocho colores, para leer el alabeo (RF-81). No usan el color del participante.

### Exportación a `.glb`

Vale la lista de [flujo-autos.md](flujo-autos.md), con estos cambios:

- [ ] Objetos `Body`, `Propeller` y `Glass`, sin jerarquía: `vehicle_view.gd` monta la hélice en su eje.
- [ ] Pivote de la carrocería en el centro de gravedad y de la hélice en su eje.
- [ ] Superficie `Lamp` solo si hay una luz: hoy la tiene la baliza de `plane`. `fighter`, `biplane` y `seaplane` no llevan luces.
- [ ] Encastre del soporte en la panza (`socket` en `plane_model.gd`); si se mueve, cambiar los dos.

---

## 3. Godot: luz, cámara y reflejos

Usa la escena del auto: AgX, `glow_intensity` 0,3, `Camera3D` con `fov` 24 y `ReflectionProbe` con `box_projection`. Diferencias:

- **Foco:** el plano nítido se calcula con la envergadura (`HALF_EXTENT`), no con el ancho del fuselaje.
- **Reflejo a lo largo del fuselaje:** lo dan los softboxes alargados de `studio_sky.gdshader` y las normales continuas de la malla sin cortar. SDFGI no lo mejora.
- **Soporte:** disco de metal esmaltado, tapa pulida y varilla de acero. El avión queda con 5° de cabeceo y 6° de alabeo. Solo existe en la vitrina.
- **Límite conocido:** con la luz Mañana, la sombra de la punta de ala sobre sí misma muestra una trama fina vista de cerca.

---

## 4. Vitrina

Controles del auto, más `Tab` para cambiar entre auto y avión y `--category=air` para empezar con el avión. En pantalla táctil, un dedo gira y dos acercan.

El pedido original proponía C#. Se escribió en GDScript porque el proyecto usa la versión estándar de Godot, sin .NET.

---

## 5. Los otros aviones

Hechos con `plane_kit.py`. Cada uno parte de una clase de avión real y se aleja en estos rasgos:

| Avión | Arquetipo | Base | Cómo se aleja |
|---|---|---|---|
| `fighter` | Ligero | Caza monomotor de hélice de los años cuarenta | Fuselaje de gota corto, ala trapezoidal con puntas en diagonal, cola en V, burbuja retrasada con dos arcos, tomas a los lados del morro, cono grande con cuatro palas y tres escapes gruesos por lado. Sin armas ni marcas militares |
| `biplane` | Ágil | Biplano de escuela de los años treinta | Capó cerrado con anillo pulido y ranuras, un solo montante en I por lado, ala inferior al 70 % y atrasada, cabina única con parabrisas envolvente, deriva alta con timón partido y hélice de dos palas de madera |
| `seaplane` | Pesado | Bimotor de casco de los años treinta | Casco ancho en V con redán, cabina alta bajo el ala en lugar de pilón, ojos de buey, góndolas gruesas integradas en el ala, flotadores cortos y gordos, doble deriva ovalada y proa roma con defensa de goma |

| Medida | `fighter` | `biplane` | `seaplane` |
|---|---:|---:|---:|
| Envergadura | 4,52 | 4,48 (inferior 3,14) | 4,44 |
| Largo | 3,49 | 3,38 | 3,52 |
| Triángulos con hélices | 9.526 | 9.986 | 12.850 |

**Envolvente común.** El ala principal debe medir de 4,3 a 4,6 y quedar entre 0,30 y 0,70 de altura, porque el volumen de choque de las alas es el mismo para los cuatro. Lo comprueba `client/tests/test_vehicle_models.gd`. En el biplano, las puntas del ala inferior quedan fuera de ese volumen: se ven, pero no chocan.
