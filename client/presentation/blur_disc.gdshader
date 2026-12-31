shader_type spatial;
// Lo que gira rápido se ve como un disco parejo y borroso, en vez de saltar entre posiciones.
// Con `rings`, una rueda: goma, llanta y eje; sin ellos, una hélice.
render_mode blend_mix, depth_draw_never, cull_disabled;

uniform bool rings = false;
instance uniform float opacity = 0.0;

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	if (r > 1.0) {
		discard;
	}
	float edge = 1.0 - smoothstep(0.93, 1.0, r);
	if (rings) {
		float rim = 1.0 - smoothstep(0.52, 0.6, r);
		float groove = 0.85 + 0.15 * sin(r * 46.0);
		ALBEDO = mix(vec3(0.015), vec3(0.45, 0.46, 0.48) * groove, rim);
		METALLIC = rim * 0.8;
		ROUGHNESS = mix(0.75, 0.3, rim);
		ALPHA = opacity * edge;
	} else {
		// Más densa cerca del cubo, con el anillo claro de las puntas.
		float tip = smoothstep(0.82, 0.9, r) * (1.0 - smoothstep(0.9, 0.97, r));
		ALBEDO = mix(vec3(0.05), vec3(0.3), tip);
		ROUGHNESS = 0.4;
		ALPHA = opacity * edge * (mix(0.75, 0.4, r) + tip * 0.15);
	}
}
