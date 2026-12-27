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
}
