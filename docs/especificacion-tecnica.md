# Toybolt: especificación técnica

| | |
|---|---|
| Versión | 0.27 (borrador para revisión) |
| Fecha | 31/12/2026 |
| Documento base | [Especificación funcional](especificacion-funcional.md) |
| Plataformas | Windows x64: Steam y Epic Games Store |

Los identificadores `RF-xx` remiten a la especificación funcional. Los valores de rendimiento, red y capacidad son objetivos iniciales; los que provienen de una medición lo indican.

---

## 1. Decisiones principales

| ID | Decisión | Motivo |
|---|---|---|
| DT-01 | **Godot 4.7.2 con GDScript tipado** | Ya está instalado y es el motor de Futurebomber, por lo que se aprovechan experiencia y código. No cobra regalías |
| DT-02 | **Servidor dedicado:** un proceso Godot headless por carrera | Mismo modelo que Futurebomber, ya probado en un VPS. La simulación se comparte con el cliente |
| DT-03 | **Backend en .NET 11 (ASP.NET Core) con PostgreSQL** | Misma tecnología que Futurebomber |
| DT-04 | **Cuentas, grupos y emparejamiento en el backend propio** | Permite crossplay sin depender de los servicios de una tienda. Epic exige crossplay, no una tecnología determinada |
| DT-05 | **Controlador de vehículo propio**, sin `VehicleBody3D` | El manejo arcade y la corrección de red requieren una simulación simple que pueda recalcularse |
| DT-06 | **La carrera sin conexión usa la misma simulación** que el servidor, dentro del cliente | Una sola implementación de reglas, bots y powerups |
| DT-07 | **Un ejecutable por tienda** con adaptadores intercambiables | Cada versión incluye solo el SDK que necesita |
| DT-08 | **Acabado de juguete realista** con materiales PBR e iluminación horneada | Cumple la dirección visual (RF-79 a RF-81 y RF-84) con luz de calidad y bajo costo por fotograma |
| DT-09 | **La batalla es la misma simulación en otro modo**, no una aparte | Reutiliza vehículos, armas, choques y bots. Solo cambian el escenario, el puntaje, las cápsulas y que no hay reapariciones |

### Alternativa considerada: Unreal Engine 5.8

Ofrece mejor iluminación, vehículos y replicación incorporados. Se descarta por la curva de aprendizaje, el peso del proyecto y la pérdida de reutilización. Además cobra [5 % de regalías](https://www.unrealengine.com/license) sobre los ingresos que superen USD 1 millón por producto, con excepción de las ventas en Epic Games Store. Convendría reconsiderarlo si se suma un equipo con experiencia en Unreal o si Godot no alcanza el acabado de juguete realista (DT-08) dentro del presupuesto, lo que se comprueba en P5.

---

## 2. Arquitectura

```
┌──────────────────── Cliente Godot (Windows) ────────────────────┐
│ Interfaz │ Presentación 3D y audio │ Simulación │ Red │ Tienda  │
└─────┬──────────────────────────────────────┬──────────────┬─────┘
      │ HTTPS + WebSocket (TLS)              │ ENet/UDP     │ SDK
      ▼                                      │ (DTLS)       ▼
┌──────────── Backend .NET ────────────┐     │        Steam / Epic
│ Cuentas · Grupos · Emparejamiento    │     │              ▲
│ Progresión · Pase · Tienda · Social  │──────────────────────┘
└─────┬───────────────────────┬────────┘     │   API web de las tiendas
      ▼                       ▼              ▼
 PostgreSQL            ┌─ GameHost por región ─────────┐
                       │ Supervisor .NET               │
                       │  ├─ Godot headless: carrera 1 │
                       │  └─ Godot headless: carrera N │
                       └───────────────────────────────┘
```

| Componente | Responsabilidad | No hace |
|---|---|---|
| Cliente | Entrada, predicción, presentación, carreras sin conexión | Decidir resultados en línea, otorgar XP o artículos |
| Servidor de carrera | Física, powerups, daño, bots, posiciones y resultado | Acceder a la base de datos |
| GameHost | Crear, vigilar y cerrar procesos; informar capacidad | Reglas del juego |
| Backend | Identidad, grupos, emparejamiento, progreso y compras | Simular carreras |

### Flujo de una carrera pública

1. El líder inicia la búsqueda; el backend verifica que el grupo esté listo y que las versiones coincidan.
2. El emparejador forma la carrera y elige región.
3. El GameHost inicia un proceso y devuelve dirección, puerto y certificado DTLS, propio de esa carrera.
4. El backend entrega a cada cliente un pase firmado, válido para esa carrera y ese jugador, que vence a los 2 minutos.
5. Los clientes se conectan, votan la pista, eligen vehículo y corren.
6. El GameHost envía el resultado al backend por la red interna, con una clave propia.
7. El backend otorga XP, Tornillos y progreso una sola vez, y el grupo regresa unido al menú.

---

## 3. Tecnologías

| Área | Elección | Nota |
|---|---|---|
| Motor | Godot 4.7.2 estable | Versión fija; actualizar solo en una rama dedicada |
| Física | Jolt | Consultas, colisiones y objetos sueltos |
| Render | Forward+ | Vulkan o Direct3D 12, a definir según la prueba de superposición (sección 13) |
| Steam | GodotSteam | Verificar compatibilidad con 4.7.2 antes de adoptarlo |
| Epic | [EOSG](https://3ddelano.github.io/epic-online-services-godot/docs/introduction) | Complemento de la comunidad; verificar compatibilidad y cobertura de Ecom |
| Backend | .NET 11, EF Core, Npgsql | Mismas versiones que Futurebomber |
| Tiempo real | WebSocket con SignalR o protocolo JSON propio | Preferir JSON propio: Godot no tiene un cliente SignalR oficial |
| Base de datos | PostgreSQL | Una instancia con copias de seguridad |
| Contenedores | Docker en Linux | Backend y GameHost |
| Arte | Modelos base con ayuda de IA, corregidos en Blender; exportación glTF | Scripts de exportación y registro de origen versionados |

---

## 4. Estructura del repositorio

```
Toybolt/
├── docs/
├── client/                     Proyecto Godot (cliente y servidor de carrera)
│   ├── addons/
│   ├── sim/                    Simulación, sin dependencias visuales
│   │   ├── vehicles/  powerups/  bots/  track/  race/
│   ├── net/                    Protocolo, predicción, interpolación
│   ├── platform/               Interfaz de tienda: steam/ epic/ fake/
│   ├── presentation/           Cámara, efectos, audio
│   ├── ui/
│   ├── content/                Recursos: vehículos, pistas, powerups, cosméticos
│   ├── server/                 Escena de arranque headless
│   └── tests/
├── backend/
│   ├── src/Toybolt.Api/  Toybolt.Domain/  Toybolt.FakeStore/  Toybolt.GameHost/
│   ├── samples/                Muestras compartidas con las pruebas del cliente
│   └── tests/
├── deploy/                     Imagen del servidor de carrera
├── art/                        Archivos fuente de Blender y scripts
└── tools/                      Validación de pistas y simulaciones masivas
```

**Regla de dependencias:** `sim/` no puede referenciar `presentation/`, `ui/`, `platform/` ni `net/`. Una prueba automática lo comprueba. Los archivos binarios de arte se guardan con Git LFS.

**Reutilización.** El supervisor de partidas, los certificados, el informe de resultados, las cuentas y los grupos de Futurebomber sirven como punto de partida. Se copian y adaptan; no se crea una biblioteca común hasta que ambos juegos la necesiten.

---

## 5. Simulación

### 5.1 Ciclo

- Paso fijo de **60 Hz** en cliente y servidor.
- Orden por paso: entradas, bots, vehículos, colisiones, powerups, daño, progreso en pista y eventos.
- Los tiempos se expresan en pasos, no en segundos acumulados: 2 segundos son 120 pasos.
- El azar usa un generador con semilla propio de cada carrera. En línea la semilla no se envía a los clientes.

No se exige determinismo exacto entre equipos: el servidor corrige las diferencias.

### 5.2 Escala

| Magnitud | Valor inicial |
|---|---|
| Conversión | 1 m real = 40 unidades de Godot |
| Vehículo de 7 cm | 2,8 unidades |
| Velocidad de referencia (estadística 5) | Autos 90 unidades/s, aviones 99 y naves 118,6; un 50 % más con turbo |
| Vuelta en auto de unos 50 s | 4.500 unidades, equivalentes a 112 m reales |
| Carrera de 3 vueltas | Entre 1:55 (naves) y 2:40 (autos) para el primero |

Trabajar a escala ampliada evita la imprecisión de los motores físicos con objetos de pocos centímetros. **Consecuencia para el diseño:** 112 m no caben en el perímetro de una cocina real. Las pistas necesitan ambientes agrandados (Cocina: unos 17 × 12 m) y recorridos en varios niveles: piso, mesa, mesada y estantes. Las posiciones viajan por la red con un límite de ±512 unidades por eje, que acota el tamaño del ambiente.

### 5.3 Vehículos

Una sola interfaz con tres perfiles de movimiento:

```gdscript
# Función sin efectos visuales: puede repetirse al corregir la predicción.
static func step(state: VehicleState, input: VehicleInput, tuning: VehicleTuning,
		stats: VehicleStats, world: SimWorld, track: TrackDefinition, dt: float) -> void
```

| Perfil | Modelo |
|---|---|
| Terrestre | Cuatro rayos de suspensión, agarre lateral, derrape con carga de turbo y factor según superficie |
| Aéreo | Avance continuo; giro asistido, altura libre sobre la curva, velocidad mínima y límites suaves del corredor |
| Espacial | Aceleración con inercia, amortiguación lateral baja, flotación sobre la pista y esquiva lateral con espera |

- `VehicleState` contiene solo datos: posición, rotación, velocidades, integridad, turbo, efectos e inventario.
- Las estadísticas de 1 a 10 se convierten a valores físicos interpolando los valores para 1, 5 y 10 definidos en un recurso `VehicleTuning` por categoría.
- La velocidad máxima varía poco entre extremos (70,1 a 75,6 u/s en autos, 77,1 a 83,2 en aviones y 91,5 a 102,7 en naves) y la maniobra también (2,3 a 3,3 rad/s en autos; 2 a 2,8 en aviones; 2,7 a 3,5 en naves). Con extremos de maniobra más separados, el arquetipo Pesado frenaba en cada curva y no ganaba nunca entre bots en Cocina.
- La forma de colisión depende de la **categoría**, nunca del arquetipo ni del cosmético (RF-05). Los cuatro modelos de una categoría respetan una envolvente común, y en los aviones el ala coincide con el volumen de RF-89; lo comprueba `test_vehicle_models.gd`.
- El modelo se elige con `VehicleModels.create(categoría, arquetipo)`. Cada uno declara ruedas o hélices, golpes, hollín, humo y apoyo del turbo; el servidor no los carga.
- Los choques entre vehículos se resuelven con un impulso propio basado en el peso, con un límite máximo. No chocan quienes reaparecen ni quienes ya llegaron.
- Un choque daña a partir de cierta velocidad de cierre, más al más liviano y con una espera entre golpes de la misma víctima (RF-87).
- El avión suma al cuerpo un volumen a lo largo de las alas, que gira con el alabeo (RF-89).
- Velocidades del 31/12/2026: autos ×1,2, aviones ×1,32 y naves ×1,48 respecto de las del diseño de las pistas (un 20 % menos que las anteriores del mismo día: ×1,5, ×1,65 y ×1,85). `VehicleTuning.speed_scale` guarda ese factor, y los umbrales de choque, bots y cámara lo usan. En autos la gravedad y la rigidez de la suspensión crecen con el cuadrado del factor (×1,44): así los saltos caen en el mismo lugar y la geometría horneada sigue sirviendo. El giro crece menos que la velocidad (cerca de ×1,25), por lo que las curvas piden más freno. Los proyectiles van ×1,32, con más duración para conservar el alcance.
- La altura de vuelo (`flight_height`) es parte del estado (protocolo 19). Sube o baja mientras se mantiene el mando, en proporción a él (`climb_rate`: 32 u/s en aviones y 42 en naves, con zona muerta de 0,08), y al soltarlo se conserva. No se aleja más de 4 u de la real, para que un obstáculo no la deje cargada. Los límites están en `VehicleTuning`: 4 a 28 u en aviones (RF-88) y 2,4 a 42 u en naves (RF-99). La parrilla de salida reparte los vehículos en `spawn_heights`; los bots eligen entre `bot_heights`. Las cápsulas del aire están a 7, 14 y 22 u.
- Rodando, las ruedas buscan suelo hasta 0,6 u más abajo de lo normal (`ground_stick_reach`), para no despegarse en los cambios de pendiente. Debe ser menor que el escalón de cualquier salto: con 1 u, el auto se pegaba al repasador tras el labio y chocaba con la recepción (de 5 a 11 u/s menos en 29 de 32 pasadas de carrera; con 0,6 u, ninguna de 96).
- Al apoyar tras un salto, parte de la velocidad de caída se devuelve como rebote, una sola vez y con tope. La compresión de la suspensión es visual (RF-90). También el rolido y el cabeceo: `vehicle_view.gd` los calcula con la velocidad y el giro, sobre un muelle, y no cambian la simulación ni el choque. Cada auto los gradúa con `softness`.
- Derrape en curva (RF-116): sin la tecla, el agarre del auto baja de `grip` (12) a `turn_grip` (6,5) según el volante y la velocidad, y la cola se abre de 12 a 25°. Es parte de la simulación (protocolo 22). El derrape con tecla usa `drift_grip` (3,8) y sigue siendo el único que carga turbo.
- Coleo y morro (RF-116, RF-117): `VehicleView.attitude` los suma al dibujar, sobre un muelle blando. El morro exagera ×1,5 el ángulo de la trayectoria, hasta 40°. No cambian la simulación, el choque ni la cámara.
- Marcha en dos ruedas (`Tilt`, RF-96): las rampas llevan la superficie `ramp.tres`. Si las ruedas de un solo lado pisan la rampa y el centro no, o si el cuerpo roza su costado a menos de unos 37°, empiezan 120 pasos en dos ruedas. Las ruedas del lado de la rampa dejan de apoyar, el auto se aparta del borde y conserva la velocidad. La inclinación (30° ± 6°) la dibuja la vista a partir de `tilt_ticks`; no entra en la orientación simulada ni mueve la cámara. El contador viaja en red (protocolo 9).
- Nave (`SpaceProfile`, RF-97 a RF-99; protocolo 14):
  - Flota a la altura elegida sobre la curva. En las rampas de Cocina la curva pasa hasta 3,7 u por debajo del piso; por eso la altura es siempre la mayor entre esa y el piso de debajo y de hasta 33 u adelante, más 1,8 u. Los rayos solo miden altura: el tipo de superficie no influye.
  - La velocidad vertical cambia como mucho 300 u/s². Sin ese tope saltaba en cada borde de rampa y la predicción de rivales se rehacía casi el doble de veces.
  - La velocidad lateral se pierde a razón de 4,8 por segundo (12 en un auto que va derecho) y el freno es de 76 u/s² (152 en un auto).
  - La esquiva suma 28 u/s hacia un lado. `dash_ticks` cuenta 90 pasos de espera y su signo es el lado. En las naves, `drift_ticks` solo recuerda que la tecla sigue apretada.
  - No entra en `falling`; el corredor la limita solo de costado.
- Los vehículos no son cuerpos del motor físico: consultan la geometría estática mediante `SimWorld` (rayos y barridos de esfera). La presentación usa la misma consulta para la cámara.

### 5.4 Pistas

Cada pista es una escena con estos elementos obligatorios:

| Elemento | Uso |
|---|---|
| Curva central (`Path3D`) | Progreso, posición y sentido contrario |
| Rutas alternativas | Atajos, bots y cálculo de progreso |
| Puntos de control ordenados | Validación de vueltas y reaparición |
| Corredor de vuelo | Límites para vehículos aéreos y espaciales |
| Puntos de cápsulas | Powerups y reparación |
| Zonas de superficie | Agarre y frenado |
| Peligros | Ciclos sincronizados por número de paso |
| 8 posiciones de salida | Una por participante |

La posición en carrera se ordena por vueltas, puntos de control y distancia hasta el siguiente. Una herramienta de validación rechaza pistas con elementos faltantes, controles inalcanzables o reapariciones dentro de geometría.

- La búsqueda del avance en la curva es local, a partir del valor anterior. Así un recorrido que pasa sobre sí mismo no confunde niveles.
- Un auto que queda cierta distancia por debajo de la curva (`fall_depth`; 9 u en Cocina) pasa a `falling`: sigue cayendo, sin contar puntos de control. Al golpear algo, `Respawn.update_crash` lo destruye (integridad 0, hechos `WRECKED` y `RESPAWN_STARTED` con causa `FALL`) y vuelve sin daño. Bajar de una altura absoluta (`fall_height`) lo hace reaparecer enseguida, por si no hubiera suelo. `falling` viaja en el estado propio (protocolo 11).
- Por caída, atasco o pedido manual se vuelve al último punto de control. Al desarmarse, se reaparece en el punto más cercano de la pista.
- Las pistas heredan de `track_builder.gd` y se inscriben en `track_registry.gd`, que también da su nombre a los menús. El backend tiene su propia lista (`GroupService.Tracks`): hay que agregarlas en los dos lugares.
- Las pistas temáticas usan `theme/themed_track.gd` y se definen con datos en `<id>.json`: trazado, muebles, superficies, saltos, sueltos, objetos y luces. El servidor arma las colisiones con esos datos y no carga arte. `tools/track_check.gd` valida el trazado. Los recorridos alternativos (`<id>_2`, `<id>_3`) solo definen su trazado y toman el resto del ambiente. Procedimiento en [flujo-escenarios.md](flujo-escenarios.md).

- Sin barandas (RF-85), un auto puede alejarse de la curva. Si queda lejos de su tramo, el avance se vuelve a ubicar en el tramo más cercano de su altura. Eso nunca cuenta puntos de control.
- Acortar camino (RF-91): fuera de la pista (4 u más allá del borde) `RaceProgress` suma lo que avanza el vehículo sobre la curva y resta lo que recorre. Si gana más de 100 u (`MAX_SAVED`), o pasa un control a más de 100 u de costado (`MAX_STRAY`), queda en `must_return`: no cuenta controles y su puesto se calcula desde `exit_offset`. Se libera al volver a ese punto. Reaparecer, también tras desarmarse, nunca lo deja más adelante. El servidor decide y el cliente lo predice.
- `SimWorld.sweep_sphere` repite la consulta con 0,02 u más de radio cuando un roce no devuelve punto de contacto. Sin eso, el auto podía frenar en seco en una rampa curva.

### 5.4.1 Obstáculos sueltos (RF-86)

- Son cuerpos rígidos propios dentro de la simulación, no cuerpos de Jolt: así forman parte de `RaceState`, de su resumen SHA-256 y de la predicción.
- Cada pista declara una lista de obstáculos con tipo (`MovableDef`: forma, medidas, masa, fricción y rebote) y posición. La forma es caja, cilindro o esfera.
- El contacto se resuelve por impulsos en el punto de choque, con giro y fricción. Contra el escenario se prueban los puntos extremos de la forma.
- Un obstáculo quieto se duerme. La pista los reparte en celdas de 16 u por su lugar de origen (`SpotGrid`): cada vehículo y cada obstáculo despierto se prueba solo contra los cercanos y contra los desplazados, con el mismo resultado que probarlos todos. Su número viaja en 16 bits (protocolo 17). Si cae del escenario, vuelve a su lugar cuando no hay nadie cerca.
- El servidor decide. El cliente simula los mismos obstáculos con las mismas funciones y corrige con lo que recibe.
- Cada paso, tras los choques entre vehículos, cada vehículo activo choca en orden de id (auto: su cuerpo; avión: cuerpo y ala) y después avanzan los obstáculos. El vehículo recibe el impulso contrario según las masas; no causa daño ni lo levanta.
- El estado lleva hasta 16 obstáculos despiertos, los más cercanos al destinatario, y en rotación 2 dormidos fuera de su lugar y 2 en su lugar, para que converja quien perdió paquetes o se reconecta.
- Al repetir el vehículo propio, el cliente choca contra copias de los obstáculos cercanos tal como estaban en cada paso, sin volver a moverlos.
- Los bots esquivan los de masa 0,4 o más (los aviones suben) y se llevan por delante los livianos.
- Las cápsulas (RF-14) también se reparten con semilla fija (`capsule_scatter.gd`). La vuelta se divide en 40 tramos; cada uno recibe 4 en el suelo y 4 en el aire en puntos al azar, con cerca de un tercio fuera de la calzada y un mínimo de 10 u entre ellas: unas 300 por pista. `SpotGrid` las ubica por celdas de 16 u, para no comparar cada una con cada vehículo en cada paso. Los bots solo buscan las de la calzada. Se recogen al pasar a menos de 3 u del centro (`CAPSULE_RADIUS`); aviones y naves suman 1,5 u de margen en altura.
- La guía virtual del recorrido (RF-85, `track_guide.gd`) es una malla sin luz ni sombra que se arma en el cliente al cargar la pista. No se hornea ni existe en el servidor.
- El camino de regreso (RF-95, `return_path.gd`) es una cinta que el cliente rehace en cada cuadro sobre el suelo real. Prueba siete curvas con esferas y usa la primera libre.
- La Cocina tiene tres saltos con hueco (`TrackBuilder.add_jump`): salida y recepción son arcos tangentes al suelo y la colisión incluye el objeto que se salta, para que quien no llega siga viaje. El modelo de Blender repite esas medidas y una prueba las compara. Detalle en [flujo-pistas.md](flujo-pistas.md).
- Cada pista coloca entre 110 y 250 obstáculos con semilla fija (Cocina, 163), en grupos de cuatro cada 55 u y algunos más fuera de la calzada: ningún grupo ocupa más de media calzada, los altos no se acercan al eje y la línea central y las cápsulas quedan libres.

### 5.4.2 Terreno sorpresa (RF-110 a RF-113)

- Quien organiza la carrera (el equipo del jugador sin conexión, el servidor en línea) sortea las piezas con `terrain_layout.gd` y las pone con `TrackBuilder.place_terrain()`. El sorteo usa su propio generador, sembrado con la semilla de la carrera: no altera ningún otro.
- **La lista viaja, no la semilla.** `race_start` lleva cada `TerrainPiece` (10 bytes: tipo, posición, giro, tamaño y variante; protocolo 21). Sus valores ya están cuantizados al crearla, así que cliente y servidor arman colisiones idénticas aunque sus consultas físicas difieran.
- `set_terrain()` reemplaza el de la carrera anterior: quita los cuerpos del espacio físico en el acto y deja los sueltos como estaban.

| Tipo | Colisión | Efecto |
|---|---|---|
| Charco | Lámina a 0,02 u del piso | Agarre 0,4 y máxima 0,85 |
| Barro | Lámina a 0,02 u del piso | Agarre 0,65, máxima 0,6 y giro 0,75 |
| Loma | Domo de 0,6 a 1,1 u de alto | Salto de hasta 23 u con turbo; de costado, marcha en dos ruedas |
| Cartón | Plancha con bisel; una variante tiene un borde a 0,6 u | Agarre 0,55 |
| Montoncito | De 7 a 9 obstáculos sueltos | Sacudón leve |
| Caja | Un obstáculo suelto liviano | Se abolla (solo en la vista) y sale despedida |

- `SurfaceProperties` suma `turn` (giro), `drag` (cuánto más rápido frena quien entra pasado de velocidad), `overlay` (basta con que la pise una rueda) y `lift` (tope de velocidad vertical, para que no catapulte).
- Lomas y cartones están en su propia capa (`SimWorld.SOFT_LAYER`): los autos los pisan y las minas se apoyan en ellos, pero los proyectiles no chocan.
- En carreras de aviones y naves las piezas se ven, pero no tienen colisión, y no hay montoncitos ni cajas.
- `RaceConfig.terrain` lo apaga; lo usará Contrarreloj. `terrain_looks.gd` define qué tipos y aspectos tiene cada ambiente.
- **Medido el 31/12/2026** (16 autos, equipo recomendado): el sorteo tarda hasta 20 ms y, con las colisiones, hasta 47 ms con otros procesos en marcha, una vez por carrera. El paso de simulación suma como mucho 0,12 ms, y la GPU, nada medible. En 6 pistas y 5 semillas llegan todos y el primero tarda como mucho un 0,9 % más. El paquete de estado llega a 958 bytes con todos los sueltos en movimiento.

### 5.4.3 Arenas de batalla (RF-101 a RF-102)

- Cada ambiente tiene una arena, `<ambiente>_arena`: los mismos muebles, objetos y luces, sin calzada, saltos ni guía. `TrackDefinition.arena` es el rectángulo libre en planta; está vacío en las carreras.
- Los aviones y las naves toman ese rectángulo como corredor. La altura tiene los mismos límites que en carrera; las naves pueden pasar por encima de los muebles.
- Las rampas a los niveles elevados se declaran en los datos (`ramps`). Caer de un mueble no destruye: el vehículo aterriza.
- `arena_scatter.gd` reparte con semilla fija los lugares posibles de las cápsulas, los 48 de aparición de vehículos y los sueltos. Una prueba comprueba que un auto llegue a todos.
- Las arenas no aparecen en `TrackRegistry.ids()`, porque el servidor en línea valida contra esa lista. Se hornean igual que una pista.

### 5.5 Powerups

Cada powerup es un recurso `PowerupDef` (tipo, duración, daño, escena visual) asociado a un comportamiento. La tabla de probabilidades es un recurso independiente. Una prueba verifica que cada franja sume 100 %. El peso de los tipos sin powerups disponibles se reparte en proporción entre los demás.

El objetivo del misil se elige al dispararlo. El servidor simula todos los proyectiles y decide los impactos.

El impacto desestabiliza (`Stagger`, RF-92): `stagger_ticks` cuenta 42 pasos y su signo es el lado del golpe. El rumbo recibe un giro de suma nula, con un desvío máximo de 20° en autos y 14° en aviones, que además se ladean hasta unos 32°. Mientras dura, el volante rinde un 60 % y el agarre del auto baja de 9 a 2. Sin corregir, el vehículo se corre unas 4 u. El contador viaja en el bloque propio para que la predicción lo repita. `stagger_percent` gradúa la fuerza.

`PowerupDef.categories` limita qué categoría recibe cada powerup. El catálogo bélico es el mismo en carrera y en batalla:

- **Ametralladora:** dispara cada 5 pasos durante 100, a 290 u/s; cada disparo es un `MissileState` sin objetivo, que apunta adonde va a estar el rival y no corrige.
- **Cañón:** un `MissileState` sin objetivo con gravedad. Cada paso baja el rumbo y conserva la rapidez, así que la trayectoria no necesita campos nuevos en la red.
- **Explosiones** (RF-100): `Damage.explode` reparte el daño del obús, la mina y la bomba según la distancia. Lo decide el servidor.
- **Napalm, humo y minas:** comparten la lista de zonas en el suelo o el aire. Las nubes de una misma cortina comparten a quién afectaron; cada mina desaparece al explotar.
- **Hacia atrás** (RF-17): `PowerupDef.aims_back` lo habilita y `MissileState.backward` hace que el misil recorra la curva en contra del sentido.
- **Contramedidas:** antes de avanzar cada proyectil ajeno que se acerca, reflejan su dirección. El proyectil queda `deflected`: recto y sin objetivo.
- **Propulsor de salto:** impulso vertical de 27 u/s, multiplicado por `speed_scale`. En el avión sube 8 u y suma el empuje a `knock_velocity`; en la nave usa 2,45 veces el impulso, porque la flotación tira hacia abajo. Los misiles cercanos que lo persiguen quedan `deflected`.
- **Pulso electromagnético y bombardeo:** los aplica solo la carrera del servidor, porque dependen de los rivales. Las bombas caen desde 40 u de altura y chocan con techos y muebles.

### 5.5.1 Batalla (RF-103 a RF-108)

- `RaceConfig` indica el modo. En batalla no hay vueltas ni controles: la partida termina cuando queda un vehículo en pie o se acaba el tiempo.
- Un desarme se cuenta a partir del hecho `WRECKED`, que ya trae el atacante. El desarmado queda eliminado y nunca pasa por `Respawn`. El puesto se ordena por supervivencia y desarmes y ocupa el lugar del puesto de carrera, así que el inventario y las probabilidades no cambian.
- La arena tiene muchos más lugares de cápsula que cápsulas activas. Al recoger una, su lugar queda vacante y el sorteo activa otro, a más de 30 u de los vehículos si puede. Usa el azar de la carrera, por lo que la partida se repite igual con la misma semilla.
- Los vehículos aparecen al azar (RF-106): al empezar, cada uno sortea un lugar de aparición libre, a más de 40 u de los demás si puede, con el azar de la carrera.
- El misil no sigue la curva: elige al rival más cercano dentro del cono y corrige su rumbo con un giro limitado.
- Los bots buscan una cápsula si tienen lugar en el inventario y, si no, atacan al rival más conveniente. Esquivan con barridos de esferas contra el escenario y salen marcha atrás si quedan trabados.
- Falta la batalla en línea: selección del modo en el backend, votación de arenas, nuevos campos en el protocolo y corrección de la predicción. Hoy se juega sin conexión contra bots.

### 5.6 Bots

- Siguen la curva de carrera y generan la misma `VehicleInput` que un jugador (RF-24).
- La nave corrige el volante según hacia dónde se mueve, frena antes y esquiva ante un misil o un obstáculo cercano, si el costado está libre de rivales y dentro de la calzada.
- Tres capas: elección de ruta, conducción con anticipación y uso de powerups mediante puntuación.
- La dificultad modifica tiempo de reacción, error de trazada, uso de atajos y calidad de decisiones, no las estadísticas.
- El ajuste de ritmo de RF-25 reduce la aceleración solicitada por el bot; nunca aumenta la velocidad máxima.
- Para RF-26, un objetivo atacado recientemente recibe menos prioridad.
- Las decisiones se calculan a 10 Hz y se reparten entre pasos; la conducción, a 60 Hz.

---

## 6. Red de carrera

### 6.1 Protocolo

| Canal | Frecuencia | Contenido |
|---|---|---|
| Entradas, no confiable | 30 paquetes/s | Las últimas 4 entradas, para tolerar pérdidas |
| Estado, no confiable | 30 paquetes/s | Los 16 vehículos, última entrada procesada y parte de los obstáculos sueltos; hasta 1.100 bytes |
| Eventos, confiable | Al ocurrir | Powerups, impactos, vueltas, votación y resultado |

El protocolo es binario, con número de versión. Una versión distinta se rechaza antes de entrar.

**Presupuesto por jugador** (estimado):

| Dirección | Cálculo | Total |
|---|---|---:|
| Descarga | (16 vehículos × 22 bytes + 14 de cabecera + 40 de transporte) × 30 | 12,2 kB/s, unos 97 kbit/s |
| Subida | (4 entradas × 6 bytes + 8 de cabecera + 40 de transporte) × 30 | 2,2 kB/s, unos 17 kbit/s |

Con 16 jugadores, el servidor envía unos 1.600 kbit/s por carrera, sin contar eventos.

**Medido el 27/12/2026** en Cocina con obstáculos sueltos (8 participantes, con eventos y transporte): bajada de 87 kbit/s y subida de 15 kbit/s por jugador; unos 700 kbit/s de salida por carrera con 8 jugadores. Incluye la compresión de ENet. **Con 16 participantes** (28/12/2026, Cocina, 8 clientes y 8 bots): bajada de 149 kbit/s y subida de 17 kbit/s por jugador; con 16 jugadores serían unos 2.400 kbit/s de salida por carrera. Con el triple de obstáculos sueltos, las correcciones visibles (más de 0,3 u) del vehículo propio pasaron de 2 a 8 por minuto, casi todas al chocar. El estado tiene un tope de 1.100 bytes, para que nunca se fragmente.

**Entrada a una carrera del backend.** La conexión usa DTLS. El GameHost genera un certificado por carrera y el backend se lo entrega a cada participante; el cliente solo acepta ese y nunca pasa a texto plano. Al entrar presenta un pase de 37 bytes: versión, carrera, asiento, vencimiento y firma HMAC-SHA256, con una clave que solo conocen el backend y ese servidor. Vence a los 2 minutos. DTLS suma unos 8 kbit/s por sentido y jugador.

**Modo directo.** El servidor también puede abrirse por dirección y puerto, sin cifrado ni pase, para desarrollo. Escucha por defecto solo en el propio equipo y no debe abrirse a internet.

### 6.2 Predicción y corrección

1. El cliente aplica su entrada de inmediato y guarda los últimos 120 pasos.
2. Al recibir un estado, lo compara con su predicción del mismo paso.
3. Si la diferencia supera el umbral (0,05 u, 0,5 u/s o 0,02 rad), parte del estado del servidor y repite las entradas pendientes.
4. La diferencia visual se absorbe en 100 a 150 ms. Si supera 5 unidades, se corrige de inmediato.

**Vehículos rivales.** En carreras, mostrar a los rivales con retraso hace que los choques parezcan injustos. Por eso se extrapolan al presente a partir de su velocidad y última entrada, con un máximo de 200 ms. El servidor decide el choque. Este es el **mayor riesgo técnico** y se valida en el MVP.

Los powerups propios muestran su efecto visual al instante; el daño espera la confirmación del servidor.

### 6.3 Desconexión

- Sin paquetes durante 3 segundos, un bot toma el vehículo (RF-34).
- El lugar se reserva durante 60 segundos. El cliente se reconecta con un pase nuevo pedido al backend.
- La reconexión envía el estado completo y luego continúa el flujo normal.
- Ante un corte breve, el cliente vuelve con el secreto aleatorio que el servidor le entregó al entrar. Con el juego reiniciado, pide un pase nuevo, que invalida ese secreto.
- En el modo directo solo existe el secreto.
- Pasados los 60 segundos, o si el jugador sale, el servidor lo informa y el bot sigue hasta el final.
- Futurebomber mostró que el plazo interno de ENet puede extenderse más de lo previsto; la detección debe usar un contador propio.

---

## 7. Backend

Una sola aplicación modular. No se justifican microservicios para el alcance de 1.0.

### 7.1 Módulos

| Módulo | Función |
|---|---|
| Identidad | Validar credenciales de Steam y Epic, emitir sesiones, vincular cuentas |
| Social | Amigos, bloqueos, denuncias y presencia |
| Grupos | Estados, códigos, invitaciones, liderazgo y chat |
| Emparejamiento | Colas, habilidad, región y asignación de servidor |
| Progresión | XP, nivel, Tornillos, desafíos, logros y pase |
| Tienda | Catálogo, órdenes, entregas y reembolsos |
| Inventario | Vehículos, cosméticos y combinaciones |
| Operación | Configuración remota, temporadas y mantenimiento |

### 7.2 Interfaz HTTP (`/v1`)

| Método y ruta | Uso |
|---|---|
| `POST /auth/steam`, `POST /auth/epic` | Iniciar sesión con la credencial de la tienda |
| `POST /auth/fake` | Iniciar sesión con la tienda de prueba; solo si está activada, nunca en producción |
| `POST /auth/refresh` | Renovar sesión |
| `POST /account/links`, `POST /account/links/confirm` | Vincular identidades (RF-68 y RF-69) |
| `POST /account/export`, `DELETE /account` | Derechos sobre los datos (RF-71) |
| `GET /profile`, `GET /inventory` | Perfil y artículos |
| `PUT /loadouts/{vehicleId}/{slot}` | Guardar combinación |
| `POST /groups`, `POST /groups/join`, `POST /groups/leave` | Grupos. Las rutas actúan sobre el grupo propio: solo puede haber uno |
| `POST /groups/start`, `POST /groups/cancel` | Buscar o empezar, y cancelar |
| `GET /matches/current`, `POST /matches/{id}/ticket` | Carrera en curso y pase de conexión o reconexión |
| `GET /friends` y rutas de solicitudes | Amigos del juego, entre tiendas |
| `GET /ws` | WebSocket |
| `GET /season`, `POST /season/rewards/{id}/claim` | Pase y recompensas |
| `GET /store`, `POST /store/orders`, `GET /store/orders` | Catálogo, compra e historial |
| `POST /store/orders/{id}/confirm`, `POST /store/orders/{id}/acknowledge` | Comprobar el pago con la tienda y marcar visto un reembolso |
| `POST /reports`, `PUT /blocks/{playerId}` | Moderación |
| `GET /leaderboards/{trackId}`, `POST /timetrials` | Contrarreloj |
| `POST /internal/matches/{id}/result` | Resultado, solo para GameHost |

Las operaciones que otorgan o cobran algo exigen una clave de idempotencia. El WebSocket transporta presencia, estado del grupo, chat, invitaciones y avance de la búsqueda.

**Implementado (etapa 5):** inicio de sesión con la tienda de prueba, renovación, perfil, inventario, catálogo y órdenes. El contrato exacto está en [`backend/README.md`](../backend/README.md).

**Implementado (etapa 6):** amigos, bloqueos, denuncias, grupos, chat, emparejamiento, carreras y WebSocket. El contrato exacto, con el GameHost y el pase, está en [`backend/SOCIAL.md`](../backend/SOCIAL.md).

### 7.3 Grupos

- El estado vive en la base. Cada cambio bloquea la fila del grupo y avisa después de confirmar. Así sobrevive a un reinicio del backend; una búsqueda en curso se cancela.
- La presencia y los límites de frecuencia viven en memoria.
- Sin WebSocket durante 10 segundos se cancela la búsqueda; a los 60, el jugador sale del grupo, salvo que siga en una carrera.
- El código tiene 6 caracteres sin símbolos ambiguos (excluye 0, O, 1 e I), generados con un generador criptográfico, y un límite de 10 intentos por minuto y jugador.
- Cada cambio incrementa un número de revisión; el cliente descarta actualizaciones viejas.

**Invitaciones.** Dentro de una misma tienda se usa su sistema de amigos, con un token de un grupo (`group:<token>`) como dato de conexión. Vence a los 5 minutos y sirve una sola vez, con cualquier privacidad del grupo. El cliente lo procesa al iniciar, lo que cubre el juego cerrado (RF-42). Entre tiendas se usa la lista de amigos propia o el código. El cliente valida el dato y nunca entra sin que el jugador acepte.

### 7.4 Emparejamiento

- Habilidad con un modelo bayesiano para varios participantes (Plackett-Luce, como OpenSkill), separada por categoría. Media inicial 25 e incertidumbre 25/3; la de un grupo es el promedio.
- El margen de habilidad empieza en 4 y crece 4 cada 10 segundos. Un grupo nunca se separa.
- Se busca primero la mejor región para todo el grupo. Pendiente: hoy hay una sola (RF-31).
- Sin lugar en el GameHost, los grupos siguen en la cola y se reintenta a los 10 segundos.
- **Abandonos (RF-36).** Cuentan los de carreras públicas en las últimas 24 horas. El primero no penaliza; con dos hay 5 minutos de espera desde el último, y con tres o más, 15.
- A los 45 segundos se inicia con bots (RF-32).
- Los bots no modifican la habilidad de los jugadores.
- Una sola instancia gestiona las colas en 1.0; se arman en cada pasada a partir de los grupos que buscan. Al necesitar más de una, la presencia pasa a Redis.

### 7.5 Datos

| Tabla | Campos principales | Restricción clave |
|---|---|---|
| `players` | id, nombre, nivel, xp, tornillos | |
| `identities` | jugador, proveedor, id externo | Único: proveedor + id externo |
| `refresh_tokens` | hash, familia, jugador, vencimiento, uso, revocación | Reusar una revoca su familia |
| `friendships`, `blocks` | jugador, otro jugador, estado | Único por par |
| `groups`, `group_members`, invitaciones y mensajes | código, líder, privacidad, revisión | Un grupo activo por jugador |
| `matches`, `match_players` | pista, posición, tiempo, abandono; región, pendiente | Único: carrera + jugador; una sola carrera activa por jugador |
| `ratings` | jugador, categoría, media, incertidumbre | Único: jugador + categoría |
| `inventory` | jugador, artículo, origen, orden, revocado | Único: jugador + artículo + origen + orden |
| `loadouts` | jugador, vehículo, ranura, contenido | Ranura de 1 a 5 |
| `seasons`, `season_progress` | jugador, temporada, xp, premium, activo | Único: jugador + temporada; un solo pase activo por jugador |
| `challenge_progress` | jugador, desafío, avance | Único: jugador + desafío |
| `currency_ledger` | jugador, variación, motivo, referencia | Único: motivo + referencia + jugador |
| `orders` | jugador, tienda, clave de idempotencia, transacción de la tienda, artículo, importe, moneda, estado | Único: jugador + clave; una sola orden abierta por jugador y artículo. El id de la orden es el que recibe la tienda |
| `reports`, `audit_log` | autor, objeto, motivo, fecha | |

El saldo de Tornillos se modifica en la misma transacción que su movimiento. Las claves únicas impiden entregas duplicadas.

---

## 8. Identidad y compras

### 8.1 Inicio de sesión

1. El adaptador de tienda obtiene una credencial temporal.
2. El backend la valida con Steam o Epic.
3. Busca o crea la cuenta y devuelve un acceso de 15 minutos y una renovación rotativa de 30 días.

Para vincular cuentas, el jugador genera un código temporal en una versión y lo confirma en la otra. El código es de un solo uso y vence a los 10 minutos. La vinculación (RF-68 y RF-69) no está implementada: necesita las dos tiendas y progreso que conservar.

### 8.2 Compras

| Paso | Steam | Epic |
|---|---|---|
| Crear orden | El backend registra la orden y llama a `InitTxn` | El backend registra la orden; el cliente abre el pago con Ecom |
| Confirmar | El usuario autoriza en Steam; el backend llama a `FinalizeTxn` | El cliente obtiene un token y el backend verifica la titularidad |
| Entregar | Tras la confirmación, en una sola transacción | Igual |
| Recuperar fallos | Consultar la orden con `QueryTxn` | Consultar los derechos al iniciar sesión |
| Reembolsos | Procesar `GetReport` cada hora | Revisar derechos al iniciar sesión y periódicamente si la API lo permite |

Steam [recomienda consultar `GetReport` al menos una vez al día](https://partner.steamgames.com/doc/features/microtransactions/implementation). Epic documenta la [verificación de titularidad mediante token](https://dev.epicgames.com/documentation/unreal-engine/commerce-interface-in-unreal-engine) para Unreal; debe confirmarse el equivalente en su API web.

**Estados de una orden:** creada → autorizada → pagada → entregada → reembolsada. También puede terminar como cancelada o fallida. Solo el backend cambia el estado. Las órdenes abiertas y los reembolsos se revisan al iniciar sesión y cada minuto.

**Conflicto detectado con RF-59.** Un paquete que descuenta artículos ya adquiridos necesita un precio distinto por jugador. En Steam el importe se define al crear la transacción. En Epic las ofertas suelen tener precio fijo configurado en el portal. Hasta confirmarlo, la solución compatible es no ofrecer un paquete a quien ya posee parte de su contenido.

### 8.3 Pase de temporada

- El calendario y las recompensas se controlan desde el backend con hora del servidor en UTC.
- Los recursos visuales se distribuyen antes en una actualización del juego; el backend solo los activa.
- El XP de una carrera se asigna al pase que el jugador tenga activo.
- Al comprar el pase se crean todas las entregas premium pendientes en una transacción (RF-52).
- **Vigencia (RF-53).** `season_progress` guarda qué pase está activo; un índice único parcial permite uno solo por jugador. Un pase premium puede activarse aunque su temporada haya terminado. Sin premium, el progreso se cierra con la temporada. Las recompensas de un pase comprado nunca se retiran del catálogo.
- **Desafíos semanales (RF-54).** Cada temporada tiene 13 tandas con fecha de apertura. Una tanda abierta sigue disponible hasta el fin de la temporada. El XP de un desafío se asigna una sola vez, con clave única por jugador y desafío.
- **Desafíos contra bots (RF-55).** Todo desafío se define con condiciones que pueden cumplirse contra bots; el backend rechaza al publicar una definición que exija rivales humanos. Las carreras de un jugador que otorgan progreso se ejecutan en un servidor de carrera, igual que las demás, para que el resultado sea confiable. Las carreras sin conexión no suman.
- **Información previa (RF-56).** `GET /season` devuelve las recompensas de ambas líneas, la fecha de cierre y la oferta. El precio se obtiene de la tienda activa. El botón de compra se habilita solo cuando se cargaron los tres datos.
- **Sin venta de niveles (RF-57).** El catálogo no tiene un tipo de artículo para niveles o XP, y la validación al publicarlo rechaza cualquier oferta que los incluya.

### 8.4 Uso sin conexión

El backend firma una copia del inventario y el cliente la verifica con una clave pública. Los récords locales se guardan en `user://`. No se envían resultados de carreras sin conexión.

---

## 9. Cliente

| Tema | Diseño |
|---|---|
| Datos de contenido | Recursos tipados con identificadores permanentes; nunca se reutiliza un id |
| Cosméticos | Piezas en puntos de anclaje y materiales con máscara de color. Presupuesto por vehículo: 15.000 triángulos y 2 materiales |
| Interfaz | Navegación completa con foco para mando; textos en archivos de traducción (es, en) |
| Controles | `InputMap` reasignable, guardado por dispositivo en `user://controls.json` (`ControlSettings`). Los valores de fábrica salen de `project.godot`. Hoy se reasignan teclado y mouse; el mando es fijo. El movimiento del mouse (RF-115) alimenta un stick virtual (`MouseStick`) que se suma a `steer` y `pitch` de `VehicleInput`: la simulación y la red no lo distinguen de un mando. El mouse se captura solo mientras se conduce |
| Cámara | Trasera con prevención de choques; alternativa elevada; movimiento ajustable. Las pistas con escena propia usan `DieCastMacroCamera` (`diecast_macro_camera.gd`): campo de 38 a 51° según la velocidad (56° con turbo) y desenfoque cercano y lejano enfocado al vehículo que se sigue. Detalle en [flujo-pistas.md](flujo-pistas.md) |
| Audio | Buses de música, motores, efectos, avisos e interfaz; máximo de 32 voces simultáneas |
| Accesibilidad | Iconos y formas además de color; subtítulos de avisos sonoros |
| Guardado | Archivo versionado con escritura temporal y reemplazo atómico |
| Contrarreloj | El récord incluye las entradas grabadas; el servidor las vuelve a simular antes de publicarlo |

La interfaz `PlatformService` define identidad, amigos, invitaciones, logros, compras y superposición. Tendrá tres implementaciones: Steam, Epic y una simulada para desarrollo y pruebas. Hoy existe solo la simulada (`platform/fake/`), que se activa con `--store=fake` o `--store=fake2` (dos tiendas distintas, para probar el crossplay) y no se incluye en las versiones exportadas. Los logros todavía no forman parte de la interfaz.

### Acabado visual (DT-08)

| Tema | Diseño |
|---|---|
| Materiales | PBR con `StandardMaterial3D` (metálico, rugosidad y normales); capa de barniz para plástico y pintura brillante |
| Detalle | Uniones, tornillos y desgaste en mapas de normales y rugosidad, no en geometría |
| Vehículos | Dos materiales: el opaco (`toy_vehicle.gdshader`), donde una máscara separa pintura, franjas y barniz y cada participante cambia solo el color, y el vidrio (`toy_glass.gdshader`). Los que tienen luces suman una superficie `Lamp` (`toy_lamp.gdshader`), con las mismas texturas. Flujo completo en [flujo-autos.md](flujo-autos.md) y [flujo-aviones.md](flujo-aviones.md) |
| Powerups y efectos | Cápsulas y armas (misil, obús, bomba, mina, impulsor, bengalas, propulsor de salto, pulso y placas) en `powerups.glb`, con color por vértice. Los efectos breves son `MultiMesh` creados al iniciar la carrera y reutilizados; mallas y materiales existen desde el inicio para no compilar sombreadores en plena carrera |
| Pantalla de carga | Antes de la primera carrera o conexión de cada sesión, y al cambiar la calidad, se dibuja una carrera oculta para compilar los sombreadores. Medido en el equipo recomendado: 6 s la primera vez en el equipo y 4 s en los arranques siguientes. Sin ella, la carrera se detenía hasta 5 s al empezar y en línea un bot tomaba el vehículo |
| Realismo de los efectos (RF-84) | Fuego y humo con texturas animadas, simuladas en Blender (`art/effects/build_flipbooks.py`), y bordes suaves contra la geometría; chispas y fuego emisivos, con luz breve sobre lo cercano; humo, polvo y restos iluminados por la escena; restos con gravedad, rebote y materiales PBR. La luz breve respeta el ajuste de destellos (RF-75). La cantidad de partículas y luces depende de la calidad gráfica |
| Iluminación | Horneada con `LightmapGI`; sondas de reflexión para plásticos y metales; en todas las pistas cubren el circuito entero y solo capturan la escena horneada (capa de dibujo 19). El sol hornea solo su luz indirecta: la directa es dinámica para que los vehículos proyecten sombra |
| Escena horneada | `tools/bake_track.ps1` convierte la geometría de la pista en una escena solo visual y la hornea. Las rampas de salto y los objetos grandes salen de `jumps.glb`. El cliente la muestra en lugar de las mallas generadas por código; las colisiones no cambian y el servidor no la incluye. Hay que repetirlo al cambiar la geometría o la luz. Con `-Track <id>` hornea una pista temática, con los modelos de su `.glb` y las texturas compartidas de `client/assets/tracks/` |
| Ajustes de imagen | `render_pipeline_fixer.gd` los aplica al cargar la pista, solo en el cliente: ACES, resplandor, niebla volumétrica, sombras del sol, agua y oclusión de los materiales. Asigna valores fijos: aplicarlo dos veces da lo mismo. La vitrina conserva su propio ambiente (AgX) |
| Agua y reflejo plano | `planar_reflection.gd` dibuja la escena desde una cámara espejo en un `SubViewport` HDR, solo mientras el agua está en pantalla. La capa de dibujo 18 excluye el agua y lo que está debajo. Las cáusticas (`caustics.gdshader`) comparten su reloj. Detalle en [flujo-pistas.md](flujo-pistas.md) |
| Profundidad de campo | Marcada en garaje, menús y resultados (vitrina `vehicle_showcase.tscn`). En carrera es leve y deja nítidas 110 unidades por delante del vehículo, para no perder legibilidad (RF-81) |
| Sensación de velocidad (RF-109) | `speed_feel.gd` calcula una intensidad continua: 0 por debajo del 35 % de la velocidad máxima, 1 en la máxima y hasta 1,5 con turbo. `speed_effects.gd` la reparte entre la cámara, los vehículos y el sonido; la simulación no cambia. El desenfoque (`motion_blur.gd`) es un `CompositorEffect` que usa el buffer de velocidad del motor: el vehículo seguido y los rivales que van a la par quedan nítidos. Dura 1/120 s sin depender de los fps, no supera el 3,5 % del alto de la imagen y se atenúa en el centro. Un corte de cámara no deja imagen barrida |
| Daño por etapas (RF-82) | La presentación lee la integridad de `VehicleState`; la simulación no cambia. Un valor de daño por vehículo controla abolladuras, pintura saltada, hollín y vidrio rajado en el sombreador (`toy_damage.gdshaderinc`), con golpes distintos según el vehículo. Las chispas y el humo del motor son partículas |

### Calidad gráfica (RF-83)

Medidos en P5 en el equipo recomendado; falta confirmarlos en el equipo mínimo. El juego empieza en Alta.

La pantalla de opciones se abre desde el menú principal y desde la pausa, donde los cambios se ven al momento. Elegir un nivel fija sombras, reflejos, antialiasing y escala de resolución; después cada uno se cambia por separado. La oclusión de contacto, la cantidad de partículas, la niebla, el reflejo del agua, el filtro de sombras, la dispersión bajo la superficie, el rebote de luz en pantalla y el desenfoque macro siguen al nivel. Los destellos (RF-75) se ajustan aparte: 0, 50 o 100 %, y atenúan la luz de las explosiones; en Baja no hay esa luz. El efecto de velocidad (RF-109) también se ajusta aparte: 0, 50 o 100 %, y gradúa el desenfoque de movimiento, la vibración y la apertura del campo de visión; las partículas y el aire caliente siguen al nivel. Todo se guarda en `user://options.json`; un archivo dañado o de otra versión da los valores iniciales.

| Ajuste | Baja | Media | Alta |
|---|---|---|---|
| Sombras dinámicas | 1024 px | 2048 px | 4096 px |
| Reflejos | Sondas por zona (Básicos) | Sondas por zona (Básicos) | Sondas por zona y reflejos en pantalla (Completos) |
| Antialiasing | FXAA | MSAA 2x | MSAA 4x |
| Escala de resolución | 75 % | 100 % | 100 % |
| Oclusión de contacto (SSAO) | No | Sí | Sí |
| Rebote de luz en pantalla (SSIL) | No | No | Sí |
| Desenfoque de la cámara macro | No | Sí | Sí |
| Desenfoque de movimiento | No | 5 muestras | 8 muestras |
| Aire caliente detrás de las naves | No | No | Sí |
| Filtro de sombras suaves | Bajo | Medio | Alto |
| Niebla volumétrica | No | No | Sí |
| Reflejo plano del agua | No (sondas) | 50 % de la resolución | 100 % |
| Dispersión bajo la superficie | No | Media | Alta |
| GPU por fotograma a 1080p, salida de Cocina con 8 autos (mediana) | 2,0 ms | 4,3 ms | 7,0 ms |
| Memoria de video | 1.054 MB | 1.232 MB | 1.419 MB |

Con las sondas en todo el circuito, el techo y 16 autos, la Cocina suma entre 0,4 y 0,6 ms de GPU en Alta (de 8,2 a 8,6 ms y de 8,8 a 9,4 ms en dos mediciones); en Baja y Media la diferencia queda dentro del ruido, y la memoria no cambia. Medido el 29/12/2026 con otros procesos en marcha. En las pistas temáticas (Patio, Hospital y Habitación, tres puntos de cada una) la diferencia media es de 0,1 a 0,3 ms.

Con la cámara macro, SSIL y la penumbra más ancha, la Cocina con 16 autos usa 9,4 ms de GPU (mediana) y 14,0 ms (p99) en Alta, y 2,2 ms en Baja, en los primeros 16 segundos de carrera; aviones, 8,2 ms, y naves, 9,5 ms. En una medición de un minuto, Alta pasó de 6,4 a 8,6 ms. Medido el 29/12/2026 en el equipo recomendado.

Con la misma cámara y los mismos materiales en los otros once ambientes, 16 autos en Alta usan de 4,9 a 6,1 ms de GPU (mediana) al aire libre y de 6,7 a 7,5 ms en interiores, con un p99 de hasta 10,6 ms. Antes eran de 4,0 a 5,6 y de 4,5 a 4,8 ms. Medido el 30/12/2026 en el equipo recomendado, en los primeros 15 segundos de carrera. Aviones y naves, medidos en Parque, Escuela y Sala de juguetes: de 5,8 a 7,0 ms. Volar dentro de una estela de humo llegaba a 54 ms, porque cada bocanada calculaba todas las luces; con su propio sombreador sin luces (`fx_trail.gdshader`) el pico es de 11,6 ms.

Los efectos de velocidad suman en Alta, con 16 vehículos en la Cocina, de 1,1 a 1,4 ms de GPU (mediana): 10,6 ms en autos, 9,0 en aviones y 10,2 en naves, con un p99 de hasta 15,6 ms. En CPU suman unos 0,45 ms de dibujo. Medido el 31/12/2026 en el equipo recomendado, durante 16 segundos.

Antes de las correcciones visuales, la misma medición de 8 segundos daba 1,5, 2,8 y 3,8 ms de GPU, y 1.009, 1.129 y 1.262 MB.

El equipo mínimo apunta a Baja y el recomendado a Alta. La iluminación horneada es la misma en los tres niveles. Ningún nivel oculta rivales, cápsulas ni peligros.

### Rendimiento

| Recurso | Objetivo a 1080p |
|---|---|
| Fotograma en equipo recomendado | 16,6 ms (60 FPS) |
| Fotograma en equipo mínimo | 33,3 ms (30 FPS) |
| Simulación con 16 vehículos | Hasta 5 ms, incluida la corrección |
| Memoria del juego | Hasta 4 GB de RAM y 3 GB de video |
| Instalación | Hasta 8 GB |

| Equipo provisional | Procesador | Gráficos | RAM |
|---|---|---|---:|
| Recomendado | Ryzen 5 5600G | RTX 3060 | 16 GB |
| Mínimo | Ryzen 3 3100 | GTX 1050 Ti | 8 GB |

El recomendado se basa en el equipo de desarrollo disponible. El mínimo es una hipótesis: requiere prueba en hardware equivalente antes de publicarlo.

Se usan iluminación horneada, sombras dinámicas solo para vehículos y objetos cercanos, instancias para objetos repetidos y niveles de detalle. **Costo de un paso con 16 bots** (28/12/2026, Cocina, equipo recomendado, sin otra carga): 3,2 ms en autos, 2,9 en aviones y 3,6 en naves, con 326 cápsulas y 163 obstáculos sueltos; el peor 1 %, 4,5 ms. Con 8 eran 1,8 ms. El giro de la pista que consultan los bots está precalculado (`TrackDefinition.bend_at`) y los choques descartan primero a los vehículos lejanos.

Si GDScript supera el presupuesto de simulación, se migra a C++ (GDExtension) únicamente la función medida como costosa.

---

## 10. Infraestructura

### 10.1 Capacidad

Medición previa en Futurebomber (24/12/2026): cada partida usó de 16 a 17 % de un núcleo y unos 73 MB en el VPS. Con seis partidas simultáneas aparecieron picos por encima del tiempo de un paso. Toybolt tiene física y mapas distintos, por lo que esos números son una referencia, no una previsión.

| Parámetro | Valor de planificación |
|---|---|
| Presupuesto por carrera de 16 | 40 % de un núcleo y 150 MB (medido el 28/12/2026 en el equipo recomendado: 39 % y 119 MB) |
| Carreras por núcleo | 2, dejando margen |
| 100 carreras simultáneas (hasta 1.600 jugadores) | 50 núcleos y 15 GB de RAM |

Las carreras de un jugador que otorgan progreso (sección 8.3) también ocupan un proceso cada una. En el caso extremo, 100 carreras equivalen a solo 100 jugadores.

### 10.2 Requisitos de los servidores

Estimación previa a P4. Si una carrera consume más de lo previsto, las vCPU aumentan en la misma proporción.

**Servidor de carreras (GameHost), total por región**

| Carreras simultáneas | Jugadores, con carreras llenas | vCPU dedicadas | RAM | Salida en pico | Tráfico mensual |
|---:|---:|---:|---:|---:|---:|
| 10 (MVP) | 160 | 6 | 8 GB | 16 Mbit/s | 1,6 TB |
| 30 | 480 | 16 | 16 GB | 48 Mbit/s | 4,7 TB |
| 100 | 1.600 | 50 a 52 | 32 GB | 160 Mbit/s | 15,8 TB |

- La salida usa el presupuesto de la sección 6.1, sin contar eventos. El tráfico mensual supone un uso medio del 30 % del pico.
- La CPU es el recurso limitante. Se requieren vCPU dedicadas, preferentemente de alta frecuencia; las compartidas pueden causar pasos de más de 16,6 ms.
- Linux x64, puertos UDP abiertos y protección contra ataques de saturación. No necesita GPU.
- **Almacenamiento:** SSD de 40 GB, con un mínimo de 20 GB. No depende de la cantidad de jugadores.

| Uso del disco | Espacio estimado |
|---|---:|
| Linux y Docker | 5 a 8 GB |
| 2 o 3 versiones del servidor durante una actualización | 2 a 3 GB |
| Registros, con rotación y tamaño máximo | 2 a 5 GB |
| **Total** | **9 a 16 GB** |

La estimación de disco supone que el servidor se exporta sin texturas, audio ni iluminación horneada, con hasta 1 GB por versión. La máquina no guarda datos permanentes: se reconstruye desde la imagen y no requiere copias de seguridad.

**Backend y PostgreSQL**

| Etapa | vCPU | RAM | SSD |
|---|---:|---:|---:|
| MVP | 2 | 4 GB | 80 GB |
| 1.0 | 4 | 8 GB | 160 GB |

Son valores iniciales sin medición, a confirmar con la prueba de carga de la beta. Las copias de seguridad se guardan fuera de esta máquina.

**Contratación:** no se necesita hasta la etapa 4. Se empieza con el tamaño del MVP, por hora o por mes, y la 1.0 se dimensiona con el resultado de P4.

### 10.3 Regiones

En esas pruebas, desde Argentina se midieron 50 ms hasta São Paulo, 180 ms hasta Virginia y 250 ms hasta el VPS en Alemania. Solo São Paulo cumple el objetivo de 120 ms para ese jugador.

- **MVP:** São Paulo.
- **1.0:** São Paulo, este de Estados Unidos y Europa. Se amplía según la ubicación de los jugadores.

Las carreras deben ejecutarse en una máquina distinta de la base de datos.

### 10.4 Entornos y entrega

| Entorno | Tiendas | Datos |
|---|---|---|
| Local | Simulada | Descartables |
| Pruebas | Modo de prueba de Steam y Epic | Separados |
| Producción | Reales | Copia diaria y recuperación a un momento dado |

Cada cambio ejecuta formato, pruebas y exportación. Una versión etiquetada genera el cliente de Steam, el cliente de Epic, el servidor Linux y la imagen del backend con el **mismo número de protocolo**.

**Actualizaciones:** se despliega el servidor nuevo junto al anterior, se publican ambas tiendas y se retira el viejo cuando terminan sus carreras. Como las tiendas pueden no publicar a la vez, el emparejamiento separa a los jugadores por versión de protocolo durante la transición.

### 10.5 Observación

- Registros estructurados con id de carrera y jugador interno, sin credenciales ni datos personales.
- Métricas: duración del paso (percentil 99), pérdida, latencia, correcciones, tiempo de búsqueda, bots por carrera, órdenes sin entregar y errores.
- Alertas: órdenes pagadas sin entregar por más de 5 minutos, paso del servidor superior a 16,6 ms sostenido, y GameHost sin capacidad.
- Informes de cierres inesperados del cliente, con consentimiento cuando corresponda.

---

## 11. Seguridad y privacidad

| Riesgo | Control |
|---|---|
| Cliente modificado | El servidor calcula movimiento e impactos; el cliente solo envía entradas |
| Exceso de entradas | Límite por paso y descarte de duplicados |
| Suplantación en una carrera | Pase firmado, de un solo jugador y con vencimiento; DTLS con un certificado por carrera |
| Resultado falso | Clave interna del GameHost y red interna |
| Compra falsa o repetida | Validación con la tienda, idempotencia y claves únicas |
| Ataque de saturación | Protección del proveedor, límites por IP y direcciones entregadas solo a participantes |
| Filtración de secretos | Variables de entorno o gestor de secretos; nunca en el cliente ni en el repositorio |
| Abuso en el chat | Filtro, límite de frecuencia, bloqueo y denuncia |

**Anti-trampas.** La autoridad del servidor alcanza para 1.0. Easy Anti-Cheat [es gratuito para desarrolladores](https://easy.ac/), pero se evalúa antes de la clasificatoria porque su integración con Godot no está verificada.

**Datos personales.** Se guardan el id de tienda, el nombre visible y la actividad del juego. No se solicita correo electrónico. El chat se conserva 30 días solo para atender denuncias. Al eliminar una cuenta, las órdenes se mantienen disociadas durante el plazo contable aplicable. El tratamiento de menores requiere revisión legal antes de la beta.

---

## 12. Pruebas

| Nivel | Cobertura |
|---|---|
| Unidad | Powerups, probabilidades, puntuación, progresión y estados de órdenes |
| Simulación | 100 carreras headless por pista con 15 bots, sin atascos permanentes |
| Balance | Tiempo medio por categoría; el modo mixto se bloquea si supera 3 % |
| Contrato | Las mismas muestras de protocolo se leen en cliente y servidor |
| Red | 120 ms y 2 % de pérdida simulados; reconexión a los 5, 30 y 59 segundos |
| Integración | API con PostgreSQL real en contenedor y tiendas simuladas |
| Compras | Interrupción en cada paso, repetición de avisos y reembolso |
| Tienda de prueba | `tools/store_test.ps1`: el cliente contra el backend real, con inicio de sesión, invitación, compra, cancelación, compra interrumpida y reembolso |
| Entre tiendas (prueba) | `tools/social_test.ps1`: un jugador de cada tienda de prueba en el mismo grupo y carrera, reconexión con pase nuevo, búsqueda pública con bots, amigos, chat y bloqueos |
| Extremo a extremo | Un cliente de Steam y otro de Epic en el mismo grupo y carrera |
| Rendimiento | Recorrido fijo por pista en equipo mínimo y recomendado |
| Manual | Mando, accesibilidad, traducciones y sensación de manejo |

El balance entre bots detecta desvíos, pero el margen de 3 % debe confirmarse con jugadores, como exige la especificación funcional.

**Resultado de las simulaciones en Cocina (27/12/2026)**

`tools/simulate.ps1 -Races 40`, semillas 1 a 40 por categoría, 8 bots en Normal y 3 vueltas, con la pista de 4.503 u, 60 u/s, choques con daño, obstáculos sueltos y los tres saltos. Para cerrar el criterio de aceptación 2 de la especificación funcional falta repetirlo con 100 por categoría.

| | Autos | Aviones |
|---|---|---|
| Carreras completas | 40 de 40 | 40 de 40 |
| Vehículos sin terminar | 0 | 0 |
| Reapariciones por atasco o caída | 0 | 0 |
| Desarmes por vehículo y carrera | 1,2 | 0,8 |
| Tiempo medio del ganador | 246,9 s | 228,8 s |
| Victorias saliendo 1.º o 2.º | 50 % | 75 % |
| Victorias por arquetipo (ligero, equilibrado, pesado, ágil) | 38, 10, 25 y 28 % | 43, 23, 10 y 25 % |

Los autos tardan un 8 % más que los aviones, en carreras de una sola categoría. Supera el margen del 3 % que exige el modo mixto (especificación funcional, 4.3), que todavía no se ofrece.

Con los ocho modelos distintos (cuatro por categoría) el dibujo no cambió: 4,1 ms de GPU antes y después en la misma medición de autos, con 1,26 GB de video. El volumen de choque tampoco, así que estos resultados siguen valiendo.

**Naves (27/12/2026):** 12 carreras, semillas 900 a 911, con los doce powerups. Todas completas, sin atascos ni caídas; tiempo medio del ganador, 238,0 s, entre autos (248,5 s) y aviones (230,6 s) medidos con los mismos powerups en 4 carreras cada uno. Desarmes por vehículo y carrera: 1,4. Victorias: ligero 4, equilibrado 2, pesado 3 y ágil 3. El equilibrado tiene el peor puesto medio (5,6).

En red, con 60 ms por sentido y 2 % de pérdida, las naves tienen de 24 a 35 correcciones visibles por minuto y los autos 16, casi todas con un rival cerca.

Dibujo en calidad Alta a 1080p en el equipo recomendado, carrera normal, con las correcciones visuales: fotograma de 6,7 ms en autos (p99 9,1 ms) y 6,3 ms en aviones (p99 7,6 ms), con hasta 1,6 GB de video. Son mediciones tomadas justo antes del último ajuste de exposición y energía de los faros, que no agrega trabajo a la GPU. Paso del servidor: 2,2 ms de media y 4,1 ms en el p99.

---

## 13. Pruebas técnicas previas

Cada prueba responde una pregunta que puede cambiar el diseño. Se hacen antes de producir contenido.

| # | Pregunta | Resultado aceptable | Si falla |
|---|---|---|---|
| P1 | ¿Son divertidos y controlables el auto y el avión? | Los participantes completan una vuelta sin ayuda y quieren repetir | Simplificar el vuelo a altura asistida |
| P2 | ¿Los choques en línea se sienten justos con 120 ms? | Sin saltos visibles frecuentes con 8 vehículos | Reducir la fuerza de los choques o volverlos parcialmente visuales |
| P3 | ¿Funcionan la superposición y el pago de ambas tiendas con Godot 4.7.2? | Inicio de sesión, invitación y compra de prueba completos | Cambiar de API gráfica o desarrollar el adaptador propio |
| P4 | ¿Cuánto consume una carrera en el servidor? | Hasta 25 % de un núcleo, sin pasos sostenidos por encima de 16,6 ms | Optimizar o migrar la parte costosa a C++ |
| P5 | ¿Se logra el acabado de juguete realista con Godot? | Un vehículo y un sector de Cocina terminados cumplen los objetivos de rendimiento y RF-79 a RF-81 | Simplificar el acabado o reconsiderar DT-01 |

P3 requiere cuentas de desarrollador en Steam y Epic.

**Estado**

| # | Resultado |
|---|---|
| P1 | Aprobada el 26/12/2026 por el responsable del proyecto, tras probar el juego. Falta repetirla con otros participantes antes del cierre del MVP |
| P2 | Aprobada el 26/12/2026 por el responsable del proyecto: con 120 ms simulados, los choques se sienten bien. Falta repetirla con otros participantes, y en especial con aviones, antes del cierre del MVP. Mediciones: con 120 ms y 2 % de pérdida casi no hay saltos (0,02 por minuto y vehículo como máximo). En contacto continuo hay unas 2,5 correcciones visibles por segundo, de menos de 1 u. En carrera normal, los aviones tuvieron de 8 a 57 por minuto según la corrida, siempre con un rival a menos de 5 u; el objetivo era menos de 5 |
| P3 | Pendiente. El flujo completo (inicio de sesión, invitación y compra) funciona con la tienda de prueba desde el 27/12/2026, pero eso no valida la superposición real ni la compatibilidad de los SDK con Godot. Faltan las cuentas de desarrollador |
| P4 | Aprobada el 26/12/2026 en un contenedor Linux local: 9 % de un núcleo y 49 MB con una carrera de 8 clientes; 13,5 % con cuatro carreras a la vez. Falta repetirla en el servidor contratado |
| P5 | Aprobada el 27/12/2026 por el responsable del proyecto. Un auto (14.622 triángulos, 1 material) y la recta de salida de Cocina terminados; el resto de la pista usa los mismos materiales y luz horneada. En una vuelta completa a 1080p en calidad Alta, en el equipo recomendado: fotograma de 3,5 ms (p99 4,6 ms) frente al objetivo de 16,6 ms, y 1,2 GB de video frente a 3 GB. Cápsulas, powerups y efectos se terminaron después, el mismo día, sin cambiar el tiempo de fotograma (3,7 ms antes y después en la misma medición). Con los efectos realistas y el daño por etapas: 3,8 ms en carrera normal y 4,2 ms con los 8 vehículos muy dañados (p99 5,3 ms), con 1,2 GB de video. Falta medir en el equipo mínimo |

---

## 14. Plan de implementación

| Etapa | Entrega | Verificación |
|---|---|---|
| 1. Base | Repositorio, proyecto Godot, integración continua y simulación separada | Una carrera vacía corre en modo headless |
| 2. Manejo | Auto y avión en una pista de prueba | P1 |
| 3. Carrera | Cocina, vueltas, 4 powerups y bots Normal | 100 simulaciones sin atascos y P5 |
| 4. Red | Servidor dedicado, predicción y reconexión | P2 y P4 |
| 5. Tiendas | Adaptadores y backend de identidad | P3 |
| **Cierre del MVP** | Decidir si se continúa | Condición de la fase MVP funcional |
| 6. Social | Grupos, invitaciones y emparejamiento | Prueba entre tiendas |
| 7. Contenido | Categoría espacial, resto de vehículos, powerups y pistas | Validador y balance |
| 8. Economía | Progresión, tienda y pase | Pruebas de compra |
| 9. Beta | Carga, accesibilidad, traducciones y corrección | Criterios de aceptación funcionales |

**Estado de la etapa 5 (27/12/2026):** backend de identidad, órdenes e inventario, y cliente, terminados con la tienda de prueba. Faltan los adaptadores de Steam y Epic, la vinculación de cuentas y P3.

**Estado de la etapa 6 (27/12/2026):** grupos, amigos, chat, invitaciones, emparejamiento, GameHost y carreras con pase y DTLS, terminados con dos tiendas de prueba. Un jugador de cada una comparte grupo y carrera, y vuelve a entrar con un pase nuevo. Faltan:

- Repetir la prueba con Steam y Epic, tras P3.
- Regiones por latencia (RF-31) y votación de pista (RF-33): hoy hay una región y una pista.
- En privadas, dificultad de los bots y powerups (RF-37).
- Frases y emoticones en públicas (RF-47).
- Empaquetar el GameHost para producción. Si se cierra de golpe, sus servidores siguen hasta terminar la carrera.

**Estado de la etapa 7 (27/12/2026):** terminados los cuatro autos, los cuatro aviones y las cuatro naves, uno por arquetipo, los doce powerups y los ataques hacia atrás (RF-17). Faltan:

- Atajos y rutas alternativas (RF-08) y peligros ambientales (RF-09), en todas las pistas.
- Desbloqueo de los vehículos no equilibrados (RF-04), que depende de la progresión de la etapa 8. Hoy están todos disponibles.

La etapa 5 no forma parte del MVP funcional. Se adelanta la prueba P3 porque un fallo obligaría a revisar DT-01.

---

## 15. Trazabilidad

| Requisitos | Secciones |
|---|---|
| RF-01 a RF-06 | 5.3, 7.1 |
| RF-07 a RF-13 | 5.2, 5.4 |
| RF-14 a RF-20 | 5.5, 6.2 |
| RF-21 a RF-28 | 5.6, 8.4, 9 |
| RF-29 a RF-37 | 6, 7.4, 10 |
| RF-38 a RF-46 | 7.3 |
| RF-47 a RF-51 | 7.1, 11 |
| RF-52 a RF-57 | 8.3 |
| RF-58 a RF-61 | 8.2, 9 |
| RF-62 a RF-66 | 8.2 |
| RF-67 a RF-71 | 7.2, 8.1, 11 |
| RF-72 a RF-78 | 9 |
| RF-79 a RF-84 | 9, 13 |
| RF-92 a RF-94, RF-100 | 5.5 |
| RF-101 a RF-108 | 5.4.3, 5.5.1 |
| RF-109 | 9 |
| RF-110 a RF-113 | 5.4.2 |
| RF-114, RF-115 | 9 |
| RF-116, RF-117 | 5.3 |

---

## 16. Decisiones pendientes

| # | Tema | Propuesta |
|---|---|---|
| 1 | Motor | Confirmar Godot después de P1 a P5 |
| 2 | Proveedor y presupuesto de servidores | Comparar precios en São Paulo para los tamaños de la sección 10.2, ajustados con el consumo medido en P4 |
| 3 | Precio de paquetes en Epic | Confirmar en el portal; ajustar RF-59 si es fijo |
| 4 | Compras visibles en ambas tiendas | Confirmar los términos antes de implementar la vinculación |
| 5 | Equipo mínimo | Medir en hardware real |
| 6 | Pantalla dividida | Fuera de 1.0; no se diseña soporte anticipado |
