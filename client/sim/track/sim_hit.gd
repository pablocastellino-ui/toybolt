class_name SimHit
extends RefCounted
## Resultado de una consulta al mundo.

var hit: bool = false
var position: Vector3 = Vector3.ZERO
var normal: Vector3 = Vector3.UP
## Fracción del recorrido que se puede avanzar sin tocar.
var fraction: float = 1.0
## Superficie tocada; null equivale a superficie dura.
var surface: SurfaceProperties = null
