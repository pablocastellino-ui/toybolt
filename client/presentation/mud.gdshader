shader_type spatial;
// Barro y pastas (harina mojada, témpera, gel, grasa): relieve blando con brillo húmedo en
// partes. El alfa del color por vértice funde el borde con el piso.
render_mode blend_mix, depth_draw_never, cull_back;

uniform vec3 base : source_color = vec3(0.2, 0.12, 0.06);
// Aspereza de las partes mojadas y de las secas.
uniform float wet = 0.12;
uniform float dry = 0.7;
uniform float opacity = 1.0;

varying vec3 world;

vec2 gradient(vec2 cell) {
	vec3 mixed = fract(vec3(cell.xyx) * vec3(0.1031, 0.103, 0.0973));
	mixed += dot(mixed, mixed.yzx + 33.33);
	return fract((mixed.xx + mixed.yz) * mixed.zy) * 2.0 - 1.0;
}

// Ruido de gradiente, de 0 a 1: el de valores dejaba ver sus celdas.
float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 part = fract(p);
	vec2 blend = part * part * part * (part * (part * 6.0 - 15.0) + 10.0);
	float low = mix(dot(gradient(cell), part),
			dot(gradient(cell + vec2(1.0, 0.0)), part - vec2(1.0, 0.0)), blend.x);
	float high = mix(dot(gradient(cell + vec2(0.0, 1.0)), part - vec2(0.0, 1.0)),
			dot(gradient(cell + vec2(1.0)), part - vec2(1.0)), blend.x);
	return clamp(mix(low, high, blend.y) * 0.75 + 0.5, 0.0, 1.0);
}

// La segunda octava va girada: así no se ven las celdas del ruido.
float lumps(vec2 p) {
	return noise(p * 1.3) * 0.65 + noise(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 3.1) * 0.35;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float height = lumps(world.xz);
	vec2 slope = vec2(lumps(world.xz + vec2(0.12, 0.0)), lumps(world.xz + vec2(0.0, 0.12)))
			- height;
	vec3 up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(up - vec3(slope.x, 0.0, slope.y) * 1.4),
			0.0)).xyz);
	// El agua queda en los hoyos y brilla.
	float pool = smoothstep(0.55, 0.35, noise(world.xz * 0.8 + 17.0));
	ALBEDO = base * (0.7 + 0.6 * height) * mix(1.0, 0.7, pool);
	ROUGHNESS = mix(dry, wet, pool);
	SPECULAR = mix(0.35, 0.6, pool);
	// Borde desflecado, con salpicones sueltos.
	float edge = COLOR.a + (noise(world.xz * 2.6) - 0.5) * 0.7;
	ALPHA = smoothstep(0.25, 0.55, edge) * opacity;
}
