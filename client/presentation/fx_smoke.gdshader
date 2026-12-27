shader_type spatial;
// Humo, polvo y niebla: volumen animado, iluminado por la escena. El color de cada bocanada es
// el del material que lo forma.
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, specular_disabled;

#include "res://presentation/fx_billboard.gdshaderinc"
#include "res://presentation/fx_light.gdshaderinc"

void fragment() {
	vec4 texel = animated(UV);
	sides = texel.rgb;
	ALBEDO = COLOR.rgb;
	ALPHA = texel.a * COLOR.a * softness(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX);
}
