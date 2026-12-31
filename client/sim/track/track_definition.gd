class_name TrackDefinition
extends RefCounted
## Datos de una pista que usa la simulación.

## Separación buscada entre los puntos precalculados de la curva.
const SAMPLE_SPACING: float = 1.0
## Ventana de búsqueda por paso: con turbo un vehículo avanza hasta 3 u en un paso.
const SEARCH_WINDOW: float = 10.0
## Tramo en el que se mide cuánto gira la pista.
const BEND_WINDOW: float = 20.0

## Curva central cerrada: el último punto repite el primero.
var curve: Curve3D
var half_width: float = 8.0
var corridor_half_width: float = 8.0
## Margen lateral desde la curva en el que un punto de control cuenta.
var gate_half_width: float = 11.0
## Alturas del corredor de vuelo respecto de la curva. El techo es el de la nave: el de cada
## categoría lo pone su VehicleTuning.max_height.
var corridor_min_height: float = 6.5
var corridor_max_height: float = 42.0
var spawns: Array[Transform3D] = []
## Por debajo de esta altura el vehículo reaparece.
var fall_height: float = -15.0
## Quien cae esta distancia por debajo de la curva ya no vuelve: sigue hasta el suelo, se
## destruye y reaparece (pistas en varios niveles).
var fall_depth: float = INF
## Distancias sobre la curva, en orden creciente; la primera es la meta.
var checkpoints: PackedFloat32Array = PackedFloat32Array([0.0])
var capsules: Array[CapsuleSpot] = []
## Obstáculos sueltos (RF-86).
var movables: Array[MovableSpot] = []
## Arena de batalla: rectángulo libre en planta (x, z). Sin área en las carreras.
var arena: Rect2 = Rect2()
## Ambiente de la pista ("park", "kitchen"); vacío en la de prueba. Elige el terreno.
var environment: String = ""
## Arena: lugares del piso y de los muebles a los que llega un auto.
var reachable: PackedVector3Array = PackedVector3Array()
## Terreno sorpresa de la carrera en curso; cambiar solo con set_terrain().
var terrain: Array[TerrainPiece] = []
## Cuántos de los últimos movables puso el terreno.
var _terrain_movables: int = 0

var _length: float = 0.0
var _spacing: float = 0.0
var _samples: PackedVector3Array = PackedVector3Array()
var _bends: PackedFloat32Array = PackedFloat32Array()
var _capsule_grid: SpotGrid
var _movable_grid: SpotGrid
var _terrain_grid: SpotGrid


## Precalcula puntos equidistantes. Llamar de nuevo si cambia la curva.
func prepare() -> void:
	_length = curve.get_baked_length()
	var count: int = maxi(4, ceili(_length / SAMPLE_SPACING))
	_spacing = _length / count
	_samples.resize(count)
	for index: int in count:
		_samples[index] = curve.sample_baked(index * _spacing)
	_bends.resize(count)
	for index: int in count:
		var from: Vector3 = direction_at(index * _spacing)
		var to: Vector3 = direction_at(index * _spacing + BEND_WINDOW)
		_bends[index] = absf(Vector2(from.x, from.z).angle_to(Vector2(to.x, to.z)))


func is_arena() -> bool:
	return arena.has_area()


## Se arman la primera vez que se piden, con la lista ya completa.
func capsule_grid() -> SpotGrid:
	if _capsule_grid == null or _capsule_grid.count() != capsules.size():
		var points := PackedVector3Array()
		for spot: CapsuleSpot in capsules:
			points.append(spot.position)
		_capsule_grid = SpotGrid.create(points)
	return _capsule_grid


## Por el lugar de origen de cada obstáculo.
func movable_grid() -> SpotGrid:
	if _movable_grid == null or _movable_grid.count() != movables.size():
		var points := PackedVector3Array()
		for spot: MovableSpot in movables:
			points.append(spot.position)
		_movable_grid = SpotGrid.create(points)
	return _movable_grid


## loose: sueltos del terreno (montoncitos y cajas); reemplazan a los de la carrera anterior.
func set_terrain(pieces: Array[TerrainPiece], loose: Array[MovableSpot] = []) -> void:
	terrain = pieces.duplicate()
	_terrain_grid = null
	if _terrain_movables == 0 and loose.is_empty():
		return
	movables.resize(movables.size() - _terrain_movables)
	movables.append_array(loose)
	_terrain_movables = loose.size()
	_movable_grid = null


## Por el centro de cada pieza.
func terrain_grid() -> SpotGrid:
	if _terrain_grid == null:
		var points := PackedVector3Array()
		for piece: TerrainPiece in terrain:
			points.append(piece.position)
		_terrain_grid = SpotGrid.create(points)
	return _terrain_grid


func length() -> float:
	return curve.get_baked_length()


## Búsqueda global: solo para colocar vehículos, porque la pista puede pasar sobre sí misma.
func closest_offset(position: Vector3) -> float:
	return curve.get_closest_offset(position)


## Distancia sobre la curva más próxima a position, buscando solo cerca de hint.
func closest_offset_near(position: Vector3, hint: float,
		window: float = SEARCH_WINDOW) -> float:
	if _samples.is_empty():
		prepare()
	var count: int = _samples.size()
	var center: int = roundi(hint / _spacing)
	var reach: int = mini(ceili(window / _spacing), count >> 1)
	var best: int = 0
	var best_distance: float = INF
	for index: int in range(center - reach, center + reach + 1):
		var distance: float = position.distance_squared_to(_samples[posmod(index, count)])
		if distance < best_distance:
			best_distance = distance
			best = index
	# Proyección sobre los dos tramos vecinos para no saltar de punto en punto.
	var middle: Vector3 = _samples[posmod(best, count)]
	var result: float = best * _spacing
	var error: float = best_distance
	for side: int in [-1, 1]:
		var segment: Vector3 = _samples[posmod(best + side, count)] - middle
		var size: float = segment.length_squared()
		if size <= 0.000001:
			continue
		var along: float = clampf((position - middle).dot(segment) / size, 0.0, 1.0)
		var distance: float = position.distance_squared_to(middle + segment * along)
		if distance < error:
			error = distance
			result = (best + side * along) * _spacing
	return fposmod(result, _length)


## Punto de la curva más cercano en planta entre las alturas dadas, o -1 si no hay. Recorre
## las muestras de a STRIDE: es para reubicar, no para cada paso.
func closest_offset_between(position: Vector3, min_height: float, max_height: float) -> float:
	const STRIDE: int = 4
	if _samples.is_empty():
		prepare()
	var best: int = -1
	var best_distance: float = INF
	for index: int in range(0, _samples.size(), STRIDE):
		var sample: Vector3 = _samples[index]
		if sample.y < min_height or sample.y > max_height:
			continue
		var x: float = sample.x - position.x
		var z: float = sample.z - position.z
		var distance: float = x * x + z * z
		if distance < best_distance:
			best_distance = distance
			best = index
	return -1.0 if best < 0 else best * _spacing


## Cuánto gira la pista, en planta, en los BEND_WINDOW siguientes. Está precalculado: los
## bots lo consultan muchas veces por paso.
func bend_at(offset: float) -> float:
	if _bends.is_empty():
		prepare()
	return _bends[posmod(roundi(offset / _spacing), _bends.size())]


func point_at(offset: float) -> Vector3:
	return curve.sample_baked(fposmod(offset, length()))


func direction_at(offset: float) -> Vector3:
	var step: Vector3 = point_at(offset + 0.5) - point_at(offset - 0.5)
	return step.normalized() if step.length_squared() > 0.000001 else Vector3.FORWARD


## Dirección horizontal hacia la derecha del sentido de carrera.
func side_at(offset: float) -> Vector3:
	return direction_at(offset).cross(Vector3.UP).normalized()


## Diferencia con signo entre dos distancias, por el camino más corto.
func offset_delta(from: float, to: float) -> float:
	var half: float = length() * 0.5
	return wrapf(to - from, -half, half)
