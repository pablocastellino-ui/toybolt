shader_type spatial;
// Agua con reflejo plano (planar_reflection.gd): de frente se ve el fondo y de canto refleja.
render_mode blend_mix, cull_disabled, depth_draw_never;

// Vista de la cámara espejo: lineal, ya iluminada y sin mipmaps.
uniform sampler2D reflection_tex : filter_linear, repeat_disable, hint_default_black;
uniform float roughness_amount : hint_range(0.0, 1.0) = 0.12;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float distortion_strength : hint_range(0.0, 0.2) = 0.025;
uniform float fresnel_power : hint_range(1.0, 10.0) = 5.0;
uniform float reflection_intensity : hint_range(0.0, 2.0) = 1.0;
uniform vec4 water_color : source_color = vec4(0.1, 0.36, 0.48, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.45;
// Repeticiones del mapa de ondas por unidad del mundo.
uniform float wave_scale = 0.09;
uniform float wave_strength : hint_range(0.0, 1.0) = 0.25;
uniform float water_time = 0.0;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 sample_reflection(vec2 uv) {
	return textureLod(reflection_tex, clamp(uv, vec2(0.001), vec2(0.999)), 0.0).rgb;
}

void fragment() {
	// Dos capas de ondas que se cruzan.
	vec2 base = world_position.xz * wave_scale;
	vec2 first = texture(normal_map, base + vec2(0.031, 0.017) * water_time).rg * 2.0 - 1.0;
	vec2 second = texture(normal_map,
			base.yx * 1.7 - vec2(0.022, 0.039) * water_time).rg * 2.0 - 1.0;
	vec2 slope = (first + second) * 0.5;
	vec3 world_normal = normalize(vec3(slope.x * wave_strength, 1.0, slope.y * wave_strength));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);

	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - facing, fresnel_power);
	float mirrored = clamp(fresnel * reflection_intensity, 0.0, 1.0);
	float alpha = max(mirrored + (1.0 - mirrored) * opacity, 0.001);

	// La cámara espejo ve la imagen invertida en vertical.
	vec2 uv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + slope * distortion_strength;
	float blur = roughness_amount * 0.012;
	vec3 reflected = sample_reflection(uv) * 0.4
			+ (sample_reflection(uv + vec2(blur, blur)) + sample_reflection(uv + vec2(-blur, blur))
			+ sample_reflection(uv + vec2(blur, -blur))
			+ sample_reflection(uv - vec2(blur, blur))) * 0.15;

	ALBEDO = water_color.rgb * (1.0 - mirrored) * opacity / alpha;
	ALPHA = alpha;
	ROUGHNESS = roughness_amount;
	// Con reflejo plano se baja el especular: la sonda y el cielo no lo repiten.
	SPECULAR = mix(0.5, 0.15, clamp(reflection_intensity, 0.0, 1.0));
	// El reflejo ya viene iluminado.
	EMISSION = reflected * mirrored / alpha;
}
