class_name PieceBuilder
extends RefCounted
## Monta as peças dos planos de quadra (CityLayout.pieces, vindas do PlanLayout). Uma peça tem até duas partes: `near`, com o
## detalhe e a colisão, na camada que carrega por célula (DetailBuilder); e `far`, a silhueta do que se vê de longe, na
## camada base (PlanBuilder). As que só têm `far` trazem a colisão nela.

## Planta de cada peça (m, largura × fundo): o que contorna quem anda por perto e o que aparece no mapa. "size" a troca.
const FEET := {
	"container": Vector2(2.44, 6.06), "shell": Vector2(1.72, 4.1), "truck": Vector2(2.35, 7.6), "skip": Vector2(1.8, 3.4),
	"crate": Vector2(1.05, 1.05), "bale": Vector2(1.15, 1.05), "tyres": Vector2(0.7, 0.7), "drum": Vector2(0.6, 0.6),
	"pallets": Vector2(1.2, 1.0), "barrier": Vector2(2.0, 0.5),
	"quay_crane": Vector2(16.0, 20.0), "old_crane": Vector2(6.4, 6.4), "ship": Vector2(18.0, 112.0), "boat": Vector2(3.4, 10.0),
	"wagon": Vector2(13.0, 2.9), "trailer": Vector2(2.5, 14.6), "stacker": Vector2(4.2, 8.6), "bollard": Vector2(0.6, 0.6),
	"anchor": Vector2(4.4, 4.4), "track": Vector2(2.4, 16.0),
	"bandstand": Vector2(8.6, 8.6), "stall": Vector2(3.0, 1.9), "food_truck": Vector2(5.4, 2.3), "goal": Vector2(3.2, 1.0),
	"quarter_pipe": Vector2(5.0, 2.6), "funbox": Vector2(2.6, 6.0), "gym": Vector2(1.6, 1.4), "game_table": Vector2(1.9, 1.9),
	"samba_table": Vector2(5.2, 3.0), "bush": Vector2(1.4, 1.4), "planter": Vector2(2.4, 1.0), "float": Vector2(6.0, 13.0),
	"press": Vector2(3.2, 5.4), "conveyor": Vector2(2.2, 18.0), "car_lift": Vector2(3.4, 4.6), "tool_bench": Vector2(3.0, 0.8), "board": Vector2(1.6, 0.3), "obelisk": Vector2(2.6, 2.6),
	"key_board": Vector2(1.6, 0.3),
	"module": Vector2(6.06, 2.44), "gatehouse": Vector2(2.0, 1.8),
}
const UNMAPPED := ["track", "bollard", "fence", "bush", "goal", "gym", "game_table", "board", "key_board", "ladder", "fender", "lines", "entry"]
## Peças que não barram o caminho de quem anda.
const FLAT := ["track", "ladder", "fender", "lines", "fence", "ship", "boat", "canopy", "helipad", "stairs", "terrace", "hall"]
## As que não têm planta fixa: ou são finas ou trazem "size".
const LOOSE := ["fence", "ladder", "fender", "lines", "canopy", "helipad", "mast", "stairs", "terrace", "hall", "entry"]
const YARD := ["container", "shell", "truck", "tyres", "barrier", "bale", "crate", "skip", "drum", "pallets", "shelf", "bench", "boxes",
	"scrap", "scale"]


static func knows(type: String) -> bool:
	return FEET.has(type) or YARD.has(type) or LOOSE.has(type)


static func foot(it: Dictionary) -> Vector2:
	if it.has("size"):
		return Util.vec2(it.size)
	return FEET.get(String(it.type), Vector2.ZERO)


static func _xf(it: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, float(it.yaw)), it.pos)


## As lâmpadas que a peça tem, no mundo: [[posição, tipo em StreetLights], ...].
static func lamps(it: Dictionary) -> Array:
	var xf := _xf(it)
	match String(it.type):
		"canopy":
			return Array(PlanBuilder.canopy_lamps(it)).map(func(at: Vector3) -> Array: return [xf * at, "canopy"])
		"entry":
			return [[xf * Vector3(0, float(it.get("height", 3.2)) - 0.55, -foot(it).y - 0.35), "shelter"]]
		"key_board":
			return [[xf * Vector3(0, 2.2, -0.6), "shelter"]]
	return []


static func near(b: CellBatcher, it: Dictionary) -> void:
	var type := String(it.type)
	if YARD.has(type):
		YardProps.build_at(b, it.pos, float(it.yaw), it)
		return
	var xf := _xf(it)
	var rng := Util.pos_rng(xf.origin, 911)
	var col := Util.color(String(it.get("color", "#8A8F92")))
	match type:
		"fence":
			SquareProps.fence(b, xf, String(it.kind), float(it.length), float(it.height))
		"bandstand":
			SquareProps.bandstand(b, xf, col)
		"stall":
			SquareProps.stall(b, xf, String(it.get("goods", "fruta")), rng)
		"food_truck":
			SquareProps.food_truck(b, xf, col, String(it.get("name", "")))
		"lines":
			SquareProps.lines(b, xf, foot(it), String(it.get("kind", "court")), col)
		"goal":
			SquareProps.goal(b, xf)
		"quarter_pipe":
			SquareProps.quarter_pipe(b, xf, foot(it), float(it.get("height", 1.5)), col)
		"funbox":
			SquareProps.funbox(b, xf, foot(it), float(it.get("height", 0.7)), col)
		"gym":
			SquareProps.gym(b, xf, int(it.get("kind", 0)))
		"game_table":
			SquareProps.game_table(b, xf)
		"samba_table":
			SquareProps.samba_table(b, xf, rng)
		"bush":
			SquareProps.bush(b, xf, rng)
		"planter":
			SquareProps.planter(b, xf, foot(it), rng)
		"board":
			SquareProps.board(b, xf, String(it.get("title", "")), String(it.get("text", "")))
		"key_board":
			SquareProps.key_board(b, xf, col, rng)
		"obelisk":
			SquareProps.obelisk(b, xf, float(it.get("height", 5.0)))
		"float":
			SquareProps.parade_float(b, xf, col, rng, bool(it.get("bare", false)))
		"module":
			SquareProps.module(b, xf, col)
		"entry":
			SquareProps.entry(b, xf, foot(it), float(it.get("height", 3.2)), col, String(it.get("text", "")))
		"gatehouse":
			PortProps.gatehouse(b, xf, col)
		"press":
			PortProps.press(b, xf, col, it.has("line"))
		"conveyor":
			PortProps.conveyor(b, xf, foot(it), col)
		"car_lift":
			PortProps.car_lift(b, xf, col)
		"tool_bench":
			PortProps.tool_bench(b, xf, col)
		"wagon":
			PortProps.wagon(b, xf, String(it.get("kind", "box")), col, rng)
		"track":
			PortProps.track(b, xf, foot(it).y)
		"trailer":
			PortProps.trailer(b, xf, col, String(it.get("load", "")), rng)
		"stacker":
			PortProps.stacker(b, xf, col)
		"bollard":
			PortProps.bollard(b, xf)
		"fender":
			PortProps.fender(b, xf)
		"ladder":
			PortProps.ladder(b, xf)
		"boat":
			PortProps.boat(b, xf, col, rng)
		"anchor":
			PortProps.anchor(b, xf)
		"quay_crane", "old_crane", "ship", "hall", "canopy", "helipad", "mast", "stairs", "terrace":
			pass                               # inteiros em `far`
		_:
			push_warning("PieceBuilder: peça desconhecida: %s" % type)


## A silhueta, na camada base.
static func far(b: CellBatcher, it: Dictionary) -> void:
	var xf := _xf(it)
	var rng := Util.pos_rng(xf.origin, 913)
	var col := Util.color(String(it.get("color", "#8A8F92")))
	match String(it.type):
		"container":
			var size := YardProps.CONTAINER
			b.mb("prop_big", xf.origin).add_box_xf(xf.translated_local(Vector3(0.0, size.y * (int(it.level) + 0.5), 0.0)), size - Vector3.ONE * 0.17,
				YardProps.paint(col))
		"quay_crane":
			PortProps.quay_crane(b, xf, col)
		"old_crane":
			PortProps.old_crane(b, xf, col)
		"ship":
			PortProps.ship(b, xf, col, rng)
		"hall":
			PlanBuilder.hall(b, xf, it)
		"canopy":
			PlanBuilder.canopy(b, xf, it)
		"helipad":
			PlanBuilder.helipad(b, xf, foot(it))
		"mast":
			PlanBuilder.mast(b, xf, float(it.get("height", 24.0)))
		"stairs":
			PlanBuilder.stairs(b, xf, it)
		"terrace":
			PlanBuilder.terrace(b, xf, it)
