# Toybolt: flujo para naves de metal a escala

Cómo se hicieron las cuatro naves y cómo repetirlas. Comparten herramientas, materiales, daño, luz y vitrina con los autos y los aviones: aquí solo está lo propio de las naves; lo demás, en [flujo-autos.md](flujo-autos.md) y [flujo-aviones.md](flujo-aviones.md).

| Pieza | Archivo |
|---|---|
| Malla, UV y texturas (`bpy`) | `art/vehicles/build_interceptor.py`, `build_shuttle.py`, `build_saucer.py`, `build_freighter.py` |
| Piezas comunes: toberas, bases de flotación, luces y cabinas | `art/vehicles/ship_kit.py` |
| Modelos y texturas | `client/assets/vehicles/{interceptor,shuttle,saucer,freighter}/` |
| Montaje en el juego | `client/presentation/ship_model.gd`, un `*_model.gd` por nave, `ship_glow.gdshader`, `vehicle_view.gd` |

```powershell
blender --background --factory-startup --python art/vehicles/build_interceptor.py
godot --path client res://presentation/vehicle_showcase.tscn -- --category=space --archetype=0
```

---

## 1. Las cuatro naves

Son diseños propios de juguete espacial, sin armas ni marcas militares y sin parecido buscado con naves de películas o marcas.

| Nave | Arquetipo | Forma | Matrícula |
|---|---|---|---|
| `interceptor` | Equilibrado | Flecha compacta de ala delta recortada, aletas verticales en las puntas, cabina de burbuja y dos toberas en góndolas | `TB-101` |
| `shuttle` | Ligero | Cuerpo gordo de morro redondo, aletas chicas, deriva alta, una tobera grande y dos chicas | `TB-214` |
| `saucer` | Ágil | Disco con cúpula de vidrio, aro inferior pulido, tres toberas y dos aletas que marcan la popa | `TB-333` |
| `freighter` | Pesado | Cabina chata, dos contenedores con costillas, tanques laterales y cuatro toberas en bloque | `TB-408` |

| Medida | `interceptor` | `shuttle` | `saucer` | `freighter` |
|---|---:|---:|---:|---:|
| Ancho | 2,38 | 2,31 | 2,48 | 2,15 |
| Largo | 3,37 | 2,84 | 2,50 | 3,71 |
| Alto | 1,02 | 1,46 | 1,20 | 1,18 |
| Triángulos con brillo y vidrio | 7.470 | 7.630 | 7.110 | 6.456 |

**Envolvente común.** Ancho de 2,0 a 2,5, largo de 2,3 a 3,8 y alto máximo de 1,5: las cuatro usan el mismo volumen de choque (RF-05). Lo comprueba `client/tests/test_vehicle_models.gd`.

---

## 2. Rasgos propios

- **Origen:** el centro de la nave, que en el nivel más bajo flota a 2,4 u sobre la pista (`flight_levels`).
- **Objetos exportados:** `Body`, `Glow` y `Glass`, sin jerarquía.
- **Luces de navegación:** roja a la izquierda y verde a la derecha, en la superficie `Lamp`, como las puntas de ala de los aviones.
- **Brillo (`Glow`):** las bocas de las toberas son ámbar y crecen con la velocidad, la aceleración y el turbo; fallan con mucho daño. Las bases de flotación son de un celeste pálido parejo, con una luz suave sin sombra.
- **Sombra:** una mancha difusa (`Decal`) justo debajo indica dónde está la nave aunque el sol caiga de costado.
- **Movimiento:** vaivén de 0,05 u al flotar. En la esquiva, inclinación de hasta 0,55 rad durante 24 pasos y soplido hacia el lado contrario. Es visual: no cambia el choque ni la cámara.
- **Pila turbo del transbordador:** va sobre el bulto izquierdo, para no atravesar la deriva.
- **Textos en paneles con costillas:** la letra debe entrar entre las costillas. En `freighter`, un alto de 0,105 u entra y uno de 0,15 queda cortado.
