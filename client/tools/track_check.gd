extends SceneTree
## Revisa el trazado de una pista sin abrir ventana y escribe su plano.
## Uso: godot --headless --path client -s res://tools/track_check.gd -- --track=ID [--out=plano.png]
## Plano: color según la altura, punto cada 100 u con la distancia en centenas, saltos en rojo,
## zonas de sueltos en blanco, puntos de control en amarillo y muebles en marrón.
## Código 1 si no cumple alguna regla.

const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")

const MIN_LENGTH: float = 3600.0
const MAX_LENGTH: float = 4600.0
## Se mide en planta sobre 8 u, por eso el margen respecto del radio de 42.
const MIN_RADIUS: float = 40.0
const MAX_SLOPE: float = 0.25
const MIN_SEPARATION: float = 34.0
## Distancia sobre la curva desde la que dos puntos son de tramos distintos.
const NOT_CONSECUTIVE: float = 80.0
## Los aviones vuelan hasta 17 u sobre la curva.
const CROSSING_CLEARANCE: float = 20.0
const LIMIT: float = 500.0
const STRAIGHT: float = 80.0
const IMAGE: int = 1400
const DIGITS: Array[int] = [31599, 11415, 29671, 29391, 23497, 31183, 31215, 29257, 31727, 31695]

var _problems: int = 0


func _initialize() -> void:
	await process_frame
	var id: String = ""
	var out: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--track="):
			id = argument.trim_prefix("--track=")
		elif argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	if not TrackRegistry.SCENES.has(id):
		printerr("Uso: -- --track=ID [--out=plano.png]")
		quit(2)
		return
	var node: TrackBuilder = TrackRegistry.scene(id).instantiate()
	root.add_child(node)
	var track: TrackDefinition = node.build()
	track.prepare()
	_check_shape(track)
	_check_jumps(node, track)
	_check_platforms(node, track)
	print("puntos de control %d, cápsulas %d, sueltos %d" % [track.checkpoints.size(),
			track.capsules.size(), track.movables.size()])
	if not out.is_empty():
		_draw(node, track, out)
		print("plano: %s" % out)
	print("%d problemas" % _problems)
	quit(0 if _problems == 0 else 1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_problems += 1
		print("  FALLA: %s" % message)


func _check_shape(track: TrackDefinition) -> void:
	var length: float = track.length()
	var tightest: float = INF
	var tight_at: float = 0.0
	var steepest: float = 0.0
	var steep_at: float = 0.0
	var bounds := AABB(track.point_at(0.0), Vector3.ZERO)
	var points := PackedVector3Array()
	var offset: float = 0.0
	while offset < length:
		var a: Vector3 = track.point_at(offset - 4.0)
		var b: Vector3 = track.point_at(offset)
		var c: Vector3 = track.point_at(offset + 4.0)
		var first := Vector2(b.x - a.x, b.z - a.z)
		var second := Vector2(c.x - b.x, c.z - b.z)
		var turn: float = absf(first.angle_to(second))
		if turn > 0.001 and (first.length() + second.length()) * 0.5 / turn < tightest:
			tightest = (first.length() + second.length()) * 0.5 / turn
			tight_at = offset
		var slope: float = absf(c.y - a.y) / (first.length() + second.length())
		if slope > steepest:
			steepest = slope
			steep_at = offset
		bounds = bounds.expand(b)
		points.append(b)
		offset += 3.0
	var separation: float = INF
	var separation_at: Vector2 = Vector2.ZERO
	var crossing: float = INF
	for i: int in points.size():
		for j: int in range(i + 1, points.size()):
			var apart: float = absf(track.offset_delta(i * 3.0, j * 3.0))
			if apart < NOT_CONSECUTIVE:
				continue
			var flat: float = Vector2(points[i].x - points[j].x,
					points[i].z - points[j].z).length()
			var rise: float = absf(points[i].y - points[j].y)
			if rise < 8.0 and flat < separation:
				separation = flat
				separation_at = Vector2(i * 3.0, j * 3.0)
			if flat < 25.0 and rise >= 8.0:
				crossing = minf(crossing, rise)
	print("largo %.0f u" % length)
	_expect(length >= MIN_LENGTH and length <= MAX_LENGTH, "largo fuera de 3600 a 4600")
	print("radio mínimo %.1f u (en %.0f)" % [tightest, tight_at])
	_expect(tightest >= MIN_RADIUS, "curva muy cerrada")
	print("pendiente máxima %.3f (en %.0f)" % [steepest, steep_at])
	_expect(steepest <= MAX_SLOPE, "pendiente fuerte")
	print("separación mínima entre tramos a la misma altura %.1f u (%.0f y %.0f)"
			% [separation, separation_at.x, separation_at.y])
	_expect(separation >= MIN_SEPARATION, "tramos pegados")
	print("altura libre mínima en cruces: %s"
			% ("sin cruces" if crossing == INF else "%.1f u" % crossing))
	_expect(crossing >= CROSSING_CLEARANCE, "cruce bajo para los aviones")
	print("límites x %.0f a %.0f, y %.1f a %.1f, z %.0f a %.0f" % [bounds.position.x,
			bounds.end.x, bounds.position.y, bounds.end.y, bounds.position.z, bounds.end.z])
	_expect(bounds.position.x > -LIMIT and bounds.end.x < LIMIT and bounds.position.z > -LIMIT
			and bounds.end.z < LIMIT, "fuera de ±500")


func _check_jumps(node: TrackBuilder, track: TrackDefinition) -> void:
	for jump: Dictionary in node.ramps():
		var start: float = track.closest_offset(jump["at"])
		var end: float = start + TrackBuilder.ramp_span(jump)
		var forward: Vector3 = track.direction_at(start)
		var bend: float = 0.0
		var offset: float = start - STRAIGHT
		while offset <= end + STRAIGHT:
			var here: Vector3 = track.direction_at(offset)
			bend = maxf(bend, absf(Vector2(here.x, here.z).angle_to(Vector2(forward.x,
					forward.z))))
			offset += 4.0
		print("salto %s: de %.0f a %.0f, desvío %.1f grados" % [jump.get("model", "rampa"),
				start, end, rad_to_deg(bend)])
		_expect(bend < 0.08, "faltan 80 u rectas en el salto de %.0f" % start)
		_expect(track.point_at(start).distance_to(jump["at"]) < 6.0,
				"el salto de %.0f no está sobre la curva" % start)


# La calzada no puede meterse en un muro o bloque, ni pasar bajo una mesa sin lugar para volar.
func _check_platforms(node: TrackBuilder, track: TrackDefinition) -> void:
	var data: Variant = node.get("data")
	if data == null:
		return
	var reach: float = track.half_width + 2.5
	for platform: Dictionary in (data as Dictionary).get("platforms", []):
		var rect: Array = platform["rect"]
		var top: float = platform["top"]
		var bottom: float = 0.0 if platform.get("block", false) \
				else top - float(platform.get("thickness", 2.0)) - CROSSING_CLEARANCE
		var found: float = -1.0
		var offset: float = 0.0
		while offset < track.length() and found < 0.0:
			for lateral: float in [-reach, 0.0, reach]:
				var point: Vector3 = track.point_at(offset) + track.side_at(offset) * lateral
				if point.x > rect[0] and point.x < rect[2] and point.z > rect[1] \
						and point.z < rect[3] and point.y < top - 0.1 and point.y > bottom - 0.1:
					found = offset
			offset += 3.0
		_expect(found < 0.0, "la calzada choca con %s en %.0f" % [platform["name"], found])


func _draw(node: TrackBuilder, track: TrackDefinition, out: String) -> void:
	var bounds := Rect2(track.point_at(0.0).x, track.point_at(0.0).z, 0.0, 0.0)
	var offset: float = 0.0
	while offset < track.length():
		var point: Vector3 = track.point_at(offset)
		bounds = bounds.expand(Vector2(point.x, point.z))
		offset += 4.0
	var data: Dictionary = node.get("data") if node.get("data") != null else {}
	if data.has("ground"):
		var rect: Array = data["ground"]["rect"]
		bounds = bounds.expand(Vector2(rect[0], rect[1])).expand(Vector2(rect[2], rect[3]))
	bounds = bounds.grow(20.0)
	var scale: float = IMAGE / maxf(bounds.size.x, bounds.size.y)
	var image := Image.create_empty(int(bounds.size.x * scale), int(bounds.size.y * scale),
			false, Image.FORMAT_RGB8)
	image.fill(Color(0.12, 0.14, 0.18))
	var to_pixel: Callable = func(x: float, z: float) -> Vector2i:
		return Vector2i((Vector2(x, z) - bounds.position) * scale)
	for platform: Dictionary in data.get("platforms", []):
		var rect: Array = platform["rect"]
		var from: Vector2i = to_pixel.call(rect[0], rect[1])
		var to: Vector2i = to_pixel.call(rect[2], rect[3])
		image.fill_rect(Rect2i(from, to - from), Color(0.35, 0.25, 0.18))
	for patch: Dictionary in data.get("patches", []):
		var rect: Array = patch.get("rect", [])
		if patch.has("circle"):
			var circle: Array = patch["circle"]
			rect = [circle[0] - circle[2], circle[1] - circle[2], circle[0] + circle[2],
					circle[1] + circle[2]]
		var from: Vector2i = to_pixel.call(rect[0], rect[1])
		var to: Vector2i = to_pixel.call(rect[2], rect[3])
		var color: Color = Color(patch.get("color", "#404040"))
		image.fill_rect(Rect2i(from, to - from), color.darkened(0.45))
	for item: Dictionary in data.get("objects", []):
		var at: Vector2i = to_pixel.call(item["at"][0], item["at"][2])
		image.fill_rect(Rect2i(at - Vector2i(3, 3), Vector2i(7, 7)), Color(0.8, 0.5, 0.9))
	offset = 0.0
	while offset < track.length():
		for lateral: int in range(-10, 11, 2):
			var point: Vector3 = track.point_at(offset) + track.side_at(offset) * lateral
			var color: Color = Color.from_hsv(0.55 - clampf(point.y / 60.0, 0.0, 0.5), 0.7, 0.9)
			for zone: Dictionary in data.get("loose", {}).get("zones", []):
				if offset >= zone["from"] and offset <= zone["to"] and absi(lateral) == 10:
					color = Color.WHITE
			for jump: Dictionary in node.ramps():
				var past: float = offset - track.closest_offset(jump["at"])
				if past >= 0.0 and past <= TrackBuilder.ramp_span(jump):
					color = Color(0.95, 0.2, 0.15)
			var pixel: Vector2i = to_pixel.call(point.x, point.z)
			image.fill_rect(Rect2i(pixel, Vector2i(3, 3)), color)
		offset += 2.0
	for checkpoint: float in track.checkpoints:
		var point: Vector3 = track.point_at(checkpoint)
		var at: Vector2i = to_pixel.call(point.x, point.z)
		image.fill_rect(Rect2i(at - Vector2i(4, 4), Vector2i(9, 9)), Color(1.0, 0.85, 0.1))
	for index: int in int(track.length() / 100.0) + 1:
		var point: Vector3 = track.point_at(index * 100.0)
		var at: Vector2i = to_pixel.call(point.x, point.z)
		image.fill_rect(Rect2i(at - Vector2i(3, 3), Vector2i(7, 7)), Color.BLACK)
		_number(image, at + Vector2i(8, -8), index)
	image.save_png(out)


# Cifras de 3 por 5 puntos, sin fuentes: sirve sin ventana.
func _number(image: Image, at: Vector2i, value: int) -> void:
	var text: String = str(value)
	image.fill_rect(Rect2i(at - Vector2i(2, 2), Vector2i(text.length() * 12 + 2, 19)),
			Color.BLACK)
	for index: int in text.length():
		var bits: int = DIGITS[text.unicode_at(index) - 48]
		for row: int in 5:
			for column: int in 3:
				if bits & (1 << (14 - row * 3 - column)):
					image.fill_rect(Rect2i(at + Vector2i(index * 12 + column * 3, row * 3),
							Vector2i(3, 3)), Color.WHITE)
