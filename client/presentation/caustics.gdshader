shader_type spatial;
// Cáusticas sobre la fuente (material_overlay): se suman a lo ya dibujado. El patrón está en el
// mundo y se proyecta según el sol, así que no tiene costuras ni depende de las UV.
render_mode blend_add, unshaded, depth_draw_never, cull_back, fog_disabled;

uniform float water_height = 0.0;
// Hacia dónde viaja la luz.
uniform vec3 sun_direction = vec3(-0.59, -0.74, -0.31);
uniform float strength : hint_range(0.0, 2.0) = 0.3;
// Celdas por unidad.
uniform float scale = 0.55;
uniform vec4 tint : source_color = vec4(0.82, 0.95, 1.0, 1.0);
uniform float water_time = 0.0;
// Centro de la fuente: las caras exteriores no reciben nada.
uniform vec3 basin_center = vec3(0.0);

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

vec2 hash2(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.xx + p.yz) * p.zy);
}

// Distancia al borde entre las dos celdas más cercanas de una grilla de puntos que se mecen.
float edge_distance(vec2 p, float time) {
	vec2 cell = floor(p);
	vec2 inside = fract(p);
	float first = 8.0;
	float second = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 offset = vec2(float(x), float(y));
			vec2 random = hash2(cell + offset);
			vec2 point = offset + 0.5 + 0.38 * sin(time * (0.6 + random) + random.yx * TAU);
			float gap = length(point - inside);
			if (gap < first) {
				second = first;
				first = gap;
			} else if (gap < second) {
				second = gap;
			}
		}
	}
	return second - first;
}

// Línea brillante y fina; más fina que un píxel, da su promedio en vez de titilar.
float lines(vec2 p, float time) {
	float pixel = max(length(fwidth(p)), 0.0001);
	float line = 1.0 - smoothstep(0.0, 0.26 + pixel, edge_distance(p, time));
	return mix(line * line * line, 0.06, smoothstep(0.25, 0.8, pixel));
}

// Curva las líneas: sin esto las celdas tienen lados rectos y parecen vidrio rajado.
vec2 bend(vec2 p, float time) {
	p += 0.2 * sin(p.yx * vec2(2.3, 2.7) + vec2(0.7, -0.6) * time);
	return p + 0.09 * sin(p.yx * vec2(5.9, 5.1) + vec2(-0.9, 1.1) * time);
}

void fragment() {
	float above = world_position.y - water_height;
	// Fuerte en el fondo, menos junto al borde del agua y casi nada 1 u más arriba.
	float depth = above < 0.0 ? mix(0.35, 1.0, smoothstep(0.0, 0.9, -above))
			: 0.35 * (1.0 - smoothstep(0.0, 1.0, above));
	vec3 normal = normalize(world_normal);
	vec2 inward = basin_center.xz - world_position.xz;
	float facing = smoothstep(-0.2, 0.3,
			max(normal.y, dot(normal.xz, inward / max(length(inward), 0.001))));
	float amount = depth * facing;
	// Punto del agua por el que entró el rayo que llega acá.
	vec3 ray = normalize(sun_direction);
	vec3 entry = world_position - ray * (above / min(ray.y, -0.2));
	vec2 p = bend(entry.xz * scale, water_time);
	float pattern = lines(p, water_time * 1.3)
			+ lines(p * 1.63 + vec2(3.7, 1.9), -water_time) * 0.55;
	ALBEDO = tint.rgb * pattern * strength * amount;
}
