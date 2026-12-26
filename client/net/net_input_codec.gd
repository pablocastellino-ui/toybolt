class_name NetInputCodec
extends RefCounted
## Entradas cuantizadas: 5 bytes por paso.

const DRIFT: int = 1
const USE: int = 2
const AIM_BACK: int = 4
const RESPAWN: int = 8


## inputs va del paso más nuevo al más antiguo: pasos newest_tick, newest_tick - 1...
static func encode(race: int, newest_tick: int, inputs: Array[VehicleInput]) -> PackedByteArray:
	var writer := NetWriter.new(NetProtocol.Message.INPUT)
	writer.u8(race)
	writer.u32(newest_tick)
	writer.u8(inputs.size())
	for input: VehicleInput in inputs:
		write(writer, input)
	return writer.data()


## {race, tick, inputs}; vacío si el mensaje no es válido.
static func decode(data: PackedByteArray) -> Dictionary:
	var reader := NetReader.new(data)
	reader.ranged(reader.u8(), NetProtocol.Message.INPUT, NetProtocol.Message.INPUT)
	var race: int = reader.u8()
	var tick: int = reader.ranged(reader.u32(), 1, 0x7FFFFFFF)
	var count: int = reader.ranged(reader.u8(), 1, NetProtocol.INPUT_REDUNDANCY)
	var inputs: Array[VehicleInput] = []
	for index: int in count:
		inputs.append(_read(reader))
	if not reader.finished():
		return {}
	return {"race": race, "tick": tick, "inputs": inputs}


## La entrada tal como la recibirá el servidor: la predicción debe usar esta.
static func quantize(input: VehicleInput) -> VehicleInput:
	var clean: VehicleInput = copy(input)
	clean.sanitize()
	var writer := NetWriter.new()
	write(writer, clean)
	return _read(NetReader.new(writer.data()))


static func copy(input: VehicleInput) -> VehicleInput:
	var result := VehicleInput.new()
	result.throttle = input.throttle
	result.brake = input.brake
	result.steer = input.steer
	result.pitch = input.pitch
	result.drift = input.drift
	result.use_powerup = input.use_powerup
	result.aim_back = input.aim_back
	result.respawn = input.respawn
	return result


static func write(writer: NetWriter, input: VehicleInput) -> void:
	writer.u8(roundi(clampf(input.throttle, 0.0, 1.0) * 255.0))
	writer.u8(roundi(clampf(input.brake, 0.0, 1.0) * 255.0))
	writer.i8(roundi(clampf(input.steer, -1.0, 1.0) * 127.0))
	writer.i8(roundi(clampf(input.pitch, -1.0, 1.0) * 127.0))
	writer.u8(buttons(input))


static func buttons(input: VehicleInput) -> int:
	return (DRIFT if input.drift else 0) | (USE if input.use_powerup else 0) \
			| (AIM_BACK if input.aim_back else 0) | (RESPAWN if input.respawn else 0)


static func set_buttons(input: VehicleInput, bits: int) -> void:
	input.drift = bits & DRIFT != 0
	input.use_powerup = bits & USE != 0
	input.aim_back = bits & AIM_BACK != 0
	input.respawn = bits & RESPAWN != 0


static func _read(reader: NetReader) -> VehicleInput:
	var input := VehicleInput.new()
	input.throttle = reader.u8() / 255.0
	input.brake = reader.u8() / 255.0
	input.steer = reader.ranged(reader.i8(), -127, 127) / 127.0
	input.pitch = reader.ranged(reader.i8(), -127, 127) / 127.0
	set_buttons(input, reader.ranged(reader.u8(), 0, 15))
	return input
