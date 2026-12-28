extends RefCounted
## Comprueba que el modelo de un salto coincida con su colisión (TrackBuilder.jump_profile).

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")


## parts: todas las mallas que forman el salto, con el mismo origen que main.
static func check(test: RefCounted, ramp: Dictionary, main: Mesh, parts: Array[Mesh]) -> void:
	var vertices := PackedVector3Array()
	for part: Mesh in parts:
		for surface: int in part.get_surface_count():
			vertices.append_array(part.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
	var label: String = ramp["model"]
	test.call(&"assert_near", main.get_aabb().end.x, TrackBuilder.ramp_span(ramp), 0.1,
			"largo de %s" % label)
	var profile: Array[PackedVector2Array] = TrackBuilder.jump_profile(ramp)
	for piece: PackedVector2Array in [profile[0], profile[2]]:
		# Los extremos están biselados.
		for point: Vector2 in piece.slice(1, -1):
			var top: float = -INF
			for vertex: Vector3 in vertices:
				if absf(vertex.x - point.x) < 0.05 and absf(vertex.z) < 1.0:
					top = maxf(top, vertex.y)
			test.call(&"assert_near", top, maxf(point.y, 0.03), 0.02,
					"%s a %.1f del pie" % [label, point.x])
	for point: Vector2 in profile[1].slice(0, 2):
		var top: float = -INF
		for vertex: Vector3 in vertices:
			if absf(vertex.x - (profile[1][0].x + profile[1][1].x) * 0.5) < 1.0 \
					and absf(vertex.z) < 6.0:
				top = maxf(top, vertex.y)
		test.call(&"assert_near", top, point.y, 0.1, "objeto bajo %s" % label)
