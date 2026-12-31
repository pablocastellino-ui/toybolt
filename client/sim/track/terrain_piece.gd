class_name TerrainPiece
extends RefCounted
## Pieza de terreno sorpresa puesta en una carrera. Guarda exactamente los valores que viajan
## por la red: cliente y servidor arman la misma lámina, la misma loma y los mismos sueltos.

enum Kind { PUDDLE, MUD, MOUND, CARDBOARD, LITTER, BOX }

## Radio por tipo (mínimo, máximo), en el orden de Kind. En el cartón es la mitad del largo.
const RADII: Array[Vector2] = [Vector2(3.0, 6.0), Vector2(3.0, 5.0), Vector2(4.0, 6.0),
		Vector2(3.0, 4.5), Vector2(1.2, 1.5), Vector2(1.0, 1.3)]
const MAX_PIECES: int = 64
## Escalas de la red: posición hasta ±1023 u y radio hasta 15,9 u.
const POSITION_SCALE: float = 32.0
const RADIUS_SCALE: float = 16.0
const YAW_STEPS: int = 256
const SEGMENTS: int = 24
## Fracción del radio que puede entrar el borde irregular.
const IRREGULARITY: float = 0.22
const MOUND_HEIGHT: Vector2 = Vector2(0.6, 1.1)
## Cartón: borde levantado y bisel con que ese borde y los costados bajan al piso, para que
## ningún lado sea una pared.
const CARDBOARD_LIP: float = 0.6
const CARDBOARD_CHAMFER: float = 1.8

var kind: Kind = Kind.PUDDLE
var position: Vector3 = Vector3.ZERO
var radius: float = 3.0
var yaw_step: int = 0
## Detalle propio del tipo. Cartón: bit 0 borde levantado, el resto elige el ancho.
var variant: int = 0


static func create(piece_kind: Kind, at: Vector3, yaw: int, size: float,
		detail: int = 0) -> TerrainPiece:
	var piece := TerrainPiece.new()
	piece.kind = piece_kind
	piece.position = (at * POSITION_SCALE).round() / POSITION_SCALE
	piece.yaw_step = posmod(yaw, YAW_STEPS)
	piece.variant = posmod(detail, 256)
	piece.radius = roundi(clampf(size, RADII[piece_kind].x, RADII[piece_kind].y)
			* RADIUS_SCALE) / RADIUS_SCALE
	return piece


func yaw() -> float:
	return TAU * yaw_step / YAW_STEPS


## Eje largo del cartón en el piso; el borde levantado queda hacia ese lado.
func forward() -> Vector3:
	return Vector3(cos(yaw()), 0.0, sin(yaw()))


func raised() -> bool:
	return kind == Kind.CARDBOARD and variant & 1 == 1


## Mitad del ancho del cartón (4 a 6 u de ancho).
func half_width() -> float:
	return 2.0 + ((variant >> 1) % 9) * 0.125


## Radio en planta que contiene toda la pieza.
func reach() -> float:
	return Vector2(radius, half_width()).length() if kind == Kind.CARDBOARD else radius


func mound_height() -> float:
	return lerpf(MOUND_HEIGHT.x, MOUND_HEIGHT.y,
			(radius - RADII[Kind.MOUND].x) / (RADII[Kind.MOUND].y - RADII[Kind.MOUND].x))


## Distancia del centro al borde en la dirección dada (ángulo en el plano x, z). Nunca pasa
## de reach().
func edge(angle: float) -> float:
	var turn: float = angle - yaw()
	if kind == Kind.CARDBOARD:
		return minf(radius / maxf(absf(cos(turn)), 0.001),
				half_width() / maxf(absf(sin(turn)), 0.001))
	var phase: float = yaw_step * 0.37
	var wave: float = 0.5 + 0.25 * sin(3.0 * turn + phase) + 0.25 * sin(5.0 * turn + phase * 2.3)
	return radius * (1.0 - IRREGULARITY * wave)


## Borde en planta a la altura de la pieza.
func outline() -> PackedVector3Array:
	var points := PackedVector3Array()
	if kind == Kind.CARDBOARD:
		var along: Vector3 = forward() * radius
		var across: Vector3 = forward().cross(Vector3.UP) * half_width()
		for corner: Vector3 in [along + across, -along + across, -along - across,
				along - across]:
			points.append(position + corner)
		return points
	for index: int in SEGMENTS:
		var angle: float = TAU * index / SEGMENTS
		points.append(position + Vector3(cos(angle), 0.0, sin(angle)) * edge(angle))
	return points


## Si el punto está sobre la pieza, mirando solo en planta.
func covers(point: Vector3) -> bool:
	var x: float = point.x - position.x
	var z: float = point.z - position.z
	var distance: float = x * x + z * z
	var most: float = reach()
	if distance > most * most:
		return false
	var limit: float = edge(atan2(z, x))
	return distance <= limit * limit


## Altura de la loma sobre su piso a dist del centro: tangente al piso en el borde y arriba.
func mound_height_at(angle: float, dist: float) -> float:
	var rim: float = edge(angle)
	if dist >= rim:
		return 0.0
	return mound_height() * 0.5 * (1.0 + cos(PI * dist / rim))


func equals(other: TerrainPiece) -> bool:
	return kind == other.kind and position == other.position and radius == other.radius \
			and yaw_step == other.yaw_step and variant == other.variant
