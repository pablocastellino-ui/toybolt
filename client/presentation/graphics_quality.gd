extends RefCounted
## Niveles de calidad gráfica (RF-83; especificación técnica 9). Ninguno oculta rivales,
## cápsulas ni peligros. Falta la pantalla de opciones: por ahora se usa Alta.

enum Level { LOW, MEDIUM, HIGH }

const SHADOW_SIZE: Dictionary[Level, int] = {
	Level.LOW: 1024, Level.MEDIUM: 2048, Level.HIGH: 4096,
}
const MSAA: Dictionary[Level, Viewport.MSAA] = {
	Level.LOW: Viewport.MSAA_DISABLED, Level.MEDIUM: Viewport.MSAA_2X, Level.HIGH: Viewport.MSAA_4X,
}

## Último nivel aplicado; los efectos ajustan su cantidad con él.
static var current: Level = Level.HIGH


## El ambiente de la pista debe estar ya en el árbol.
static func apply(viewport: Viewport, level: Level) -> void:
	current = level
	RenderingServer.directional_shadow_atlas_set_size(SHADOW_SIZE[level], true)
	viewport.msaa_3d = MSAA[level]
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if level == Level.LOW \
			else Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.scaling_3d_scale = 0.75 if level == Level.LOW else 1.0
	var environment: Environment = viewport.find_world_3d().environment
	if environment == null:
		return
	# Oclusión de contacto: apoya los autos y las migas en el suelo.
	environment.ssao_enabled = level != Level.LOW
	environment.ssao_radius = 0.8
	environment.ssao_intensity = 2.0
	environment.ssao_light_affect = 0.25
	environment.ssr_enabled = level == Level.HIGH
	environment.ssr_max_steps = 48
