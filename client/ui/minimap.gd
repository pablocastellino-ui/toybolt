extends Control
## Plano de la pista o de la arena con los participantes numerados.

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const RaceSource: GDScript = preload("res://presentation/race_source.gd")

const MAP_SIZE: Vector2 = Vector2(360, 270)
const MARGIN: float = 16.0
## Arena: lado en píxeles de cada muestra de muebles, y desde y hasta qué altura se mira.
const FURNITURE_CELL: float = 4.0
const FURNITURE_TOP: float = 30.0
const FURNITURE_HEIGHT: float = 8.0
const FURNITURE_COLOR: Color = Color(0.96, 0.92, 0.82, 0.3)
const CAPSULE_COLOR: Color = Color("#FFC91F")
const REPAIR_COLOR: Color = Color("#4CC98F")

## Batalla: a quién mira el jugador eliminado; -1 mientras sigue al suyo.
var watched_id: int = -1

var _source: RaceSource
var _line := PackedVector2Array()
var _origin := Vector2.ZERO
var _scale: float = 1.0
## Arena en el plano y sus muebles grandes; vacíos en las carreras.
var _area: Rect2 = Rect2()
var _furniture: ImageTexture


func setup(source: RaceSource) -> void:
	_source = source
	custom_minimum_size = MAP_SIZE
	size = MAP_SIZE
	var track: TrackDefinition = source.track
	if track.is_arena():
		_fit(track.arena)
		_area = Rect2(_origin + track.arena.position * _scale, track.arena.size * _scale)
		_furniture = _scan_furniture(track.arena, source.world)
		return
	var points := PackedVector2Array()
	var offset: float = 0.0
	while offset < track.length():
		var point: Vector3 = track.point_at(offset)
		points.append(Vector2(point.x, point.z))
		offset += 8.0
	var bounds := Rect2(points[0], Vector2.ZERO)
	for point: Vector2 in points:
		bounds = bounds.expand(point)
	_fit(bounds)
	for point: Vector2 in points:
		_line.append(_origin + point * _scale)
	_line.append(_line[0])


func _fit(bounds: Rect2) -> void:
	_scale = minf((MAP_SIZE.x - MARGIN * 2.0) / bounds.size.x,
			(MAP_SIZE.y - MARGIN * 2.0) / bounds.size.y)
	_origin = MAP_SIZE * 0.5 - bounds.get_center() * _scale


# Se mira la arena desde arriba una sola vez: lo que sobresale del piso es un mueble.
func _scan_furniture(arena: Rect2, world: SimWorld) -> ImageTexture:
	var cells := Vector2i((arena.size * _scale / FURNITURE_CELL).ceil())
	var image := Image.create_empty(cells.x, cells.y, false, Image.FORMAT_RGBA8)
	for x: int in cells.x:
		for y: int in cells.y:
			var at: Vector2 = arena.position + arena.size * (Vector2(x, y) + Vector2.ONE * 0.5) \
					/ Vector2(cells)
			var hit: SimHit = world.raycast(Vector3(at.x, FURNITURE_TOP, at.y),
					Vector3(at.x, -1.0, at.y))
			if hit.hit and hit.position.y > FURNITURE_HEIGHT:
				image.set_pixel(x, y, FURNITURE_COLOR)
	return ImageTexture.create_from_image(image)


func _draw() -> void:
	draw_style_box(UiStyle.box(Color(UiStyle.INK, 0.72)), Rect2(Vector2.ZERO, MAP_SIZE))
	if _area.has_area():
		_draw_arena()
	else:
		draw_polyline(_line, UiStyle.SECONDARY, 5.0, true)
		draw_circle(_line[0], 5.0, UiStyle.ACTION)
	var player: int = _source.player_id if watched_id < 0 else watched_id
	# El jugador se dibuja al final para quedar encima.
	for index: int in _source.state.vehicles.size():
		var id: int = (player + 1 + index) % _source.state.vehicles.size()
		var vehicle: VehicleState = _source.state.vehicles[id]
		if not vehicle.is_eliminated():
			_draw_vehicle(vehicle, id == player)


func _draw_arena() -> void:
	draw_texture_rect(_furniture, _area, false)
	draw_rect(_area, UiStyle.SECONDARY, false, 3.0)
	var ticks: PackedInt32Array = _source.state.capsule_ticks
	for index: int in mini(ticks.size(), _source.track.capsules.size()):
		if ticks[index] != 0:
			continue
		var spot: CapsuleSpot = _source.track.capsules[index]
		draw_circle(_origin + Vector2(spot.position.x, spot.position.z) * _scale, 2.5,
				REPAIR_COLOR if spot.type == CapsuleSpot.Type.REPAIR else CAPSULE_COLOR)


func _draw_vehicle(vehicle: VehicleState, mine: bool) -> void:
	var at: Vector2 = _origin + Vector2(vehicle.position.x, vehicle.position.z) * _scale
	var paint: int = _source.paint_of(vehicle.id)
	var color: Color = ToyPalette.COLORS[paint as ToyPalette.Paint]
	var radius: float = 13.0 if mine else 10.0
	draw_circle(at, radius + (4.0 if mine else 2.0), UiStyle.ACTION if mine else UiStyle.CREAM)
	draw_circle(at, radius, color)
	draw_string(get_theme_default_font(), at + Vector2(-radius, 6.0), str(paint + 1),
			HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, 17,
			UiStyle.INK if color.get_luminance() > 0.45 else UiStyle.CREAM)
