// Luz sobre una nube plana: la textura dice cuánto llega desde cada lado (derecha, arriba e
// izquierda) y la luz de la escena, con su sombra, elige la mezcla.

varying vec3 sides;

void light() {
	float c = cos(data.y);
	float s = sin(data.y);
	vec2 local = mat2(vec2(c, -s), vec2(s, c)) * LIGHT.xy;
	float mean = dot(sides, vec3(1.0 / 3.0));
	float lit = max(local.x, 0.0) * sides.r + max(-local.x, 0.0) * sides.b
			+ max(local.y, 0.0) * sides.g + max(-local.y, 0.0) * mean * 0.4
			+ abs(LIGHT.z) * mean * (LIGHT.z > 0.0 ? 1.0 : 0.6);
	DIFFUSE_LIGHT += ATTENUATION * LIGHT_COLOR * lit / PI;
}
