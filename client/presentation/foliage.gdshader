shader_type spatial;
// Tarjetas de hojas de los escenarios temáticos. Se ven de ambos lados con la normal del
// volumen de la copa (la trae la malla) y dejan pasar algo de luz por detrás.
render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx;

uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float gain = 2.0;

void fragment() {
	vec4 texel = texture(leaves, UV);
	// Los mipmaps pierden cobertura: se compensa para que la copa no se vacíe a lo lejos.
	float level = max(0.0, textureQueryLod(leaves, UV).x);
	ALPHA = texel.a * (1.0 + level * 0.3);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = texel.rgb * gain * pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 0.75;
	SPECULAR = 0.2;
	BACKLIGHT = ALBEDO * 0.7;
	// Godot invierte la normal en las caras traseras; aquí vale la misma de los dos lados.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
