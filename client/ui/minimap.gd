extends Control
## Plano de la pista con los participantes numerados.

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const RaceOptions: GDScript = preload("res://presentation/race_options.gd")

const MAP_SIZE: Vector2 = Vector2(360, 270)
const MARGIN: float = 16.0

var _simulation: RaceSimulation
var _options: RaceOptions
var _line := PackedVector2Array()
var _origin := Vector2.ZERO
var _scale: float = 1.0


func setup(simulation: RaceSimulation, options: RaceOptions) -> void:
	_simulation = simulation
	_options = options
	custom_minimum_size = MAP_SIZE
	size = MAP_SIZE
	var track: TrackDefinition = simulation.track
	var points := PackedVector2Array()
	var offset: float = 0.0
	while offset < track.length():
		var point: Vector3 = track.point_at(offset)
		points.append(Vector2(point.x, point.z))
		offset += 8.0
	var bounds := Rect2(points[0], Vector2.ZERO)
	for point: Vector2 in points:
		bounds = bounds.expand(point)
	_scale = minf((MAP_SIZE.x - MARGIN * 2.0) / bounds.size.x,
			(MAP_SIZE.y - MARGIN * 2.0) / bounds.size.y)
	_origin = MAP_SIZE * 0.5 - bounds.get_center() * _scale
	for point: Vector2 in points:
		_line.append(_origin + point * _scale)
	_line.append(_line[0])


func _draw() -> void:
	draw_style_box(UiStyle.box(Color(UiStyle.INK, 0.72)), Rect2(Vector2.ZERO, MAP_SIZE))
	draw_polyline(_line, UiStyle.SECONDARY, 5.0, true)
	draw_circle(_line[0], 5.0, UiStyle.ACTION)
	var player: int = _options.player_id()
	# El jugador se dibuja al final para quedar encima.
	for index: int in _simulation.state.vehicles.size():
		var id: int = (player + 1 + index) % _simulation.state.vehicles.size()
		_draw_vehicle(_simulation.state.vehicles[id], id == player)


func _draw_vehicle(vehicle: VehicleState, mine: bool) -> void:
	var at: Vector2 = _origin + Vector2(vehicle.position.x, vehicle.position.z) * _scale
	var paint: int = _options.paint_of(vehicle.id)
	var color: Color = ToyPalette.COLORS[paint as ToyPalette.Paint]
	var radius: float = 13.0 if mine else 10.0
	draw_circle(at, radius + (4.0 if mine else 2.0), UiStyle.ACTION if mine else UiStyle.CREAM)
	draw_circle(at, radius, color)
	draw_string(get_theme_default_font(), at + Vector2(-radius, 6.0), str(paint + 1),
			HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, 17,
			UiStyle.INK if color.get_luminance() > 0.45 else UiStyle.CREAM)
