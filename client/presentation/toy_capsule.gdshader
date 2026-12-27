shader_type spatial;
// Alfa premultiplicado, como el vidrio: el brillo se suma entero sobre la mitad transparente.
render_mode blend_premul_alpha, cull_back, shadows_disabled;
// Mitad transparente de la cápsula. El color del vértice es el tinte; el canto se oscurece para
// recortar la silueta sobre paredes claras, y el blanco marca la línea de molde.

uniform float opacity : hint_range(0.0, 1.0) = 0.2;

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float line = step(0.9, COLOR.r);
	float cover = clamp(opacity + edge * 0.75 + line * 0.4, 0.0, 1.0);
	ALBEDO = mix(COLOR.rgb, COLOR.rgb * 0.12, edge * (1.0 - line)) * cover;
	ALPHA = cover;
	PREMUL_ALPHA_FACTOR = 1.0;
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
}
