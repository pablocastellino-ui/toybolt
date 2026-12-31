class_name NetEventCodec
extends RefCounted
## Hechos de la carrera y trampas puestas, por el canal confiable.

const RaceSetup: GDScript = preload("res://content/race_setup.gd")

const NO_POWERUP: int = 255
const MAX_EVENTS: int = 255
## Tope de obstáculos sueltos de una pista.
const MAX_MOVABLES: int = 1024
const MAX_HAZARDS: int = Hazards.MAX_PATCHES


static func powerup_count() -> int:
	return RaceSetup.POWERUPS.size()


static func encode_events(race: int, events: Array[RaceEvent]) -> PackedByteArray:
	var writer := NetWriter.new(NetProtocol.Message.EVENTS)
	writer.u8(race)
	writer.u8(mini(events.size(), MAX_EVENTS))
	for index: int in mini(events.size(), MAX_EVENTS):
		var event: RaceEvent = events[index]
		writer.u32(event.tick)
		writer.u8(event.type)
		writer.i8(event.vehicle_id)
		writer.i16(event.other_id)
		writer.u16(clampi(event.value, 0, 65535))
		writer.position16(event.position)
		var powerup: int = RaceSetup.POWERUPS.find(String(event.powerup))
		writer.u8(NO_POWERUP if powerup < 0 else powerup)
	return writer.data()


## {race, events}; vacío si no es válido.
static func decode_events(data: PackedByteArray) -> Dictionary:
	var reader := NetReader.new(data)
	reader.ranged(reader.u8(), NetProtocol.Message.EVENTS, NetProtocol.Message.EVENTS)
	var race: int = reader.u8()
	var count: int = reader.u8()
	var events: Array[RaceEvent] = []
	for index: int in count:
		var tick: int = reader.u32()
		var type: int = reader.ranged(reader.u8(), 0, RaceEvent.Type.size() - 1)
		var vehicle_id: int = reader.ranged(reader.i8(), -1, RaceConfig.MAX_PARTICIPANTS - 1)
		# En MOVABLE_HIT es el índice del obstáculo, no de un vehículo.
		var other_id: int = reader.ranged(reader.i16(), -1, MAX_MOVABLES - 1 \
				if type == RaceEvent.Type.MOVABLE_HIT else RaceConfig.MAX_PARTICIPANTS - 1)
		var value: int = reader.u16()
		var position: Vector3 = reader.position16()
		var powerup: int = reader.u8()
		if powerup != NO_POWERUP:
			reader.ranged(powerup, 0, powerup_count() - 1)
		if reader.failed:
			return {}
		events.append(RaceEvent.new(tick, type as RaceEvent.Type, vehicle_id, position, value,
				other_id, &"" if powerup == NO_POWERUP
				else StringName(RaceSetup.POWERUPS[powerup])))
	if not reader.finished():
		return {}
	return {"race": race, "events": events}


static func encode_hazards(race: int, hazards: Array[HazardPatch]) -> PackedByteArray:
	var writer := NetWriter.new(NetProtocol.Message.HAZARDS)
	writer.u8(race)
	writer.u8(mini(hazards.size(), MAX_HAZARDS))
	for index: int in mini(hazards.size(), MAX_HAZARDS):
		var patch: HazardPatch = hazards[index]
		writer.u8(patch.owner_id)
		writer.u8(patch.powerup)
		writer.position16(patch.position)
		writer.u16(clampi(patch.age_ticks, 0, 65535))
		writer.u16(patch.affected & 0xFFFF)
	return writer.data()


## {race, hazards}; vacío si no es válido.
static func decode_hazards(data: PackedByteArray) -> Dictionary:
	var reader := NetReader.new(data)
	reader.ranged(reader.u8(), NetProtocol.Message.HAZARDS, NetProtocol.Message.HAZARDS)
	var race: int = reader.u8()
	var count: int = reader.ranged(reader.u8(), 0, MAX_HAZARDS)
	var hazards: Array[HazardPatch] = []
	for index: int in count:
		var patch := HazardPatch.new()
		patch.owner_id = reader.ranged(reader.u8(), 0, RaceConfig.MAX_PARTICIPANTS - 1)
		patch.powerup = reader.ranged(reader.u8(), 0, powerup_count() - 1)
		patch.position = reader.position16()
		patch.age_ticks = reader.u16()
		patch.affected = reader.u16()
		hazards.append(patch)
	if not reader.finished():
		return {}
	return {"race": race, "hazards": hazards}
