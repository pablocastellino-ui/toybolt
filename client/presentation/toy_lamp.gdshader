shader_type spatial;
// Faros, luces traseras y balizas: plástico translúcido encendido. Usa las texturas de la
// carrocería y se abolla igual que ella; la dispersión bajo la superficie va solo aquí.

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
// Más energía quema el rojo y el ámbar hacia el blanco con ACES.
uniform float lamp_energy : hint_range(0.0, 8.0) = 1.3;
uniform float scattering : hint_range(0.0, 1.0) = 0.35;
uniform float clearcoat : hint_range(0.0, 1.0) = 1.0;

#include "toy_damage.gdshaderinc"

void vertex() {
	local_position = VERTEX;
	local_normal = NORMAL;
	if (damage > 0.0) {
		VERTEX += dent_offset(VERTEX);
	}
}

void fragment() {
	vec3 orm = texture(orm_map, UV).rgb;
	ALBEDO = texture(albedo_map, UV).rgb;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.2;
	ROUGHNESS = clamp(orm.g, 0.04, 1.0);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	SSS_STRENGTH = scattering;
	CLEARCOAT = clearcoat;
	CLEARCOAT_ROUGHNESS = 0.08;
	// Con mucho daño se rompen y se apagan.
	float alive = 1.0 - smoothstep(0.55, 0.85, damage);
	EMISSION = ALBEDO * lamp_energy * alive;
	if (damage > 0.0) {
		ROUGHNESS = mix(ROUGHNESS, 0.6, damage * 0.6);
		CLEARCOAT *= alive;
		vec3 change = MODEL_NORMAL_MATRIX * dent_normal(local_position, normalize(local_normal));
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(change, 0.0)).xyz);
	}
}
