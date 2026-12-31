# Toybolt: dirección visual

| | |
|---|---|
| Versión | 0.11 (borrador para revisión) |
| Fecha | 30/12/2026 |
| Documentos base | [Especificación funcional](especificacion-funcional.md) (RF-79 a RF-84), [especificación técnica](especificacion-tecnica.md) (DT-08) |

Define la paleta y las referencias del acabado **juguete realista**. Los colores son puntos de partida: se confirman con la prueba P5.

![Lámina de la paleta](paleta.svg)

---

## 1. Regla principal

**Escenario apagado, juguetes saturados.** El color intenso se reserva para lo que el jugador debe seguir con la vista.

| Capa | Saturación (HSV) | Uso |
|---|---|---|
| Escenario | Hasta 50 % en superficies grandes | Paredes, pisos, muebles, objetos cotidianos |
| Vehículos | 75 % o más, salvo violeta, turquesa y blanco | Carrocerías |
| Señales de juego | Colores de la sección 3 | Powerups, peligros y avisos |

Un objeto del escenario puede superar el 50 % si es pequeño y no está junto a la línea de carrera.

---

## 2. Vehículos

| Color | Hex | Material sugerido |
|---|---|---|
| Rojo | `#AD0D13` | Metal pintado |
| Azul | `#2048BD` | Metal pintado |
| Amarillo | `#FFD714` | Plástico brillante |
| Verde | `#25945C` | Plástico brillante |
| Naranja | `#FD9926` | Plástico brillante |
| Violeta | `#522471` | Metal pintado |
| Turquesa | `#30C0C7` | Plástico brillante |
| Blanco | `#F5F3ED` | Metal pintado |

Son también los 8 colores de participante en el minimapa y la tabla de posiciones, siempre acompañados del número (RF-74). El portón, el techo, el alerón y los paragolpes llevan el color de la carrocería, para reconocer al rival desde atrás. La franja doble del capó, el techo y el portón es crema, o tinta en los autos blanco y amarillo. En el avión llevan el color del participante el fuselaje, las alas y la cola; las puntas de ala son siempre roja a la izquierda y verde a la derecha, para leer el alabeo. En la nave lo llevan todo el casco, las aletas y los contenedores, y las luces de los costados siguen la misma regla de rojo y verde. Las piezas comunes usan goma `#1C1C1E`, cromo `#C9CCD1`, plástico negro `#232427` y plástico gris `#6E747C`.

---

## 3. Señales de juego

Cada tipo tiene un color **y** una forma. El color nunca es el único dato (RF-74).

| Tipo | Hex | Forma del icono |
|---|---|---|
| Ataque | `#DA2A11` | Triángulo |
| Defensa | `#146ACB` | Escudo |
| Movilidad | `#F7C019` | Doble flecha |
| Trampa | `#571F69` | Rombo |
| Especial | `#F7F5F0` | Estrella |
| Reparación | `#54BAA6` | Cruz |

- La cápsula de powerup es de máquina expendedora: mitad superior transparente, mitad inferior tinta y aro crema. Adentro lleva un papel plegado, porque su contenido se decide al recogerla. La mitad tinta la recorta sobre los fondos claros (RF-81). La de reparación usa su color y su cruz.
- Las armas son bélicas, a la escala del vehículo: metal pintado en verde oliva y gris mate, franjas amarillas de peligro, latón y cobre. No llevan marcas ni insignias reales ni copian un arma concreta.
- La mina lleva un LED rojo que titila y la bomba marca en rojo el lugar donde va a caer, para poder esquivarlas (RF-81).
- Los iconos llevan contorno crema `#F6EFE0` sobre fondos oscuros y contorno tinta `#1B2430` sobre fondos claros. La trampa lo necesita siempre en el HUD.
- Los peligros del escenario se anuncian con franjas amarillas `#F7C019` y tinta `#1B2430`.

---

## 4. Escenarios

Cada escenario usa tres colores dominantes y una luz propia, para reconocerlo de un vistazo.

| Escenario | Base | Secundario | Acento | Luz |
|---|---|---|---|---|
| Cocina | Crema `#E8E2D6` | Madera `#B98A5E` | Azulejo `#A9BCC9` | Mañana cálida por la ventana, 4.500 K |
| Habitación | Azul gris `#A8B8BD` | Madera clara `#D9C9A8` | Terracota `#C58F6A` | Tarde con velador, 3.200 K |
| Hospital | Blanco verdoso `#E4E8E6` | Verde agua `#C7D8D2` | Acero `#9BA1A3` | Tubos fluorescentes, 5.500 K |
| Barco | Blanco roto `#D8CBB8` | Teca `#A9825C` | Azul mar `#6F8796` | Sol alto y reflejo del agua, 6.000 K |
| Parque | Verde seco `#7F9462` | Tierra `#8A6B4D` | Hoja seca `#C2B59B` | Sol filtrado por árboles, 5.200 K |
| Plaza | Piedra `#B5A48C` | Adoquín `#A7A9A4` | Bronce verdoso `#8FA59A` | Mediodía, 5.600 K |
| Patio con jardín | Césped `#8B9A68` | Cemento `#CFC6B4` | Ladrillo `#B07F68` | Atardecer, 3.800 K |
| Escuela | Beige `#D8CFB8` | Madera miel `#C9A66B` | Verde pizarra `#4F6B5C` | Mañana por los ventanales, 5.000 K |
| Sala de juguetes | Crema `#E0D2B6` | Abedul `#D3BC92` | Menta `#A3B7A4` | Tarde suave, 4.800 K |
| Camping | Verde musgo `#78824C` | Tierra `#86694C` | Lona `#C79A62` | Atardecer con fogón, 3.600 K |
| Vereda | Baldosa `#B7AB97` | Asfalto `#7E7F80` | Rojo toldo `#B0503C` | Mañana de sol, 5.000 K |
| Finca | Pasto `#8A9150` | Heno `#CDA95C` | Rojo galpón `#9C4A38` | Tarde dorada, 4.300 K |

**Recorrido virtual (RF-85).** En los escenarios de superficies claras la opacidad sube: 1,4 veces en la Cocina y hasta 1,8 en el Barco. La pista no está pintada ni construida: es una proyección transparente sobre el piso, la mesa y la mesada, que se ven a través de ella. Lleva relleno celeste `#1FA2E0` al 19 %, borde `#7FE9FF` con un halo azul `#0B4F86` que lo separa de las superficies claras, y franjas en punta que avanzan en el sentido de la carrera. Las curvas fuertes tienen flechas y las rampas terminan en un borde amarillo. Los puentes, las rampas y el repasador siguen siendo objetos reales, con la guía encima.

**Saltos.** Las rampas y sus recepciones son piezas de plástico naranja apagado `#B9683F`, con huellas de goma, rayones a lo largo y polvo en los bordes. Lo que se salta es un objeto del escenario: en la Cocina, un repasador, una fuente con agua o una tabla. Los objetos grandes de alrededor (tostadora, pava, frascos, jarra) van a tamaño real y lejos de la calzada: dan la escala sin tapar la carrera. Detalle en [flujo-pistas.md](flujo-pistas.md).

**Luz de la Cocina.** A la mañana por la ventana se suman lámparas cálidas: tiras bajo las alacenas (2.700 K) y la colgante de la mesa (3.000 K). El sol manda: marca sombras bajo los autos y los objetos, y el relleno es bajo. El techo es crema, con molduras y un plafón encendido, y se refleja en las carrocerías.

**Luz de los demás escenarios.** Sigue el mismo criterio: el sol manda, el relleno es bajo y los autos reflejan el lugar por el que pasan, en todo el circuito.

**Imagen de carrera.** Tonos ACES con exposición 0,85 y blanco 6: con más exposición, la mesada al sol lava la guía (RF-85). El resplandor queda reservado para lo que emite luz (ventana, lámparas, faros, fuego): una carrocería o una mesa iluminada no debe brillar. La niebla es apenas visible y cálida, y nunca tapa rivales ni curvas (RF-81).

**Cámara macro.** En todos los escenarios, la carrera se ve como una foto de cerca de una miniatura: campo angosto (38 a 51° según la velocidad, 56° con turbo), con el auto, los rivales y la calzada por delante nítidos. Solo el fondo lejano se ablanda, apenas.

**Agua de la fuente.** Mirada de frente deja ver el fondo de acero con cáusticas suaves que se mueven; mirada de canto refleja la cocina y a los autos que saltan. Las cáusticas son curvas y tenues: si las líneas son rectas o muy marcadas, parece vidrio rajado.

---

## 5. Interfaz

| Uso | Hex | Contraste |
|---|---|---|
| Fondo (tinta) | `#1B2430` | |
| Texto y paneles claros (crema) | `#F6EFE0` | 13,7:1 sobre tinta |
| Acción principal (amarillo) | `#FFC91F` | 10,2:1 con texto tinta |
| Texto secundario | `#A9B4C0` | 7,4:1 sobre tinta |
| Error | `#FF6B57` | 5,6:1 sobre tinta |
| Confirmación | `#4CC98F` | 7,5:1 sobre tinta |

---

## 6. Materiales

Valores iniciales de `StandardMaterial3D`.

| Material | Metálico | Rugosidad | Barniz |
|---|---:|---:|---:|
| Plástico brillante | 0 | 0,30 | 0,3 |
| Metal pintado | 0 | 0,35 | 0,8 |
| Metal pintado con escamas (vehículos) | 0,3 | 0,35 | 1,0 |
| Esmalte liso (vehículos en colores de plástico) | 0 | 0,35 | 0,7 |
| Cromo | 1 | 0,12 | 0 |
| Plástico usado de las rampas | 0 | 0,26 a 0,75 | 0,25 |
| Goma | 0 | 0,85 | 0 |
| Madera barnizada (escenario; barniz con rugosidad 0,5 para que el sol no deje una mancha) | 0 | 0,45 | 0,2 |

Los autos rojo, azul, violeta y blanco llevan escamas de metal muy sutiles, como una miniatura de colección; los valores están en [flujo-autos.md](flujo-autos.md). El resto del metal pintado no es metálico en la superficie: solo muestra metal donde la pintura saltó. El desgaste es de **uso leve**, sin cubrir más del 10 % del vehículo. El auto actual es de colección: tiene pelos de lustrado, polvo en las uniones y huellas en los vidrios, casi sin pintura saltada.

- **Luz de borde:** 0,25, teñida al 60 % con el color de la pintura. Separa la silueta del fondo sin dibujar un contorno.
- **Faros, luces traseras y baliza:** plástico translúcido encendido, con emisión 1,3 y dispersión bajo la superficie. Más energía quema el rojo y el ámbar hacia el blanco. Se apagan con daño alto.
- **Toberas de las naves:** brillo ámbar sin iluminación, que crece con el empuje. No usan los colores de señal de la sección 3.
- **Dispersión bajo la superficie:** solo en esas luces, la naranja y el terrón de azúcar. Nunca en carrocerías, fuselajes, metal ni madera.

---

## 7. Referencias

Sirven para comunicar una intención. No se copian modelos, marcas, logotipos ni diseños reconocibles.

**Vehículos con base real.** Cada vehículo toma de un tipo real las proporciones y la función, no el diseño:

- La base es una clase de vehículo (buggy de playa, biplano de escuela), no un modelo que haya que reproducir.
- Se cambian al menos seis rasgos reconocibles, entre ellos el frente, las luces, la cola y la línea de ventanillas.
- Sin nombres, emblemas, parrillas características, libreas, escarapelas ni tipografías de una marca o fuerza aérea. Los textos son inventados.
- Los cambios se anotan en los flujos de [autos](flujo-autos.md), [aviones](flujo-aviones.md) y [naves](flujo-naves.md), y en el [registro de arte](registro-arte.md).

Estas reglas reducen el riesgo, pero no reemplazan una revisión legal antes de publicar.

### Juegos

| Referencia | Qué tomar | Qué evitar |
|---|---|---|
| [Hot Wheels Unleashed 2](https://store.steampowered.com/app/2051120/) | Lectura de plástico, metal y pintura en autos de juguete | Pista naranja, autos y marca de Mattel |
| [Re-Volt](https://store.steampowered.com/app/287310/) | Lugares cotidianos convertidos en circuitos | Su calidad gráfica, propia de su época |
| [Grounded](https://store.steampowered.com/app/962130/) | Sensación de ser diminuto en un patio | Densidad de vegetación que tape la pista |
| [It Takes Two](https://store.steampowered.com/app/1426210/) | Objetos domésticos como arquitectura, con color legible | Deformación caricaturesca |
| [Tinykin](https://store.steampowered.com/app/1599020/) | Recorridos verticales por una casa | Personajes en 2D |

### Fotografía y objetos reales

| Referencia | Qué observar |
|---|---|
| Autos y aviones de metal a escala, fotografiados de cerca | Uniones, remaches, espesor de pintura y calcomanías imperfectas |
| Juguetes de hojalata y de plástico inyectado | Líneas de molde, puntos de inyección y brillo |
| Fotografía de producto de juguetes | Luz principal amplia con reflejos suaves |
| Cocina real a 5 cm de altura | Migas, juntas de azulejo, vetas y reflejos rasantes |

Conviene fotografiar una cocina y juguetes propios: evita problemas de derechos y permite medir la escala. Si se usan imágenes de terceros como guía, no se guardan en el repositorio sin licencia.

---

## 8. Comprobación de la paleta

Separación mínima entre dos colores del mismo grupo (diferencia OKLab × 100), con simulación completa de cada tipo de daltonismo:

| Grupo | Visión normal | Protanopia | Deuteranopia | Tritanopia |
|---|---:|---:|---:|---:|
| Vehículos | 15,2 | 11,8 | 11,6 | 11,4 |
| Señales | 21,0 | 15,8 | 18,0 | 17,2 |

Es un cálculo sobre colores planos. La luz y los reflejos de cada pista los modifican, por lo que falta comprobarlos en el juego y con jugadores.

---

## 9. Vehículos, efectos y ambiente

**Conductor.** Los vehículos no llevan conductor. Los vidrios son de plástico ahumado y dejan ver el interior, como en un auto de metal a escala.

**Daño por etapas (RF-82).** Los umbrales son valores iniciales.

| Daño | Aspecto |
|---|---|
| 0 a 39 % | Intacto |
| 40 a 69 % | Abolladuras, rayones hasta el metal, piezas flojas que vibran y chispas ocasionales |
| 70 a 99 % | Humo continuo, marcas de quemado y piezas torcidas |
| 100 % | Explosión breve; se desarma en piezas |

El daño visible no cambia la forma de colisión ni el manejo. El humo no debe tapar la vista de quien va detrás (RF-81).

**Efectos (RF-84).** Son de estilo realista: explosiones, fuego, chispas, humo, polvo, espuma y restos se ven, iluminan y mueven como los reales, a la escala de la miniatura. No se usan formas geométricas simples, contornos ni colores planos de caricatura. El color de señal (sección 3) queda en el objeto que causa el efecto, como el LED de la mina, y no tiñe chispas, fuego ni humo. La legibilidad a alta velocidad se logra con contraste y duración (RF-81). Los destellos respetan el ajuste de RF-75.

| Momento | Aspecto |
|---|---|
| Cápsula recogida | Cascos, aro y papelitos; en color de reparación si corresponde |
| Choque e impacto | Chispas incandescentes finas, que pasan de blanco amarillento a naranja y rojo oscuro; si fue un misil, además explosión pequeña con fuego, humo y polvo |
| Blindaje | Placas de acero con bulones alrededor del vehículo, que dejan ver el modelo |
| Blindaje roto | Chispas y placas que saltan |
| Napalm (autos) | Mancha quemada con llamas bajas y humo |
| Cortina de humo (aviones y naves) | Fila de nubes negras y densas que se agrandan y se disipan |
| Ametralladora | Trazadoras amarillas a naranjas, estiradas hacia atrás; fogonazo en la boca y chispas al impactar |
| Camino de regreso | Cinta rosa con flechas que corren hacia la pista y columna rosa en el destino; nunca celeste, que es la guía |
| Esquiva (naves) | Soplido blanco azulado hacia el lado contrario e inclinación breve |
| Misil, obús, mina y bomba | Explosión con fuego, humo y polvo, del tamaño de su radio de daño |
| Contramedidas | Bengalas incandescentes que salen a los costados y dejan humo |
| Propulsor de salto | Chorro breve hacia abajo |
| Pulso electromagnético | Onda celeste que se expande y arcos eléctricos en los afectados |
| Cohete impulsor | Cohete con abrazaderas sobre el techo o el ala, con llama corta |
| Desarme | Explosión breve con fuego y humo; paneles abollados del color del participante, ruedas (solo autos), tornillos y arandelas |

**Terreno sorpresa (RF-110).** Cada pieza parece caída o derramada en ese lugar: agua o leche, barro, témpera, gel o grasa; tierra con pasto, harina o una manta arrugada; cartones con canto corrugado y cinta; hojas, migas, papelitos o gasas. El agua va por encima de la guía y se reconoce por el borde claro y los destellos: sin ellos parecía una sombra. Nada lleva rojo de peligro ni luces, para no confundirse con las trampas. El barro ensucia el auto unos 6 segundos.

**Velocidad (RF-109).** Se nota como en una filmación real, sin líneas dibujadas: a más velocidad, más se barre el escenario, más se abre el campo de visión y más fuerte suena el viento. El vehículo, los rivales que van a la par y el HUD quedan nítidos. Los autos levantan polvo, briznas o rocío según el piso; los aviones dejan vapor fino en las puntas de las alas al girar o subir; las naves alargan el chorro de sus propulsores y deforman el aire detrás. Despacio, nada de esto se ve.

**Personas.** No aparecen. Se sugieren con voces lejanas, sombras y objetos recién usados.

---

## 10. Interfaz con aspecto de empaque

- **Menús:** cartón impreso, etiquetas, troqueles y blísteres. El garaje presenta cada vehículo como un juguete en su caja.
- **Menú principal, «El blíster»:** la pantalla es el cartón de un juguete colgado en la tienda. A la izquierda va la lista sobre el cartón, en el color del vehículo elegido, oscurecido hasta un contraste de 5:1 con el texto crema. A la derecha, el vehículo en 3D dentro de su burbuja de plástico, con su nombre, su número y sus estadísticas. La opción enfocada es amarilla con texto tinta. El garaje se abre en el mismo lugar, para ver los cambios en el blíster.
- **Tipografías del menú principal:** Bowlby One para el nombre del juego y Barlow Condensed para el resto, ambas con licencia OFL. Las demás pantallas siguen con la fuente de Godot.
- **HUD de carrera:** simple y limpio, sin texturas de cartón, para no competir con la pista.
- **Medidor de daño:** barra que se llena en degradé de verde `#4CC98F` a amarillo `#FFC91F` y rojo `#E23B2E`, con el porcentaje escrito y una marca crema en el valor actual.
- Las texturas quedan detrás del texto y conservan los contrastes de la sección 5.

---

## 11. Origen del arte

Los modelos base se generan con ayuda de IA y se corrigen en Blender antes de entrar al juego.

1. Generar el modelo base, sin nombrar marcas, juguetes ni modelos reales en el pedido.
2. Corregir en Blender: escala, topología, UV, materiales de la sección 6 y presupuesto de triángulos.
3. Revisar que no se parezca a un producto o marca reconocible.
4. Registrar el origen en [registro-arte.md](registro-arte.md): herramienta, fecha, pedido, licencia y cambios hechos.

El registro es necesario porque Steam pide declarar el uso de IA en el contenido del juego.

**Herramienta: Blender.** Revisado el 26/12/2026.

| Tema | Condición |
|---|---|
| Programa | Licencia GNU GPL; uso comercial permitido, sin costo ni regalías |
| Modelos, texturas y renders | La GPL [no alcanza a las obras creadas con Blender](https://docs.blender.org/manual/en/latest/getting_started/about/license.html); pueden venderse dentro del juego |
| Scripts que usan la API de Blender (`bpy`) | Si se distribuyen, deben publicarse bajo una licencia compatible con la GPL. Se guardan en `art/` o `tools/` y no se incluyen en el juego |
| Complementos, generadores de IA y bibliotecas | Tienen licencia propia; se revisa cada uno antes de usarlo |
