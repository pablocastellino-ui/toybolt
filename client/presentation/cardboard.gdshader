shader_type spatial;
// Cartón: fibras, pliegues, cinta y una impresión simple sin marcas. UV en u desde el
// centro (x a lo largo, y a lo ancho). COLOR.r en 0 es el canto, que muestra el corrugado.
render_mode cull_disabled;

uniform vec3 kraft : source_color = vec3(0.78, 0.59, 0.36);
uniform vec3 ink : source_color = vec3(0.2, 0.11, 0.06);
uniform vec3 tape : source_color = vec3(0.66, 0.47, 0.2);
uniform vec2 half_size = vec2(4.0, 2.5);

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

// Flecha hacia arriba ("este lado arriba"), centrada en 0 y de 1 x 1,4.
float arrow(vec2 p) {
	float head = step(abs(p.y), (0.7 - p.x) * 0.9) * step(0.0, p.x) * step(p.x, 0.7);
	float stem = step(abs(p.y), 0.18) * step(-0.6, p.x) * step(p.x, 0.0);
	return max(head, stem);
}

void fragment() {
	float fiber = noise(UV * vec2(2.0, 14.0)) * 0.6 + noise(UV * 7.0) * 0.4;
	vec3 color = kraft * (0.82 + 0.36 * fiber) * (0.92 + 0.16 * noise(UV * 0.7));
	float rough = 0.92;
	if (COLOR.r < 0.5) {
		// Canto: dos caras finas y la onda entre ellas.
		float wave = step(abs(UV.y - 0.5 - 0.3 * sin(UV.x * 17.0)), 0.17);
		float liner = step(0.82, abs(UV.y - 0.5) * 2.0);
		color = mix(kraft * 0.28, kraft * 1.1, max(wave, liner));
	} else {
		// Pliegues marcados: una sombra y a su lado el filo claro.
		for (float side = -1.0; side <= 1.0; side += 2.0) {
			float fold = UV.x - side * half_size.x * 0.42;
			color *= 1.0 - 0.3 * smoothstep(0.09, 0.0, abs(fold));
			color *= 1.0 + 0.2 * smoothstep(0.1, 0.0, abs(fold - 0.14));
		}
		// Borde gastado.
		vec2 rim = half_size - abs(UV);
		color = mix(color, color * 1.25, smoothstep(0.22, 0.02, min(rim.x, rim.y)));
		// Dos flechas y unas rayas impresas.
		vec2 spot = vec2(UV.x + half_size.x * 0.68, UV.y - half_size.y * 0.45);
		float printed = max(arrow(spot), arrow(spot + vec2(0.0, 1.3)));
		vec2 label = vec2(UV.x - half_size.x * 0.62, UV.y + half_size.y * 0.45);
		if (abs(label.x) < 0.9 && abs(label.y) < 0.65) {
			printed = max(printed, step(0.5, fract(label.y * 3.4)) * step(abs(label.x), 0.75));
		}
		color = mix(color, ink, printed * 0.85);
		// Cinta a lo largo, con los bordes cortados a mano.
		float strip = step(abs(UV.y), 0.55 + 0.05 * noise(UV * 6.0))
				* step(abs(UV.x), half_size.x - 0.15);
		color = mix(color, tape * (0.95 + 0.1 * noise(UV * vec2(0.5, 3.0))), strip * 0.8);
		rough = mix(rough, 0.22, strip);
	}
	ALBEDO = color;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
}
