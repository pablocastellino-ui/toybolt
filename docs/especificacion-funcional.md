# Toybolt: especificación funcional

| | |
|---|---|
| Subtítulo | Tiny Combat Racing |
| Versión | 0.16 (borrador para revisión) |
| Fecha | 31/12/2026 |
| Plataformas | PC (Windows): Steam y Epic Games Store |
| Género | Carreras arcade con combate, vehículos en miniatura |

**Cómo leer este documento.** Cada requisito tiene un identificador (`RF-xx`) y una prioridad:

- **MVP**: necesario para validar que el juego es divertido, en una versión jugable interna.
- **1.0**: necesario para el lanzamiento comercial.
- **Post**: posterior al lanzamiento.

Los valores numéricos de balance (duraciones, daños, porcentajes, XP) son puntos de partida para ajustar con pruebas. Las decisiones que no estaban en el pedido original y conviene confirmar están en la [sección 15](#15-decisiones-pendientes).

---

## 1. Visión

Carreras caóticas entre autos, aviones y naves espaciales de juguete en lugares cotidianos que, a esa escala, se vuelven enormes: la mesada de una cocina es un cañón, el pasillo de un hospital es una autopista y un charco del patio es un lago.

### Pilares

1. **Escala.** El jugador siempre percibe que es diminuto. Cada pista usa objetos reales reconocibles como rampas, túneles y obstáculos.
2. **Combate accesible.** Los powerups se recogen en la pista, se entienden al primer uso y pueden cambiar una carrera sin decidirla por sí solos.
3. **Variedad de manejo.** Conducir un auto, volar un avión y pilotar una nave se sienten distintos.
4. **Jugar con amigos sin fricción.** Formar un grupo y entrar en una carrera requiere pocos pasos, sin importar en qué tienda compró cada uno.
5. **Pago justo.** Ninguna compra adicional da ventaja competitiva.

### Dirección visual

**Juguete realista.** Los vehículos parecen juguetes físicos fotografiados de cerca, en ambientes cotidianos creíbles. El realismo está en materiales, luz, escala y efectos especiales; las formas y proporciones siguen siendo de juguete. Cada vehículo parte de un tipo real, para que se reconozca qué es, y se aleja del original: no reproduce un modelo concreto ni usa marcas o nombres reales. La paleta y las referencias están en [dirección visual](direccion-visual.md).

| ID | Requisito | Prioridad |
|---|---|---|
| RF-79 | Los vehículos se ven fabricados con materiales de juguete reconocibles (plástico, metal pintado, goma) e incluyen detalles de fabricación, como uniones, tornillos o calcomanías. Las armas son bélicas, a la escala del vehículo: metal pintado, sin marcas ni insignias reales. | 1.0 |
| RF-80 | Los escenarios usan materiales y luz realistas, con detalles que refuercen la escala, como polvo, migas o rayones. | 1.0 |
| RF-81 | El detalle visual no dificulta distinguir la pista, los rivales, las cápsulas ni los peligros. | MVP |
| RF-82 | El daño de un vehículo se ve por etapas en su modelo, sin alterar su manejo ni su colisión. | 1.0 |
| RF-83 | El jugador elige calidad gráfica Baja, Media o Alta y puede ajustar por separado sombras, reflejos, antialiasing y escala de resolución. | 1.0 |
| RF-84 | Los efectos especiales (explosiones, fuego, chispas, humo, polvo, salpicaduras, daño y desarme) tienen estilo realista: forma, luz, color y movimiento como los de su equivalente físico, a la escala de la miniatura. No se usan formas ni colores de caricatura. | 1.0 |
| RF-109 | La sensación de velocidad crece de forma continua con la rapidez del vehículo y es máxima con turbo: desenfoque de movimiento, campo de visión, vibración leve, viento y efectos propios de cada categoría (polvo de las ruedas, vapor en las alas, chorro de los propulsores). El vehículo, los rivales y el HUD siguen nítidos. | 1.0 |

### Público

Jugadores de PC de carreras arcade y juegos de fiesta, incluidos grupos de amigos y familias. La estética de juguete puede atraer a menores, lo que condiciona el chat, la privacidad y las compras (secciones 9 y 10).

### Alcance

| Incluido en 1.0 | Fuera de 1.0 |
|---|---|
| Vehículos terrestres, aéreos y espaciales | Vehículos acuáticos (Post) |
| Un jugador contra bots | Consolas y móviles |
| Multijugador en línea con crossplay Steam–Epic | Pantalla dividida local |
| Grupos e invitaciones | Editor de pistas y mods |
| Pase de temporada y tienda de cosméticos | Chat de voz propio |
| | Partidas clasificatorias (Post) |

---

## 2. Bucle de juego

1. **Carrera (2 a 3 minutos):** correr, recoger powerups, atacar, defenderse y llegar.
2. **Sesión:** ganar XP y Tornillos, completar desafíos, desbloquear vehículos y cosméticos, y volver a correr.
3. **Temporada (90 días):** avanzar en el pase, estrenar contenido y completar colecciones.

---

## 3. Vehículos

### 3.1 Categorías

| Categoría | Ejemplos | Manejo | Ventaja | Limitación |
|---|---|---|---|---|
| Terrestre | Compacto, buggy, deportivo, camioneta | Aceleración, freno y derrape | Atajos estrechos a ras del suelo; el derrape carga un turbo | Depende del terreno: agua, migas y alfombra lo frenan |
| Aérea | Avioneta, caza, biplano, hidroavión | Vuelo asistido con altura libre | Evita los obstáculos del suelo y adelanta por arriba o por abajo | Giros más amplios; vulnerable a corrientes de aire |
| Espacial | Interceptor, transbordador, platillo, carguero | Flotación con inercia, desplazamiento lateral y altura libre | Esquiva lateral rápida; ignora el tipo de terreno | La inercia penaliza el frenado tardío |
| Acuática (Post) | Lancha, submarino, aerodeslizador | Flotación con oleaje | Se define con el contenido correspondiente | Requiere pistas con agua |

El vuelo es asistido: no existe pérdida de sustentación y el vehículo se mantiene dentro de un corredor amplio con techo y límites suaves. La altura es libre: el avión sube o baja mientras se mantiene la tecla o el stick, y al soltarla conserva la altura. Llega hasta 28 u sobre la pista. No se busca simulación.

La nave flota sobre la pista con altura libre, que se maneja igual que en el avión, y cruza los huecos de los saltos sin caer. Llega hasta 42 u, un 50 % más que el avión. Abajo de todo va casi a ras del suelo y recoge las cápsulas de los autos; más arriba, las del aire.

### 3.2 Arquetipos

Cada categoría tiene cuatro vehículos en 1.0 (**12 en total**), uno por arquetipo. Todos reparten 20 puntos.

| Arquetipo | Velocidad | Aceleración | Maniobra | Peso | Total |
|---|---:|---:|---:|---:|---:|
| Equilibrado | 5 | 5 | 5 | 5 | 20 |
| Ligero | 5 | 7 | 6 | 2 | 20 |
| Ágil | 4 | 6 | 8 | 2 | 20 |
| Pesado | 7 | 3 | 3 | 7 | 20 |

| Arquetipo | Terrestre | Aérea | Espacial |
|---|---|---|---|
| Equilibrado | Compacto | Avioneta | Interceptor |
| Ligero | Buggy | Caza de hélice, sin marcas militares | Transbordador |
| Ágil | Deportivo descubierto | Biplano | Platillo |
| Pesado | Camioneta | Hidroavión bimotor | Carguero |

Los cuatro vehículos de una categoría tienen el mismo volumen de colisión: la diferencia está en las estadísticas.

El peso determina quién desplaza a quién en un choque y quién recibe más daño.

Las naves son las más rápidas y los autos los más lentos: con velocidad 5, el auto alcanza 72 u/s, el avión 79,2 y la nave 94,9.

El turbo aumenta un 50 % la velocidad máxima del vehículo.

### 3.3 Requisitos

| ID | Requisito | Prioridad |
|---|---|---|
| RF-01 | El jugador elige categoría y vehículo antes de cada carrera, con sus estadísticas visibles. | MVP |
| RF-02 | El MVP incluye un vehículo terrestre y uno aéreo; la categoría espacial se suma en 1.0. | MVP |
| RF-03 | Los tres vehículos equilibrados, uno por categoría, están disponibles desde el inicio. | 1.0 |
| RF-04 | Los demás vehículos se desbloquean jugando, nunca pagando. | 1.0 |
| RF-05 | Los cosméticos no modifican estadísticas, volumen de colisión ni visibilidad competitiva. | 1.0 |
| RF-06 | Un vehículo que cae de un tramo elevado sigue cayendo hasta golpear el piso u otro objeto, se destruye ahí y reaparece sin daño en el último punto de control, 2 segundos después. Un vehículo atascado también reaparece allí en 2 segundos, y puede pedirse manualmente. Salirse del recorrido sin caer no hace reaparecer. | MVP |
| RF-88 | Los aviones suben y bajan libremente, hasta 28 u de altura, para pasar por encima o por debajo de otros. | MVP |
| RF-89 | Las alas forman parte del volumen de colisión: chocan contra otros aviones, obstáculos y escenario. | MVP |
| RF-90 | Al caer de un salto, el auto rebota con suavidad y la suspensión se comprime según la fuerza de la caída. En las curvas la carrocería se inclina hacia afuera, y cabecea al acelerar y frenar. | MVP |
| RF-116 | Al doblar, el auto derrapa un poco sin usar la tecla de derrape, y la cola del avión y de la nave se abre hacia afuera. Al enderezar, la cola pasa de largo y se asienta. | MVP |
| RF-117 | Aviones y naves levantan o bajan el morro según suban o bajen. | MVP |
| RF-96 | El auto que no alcanza a tomar una rampa y la roza de costado no choca: sigue unos 2 s sobre las dos ruedas del lado opuesto, tambaleando y con menos volante, y vuelve a apoyar solo. Si llega muy de frente al costado, choca. | MVP |
| RF-97 | La nave conserva la inercia: se abre en las curvas y frena la mitad que un auto. Ninguna superficie la frena. | 1.0 |
| RF-98 | Al pulsar derrape mientras gira, la nave esquiva unas 7 u hacia ese lado sin perder velocidad de avance. Puede repetirlo a los 1,5 s, y el HUD muestra la espera. | 1.0 |
| RF-99 | Las naves suben y bajan libremente, hasta 42 u de altura, para pasar por encima o por debajo de otros. | 1.0 |

---

## 4. Pistas y escenarios

### 4.1 Escenarios de lanzamiento

Doce escenarios y **36 pistas**: tres recorridos por escenario.

| Escenario | Elementos del recorrido | Peligro característico |
|---|---|---|
| Parque | Raíces, bancos, tobogán, hojas | Un perro que cruza la pista |
| Plaza | Fuente, adoquines, puestos, monumento | Palomas y chorros de agua |
| Habitación | Cama, escritorio, libros, pista de juguete | Un ventilador que genera corrientes de aire |
| Cocina | Mesada, bacha, cubiertos, especias | Hornallas encendidas por turnos y aceite |
| Hospital | Pasillos, camillas, bandejas, tubos | Camillas en movimiento y puertas automáticas |
| Barco | Cubierta, sogas, sala de máquinas, camarotes | El balanceo inclina la pista |
| Patio con jardín | Mesa de jardín, muro, macetas, pileta de lona, parrilla | Aspersores y cortadora de césped |
| Escuela | Pupitres, mochilas, útiles, pizarrón | Por definir |
| Camping | Carpa, fogón, heladera portátil, troncos | Por definir |
| Vereda | Baldosas, cordón, canteros, bancos | Por definir |
| Sala de juguetes | Bloques, vías de tren, estantes, alfombra | Por definir |
| Finca | Fardos, cercas, huerta, tractor | Por definir |

El hospital se presenta en tono de juguete: sin pacientes sufriendo, sangre ni agujas utilizadas como arma. Las armas bélicas destruyen vehículos sin conductor; nunca aparecen personas heridas.

Candidatos para temporadas: garaje, supermercado, biblioteca, playa y aeropuerto.

### 4.2 Diseño de pista

| ID | Requisito | Prioridad |
|---|---|---|
| RF-07 | Una carrera tiene 3 vueltas por defecto y dura entre 2 y 3 minutos. | MVP |
| RF-08 | Cada pista tiene al menos un atajo con riesgo y dos rutas alternativas, siempre marcados por la guía. Salirse de la pista no es un atajo (RF-91). | 1.0 |
| RF-09 | Los peligros ambientales se anuncian con sonido y señal visual al menos 1 segundo antes. | 1.0 |
| RF-10 | Los puntos de control son obligatorios; saltarse uno anula el atajo y avisa al jugador. | MVP |
| RF-11 | Si el jugador va en sentido contrario más de 2 segundos, se muestra un aviso. | MVP |
| RF-12 | Cada pista ofrece una línea terrestre y un corredor de vuelo con los mismos puntos de control. | 1.0 |
| RF-13 | El MVP incluye una pista completa: Cocina. | MVP |
| RF-85 | El recorrido no tiene barandas ni protecciones laterales de ningún tipo. Lo único que lo muestra es una guía virtual transparente, proyectada sobre el suelo real. Autos y aviones pueden salirse para esquivar o rodear objetos; los puntos de control siguen siendo obligatorios. | MVP |
| RF-91 | Quien se sale debe volver por el tramo que le toca. Si vuelve más adelante de lo que recorrió, se le avisa y nada cuenta (controles, vueltas ni puesto) hasta que regrese al punto por donde salió o reaparezca. Acortar es ahorrarse más de 100 u (2,5 m) de recorrido, o pasar un punto de control a más de 100 u de costado; por debajo de eso no se castiga y los controles cuentan. | MVP |
| RF-95 | Fuera de la pista, el jugador ve un camino virtual de regreso, rosa y con flechas, distinto de la guía celeste, que termina en una baliza. Si acortó, lleva al punto por donde salió; si no, al tramo que le toca. Rodea lo que corta el paso. En aviones aparece solo si deben volver. | MVP |
| RF-86 | Cada pista tiene más de cien obstáculos sueltos de su temática que, al chocarlos, se mueven, giran y caen según su masa, forma y fricción. | MVP |
| RF-110 | En cada carrera y batalla aparecen obstáculos de terreno en lugares sorteados de nuevo: charcos, barro, lomas de tierra, montoncitos de basuritas, cartones y cajas, según el ambiente. En línea, todos ven los mismos. No aparecen en Contrarreloj. | 1.0 |
| RF-111 | El terreno cambia el manejo del auto y nunca daña: el charco hace patinar, el barro frena y dobla menos, la loma hace saltar, el cartón resbala, y las basuritas y cajas salen despedidas. A los aviones y las naves no los afecta. | 1.0 |
| RF-112 | En las pistas hay de 6 a 10 obstáculos de terreno por vuelta. Siempre dejan un carril libre y nunca están en la largada, los saltos ni las curvas cerradas. En las arenas hay de 25 a 35, lejos de los vehículos al empezar. | 1.0 |
| RF-113 | Los obstáculos de terreno se reconocen de lejos y no se confunden con las trampas de los rivales. Los bots esquivan el barro y las cajas si tienen lugar, y a veces cruzan los charcos. | 1.0 |

### 4.3 Carreras de una categoría y mixtas

Mezclar categorías es el mayor riesgo de balance del juego. Se resuelve así:

- **Una categoría:** todos corren con la misma. Es la opción por defecto en línea.
- **Mixta:** compiten todas las categorías. Las rutas se ajustan para que el tiempo de vuelta medio de cada categoría no difiera más de un 3 %, medido con jugadores de nivel similar.
- Una pista que no cumple ese margen no se ofrece en modo mixto.

---

## 5. Powerups

### 5.1 Reglas

| ID | Requisito | Prioridad |
|---|---|---|
| RF-14 | Los powerups se obtienen al atravesar cápsulas de juguete repartidas al azar a lo largo del recorrido, dentro y fuera de la pista, en el suelo y en el aire. No forman filas ni columnas. | MVP |
| RF-15 | Una cápsula recogida reaparece a los 4 segundos. | MVP |
| RF-16 | El jugador lleva hasta 2 powerups y usa primero el más antiguo. Con el inventario lleno, la cápsula se consume sin otorgar nada. | MVP |
| RF-17 | Los ataques pueden dirigirse hacia adelante o hacia atrás cuando el powerup lo permite: el misil y el cañón. Hacia atrás, el misil persigue al rival inmediato de atrás. | 1.0 |
| RF-18 | Todo ataque teledirigido avisa al objetivo con sonido e indicador de dirección. | MVP |
| RF-19 | Tras recibir un impacto de powerup hay 2 segundos de inmunidad a nuevos impactos. | MVP |
| RF-20 | La partida privada permite desactivar powerups, individualmente o en su totalidad. | 1.0 |

### 5.2 Daño

Cada vehículo acumula daño, de 0 % a 100 %. Lo suman los ataques y los choques fuertes contra otros vehículos. Las cápsulas de reparación quitan 25 puntos y son escasas: dos por vuelta. Al llegar al 100 %, el vehículo se desarma en piezas y reaparece en 2 segundos sin daño. En carrera nadie queda eliminado.

| ID | Requisito | Prioridad |
|---|---|---|
| RF-87 | Los choques entre vehículos causan daño según la velocidad del golpe y el peso de cada uno. Los roces no dañan y los golpes repetidos se acumulan. | MVP |
| RF-92 | El impacto directo de un misil o de un obús desestabiliza al vehículo de forma moderada durante 0,7 s: el auto pierde agarre y da un coletazo; el avión y la nave se ladean y se desvían. El piloto conserva parte del control y el rumbo se recupera solo. El blindaje lo evita. | MVP |
| RF-93 | El avión o la nave que usa la cortina de humo, densa y negra, la suelta detrás durante 1,5 s. Cada vehículo que la atraviesa pierde un 40 % de velocidad durante 1,5 s, una sola vez por estela. No afecta a su dueño. | MVP |
| RF-94 | La ametralladora alcanza 120 u, mucho menos que el misil, hace poco daño, no frena y desestabiliza un 35 % de lo que un misil. | MVP |
| RF-100 | Las explosiones (obús, mina y bomba) dañan a todos los rivales dentro de su radio, menos cuanto más lejos del centro. No dañan a quien las causó. | 1.0 |

### 5.3 Catálogo de 1.0

| Powerup | Tipo | Efecto | MVP |
|---|---|---|:---:|
| Misil guiado | Ataque | Persigue a un rival: en carrera, al inmediato de adelante; 40 de daño, frena y desestabiliza (RF-92) | Sí |
| Cañón | Ataque | Obús balístico: sale recto, cae en arco y explota al tocar algo; 35 de daño directo y hasta 25 en 7 u | No |
| Ametralladora | Ataque | 20 disparos rectos en 1,7 s, repartidos entre los dos rivales más cercanos, a menos de 120 u; 3 de daño cada uno y poca desestabilización (RF-94) | Sí |
| Blindaje | Defensa | Placas que absorben un impacto; duran 5 s | Sí |
| Contramedidas | Defensa | Bengalas que desvían durante 3 s los proyectiles ajenos a menos de 12 u. El desviado sigue recto, pierde su objetivo y puede golpear a otro rival | No |
| Cohete impulsor | Movilidad | Impulso de velocidad durante 1,5 s | Sí |
| Propulsor de salto | Movilidad | El auto salta unas 6 u; el avión sube 8 u de golpe; la nave sube unas 8 u y vuelve a su altura. Los misiles que lo persiguen a menos de 40 u lo pierden | No |
| Napalm | Trampa | Solo autos. Charco en llamas: 10 de daño y un 40 % menos de velocidad durante 2 s; arde 15 s | Sí |
| Cortina de humo | Trampa | Solo aviones y naves, en lugar del napalm. Rastro que ralentiza a quien lo atraviesa; permanece 4 s (RF-93) | Sí |
| Minas | Trampa | Siembra detrás 4 minas que explotan cuando un rival se acerca: 30 de daño y desestabilizan; en el aire quedan suspendidas. Permanecen 20 s | No |
| Pulso electromagnético | Especial | Ralentiza un 20 % durante 3 s: en carrera, a todos los que van adelante; en batalla, a los rivales a menos de 80 u. No se suma a otra ralentización: queda la más fuerte | No |
| Bombardeo | Especial | 8 bombas caen durante 2,5 s sobre hasta 3 rivales: en carrera, los inmediatos de adelante; en batalla, los más cercanos. 25 de daño en 6 u. Un techo o un mueble protege | No |

El catálogo es el mismo en carrera y en batalla. La ametralladora no da inmunidad: cada disparo daña por separado, salvo durante la inmunidad que deja otra arma (RF-19). Los efectos se adaptan a cada categoría, pero conservan función y potencia.

### 5.4 Probabilidad según posición

| Posición entre 16 | Ataque | Defensa | Movilidad | Trampa | Especial | Total |
|---|---:|---:|---:|---:|---:|---:|
| 1.º a 4.º | 25 % | 35 % | 10 % | 30 % | 0 % | 100 % |
| 5.º a 10.º | 55 % | 15 % | 15 % | 10 % | 5 % | 100 % |
| 11.º a 16.º | 50 % | 5 % | 30 % | 5 % | 10 % | 100 % |

Con menos participantes, las franjas se escalan en proporción. En línea, el servidor decide el resultado de cada cápsula.

---

## 6. Modos de juego

| Modo | Descripción | Un jugador | En línea | Prioridad |
|---|---|:---:|:---:|---|
| Carrera rápida | Una pista, hasta 16 participantes | Sí | Sí | MVP |
| Copa | 4 pistas con puntos acumulados | Sí | Privada | 1.0 |
| Contrarreloj | Sin rivales ni powerups, contra el fantasma propio | Sí | Tablas de tiempos | 1.0 |
| Batalla | Todos contra todos en una arena, sin reapariciones; gana el último en pie (6.1) | Sí | Sí | 1.0 |
| Eventos de temporada | Reglas especiales por tiempo limitado | Sí | Sí | Post |
| Clasificatoria | Emparejamiento por rango | No | Sí | Post |

**Puntos de Copa, de 1.º a 8.º:** 10, 8, 6, 5, 4, 3, 2, 1. Los empates se resuelven por la mejor posición en la última carrera.

**Fin de carrera.** Cuando llega el primero comienza una cuenta de 30 segundos. Quienes no lleguen se ordenan según la distancia recorrida.

### 6.1 Batalla

| ID | Requisito | Prioridad |
|---|---|---|
| RF-101 | Hay una arena por escenario: el mismo ambiente, con sus muebles y objetos, sin pista, guía, saltos ni puntos de control. | 1.0 |
| RF-102 | Los vehículos circulan libremente por todo el escenario; solo los limitan sus bordes y los objetos. Hay rampas para subir a los niveles elevados. | 1.0 |
| RF-103 | Es todos contra todos, de 2 a 16 participantes de una misma categoría. Termina cuando queda un solo vehículo o a los 4 minutos. | 1.0 |
| RF-104 | Gana el último en pie. Los eliminados se ordenan por cuánto resistieron. Si se acaba el tiempo, los que siguen en pie se ordenan por desarmes logrados y después por menos daño. | 1.0 |
| RF-105 | Las cápsulas aparecen en lugares aleatorios de la arena mientras se desarrolla la batalla. Al recoger una, vuelve a aparecer 1 segundo después en otro lugar aleatorio, lejos de los vehículos si hay sitio. | 1.0 |
| RF-106 | Al empezar, los vehículos aparecen en lugares aleatorios de la arena, nunca encima de otro ni de un objeto. No hay reapariciones: el vehículo desarmado queda eliminado, y su piloto puede seguir mirando a los demás o salir. | 1.0 |
| RF-107 | En batalla, el misil elige al rival más cercano que tenga delante (o detrás, al apuntar hacia atrás), y las probabilidades de 5.4 dependen del puesto entre los que siguen en pie. | 1.0 |
| RF-108 | El HUD muestra vehículos en pie, desarmes logrados, tiempo restante y un plano de la arena. | 1.0 |

---

## 7. Un jugador y bots

| ID | Requisito | Prioridad |
|---|---|---|
| RF-21 | El jugador compite contra entre 1 y 15 bots, configurables. | MVP |
| RF-22 | Hay cuatro dificultades: Fácil, Normal, Difícil y Experto. El MVP incluye Normal. | 1.0 |
| RF-23 | Los bots manejan todas las categorías y usan powerups, atajos y rutas alternativas. | 1.0 |
| RF-24 | Los bots respetan las mismas estadísticas, física y probabilidades de powerups que los jugadores. | MVP |
| RF-25 | En Fácil y Normal los bots pueden reducir su ritmo si se alejan demasiado. Nunca superan la velocidad máxima de su vehículo. En Difícil y Experto no hay ajuste. | 1.0 |
| RF-26 | Los bots reparten sus ataques entre rivales y no se concentran en el jugador. | 1.0 |
| RF-27 | Un jugador puede usar Carrera rápida, Copa, Contrarreloj y Batalla sin conexión. | 1.0 |
| RF-28 | Un tutorial breve y omitible enseña manejo, derrape, vuelo y powerups. | 1.0 |

Sin conexión se conservan récords locales y se usan los artículos ya sincronizados. El XP, los Tornillos y el pase solo avanzan con conexión, para evitar resultados manipulados. El juego lo informa antes de empezar.

---

## 8. Multijugador

### 8.1 Partidas

| ID | Requisito | Prioridad |
|---|---|---|
| RF-29 | Las carreras en línea admiten de 2 a 16 participantes. | MVP |
| RF-30 | Los jugadores de Steam y Epic comparten el mismo emparejamiento y las mismas partidas privadas. | 1.0 |
| RF-31 | El emparejamiento público considera latencia, habilidad y tamaño de grupo, en ese orden. | 1.0 |
| RF-32 | Si a los 45 segundos no hay 16 jugadores, los lugares libres se completan con bots identificados como tales. | 1.0 |
| RF-33 | Antes de cada carrera pública se vota entre 3 pistas; el empate se define al azar. | 1.0 |
| RF-34 | Si un jugador se desconecta, un bot toma su vehículo. Puede reconectarse durante 60 segundos. | 1.0 |
| RF-35 | El servidor valida posición, puntos de control, daño, powerups y resultados. | 1.0 |
| RF-36 | Los abandonos reiterados aplican una espera temporal; una desconexión aislada no se penaliza. | 1.0 |
| RF-37 | La partida privada permite configurar pista, vueltas, categorías, bots, dificultad y powerups. | 1.0 |

### 8.2 Grupos y amigos

| ID | Requisito | Prioridad |
|---|---|---|
| RF-38 | Cualquier jugador puede crear un grupo desde el menú principal y pasa a ser su líder. | 1.0 |
| RF-39 | Un grupo admite hasta 8 integrantes. Los grupos de hasta 4 pueden buscar partida pública; los de 5 a 8 solo juegan partidas privadas. | 1.0 |
| RF-40 | Se puede invitar desde la lista de amigos de la propia tienda o desde la lista de amigos del juego. | 1.0 |
| RF-41 | Se puede invitar entre tiendas mediante un código de grupo de 6 caracteres. | 1.0 |
| RF-42 | Aceptar una invitación con el juego cerrado lo abre y lleva directamente al grupo. | 1.0 |
| RF-43 | El líder elige modo, inicia la búsqueda, expulsa integrantes y transfiere el liderazgo. | 1.0 |
| RF-44 | La búsqueda empieza cuando todos los integrantes están listos. | 1.0 |
| RF-45 | El grupo se mantiene unido entre carreras. Si el líder sale, el liderazgo pasa al integrante más antiguo. | 1.0 |
| RF-46 | La privacidad del grupo puede ser: solo invitación, amigos o código. | 1.0 |

**Estados del grupo:** en menú, listo, buscando, en carrera y en resultados. Una invitación recibida durante una carrera queda pendiente y vence a los 5 minutos.

| Situación | Respuesta del juego |
|---|---|
| El grupo está lleno | Informa que no hay lugar y no une al jugador |
| El código es inválido o venció | Muestra el motivo y permite ingresar otro |
| El grupo está en carrera | Une al jugador a la sala; entra en la siguiente carrera |
| Las versiones del juego no coinciden | Pide actualizar antes de unirse |
| Un integrante se desconecta mientras se busca partida | Cancela la búsqueda y avisa al grupo |

---

## 9. Comunicación y seguridad

| ID | Requisito | Prioridad |
|---|---|---|
| RF-47 | En partidas públicas la comunicación usa frases y emoticones predefinidos. | 1.0 |
| RF-48 | El chat de texto existe solo dentro del grupo, con filtro de lenguaje y opción de desactivarlo. | 1.0 |
| RF-49 | Se puede silenciar, bloquear o denunciar a otro jugador desde los resultados y el perfil. | 1.0 |
| RF-50 | Los jugadores bloqueados no pueden invitar ni enviar mensajes. | 1.0 |
| RF-51 | Los nombres visibles pasan por un filtro. | 1.0 |

---

## 10. Monetización

### 10.1 Modelo

| Producto | Tipo | Contenido |
|---|---|---|
| Juego base | Compra única | Todos los modos, vehículos y pistas, incluidas las que se agreguen en temporadas |
| Pase de temporada | Compra opcional por temporada | Línea premium de recompensas exclusivamente cosméticas |
| Cosméticos | Compra opcional individual o en paquete | Apariencia de vehículos y perfil |

**Reglas**

1. Nada que se venda aparte afecta el rendimiento.
2. Las pistas nuevas son gratuitas para quien tiene el juego, para no dividir a la comunidad.
3. No hay cajas de botín ni compras con resultado aleatorio.
4. No hay moneda virtual paga. Cada artículo muestra su precio en la moneda local de la tienda. Esto también evita transferir saldos entre Steam y Epic.
5. La única moneda interna, los **Tornillos**, se gana jugando y no se vende.

### 10.2 Pase de temporada

- Duración de la temporada: 90 días, con 13 tandas de desafíos semanales. La última tanda dura 6 días.
- 50 niveles de 1.300 XP cada uno: 65.000 XP en total.
- **Línea gratuita:** Tornillos y algunos cosméticos.
- **Línea premium:** pinturas, estelas, accesorios, emoticones y un vehículo con apariencia exclusiva en el nivel 50. Usa las estadísticas de un arquetipo existente.

| Fuente de XP | Cantidad | Total por temporada |
|---|---|---:|
| Desafíos semanales | 6 por tanda, 500 XP cada uno | 39.000 |
| Carreras terminadas | De 60 (8.º) a 140 (1.º), promedio de 100 | 26.000 con 260 carreras |

Con todos los desafíos hechos, el pase se completa con unas 20 carreras por semana. Con carreras de 4 minutos son cerca de 80 minutos semanales, sin contar menús.

| ID | Requisito | Prioridad |
|---|---|---|
| RF-52 | Al comprar el pase se entregan retroactivamente las recompensas premium de los niveles alcanzados. | 1.0 |
| RF-53 | Un pase comprado no vence: puede completarse después de terminada la temporada. Solo hay un pase activo a la vez. | 1.0 |
| RF-54 | Los desafíos semanales se acumulan hasta el final de la temporada. | 1.0 |
| RF-55 | Todos los desafíos pueden completarse contra bots, con conexión. | 1.0 |
| RF-56 | Antes de comprar se muestran todas las recompensas, la fecha de cierre y el precio. | 1.0 |
| RF-57 | No se venden niveles del pase. | 1.0 |

### 10.3 Cosméticos

| Tipo | Terrestre | Aéreo | Espacial |
|---|:---:|:---:|:---:|
| Pintura y calcomanías | Sí | Sí | Sí |
| Carrocería alternativa | Sí | Sí | Sí |
| Ruedas | Sí | No | No |
| Hélices o alas decorativas | No | Sí | No |
| Propulsores | No | No | Sí |
| Estela | Sí | Sí | Sí |
| Accesorio (antena, bandera, muñeco) | Sí | Sí | Sí |
| Bocina o sonido | Sí | Sí | Sí |

También hay cosméticos de perfil: insignia, marco, emoticones y animación de victoria.

| ID | Requisito | Prioridad |
|---|---|---|
| RF-58 | El jugador puede ver cada cosmético en 3D sobre su vehículo antes de comprarlo. | 1.0 |
| RF-59 | Los paquetes muestran su contenido completo y descuentan los artículos que ya se poseen. | 1.0 |
| RF-60 | El jugador guarda hasta 5 combinaciones por vehículo. | 1.0 |
| RF-61 | Una opción permite ver a los rivales con apariencias estándar. | 1.0 |

### 10.4 Compras

| ID | Requisito | Prioridad |
|---|---|---|
| RF-62 | La compra se realiza con el sistema de pago de la tienda desde la que se ejecuta el juego. | 1.0 |
| RF-63 | El artículo se entrega una sola vez y solo tras la confirmación de la tienda. | 1.0 |
| RF-64 | Si la conexión falla durante el pago, el juego reconcilia la compra en el siguiente inicio. | 1.0 |
| RF-65 | Un reembolso o contracargo retira el artículo correspondiente e informa al jugador. | 1.0 |
| RF-66 | El jugador puede consultar su historial de compras dentro del juego. | 1.0 |

---

## 11. Progresión y cuenta

- **Nivel de jugador:** permanente. Desbloquea los nueve vehículos restantes y cosméticos básicos.
- **Tornillos:** se ganan en carreras y desafíos y se canjean por cosméticos básicos.
- **Logros:** la misma lista en Steam y Epic.

| ID | Requisito | Prioridad |
|---|---|---|
| RF-67 | La cuenta del juego se crea automáticamente con la identidad de Steam o Epic, sin contraseña adicional. | 1.0 |
| RF-68 | El jugador puede vincular sus identidades de Steam y Epic para compartir progreso. | 1.0 |
| RF-69 | Si ambas identidades tienen progreso, el jugador elige cuál conservar como principal. Las compras de las dos se mantienen. La pantalla explica las consecuencias antes de confirmar. | 1.0 |
| RF-70 | El juego base debe comprarse en cada tienda donde se quiera jugar. | 1.0 |
| RF-71 | El jugador puede solicitar la exportación o eliminación de sus datos. | 1.0 |

---

## 12. Interfaz, controles y accesibilidad

### 12.1 Flujo de pantallas

```
Inicio
└── Menú principal (vehículo y grupo siempre visibles)
    ├── Jugar
    │   ├── Un jugador ── Modo ── Pista y bots ── Vehículo ── Carrera ── Resultados
    │   ├── En línea ──── Modo ── Búsqueda ── Votación y vehículo ── Carrera ── Resultados
    │   └── Privada ───── Configuración ── Sala ── Vehículo ── Carrera ── Resultados
    ├── Garaje (vehículos y cosméticos)
    ├── Pase de temporada y desafíos
    ├── Tienda
    ├── Amigos y grupo
    ├── Perfil, récords y logros
    └── Opciones
```

Desde Resultados se puede repetir, cambiar de vehículo o volver al menú con el mismo grupo.

Las entradas cuya función todavía no está disponible se ven atenuadas, con la palabra «Próximamente», y no reciben el foco.

### 12.2 Información en carrera

Posición, vuelta, tiempo, powerups disponibles, daño, minimapa, velocidad y avisos de ataque. En vehículos voladores se agrega la altura.

El indicador de daño se llama **Daño**: va de 0 % a 100 %, con una barra en degradé de verde a rojo y el porcentaje escrito (RF-74).

### 12.3 Controles predeterminados

| Acción | Teclado | Mouse | Mando (Xbox) |
|---|---|---|---|
| Acelerar / frenar | W / S | — | RT / LT |
| Girar | A / D | Mover a los lados (vuelo) | Stick izquierdo |
| Subir / bajar (vuelo, mantener) | Flecha arriba / abajo | Mover arriba / abajo | Stick derecho |
| Derrape / esquiva lateral | Espacio | Clic derecho | A |
| Usar powerup | E | Clic izquierdo | X |
| Apuntar hacia atrás | Q (mantener) | — | LB (mantener) |
| Mirar atrás | C | Clic central | RB |
| Reaparecer | R (mantener) | — | Y (mantener) |

Teclado y mouse se cambian en Opciones → Controles, desde el menú o la pausa. Esc queda reservada para la pausa.

### 12.4 Requisitos

| ID | Requisito | Prioridad |
|---|---|---|
| RF-72 | Se puede jugar por completo con teclado o con mando, incluidos los menús, y reasignar todos los controles. | 1.0 |
| RF-114 | Cada acción de conducción admite dos asignaciones, de tecla o de botón del mouse. Si la elegida ya estaba en uso, se intercambian. | 1.0 |
| RF-115 | El movimiento del mouse pilotea aviones y naves. Cada dirección (izquierda, derecha, arriba y abajo) se asigna por separado a girar, subir, bajar, acelerar, frenar o nada. Se ajustan la sensibilidad y el retorno al centro, y se puede desactivar o extender a los autos. | 1.0 |
| RF-73 | La cámara por defecto sigue al vehículo desde atrás; hay una alternativa elevada. | 1.0 |
| RF-74 | Hay modos para daltonismo y ningún dato depende solo del color. | 1.0 |
| RF-75 | Se pueden ajustar el tamaño de texto, la vibración, el movimiento de cámara, el efecto de velocidad y los destellos. | 1.0 |
| RF-76 | Las señales sonoras importantes tienen un equivalente visual. | 1.0 |
| RF-77 | Hay asistencias opcionales de dirección, frenado y altura. En línea se permiten en partidas públicas. | 1.0 |
| RF-78 | Idiomas de lanzamiento: español e inglés. Los textos se preparan para agregar otros. | 1.0 |

---

## 13. Requisitos no funcionales y de tiendas

### 13.1 Calidad

| Área | Objetivo |
|---|---|
| Rendimiento | 60 FPS a 1080p en el equipo recomendado; 30 FPS a 1080p en el mínimo. Equipos por definir según el motor |
| Carga | Menos de 20 segundos por pista desde SSD en el equipo recomendado |
| Red | Carrera jugable con hasta 120 ms de latencia y 2 % de pérdida de paquetes |
| Estabilidad | Al menos 99,5 % de sesiones sin cierres inesperados |
| Continuidad | Si los servicios en línea no responden, los modos sin conexión siguen disponibles |
| Privacidad | Solo datos necesarios; la analítica opcional requiere consentimiento cuando la ley lo exige |

### 13.2 Tiendas

Verificado el 25/12/2026 mediante resúmenes de búsqueda, no en el texto completo de los acuerdos. Debe confirmarse en los portales de desarrollo antes de comprometer el diseño.

| Tienda | Condición | Impacto |
|---|---|---|
| Epic | Los multijugador deben permitir crossplay entre tiendas de PC ([PC Gamer][pcg]) | RF-30 es obligatorio |
| Epic | Si el juego tiene logros en otra tienda de PC, debe tenerlos en Epic | Lista de logros única |
| Epic | Ofrece reparto de ingresos 88 % / 12 %, con un tramo inicial de 100 % para el desarrollador ([Epic][epic]) | Proyección económica |
| Steam | Los DLC y las compras dentro del juego deben usar Steam Wallet ([Steamworks][mtx]) | RF-62 |
| Steam | El cuestionario de contenido pide declarar el uso de IA en contenido del juego ([Steamworks][survey]) | Registrar el origen de cada recurso |

[pcg]: https://www.pcgamer.com/games/third-person-shooter/amidst-upset-over-space-marine-2-automatically-installing-epic-online-services-epic-says-pc-crossplay-is-a-requirement-for-all-multiplayer-games-on-its-store/
[epic]: https://store.epicgames.com/distribution/revenue-programs/revenue-share
[mtx]: https://partner.steamgames.com/doc/features/microtransactions
[survey]: https://partner.steamgames.com/doc/gettingstarted/contentsurvey?l=english

### 13.3 Métricas

- Porcentaje de jugadores que terminan el tutorial y la primera carrera.
- Retención a 1, 7 y 30 días.
- Tiempo de espera y proporción de bots por partida pública.
- Porcentaje de sesiones jugadas en grupo.
- Tasa de victorias por vehículo y categoría, y efecto de cada powerup en la posición final.
- Porcentaje de jugadores que compran el pase y porcentaje que lo completa.

---

## 14. Criterios de aceptación principales

1. **Powerups.** Dado un jugador con el inventario vacío, cuando atraviesa una cápsula, recibe un powerup, la cápsula desaparece y vuelve a los 4 segundos. En batalla vuelve en otro lugar.
2. **Bots.** Dada una carrera con 15 bots en cualquier pista, todos la terminan sin quedar atascados de forma permanente en 100 simulaciones consecutivas.
3. **Grupo entre tiendas.** Dado un líder en Steam y un amigo en Epic, cuando el amigo ingresa el código, aparece en el grupo y ambos entran en la misma carrera.
4. **Desconexión.** Dado un jugador que pierde la conexión, un bot toma su vehículo; si vuelve antes de 60 segundos, recupera el control.
5. **Compra interrumpida.** Dado un pago confirmado por la tienda y una caída del juego, al reiniciar el artículo se entrega una sola vez.
6. **Pase retroactivo.** Dado un jugador en el nivel 20, cuando compra el pase, recibe las recompensas premium de los niveles 1 a 20.
7. **Equidad.** Dados dos vehículos del mismo arquetipo y categoría con cosméticos distintos, sus estadísticas y colisiones son idénticas.
8. **Sin conexión.** Dado un equipo sin internet y un juego ya activado, el jugador puede completar una Copa contra bots.

---

## 15. Decisiones pendientes

| # | Tema | Supuesto adoptado | Por qué importa |
|---|---|---|---|
| 1 | **Nombre del juego** | "Toybolt" es provisional; reemplaza a "Micro War Machines", descartado por su parecido con *Micro Machines*, marca de Hasbro | Una búsqueda web preliminar no encontró usos del nombre exacto, pero no confirma que esté libre. Revisar marcas (USPTO, EUIPO, INPI), dominio y redes antes de invertir en identidad o abrir la página de la tienda |
| 2 | **Significado de "pase de temporada"** | Pase por niveles con recompensas cosméticas | También puede significar un paquete de DLC prepago; cambiaría la sección 10.2 |
| 3 | **Precios** | Sin definir | Requiere análisis de juegos comparables y precios regionales |
| 4 | **Compras compartidas entre tiendas** | Los cosméticos siguen a la cuenta vinculada | Confirmar que los términos de ambas tiendas lo permiten |
| 5 | **Pantalla dividida** | Fuera de 1.0 | Es atractiva para el género, pero afecta rendimiento, interfaz y cámara; agregarla tarde es costoso |
| 6 | **Servidores** | Autoridad del servidor en partidas públicas | Es un costo mensual que la compra única debe sostener |
| 7 | **Motor** | Godot 4.7.2, propuesto en la [especificación técnica](especificacion-tecnica.md) y sujeto a sus pruebas previas | Condiciona equipos mínimos, red y contratación |
| 8 | **Descuento en paquetes (RF-59)** | Se mantiene el requisito | Epic podría exigir precio fijo por oferta. De ser así, no se ofrecería un paquete a quien ya posee parte de su contenido |

### Riesgos principales

| Riesgo | Mitigación |
|---|---|
| Pocos jugadores en línea al lanzar | Crossplay, relleno con bots y pocas colas públicas |
| Desequilibrio entre categorías | Una categoría por defecto y límite del 3 % en modo mixto |
| El ritmo de temporadas supera la capacidad del equipo | Tener la segunda temporada terminada antes de lanzar 1.0 |
| Rechazo a compras adicionales en un juego pago | Solo cosméticos, contenido jugable gratuito y pase que no vence |
| Alcance excesivo | Validar el MVP antes de producir el resto de las pistas |

---

## 16. Fases

| Fase | Contenido | Condición para avanzar |
|---|---|---|
| MVP | Cocina, 2 vehículos, 4 powerups, bots en Normal y carrera en línea básica | Los participantes de las pruebas quieren volver a jugar y el vuelo resulta controlable |
| Alfa | 3 categorías, 4 escenarios, todos los powerups, grupos | Todos los sistemas de 1.0 funcionan de principio a fin |
| Beta | 36 pistas, crossplay, tienda y pase en entorno de prueba | Se cumplen los criterios de la sección 14 |
| 1.0 | Lanzamiento simultáneo en Steam y Epic con la primera temporada | Aprobación de ambas tiendas |
| Post | Temporadas, clasificatoria, vehículos acuáticos | Según métricas |
