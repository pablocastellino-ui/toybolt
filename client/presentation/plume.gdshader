shader_type spatial;
// Chorro de una tobera: cono que se alarga con la velocidad. COLOR.a es su intensidad.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

varying float along;

void vertex() {
	// 0 en la boca y 1 en la punta: el cono mide 1 sobre Y.
	along = VERTEX.y + 0.5;
}

void fragment() {
	float soft = pow(abs(dot(NORMAL, VIEW)), 1.5);
	float fade = pow(1.0 - clamp(along, 0.0, 1.0), 1.6);
	float flicker = 0.9 + 0.1 * sin(along * 30.0 - TIME * 60.0);
	vec3 hot = mix(vec3(1.0, 0.45, 0.14), vec3(1.0, 0.85, 0.6), fade * fade);
	ALBEDO = hot * (1.0 + 2.0 * fade) * flicker;
	ALPHA = soft * fade * COLOR.a;
}
