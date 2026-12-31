shader_type spatial;
// Motas del aire (o briznas al aire libre) alrededor de la cámara. Están quietas en el mundo y
// se repiten en una caja que la sigue; al pasar rápido se estiran según su velocidad.
// INSTANCE_CUSTOM: posición en la caja (0 a 1) y fase.
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, skip_vertex_transform;

uniform vec3 box = vec3(30.0, 12.0, 30.0);
uniform vec3 camera_velocity = vec3(0.0);
uniform vec2 size = vec2(0.03, 0.03);
uniform vec3 tint : source_color = vec3(0.85, 0.8, 0.7);
uniform float amount = 0.0;
// Segundos de recorrido que se ven estirados.
uniform float exposure = 0.012;

varying float alpha;
varying vec2 corner;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	vec3 drift = vec3(sin(TIME * 0.7 + seed.w * 6.28), cos(TIME * 0.5 + seed.w * 11.0),
			sin(TIME * 0.6 + seed.w * 17.0)) * 0.4;
	vec3 local = (fract(seed.xyz - (CAMERA_POSITION_WORLD - drift) / box) - 0.5) * box;
	vec3 centre = CAMERA_POSITION_WORLD + local;
	float speed = length(camera_velocity);
	vec3 along = speed > 0.1 ? camera_velocity / speed : vec3(0.0, 1.0, 0.0);
	// Las briznas giran sobre sí mismas.
	along = normalize(along + drift * step(0.05, size.x));
	float stretch = size.y + min(speed * exposure, 1.8);
	vec3 to_camera = normalize(CAMERA_POSITION_WORLD - centre);
	vec3 side = normalize(cross(along, to_camera) + vec3(0.0001, 0.0, 0.0));
	vec3 world = centre + along * VERTEX.y * stretch + side * VERTEX.x * size.x;
	float distance = length(local);
	alpha = amount * smoothstep(2.0, 5.0, distance) * (1.0 - smoothstep(9.0, 15.0, distance));
	corner = VERTEX.xy * 2.0;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	ALBEDO = tint;
	BACKLIGHT = tint * 0.6;
	ALPHA = alpha * max(1.0 - dot(corner, corner), 0.0);
}
