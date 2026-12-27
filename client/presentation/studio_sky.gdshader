shader_type sky;
// Habitación en penumbra sin HDRI: techo, paredes, piso, una ventana y dos softboxes.
// Las fuentes usan energías mayores que 1 para que los reflejos tengan rango alto.

uniform vec3 ceiling_color : source_color = vec3(0.35, 0.33, 0.31);
uniform vec3 wall_color : source_color = vec3(0.30, 0.26, 0.23);
uniform vec3 floor_color : source_color = vec3(0.16, 0.11, 0.08);
uniform float room_energy = 1.0;

// Dirección de cada fuente: azimut y elevación en grados (azimut 0 mira a +Z).
uniform vec2 window_angles = vec2(60.0, 30.0);
uniform vec2 window_size = vec2(0.45, 0.35);
uniform vec3 window_color : source_color = vec3(1.0, 0.85, 0.65);
uniform float window_energy = 4.0;

uniform vec2 box_a_angles = vec2(-70.0, 40.0);
uniform vec2 box_a_size = vec2(0.5, 0.2);
uniform vec3 box_a_color : source_color = vec3(1.0);
uniform float box_a_energy = 2.0;

uniform vec2 box_b_angles = vec2(180.0, 55.0);
uniform vec2 box_b_size = vec2(0.6, 0.15);
uniform vec3 box_b_color : source_color = vec3(1.0);
uniform float box_b_energy = 2.0;

// Coordenadas sobre un plano tangente a la fuente; z < 0 si queda detrás.
vec3 panel_coords(vec3 dir, vec2 angles) {
	float az = radians(angles.x);
	float el = radians(angles.y);
	vec3 normal = vec3(sin(az) * cos(el), sin(el), cos(az) * cos(el));
	vec3 right = vec3(cos(az), 0.0, -sin(az));
	vec3 up = cross(normal, right);
	float facing = dot(dir, normal);
	if (facing <= 0.0) {
		return vec3(0.0, 0.0, -1.0);
	}
	return vec3(dot(dir, right) / facing, dot(dir, up) / facing, 1.0);
}

// Rectángulo de borde suave.
float panel(vec3 coords, vec2 half_size, float softness) {
	if (coords.z < 0.0) {
		return 0.0;
	}
	vec2 edge = smoothstep(half_size + softness, half_size - softness, abs(coords.xy));
	return edge.x * edge.y;
}

void sky() {
	vec3 dir = EYEDIR;
	vec3 room = mix(wall_color, ceiling_color, smoothstep(0.35, 0.75, dir.y));
	room = mix(room, floor_color, smoothstep(0.05, -0.25, dir.y));
	// Variación lenta para que las paredes no se vean como un degradado liso.
	float az = atan(dir.x, dir.z);
	room *= 1.0 + 0.18 * sin(az * 3.0 + 1.0) + 0.10 * sin(az * 7.0);
	vec3 color = room * room_energy;

	vec3 win = panel_coords(dir, window_angles);
	float glass = panel(win, window_size, 0.015);
	// Parteluces: una cruz central y dos montantes.
	vec2 cell = win.xy / window_size;
	float bars = smoothstep(0.02, 0.05, abs(cell.x))
			* smoothstep(0.02, 0.05, abs(abs(cell.x) - 0.5))
			* smoothstep(0.03, 0.07, abs(cell.y));
	vec3 pane = window_color * window_energy * mix(0.75, 1.1, clamp(cell.y * 0.5 + 0.5, 0.0, 1.0));
	color = mix(color, mix(color * 0.5, pane, bars), glass);

	color = mix(color, box_a_color * box_a_energy,
			panel(panel_coords(dir, box_a_angles), box_a_size, 0.08));
	color = mix(color, box_b_color * box_b_energy,
			panel(panel_coords(dir, box_b_angles), box_b_size, 0.08));
	COLOR = color;
}
