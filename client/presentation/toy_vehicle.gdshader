shader_type spatial;
// Vehículo de juguete con un solo material: la máscara separa la pintura (rojo), las
// franjas (verde) y el barniz (azul).

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D mask_map : hint_default_black, filter_linear_mipmap_anisotropic;
uniform vec4 paint_color : source_color = vec4(0.68, 0.05, 0.07, 1.0);
uniform vec4 stripe_color : source_color = vec4(0.96, 0.95, 0.93, 1.0);
uniform float clearcoat : hint_range(0.0, 1.0) = 0.8;
// Escamas de metal en la pintura: 0 es esmalte liso.
uniform float flake : hint_range(0.0, 1.0) = 0.0;
uniform float flake_metallic : hint_range(0.0, 1.0) = 0.3;
// Escamas por lado de la textura: a 1:64 el grano se ve grande respecto del auto.
uniform float flake_scale = 1800.0;

float hash(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	vec3 mask = texture(mask_map, UV).rgb;
	vec3 orm = texture(orm_map, UV).rgb;
	vec3 base = texture(albedo_map, UV).rgb;
	vec3 coated = mix(paint_color.rgb, stripe_color.rgb, mask.g);
	// Las escamas se apagan cuando son menores que un píxel, para que no titilen de lejos.
	vec2 grain = UV * flake_scale;
	float visible = 1.0 - smoothstep(0.35, 1.0, max(length(dFdx(grain)), length(dFdy(grain))));
	float painted = mask.r * (1.0 - mask.g) * flake;
	float sparkle = (hash(floor(grain)) - 0.5) * visible;
	coated *= 1.0 + painted * sparkle * 0.18;
	ALBEDO = mix(base, coated, mask.r);
	AO = orm.r;
	ROUGHNESS = clamp(orm.g + painted * sparkle * 0.12, 0.04, 1.0);
	METALLIC = max(orm.b, painted * (flake_metallic + sparkle * 0.16));
	NORMAL_MAP = texture(normal_map, UV).rgb;
	CLEARCOAT = mask.b * clearcoat;
	CLEARCOAT_ROUGHNESS = 0.08;
}
