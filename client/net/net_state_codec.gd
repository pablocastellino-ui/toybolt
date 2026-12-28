class_name NetStateCodec
extends RefCounted
## Estado de carrera: vehículos compactos, bloque propio con precisión completa,
## cápsulas, misiles y relojes. No lleva la semilla ni la memoria de los bots.

const NO_VEHICLE: int = 255
const MAX_MISSILES: int = 32
const OFFSET_SCALE: float = 8.0
const YAW_SCALE: float = 16.0
const ROTATION_STEPS: int = 1023
const ROTATION_LIMIT: float = 0.70710678
const SPIN_SCALE: float = 5.0
## Tamaño máximo del paquete de estado; los obstáculos ocupan lo que sobre.
const MAX_STATE_BYTES: int = 1100
const MAX_AWAKE: int = 16
## Entradas por paquete que rotan: dormidos fuera de su lugar y en su lugar.
const RESTING_PER_PACKET: int = 2

# Indicadores de un obstáculo suelto.
const MOVABLE_HOME: int = 1
const MOVABLE_SLEEPING: int = 2

# Indicadores del vehículo compacto.
const GROUNDED: int = 1
const FINISHED: int = 2
const MISSED: int = 4
const RESPAWNING: int = 8
const TURBO: int = 16
const BUBBLE: int = 32
const SLOW: int = 64
const USE_HELD: int = 128
# Segundo byte de indicadores.
const MAGNET: int = 1
const GIANT: int = 2

# Byte de indicadores de un misil; los rebotes ocupan los dos bits altos.
const HUGS_GROUND: int = 1
const BACKWARD: int = 2
const DEFLECTED: int = 4
const BOUNCES_SHIFT: int = 3
const MAX_BOUNCES: int = 3

# Campos opcionales del bloque propio.
const OWN_ANGULAR: int = 1
const OWN_CRUISE: int = 2
const OWN_KNOCK: int = 4
const OWN_DRIFT: int = 8
const OWN_TURBO: int = 16
const OWN_RESPAWN: int = 32
const OWN_WRONG_WAY: int = 64
const OWN_FINISH: int = 128
const OWN_STUCK: int = 256
const OWN_IMMUNITY: int = 512
const OWN_BUBBLE: int = 1024
const OWN_SLOW: int = 2048
const OWN_BUMP: int = 4096
const OWN_AIR: int = 8192
const OWN_FLIGHT: int = 16384
const OWN_EXIT: int = 32768


## Partes comunes a todos los destinatarios; se codifican una vez por envío.
static func encode_shared(state: RaceState, inputs: Array[VehicleInput]) -> Dictionary:
	var vehicles: Array[PackedByteArray] = []
	for vehicle: VehicleState in state.vehicles:
		var writer := NetWriter.new()
		var input: VehicleInput = inputs[vehicle.id] if vehicle.id < inputs.size() \
				else VehicleInput.new()
		_write_vehicle(writer, vehicle, input)
		vehicles.append(writer.data())
	var capsules := NetWriter.new()
	var count: int = state.capsule_ticks.size()
	capsules.u8(count)
	var mask := PackedByteArray()
	mask.resize((count + 7) >> 3)
	for index: int in count:
		if state.capsule_ticks[index] == 0:
			mask[index >> 3] |= 1 << (index & 7)
	capsules.bytes(mask)
	var missiles := NetWriter.new()
	missiles.u8(mini(state.missiles.size(), MAX_MISSILES))
	for index: int in mini(state.missiles.size(), MAX_MISSILES):
		_write_missile(missiles, state.missiles[index])
	var shared: Dictionary = {"vehicles": vehicles, "capsules": capsules.data(),
			"missiles": missiles.data()}
	_encode_movables(state, shared)
	return shared


# Cada obstáculo se codifica una vez; qué entra en el paquete se elige por destinatario.
static func _encode_movables(state: RaceState, shared: Dictionary) -> void:
	var entries: Array[PackedByteArray] = []
	var awake := PackedInt32Array()
	var displaced := PackedInt32Array()
	var home := PackedInt32Array()
	for movable: MovableState in state.movables:
		var writer := NetWriter.new()
		_write_movable(writer, movable)
		entries.append(writer.data())
		if not movable.sleeping:
			awake.append(movable.id)
		elif movable.moved:
			displaced.append(movable.id)
		else:
			home.append(movable.id)
	shared["movables"] = entries
	shared["awake"] = awake
	shared["displaced"] = displaced
	shared["home"] = home


static func _write_movable(writer: NetWriter, movable: MovableState) -> void:
	writer.u8(movable.id)
	var resting_home: bool = movable.sleeping and not movable.moved
	writer.u8((MOVABLE_HOME if resting_home else 0)
			| (MOVABLE_SLEEPING if movable.sleeping else 0))
	if resting_home:
		return
	writer.position16(movable.position)
	writer.u32(pack_rotation(movable.rotation))
	if movable.sleeping:
		return
	writer.scaled16(movable.linear_velocity.x, NetWriter.VELOCITY_SCALE)
	writer.scaled16(movable.linear_velocity.y, NetWriter.VELOCITY_SCALE)
	writer.scaled16(movable.linear_velocity.z, NetWriter.VELOCITY_SCALE)
	for axis: int in 3:
		writer.i8(clampi(roundi(movable.angular_velocity[axis] * SPIN_SCALE), -127, 127))


static func _read_movable(reader: NetReader) -> MovableState:
	var movable := MovableState.new()
	movable.id = reader.u8()
	var flags: int = reader.ranged(reader.u8(), 0, 3)
	movable.sleeping = flags & MOVABLE_SLEEPING != 0
	movable.moved = flags & MOVABLE_HOME == 0
	if not movable.moved:
		return movable
	movable.position = reader.position16()
	movable.rotation = unpack_rotation(reader.u32())
	if movable.sleeping:
		return movable
	movable.linear_velocity = Vector3(reader.i16(), reader.i16(), reader.i16()) \
			/ NetWriter.VELOCITY_SCALE
	movable.angular_velocity = Vector3(reader.i8(), reader.i8(), reader.i8()) / SPIN_SCALE
	return movable


# Primero los que rotan (son pocos y garantizan la convergencia), después los
# despiertos más cercanos al destinatario mientras quepan.
static func _pick_movables(shared: Dictionary, state: RaceState, own_id: int,
		room: int) -> Array[PackedByteArray]:
	var entries: Array[PackedByteArray] = shared["movables"]
	var picked: Array[PackedByteArray] = []
	var turn: int = floori(float(state.tick) / NetProtocol.STATE_INTERVAL)
	for list: PackedInt32Array in [shared["displaced"], shared["home"]]:
		for index: int in mini(RESTING_PER_PACKET, list.size()):
			var entry: PackedByteArray = entries[list[(turn * RESTING_PER_PACKET + index)
					% list.size()]]
			if entry.size() <= room:
				room -= entry.size()
				picked.append(entry)
	var awake: Array = Array(shared["awake"])
	if own_id < state.vehicles.size():
		var from: Vector3 = state.vehicles[own_id].position
		awake.sort_custom(func(a: int, b: int) -> bool:
			return from.distance_squared_to(state.movables[a].position) \
					< from.distance_squared_to(state.movables[b].position))
	for index: int in mini(MAX_AWAKE, awake.size()):
		var entry: PackedByteArray = entries[awake[index]]
		if entry.size() > room:
			break
		room -= entry.size()
		picked.append(entry)
	return picked


## own_id es el vehículo del destinatario; margin, el adelanto de su última entrada.
static func assemble(shared: Dictionary, state: RaceState, race: int, own_id: int,
		margin: int) -> PackedByteArray:
	var writer := NetWriter.new(NetProtocol.Message.STATE)
	writer.u8(race)
	writer.u32(state.tick)
	var has_deadline: bool = state.finish_deadline >= 0
	writer.u8(state.phase | (4 if has_deadline else 0))
	if has_deadline:
		writer.u32(state.finish_deadline)
	writer.i8(clampi(margin, -128, 127))
	writer.u8(own_id)
	writer.u8(state.vehicles.size())
	writer.bytes(shared["capsules"])
	var vehicles: Array[PackedByteArray] = shared["vehicles"]
	for index: int in vehicles.size():
		if index != own_id:
			writer.bytes(vehicles[index])
	writer.bytes(shared["missiles"])
	var own := NetWriter.new()
	if own_id < state.vehicles.size():
		write_own(own, state.vehicles[own_id])
	var own_data: PackedByteArray = own.data()
	var picked: Array[PackedByteArray] = _pick_movables(shared, state, own_id,
			MAX_STATE_BYTES - writer.data().size() - own_data.size() - 1)
	writer.u8(picked.size())
	for entry: PackedByteArray in picked:
		writer.bytes(entry)
	writer.bytes(own_data)
	return writer.data()


static func encode(state: RaceState, inputs: Array[VehicleInput], race: int, own_id: int,
		margin: int) -> PackedByteArray:
	return assemble(encode_shared(state, inputs), state, race, own_id, margin)


## categories indica la categoría de cada vehículo de la carrera. Devuelve
## {race, tick, phase, finish_deadline, margin, own_id, capsule_ticks, vehicles,
## inputs, missiles, movables}; vacío si no es válido. En capsule_ticks, 0 es disponible.
## movables trae solo una parte; position y rotation no viajan si está en su lugar.
static func decode(data: PackedByteArray, categories: PackedInt32Array) -> Dictionary:
	var reader := NetReader.new(data)
	reader.ranged(reader.u8(), NetProtocol.Message.STATE, NetProtocol.Message.STATE)
	var race: int = reader.u8()
	var tick: int = reader.ranged(reader.u32(), 0, 0x7FFFFFFF)
	var phase_byte: int = reader.ranged(reader.u8(), 0, 7)
	var deadline: int = -1
	if phase_byte & 4 != 0:
		deadline = reader.ranged(reader.u32(), 0, 0x7FFFFFFF)
	var margin: int = reader.i8()
	var own_id: int = reader.u8()
	var count: int = reader.ranged(reader.u8(), categories.size(), categories.size())
	if own_id != NO_VEHICLE:
		reader.ranged(own_id, 0, categories.size() - 1)
	var capsule_count: int = reader.u8()
	var mask: PackedByteArray = reader.bytes((capsule_count + 7) >> 3)
	if reader.failed:
		return {}
	var capsule_ticks := PackedInt32Array()
	capsule_ticks.resize(capsule_count)
	for index: int in capsule_count:
		capsule_ticks[index] = 0 if mask[index >> 3] & (1 << (index & 7)) != 0 else 1
	var vehicles: Array[VehicleState] = []
	var inputs: Array[VehicleInput] = []
	for index: int in count:
		var vehicle := VehicleState.new()
		vehicle.id = index
		vehicle.category = categories[index] as VehicleState.Category
		var input := VehicleInput.new()
		if index != own_id:
			_read_vehicle(reader, vehicle, input)
		vehicles.append(vehicle)
		inputs.append(input)
	var missiles: Array[MissileState] = []
	var missile_count: int = reader.ranged(reader.u8(), 0, MAX_MISSILES)
	for index: int in missile_count:
		missiles.append(_read_missile(reader, count))
	var movables: Array[MovableState] = []
	for index: int in reader.u8():
		movables.append(_read_movable(reader))
		if reader.failed:
			return {}
	if own_id != NO_VEHICLE and not reader.failed:
		read_own(reader, vehicles[own_id])
	if not reader.finished():
		return {}
	return {"race": race, "tick": tick, "phase": phase_byte & 3, "finish_deadline": deadline,
			"margin": margin, "own_id": own_id, "capsule_ticks": capsule_ticks,
			"vehicles": vehicles, "inputs": inputs, "missiles": missiles,
			"movables": movables}


static func pack_rotation(rotation: Quaternion) -> int:
	var values: Array[float] = [rotation.x, rotation.y, rotation.z, rotation.w]
	var largest: int = 0
	for index: int in 4:
		if absf(values[index]) > absf(values[largest]):
			largest = index
	var flip: float = -1.0 if values[largest] < 0.0 else 1.0
	var result: int = largest
	var shift: int = 2
	for index: int in 4:
		if index == largest:
			continue
		var unit: float = clampf(values[index] * flip / ROTATION_LIMIT, -1.0, 1.0)
		result |= roundi((unit + 1.0) * 0.5 * ROTATION_STEPS) << shift
		shift += 10
	return result


static func unpack_rotation(packed: int) -> Quaternion:
	var largest: int = packed & 3
	var values: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var shift: int = 2
	var sum: float = 0.0
	for index: int in 4:
		if index == largest:
			continue
		var unit: float = float((packed >> shift) & ROTATION_STEPS) / ROTATION_STEPS * 2.0 - 1.0
		values[index] = unit * ROTATION_LIMIT
		sum += values[index] * values[index]
		shift += 10
	values[largest] = sqrt(maxf(0.0, 1.0 - sum))
	return Quaternion(values[0], values[1], values[2], values[3]).normalized()


static func _write_vehicle(writer: NetWriter, vehicle: VehicleState,
		input: VehicleInput) -> void:
	var flags: int = (GROUNDED if vehicle.grounded else 0) \
			| (FINISHED if vehicle.is_finished() else 0) \
			| (MISSED if vehicle.checkpoint_missed else 0) \
			| (RESPAWNING if vehicle.respawn_ticks > 0 else 0) \
			| (TURBO if vehicle.turbo_ticks > 0 else 0) \
			| (BUBBLE if vehicle.bubble_ticks > 0 else 0) \
			| (SLOW if vehicle.slow_ticks > 0 else 0) \
			| (USE_HELD if vehicle.use_held else 0)
	var air: bool = vehicle.category == VehicleState.Category.AIR
	var space: bool = vehicle.category == VehicleState.Category.SPACE
	var yaw: float = vehicle.angular_velocity.y if air or space \
			else vehicle.angular_velocity.dot(Basis(vehicle.rotation).y)
	var extra: int = (MAGNET if vehicle.magnet_ticks > 0 else 0) \
			| (GIANT if vehicle.giant_ticks > 0 else 0)
	writer.u8(flags)
	writer.u8(extra)
	writer.position16(vehicle.position)
	writer.u32(pack_rotation(vehicle.rotation))
	writer.scaled16(vehicle.linear_velocity.x, NetWriter.VELOCITY_SCALE)
	writer.scaled16(vehicle.linear_velocity.y, NetWriter.VELOCITY_SCALE)
	writer.scaled16(vehicle.linear_velocity.z, NetWriter.VELOCITY_SCALE)
	writer.i8(clampi(roundi(yaw * YAW_SCALE), -127, 127))
	writer.i8(roundi(clampf(input.steer, -1.0, 1.0) * 127.0))
	writer.u8(roundi(clampf(input.throttle, 0.0, 1.0) * 15.0)
			| (roundi(clampf(input.brake, 0.0, 1.0) * 15.0) << 4))
	if air or space:
		writer.i8(roundi(clampf(input.pitch, -1.0, 1.0) * 127.0))
		writer.u8(_pack_flight(vehicle))
	if space:
		writer.i16(vehicle.dash_ticks)
		# Solo el resorte empuja aparte, y en vertical.
		writer.scaled16(vehicle.knock_velocity.y, NetWriter.VELOCITY_SCALE)
	elif not air:
		writer.u8(clampi(vehicle.air_ticks, 0, 255))
		writer.u8(clampi(vehicle.bounce_ticks, 0, 255))
		writer.u8(clampi(roundi(vehicle.landing_speed), 0, 255))
		writer.i8(vehicle.tilt_ticks)
	writer.u8(NetInputCodec.buttons(input) | (clampi(vehicle.race_position - 1, 0, 7) << 4))
	writer.u8(clampi(vehicle.integrity, 0, 255))
	writer.u16(clampi(vehicle.checkpoints_passed, 0, 65535))
	writer.u8(_pack_inventory(vehicle.inventory))
	writer.u16(clampi(roundi(vehicle.track_offset * OFFSET_SCALE), 0, 65535))
	if flags & RESPAWNING != 0:
		writer.u8(clampi(vehicle.respawn_ticks, 0, 255))
		writer.u8(vehicle.respawn_cause)
	if flags & TURBO != 0:
		writer.u16(clampi(vehicle.turbo_ticks, 0, 65535))
	if flags & BUBBLE != 0:
		writer.u16(clampi(vehicle.bubble_ticks, 0, 65535))
	if flags & SLOW != 0:
		writer.u16(clampi(vehicle.slow_ticks, 0, 65535))
		writer.u8(clampi(roundi(vehicle.slow_factor * 100.0), 0, 100))
	if extra & MAGNET != 0:
		writer.u16(clampi(vehicle.magnet_ticks, 0, 65535))
	if extra & GIANT != 0:
		writer.u16(clampi(vehicle.giant_ticks, 0, 65535))
	if flags & FINISHED != 0:
		writer.u32(vehicle.finish_tick)


static func _read_vehicle(reader: NetReader, vehicle: VehicleState,
		input: VehicleInput) -> void:
	var air: bool = vehicle.category == VehicleState.Category.AIR
	var space: bool = vehicle.category == VehicleState.Category.SPACE
	var flags: int = reader.u8()
	var extra: int = reader.ranged(reader.u8(), 0, MAGNET | GIANT)
	vehicle.grounded = flags & GROUNDED != 0
	vehicle.checkpoint_missed = flags & MISSED != 0
	vehicle.use_held = flags & USE_HELD != 0
	vehicle.position = reader.position16()
	vehicle.rotation = unpack_rotation(reader.u32())
	vehicle.linear_velocity = Vector3(reader.i16(), reader.i16(), reader.i16()) \
			/ NetWriter.VELOCITY_SCALE
	var yaw: float = reader.i8() / YAW_SCALE
	vehicle.angular_velocity = Vector3(0.0, yaw, 0.0) if air or space \
			else Basis(vehicle.rotation).y * yaw
	if air:
		vehicle.cruise_speed = vehicle.linear_velocity.length()
	input.steer = reader.ranged(reader.i8(), -127, 127) / 127.0
	var pedals: int = reader.u8()
	input.throttle = (pedals & 15) / 15.0
	input.brake = (pedals >> 4) / 15.0
	if air or space:
		input.pitch = reader.ranged(reader.i8(), -127, 127) / 127.0
		_unpack_flight(reader, vehicle, reader.u8())
	if space:
		vehicle.dash_ticks = reader.i16()
		vehicle.knock_velocity = Vector3(0.0, reader.i16() / NetWriter.VELOCITY_SCALE, 0.0)
	elif not air:
		vehicle.air_ticks = reader.u8()
		vehicle.bounce_ticks = reader.u8()
		vehicle.landing_speed = reader.u8()
		vehicle.tilt_ticks = reader.ranged(reader.i8(), -Tilt.TICKS, Tilt.TICKS)
	var last: int = reader.ranged(reader.u8(), 0, 127)
	NetInputCodec.set_buttons(input, last & 15)
	vehicle.race_position = (last >> 4) + 1
	vehicle.integrity = reader.ranged(reader.u8(), 0, VehicleState.MAX_INTEGRITY)
	vehicle.checkpoints_passed = reader.u16()
	vehicle.inventory = _unpack_inventory(reader, reader.u8())
	vehicle.track_offset = reader.u16() / OFFSET_SCALE
	if flags & RESPAWNING != 0:
		vehicle.respawn_ticks = reader.u8()
		vehicle.respawn_cause = reader.ranged(reader.u8(), 0,
				VehicleState.RespawnCause.WRECK) as VehicleState.RespawnCause
	if flags & TURBO != 0:
		vehicle.turbo_ticks = reader.u16()
	if flags & BUBBLE != 0:
		vehicle.bubble_ticks = reader.u16()
	if flags & SLOW != 0:
		vehicle.slow_ticks = reader.u16()
		vehicle.slow_factor = reader.ranged(reader.u8(), 0, 100) / 100.0
	if extra & MAGNET != 0:
		vehicle.magnet_ticks = reader.u16()
	if extra & GIANT != 0:
		vehicle.giant_ticks = reader.u16()
	if flags & FINISHED != 0:
		vehicle.finish_tick = reader.ranged(reader.u32(), 0, 0x7FFFFFFF)


## Todo lo necesario para volver a simular el vehículo. Los campos que la
## simulación no lee en la situación actual no viajan.
static func write_own(writer: NetWriter, vehicle: VehicleState) -> void:
	var mask: int = (OWN_ANGULAR if vehicle.angular_velocity != Vector3.ZERO else 0) \
			| (OWN_CRUISE if vehicle.cruise_speed != 0.0 else 0) \
			| (OWN_KNOCK if vehicle.knock_velocity != Vector3.ZERO else 0) \
			| (OWN_DRIFT if vehicle.drift_ticks != 0 else 0) \
			| (OWN_TURBO if vehicle.turbo_ticks != 0 else 0) \
			| (OWN_RESPAWN if vehicle.respawn_ticks != 0 else 0) \
			| (OWN_WRONG_WAY if vehicle.wrong_way_ticks != 0 else 0) \
			| (OWN_FINISH if vehicle.finish_tick >= 0 else 0) \
			| (OWN_STUCK if vehicle.stuck_ticks != 0 else 0) \
			| (OWN_IMMUNITY if vehicle.immunity_ticks != 0 else 0) \
			| (OWN_BUBBLE if vehicle.bubble_ticks != 0 else 0) \
			| (OWN_SLOW if vehicle.slow_ticks != 0 else 0) \
			| (OWN_BUMP if vehicle.bump_ticks != 0 else 0) \
			| (OWN_AIR if vehicle.air_ticks != 0 or vehicle.bounce_ticks != 0 \
					or vehicle.landing_speed != 0.0 else 0) \
			| (OWN_FLIGHT if vehicle.flight_level != 0 or vehicle.pitch_held != 0 else 0) \
			| (OWN_EXIT if vehicle.exit_offset >= 0.0 else 0)
	writer.u16(mask)
	writer.u16((1 if vehicle.grounded else 0) | (2 if vehicle.checkpoint_missed else 0)
			| (4 if vehicle.use_held else 0) | (8 if vehicle.must_return else 0)
			| (16 if vehicle.stagger_ticks != 0 else 0)
			| (32 if vehicle.smoke_ticks != 0 else 0) | (64 if vehicle.burst_ticks != 0 else 0)
			| (128 if vehicle.tilt_ticks != 0 else 0) | (256 if vehicle.falling else 0)
			| (512 if vehicle.magnet_ticks != 0 else 0)
			| (1024 if vehicle.giant_ticks != 0 else 0)
			| (2048 if vehicle.dash_ticks != 0 else 0))
	writer.vector3(vehicle.position)
	var rotation: Quaternion = vehicle.rotation
	writer.f32(rotation.x)
	writer.f32(rotation.y)
	writer.f32(rotation.z)
	writer.f32(rotation.w)
	writer.vector3(vehicle.linear_velocity)
	writer.f64(vehicle.track_offset)
	writer.u8(clampi(vehicle.integrity, 0, 255))
	writer.u8(clampi(vehicle.race_position, 0, 255))
	writer.u16(clampi(vehicle.checkpoints_passed, 0, 65535))
	writer.u8(_pack_inventory(vehicle.inventory))
	if mask & OWN_ANGULAR != 0:
		writer.vector3(vehicle.angular_velocity)
	if mask & OWN_CRUISE != 0:
		writer.f64(vehicle.cruise_speed)
	if mask & OWN_KNOCK != 0:
		writer.vector3(vehicle.knock_velocity)
	if mask & OWN_DRIFT != 0:
		writer.u16(vehicle.drift_ticks)
	if mask & OWN_TURBO != 0:
		writer.u16(vehicle.turbo_ticks)
	if mask & OWN_RESPAWN != 0:
		writer.u16(vehicle.respawn_ticks)
		writer.u8(vehicle.respawn_cause)
		writer.f64(vehicle.respawn_offset)
	if mask & OWN_WRONG_WAY != 0:
		writer.u16(mini(vehicle.wrong_way_ticks, 65535))
	if mask & OWN_FINISH != 0:
		writer.u32(vehicle.finish_tick)
	if mask & OWN_STUCK != 0:
		writer.u16(vehicle.stuck_ticks)
		writer.vector3(vehicle.stuck_anchor)
	if mask & OWN_IMMUNITY != 0:
		writer.u16(vehicle.immunity_ticks)
	if mask & OWN_BUBBLE != 0:
		writer.u16(vehicle.bubble_ticks)
	if mask & OWN_SLOW != 0:
		writer.u16(vehicle.slow_ticks)
		writer.f64(vehicle.slow_factor)
	if mask & OWN_BUMP != 0:
		writer.u16(vehicle.bump_ticks)
	if vehicle.stagger_ticks != 0:
		writer.i8(vehicle.stagger_ticks)
		writer.u8(vehicle.stagger_percent)
	if vehicle.smoke_ticks != 0:
		writer.u8(vehicle.smoke_ticks)
	if vehicle.burst_ticks != 0:
		writer.u8(vehicle.burst_ticks)
	if vehicle.tilt_ticks != 0:
		writer.i8(vehicle.tilt_ticks)
	if vehicle.magnet_ticks != 0:
		writer.u16(vehicle.magnet_ticks)
	if vehicle.giant_ticks != 0:
		writer.u16(vehicle.giant_ticks)
	if vehicle.dash_ticks != 0:
		writer.i16(vehicle.dash_ticks)
	if mask & OWN_AIR != 0:
		writer.u16(mini(vehicle.air_ticks, 65535))
		writer.u16(vehicle.bounce_ticks)
		writer.f64(vehicle.landing_speed)
	if mask & OWN_FLIGHT != 0:
		writer.u8(_pack_flight(vehicle))
	if mask & OWN_EXIT != 0:
		writer.f64(vehicle.exit_offset)
		writer.f64(vehicle.exit_saved)


static func read_own(reader: NetReader, vehicle: VehicleState) -> void:
	var mask: int = reader.u16()
	var flags: int = reader.ranged(reader.u16(), 0, 4095)
	vehicle.falling = flags & 256 != 0
	vehicle.grounded = flags & 1 != 0
	vehicle.checkpoint_missed = flags & 2 != 0
	vehicle.use_held = flags & 4 != 0
	vehicle.must_return = flags & 8 != 0
	vehicle.position = reader.vector3()
	vehicle.rotation = Quaternion(reader.f32(), reader.f32(), reader.f32(), reader.f32())
	if not vehicle.rotation.is_normalized():
		reader.failed = true
		vehicle.rotation = Quaternion.IDENTITY
	vehicle.linear_velocity = reader.vector3()
	vehicle.track_offset = reader.f64()
	vehicle.integrity = reader.ranged(reader.u8(), 0, VehicleState.MAX_INTEGRITY)
	vehicle.race_position = reader.ranged(reader.u8(), 1, RaceConfig.MAX_PARTICIPANTS)
	vehicle.checkpoints_passed = reader.u16()
	vehicle.inventory = _unpack_inventory(reader, reader.u8())
	if mask & OWN_ANGULAR != 0:
		vehicle.angular_velocity = reader.vector3()
	if mask & OWN_CRUISE != 0:
		vehicle.cruise_speed = reader.f64()
	if mask & OWN_KNOCK != 0:
		vehicle.knock_velocity = reader.vector3()
	if mask & OWN_DRIFT != 0:
		vehicle.drift_ticks = reader.u16()
	if mask & OWN_TURBO != 0:
		vehicle.turbo_ticks = reader.u16()
	if mask & OWN_RESPAWN != 0:
		vehicle.respawn_ticks = reader.u16()
		vehicle.respawn_cause = reader.ranged(reader.u8(), 0,
				VehicleState.RespawnCause.WRECK) as VehicleState.RespawnCause
		vehicle.respawn_offset = reader.f64()
	if mask & OWN_WRONG_WAY != 0:
		vehicle.wrong_way_ticks = reader.u16()
	if mask & OWN_FINISH != 0:
		vehicle.finish_tick = reader.ranged(reader.u32(), 0, 0x7FFFFFFF)
	if mask & OWN_STUCK != 0:
		vehicle.stuck_ticks = reader.u16()
		vehicle.stuck_anchor = reader.vector3()
	if mask & OWN_IMMUNITY != 0:
		vehicle.immunity_ticks = reader.u16()
	if mask & OWN_BUBBLE != 0:
		vehicle.bubble_ticks = reader.u16()
	if mask & OWN_SLOW != 0:
		vehicle.slow_ticks = reader.u16()
		vehicle.slow_factor = reader.f64()
	if mask & OWN_BUMP != 0:
		vehicle.bump_ticks = reader.u16()
	if flags & 16 != 0:
		vehicle.stagger_ticks = reader.ranged(reader.i8(), -Stagger.TICKS, Stagger.TICKS)
		vehicle.stagger_percent = reader.ranged(reader.u8(), 0, 100)
	if flags & 32 != 0:
		vehicle.smoke_ticks = reader.u8()
	if flags & 64 != 0:
		vehicle.burst_ticks = reader.u8()
	if flags & 128 != 0:
		vehicle.tilt_ticks = reader.ranged(reader.i8(), -Tilt.TICKS, Tilt.TICKS)
	if flags & 512 != 0:
		vehicle.magnet_ticks = reader.u16()
	if flags & 1024 != 0:
		vehicle.giant_ticks = reader.u16()
	if flags & 2048 != 0:
		vehicle.dash_ticks = reader.i16()
	if mask & OWN_AIR != 0:
		vehicle.air_ticks = reader.u16()
		vehicle.bounce_ticks = reader.u16()
		vehicle.landing_speed = reader.f64()
	if mask & OWN_FLIGHT != 0:
		_unpack_flight(reader, vehicle, reader.u8())
	if mask & OWN_EXIT != 0:
		vehicle.exit_offset = reader.f64()
		vehicle.exit_saved = reader.f64()


# Nivel en 2 bits y pulsación atendida (-1, 0, 1) en los 2 siguientes.
static func _pack_flight(vehicle: VehicleState) -> int:
	return clampi(vehicle.flight_level, 0, 3) | ((clampi(vehicle.pitch_held, -1, 1) + 1) << 2)


static func _unpack_flight(reader: NetReader, vehicle: VehicleState, packed: int) -> void:
	reader.ranged(packed, 0, 11)
	vehicle.flight_level = packed & 3
	vehicle.pitch_held = clampi((packed >> 2) - 1, -1, 1)


# Dos huecos de 4 bits; 15 es vacío.
static func _pack_inventory(inventory: PackedInt32Array) -> int:
	var first: int = inventory[0] if inventory.size() > 0 else 15
	var second: int = inventory[1] if inventory.size() > 1 else 15
	return first | (second << 4)


static func _unpack_inventory(reader: NetReader, packed: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	for value: int in [packed & 15, packed >> 4]:
		if value == 15:
			continue
		result.append(reader.ranged(value, 0, NetEventCodec.powerup_count() - 1))
	return result


static func _write_missile(writer: NetWriter, missile: MissileState) -> void:
	writer.u16(missile.id & 0xFFFF)
	writer.u8(missile.owner_id)
	writer.i8(missile.target_id)
	writer.u8(missile.powerup)
	writer.position16(missile.position)
	writer.i8(roundi(missile.direction.x * 127.0))
	writer.i8(roundi(missile.direction.y * 127.0))
	writer.i8(roundi(missile.direction.z * 127.0))
	writer.u16(clampi(roundi(missile.track_offset * OFFSET_SCALE), 0, 65535))
	writer.u16(clampi(missile.life_ticks, 0, 65535))
	writer.u8((HUGS_GROUND if missile.hugs_ground else 0)
			| (BACKWARD if missile.backward else 0)
			| (DEFLECTED if missile.deflected else 0)
			| (clampi(missile.bounces, 0, MAX_BOUNCES) << BOUNCES_SHIFT))


static func _read_missile(reader: NetReader, vehicles: int) -> MissileState:
	var missile := MissileState.new()
	missile.id = reader.u16()
	missile.owner_id = reader.ranged(reader.u8(), 0, maxi(0, vehicles - 1))
	missile.target_id = reader.ranged(reader.i8(), -1, maxi(0, vehicles - 1))
	missile.powerup = reader.ranged(reader.u8(), 0, NetEventCodec.powerup_count() - 1)
	missile.position = reader.position16()
	missile.direction = Vector3(reader.i8(), reader.i8(), reader.i8()).normalized()
	missile.track_offset = reader.u16() / OFFSET_SCALE
	missile.life_ticks = reader.u16()
	var flags: int = reader.ranged(reader.u8(), 0, (MAX_BOUNCES << BOUNCES_SHIFT) | 7)
	missile.hugs_ground = flags & HUGS_GROUND != 0
	missile.backward = flags & BACKWARD != 0
	missile.deflected = flags & DEFLECTED != 0
	missile.bounces = flags >> BOUNCES_SHIFT
	return missile
