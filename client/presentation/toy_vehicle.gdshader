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
// Hollín del motor: centro y alcance.
uniform vec4 soot_spot = vec4(0.0, 0.0, -1.4, 0.9);
// Luz de borde que separa la silueta del fondo.
uniform float rim_amount : hint_range(0.0, 1.0) = 0.25;
uniform float rim_tint : hint_range(0.0, 1.0) = 0.6;
// Micrograno de la pintura y motas de suciedad.
uniform float grain_strength : hint_range(0.0, 1.0) = 0.15;
uniform float grime_strength : hint_range(0.0, 1.0) = 0.2;

#include "toy_damage.gdshaderinc"

float hash(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	local_position = VERTEX;
	local_normal = NORMAL;
	if (damage > 0.0) {
		VERTEX += dent_offset(VERTEX);
	}
}

// Rayones finos y cortos hasta el metal, casi rectos y a lo largo del golpe.
float scratches(vec3 q, vec3 inward, float radius, float index, float pixel) {
	vec3 along = normalize(cross(inward, vec3(0.05, 1.0, 0.02)));
	vec3 across = cross(along, inward);
	float u = dot(q, along);
	float v = dot(q, across);
	float result = 0.0;
	for (int k = 0; k < 7; k++) {
		vec3 key = vec3(float(k), index, seed);
		float tilt = (hash13(key) - 0.5) * 0.45;
		float from = (hash13(key + 1.7) - 0.5) * radius * 1.3;
		float middle = (hash13(key + 3.1) - 0.5) * radius * 0.9;
		float reach = radius * (0.18 + 0.55 * hash13(key + 5.9));
		float along_part = 1.0 - abs(u - middle) / reach;
		if (along_part <= 0.0) {
			continue;
		}
		float gap = abs(v - from - (u - middle) * tilt);
		float width = 0.0045 * sqrt(along_part) * (0.4 + hash13(key + 8.3));
		float line = 1.0 - smoothstep(width - pixel * 0.6, width + pixel * 0.6, gap);
		// Se corta en tramos, como una raya real sobre la laca.
		if (line > 0.0) {
			line *= smoothstep(0.15, 0.32, value_noise(vec3(u * 35.0, v * 35.0, float(k))));
			result = max(result, line);
		}
	}
	// De lejos son más finos que un píxel: se apagan en vez de titilar.
	return result * (1.0 - smoothstep(0.008, 0.02, pixel));
}

// Uso: solo aclara u oscurece, sin cambiar el color que identifica al vehículo. Las motas
// cubren menos del 10 % y todo se apaga de lejos para no titilar.
void apply_wear(vec3 p, inout vec3 albedo, inout float roughness, inout float coat) {
	float pixel = length(fwidth(p));
	float fine = 1.0 - smoothstep(0.006, 0.016, pixel);
	if (grain_strength > 0.0 && fine > 0.0) {
		float grain = (value_noise(p * 55.0) - 0.5) * fine * grain_strength;
		roughness = clamp(roughness + grain * 0.5, 0.04, 1.0);
		albedo *= 1.0 + grain * 0.12;
	}
	float near = 1.0 - smoothstep(0.04, 0.12, pixel);
	if (grime_strength > 0.0 && near > 0.0) {
		float grime = smoothstep(0.76, 0.9, value_noise(p * 3.3 + 17.0)) * near * grime_strength;
		albedo *= 1.0 - grime * 0.6;
		roughness = mix(roughness, 0.8, grime);
		coat *= 1.0 - grime;
	}
}

// Pintura saltada, imprimación, rayones y hollín sobre el material intacto.
void apply_damage(float painted_mask, inout vec3 albedo, inout float roughness,
		inout float metallic, inout float coat) {
	vec3 p = local_position;
	float pixel = length(fwidth(p));
	float bare = 0.0;
	float primer = 0.0;
	float scuff = 0.0;
	// El ruido no depende del golpe: se calcula una vez, y solo si alguno alcanza el píxel.
	float ragged = 0.0;
	float grain = 0.0;
	bool sampled = false;
	for (int i = 0; i < dent_count; i++) {
		float amount = dent_amount(i);
		vec3 q = p - dent_center[i].xyz;
		float radius = dent_center[i].w;
		float t = length(q) / radius;
		if (amount <= 0.0 || t >= 1.2) {
			continue;
		}
		if (!sampled) {
			ragged = (value_noise(p * 9.0 + seed) - 0.5) * 0.8
					+ (value_noise(p * 27.0) - 0.5) * 0.4 + (value_noise(p * 71.0) - 0.5) * 0.18;
			grain = value_noise(p * 30.0 + seed * 3.0);
			sampled = true;
		}
		// El golpe arrastra: el salto es alargado, con unas pocas esquirlas alrededor.
		vec3 across = normalize(cross(cross(dent_dir[i].xyz, vec3(0.05, 1.0, 0.02)),
				dent_dir[i].xyz));
		float dragged = length(q + across * dot(q, across) * 1.2) / radius;
		// El primero es el trasero, que tiene que leerse desde la cámara de carrera.
		float spread = i == 0 ? 1.2 : 1.95;
		float core = (1.0 - dragged * spread + ragged) * amount;
		float fleck = grain * (1.0 - smoothstep(0.3, 0.8, dragged));
		core = max(core, (fleck - 0.45) * 1.7 * amount);
		float edge = max(pixel * 3.0, 0.02);
		bare = max(bare, smoothstep(0.46, 0.46 + edge, core));
		float rim = i == 0 ? 0.08 : 0.32;
		primer = max(primer, smoothstep(rim, rim + edge, core));
		if (t < 0.95) {
			bare = max(bare, scratches(q, dent_dir[i].xyz, radius, float(i), pixel) * amount);
		}
		scuff = max(scuff, (1.0 - smoothstep(0.2, 1.1, t + ragged * 0.6)) * amount);
	}
	primer *= painted_mask;
	bare *= painted_mask;
	// Roce y suciedad alrededor del golpe: apaga el brillo sin cambiar el color.
	albedo *= 1.0 - 0.22 * scuff;
	roughness = mix(roughness, 0.6, scuff * 0.7);
	coat *= 1.0 - 0.7 * scuff;
	albedo = mix(albedo, vec3(0.16, 0.15, 0.13), primer);
	roughness = mix(roughness, 0.75, primer);
	metallic *= 1.0 - primer;
	albedo = mix(albedo, vec3(0.6, 0.62, 0.65), bare);
	roughness = mix(roughness, 0.38 + 0.25 * value_noise(p * 60.0), bare);
	metallic = mix(metallic, 0.9, bare);
	coat *= 1.0 - max(primer, bare);

	float burnt = smoothstep(0.6, 0.85, damage);
	// Se estira hacia atrás, como lo arrastra el flujo de aire.
	vec3 from = p - soot_spot.xyz;
	from.z *= from.z > 0.0 ? 0.7 : 1.6;
	float reach = length(from) / soot_spot.w;
	// Más allá de 1.65 el ruido no alcanza a pintar: se ahorran las lecturas.
	if (burnt > 0.0 && reach < 1.65) {
		// Varias octavas, giradas para que no se note la grilla del ruido.
		vec3 turned = mat3(vec3(0.80, 0.36, -0.48), vec3(-0.60, 0.48, -0.64),
				vec3(0.0, 0.80, 0.60)) * p;
		float cloud = value_noise(turned * 11.0 + seed) * 0.5 + value_noise(turned * 27.0) * 0.3
				+ value_noise(turned * 63.0) * 0.2 - 0.5;
		float streak = value_noise(vec3(p.x * 23.0 + cloud * 2.0, p.y * 23.0, p.z * 4.0 + seed)) - 0.5;
		// Degradado ancho: el ruido solo lo desfleca, sin recortar manchas.
		float soot = 1.0 - smoothstep(-0.1, 1.35, reach + cloud * 0.35 + streak * 0.22
				* smoothstep(0.1, 0.8, reach));
		soot = clamp(soot * 1.3, 0.0, 1.0) * burnt;
		albedo = mix(albedo, vec3(0.008, 0.007, 0.006), soot * 0.96);
		roughness = mix(roughness, 0.95, soot);
		metallic *= 1.0 - soot;
		coat *= 1.0 - min(soot * 1.6, 1.0);
	}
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
	AO_LIGHT_AFFECT = 0.2;
	RIM = rim_amount;
	RIM_TINT = rim_tint;
	{
		vec3 albedo = ALBEDO;
		float roughness = ROUGHNESS;
		float coat = CLEARCOAT;
		apply_wear(local_position, albedo, roughness, coat);
		ALBEDO = albedo;
		ROUGHNESS = roughness;
		CLEARCOAT = coat;
	}
	if (damage > 0.0) {
		vec3 albedo = ALBEDO;
		float roughness = ROUGHNESS;
		float metallic = METALLIC;
		float coat = CLEARCOAT;
		apply_damage(mask.r, albedo, roughness, metallic, coat);
		ALBEDO = albedo;
		ROUGHNESS = roughness;
		METALLIC = metallic;
		CLEARCOAT = coat;
		vec3 change = MODEL_NORMAL_MATRIX * dent_normal(local_position, normalize(local_normal));
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(change, 0.0)).xyz);
	}
}
