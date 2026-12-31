shader_type spatial;
// Charco: película oscura y brillante sobre el piso. El borde irregular y la franja mojada
// vienen en el alfa del color por vértice (tools/bake_theme.gd).
render_mode blend_mix, depth_draw_never, cull_back;

uniform vec3 film : source_color = vec3(0.17, 0.17, 0.16);
// Cuánto tapa el piso: el agua poco; la leche, casi todo.
uniform float body = 1.0;
// Orilla clara y destellos, para los charcos del terreno: se leen de lejos sobre la guía.
uniform float shine = 0.0;
// Cielo que espeja el agua. El entorno cercano lo ponen las sondas.
uniform vec3 sky_low : source_color = vec3(0.86, 0.76, 0.66);
uniform vec3 sky_high : source_color = vec3(0.45, 0.58, 0.76);

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Solo donde hay lámina de agua (alfa alto) el brillo es de espejo.
	float water = smoothstep(0.35, 0.65, COLOR.a);
	vec2 ripple = vec2(sin(world.x * 0.9 + world.z * 0.4), cos(world.z * 1.1 - world.x * 0.3))
			* 0.006 * water;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(ripple.x, 1.0, ripple.y)), 0.0)).xyz);
	float fresnel = 0.03 + 0.97 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = film;
	ROUGHNESS = mix(0.55, 0.04, water);
	SPECULAR = mix(0.3, 0.7, water);
	vec3 bounce = reflect(-VIEW, NORMAL);
	float rise = clamp((INV_VIEW_MATRIX * vec4(bounce, 0.0)).y, 0.0, 1.0);
	// De frente se ve el piso mojado y oscuro; al ras, el cielo. Un gris parejo lo tapaba.
	EMISSION = mix(sky_low, sky_high, sqrt(rise)) * fresnel * 0.75 * water;
	ALPHA = clamp(COLOR.a * mix(0.9, 0.75, water) * body + fresnel * 0.5 * water, 0.0, 0.92);
	// Filo de luz en la orilla y franjas de cielo quebradas por las ondas.
	float rim = smoothstep(0.3, 0.45, COLOR.a) * smoothstep(0.66, 0.5, COLOR.a);
	float streak = smoothstep(0.55, 1.0, sin(world.x * 1.3 + world.z * 0.7
			+ 2.0 * sin(world.z * 0.6)) * sin(world.z * 0.45 - world.x * 0.2 + 1.3));
	float light = shine * (rim * 0.45 + water * (0.13 + streak * 0.8));
	EMISSION += sky_low * light;
	ALPHA = clamp(ALPHA + light * 0.6, 0.0, 0.95);
}
