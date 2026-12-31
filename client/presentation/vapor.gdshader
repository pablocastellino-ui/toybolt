shader_type spatial;
// Estela de vapor de las puntas de las alas: tramos sueltos que envejecen solos en el
// sombreador. La transformación de cada instancia lleva el tramo en el eje X.
// INSTANCE_CUSTOM: x nacimiento, y vida, z opacidad, w ancho. COLOR.r: segundos que duró.
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, skip_vertex_transform;

uniform float now = 0.0;

varying float alpha;
varying float across;

void vertex() {
	vec4 data = INSTANCE_CUSTOM;
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 axis = MODEL_MATRIX[0].xyz;
	// El extremo trasero es más viejo que el delantero.
	float age = now - data.x + (0.5 - VERTEX.x) * COLOR.r;
	float t = clamp(age / max(data.y, 0.001), 0.0, 1.0);
	vec3 side = normalize(cross(axis, CAMERA_POSITION_WORLD - centre) + vec3(0.0, 0.0001, 0.0));
	float width = data.y > 0.0 && t < 1.0 ? data.w * (1.0 + 3.0 * t) : 0.0;
	vec3 world = centre + axis * VERTEX.x + side * VERTEX.y * width;
	alpha = data.z * (1.0 - t) * (1.0 - t) * smoothstep(8.0, 20.0, length(world - CAMERA_POSITION_WORLD));
	across = VERTEX.y * 2.0;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	ALBEDO = vec3(0.9, 0.92, 0.95);
	// La cara que no mira hacia arriba no debe quedar negra.
	EMISSION = vec3(0.08);
	BACKLIGHT = vec3(0.5);
	ALPHA = alpha * (1.0 - across * across);
}
