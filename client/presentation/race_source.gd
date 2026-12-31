extends RefCounted
## De dónde sale la carrera que se muestra: la simulación local o la predicción
## de una carrera en línea. La presentación solo conoce esto.

const MouseStick: GDScript = preload("res://presentation/mouse_stick.gd")

var online: bool = false
## Palanca del mouse mientras el jugador la usa; null si no.
var mouse_stick: MouseStick = null
## El puntero está sobre un aviso o diálogo: sus clics no conducen.
var mouse_on_dialog: bool = false
var config: RaceConfig
var track: TrackDefinition
var world: SimWorld
var state: RaceState
var player_id: int = 0
var category: VehicleState.Category = VehicleState.Category.GROUND


func paint_of(id: int) -> int:
	return id


## Marca que acompaña al número del vehículo.
func tag_of(_id: int) -> String:
	return ""


## El vehículo va más lento por un pulso electromagnético y no por napalm o humo.
func emp_slowed(vehicle: VehicleState) -> bool:
	if vehicle.slow_ticks <= 0:
		return false
	for def: PowerupDef in config.powerups:
		if def.kind == PowerupDef.Kind.EMP:
			# En red el factor puede llegar redondeado.
			return absf(vehicle.slow_factor - def.speed_factor) < 0.05
	return false


## Hechos del comienzo.
func start() -> Array[RaceEvent]:
	return []


## Paso fijo del motor.
func physics_step() -> Array[RaceEvent]:
	return []


## Una vez por fotograma.
func frame(_delta: float) -> Array[RaceEvent]:
	return []


## Estado del paso anterior de un vehículo, para interpolar.
func previous(id: int) -> VehicleState:
	return state.vehicles[id]


## Estado del paso anterior de un obstáculo suelto.
func previous_movable(index: int) -> MovableState:
	return state.movables[index]


func movable_offset(_index: int) -> Vector3:
	return Vector3.ZERO


func movable_rotation(_index: int) -> Quaternion:
	return Quaternion.IDENTITY


func weight() -> float:
	return 1.0


## Desvío con que se dibuja el vehículo mientras absorbe una corrección.
func view_offset(_id: int) -> Vector3:
	return Vector3.ZERO


func view_rotation(_id: int) -> Quaternion:
	return Quaternion.IDENTITY
