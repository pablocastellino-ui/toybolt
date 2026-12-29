extends RefCounted
## Guía virtual del recorrido (RF-85): relleno, bordes y flechas transparentes, apenas por
## encima del suelo. Es solo visual y no se hornea.

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
## Con load(): el servidor exportado no lleva presentation/ y también carga este script.
const SHADER: String = "res://presentation/track_guide.gdshader"

const FILL: Color = Color("#1FA2E0", 0.19)
const EDGE: Color = Color("#7FE9FF", 0.75)
## Halo por fuera del borde: lo separa de la madera y la piedra al sol.
const HALO: Color = Color("#0B4F86", 0.4)
const ARROW: Color = Color("#A6F1FF", 0.6)
const WARNING: Color = Color("#FFC91F", 0.7)
const EDGE_WIDTH: float = 0.4
const HALO_WIDTH: float = 1.0
const PULSE_SPACING: float = 24.0
## Borde amarillo donde termina una rampa.
const LIP: float = 2.0

var _builder: TrackBuilder
var _tool: SurfaceTool = SurfaceTool.new()


## ramps: {start, length, height, half, lateral}, con start en distancia sobre la curva.
## contrast: multiplica la opacidad, para suelos claros al sol.
func build(builder: TrackBuilder, ramps: Array[Dictionary],
		contrast: float = 1.0) -> MeshInstance3D:
	_builder = builder
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lane()
	_add_turn_arrows(ramps)
	_add_start_line()
	for ramp: Dictionary in ramps:
		_add_ramp(ramp)
	var material := ShaderMaterial.new()
	material.shader = load(SHADER) as Shader
	# Entero en la vuelta: sin salto de las franjas en la meta.
	var length: float = builder.definition.length()
	material.set_shader_parameter("spacing", length / roundf(length / PULSE_SPACING))
	material.set_shader_parameter("contrast", contrast)
	# Antes que el resto de lo transparente: humo, cápsulas y pegamento van encima.
	material.render_priority = -10
	_tool.set_material(material)
	var mesh := MeshInstance3D.new()
	mesh.name = "TrackGuide"
	mesh.mesh = _tool.commit()
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	builder.add_child(mesh)
	return mesh


func _add_lane() -> void:
	var half: float = _builder.definition.half_width
	var count: int = _builder.segment_count()
	var step: float = _builder.definition.length() / count
	for index: int in count:
		var from: float = index * step
		var to: float = from + step
		# Dos mitades, para que las franjas formen una punta en el eje.
		for side: float in [-1.0, 1.0]:
			_strip(from, to, 0.0, side * half, FILL, 1.0)
			_strip(from, to, side * (half - EDGE_WIDTH), side * half, EDGE)
			_strip(from, to, side * half, side * (half + HALO_WIDTH), HALO, 0.0, 0.0)


# Flechas antes de cada curva fuerte, corridas hacia el lado al que dobla.
func _add_turn_arrows(ramps: Array[Dictionary]) -> void:
	var track: TrackDefinition = _builder.definition
	var offset: float = 0.0
	var last: float = -90.0
	while offset < track.length():
		var now: Vector3 = track.direction_at(offset + 14.0)
		var later: Vector3 = track.direction_at(offset + 38.0)
		var bend: float = Vector2(later.x, later.z).angle_to(Vector2(now.x, now.z))
		if absf(bend) > 0.4 and offset - last > 90.0 and not _on_ramp(offset, ramps):
			for index: int in 3:
				_arrow(offset + index * 3.0, -signf(bend) * 2.5)
			last = offset
		offset += 4.0


func _on_ramp(offset: float, ramps: Array[Dictionary]) -> bool:
	for ramp: Dictionary in ramps:
		var ahead: float = _builder.definition.offset_delta(ramp["start"], offset)
		if ahead > -12.0 and ahead < TrackBuilder.ramp_span(ramp) + 2.0:
			return true
	return false


func _arrow(offset: float, lateral: float) -> void:
	for side: float in [-1.0, 1.0]:
		_quad([Vector3(lateral, 0.06, offset + 0.4), Vector3(lateral, 0.06, offset + 1.6),
				Vector3(lateral + side * 3.0, 0.06, offset - 0.2),
				Vector3(lateral + side * 3.0, 0.06, offset - 1.4)], ARROW)


func _add_start_line() -> void:
	var half: float = _builder.definition.half_width
	var columns: int = 10
	var width: float = half * 2.0 / columns
	for column: int in columns:
		for row: int in 2:
			var left: float = -half + column * width
			_strip(row - 1.0, row, left, left + width,
					Color(1.0, 1.0, 1.0, 0.7) if (column + row) % 2 == 0 else HALO, 0.0, -1.0, 0.07)


# A ras de la pendiente: relleno, flechas hacia el labio y borde amarillo donde termina.
func _add_ramp(ramp: Dictionary) -> void:
	const PARTS: int = 7
	var start: float = ramp["start"]
	var length: float = ramp["length"]
	if ramp.has("gap"):
		var parts: Array[PackedVector2Array] = TrackBuilder.jump_profile(ramp)
		_add_arc(start, parts[0], ramp["half"])
		_add_arc(start, parts[2], ramp["half"])
		var last: Vector2 = parts[0][-1]
		var before: Vector2 = parts[0][-2]
		_cross_strip(start, before, last, ramp["half"], WARNING, 0.07)
		return
	var slope: float = float(ramp["height"]) / length
	var half: float = ramp["half"]
	var middle: float = ramp["lateral"]
	# La rampa se corta en estos mismos tramos: así la guía no se hunde en ella.
	var step: float = length / PARTS
	for index: int in PARTS:
		var near: float = index * step
		var far: float = near + step
		for side: float in [-1.0, 1.0]:
			_quad([Vector3(middle, near * slope + 0.04, start + near),
					Vector3(middle, far * slope + 0.04, start + far),
					Vector3(middle + side * half, far * slope + 0.04, start + far),
					Vector3(middle + side * half, near * slope + 0.04, start + near)],
					Color(FILL, 0.3), 1.0)
		if index % 2 == 0:
			continue
		for side: float in [-1.0, 1.0]:
			var edge: float = middle + side * (half - 0.8)
			_quad([Vector3(middle, (near + step * 0.45) * slope + 0.07, start + near + step * 0.45),
					Vector3(middle, far * slope + 0.07, start + far),
					Vector3(edge, (near + step * 0.55) * slope + 0.07, start + near + step * 0.55),
					Vector3(edge, near * slope + 0.07, start + near)], ARROW)
	var lip: float = length - LIP
	_quad([Vector3(middle - half, lip * slope + 0.07, start + lip),
			Vector3(middle - half, length * slope + 0.07, start + length),
			Vector3(middle + half, length * slope + 0.07, start + length),
			Vector3(middle + half, lip * slope + 0.07, start + lip)], WARNING)


# Salida o recepción de un salto, sobre los mismos tramos con que está hecha.
func _add_arc(start: float, profile: PackedVector2Array, half: float) -> void:
	for index: int in profile.size() - 1:
		var near: Vector2 = profile[index]
		var far: Vector2 = profile[index + 1]
		_cross_strip(start, near, far, half, FILL, 0.04, 1.0)
		if index % 3 != 1:
			continue
		var edge: float = half - 0.8
		var tip: Vector2 = near.lerp(far, 0.55)
		for side: float in [-1.0, 1.0]:
			_quad([Vector3(0.0, tip.y + 0.07, start + tip.x),
					Vector3(0.0, far.y + 0.07, start + far.x),
					Vector3(side * edge, tip.y + 0.07, start + tip.x),
					Vector3(side * edge, near.y + 0.07, start + near.x)], ARROW)


func _cross_strip(start: float, near: Vector2, far: Vector2, half: float, color: Color,
		lift: float, pulse: float = 0.0) -> void:
	for side: float in [-1.0, 1.0]:
		_quad([Vector3(0.0, near.y + lift, start + near.x),
				Vector3(0.0, far.y + lift, start + far.x),
				Vector3(side * half, far.y + lift, start + far.x),
				Vector3(side * half, near.y + lift, start + near.x)], color, pulse)


# outer_alpha: opacidad del lado right; negativa, la misma del color.
func _strip(from: float, to: float, left: float, right: float, color: Color,
		pulse: float = 0.0, outer_alpha: float = -1.0, lift: float = 0.04) -> void:
	_quad([Vector3(left, lift, from), Vector3(left, lift, to), Vector3(right, lift, to),
			Vector3(right, lift, from)], color, pulse, outer_alpha)


# Esquinas (costado, altura, distancia): dos del lado de adentro y dos del de afuera.
func _quad(corners: Array[Vector3], color: Color, pulse: float = 0.0,
		outer_alpha: float = -1.0) -> void:
	for index: int in [0, 1, 2, 0, 2, 3]:
		var corner: Vector3 = corners[index]
		var tint: Color = color
		if index >= 2 and outer_alpha >= 0.0:
			tint.a = outer_alpha
		_tool.set_color(tint.srgb_to_linear())
		_tool.set_uv(Vector2(corner.x, corner.z))
		_tool.set_uv2(Vector2(pulse, 0.0))
		_tool.add_vertex(_builder.at(fposmod(corner.z, _builder.definition.length()),
				corner.x, corner.y))
