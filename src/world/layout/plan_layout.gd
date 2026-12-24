class_name PlanLayout
extends RefCounted
## O que o plano de uma quadra (ver YardLayout) põe nela além de muros e galpões:
##   lots    prédios: {rect, front ("s", "ew"…), style, floors, color, shop, id, roof}; com "split": n, uma fileira de n casas
##   trees, lamps, props, cars, spots   árvores, postes, objetos de rua, carros parados e lugares de ficar
##   notices letreiros soltos (os do muro são "signs")      walks   caminhos por dentro, ligados às calçadas em volta
##   pieces  peças de PieceBuilder: contêiner, barraca de feira, coreto, guindaste…
##   fences  cercas: {line: [[u, v]…], kind, height}, divididas em lances
##   floor, floors   o piso da quadra e os que ficam por cima dele (PlanBuilder)
##   sides   os lados sem rua em que o plano dispensa o muro ({"e": "cais"})      walk   os lados com calçada ("sw")
##
## Um item vale por vários: com "to" e "every" ele se repete numa linha desde "at"; com "grid": [n, m, du, dv], numa malha a
## partir de "at". "skip" pula alguns deles. "colors" e "levels": [de, até] dão a cada um uma cor e uma altura de pilha; em
## "kind", "goods" e "load" uma lista também vale por um sorteio.

const STYLES := {"sobrado": MeshBuilder.STYLE_COLONIAL, "sobrado_loja": MeshBuilder.STYLE_COLONIAL_COMMERCIAL,
	"predio": MeshBuilder.STYLE_RES_MODERN, "predio_loja": MeshBuilder.STYLE_RES_COMMERCIAL, "escritorio": MeshBuilder.STYLE_OFFICE,
	"publico": MeshBuilder.STYLE_INSTITUTIONAL, "liso": MeshBuilder.STYLE_PLAIN, "tijolo": MeshBuilder.STYLE_BRICK}
const FRONTS := {"s": 1, "e": 2, "n": 4, "w": 8}
const FENCE := 20.0                  # maior lance de cerca (m): cada um carrega com a célula dele


# ------------------------------------------------------------------ prédios

## Os prédios do plano. O sorteio é só desta quadra: mudar um plano não mexe nas outras.
static func lots(l: CityLayout, bi: int, blk: Dictionary) -> void:
	var y := YardLayout.of_block(l, blk)
	var before := l.rng.state
	l.rng.seed = hash(y.id)
	for it: Dictionary in y.plan.get("lots", []):
		var r := y.rect_of(it.rect)
		var n := int(it.get("split", 1))
		var along := Vector2.RIGHT if r.size.x >= r.size.y else Vector2.DOWN
		var step := r.size * along / n
		var from := 0.0
		for k in n:
			var to := 1.0 if k == n - 1 else (k + 1.0 + (l.rng.randf_range(-0.12, 0.12) if it.has("split") else 0.0)) / n
			var part := Rect2(r.position + r.size * along * from, r.size * (Vector2.ONE - along) + r.size * along * (to - from))
			_lot(l, bi, it, part, k)
			from = to
	l.rng.state = before


static func _lot(l: CityLayout, bi: int, it: Dictionary, r: Rect2, k: int) -> void:
	var palette: Array = it.get("colors", CityLayout.PALETTES.colonial)
	var style: int = STYLES[String(_pick(it.get("style", "sobrado"), l.rng))]
	var floors: Variant = it.get("floors", [2, 3])
	var front := 0
	for c in String(it.get("front", "s")):
		front |= int(FRONTS[c])
	var shop := ""
	if it.has("shops"):
		shop = String(it.shops[k]) if k < (it.shops as Array).size() else ""
	elif style in [MeshBuilder.STYLE_COLONIAL_COMMERCIAL, MeshBuilder.STYLE_RES_COMMERCIAL] and l.rng.randf() < float(it.get("trade", 0.6)):
		shop = String(CityLayout.SHOPS.colonial[l.rng.randi() % (CityLayout.SHOPS.colonial as Array).size()])
	if it.has("shops") and style == MeshBuilder.STYLE_COLONIAL and shop != "":
		style = MeshBuilder.STYLE_COLONIAL_COMMERCIAL
	LotLayout._special(l, bi, {"id": String(it.get("id", "")), "style": style, "front": front, "shop": shop, "awning": it.get("awning", true),
		"floors": l.rng.randi_range(int(floors[0]), int(floors[1])) if floors is Array else int(floors),
		"color": it.get("color", palette[l.rng.randi() % palette.size()]),
		"shop_color": Color.from_hsv(l.rng.randf(), l.rng.randf_range(0.45, 0.8), l.rng.randf_range(0.45, 0.8))}, r)
	var lot := l.lots[l.lots.size() - 1]
	if it.has("height"):
		lot.height = float(it.height)
	if String(it.get("roof", "")) == "hip" or (not it.has("roof") and style in [2, 3] and int(lot.floors) <= 3 and l.rng.randf() < 0.5):
		lot.roof = "hip"
		lot.roof_color = Color(0.62, 0.3, 0.18)


static func _pick(v: Variant, rng: RandomNumberGenerator) -> Variant:
	return v[rng.randi() % (v as Array).size()] if v is Array else v


# ------------------------------------------------------------------ o resto

static func place(l: CityLayout, y: YardLayout, blk: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(y.id + ":coisas")
	var district := String(blk.district)
	for f: Dictionary in y.plan.get("floors", []):
		if f.has("map"):
			y.shapes.append({"rect": y.rect_of(f.rect), "color": Util.color(String(f.map))})
	for it: Dictionary in y.plan.get("trees", []):
		for p in spread(it):
			l.trees.append({"pos": y.to_world(p.x, p.y), "type": String(it.type), "scale": rng.randf_range(0.88, 1.12) * float(it.get("scale", 1.0)),
				"yaw": rng.randf() * TAU})
	for it: Dictionary in y.plan.get("props", []):
		for p in spread(it):
			l.props.append(_thing(y, it, p))
	for it: Dictionary in y.plan.get("notices", []):
		for p in spread(it):
			var bg := String(it.get("bg", ""))
			l.signs.append({"text": String(it.text), "pos": y.to_world(p.x, p.y, float(it.h)), "yaw": deg_to_rad(float(it.get("yaw", 180.0))),
				"width": float(it.width), "height": float(it.height), "color": Util.color(String(it.get("color", "#F4F0E2"))),
				"bg": Util.color(bg) if bg != "" else Color(0, 0, 0, 0), "kind": String(it.get("kind", "special"))})
	for it: Dictionary in y.plan.get("cars", []):
		for p in spread(it):
			var car := _thing(y, it, p)
			car.kind = String(_pick(it.get("kind", ["sedan", "hatch", "suv", "van", "picape"]), rng))
			car.color = Util.color(String(it.get("color", StreetFurniture.CAR_COLORS[rng.randi() % StreetFurniture.CAR_COLORS.size()])))
			car.seed = rng.randf()
			if rng.randf() < float(it.get("chance", 1.0)):
				l.cars.append(car)
	for it: Dictionary in y.plan.get("spots", []):
		for p in spread(it):
			l.ambient_spots.append({"pos": y.to_world(p.x, p.y), "yaw": deg_to_rad(float(it.get("yaw", 0.0))),
				"pose": String(_pick(it.get("pose", "sit"), rng)), "district": district})
	for it: Dictionary in y.plan.get("walks", []):
		var pts := PackedVector3Array()
		for p: Array in it.points:
			pts.append(y.to_world(float(p[0]), float(p[1])))
		l.walk_loops.append({"points": pts, "closed": bool(it.get("closed", false)), "district": district, "width": float(it.get("width", 2.0))})
	for it: Dictionary in y.plan.get("pieces", []):
		for p in spread(it):
			_piece(l, y, it, p, rng)
	for it: Dictionary in y.plan.get("fences", []):
		var pts: Array = it.line
		for i in pts.size() - 1:
			var a := Util.vec2(pts[i])
			var b := Util.vec2(pts[i + 1])
			var n := ceili(a.distance_to(b) / FENCE)
			for k in n:
				var c := a.lerp(b, (k + 0.5) / n)
				l.pieces.append({"type": "fence", "kind": String(it.kind), "height": float(it.get("height", 1.05)), "length": a.distance_to(b) / n,
					"pos": y.to_world(c.x, c.y, float(it.get("lift", 0.0))), "yaw": atan2(a.y - b.y, b.x - a.x), "level": 0})


## Uma peça no lugar dela, com cor e altura próprias. Uma pilha ("levels") vira uma peça por andar.
static func _piece(l: CityLayout, y: YardLayout, it: Dictionary, p: Vector2, rng: RandomNumberGenerator) -> void:
	var levels: Array = it.get("levels", [1, 1])
	var from := int(it.get("level", 0))
	for level in range(from, from + rng.randi_range(int(levels[0]), int(levels[1]))):
		var piece := _thing(y, it, p)
		piece.level = level
		if it.has("colors"):
			piece.color = String(_pick(it.colors, rng))
		for k in ["kind", "goods", "load"]:
			if piece.has(k):
				piece[k] = _pick(piece[k], rng)
		l.pieces.append(piece)
		if level > 0:
			continue
		if it.has("id"):
			l.anchors["%s:%s" % [y.id, it.id]] = Transform3D(Basis(Vector3.UP, float(piece.yaw)), piece.pos)
		var size := PieceBuilder.foot(piece)
		if absf(sin(float(piece.yaw))) > 0.7:
			size = Vector2(size.y, size.x)
		var foot := Rect2(Vector2(piece.pos.x, piece.pos.z) - size * 0.5, size)
		if size != Vector2.ZERO and String(piece.type) not in PieceBuilder.UNMAPPED:
			y.shapes.append({"rect": foot, "color": Util.color(String(piece.get("color", "#8A8F92"))).lerp(Color("#C9C4BA"), 0.3)})
		if size != Vector2.ZERO and y.plan.has("walks") and String(piece.type) not in PieceBuilder.FLAT:
			y.solids.append(foot)
		if String(piece.type) == "hall":                     # conta como prédio: ninguém aparece nem passa por dentro
			l.add_lot({"rect": foot, "front": 0, "district": y.district, "block": -2, "ground_y": y.ground, "seed": 0.0, "roof": "none",
				"roof_color": Color.WHITE, "special_id": "%s:%s" % [y.id, it.get("id", "armazem")], "interior": "", "shop": "", "shop_color": Color.WHITE,
				"floors": 1, "style": -1, "height": float(it.get("height", 8.4)), "color": Color.WHITE, "collision_only": true})


## O item do plano em coordenadas do mundo: o que ele traz, mais "pos" e "yaw" (em radianos).
static func _thing(y: YardLayout, it: Dictionary, p: Vector2) -> Dictionary:
	var out := it.duplicate()
	for k in ["at", "to", "every", "grid", "skip", "colors", "levels"]:
		out.erase(k)
	out.pos = y.to_world(p.x, p.y, float(it.get("lift", 0.0)))
	out.yaw = deg_to_rad(float(it.get("yaw", 0.0)))
	return out


## Onde ficam as cópias de um item.
static func spread(it: Dictionary) -> Array[Vector2]:
	var at := Util.vec2(it.at)
	var out: Array[Vector2] = []
	if it.has("grid"):
		for j in int(it.grid[1]):
			for i in int(it.grid[0]):
				out.append(at + Vector2(i * float(it.grid[2]), j * float(it.grid[3])))
	elif it.has("to"):
		var to := Util.vec2(it.to)
		var n := maxi(1, roundi(at.distance_to(to) / float(it.every)))
		for i in n + 1:
			out.append(at.lerp(to, float(i) / n))
	else:
		out.append(at)
	var skip: Array = (it.get("skip", []) as Array).map(func(k: Variant) -> int: return int(k))
	for i in range(out.size() - 1, -1, -1):
		if skip.has(i):
			out.remove_at(i)
	return out
