class_name MovableVehicle
extends RefCounted
## Forma de un vehículo ante los obstáculos: cápsulas (una esfera si A == B).
## Los centros son los del final del paso.

var starts: PackedVector3Array = PackedVector3Array()
var ends: PackedVector3Array = PackedVector3Array()
var radii: PackedFloat32Array = PackedFloat32Array()
var mass: float = 1.0
var velocity: Vector3 = Vector3.ZERO
## Desplazamiento del vehículo durante el paso.
var motion: Vector3 = Vector3.ZERO


func add_capsule(a: Vector3, b: Vector3, radius: float) -> void:
	starts.append(a)
	ends.append(b)
	radii.append(radius)


func add_sphere(center: Vector3, radius: float) -> void:
	add_capsule(center, center, radius)
