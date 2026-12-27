shader_type spatial;
// Alfa premultiplicado: el reflejo se suma entero aunque el vidrio sea transparente.
render_mode blend_premul_alpha, cull_back;
// Vidrio de plástico grueso: tinte ahumado, más opaco y reflectante de canto. La rugosidad del
// mapa lleva las huellas y el polvo.

uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap_anisotropic;
uniform vec4 tint : source_color = vec4(0.06, 0.075, 0.085, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.55;
// 0,5 equivale a una reflectancia de 4 %; el acrílico (índice 1,49) queda apenas por debajo.
uniform float specular : hint_range(0.0, 1.0) = 0.49;
// Impactos que rajan el vidrio: centro y alcance.
uniform vec4 crack_spot[2];
uniform int crack_count = 0;

#include "toy_damage.gdshaderinc"

void vertex() {
	local_position = VERTEX;
	local_normal = NORMAL;
	if (damage > 0.0) {
		VERTEX += dent_offset(VERTEX);
	}
}

const int RAYS = 11;
// Largo de cada tramo recto de una fisura.
const float SEGMENT = 0.05;

// Cobertura de una línea: más fina que un píxel, se atenúa en vez de titilar.
float line(float gap, float width, float pixel) {
	float soft = max(width, pixel * 0.7);
	return clamp(1.0 - gap / soft, 0.0, 1.0) * clamp(width / soft + 0.15, 0.0, 1.0);
}

// Desvío de una fisura: lineal entre quiebres, así los tramos son rectos.
float kink(float r, float ray, float spot) {
	float at = r / SEGMENT;
	float a = hash13(vec3(floor(at), ray, spot + seed));
	float b = hash13(vec3(floor(at) + 1.0, ray, spot + seed));
	return (mix(a, b, fract(at)) - 0.5) * 0.024 * min(at, 1.0);
}

// Acrílico roto: punto astillado, fisuras radiales y tramos concéntricos entre ellas.
// Devuelve la cobertura, y en `facet` la inclinación de la cara rota que refleja.
float cracks(vec3 p, vec3 n, out float facet) {
	float result = 0.0;
	facet = 0.0;
	float pixel = length(fwidth(p)) * 0.7;
	vec3 side = normalize(cross(n, vec3(0.1, 0.3, 1.0)));
	vec3 other = cross(n, side);
	for (int i = 0; i < crack_count; i++) {
		vec3 q = p - crack_spot[i].xyz;
		float reach = crack_spot[i].w;
		vec2 at = vec2(dot(q, side), dot(q, other));
		float r = length(at);
		if (length(q) >= reach) {
			continue;
		}
		float spot = float(i) * 17.0;
		float sector = TAU / float(RAYS);
		float angle = atan(at.y, at.x);
		float nearest = floor(angle / sector + 0.5);
		for (int k = -1; k <= 1; k++) {
			float ray = mod(nearest + float(k), float(RAYS));
			float heading = (nearest + float(k)) * sector
					+ (hash13(vec3(ray, spot, seed)) - 0.5) * sector * 0.8;
			vec2 along = vec2(cos(heading), sin(heading));
			float u = dot(at, along);
			float far = reach * (0.25 + 0.75 * hash13(vec3(spot, ray, seed + 3.0)));
			if (u <= 0.0 || u >= far) {
				continue;
			}
			float v = dot(at, vec2(-along.y, along.x)) - kink(u, ray, spot);
			float crack = line(abs(v), 0.0016 * (1.0 - u / far) + 0.0002, pixel);
			if (crack > result) {
				result = crack;
				facet = hash13(vec3(floor(u / SEGMENT), ray, spot)) * 2.0 - 1.0;
			}
		}
		// Cuerdas rectas y cortas entre dos radios vecinos.
		float low = floor(angle / sector);
		float middle = (low + 0.5) * sector;
		for (int ring = 0; ring < 2; ring++) {
			vec3 key = vec3(mod(low, float(RAYS)), float(ring) + spot, seed + 7.0);
			if (hash13(key) < 0.55) {
				continue;
			}
			float radius = reach * (0.13 + 0.17 * float(ring) + 0.1 * hash13(key + 2.0));
			float tilt = (hash13(key + 4.0) - 0.5) * 0.6;
			float gap = abs(r * cos(angle - middle - tilt) - radius);
			float crack = line(gap, 0.0007, pixel) * step(abs(angle - middle), sector * 0.55);
			if (crack > result) {
				result = crack;
				facet = hash13(key + 6.0) * 2.0 - 1.0;
			}
		}
		// Astillas del impacto: esquirlas angulosas muy chicas.
		float shard = floor((angle + r * 12.0) / (TAU / 17.0));
		float size = 0.006 + 0.018 * hash13(vec3(shard, spot, seed));
		float crushed = (1.0 - smoothstep(size - pixel, size + pixel, r))
				* (0.35 + 0.65 * hash13(vec3(shard, floor(r / 0.008), spot)));
		if (crushed > result) {
			result = crushed;
			facet = hash13(vec3(shard, spot, 9.0)) * 2.0 - 1.0;
		}
	}
	return result;
}

void fragment() {
	float roughness = texture(orm_map, UV).g;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float smudge = smoothstep(0.07, 0.25, roughness);
	float cover = clamp(opacity + edge * 0.4 + smudge * 0.06, 0.0, 1.0);
	ALBEDO = mix(tint.rgb, vec3(0.45), smudge * 0.15) * cover;
	ALPHA = cover;
	PREMUL_ALPHA_FACTOR = 1.0;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	if (damage > 0.0) {
		vec3 normal = normalize(local_normal);
		vec3 change = MODEL_NORMAL_MATRIX * dent_normal(local_position, normal);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(change, 0.0)).xyz);
		float facet;
		float crack = cracks(local_position, normal, facet) * smoothstep(0.58, 0.68, damage);
		if (crack > 0.0) {
			// Cada cara rota mira distinto: unas brillan y otras casi no se ven, según el ángulo.
			vec3 lean = normalize(cross(NORMAL, vec3(0.3, 1.0, 0.2)));
			NORMAL = normalize(NORMAL + lean * facet * 0.7 * crack);
			float glint = 0.5 + 0.5 * sin(dot(VIEW, lean) * 14.0 + facet * 9.0);
			float cover_crack = crack * (0.3 + 0.55 * glint);
			ALBEDO = mix(ALBEDO, vec3(0.62, 0.7, 0.72), cover_crack);
			ALPHA = mix(ALPHA, 0.92, cover_crack);
			ROUGHNESS = mix(ROUGHNESS, 0.1, crack);
		}
	}
}
