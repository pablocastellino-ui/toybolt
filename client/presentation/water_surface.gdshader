shader_type spatial;
// Agua de piletas y bandejas: todo por posición en planta, sin UV. El cielo se refleja por
// las sondas y el propio material (Fresnel), sin un segundo pase de reflejo planar.
render_mode cull_disabled;

uniform vec3 deep : source_color = vec3(0.10, 0.42, 0.56);
uniform vec3 shallow : source_color = vec3(0.30, 0.66, 0.75);
uniform vec3 sky : source_color = vec3(0.72, 0.76, 0.80);

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 hash(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// Bordes de celdas que se mueven: la red de luz del fondo.
float caustics(vec2 p, float time) {
	vec2 cell = floor(p);
	vec2 inside = fract(p);
	float first = 8.0;
	float second = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 offset = vec2(float(x), float(y));
			vec2 point = 0.5 + 0.4 * sin(time + 6.2831 * hash(cell + offset));
			float away = length(offset + point - inside);
			if (away < first) {
				second = first;
				first = away;
			} else if (away < second) {
				second = away;
			}
		}
	}
	return pow(1.0 - clamp(second - first, 0.0, 1.0), 3.0);
}

void fragment() {
	vec2 p = world.xz;
	// Ondas chicas: tres senos cruzados; la pendiente es su derivada.
	vec2 slope = vec2(0.0);
	vec2 directions[3] = {vec2(0.93, 0.37), vec2(-0.45, 0.89), vec2(0.21, -0.98)};
	for (int i = 0; i < 3; i++) {
		float k = 0.45 + float(i) * 0.31;
		slope += directions[i] * cos(dot(p, directions[i]) * k + TIME * (1.1 + float(i) * 0.4))
				* 0.035;
	}
	vec3 normal = normalize(vec3(-slope.x, 1.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
	// Dos redes multiplicadas: la luz queda en manchas sueltas y no dibuja celdas cerradas.
	vec2 bent = p + vec2(sin(p.y * 0.21 + TIME * 0.5), cos(p.x * 0.17 - TIME * 0.4)) * 1.6;
	float light = caustics(bent * 0.085 + slope * 3.0, TIME * 0.6)
			* caustics(bent * 0.13 + vec2(3.7, 1.3) - slope * 2.0, TIME * 0.8);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 body = mix(shallow, deep, facing * 0.7);
	float fresnel = pow(1.0 - facing, 4.0);
	// Con el agua vista al ras, el reflejo tapa el fondo y su luz.
	ALBEDO = mix(body * 0.8, vec3(0.62, 0.88, 0.90), clamp(light * 0.5, 0.0, 0.32))
			* (1.0 - fresnel * 0.6);
	EMISSION = sky * fresnel * 0.3;
	ROUGHNESS = 0.07;
	SPECULAR = 0.5;
}
