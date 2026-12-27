extends Control
## Aviso de misil entrante: flecha hacia donde viene y distancia (RF-18).

const UiStyle: GDScript = preload("res://ui/ui_style.gd")

var _angle: float = 0.0
var _distance: float = -1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Muestra el misil más cercano que apunta al jugador.
func track_missiles(state: RaceState, player: VehicleState, camera: Camera3D) -> void:
	var before: float = _distance
	_distance = -1.0
	for missile: MissileState in state.missiles:
		if missile.target_id != player.id:
			continue
		var distance: float = missile.position.distance_to(player.position)
		if _distance < 0.0 or distance < _distance:
			_distance = distance
			var local: Vector3 = camera.global_transform.basis.inverse() \
					* (missile.position - player.position)
			# 0 es adelante (arriba en pantalla); positivo hacia la derecha.
			_angle = atan2(local.x, -local.z)
	if _distance >= 0.0 or before >= 0.0:
		queue_redraw()


func _draw() -> void:
	if _distance < 0.0:
		return
	var middle: Vector2 = size * Vector2(0.5, 0.6)
	var direction := Vector2(sin(_angle), -cos(_angle))
	var side: Vector2 = direction.orthogonal()
	# En elipse: el aviso de atrás queda debajo del vehículo, sin taparlo.
	var tip: Vector2 = middle + direction * Vector2(380.0, 340.0)
	var arrow := PackedVector2Array([tip, tip - direction * 70.0 + side * 45.0,
			tip - direction * 45.0, tip - direction * 70.0 - side * 45.0])
	draw_colored_polygon(arrow, Color("#DA2A11"))
	arrow.append(tip)
	draw_polyline(arrow, UiStyle.CREAM, 5.0, true)
	var font: Font = get_theme_default_font()
	var at: Vector2 = Vector2(0.0, size.y * 0.32)
	var text: String = "¡MISIL a %d u!" % roundi(_distance)
	var align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER
	var width: float = size.x
	# De frente, como uno lanzado hacia atrás, la flecha cae sobre el texto y debajo van los
	# avisos de estado: va al costado de la flecha.
	if direction.y < -0.5:
		at = tip + Vector2(70.0, 45.0)
		align = HORIZONTAL_ALIGNMENT_LEFT
		width = -1.0
	draw_string_outline(font, at, text, align, width, 40, 14, UiStyle.INK)
	draw_string(font, at, text, align, width, 40, UiStyle.ERROR)
