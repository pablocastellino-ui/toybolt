shader_type spatial;
// Chispa incandescente: trazo fino a lo largo de su velocidad (eje Y de la instancia), de cara
// a la cámara. El color, de alto rango, trae la temperatura.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform,
		shadows_disabled;

void vertex() {
	vec3 centre = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	vec3 axis = mat3(VIEW_MATRIX) * MODEL_MATRIX[1].xyz;
	vec3 side = normalize(cross(axis, -centre) + vec3(1e-5, 0.0, 0.0));
	// De lejos no baja de un par de píxeles, para que no titile.
	float width = max(length(MODEL_MATRIX[0].xyz), -centre.z * 0.0024);
	VERTEX = centre + axis * VERTEX.y + side * VERTEX.x * width;
}

void fragment() {
	float across = clamp(1.0 - abs(UV.x * 2.0 - 1.0), 0.0, 1.0);
	// La cabeza (UV.y = 0) brilla y la cola se apaga.
	float along = smoothstep(0.0, 0.08, UV.y) * (1.0 - UV.y * UV.y);
	ALBEDO = COLOR.rgb * mix(0.6, 1.6, across * along);
	ALPHA = clamp(across * along * 2.2, 0.0, 1.0) * COLOR.a;
}
