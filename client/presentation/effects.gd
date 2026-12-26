extends Node3D
## Efectos breves: chispas, humo, piezas y destellos de cápsula. Son pequeños y duran
## poco para no tapar la vista de quien va detrás (RF-81).


func sparks(at: Vector3, color: Color, amount: int = 24) -> void:
	_burst(at, color, amount, 0.45, 0.18, 14.0, Vector3(0, -30, 0))


func smoke(at: Vector3) -> void:
	_burst(at, Color(0.55, 0.55, 0.56, 0.45), 10, 0.6, 0.5, 3.0, Vector3(0, 4, 0))


func pop(at: Vector3, color: Color) -> void:
	_burst(at, color, 12, 0.35, 0.22, 7.0, Vector3.ZERO)


## Piezas del color del vehículo al desarmarse.
func debris(at: Vector3, color: Color) -> void:
	_burst(at, color, 14, 0.9, 0.55, 13.0, Vector3(0, -40, 0))
	_burst(at, Color("#1C1C1E"), 6, 0.9, 0.5, 11.0, Vector3(0, -40, 0))
	smoke(at)


func _burst(at: Vector3, color: Color, amount: int, lifetime: float, size: float,
		speed: float, gravity: Vector3) -> void:
	var particles := CPUParticles3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	if color.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = material
	particles.mesh = mesh
	particles.amount = amount
	particles.lifetime = lifetime
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.direction = Vector3.UP
	particles.spread = 80.0
	particles.initial_velocity_min = speed * 0.4
	particles.initial_velocity_max = speed
	particles.gravity = gravity
	particles.angle_max = 180.0
	particles.position = at
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)
	particles.emitting = true
	particles.finished.connect(particles.queue_free)
