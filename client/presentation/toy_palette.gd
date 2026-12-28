extends RefCounted
## Colores y materiales de juguete (docs/direccion-visual.md, secciones 2, 5 y 6).

enum Paint {
	RED, BLUE, YELLOW, GREEN, ORANGE, PURPLE, TURQUOISE, WHITE,
	PINK, LIME, SKY, BROWN, BLACK, GRAY, CORAL, OLIVE,
}

const COLORS: Dictionary[Paint, Color] = {
	Paint.RED: Color("#AD0D13"),
	Paint.BLUE: Color("#2048BD"),
	Paint.YELLOW: Color("#FFD714"),
	Paint.GREEN: Color("#25945C"),
	Paint.ORANGE: Color("#FD9926"),
	Paint.PURPLE: Color("#522471"),
	Paint.TURQUOISE: Color("#30C0C7"),
	Paint.WHITE: Color("#F5F3ED"),
	Paint.PINK: Color("#E0559B"),
	Paint.LIME: Color("#A4D62B"),
	Paint.SKY: Color("#8CC4F0"),
	Paint.BROWN: Color("#6B3F22"),
	Paint.BLACK: Color("#1D1E21"),
	Paint.GRAY: Color("#8A9097"),
	Paint.CORAL: Color("#F2836B"),
	Paint.OLIVE: Color("#5F6B2A"),
}
## Pinturas sobre metal; las demás son de plástico brillante.
const METAL_PAINTS: Array[Paint] = [Paint.RED, Paint.BLUE, Paint.PURPLE, Paint.WHITE,
		Paint.BLACK, Paint.GRAY]

const RUBBER: Color = Color("#1C1C1E")
const CHROME: Color = Color("#C9CCD1")
const GREY_PLASTIC: Color = Color("#6E747C")
const INK: Color = Color("#1B2430")
const CREAM: Color = Color("#F6EFE0")


static func paint(value: Paint) -> StandardMaterial3D:
	if value in METAL_PAINTS:
		return _material(COLORS[value], 0.0, 0.35, 0.8)
	return plastic(COLORS[value])


static func plastic(color: Color) -> StandardMaterial3D:
	return _material(color, 0.0, 0.3, 0.3)


static func chrome() -> StandardMaterial3D:
	return _material(CHROME, 1.0, 0.12, 0.0)


static func rubber() -> StandardMaterial3D:
	return _material(RUBBER, 0.0, 0.85, 0.0)


static func _material(color: Color, metallic: float, roughness: float,
		clearcoat: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	material.clearcoat_enabled = clearcoat > 0.0
	material.clearcoat = clearcoat
	return material
