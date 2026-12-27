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

void fragment() {
	vec3 mask = texture(mask_map, UV).rgb;
	vec3 orm = texture(orm_map, UV).rgb;
	vec3 base = texture(albedo_map, UV).rgb;
	vec3 coated = mix(paint_color.rgb, stripe_color.rgb, mask.g);
	ALBEDO = mix(base, coated, mask.r);
	AO = orm.r;
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	CLEARCOAT = mask.b * clearcoat;
	CLEARCOAT_ROUGHNESS = 0.08;
}
