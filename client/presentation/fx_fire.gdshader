shader_type spatial;
// Explosión: el canal R es calor y emite luz; G y B son el humo iluminado desde arriba y desde
// los costados. Alfa premultiplicado: el fuego se suma y el humo tapa.
render_mode blend_premul_alpha, depth_draw_never, cull_disabled, skip_vertex_transform,
		specular_disabled;

#include "res://presentation/fx_billboard.gdshaderinc"
#include "res://presentation/fx_light.gdshaderinc"

uniform vec3 soot : source_color = vec3(0.2, 0.18, 0.17);
uniform float glow = 1.0;

// Color de un gas a esa temperatura: rojo oscuro, naranja, amarillo y casi blanco.
vec3 fire(float heat) {
	vec3 color = mix(vec3(0.0), vec3(0.22, 0.012, 0.0), smoothstep(0.02, 0.2, heat));
	color = mix(color, vec3(1.4, 0.19, 0.008), smoothstep(0.2, 0.48, heat));
	color = mix(color, vec3(3.6, 1.25, 0.12), smoothstep(0.48, 0.76, heat));
	return mix(color, vec3(7.0, 5.2, 2.6), smoothstep(0.76, 0.98, heat));
}

void fragment() {
	vec4 texel = animated(UV);
	float soft = softness(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX);
	float cover = texel.a * COLOR.a * soft;
	// COLOR.r es el calor que le queda a la bola de fuego.
	float heat = min(texel.r * COLOR.r * 1.18, 1.0);
	sides = vec3(mix(texel.b, texel.g, 0.3), texel.g, texel.b * 0.8);
	ALBEDO = soot * cover * (1.0 - smoothstep(0.1, 0.5, heat));
	EMISSION = fire(heat) * glow * soft * smoothstep(0.03, 0.5, texel.a) * COLOR.a;
	// El fuego denso tapa lo de atrás: sobre fondos claros no se lava.
	ALPHA = max(cover, smoothstep(0.12, 0.55, heat) * smoothstep(0.05, 0.5, texel.a)
			* COLOR.a * soft * 0.85);
	PREMUL_ALPHA_FACTOR = 1.0;
}
