class_name VehicleState
extends RefCounted

enum Category { GROUND, AIR, SPACE }
enum RespawnCause { NONE, MANUAL, FALL, STUCK, WRECK }

const MAX_INTEGRITY: int = 100
## Tamaño del vehículo mientras dura el gigante.
const GIANT_SIZE: float = 2.0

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
## Punto de la curva por donde salió de la pista; -1 si está en ella.
var exit_offset: float = -1.0
## Avance ganado fuera de la pista, descontando lo recorrido.
var exit_saved: float = 0.0
## Acortó camino: nada cuenta hasta volver a exit_offset.
var must_return: bool = false
## Pasos seguidos avanzando en contra del sentido.
var wrong_way_ticks: int = 0
var race_position: int = 1
## Paso de llegada; -1 si no ha llegado.
var finish_tick: int = -1

var stuck_ticks: int = 0
var stuck_anchor: Vector3 = Vector3.ZERO
var respawn_cause: RespawnCause = RespawnCause.NONE
var respawn_offset: float = 0.0
## Cayó de la pista: sigue cayendo hasta golpear algo y se destruye.
var falling: bool = false

var immunity_ticks: int = 0
var bubble_ticks: int = 0
var slow_ticks: int = 0
## Factor de velocidad mientras slow_ticks sea mayor que 0.
var slow_factor: float = 1.0
## Pasos que faltan de la desestabilización; el signo es el lado del coletazo.
var stagger_ticks: int = 0
## Pasos que faltan en dos ruedas; el signo es el lado de la rampa (1, derecha).
var tilt_ticks: int = 0
## Fuerza de la desestabilización: 100 es la de un misil.
var stagger_percent: int = 100
## Pasos que faltan de la estela de humo y de la ráfaga en curso.
var smoke_ticks: int = 0
var burst_ticks: int = 0
## Pasos que faltan del imán invertido y del gigante.
var magnet_ticks: int = 0
var giant_ticks: int = 0
## Pasos que faltan para otra esquiva lateral (solo naves); el signo es el lado (1, derecha).
var dash_ticks: int = 0
## Índices de RaceConfig.powerups, el más antiguo primero.
var inventory: PackedInt32Array = PackedInt32Array()
## Entrada de usar powerup del paso anterior.
var use_held: bool = false
## Espera hasta que un choque vuelva a dañar.
var bump_ticks: int = 0
## Nivel de vuelo elegido (solo aire).
var flight_level: int = 0
## Sentido de la pulsación de nivel ya atendida; 0 al soltar.
var pitch_held: int = 0
## Pasos en el aire desde que se perdió el apoyo; 0 apoyado.
var air_ticks: int = 0
## Mayor que 0 durante el saltito posterior a una caída.
var bounce_ticks: int = 0
## Velocidad de la última caída que rebotó, para la suspensión visual.
var landing_speed: float = 0.0


func is_finished() -> bool:
	return finish_tick >= 0


## Puede chocar, recoger cápsulas y ser atacado.
func is_active() -> bool:
	return respawn_ticks == 0 and finish_tick < 0


## Escala de su volumen frente a rivales, obstáculos y escenario.
func size() -> float:
	return GIANT_SIZE if giant_ticks > 0 else 1.0


## Vuelve a la pista, o se lo coloca en ella.
func clear_exit() -> void:
	exit_offset = -1.0
	exit_saved = 0.0
	must_return = false


func duplicate_state() -> VehicleState:
	var copy := VehicleState.new()
	for property: Dictionary in get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var name: StringName = property["name"]
			copy.set(name, get(name))
	copy.inventory = inventory.duplicate()
	return copy
