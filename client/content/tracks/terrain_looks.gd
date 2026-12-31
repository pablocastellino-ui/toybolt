extends RefCounted
## Qué terreno tiene cada ambiente y con qué aspectos. En charcos, barro, lomas, cartones y
## cajas el aspecto no cambia el manejo y lo dibuja presentation/. En los montoncitos cada
## nombre es el MovableDef (content/movables) de las piezas sueltas.

const PUDDLE: TerrainPiece.Kind = TerrainPiece.Kind.PUDDLE
const MUD: TerrainPiece.Kind = TerrainPiece.Kind.MUD
const MOUND: TerrainPiece.Kind = TerrainPiece.Kind.MOUND
const CARDBOARD: TerrainPiece.Kind = TerrainPiece.Kind.CARDBOARD
const LITTER: TerrainPiece.Kind = TerrainPiece.Kind.LITTER
const BOX: TerrainPiece.Kind = TerrainPiece.Kind.BOX
## Los que mueven piezas sueltas: en aviones y naves no se sortean.
const LOOSE_KINDS: Array[TerrainPiece.Kind] = [LITTER, BOX]

const OUTDOOR: Dictionary = {PUDDLE: [&"water"], MUD: [&"mud"], MOUND: [&"earth"],
		CARDBOARD: [&"cardboard"], LITTER: [&"litter_leaf", &"litter_twig"], BOX: [&"box"]}
const PAVED: Dictionary = {PUDDLE: [&"water"], MUD: [&"wet_soil"], MOUND: [&"sand", &"soil"],
		CARDBOARD: [&"cardboard"], LITTER: [&"litter_cap", &"litter_scrap", &"litter_leaf"],
		BOX: [&"box"]}
const CLASSROOM: Dictionary = {PUDDLE: [&"water"], MUD: [&"tempera", &"plasticine"],
		MOUND: [&"sawdust", &"soil"], CARDBOARD: [&"cardboard"],
		LITTER: [&"litter_shaving", &"litter_scrap"], BOX: [&"box"]}
const PLAY: Dictionary = {PUDDLE: [&"water"], MUD: [&"tempera", &"plasticine"],
		MOUND: [&"soil", &"sawdust"], CARDBOARD: [&"cardboard"],
		LITTER: [&"litter_scrap", &"litter_shaving", &"litter_crumb"], BOX: [&"box"]}
const LOOKS: Dictionary[String, Dictionary] = {
	"backyard": OUTDOOR, "park": OUTDOOR, "farm": OUTDOOR, "camping": OUTDOOR,
	"sidewalk": PAVED, "square": PAVED,
	"kitchen": {PUDDLE: [&"water", &"milk"], MUD: [&"dough"], MOUND: [&"flour", &"sugar"],
			CARDBOARD: [&"cardboard"], LITTER: [&"litter_crumb", &"litter_peel"],
			BOX: [&"box"]},
	"school": CLASSROOM, "bedroom": PLAY, "playroom": PLAY,
	"hospital": {PUDDLE: [&"water"], MUD: [&"gel"], MOUND: [&"blanket"],
			CARDBOARD: [&"cardboard"], LITTER: [&"litter_gauze", &"litter_scrap"],
			BOX: [&"box"]},
	"ship": {PUDDLE: [&"water"], MUD: [&"grease"], MOUND: [&"blanket", &"sawdust"],
			CARDBOARD: [&"cardboard"], LITTER: [&"litter_scrap", &"litter_cap"],
			BOX: [&"box"]},
}


static func of(environment: String) -> Dictionary:
	return LOOKS.get(environment, OUTDOOR)
