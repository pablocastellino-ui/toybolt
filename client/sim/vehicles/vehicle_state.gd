class_name VehicleState
extends RefCounted

enum Category { GROUND, AIR }
enum RespawnCause { NONE, MANUAL, FALL, STUCK, WRECK }

const MAX_INTEGRITY: int = 100

var id: int = 0
var category: Category = Category.GROUND
var position: Vector3 = Vector3.ZERO
var rotation: Quaternion = Quaternion.IDENTITY
var linear_velocity: Vector3 = Vector3.ZERO
var angular_velocity: Vector3 = Vector3.ZERO
var integrity: int = MAX_INTEGRITY
var grounded: bool = false
## Pasos de derrape acumulados (carga del turbo).
var drift_ticks: int = 0
var turbo_ticks: int = 0
## Pasos que faltan para reaparecer; 0 si no está reapareciendo.
var respawn_ticks: int = 0
## Velocidad de crucero del vehículo aéreo.
var cruise_speed: float = 0.0
## Empuje de choques del vehículo aéreo; decae solo.
var knock_velocity: Vector3 = Vector3.ZERO

## Distancia sobre la curva central; sirve de pista a la búsqueda local.
var track_offset: float = 0.0
## Puntos de control cruzados desde la salida, contando la meta.
var checkpoints_passed: int = 0
var checkpoint_missed: bool = false
## Pasos seguidos avanzando en contra del sentido.
var wrong_way_ticks: int = 0
var race_position: int = 1
## Paso de llegada; -1 si no ha llegado.
var finish_tick: int = -1

var stuck_ticks: int = 0
var stuck_anchor: Vector3 = Vector3.ZERO
var respawn_cause: RespawnCause = RespawnCause.NONE
var respawn_offset: float = 0.0

var immunity_ticks: int = 0
var bubble_ticks: int = 0
var slow_ticks: int = 0
## Factor de velocidad mientras slow_ticks sea mayor que 0.
var slow_factor: float = 1.0
## Índices de RaceConfig.powerups, el más antiguo primero.
var inventory: PackedInt32Array = PackedInt32Array()
## Entrada de usar powerup del paso anterior.
var use_held: bool = false


func is_finished() -> bool:
	return finish_tick >= 0


## Puede chocar, recoger cápsulas y ser atacado.
func is_active() -> bool:
	return respawn_ticks == 0 and finish_tick < 0


func duplicate_state() -> VehicleState:
	var copy := VehicleState.new()
	for property: Dictionary in get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var name: StringName = property["name"]
			copy.set(name, get(name))
	copy.inventory = inventory.duplicate()
	return copy
