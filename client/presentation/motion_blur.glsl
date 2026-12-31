#[compute]
#version 450
// Desenfoque de movimiento de la carrera (motion_blur.gd). Lo dibujado trae su movimiento en
// pantalla en el buffer de velocidad del motor; donde no hay (-1), como el fondo sin geometría, se
// reconstruye con la profundidad y la cámara del fotograma anterior. mode 0 desenfoca a una imagen
// aparte y mode 1 la copia de vuelta. También ondula lo que se ve a través del aire caliente de las
// naves: la copia de pantalla de los sombreadores espaciales sale más oscura con reflejos.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 0) uniform sampler2D color_map;
layout(set = 0, binding = 1) uniform sampler2D depth_map;
layout(set = 0, binding = 2) uniform sampler2D velocity_map;
layout(rgba16f, set = 0, binding = 3) uniform restrict writeonly image2D target;
// spots: zonas que quedan nítidas, como los números (centro en UV y radio en alturas de pantalla).
// heat: aire caliente (centro en UV, radio y profundidad) y en strength.x cuánto ondula.
struct Heat {
	vec4 place;
	vec4 strength;
};

layout(set = 0, binding = 4, std430) restrict readonly buffer Zones {
	vec4 spots[16];
	Heat heat[16];
} zones;

layout(push_constant, std430) uniform Params {
	mat4 reprojection;
	vec2 size;
	// Fracción del movimiento de un fotograma que se ve barrida.
	float factor;
	// Largo máximo, en fracción del alto.
	float max_length;
	int samples;
	int mode;
	int spot_count;
	int heat_count;
	float time;
} params;

vec2 motion(vec2 uv, float depth) {
	vec2 velocity = textureLod(velocity_map, uv, 0.0).xy;
	if (velocity.x > -0.99 || velocity.y > -0.99) {
		return velocity;
	}
	vec4 previous = params.reprojection * vec4(uv * 2.0 - 1.0, depth, 1.0);
	if (previous.w <= 0.0) {
		return vec2(0.0);
	}
	return previous.xy / previous.w * 0.5 + 0.5 - uv;
}

// Barrido de un punto, en píxeles. El centro de la vista, hacia donde se va, queda casi nítido.
vec2 streak(vec2 uv, float depth) {
	vec2 pixels = motion(uv, depth) * params.size * params.factor;
	vec2 from_centre = (uv - vec2(0.5, 0.45)) * vec2(params.size.x / params.size.y, 1.0);
	pixels *= mix(0.12, 1.0, smoothstep(0.1, 0.6, length(from_centre)));
	float limit = params.max_length * params.size.y;
	float len = length(pixels);
	return len > limit ? pixels * (limit / len) : pixels;
}

bool is_sharp(vec2 uv) {
	vec2 aspect = vec2(params.size.x / params.size.y, 1.0);
	for (int i = 0; i < params.spot_count; i++) {
		if (length((uv - zones.spots[i].xy) * aspect) < zones.spots[i].z) {
			return true;
		}
	}
	return false;
}

// Desplazamiento en UV por el aire caliente que haya delante de este punto.
vec2 shimmer(vec2 uv, float depth) {
	vec2 offset = vec2(0.0);
	float aspect = params.size.x / params.size.y;
	for (int i = 0; i < params.heat_count; i++) {
		Heat heat = zones.heat[i];
		vec2 at = (uv - heat.place.xy) * vec2(aspect, 1.0) / heat.place.z;
		// Lo que está delante del aire caliente no se deforma.
		if (dot(at, at) >= 1.0 || depth > heat.place.w) {
			continue;
		}
		float mask = (1.0 - dot(at, at)) * heat.strength.x;
		vec2 wave = vec2(sin(at.y * 17.0 - params.time * 23.0) + sin(at.x * 9.0 + params.time * 13.0),
				cos(at.x * 15.0 - params.time * 19.0) + sin(at.y * 7.0 - params.time * 11.0));
		offset += wave * mask * 0.0013;
	}
	return offset;
}

void main() {
	ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
	if (pixel.x >= int(params.size.x) || pixel.y >= int(params.size.y)) {
		return;
	}
	vec4 color = texelFetch(color_map, pixel, 0);
	if (params.mode == 1) {
		imageStore(target, pixel, color);
		return;
	}
	vec2 uv = (vec2(pixel) + 0.5) / params.size;
	float depth = textureLod(depth_map, uv, 0.0).x;
	if (params.heat_count > 0) {
		vec2 offset = shimmer(uv, depth);
		if (offset != vec2(0.0)) {
			uv += offset;
			color = textureLod(color_map, uv, 0.0);
		}
	}
	vec2 pixels = streak(uv, depth);
	float len = length(pixels);
	if (len < 1.0 || is_sharp(uv)) {
		imageStore(target, pixel, color);
		return;
	}
	// Ruido de gradiente: desplaza las muestras para que no se vean copias.
	float noise = fract(52.9829189 * fract(dot(vec2(pixel), vec2(0.06711056, 0.00583715))));
	vec3 sum = color.rgb;
	float total = 1.0;
	for (int i = 0; i < params.samples; i++) {
		float t = (float(i) + noise) / float(params.samples) - 0.5;
		vec2 at = uv + pixels * t / params.size;
		if (any(lessThan(at, vec2(0.0))) || any(greaterThan(at, vec2(1.0))) || is_sharp(at)) {
			continue;
		}
		float other = textureLod(depth_map, at, 0.0).x;
		float weight = 1.0;
		// Profundidad invertida: un valor mayor está más cerca. Algo más cercano que se mueve
		// menos, como un vehículo, no se derrama sobre lo de atrás.
		if (other > depth * 1.08) {
			weight = clamp(length(streak(at, other)) / len * 2.0 - 0.5, 0.0, 1.0);
		}
		sum += textureLod(color_map, at, 0.0).rgb * weight;
		total += weight;
	}
	imageStore(target, pixel, vec4(sum / total, color.a));
}
