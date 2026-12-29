extends RefCounted
## Recorridos de la Cocina: el original está repartido en kitchen_path.gd, kitchen_road.gd y
## kitchen_track.gd; los otros dos, aquí. El ambiente (mesa, mesada y piso) es el mismo.

const Path: GDScript = preload("res://content/tracks/kitchen/kitchen_path.gd")
const Road: GDScript = preload("res://content/tracks/kitchen/kitchen_road.gd")
const Colors: GDScript = preload("res://content/tracks/kitchen/kitchen_colors.gd")

const CLOTH_JUMP: Dictionary = {"length": 23.5, "height": 2.06, "half": 10.0, "lateral": 0.0,
		"gap": 10.0, "bottom": 0.9, "rise": 3.0, "model": "repasador"}
const BOARD_JUMP: Dictionary = {"length": 28.0, "height": 2.93, "half": 10.0, "lateral": 0.0,
		"gap": 14.0, "bottom": 1.6, "rise": 3.0, "model": "tabla"}
## Los puentes y las rampas de los recorridos nuevos: tabla larga.
const PLANK: Dictionary = {"from": Vector3.ZERO, "road": [Color("#B98A5E"), Color("#AD8057")],
		"rim": Color("#D2B48C"), "block": 12.0}

## vertices, saltos (posición y medidas), tramos de sueltos y sector de salida en planta (más
## fino en el mapa de luz).
const EXTRA: Dictionary[String, Dictionary] = {
	# Sube a la mesada por el oeste, cruza en diagonal a la mesa y baja por el norte.
	"kitchen_2": {
		"vertices": [
			Vector4(50, 0, 135, 0), Vector4(-316, 0, 135, 58), Vector4(-316, 0, 65, 0),
			Vector4(-316, 36, -115, 0), Vector4(-316, 36, -180, 60), Vector4(284, 36, -180, 60),
			Vector4(284, 36, 100, 65), Vector4(110, 30, 215, 60), Vector4(-240, 30, 215, 42),
			Vector4(-240, 30, 130, 42), Vector4(50, 30, 130, 42), Vector4(50, 30, -90, 58),
			Vector4(-15, 30, -90, 0), Vector4(-160, 0, -90, 0), Vector4(-240, 0, -90, 45),
			Vector4(-240, 0, 0, 45), Vector4(110, 0, 0, 45), Vector4(110, 0, -100, 45),
			Vector4(205, 0, -100, 45), Vector4(205, 0, 135, 50),
		],
		"jumps": [[BOARD_JUMP, Vector3(0, 36, -180)], [CLOTH_JUMP, Vector3(-110, 0, 0)]],
		"loose": [
			[90.0, 330.0, "floor"],
			[750.0, 900.0, "counter"],
			[1090.0, 1300.0, "counter"],
			[1730.0, 1960.0, "table"],
			[2160.0, 2400.0, "table"],
			[2810.0, 2970.0, "floor"],
			[3180.0, 3400.0, "floor"],
		],
		"start_sector": Rect2(-140.0, 115.0, 300.0, 40.0),
	},
	# Dos pasadas bajo la mesa, sube a ella por el norte y pasa a la mesada por un puente corto.
	"kitchen_3": {
		"vertices": [
			Vector4(-70, 0, 138, 0), Vector4(-225, 0, 138, 45), Vector4(-225, 0, 20, 45),
			Vector4(190, 0, 20, 45), Vector4(190, 0, -110, 45), Vector4(100, 0, -110, 0),
			Vector4(-45, 30, -110, 0), Vector4(-110, 30, -110, 58), Vector4(-110, 30, 85, 45),
			Vector4(-235, 30, 85, 45), Vector4(-235, 30, 200, 50), Vector4(50, 30, 200, 50),
			Vector4(50, 30, -60, 58), Vector4(130, 30, -60, 0), Vector4(190, 36, -60, 0),
			Vector4(284, 36, -60, 55), Vector4(284, 36, -182, 60), Vector4(-316, 36, -182, 60),
			Vector4(-316, 36, -115, 0), Vector4(-316, 0, 65, 0), Vector4(-316, 0, 222, 50),
			Vector4(50, 0, 222, 42), Vector4(50, 0, 138, 42),
		],
		"jumps": [[BOARD_JUMP, Vector3(20, 36, -182)], [CLOTH_JUMP, Vector3(-180, 0, 222)]],
		"loose": [
			[90.0, 300.0, "floor"],
			[520.0, 760.0, "floor"],
			[1190.0, 1400.0, "table"],
			[1560.0, 1790.0, "table"],
			[2110.0, 2400.0, "counter"],
			[3065.0, 3235.0, "floor"],
			[3430.0, 3560.0, "floor"],
		],
		"start_sector": Rect2(-190.0, 118.0, 240.0, 40.0),
	},
}


## Datos de un recorrido. checkpoints vacío: se reparten solos.
static func of(id: String) -> Dictionary:
	if not EXTRA.has(id):
		return {"vertices": Path.VERTICES, "ramps": Road.RAMPS, "zones": Road.ZONES,
				"start_sector": Rect2(-200.0, 155.0, 300.0, 40.0)}
	var extra: Dictionary = EXTRA[id]
	var vertices: Array[Vector4] = []
	vertices.assign(extra["vertices"])
	var ramps: Array[Dictionary] = []
	for item: Array in extra["jumps"]:
		var ramp: Dictionary = (item[0] as Dictionary).duplicate()
		ramp["at"] = item[1]
		ramps.append(ramp)
	var loose: Array[Dictionary] = []
	for item: Array in extra["loose"]:
		loose.append({"from": item[0], "to": item[1], "zone": item[2]})
	return {"vertices": vertices, "ramps": ramps, "zones": [PLANK] as Array[Dictionary],
			"loose": loose, "start_sector": extra["start_sector"]}
