class_name ArenaBounds
extends RefCounted
## Bordes de una arena vistos como un corredor: centro, rumbo y costado de la pared más
## cercana, para que el borde suave de aviones y naves haga las mismas cuentas que en la pista.


## Marco del corredor en un punto.
class Frame:
	var center: Vector3 = Vector3.ZERO
	var along: Vector3 = Vector3.FORWARD
	## Hacia la derecha de along; en la arena, hacia la pared.
	var side: Vector3 = Vector3.RIGHT
	var half_width: float = 0.0


## El de la curva de la pista, o el de la arena.
static func corridor(track: TrackDefinition, position: Vector3, hint: float,
		margin: float) -> Frame:
	if track.is_arena():
		return frame(track.arena, position, margin)
	var result := Frame.new()
	var offset: float = track.closest_offset_near(position, hint)
	result.center = track.point_at(offset)
	result.along = track.direction_at(offset)
	result.side = result.along.cross(Vector3.UP).normalized()
	result.half_width = track.corridor_half_width
	return result


## En una esquina (a menos de margin de las dos paredes) el costado apunta a la esquina, así
## se limitan los dos ejes. El centro queda a la altura del piso.
static func frame(arena: Rect2, position: Vector3, margin: float) -> Frame:
	var middle: Vector2 = arena.get_center()
	var half: Vector2 = arena.size * 0.5
	var from_x: float = position.x - middle.x
	var from_z: float = position.z - middle.y
	var gap_x: float = half.x - absf(from_x)
	var gap_z: float = half.y - absf(from_z)
	var out_x := Vector3.RIGHT if from_x >= 0.0 else Vector3.LEFT
	var out_z := Vector3.BACK if from_z >= 0.0 else Vector3.FORWARD
	var result := Frame.new()
	var gap: float = minf(gap_x, gap_z)
	if gap_x < margin and gap_z < margin:
		result.side = (out_x * (margin - gap_x) + out_z * (margin - gap_z)).normalized()
		result.half_width = minf(half.x, half.y)
	elif gap_x <= gap_z:
		result.side = out_x
		result.half_width = half.x
	else:
		result.side = out_z
		result.half_width = half.y
	result.along = Vector3.UP.cross(result.side)
	result.center = Vector3(position.x, 0.0, position.z) - result.side * (result.half_width - gap)
	return result


static func clamp_position(arena: Rect2, position: Vector3) -> Vector3:
	position.x = clampf(position.x, arena.position.x, arena.end.x)
	position.z = clampf(position.z, arena.position.y, arena.end.y)
	return position


## Sujeta el vehículo al rectángulo, por si el borde tiene un hueco.
static func hold(vehicle: VehicleState, arena: Rect2) -> void:
	var held: Vector3 = clamp_position(arena, vehicle.position)
	if held.x != vehicle.position.x:
		vehicle.linear_velocity.x = 0.0
	if held.z != vehicle.position.z:
		vehicle.linear_velocity.z = 0.0
	vehicle.position = held
