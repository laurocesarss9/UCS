class_name ShopLayout
extends RefCounted
## Comércio com interior acessível: padarias, botequins, farmácias, barbearias e lojas de roupa. Escolhe lotes
## da cidade cujo letreiro casa com um modelo e define, só com dados, a porta de enrolar (no lado da rua, centrada
## num vão da fachada), a sala, o horário de funcionamento e os pontos de trabalho e de clientela.
##
## Quem usa: ShopBuilder (casca na camada base e mobília na camada de detalhe), ShopDirector
## (porta de enrolar, luz e avisos) e, na rotina da cidade, quem trabalha e quem compra.
##
## Cada registro de layout.shops:
##   id, kind, name, lot (índice), side, out (normal externa, Vector2), door_c (centro da porta na
##   face externa), door_w, door_h, floor_y, gf_top (topo do térreo), room (Rect2 da sala),
##   hw (meia largura), depth, room_h, open_h, close_h, always, seed, style, district,
##   face (a, dir, u0, t), work ([posição, yaw, pose, trajeto]) e spots (Array de pontos iguais).
##   Trajeto: pontos (mundo) da soleira da porta até o ponto, contornando o balcão.

const T := 0.2
const ROOM_H := 3.4
const MIN_FRONT := 7.0

const KINDS := {
	"padaria": {"match": ["PADARIA", "CONFEITARIA", "CAFÉ"], "width": 10.0, "depth": 9.0,
		"open": [5.5, 6.5], "close": [20.0, 21.0], "h24": 0.0, "label": "Padaria"},
	"botequim": {"match": ["BOTEQUIM", "BAR ", "CHOPERIA"], "width": 9.0, "depth": 8.0,
		"open": [10.0, 11.0], "close": [24.0, 26.0], "h24": 0.0, "label": "Bar"},
	"farmacia": {"match": ["FARMÁCIA"], "width": 10.0, "depth": 10.0,
		"open": [7.0, 8.0], "close": [22.0, 22.0], "h24": 0.25, "label": "Farmácia"},
	"barbearia": {"match": ["BARBEARIA", "SALÃO"], "width": 7.0, "depth": 7.0,
		"open": [9.0, 9.5], "close": [19.0, 20.0], "h24": 0.0, "label": "Barbearia"},
	"brecho": {"match": ["BRECHÓ"], "width": 9.0, "depth": 8.0,
		"open": [9.0, 10.0], "close": [18.0, 19.0], "h24": 0.0, "label": "Brechó"},
	"surf": {"match": ["LOJA DE SURF"], "width": 9.0, "depth": 8.0,
		"open": [9.0, 10.0], "close": [19.0, 20.0], "h24": 0.0, "label": "Loja de surf"},
	"alfaiataria": {"match": ["ALFAIATARIA"], "width": 8.0, "depth": 8.0,
		"open": [9.0, 9.5], "close": [18.0, 18.5], "h24": 0.0, "label": "Alfaiataria"},
}

## Onde se cuida da aparência: a barbearia e as lojas de roupa. Abriram depois das outras, e a gente delas também veio
## depois (Citizens).
const STYLE: Array[String] = ["barbearia", "brecho", "surf", "alfaiataria"]

## Faces na ordem de MeshBuilder.add_building: bit, nome, normal externa.
const FACES := [[1, "south", Vector2(0, 1)], [2, "east", Vector2(1, 0)], [4, "north", Vector2(0, -1)],
	[8, "west", Vector2(-1, 0)]]


static func kind_for(name: String) -> String:
	var up := name.to_upper()
	for kind: String in KINDS:
		for m: String in KINDS[kind].match:
			if up.begins_with(m) or up.contains(" " + m.strip_edges()):
				return kind
	return ""


static func assign(layout: CityLayout) -> Dictionary:
	layout.shops.clear()
	for li in layout.lots.size():
		var lot: Dictionary = layout.lots[li]
		lot.shop_index = -1
		if String(lot.get("special_id", "")) != "" or String(lot.get("interior", "")) != "" \
				or lot.get("collision_only", false):
			continue
		var style := int(lot.style)
		if style != MeshBuilder.STYLE_RES_COMMERCIAL and style != MeshBuilder.STYLE_COLONIAL_COMMERCIAL:
			continue
		var kind := kind_for(String(lot.get("shop", "")))
		if kind == "":
			continue
		var shop := _make(layout, li, lot, kind)
		if shop.is_empty():
			continue
		lot.shop_index = layout.shops.size()
		layout.shops.append(shop)
	return _clear_doorways(layout)


## Calçada livre na frente das portas: árvores, lixeiras e orelhões que caíram na frente de uma
## entrada (até DOOR_CLEAR m da fachada) andam ao longo do meio-fio para o lado mais próximo;
## sem lugar livre, saem do mapa. Postes ficam (são finos e marcam o espaçamento da iluminação).
const DOOR_CLEAR := 4.0
const CLEAR_MARGIN := {"tree": 1.3, "bin": 0.7, "orelhao": 0.9}


static func _clear_doorways(layout: CityLayout) -> Dictionary:
	var moved := 0
	var removed := 0
	var lists: Array = [["tree", layout.trees], ["prop", layout.props]]
	for entry: Array in lists:
		var items: Array = entry[1]
		for i in range(items.size() - 1, -1, -1):
			var it: Dictionary = items[i]
			var kind: String = "tree" if entry[0] == "tree" else String(it.get("type", ""))
			if not CLEAR_MARGIN.has(kind) or String(it.get("id", "")) != "":
				continue
			var margin: float = CLEAR_MARGIN[kind]
			var pos: Vector3 = it.pos
			var shop := doorway_at(layout, pos, margin)
			if shop.is_empty():
				continue
			var out: Vector2 = shop.out
			var along := Vector2(out.y, -out.x)
			var rel := Vector2(pos.x, pos.z) - (shop.door_c as Vector2)
			var lat := rel.dot(along)
			var need := float(shop.door_w) * 0.5 + margin + 0.25
			var placed := false
			for side: float in ([signf(lat), -signf(lat)] if absf(lat) > 0.01 else [1.0, -1.0]):
				var delta := along * (side * need - lat)
				var np := pos + Vector3(delta.x, 0.0, delta.y)
				if doorway_at(layout, np, margin).is_empty() and _clear_spot(layout, np, it, kind == "tree"):
					it.pos = np
					placed = true
					moved += 1
					break
			if not placed:
				items.remove_at(i)
				removed += 1
	return {"moved": moved, "removed": removed}


## Loja cuja entrada (porta mais `margin` para cada lado, até DOOR_CLEAR m para fora) contém o ponto.
static func doorway_at(layout: CityLayout, pos: Vector3, margin: float) -> Dictionary:
	for shop: Dictionary in layout.shops:
		var out: Vector2 = shop.out
		var rel := Vector2(pos.x, pos.z) - (shop.door_c as Vector2)
		var o := rel.dot(out)
		if o < -0.5 or o > DOOR_CLEAR:
			continue
		if absf(rel.dot(Vector2(out.y, -out.x))) < float(shop.door_w) * 0.5 + margin:
			return shop
	return {}


## O novo lugar fica na calçada (fora de prédios e da rua) e longe de postes e de outras árvores?
static func _clear_spot(layout: CityLayout, p: Vector3, self_item: Dictionary, is_tree: bool) -> bool:
	if layout.is_inside_building(p.x, p.z) or not layout.road_at(p.x, p.z).is_empty():
		return false
	for l: Dictionary in layout.lamps:
		if (l.pos as Vector3).distance_to(p) < 1.6:
			return false
	var gap := 2.5 if is_tree else 1.0
	for t: Dictionary in layout.trees:
		if not is_same(t, self_item) and (t.pos as Vector3).distance_to(p) < gap:
			return false
	return true


static func _make(layout: CityLayout, li: int, lot: Dictionary, kind: String) -> Dictionary:
	var cfg: Dictionary = KINDS[kind]
	var r: Rect2 = lot.rect
	var w := r.size.x
	var d := r.size.y
	var x0 := r.position.x
	var z0 := r.position.y
	var x1 := r.end.x
	var z1 := r.end.y
	var colonial := int(lot.style) == MeshBuilder.STYLE_COLONIAL_COMMERCIAL
	# Faces da rua candidatas, a de maior frente primeiro
	var best: Array = []
	var u := 0.0
	for f: Array in FACES:
		var length := w if int(f[0]) & 5 else d
		var deep := d if int(f[0]) & 5 else w
		if int(lot.front) & int(f[0]) and length >= MIN_FRONT and deep >= 6.5:
			if best.is_empty() or length > float(best[3]):
				best = [f, u, deep, length]
		u += length
	if best.is_empty():
		return {}
	var face: Array = best[0]
	var u0: float = best[1]
	var lot_deep: float = best[2]
	var length: float = best[3]
	var side: String = face[1]
	var out: Vector2 = face[2]
	var a: Vector2
	var b: Vector2
	match side:
		"south":
			a = Vector2(x0, z1)
			b = Vector2(x1, z1)
		"east":
			a = Vector2(x1, z1)
			b = Vector2(x1, z0)
		"north":
			a = Vector2(x1, z0)
			b = Vector2(x0, z0)
		_:
			a = Vector2(x0, z0)
			b = Vector2(x0, z1)
	var dir := (b - a).normalized()
	var hw := minf(float(cfg.width), length - 2.0 * T - 0.4) * 0.5
	var depth := minf(float(cfg.depth), lot_deep - 2.0 * T - 0.4)
	# Porta no centro de um vão da fachada (as vitrines pintadas ficam dos dois lados)
	var bay := 3.4 if colonial else 4.6
	var t := length * 0.5
	var best_dt := INF
	for k in int(ceil((u0 + length) / bay)) + 1:
		var tk := (k + 0.5) * bay - u0
		if tk - hw < T or tk + hw > length - T:
			continue
		var dt := absf(tk - length * 0.5)
		if dt < best_dt:
			best_dt = dt
			t = tk
	var door_c := a + dir * t
	var inward := -out
	var p0 := a + dir * (t - hw) + inward * T
	var p1 := a + dir * (t + hw) + inward * (T + depth)
	var room := Rect2(Vector2(minf(p0.x, p1.x), minf(p0.y, p1.y)), (p1 - p0).abs())
	var gy := float(lot.ground_y)
	var rng := Util.pos_rng(Vector3(door_c.x, 0.0, door_c.y), 811)
	var open_h := rng.randf_range(cfg.open[0], cfg.open[1])
	var close_h := rng.randf_range(cfg.close[0], cfg.close[1])
	open_h = snappedf(open_h, 0.5)
	close_h = fposmod(snappedf(close_h, 0.5), 24.0)
	var always := rng.randf() < float(cfg.h24)
	var shop := {
		"id": "%s_%d" % [kind, li], "kind": kind, "name": String(lot.shop), "title": title_case(String(lot.shop)),
		"label": cfg.label, "lot": li,
		"side": side, "out": out, "door_c": door_c, "door_w": 2.4 if colonial else 2.8,
		"door_h": 3.0 if colonial else 2.9, "floor_y": gy + 0.01, "gf_top": gy + (4.6 if colonial else 4.2),
		"room": room, "hw": hw, "depth": depth, "room_h": ROOM_H, "open_h": open_h, "close_h": close_h,
		"always": always, "seed": float(lot.seed), "style": int(lot.style), "colonial": colonial,
		"district": String(lot.get("district", "")),
		"face": {"a": a, "dir": dir, "u0": u0, "t": t, "length": length},
	}
	var sp := ShopBuilder.spots(shop)
	shop.work = sp.work
	shop.spots = sp.spots
	return shop


## "BOTEQUIM DO ZÉ" → "Botequim do Zé" (conectivos em minúsculas).
static func title_case(text: String) -> String:
	var words := text.to_lower().split(" ", false)
	for i in words.size():
		if i == 0 or not (words[i] in ["do", "da", "de", "dos", "das", "e"]):
			words[i] = words[i].capitalize()
	return " ".join(words)


## Aberto na hora `h` (0–24)?
static func is_open(shop: Dictionary, h: float) -> bool:
	if shop.get("always", false):
		return true
	var o := float(shop.open_h)
	var c := float(shop.close_h)
	if o < c:
		return h >= o and h < c
	return h >= o or h < c


## "6h", "20h30" etc.
static func hour_text(h: float) -> String:
	var hh := int(floor(fposmod(h, 24.0)))
	var mm := int(round((fposmod(h, 24.0) - hh) * 60.0))
	if mm >= 60:
		hh = (hh + 1) % 24
		mm = 0
	return "%dh" % hh if mm == 0 else "%dh%02d" % [hh, mm]


## Texto curto do horário: "aberta das 6h às 20h", "24 horas".
static func hours_text(shop: Dictionary) -> String:
	if shop.get("always", false):
		return "24 horas"
	return "%s às %s" % [hour_text(shop.open_h), hour_text(shop.close_h)]


## Transformação do referencial da sala: origem no centro da porta, na face interna da parede da
## frente, no piso; +X ao longo da frente, +Z para dentro.
static func frame(shop: Dictionary) -> Transform3D:
	var inward: Vector2 = -(shop.out as Vector2)
	var along := Vector2(inward.y, -inward.x)
	var dc: Vector2 = shop.door_c
	var o := dc + inward * T
	return Transform3D(Basis(Vector3(along.x, 0, along.y), Vector3.UP, Vector3(inward.x, 0, inward.y)),
		Vector3(o.x, float(shop.floor_y), o.y))


## AABB da sala (para saber se alguém está lá dentro).
static func room_aabb(shop: Dictionary) -> AABB:
	var r: Rect2 = shop.room
	return AABB(Vector3(r.position.x, float(shop.floor_y) - 0.3, r.position.y), Vector3(r.size.x, float(shop.room_h) + 0.6, r.size.y))
