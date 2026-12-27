// Cuadro animado sobre un plano que mira a la cámara, con mezcla entre cuadros consecutivos y
// borde suave contra la geometría. Lo usan el humo y la explosión.
// INSTANCE_CUSTOM: x avance de la animación, y giro, z distancia de fundido, w semilla.

uniform sampler2D flipbook : filter_linear_mipmap, repeat_disable;
uniform float columns = 6.0;
// Distancia a la cámara desde la que empieza a verse y tramo hasta verse entero.
uniform vec2 near_fade = vec2(1.0, 2.5);
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

varying flat vec4 data;

void vertex() {
	data = INSTANCE_CUSTOM;
	vec3 centre = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	// Se adelanta hacia la cámara sin cambiar de tamaño aparente, para no hundirse en el auto.
	float pull = 1.0 - clamp(size * 0.3 / max(length(centre), 0.01), 0.0, 0.5);
	float c = cos(data.y);
	float s = sin(data.y);
	VERTEX = (centre + vec3(mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xy * size, 0.0)) * pull;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

vec4 cell(vec2 uv, float index) {
	vec2 at = vec2(mod(index, columns), floor(index / columns));
	return texture(flipbook, (clamp(uv, 0.005, 0.995) + at) / columns);
}

vec4 animated(vec2 uv) {
	float last = columns * columns - 1.0;
	float frame = clamp(data.x, 0.0, 1.0) * last;
	float first = floor(frame);
	return mix(cell(uv, first), cell(uv, min(first + 1.0, last)), frame - first);
}

float softness(vec2 screen, vec3 view_position, mat4 inverse_projection) {
	float depth = textureLod(depth_texture, screen, 0.0).x;
	vec4 behind = inverse_projection * vec4(screen * 2.0 - 1.0, depth, 1.0);
	float gap = view_position.z - behind.z / behind.w;
	// También se desvanece al acercarse a la cámara.
	return clamp(gap / max(data.z, 0.01), 0.0, 1.0)
			* clamp((-view_position.z - near_fade.x) / near_fade.y, 0.0, 1.0);
}
