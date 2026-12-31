extends RefCounted
## Niveles de calidad gráfica (RF-83; especificación técnica 9). Ninguno oculta rivales,
## cápsulas ni peligros. Los ajustes sueltos que elige el jugador están en
## `graphics_settings.gd`.

enum Level { LOW, MEDIUM, HIGH }
enum Antialiasing { FXAA, MSAA_2X, MSAA_4X }

const SHADOW_SIZE: Dictionary[Level, int] = {
	Level.LOW: 1024, Level.MEDIUM: 2048, Level.HIGH: 4096,
}
## Reflejos en pantalla, además de las sondas.
const SCREEN_REFLECTIONS: Dictionary[Level, bool] = {
	Level.LOW: false, Level.MEDIUM: false, Level.HIGH: true,
}
const ANTIALIASING: Dictionary[Level, Antialiasing] = {
	Level.LOW: Antialiasing.FXAA, Level.MEDIUM: Antialiasing.MSAA_2X,
	Level.HIGH: Antialiasing.MSAA_4X,
}
const SCALE_PERCENT: Dictionary[Level, int] = {
	Level.LOW: 75, Level.MEDIUM: 100, Level.HIGH: 100,
}
const MSAA: Dictionary[Antialiasing, Viewport.MSAA] = {
	Antialiasing.FXAA: Viewport.MSAA_DISABLED, Antialiasing.MSAA_2X: Viewport.MSAA_2X,
	Antialiasing.MSAA_4X: Viewport.MSAA_4X,
}

## Niebla volumétrica, solo en el ambiente que calibró `render_pipeline_fixer.gd`.
const VOLUMETRIC_FOG: Dictionary[Level, bool] = {
	Level.LOW: false, Level.MEDIUM: false, Level.HIGH: true,
}
## Resolución del reflejo del agua respecto de la vista; 0 lo apaga.
const PLANAR_SCALE: Dictionary[Level, float] = {
	Level.LOW: 0.0, Level.MEDIUM: 0.5, Level.HIGH: 1.0,
}
const SHADOW_FILTER: Dictionary[Level, RenderingServer.ShadowQuality] = {
	Level.LOW: RenderingServer.SHADOW_QUALITY_SOFT_LOW,
	Level.MEDIUM: RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
	Level.HIGH: RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
}
## Rebote de luz en pantalla: suma a la luz horneada el color de los autos y objetos cercanos.
const SCREEN_INDIRECT: Dictionary[Level, bool] = {
	Level.LOW: false, Level.MEDIUM: false, Level.HIGH: true,
}
## Desenfoque de la cámara macro (diecast_macro_camera.gd).
const MACRO_BLUR: Dictionary[Level, bool] = {
	Level.LOW: false, Level.MEDIUM: true, Level.HIGH: true,
}
## Muestras del desenfoque de movimiento; 0 lo apaga.
const SPEED_BLUR_SAMPLES: Dictionary[Level, int] = {
	Level.LOW: 0, Level.MEDIUM: 5, Level.HIGH: 8,
}
## Aire caliente detrás de las naves.
const HEAT_HAZE: Dictionary[Level, bool] = {
	Level.LOW: false, Level.MEDIUM: false, Level.HIGH: true,
}
const SUBSURFACE: Dictionary[Level, RenderingServer.SubSurfaceScatteringQuality] = {
	Level.LOW: RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_DISABLED,
	Level.MEDIUM: RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_MEDIUM,
	Level.HIGH: RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_HIGH,
}
## Marca el Environment que calibró el fixer.
const CALIBRATED_META: StringName = &"render_calibrated"
## Escenario exterior sin niebla volumétrica en ningún nivel.
const NO_FOG_META: StringName = &"no_volumetric_fog"
## Escenario sin reflejos en pantalla en ningún nivel.
const NO_SSR_META: StringName = &"no_screen_reflections"
## Escenario que admite el rebote de luz en pantalla.
const SSIL_META: StringName = &"screen_indirect"

## Último nivel aplicado; los efectos ajustan su cantidad con él.
static var current: Level = Level.HIGH


## Aplica un nivel completo. El ambiente de la pista debe estar ya en el árbol.
static func apply(viewport: Viewport, level: Level) -> void:
	apply_custom(viewport, level, level, SCREEN_REFLECTIONS[level], ANTIALIASING[level],
			SCALE_PERCENT[level])


## Como `apply`, con los ajustes sueltos; la oclusión de contacto sigue al nivel.
static func apply_custom(viewport: Viewport, level: Level, shadows: Level,
		screen_reflections: bool, antialiasing: Antialiasing, scale_percent: int) -> void:
	current = level
	RenderingServer.directional_shadow_atlas_set_size(SHADOW_SIZE[shadows], true)
	viewport.msaa_3d = MSAA[antialiasing]
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA \
			if antialiasing == Antialiasing.FXAA else Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.scaling_3d_scale = scale_percent / 100.0
	RenderingServer.directional_soft_shadow_filter_set_quality(SHADOW_FILTER[level])
	RenderingServer.sub_surface_scattering_set_quality(SUBSURFACE[level])
	if viewport.is_inside_tree():
		viewport.get_tree().call_group(&"planar_reflection", &"set_quality", PLANAR_SCALE[level])
	var environment: Environment = viewport.find_world_3d().environment
	if environment == null:
		return
	# Oclusión de contacto: apoya los autos y las migas en el suelo.
	environment.ssao_enabled = level != Level.LOW
	environment.ssao_radius = 0.8
	environment.ssao_intensity = 2.0
	environment.ssao_light_affect = 0.25
	environment.ssil_enabled = SCREEN_INDIRECT[level] and environment.has_meta(SSIL_META)
	environment.ssil_radius = 4.0
	environment.ssil_intensity = 0.6
	environment.ssr_enabled = screen_reflections and not environment.has_meta(NO_SSR_META)
	environment.ssr_max_steps = 48
	environment.volumetric_fog_enabled = VOLUMETRIC_FOG[level] \
			and environment.has_meta(CALIBRATED_META) and not environment.has_meta(NO_FOG_META)
