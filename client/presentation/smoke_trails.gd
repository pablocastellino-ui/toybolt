extends MultiMeshInstance3D
## Estelas de humo de los aviones: cada nube del estado se dibuja con varias bocanadas que se
## agrandan y se disipan. Todo sale de la nube, sin memoria: en red puede cambiar en cualquier paso.

const EffectMeshes: GDScript = preload("res://presentation/effect_meshes.gd")
const TrailShader: Shader = preload("res://presentation/fx_trail.gdshader")

const PUFFS: int = 7
const COLOR: Color = Color(0.025, 0.024, 0.026, 1.0)
## Parte de la vida en la que se desvanece.
const FADE: float = 0.35
const GROW_TICKS: float = 24.0


func _ready() -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	var puff := EffectMeshes.cloud(false, 1) as QuadMesh
	(puff.material as ShaderMaterial).shader = TrailShader
	multimesh.mesh = puff
	multimesh.instance_count = Hazards.MAX_PATCHES * PUFFS
	multimesh.visible_instance_count = 0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)


func update(patches: Array[HazardPatch], config: RaceConfig) -> void:
	var shown: int = 0
	for patch: HazardPatch in patches:
		if shown + PUFFS > multimesh.instance_count:
			break
		var def: PowerupDef = config.powerups[patch.powerup]
		var age: float = clampf(float(patch.age_ticks) / def.duration_ticks, 0.0, 1.0)
		var size: float = def.radius * lerpf(0.5, 1.7, minf(1.0, patch.age_ticks / GROW_TICKS))
		var color := COLOR
		color.a *= minf(1.0, (1.0 - age) / FADE)
		# Semilla por lugar redondeado: la misma nube conserva su forma.
		var turn: float = roundf(patch.position.x) * 1.7 + roundf(patch.position.z) * 2.3
		for index: int in PUFFS:
			var around: float = turn + TAU * index / PUFFS
			var side := Vector3(cos(around), sin(around * 1.3) * 0.5, sin(around)) \
					* def.radius * 0.35
			multimesh.set_instance_transform(shown, Transform3D(
					Basis.IDENTITY.scaled(Vector3.ONE * size), patch.position + side))
			multimesh.set_instance_color(shown, color)
			multimesh.set_instance_custom_data(shown, Color(lerpf(0.15, 0.75, age),
					around + age * 0.8, size * 0.3, fposmod(around, 1.0)))
			shown += 1
	multimesh.visible_instance_count = shown
