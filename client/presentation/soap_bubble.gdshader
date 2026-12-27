shader_type spatial;
// Alfa premultiplicado, sin luz: la burbuja se lee igual al sol y a la sombra. El centro queda
// limpio para ver el auto; el color se concentra en el canto.
render_mode blend_premul_alpha, cull_back, unshaded, shadows_disabled;

uniform vec3 edge_color : source_color = vec3(0.08, 0.4, 0.74);
uniform float wobble = 0.045;

varying vec3 surface;

void vertex() {
	surface = NORMAL;
	float wave = sin(NORMAL.x * 5.0 + TIME * 4.0) * sin(NORMAL.y * 4.0 - TIME * 3.0)
			+ sin(NORMAL.z * 6.0 + TIME * 2.5) * 0.5;
	VERTEX += NORMAL * wave * wobble;
}

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float edge = 1.0 - facing;
	// Irisación de película de jabón: colores que se mueven despacio por el canto.
	float film = edge * 2.2 + surface.y * 0.5 + sin(surface.x * 3.0 + TIME * 0.6) * 0.25
			+ sin(surface.z * 4.0 - TIME * 0.45) * 0.2;
	vec3 iridescence = 0.55 + 0.45 * cos(6.2831 * (film + vec3(0.0, 0.33, 0.67)));
	float body = smoothstep(0.32, 0.88, edge);
	float outline = smoothstep(0.62, 0.8, edge);
	float cover = clamp(0.015 + body * 0.32 + outline * 0.5, 0.0, 0.85);
	// Canto azul con irisación: contrasta sobre claro; el hilo claro, sobre oscuro.
	vec3 color = mix(mix(edge_color, iridescence, 0.55), edge_color, outline * 0.45);
	float line = smoothstep(0.84, 0.9, edge) * (1.0 - smoothstep(0.93, 0.98, edge));
	// Reflejos fijos respecto de la cámara, como los de una ventana.
	vec3 normal = normalize(NORMAL);
	float window = smoothstep(0.955, 0.985, dot(normal, normalize(vec3(-0.5, 0.62, 0.6))));
	float glint = smoothstep(0.985, 0.996, dot(normal, normalize(vec3(0.58, -0.5, 0.64))));
	vec3 light = vec3(window * 0.6 + glint * 0.3) + mix(iridescence, vec3(1.0), 0.6) * line * 0.5;
	ALBEDO = color * cover + light;
	ALPHA = clamp(cover + window * 0.3, 0.0, 1.0);
	PREMUL_ALPHA_FACTOR = 1.0;
}
