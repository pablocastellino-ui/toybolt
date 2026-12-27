shader_type spatial;
// Camino de regreso: flechas rosas que corren hacia la pista. UV.x va de -1 a 1 a lo ancho y
// UV.y es la distancia que falta para llegar, en unidades. COLOR.a apaga los extremos.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.18, 0.62, 1.0);
uniform vec4 bright : source_color = vec4(1.0, 0.82, 0.93, 1.0);
uniform float spacing = 6.0;
uniform float speed = 1.6;

void fragment() {
	float along = (UV.y + abs(UV.x) * -2.4) / spacing + TIME * speed;
	float phase = fract(along);
	float soft = clamp(fwidth(along), 0.02, 0.4);
	float arrow = smoothstep(0.0, soft, phase) * (1.0 - smoothstep(0.5 - soft, 0.5, phase));
	float side = abs(UV.x);
	float edge = smoothstep(0.86, 0.9, side);
	ALBEDO = mix(tint.rgb, bright.rgb, edge * 0.6);
	ALPHA = COLOR.a * max(mix(0.12, 0.85, arrow * (1.0 - edge)), edge * 0.8);
}
