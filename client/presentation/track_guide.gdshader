shader_type spatial;
// Guía virtual de la pista: una proyección transparente sobre el suelo real. COLOR trae el
// color y la opacidad; UV, el costado y la distancia en unidades; UV2.x marca el relleno,
// por donde corren franjas en el sentido de la carrera.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float spacing = 24.0;
uniform float speed = 0.7;
uniform float pulse_opacity = 0.24;
uniform float contrast = 1.0;

void fragment() {
	float along = (UV.y + 14.0 - abs(UV.x) * 0.7) / spacing;
	float phase = fract(along - TIME * speed);
	float soft = clamp(fwidth(along), 0.02, 0.5);
	float band = smoothstep(0.82 - soft, 0.82 + soft, phase)
			* (1.0 - smoothstep(1.0 - soft, 1.0, phase));
	// De lejos las franjas no se distinguen: se apagan antes de titilar.
	band *= 1.0 - smoothstep(0.2, 0.5, soft);
	ALBEDO = COLOR.rgb;
	ALPHA = clamp((COLOR.a + band * pulse_opacity * UV2.x) * contrast, 0.0, 1.0);
}
