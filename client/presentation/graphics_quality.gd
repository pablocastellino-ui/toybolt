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
	var environment: Environment = viewport.find_world_3d().environment
	if environment == null:
		return
	# Oclusión de contacto: apoya los autos y las migas en el suelo.
	environment.ssao_enabled = level != Level.LOW
	environment.ssao_radius = 0.8
	environment.ssao_intensity = 2.0
	environment.ssao_light_affect = 0.25
	environment.ssr_enabled = screen_reflections
	environment.ssr_max_steps = 48
