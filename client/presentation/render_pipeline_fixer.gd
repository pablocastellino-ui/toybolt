extends Node
## Ajustes de dibujo de un escenario: tonos ACES, resplandor, niebla volumétrica, sombras del
## sol, agua con reflejo y cáusticas, y oclusión en los materiales. Solo asigna valores fijos:
## aplicarlo otra vez no cambia nada. Lo que decide la calidad gráfica se consulta allí.

const GraphicsQuality: GDScript = preload("res://presentation/graphics_quality.gd")
const PlanarReflection: GDScript = preload("res://presentation/planar_reflection.gd")
const CAUSTICS: Shader = preload("res://presentation/caustics.gdshader")

## Exposición y blanco de ACES. Con más exposición, la mesada al sol lava la guía (RF-85).
const TONEMAP_EXPOSURE: float = 0.85
const TONEMAP_WHITE: float = 6.0

const GLOW_THRESHOLD: float = 1.2
const GLOW_INTENSITY: float = 0.25
## Niebla tenue: la habitación mide 680 u y la cámara va a ras.
const FOG_DENSITY: float = 0.0008
const FOG_ANISOTROPY: float = 0.5
const FOG_LENGTH: float = 260.0
const FOG_ALBEDO: Color = Color(1.0, 0.93, 0.84)
const FOG_GI_INJECT: float = 0.2
const SHADOW_DISTANCE: float = 220.0
const SUN_ANGULAR_SIZE: float = 0.5
const SHADOW_BIAS: float = 0.03
const SHADOW_NORMAL_BIAS: float = 1.5
const AO_LIGHT_AFFECT: float = 0.2
## Profundidad del fondo de la fuente, si falta la lámina de agua que la marque.
const BASIN_DEPTH: float = 1.05

## Materiales que se animan con el reloj del agua.
var _animated: Array[ShaderMaterial] = []
var _time: float = 0.0


## Valores propios de la pista; lo que no figura queda como en la Cocina.
var _overrides: Dictionary = {}


## `root` debe estar en el árbol. overrides: "exposure", "white", "fog" (false la quita),
## "shadow_distance", "shadow_splits" (2 en exteriores) y "sun_size" (0 evita la penumbra
## variable, que es cara a cielo abierto), "sun_blur", "ssr" (false quita los reflejos en
## pantalla) y "ssil" (true agrega el rebote de luz en pantalla).
func apply(root: Node3D, overrides: Dictionary = {}) -> void:
	_overrides = overrides
	_animated.clear()
	for node: Node in root.find_children("*", "WorldEnvironment", true, false):
		_fix_environment(node as WorldEnvironment)
	var sun_direction := Vector3.DOWN
	for node: Node in root.find_children("*", "DirectionalLight3D", true, false):
		var light := node as DirectionalLight3D
		if light.light_bake_mode == Light3D.BAKE_DYNAMIC:
			_fix_sun(light)
			sun_direction = -light.global_transform.basis.z.normalized()
	var heights: Dictionary[String, float] = {}
	var basins: Array[MeshInstance3D] = []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		var label: String = instance.name
		if label.begins_with("ReflectionPlane"):
			_fix_water(instance)
			var box: AABB = instance.global_transform * instance.get_aabb()
			heights[label.trim_prefix("ReflectionPlane")] = box.end.y
			continue
		if label.begins_with("WaterBasin"):
			basins.append(instance)
		_fix_materials(instance)
	for basin: MeshInstance3D in basins:
		var box: AABB = basin.global_transform * basin.get_aabb()
		var height: float = heights.get(String(basin.name).trim_prefix("WaterBasin"),
				box.position.y + BASIN_DEPTH)
		_fix_basin(basin, height, box.get_center(), sun_direction)


func _process(delta: float) -> void:
	_time += delta
	for material: ShaderMaterial in _animated:
		material.set_shader_parameter(&"water_time", _time)


# El Environment viene compartido con la escena en caché: se cambia una copia.
func _fix_environment(node: WorldEnvironment) -> void:
	var environment: Environment = node.environment
	if environment == null:
		return
	if not environment.has_meta(GraphicsQuality.CALIBRATED_META):
		environment = environment.duplicate() as Environment
		environment.set_meta(GraphicsQuality.CALIBRATED_META, true)
		node.environment = environment
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = _overrides.get("exposure", TONEMAP_EXPOSURE)
	environment.tonemap_white = _overrides.get("white", TONEMAP_WHITE)
	environment.glow_enabled = true
	environment.glow_hdr_threshold = GLOW_THRESHOLD
	environment.glow_intensity = GLOW_INTENSITY
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	if not _overrides.get("fog", true):
		environment.set_meta(GraphicsQuality.NO_FOG_META, true)
	if not _overrides.get("ssr", true):
		environment.set_meta(GraphicsQuality.NO_SSR_META, true)
		environment.ssr_enabled = false
	if _overrides.get("ssil", false):
		environment.set_meta(GraphicsQuality.SSIL_META, true)
	environment.volumetric_fog_enabled = GraphicsQuality.VOLUMETRIC_FOG[GraphicsQuality.current] \
			and not environment.has_meta(GraphicsQuality.NO_FOG_META)
	environment.volumetric_fog_density = FOG_DENSITY
	environment.volumetric_fog_anisotropy = FOG_ANISOTROPY
	environment.volumetric_fog_length = FOG_LENGTH
	environment.volumetric_fog_albedo = FOG_ALBEDO
	environment.volumetric_fog_gi_inject = FOG_GI_INJECT
	# Con niebla, Godot 4.7.2 oscurece el fondo de color (lo pasa a lineal dos veces). Con el
	# cielo del ambiente se ve igual en los tres niveles de calidad.
	environment.volumetric_fog_sky_affect = 0.0
	if environment.sky != null:
		environment.background_mode = Environment.BG_SKY


func _fix_sun(sun: DirectionalLight3D) -> void:
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS \
			if _overrides.get("shadow_splits", 4) == 2 \
			else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = _overrides.get("shadow_distance", SHADOW_DISTANCE)
	sun.light_angular_distance = _overrides.get("sun_size", SUN_ANGULAR_SIZE)
	sun.shadow_bias = SHADOW_BIAS
	sun.shadow_normal_bias = SHADOW_NORMAL_BIAS
	sun.shadow_blur = _overrides.get("sun_blur", 1.0)


func _fix_water(water: MeshInstance3D) -> void:
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not water.has_node(^"PlanarReflection"):
		water.material_override = PlanarReflection.make_material()
		var reflection: PlanarReflection = PlanarReflection.new()
		reflection.name = "PlanarReflection"
		water.add_child(reflection)
	_animated.append(water.material_override as ShaderMaterial)


func _fix_basin(basin: MeshInstance3D, height: float, center: Vector3,
		sun_direction: Vector3) -> void:
	var material := basin.material_overlay as ShaderMaterial
	if material == null or material.shader != CAUSTICS:
		material = ShaderMaterial.new()
		material.shader = CAUSTICS
		# Antes que el agua, que se mezcla encima.
		material.render_priority = -1
		basin.material_overlay = material
	material.set_shader_parameter(&"water_height", height)
	material.set_shader_parameter(&"basin_center", center)
	material.set_shader_parameter(&"sun_direction", sun_direction)
	_animated.append(material)


func _fix_materials(instance: MeshInstance3D) -> void:
	if instance.mesh == null:
		return
	for surface: int in instance.mesh.get_surface_count():
		var material := instance.get_active_material(surface) as StandardMaterial3D
		if material != null and material.ao_enabled:
			material.ao_light_affect = AO_LIGHT_AFFECT
