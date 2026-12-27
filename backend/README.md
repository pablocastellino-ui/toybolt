# Backend de Toybolt

Identidad, compras e inventario (etapa 5), y grupos, amigos y emparejamiento (etapa 6), con dos **tiendas de prueba** en lugar de Steam y Epic. El contrato de la etapa 6 está en [`SOCIAL.md`](SOCIAL.md).

| Proyecto | Función |
|---|---|
| `src/Toybolt.Domain` | Entidades y estados, sin dependencias |
| `src/Toybolt.Api` | API HTTP y PostgreSQL. Única autoridad sobre cuentas, órdenes e inventario |
| `src/Toybolt.FakeStore` | Tienda de prueba, en un proceso aparte. Guarda todo en memoria |
| `src/Toybolt.GameHost` | Lanza un servidor de Godot por carrera e informa el resultado. Solo para la red interna |
| `tests/Toybolt.Api.Tests` | Pruebas con PostgreSQL real en contenedor |
| `tests/Toybolt.GameHost.Tests` | Pruebas del GameHost con un servidor simulado (`tests/Toybolt.FakeGameServer`) |

La tienda de prueba imita las dos caras de una tienda: el SDK que usa el cliente (`/sdk`) y la API web que usa el backend (`/web`). No cobra ni pide contraseña, así que nunca debe quedar accesible fuera del equipo.

## Convenciones

- JSON en camelCase. Identificadores UUID. Fechas UTC en ISO 8601. Importes en unidades mínimas (`199` = 1,99) con moneda ISO 4217.
- Errores: código HTTP y `{"error":{"code":"...","message":"..."}}`. El cliente decide por `code`, nunca por el mensaje.
- `Authorization: Bearer <accessToken>` en todo `/v1`, salvo `/v1/auth/*`.
- Puertos locales, solo en `127.0.0.1`: API 5080, tiendas de prueba 5081 y 5083, GameHost 5082. Las carreras usan UDP 7777 a 7792.

## API (`/v1`)

| Método y ruta | Pedido | Respuesta |
|---|---|---|
| `GET /health` (sin `/v1`) | | `200 {"status":"healthy"}`, o `503 {"status":"degraded"}` sin base de datos |
| `POST /auth/fake` | `{"ticket"}` | `200` Sesión. `401 invalid_ticket`, `503 store_unavailable`, `404` si la tienda de prueba está desactivada |
| `POST /auth/refresh` | `{"refreshToken"}` | `200` Sesión. `401 invalid_refresh_token` |
| `GET /profile` | | `{"playerId","displayName","provider"}` |
| `GET /inventory` | | `{"items":[{"productId","orderId","grantedAt"}]}`, sin los revocados |
| `GET /store` | | `{"products":[{"id","name","description","amountMinor","currency","owned"}]}` |
| `POST /store/orders` | `{"productId"}` y cabecera `Idempotency-Key` (1 a 64 caracteres) | `201` Orden nueva, `200` si ya existía. `400 invalid_request`, `404 product_not_found`, `409 already_owned`, `409 idempotency_conflict`, `503 store_unavailable` |
| `POST /store/orders/{id}/confirm` | | `200` Orden con su estado real. `404 order_not_found`, `503 store_unavailable` |
| `GET /store/orders` | | `{"orders":[Orden]}`, de la más nueva a la más vieja |
| `POST /store/orders/{id}/acknowledge` | | `204`. Marca como visto el aviso de reembolso |

**Sesión:** `{"accessToken","expiresInSeconds","refreshToken","profile":{"playerId","displayName","provider"}}`

**Orden:** `{"id","productId","productName","amountMinor","currency","status","storeTransactionId","createdAt","updatedAt","noticePending"}`. `status` es `created`, `authorized`, `paid`, `delivered`, `refunded`, `cancelled` o `failed`. `noticePending` es verdadero en un reembolso que el jugador todavía no vio.

### Reglas

- El acceso dura 15 minutos. La renovación dura 30 días, se guarda solo como hash y cambia en cada uso. Reusar una ya cambiada revoca toda su familia.
- La cuenta se crea en el primer inicio de sesión (RF-67). Proveedor más id externo es único, también con dos inicios simultáneos.
- El precio sale siempre del catálogo del backend; el cliente solo envía el id del producto.
- Primero se guarda la orden y después se abre la transacción en la tienda con el id de la orden. Repetir el pedido con la misma clave devuelve la misma orden; con otro producto, `idempotency_conflict`.
- Hay como máximo una orden abierta por jugador y producto. Pedirla con otra clave devuelve la que ya estaba abierta.
- `confirm` consulta a la tienda; nunca cree lo que diga el cliente. Puede repetirse sin efectos: el artículo se entrega una sola vez, en la misma transacción que cambia la orden (RF-63).
- Las órdenes abiertas se reconcilian al iniciar sesión y también cada minuto en segundo plano (RF-64). Los reembolsos retiran el artículo (RF-65).
- Una falla de la tienda durante la reconciliación no impide iniciar sesión.

## Tienda de prueba

Usuarios fijos: `ana`, `beto` y `carla`, amigos entre sí.

### SDK (cliente). `Authorization: Bearer <sdkToken>`, salvo el login

| Método y ruta | Pedido | Respuesta |
|---|---|---|
| `POST /sdk/login` | `{"user"}` | `{"sdkToken","userId","displayName"}`. `404 user_not_found` |
| `POST /sdk/ticket` | | `{"ticket"}`: un solo uso, vence a los 2 minutos |
| `GET /sdk/friends` | | `{"friends":[{"userId","displayName","online"}]}`. `online`: usó el SDK en los últimos 10 s |
| `POST /sdk/invites` | `{"toUserId","connect"}` | `201 {"id"}`. `connect`: texto opaco de hasta 256 caracteres. `404 user_not_found` |
| `GET /sdk/invites` | | `{"invites":[{"id","fromUserId","fromDisplayName","connect"}]}`. Vencen a los 5 minutos |
| `DELETE /sdk/invites/{id}` | | `204`, aceptada o rechazada |
| `GET /sdk/transactions/{id}` | | `{"id","productName","amountMinor","currency","status"}`. `404 transaction_not_found` |
| `POST /sdk/transactions/{id}/authorize` o `/cancel` | | `204`. `409 invalid_state` |

### Web (backend). Cabecera `X-Publisher-Key`

| Método y ruta | Pedido | Respuesta |
|---|---|---|
| `POST /web/tickets/verify` | `{"ticket"}` | `{"userId","displayName"}`. `401 invalid_ticket` |
| `POST /web/transactions` | `{"orderId","userId","productId","productName","amountMinor","currency"}` | Transacción. Repetir el mismo `orderId` devuelve la existente |
| `GET /web/transactions/by-order/{orderId}` | | Transacción. `404 transaction_not_found` |
| `POST /web/transactions/by-order/{orderId}/finalize` | | Transacción. Solo desde `authorized`; repetirlo ya cobrada no cambia nada. `409 invalid_state` |
| `GET /web/refunds` | | `{"orderIds":[...]}` |
| `POST /web/transactions/by-order/{orderId}/refund` | | Transacción. Simula un reembolso hecho por la tienda. `409 invalid_state` |

**Transacción:** `{"id","orderId","status"}`, con `status` `pending`, `authorized`, `completed`, `cancelled` o `refunded`.
