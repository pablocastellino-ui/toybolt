shader_type spatial;
// Estela de humo negro. Quien la cruza ve decenas de bocanadas a pantalla completa: calcular
// las luces en cada una llegaba a 54 ms de GPU. El volumen sale de la textura, con luz de arriba.
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, unshaded;

#include "res://presentation/fx_billboard.gdshaderinc"

void fragment() {
	vec4 texel = animated(UV);
	ALBEDO = COLOR.rgb * vec3(1.25, 1.0, 0.8) * (0.2 + 1.3 * texel.g + 0.3 * texel.r);
	ALPHA = texel.a * COLOR.a * softness(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX);
}
