class_name NetInputQueue
extends RefCounted
## Entradas recibidas de un jugador, indexadas por paso.

enum Status { STORED, DUPLICATE, LATE, TOO_EARLY }

const SIZE: int = 128
## Adelanto máximo aceptado respecto del paso del servidor (1 s).
const MAX_AHEAD: int = 60

var late: int = 0
var missed: int = 0

var _ticks: PackedInt64Array = PackedInt64Array()
var _inputs: Array[VehicleInput] = []
var _last: VehicleInput = VehicleInput.new()


func _init() -> void:
	_ticks.resize(SIZE)
	_inputs.resize(SIZE)
	clear()


func clear() -> void:
	_ticks.fill(-1)
	_last = VehicleInput.new()


## server_tick es el último paso ya simulado.
func push(tick: int, input: VehicleInput, server_tick: int) -> Status:
	if tick > server_tick + MAX_AHEAD:
		return Status.TOO_EARLY
	var slot: int = posmod(tick, SIZE)
	if _ticks[slot] == tick:
		return Status.DUPLICATE
	if tick <= server_tick:
		if tick <= server_tick - SIZE + MAX_AHEAD:
			return Status.LATE
		_ticks[slot] = tick
		late += 1
		return Status.LATE
	_ticks[slot] = tick
	_inputs[slot] = input
	return Status.STORED


## Entrada del paso. Si falta, repite la última sin generar un nuevo uso de powerup
## (use_held es la pulsación que la simulación ya conoce) ni otra reaparición.
func take(tick: int, use_held: bool) -> VehicleInput:
	var slot: int = posmod(tick, SIZE)
	if _ticks[slot] == tick and _inputs[slot] != null:
		_last = _inputs[slot]
		return _last
	missed += 1
	var repeated: VehicleInput = NetInputCodec.copy(_last)
	repeated.use_powerup = use_held
	repeated.respawn = false
	return repeated
