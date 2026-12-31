extends "res://presentation/toy_model.gd"
## Nave: casco, vidrio y las bocas que brillan. Flota: el origen es su centro.

const GLOW_SHADER: Shader = preload("res://presentation/ship_glow.gdshader")

## Encastre del soporte de exhibición, en la panza.
var socket: Vector3 = Vector3.ZERO
## Bocas de las toberas: centro (x, y, z) y radio (w).
var nozzles: Array[Vector4] = []

var _glow_material: ShaderMaterial


func glow() -> MeshInstance3D:
	_glow_material = ShaderMaterial.new()
	_glow_material.shader = GLOW_SHADER
	var instance: MeshInstance3D = _instance(&"Glow", _glow_material)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


## Empuje de las toberas, de 0 a 1.
func set_thrust(value: float) -> void:
	_glow_material.set_shader_parameter(&"thrust", value)
