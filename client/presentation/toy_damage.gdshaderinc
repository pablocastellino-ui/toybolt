// Daño por etapas (RF-82), común a la carrocería y al vidrio. Todo se calcula en el espacio del
// modelo y depende solo de la posición: las caras con vértices repetidos no se separan.

uniform float damage : hint_range(0.0, 1.0) = 0.0;
// Golpes: centro y radio; dirección hacia adentro y daño a partir del cual aparecen.
uniform vec4 dent_center[8];
uniform vec4 dent_dir[8];
uniform int dent_count = 0;
uniform float seed = 0.0;
uniform sampler3D noise_volume : filter_linear, repeat_enable;

const float DENT_DEPTH = 0.11;

varying vec3 local_position;
varying vec3 local_normal;

float hash13(vec3 cell) {
	vec3 p = fract(cell * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

// Ruido suave leído de un volumen de valores al azar: una sola lectura por muestra.
float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return textureLod(noise_volume, (i + f + 0.5) / float(textureSize(noise_volume, 0).x), 0.0).r;
}

// El mismo ruido con su pendiente.
vec4 value_noise_slope(vec3 p) {
	const float STEP = 0.08;
	float here = value_noise(p);
	return vec4(here, (vec3(value_noise(p + vec3(STEP, 0, 0)), value_noise(p + vec3(0, STEP, 0)),
			value_noise(p + vec3(0, 0, STEP))) - here) / STEP);
}

float dent_amount(int i) {
	return smoothstep(dent_dir[i].w, dent_dir[i].w + 0.18, damage);
}

// Hundimiento de un golpe: un cuenco con pliegues de chapa.
float dent_depth(vec3 p, int i) {
	vec3 q = p - dent_center[i].xyz;
	float t = dot(q, q) / (dent_center[i].w * dent_center[i].w);
	if (t >= 1.0) {
		return 0.0;
	}
	// Los pliegues en arista son los que distinguen la chapa de una superficie blanda.
	float fold = 1.0 - abs(value_noise(p * 6.5 + seed) - 0.5) * 2.0;
	// El borde del golpe no es un círculo.
	float r = sqrt(t) * (0.75 + 0.5 * value_noise(p * 4.0 - seed));
	float bowl = max(1.0 - r, 0.0) * (1.0 - t);
	return bowl * sqrt(bowl) * (1.7 - 1.0 * fold * fold);
}

vec3 dent_offset(vec3 p) {
	vec3 offset = vec3(0.0);
	for (int i = 0; i < dent_count; i++) {
		float amount = dent_amount(i);
		if (amount > 0.0) {
			offset += dent_dir[i].xyz * dent_depth(p, i) * amount * DENT_DEPTH;
		}
	}
	return offset;
}

// Cambio de la normal que acompaña al hundimiento: la pendiente de `dent_depth`.
vec3 dent_normal(vec3 p, vec3 n) {
	vec3 change = vec3(0.0);
	for (int i = 0; i < dent_count; i++) {
		float amount = dent_amount(i);
		vec3 q = p - dent_center[i].xyz;
		float scale = 1.0 / (dent_center[i].w * dent_center[i].w);
		float t = dot(q, q) * scale;
		if (amount <= 0.0 || t >= 1.0) {
			continue;
		}
		vec4 rim = value_noise_slope(p * 4.0 - seed);
		float root = sqrt(max(t, 0.0001));
		float r = root * (0.75 + 0.5 * rim.x);
		if (r >= 1.0) {
			continue;
		}
		vec4 crease = value_noise_slope(p * 6.5 + seed);
		float fold = 1.0 - abs(crease.x - 0.5) * 2.0;
		float bowl = (1.0 - r) * (1.0 - t);
		vec3 dt = 2.0 * q * scale;
		vec3 dr = dt / (2.0 * root) * (0.75 + 0.5 * rim.x) + root * 0.5 * rim.yzw * 4.0;
		vec3 dbowl = -dr * (1.0 - t) - dt * (1.0 - r);
		vec3 dfold = -2.0 * sign(crease.x - 0.5) * crease.yzw * 6.5;
		vec3 slope = 1.5 * sqrt(bowl) * dbowl * (1.7 - fold * fold)
				- bowl * sqrt(bowl) * 2.0 * fold * dfold;
		slope *= amount * DENT_DEPTH;
		change -= (slope - n * dot(n, slope)) * dot(dent_dir[i].xyz, n);
	}
	return change;
}
