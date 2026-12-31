extends RefCounted
## Zonas de reflejo de una pista temática, a partir de sus muebles y su trazado: encima y
## debajo de cada mueble por separado, y el resto del piso en partes. Solo quedan las zonas por
## las que pasa la calzada.

const Probes: GDScript = preload("res://tools/reflection_probes.gd")

## Lado máximo de una zona. Más chicas reflejan mejor lo cercano, pero cada una cuesta.
const SPAN: float = 320.0
## Los restos más angostos se unen a la zona de al lado (las sondas se superponen).
const MIN_SIDE: float = 40.0
const CEILING: float = 130.0
const STEP: float = 4.0
## Grilla de sondas de luz de una arena: separación y alturas sobre el piso o el mueble.
const ARENA_SPACING: float = 45.0
const ARENA_HEIGHTS: Array[float] = [1.5, 9.0]


## Cajas {"from", "to", "eye"}, en el orden en que la carrera las recorre: la salida primero.
## En una arena (con world) quedan todas las zonas: no hay calzada que las elija.
static func boxes(track: TrackDefinition, data: Dictionary,
		world: SimWorld = null) -> Array[Dictionary]:
	var ground: Array = data["ground"]["rect"]
	var whole := Rect2(ground[0], ground[1], ground[2] - ground[0], ground[3] - ground[1])
	var open: Array[Rect2] = [whole]
	var zones: Array[AABB] = []
	for platform: Dictionary in data.get("platforms", []):
		var side: Array = platform["rect"]
		var rect: Rect2 = Rect2(side[0], side[1], side[2] - side[0], side[3] - side[1]) \
				.intersection(whole)
		var top: float = platform["top"]
		# Una tarima baja y ancha es el piso: no corta el resto.
		if top < Probes.EYE:
			continue
		var solid: bool = platform.get("block", false)
		var under: float = top - (Probes.BLEND if solid
				else float(platform.get("thickness", 2.0)) * 0.5)
		zones.append_array(_split(rect, under, CEILING))
		if not solid:
			zones.append_array(_split(rect, Probes.FLOOR, under))
		var rest: Array[Rect2] = []
		for area: Rect2 in open:
			rest.append_array(_cut(area, rect))
		open = rest
	for area: Rect2 in open:
		# Un resto angosto crece hacia los lados: así alcanza la calzada que lo roza.
		var grown: Rect2 = area.grow_individual(maxf(0.0, MIN_SIDE - area.size.x) * 0.5,
				maxf(0.0, MIN_SIDE - area.size.y) * 0.5, maxf(0.0, MIN_SIDE - area.size.x) * 0.5,
				maxf(0.0, MIN_SIDE - area.size.y) * 0.5)
		zones.append_array(_split(grown, Probes.FLOOR, CEILING))
	return _open(zones, world) if track.is_arena() else _used(track, zones)


## Lugares de las sondas de luz de una arena: en grilla sobre todo el rectángulo, sobre el
## piso y sobre los muebles, salteando lo que queda dentro de un sólido.
static func arena_points(track: TrackDefinition, world: SimWorld) -> PackedVector3Array:
	var result := PackedVector3Array()
	var area: Rect2 = track.arena
	var columns: int = ceili(area.size.x / ARENA_SPACING)
	var rows: int = ceili(area.size.y / ARENA_SPACING)
	for column: int in columns + 1:
		for row: int in rows + 1:
			var at: Vector2 = area.position + area.size \
					* Vector2(float(column) / columns, float(row) / rows)
			var floors: Array[float] = [0.0]
			var top: SimHit = world.raycast(Vector3(at.x, 70.0, at.y), Vector3(at.x, 4.0, at.y))
			if top.hit and top.normal.y > 0.9:
				floors.append(top.position.y)
			for base: float in floors:
				for height: float in ARENA_HEIGHTS:
					var spot := Vector3(at.x, base + height, at.y)
					if not world.overlap_sphere(spot, 0.5).hit:
						result.append(spot)
	return result


# Captura sobre el centro de cada zona, o al lado si allí hay un objeto.
static func _open(zones: Array[AABB], world: SimWorld) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for zone: AABB in zones:
		var surface: float = 0.0 if zone.position.y <= Probes.FLOOR \
				else zone.position.y + Probes.BLEND
		var eye: Vector3 = zone.get_center()
		eye.y = minf(surface + Probes.EYE, zone.end.y - 3.0)
		for turn: int in 25:
			var shift := Vector3(turn % 5 - 2, 0.0, turn / 5 - 2) * 24.0 if turn > 0 \
					else Vector3.ZERO
			if zone.has_point(eye + shift) and not world.overlap_sphere(eye + shift, 6.0).hit:
				eye += shift
				break
		result.append({"from": zone.position, "to": zone.end, "eye": eye})
	return result


# Lo que queda de `area` al quitarle `hole`: hasta cuatro rectángulos.
static func _cut(area: Rect2, hole: Rect2) -> Array[Rect2]:
	var cross: Rect2 = area.intersection(hole)
	if not cross.has_area():
		return [area]
	var result: Array[Rect2] = []
	for part: Rect2 in [
			Rect2(area.position, Vector2(area.size.x, cross.position.y - area.position.y)),
			Rect2(area.position.x, cross.end.y, area.size.x, area.end.y - cross.end.y),
			Rect2(area.position.x, cross.position.y, cross.position.x - area.position.x,
					cross.size.y),
			Rect2(cross.end.x, cross.position.y, area.end.x - cross.end.x, cross.size.y)]:
		if part.size.x > 0.5 and part.size.y > 0.5:
			result.append(part)
	return result


static func _split(rect: Rect2, bottom: float, top: float) -> Array[AABB]:
	var result: Array[AABB] = []
	var columns: int = maxi(1, ceili(rect.size.x / SPAN))
	var rows: int = maxi(1, ceili(rect.size.y / SPAN))
	var size := Vector3(rect.size.x / columns, top - bottom, rect.size.y / rows)
	for column: int in columns:
		for row: int in rows:
			result.append(AABB(Vector3(rect.position.x + size.x * column, bottom,
					rect.position.y + size.z * row), size))
	return result


# Zonas con calzada. La captura va sobre ella, cerca del centro: allí no hay objetos encima.
static func _used(track: TrackDefinition, zones: Array[AABB]) -> Array[Dictionary]:
	var found: Dictionary[int, Vector3] = {}
	var offset: float = 0.0
	while offset < track.length():
		var spot: Vector3 = track.point_at(offset)
		for index: int in zones.size():
			var zone: AABB = zones[index]
			if not zone.has_point(spot + Vector3.UP):
				continue
			if not found.has(index) or _is_better(spot, found[index], zone.get_center()):
				found[index] = spot
		offset += STEP
	var result: Array[Dictionary] = []
	for index: int in found:
		var zone: AABB = zones[index]
		var eye: Vector3 = found[index] + Vector3.UP * Probes.EYE
		eye.y = minf(eye.y, zone.end.y - 3.0)
		result.append({"from": zone.position, "to": zone.end, "eye": eye})
	return result


# Mejor el tramo más bajo (no el puente que cruza por encima) y, a igual altura, el del centro.
static func _is_better(spot: Vector3, other: Vector3, center: Vector3) -> bool:
	if absf(spot.y - other.y) > 3.0:
		return spot.y < other.y
	return Vector2(spot.x - center.x, spot.z - center.z).length_squared() \
			< Vector2(other.x - center.x, other.z - center.z).length_squared()
