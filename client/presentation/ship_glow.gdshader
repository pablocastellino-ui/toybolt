shader_type spatial;
render_mode unshaded, cull_back;
// Lo que brilla en una nave: las bocas de las toberas miran hacia atrás y crecen con el empuje;
// las bases de flotación miran hacia abajo y quedan parejas.

uniform vec3 flame_color : source_color = vec3(1.0, 0.56, 0.2);
uniform vec3 hover_color : source_color = vec3(0.62, 0.82, 1.0);
// De 0 (quieta) a 1 (turbo).
uniform float thrust : hint_range(0.0, 1.0) = 0.0;

varying float down;

void vertex() {
	down = smoothstep(0.3, 0.7, -NORMAL.y);
}

void fragment() {
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 flame = mix(flame_color * 0.8, vec3(1.0, 0.86, 0.6), face * face * thrust)
			* (0.75 + 2.6 * thrust);
	ALBEDO = mix(flame, hover_color * 1.5, down);
}
