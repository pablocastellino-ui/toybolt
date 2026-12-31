shader_type spatial;
// Lomas: tierra, arena, harina, azúcar, aserrín o un trapo. Color con grano y parches; el
// borde se deshace en granos sueltos (alfa del color por vértice).
render_mode cull_back;

uniform vec3 base : source_color = vec3(0.3, 0.2, 0.11);
// Parches de otro tono (pasto) y motas claras (piedritas, perlita, cristales).
uniform vec3 patch_color : source_color = vec3(0.2, 0.32, 0.08);
uniform float patch_amount = 0.0;
uniform vec3 speck : source_color = vec3(0.8, 0.76, 0.68);
uniform float speck_amount = 0.04;
uniform float grain = 1.0;
uniform float rough = 0.9;
// Cuadros de tela.
uniform float checks = 0.0;

varying vec3 world;

float hash(vec2 cell) {
	vec3 mixed = fract(vec3(cell.xyx) * 0.1031);
	mixed += dot(mixed, mixed.yzx + 33.33);
	return fract((mixed.x + mixed.y) * mixed.z);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 part = fract(p);
	vec2 blend = part * part * (3.0 - 2.0 * part);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), blend.x),
			mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0)), blend.x), blend.y);
}

float lumps(vec2 p) {
	mat2 turn = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	return noise(p) * 0.55 + noise(turn * p * 2.7) * 0.3 + noise(turn * turn * p * 6.3) * 0.15;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz * 1.6;
	float height = lumps(p);
	vec2 slope = vec2(lumps(p + vec2(0.15, 0.0)), lumps(p + vec2(0.0, 0.15))) - height;
	vec3 up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(up - vec3(slope.x, 0.0, slope.y)
			* 2.2 * grain), 0.0)).xyz);
	vec3 color = base * (0.65 + 0.7 * height);
	float patch_mask = smoothstep(0.62 - patch_amount * 0.25, 0.7 - patch_amount * 0.2,
			noise(world.xz * 0.75 + 31.0) + noise(world.xz * 4.0) * 0.12);
	color = mix(color, patch_color * (0.7 + 0.6 * height), patch_mask * step(0.001, patch_amount));
	vec2 cell = world.xz * 7.0;
	float dots = step(1.0 - speck_amount * 1.6, hash(floor(cell)))
			* smoothstep(0.42, 0.25, length(fract(cell) - 0.5));
	color = mix(color, speck, dots);
	vec2 weave = step(0.5, fract(world.xz * 0.75));
	color *= 1.0 - checks * 0.22 * (weave.x + weave.y);
	// Pie en sombra, cima clara y una luz fija: el bulto se lee de lejos y a cualquier hora.
	float facing = dot(up, normalize(vec3(0.55, 0.75, 0.35))) - 0.75;
	ALBEDO = color * (0.72 + 0.5 * COLOR.g) * clamp(1.0 + facing * 2.0, 0.6, 1.5);
	ROUGHNESS = rough;
	SPECULAR = 0.25;
	// Borde desflecado: granos cada vez más sueltos.
	if (COLOR.a + (noise(world.xz * 5.0) - 0.5) * 0.8 < 0.5) {
		discard;
	}
}
