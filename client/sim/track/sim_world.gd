class_name SimWorld
extends RefCounted
## Consultas a la geometría estática. Los vehículos no son cuerpos físicos.
## El espacio debe pertenecer a un árbol de escena ya iniciado.

const SURFACE_META: StringName = &"surface"
## Un roce puede quedar sin contacto en el punto de choque: se repite con este radio de más.
const CONTACT_MARGIN: float = 0.02
## Capa de las lomas y los cartones: la pisan vehículos y la siguen los misiles, pero los
## proyectiles no chocan con ella (consultan con SOLID_MASK).
const SOFT_LAYER: int = 2
const SOLID_MASK: int = 1
const ALL_MASK: int = SOLID_MASK | SOFT_LAYER

var _space: RID
# Objetos de consulta reutilizados; no forman parte del estado de la carrera.
var _ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
var _shape_query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
var _sphere: SphereShape3D = SphereShape3D.new()


func _init(space: RID) -> void:
	_space = space
	_shape_query.shape_rid = _sphere.get_rid()


func raycast(from: Vector3, to: Vector3, mask: int = ALL_MASK) -> SimHit:
	var result := SimHit.new()
	_ray.collision_mask = mask
	_ray.from = from
	_ray.to = to
	var found: Dictionary = _state().intersect_ray(_ray)
	if found.is_empty():
		return result
	result.hit = true
	result.position = found["position"]
	result.normal = found["normal"]
	var length: float = from.distance_to(to)
	result.fraction = from.distance_to(result.position) / length if length > 0.0 else 0.0
	result.surface = _surface_of(found["collider_id"])
	return result


## Barre una esfera. Ignora la geometría que ya solapa al inicio: usar overlap_sphere.
func sweep_sphere(from: Vector3, motion: Vector3, radius: float,
		mask: int = ALL_MASK) -> SimHit:
	var result := SimHit.new()
	_shape_query.collision_mask = mask
	_prepare_sphere(from, radius)
	_shape_query.motion = motion
	var fractions: PackedFloat32Array = _state().cast_motion(_shape_query)
	if fractions.is_empty() or fractions[1] >= 1.0:
		return result
	result.hit = true
	result.fraction = fractions[0]
	var contact: Vector3 = from + motion * fractions[1]
	_prepare_sphere(contact, radius)
	if _fill_contact(result, contact):
		return result
	# Sin esto, la normal de respaldo frenaría en seco a quien solo roza.
	_prepare_sphere(contact, radius + CONTACT_MARGIN)
	if not _fill_contact(result, contact):
		result.normal = -motion.normalized()
	return result


## Contacto de una esfera quieta. El normal apunta hacia el centro de la esfera, o hacia afuera
## del cuerpo si el centro ya está adentro: así lo que se hundió en un macizo sale.
func overlap_sphere(center: Vector3, radius: float) -> SimHit:
	var result := SimHit.new()
	_shape_query.collision_mask = ALL_MASK
	_prepare_sphere(center, radius)
	result.hit = _fill_contact(result, center)
	return result


func _prepare_sphere(center: Vector3, radius: float) -> void:
	_sphere.radius = radius
	_shape_query.transform = Transform3D(Basis.IDENTITY, center)
	_shape_query.motion = Vector3.ZERO


func _fill_contact(result: SimHit, center: Vector3) -> bool:
	var info: Dictionary = _state().get_rest_info(_shape_query)
	if info.is_empty():
		return false
	result.position = info["point"]
	var away: Vector3 = center - result.position
	var outward: Vector3 = info["normal"]
	result.normal = away.normalized() \
			if away.length_squared() > 0.000001 and away.dot(outward) > 0.0 else outward
	result.surface = _surface_of(info["collider_id"])
	return true


func _state() -> PhysicsDirectSpaceState3D:
	return PhysicsServer3D.space_get_direct_state(_space)


func _surface_of(collider_id: int) -> SurfaceProperties:
	var collider: Object = instance_from_id(collider_id)
	if collider == null or not collider.has_meta(SURFACE_META):
		return null
	return collider.get_meta(SURFACE_META) as SurfaceProperties
