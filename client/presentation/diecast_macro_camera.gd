class_name DieCastMacroCamera
extends "res://presentation/chase_camera.gd"
## Cámara de carrera que vende la escala miniatura: campo estrecho y desenfoque delante y
## detrás del vehículo que se sigue.

const GraphicsQuality: GDScript = preload("res://presentation/graphics_quality.gd")

## Campo de visión en reposo y a toda velocidad (u/s en FOV_SPEED).
const MACRO_FOV: Vector2 = Vector2(38.0, 45.0)
## Con el campo más estrecho hay que alejarse para ver la misma pista.
const PULL_BACK: float = 1.65
## Sube menos de lo que se aleja: a ras se ve más pista y el ambiente parece enorme.
const LIFT: float = 1.2
## Mirar más adelante deja el auto en el tercio inferior y la pista a la vista.
const LOOK_AHEAD: float = 11.0
## Lo que queda nítido entre la cámara y el vehículo, y más allá de él. Hacia adelante es
## más de un segundo de carrera con turbo: rivales y curvas se leen a tiempo (RF-81).
const CLEAR_NEAR: float = 4.7
const CLEAR_FAR: float = 110.0
const NEAR_LIMIT: float = 0.6
const NEAR_TRANSITION: float = 4.0
## Larga: el fondo pierde nitidez de a poco, sin un corte visible.
const FAR_TRANSITION: float = 300.0
const BLUR_AMOUNT: float = 0.06

var _lens: CameraAttributesPractical = CameraAttributesPractical.new()


func _init() -> void:
	super()
	_lens.dof_blur_amount = BLUR_AMOUNT
	_lens.dof_blur_near_transition = NEAR_TRANSITION
	_lens.dof_blur_far_transition = FAR_TRANSITION
	attributes = _lens


func _fov_range() -> Vector2:
	return MACRO_FOV


func _pull_back() -> float:
	return PULL_BACK


func _lift() -> float:
	return LIFT


func _look_ahead() -> float:
	return LOOK_AHEAD


## `snap` y `follow` pasan por aquí: el foco queda puesto desde el primer cuadro.
func _place(origin: Vector3, heading: Vector3, world: SimWorld, zoom: float = 1.0,
		rise: float = 0.0) -> void:
	super(origin, heading, world, zoom, rise)
	# La calidad cambia desde la pausa: se consulta cada vez.
	var blur: bool = GraphicsQuality.MACRO_BLUR[GraphicsQuality.current]
	_lens.dof_blur_near_enabled = blur
	_lens.dof_blur_far_enabled = blur
	var focus: float = global_position.distance_to(origin + Vector3.UP * rise)
	# Un vehículo agrandado necesita más profundidad nítida.
	_lens.dof_blur_near_distance = maxf(NEAR_LIMIT, focus - CLEAR_NEAR * zoom)
	_lens.dof_blur_far_distance = focus + CLEAR_FAR * zoom
