# Grupos, emparejamiento y carreras (etapa 6)

Contrato entre el cliente, la API, el GameHost y el servidor de carrera de Godot. Usa las convenciones de [README.md](README.md): errores, sesión y formato JSON.

## Alcance

| Incluido | Fuera, y por qué |
|---|---|
| Grupos, códigos, invitaciones, liderazgo, privacidad (RF-38 a RF-46) | Votación de pista (RF-33): hay una sola pista terminada |
| Amigos del juego, bloqueos, denuncias, chat de grupo y filtros (RF-40, RF-48 a RF-51) | Frases predefinidas en carrera (RF-47): las partidas públicas no tienen comunicación por ahora |
| Emparejamiento por habilidad y tamaño de grupo, con bots a los 45 s (RF-30 a RF-32) | Latencia entre regiones (RF-31): hay una sola región |
| Partidas privadas: pista, vueltas, categoría y bots (RF-37) | Dificultad y powerups configurables: solo existe Normal |
| GameHost, DTLS, pases firmados, reconexión y espera por abandonos (RF-34 a RF-36) | XP y Tornillos: etapa 8 |

## Dos tiendas de prueba

Para probar el juego entre tiendas, la API admite dos: `fake` (`Stores:Fake`) y `fake2` (`Stores:Fake2`), cada una con su proceso, dirección y clave. Las rutas son `POST /v1/auth/fake` y `POST /v1/auth/fake2`. El mismo usuario en cada una es un jugador distinto.

## API

Todo pedido de grupos lleva `X-Toybolt-Protocol: <versión del protocolo de carrera>`, un entero. Sin ella o mal formada: `400 invalid_request`.

### Perfil, amigos y moderación

`GET /profile` y la sesión agregan `friendCode`: 8 caracteres.

| Método y ruta | Pedido | Respuesta |
|---|---|---|
| `GET /friends` | | `{"friends":[Persona],"incoming":[Persona],"outgoing":[Persona]}` |
| `POST /friends/requests` | `{"friendCode"}` o `{"playerId"}` | `204`. `404 player_not_found`, `409 already_friends`, `400 invalid_request` a uno mismo. Si el otro ya la había enviado, quedan como amigos. Hacia quien te bloqueó responde `204` sin efecto |
| `POST /friends/{playerId}/accept` | | `204`, `404 request_not_found` |
| `DELETE /friends/{playerId}` | | `204`. Elimina la amistad, rechaza o cancela la solicitud |
| `GET /blocks` | | `{"players":[{"playerId","displayName"}]}` |
| `PUT /blocks/{playerId}`, `DELETE /blocks/{playerId}` | | `204`. Bloquear elimina la amistad y las invitaciones entre ambos |
| `POST /reports` | `{"playerId","reason","comment"?,"matchId"?}` | `204`. `reason`: `cheating`, `abuse`, `name`, `other`. `comment`: hasta 500 |

**Persona:** `{"playerId","displayName","online","groupId"}`. `groupId` solo aparece si puedes entrar a su grupo sin invitación; si no, nulo.

### Grupos

| Método y ruta | Quién | Pedido | Respuesta |
|---|---|---|---|
| `POST /groups` | Sin grupo | | `201` Grupo. `409 already_in_group` |
| `GET /groups/current` | | | `{"group": Grupo o null}` |
| `POST /groups/join` | Sin grupo | Uno de `{"code"}`, `{"inviteId"}`, `{"inviteToken"}`, `{"groupId"}` | `200` Grupo. Errores abajo |
| `POST /groups/leave` | Integrante | | `204` |
| `PUT /groups/ready` | Integrante | `{"ready"}` | `204` |
| `PUT /groups/settings` | Líder | `{"privacy"?,"mode"?,"category"?,"track"?,"laps"?,"participants"?}` | `200` Grupo |
| `POST /groups/leader`, `POST /groups/kick` | Líder | `{"playerId"}` | `204`. `404 member_not_found` |
| `POST /groups/invites` | Integrante | `{"playerId"}`, un amigo | `204`. `404 player_not_found` |
| `DELETE /groups/invites/{id}` | Invitado | | `204`, rechazar |
| `POST /groups/invite-tokens` | Integrante | | `201 {"token"}`. Para invitar por la tienda: un uso, 5 minutos |
| `POST /groups/messages` | Integrante | `{"text"}`, 1 a 200 | `204`. `429 rate_limited`: 5 cada 10 s |
| `POST /groups/start` | Líder | | `202`. Busca o lanza la carrera, según `mode` |
| `POST /groups/cancel` | Integrante | | `204`. Cancela la búsqueda |

Sin grupo: `409 not_in_group`. Sin ser líder: `403 not_leader`. Cambiar ajustes, expulsar o transferir mientras busca o corre: `409 group_busy`, salvo expulsar en carrera, que se permite.

**Errores de `join`:** `404 invalid_code`, `404 invite_expired`, `409 group_full`, `409 version_mismatch`, `409 already_in_group`, `403 group_private`, `429 rate_limited` (10 códigos por minuto y jugador).

**Errores de `start`:** `409 not_ready`, `409 group_too_large` (pública con más de 4), `409 group_busy`, `403 cooldown` con `"retryAfterSeconds"` dentro de `error`, `503 no_capacity`.

**Grupo:** `{"id","revision","leaderId","code","privacy","mode","category","track","laps","participants","status","searchSeconds","members":[{"playerId","displayName","ready","online","racing","joinedAt"}]}`

- `privacy`: `invite`, `friends` (amigos del líder entran con `groupId`) o `code`. Por defecto `code`. `code` es nulo si la privacidad no es `code`; cambia cada vez que se vuelve a ella. 6 caracteres sin `0`, `O`, `1` ni `I`; se aceptan minúsculas.
- `mode`: `public` o `private`. `category`: `ground`, `air` o `space`. En pública, pista, vueltas y participantes son fijos: `kitchen`, 3 y 16.
- En privada: `track` de una lista (`kitchen`, `backyard`, `bedroom`, `hospital`, `school`, `playroom`, `camping`, `park`, `sidewalk`, `square`, `farm`, `ship`, `test_track`; salvo `kitchen` y `test_track`, cada una admite también los sufijos `_2` y `_3`, sus otros recorridos), `laps` 1 a 10, `participants` 2 a 16. Los lugares sin jugador son bots, así que el valor efectivo es al menos la cantidad de integrantes.
- `status`: `menu`, `searching`, `starting` o `racing` (algún integrante sigue en una carrera). El líder debe estar listo igual que el resto. Al empezar una carrera, todos quedan no listos.
- Hasta 8 integrantes. Entrar con el grupo en carrera se permite: se espera a la siguiente. Si busca, entrar cancela la búsqueda.
- Si sale el líder, sigue el integrante más antiguo. Sin integrantes, el grupo se elimina.
- `revision` aumenta con cada cambio. El cliente descarta las menores.
- La versión del protocolo la fija quien crea el grupo.

### Carrera

**Partida:** `{"id","mode","category","track","laps","participants","host","port","certificate","ticket","seat","players":[{"seat","playerId","displayName"}]}`. `certificate` es PEM; `ticket`, base64.

| Método y ruta | Respuesta |
|---|---|
| `GET /matches/current` | `{"match": Partida o null}`: la carrera en curso de la que no se salió, con un pase nuevo |
| `POST /matches/{id}/ticket` | `{"ticket"}`. `404 match_not_found` si terminó, no participa o la abandonó |

### WebSocket `GET /v1/ws`

Lleva `Authorization` y `X-Toybolt-Protocol`. Solo el servidor envía datos útiles; las acciones van por HTTP. Una conexión por jugador: la nueva reemplaza a la vieja, que se cierra con código 4000. El cliente reintenta con espera creciente.

| `type` | Contenido |
|---|---|
| `state` | Al conectar: `{"group","invites","match"}` |
| `group` | `{"group": Grupo o null, "reason"}`. `reason`: nulo, `kicked` o `closed` |
| `invites` | `{"invites":[{"id","fromPlayerId","fromDisplayName","expiresAt"}]}`, lista completa |
| `friends` | Cambió la lista o la presencia: volver a pedir `GET /friends` |
| `chat` | `{"playerId","displayName","text","sentAt"}` |
| `search` | `{"status","reason"}`. `cancelled` con `member_offline`, `member_left`, `member_joined`, `by_player` o `no_capacity` |
| `match` | `{"match": Partida}`: conectarse |
| `result` | `{"matchId","outcome","players":[{"seat","position","finishTick","status"}]}` |

- Conectado significa tener el WebSocket abierto, con 10 s de gracia. Pasados, se cancela la búsqueda del grupo; a los 60 s sale del grupo, salvo que siga en una carrera.
- Los mensajes de alguien bloqueado, en cualquier sentido, no se entregan. El texto pasa por el filtro. Se guardan 30 días.

### Emparejamiento

- Una cola por protocolo y categoría, formada con los grupos que buscan. Se revisa cada segundo.
- Habilidad por jugador y categoría: media 25, incertidumbre 25/3. Se actualiza con Plackett-Luce (Weng-Lin) solo en públicas terminadas y solo entre jugadores. La del grupo es el promedio.
- Un grupo entra si la diferencia con el promedio no supera un margen de 4, que crece 4 cada 10 s de la espera más larga. Nunca se separa un grupo.
- Con 16 jugadores empieza. A los 45 s del más antiguo empieza con bots (`Matchmaking:BotFillSeconds`).
- Sin lugar en el GameHost, siguen en la cola y se reintenta a los 10 s.
- **Abandonos (RF-36):** cuentan los estados `left` y `disconnected` en públicas de las últimas 24 h. El primero no penaliza; con dos, 5 min de espera desde el último; con tres o más, 15.

## GameHost

Proceso `Toybolt.GameHost`, puerto local 5082. Cabecera `X-Internal-Key`, distinta de las demás claves. Lanza un servidor de Godot por carrera.

| Método y ruta | Pedido | Respuesta |
|---|---|---|
| `GET /health` | | `{"status","running","max"}` |
| `POST /matches` | `{"matchId","category","track","laps","participants","players","ticketKey"}`. `players`: cantidad; `ticketKey`: 32 bytes en hexadecimal | `201 {"host","port","certificate"}` cuando el servidor ya escucha. Repetir el mismo `matchId` devuelve lo mismo. `503 no_capacity`, `502 start_failed` |
| `DELETE /matches/{id}` | | `204`, detiene la carrera |

El GameHost avisa a la API, con la misma cabecera y reintentos hasta que responda:

| Ruta | Pedido |
|---|---|
| `POST /internal/matches/{id}/players/{seat}/gone` | `{"status"}`: `left` o `disconnected` |
| `POST /internal/matches/{id}/result` | `{"outcome","players":[{"seat","position","finishTick","status"}]}`. `outcome`: `finished`, `abandoned` o `failed` (el proceso cayó; `players` vacío) |

Ambos son idempotentes. La API cierra como `failed` una carrera sin resultado a los 30 minutos y, al arrancar, las que quedaron a medio lanzar. Al reiniciarse el GameHost se pierden sus carreras: la API lo nota porque ya no las conoce (`GET /matches/{id}` da `404`) en una revisión cada 30 s.

Certificado autofirmado nuevo por carrera, con nombre `toybolt-race`. La clave privada y `ticketKey` pasan al proceso por variables de entorno, nunca por argumentos ni registros.

## Servidor de carrera

```
<godot> --headless ... res://server/net_server_main.tscn -- --match --bind=<dirección> --port=N
  --track=ID --category=ground|air|space --participants=N --laps=N --players=N
```

| Variable | Contenido |
|---|---|
| `TOYBOLT_MATCH_ID` | UUID |
| `TOYBOLT_TICKET_KEY` | 64 caracteres hexadecimales |
| `TOYBOLT_TLS_KEY`, `TOYBOLT_TLS_CERT` | PEM |

**Pase, 37 bytes:** `asiento u8 | vencimiento u32 LE (segundos Unix) | HMAC-SHA256`. La clave es `ticketKey` y el mensaje, `"toybolt-ticket-v1"` en ASCII, los 16 bytes del UUID en el orden en que se escribe, el asiento y el vencimiento. Vale 2 minutos y puede usarse más de una vez en ese plazo: el último en entrar toma el asiento.

- Los asientos van de 0 a `players - 1`, uno por jugador, reservados desde el arranque. El resto son bots.
- Con `--match` todo va por DTLS y nadie entra sin pase o sin el secreto de reconexión.
- Empieza cuando todos los asientos están conectados y listos, o a los 30 s con al menos uno conectado. Quien falta entra después con su pase; mientras, conduce un bot.
- Sin ningún jugador a los 60 s, o si todos se fueron, termina como `abandoned`.
- Una sola carrera por proceso.

Líneas JSON en la salida estándar que lee el GameHost (ignora las demás):

| `event` | Campos |
|---|---|
| `server_started` | Ya escucha |
| `player_gone` | `seat`, `status`: `left` (salió o fue expulsado) o `disconnected` (venció su reserva) |
| `match_result` | `outcome`, `players`: `seat`, `position`, `finish_tick` (-1 si no llegó), `status` (`finished`, `left` o `disconnected`). Uno por asiento de jugador. En `abandoned` la posición es 0 |

## Muestras del pase

`backend/samples/ticket.json` tiene pases de ejemplo. Las pruebas de .NET y de Godot leen el mismo archivo.
