shader_type spatial;
// Barro en las ruedas y los bajos de un auto: se dibuja encima de sus materiales y se
// desvanece solo.
render_mode blend_mix, depth_draw_never, cull_back;

uniform vec3 base : source_color = vec3(0.2, 0.12, 0.06);
uniform float amount = 0.0;
// Centro y vertical del auto.
uniform vec3 center = vec3(0.0);
uniform vec3 up = vec3(0.0, 1.0, 0.0);

varying vec3 local;
varying vec3 world;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

// Ruido suave: las salpicaduras no se ven como cuadrados.
float noise(vec3 p) {
	vec3 cell = floor(p);
	vec3 part = fract(p);
	part = part * part * (3.0 - 2.0 * part);
	return mix(mix(mix(hash(cell), hash(cell + vec3(1, 0, 0)), part.x),
			mix(hash(cell + vec3(0, 1, 0)), hash(cell + vec3(1, 1, 0)), part.x), part.y),
			mix(mix(hash(cell + vec3(0, 0, 1)), hash(cell + vec3(1, 0, 1)), part.x),
			mix(hash(cell + vec3(0, 1, 1)), hash(cell + vec3(1)), part.x), part.y), part.z);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local = VERTEX;
}

void fragment() {
	float height = dot(world - center, up);
	float splat = noise(local * 13.0) * 0.45 + noise(local * 4.5) * 0.55;
	float low = smoothstep(-0.25, -0.9, height + (splat - 0.5) * 0.7);
	// Más claro que el charco de barro: es una capa fina que se está secando.
	ALBEDO = base * (0.9 + 0.3 * splat) + vec3(0.04, 0.025, 0.012);
	ROUGHNESS = 0.55;
	ALPHA = clamp(low * smoothstep(0.34, 0.5, splat) * 1.6, 0.0, 0.95) * amount;
}
