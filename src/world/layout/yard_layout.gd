class_name YardLayout
extends RefCounted
## Quadra descrita num plano em JSON (data/world/patio_*.json e data/world/porto/): pátio murado, largo, terminal,
## cais. Medidas locais: u = leste, v = sul, origem no centro da quadra.
## Aqui fica o que o resto do mapa precisa saber dos muros: vãos dos portões, letreiros, postes,
## calçada livre em frente às entradas, pontos nomeados e o desenho do mapa. A geometria (galpão,
## contêineres, sucata) é do YardBuilder. O que não é muro nem galpão (prédios, árvores, bancos, peças) é do PlanLayout.

const SIDES := {
	"n": {"a": Vector2(-1, -1), "b": Vector2(1, -1), "out": Vector2(0, -1)},
	"e": {"a": Vector2(1, -1), "b": Vector2(1, 1), "out": Vector2(1, 0)},
	"s": {"a": Vector2(-1, 1), "b": Vector2(1, 1), "out": Vector2(0, 1)},
	"w": {"a": Vector2(-1, -1), "b": Vector2(-1, 1), "out": Vector2(-1, 0)},
}
const PILLAR := 0.42                 # pilares que arrematam o muro nos vãos
const THICK := 0.22                  # espessura de um muro

static var _plans: Dictionary = {}   # caminho → plano já lido

var id := ""
var name := ""
var district := ""
var plan: Dictionary = {}
var inner := Rect2()                 # por dentro da calçada, no mundo
var area := Rect2()                  # o mesmo, indo até o fim da quadra nos lados sem rua (a beira do cais)
var center := Vector2.ZERO
var ground := 0.16
var closed := false                  # só entra quem trabalha lá: nenhum chamado da rua acontece aqui dentro
var shapes: Array[Dictionary] = []   # construções para o mapa: {rect, color}
var solids: Array[Rect2] = []        # peças que barram quem anda por dentro ("walks")
var barriers: Array[Rect2] = []      # muros, cercas e paredes de galpão, em planta: só se passa pela ponta deles


## O plano de uma quadra (vazio, se ela não tem um).
static func plan_of(blk: Dictionary) -> Dictionary:
	var path := String(blk.get("plan", ""))
	if path == "":
		return {}
	if not _plans.has(path):
		var d: Variant = Util.load_json(path)
		if not (d is Dictionary):
			push_error("YardLayout: plano inválido em %s" % path)
			d = {}
		_plans[path] = d
	return _plans[path]


static func of_block(layout: CityLayout, blk: Dictionary) -> YardLayout:
	var y := YardLayout.new()
	y.id = String(blk.special_id)
	y.name = String(blk.name)
	y.district = String(blk.district)
	y.plan = plan_of(blk)
	y.closed = y.plan.get("closed", false)
	y.inner = blk.inner
	y.area = y.inner
	for side: String in (y.plan.get("sides", {}) as Dictionary):
		var rect: Rect2 = blk.rect
		y.area = y.area.expand(rect.get_center() + rect.size * 0.5 * (SIDES[side].out as Vector2))
	y.center = y.inner.get_center()
	y.ground = layout.sidewalk_h
	return y


## Registra no mapa o que não é geometria. Chamado pelo StreetFurniture.
static func place(layout: CityLayout, blk: Dictionary) -> YardLayout:
	if plan_of(blk).is_empty():
		return null
	var y := of_block(layout, blk)
	y._walls(layout)
	y._gates(layout)
	y._signs(layout)
	y._lamps(layout)
	y._map_shapes()
	layout.yards.append(y)
	return y


# ------------------------------------------------------------------ coordenadas

func to_world(u: float, v: float, h: float = 0.0) -> Vector3:
	return Vector3(center.x + u, ground + h, center.y + v)


func rect_of(a: Array) -> Rect2:
	return Rect2(center.x + float(a[0]), center.y + float(a[1]), float(a[2]) - float(a[0]), float(a[3]) - float(a[1]))


## Ponto do muro no lado `side`, a `at` metros do centro da quadra ao longo dele.
func on_side(side: String, at: float) -> Vector2:
	var out: Vector2 = SIDES[side].out
	var half := inner.size * 0.5
	var along := Vector2(absf(out.y), absf(out.x))
	return center + out * half + along * at


func walled() -> bool:
	return plan.has("wall")


func gates() -> Array:
	return plan.get("gates", [])


## Os galpões abertos do plano ("warehouse", ou vários em "warehouses").
func sheds() -> Array:
	return ([plan.warehouse] if plan.has("warehouse") else []) + (plan.get("warehouses", []) as Array)


# ------------------------------------------------------------------ registro no mapa

func _walls(layout: CityLayout) -> void:
	if not walled():
		return
	var w: Dictionary = plan.wall
	var half := inner.size * 0.5
	for side: String in SIDES:
		var sd: Dictionary = SIDES[side]
		var a: Vector2 = center + (sd.a as Vector2) * half
		var b: Vector2 = center + (sd.b as Vector2) * half
		for iv in _solid_spans(side, a.distance_to(b)):
			var dir := (b - a).normalized()
			layout.walls.append({"a": a + dir * iv.x, "b": a + dir * iv.y, "y0": ground - 0.25, "y1": ground + float(w.height),
				"kind": "muro_patio", "normal": sd.out, "color": Util.color(String(w.color))})
			bar(a + dir * iv.x, a + dir * iv.y)


## Anota uma barreira reta de `a` a `b` (no mundo).
func bar(a: Vector2, b: Vector2) -> void:
	barriers.append(Rect2(a, Vector2.ZERO).expand(b).grow(THICK * 0.5))


## Trechos de muro de um lado, descontados os portões (distâncias a partir da ponta `a`). Nenhum, se o muro do plano só
## fecha outros lados ("sides").
func _solid_spans(side: String, length: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if not (plan.wall.get("sides", [side]) as Array).has(side):
		return out
	var from := 0.0
	var gaps: Array[Vector2] = []
	for g: Dictionary in gates():
		if String(g.side) == side:
			var c := length * 0.5 + float(g.at)
			gaps.append(Vector2(c - float(g.width) * 0.5, c + float(g.width) * 0.5))
	gaps.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	for g in gaps:
		out.append(Vector2(from, g.x))
		from = g.y
	out.append(Vector2(from, length))
	return out


## Portões e portas do muro: abertura (WorldEntities cria a folha) e um ponto na calçada em frente.
func _gates(layout: CityLayout) -> void:
	for g: Dictionary in gates():
		if String(g.get("kind", "")) == "vao":            # só o vão, sem folha
			continue
		var side := String(g.side)
		var out: Vector2 = SIDES[side].out
		var along := Vector2(absf(out.y), absf(out.x))
		var c := on_side(side, float(g.at))
		var hinge := c - along * float(g.width) * 0.5
		var out3 := Vector3(out.x, 0.0, out.y)
		layout.anchors["%s:door_info" % g.id] = {
			"id": String(g.id), "locked": bool(g.get("locked", false)), "color": String(g.color), "label": String(g.label),
			"masc": bool(g.get("masc", false)), "kind": String(g.get("kind", "abrir")),
			"hinge": Vector3(hinge.x, ground, hinge.y), "along": Vector3(along.x, 0.0, along.y), "out": out3,
			"width": float(g.width), "height": float(g.height), "wall": 0.22,
		}
		layout.anchors["%s:front" % g.id] = Transform3D(Basis(Vector3.UP, CityLayout.yaw_from_dir(-out3)),
			Vector3(c.x, ground, c.y) + out3 * 1.6)


func _signs(layout: CityLayout) -> void:
	for s: Dictionary in plan.get("signs", []):
		var out: Vector2 = SIDES[String(s.side)].out
		var p := on_side(String(s.side), float(s.at)) + out * 0.03
		var bg := String(s.get("bg", ""))
		layout.signs.append({"text": String(s.text), "pos": Vector3(p.x, ground + float(s.h), p.y),
			"yaw": CityLayout.yaw_from_dir(Vector3(out.x, 0.0, out.y)), "width": float(s.width), "height": float(s.height),
			"color": Util.color(String(s.color)), "bg": Util.color(bg) if bg != "" else Color(0, 0, 0, 0), "kind": "special"})


func _lamps(layout: CityLayout) -> void:
	for l: Dictionary in plan.get("lamps", []):
		var yaw := deg_to_rad(float(l.get("yaw", 0.0)))
		var to := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var type := String(l.get("type", "yard"))
		for at in PlanLayout.spread(l):
			var p := to_world(at.x, at.y)
			if type == "yard":
				layout.lamps.append(StreetFurniture.yard_lamp(p, to))
			else:
				var arm: Vector2 = StreetFurniture.LAMP_HEAD[type]
				layout.lamps.append({"pos": p, "yaw": yaw, "type": type, "head": p + to * arm.x + Vector3(0.0, arm.y, 0.0)})


## Tira da calçada o que ficaria na frente das entradas (carros, árvores, lixeiras, postes).
func clear_curb(layout: CityLayout) -> void:
	for g: Dictionary in gates():
		var out: Vector2 = SIDES[String(g.side)].out
		var along := Vector2(absf(out.y), absf(out.x))
		var c := on_side(String(g.side), float(g.at))
		var half := along * (float(g.width) * 0.5 + 1.4) + out.abs() * 4.0
		var zone := Rect2(c + out * 4.0 - half, half * 2.0)
		for list: Array in [layout.cars, layout.trees, layout.props, layout.lamps]:
			for i in range(list.size() - 1, -1, -1):
				var p: Vector3 = list[i].pos
				var margin := 2.4 if list == layout.cars else 0.0
				if zone.grow(margin).has_point(Vector2(p.x, p.z)):
					list.remove_at(i)


func _map_shapes() -> void:
	for w: Dictionary in sheds():
		var r := rect_of(w.rect)
		shapes.append({"rect": r, "color": Util.color(String(w.roof))})
		for side: String in SIDES:
			if side == String(w.get("open", "s")):        # por onde se entra no galpão
				continue
			var half := r.size * 0.5
			bar(r.get_center() + (SIDES[side].a as Vector2) * half, r.get_center() + (SIDES[side].b as Vector2) * half)
	if plan.has("office"):
		shapes.append({"rect": rect_of(plan.office.rect), "color": Util.color(String(plan.office.color))})
	for it: Dictionary in plan.get("items", []):
		if int(it.get("level", 0)) > 0:
			continue
		var size := Vector2.ZERO
		match String(it.type):
			"container":
				size = Vector2(YardProps.CONTAINER.x, YardProps.CONTAINER.z)
			"shell":
				size = Vector2(YardProps.SHELL.x, YardProps.SHELL.z)
			"truck":
				size = Vector2(YardProps.TRUCK.x, YardProps.TRUCK.z)
			"scrap":
				size = Util.vec2(it.size) * 0.8
		if size == Vector2.ZERO:
			continue
		if absf(sin(deg_to_rad(float(it.get("yaw", 0.0))))) > 0.7:
			size = Vector2(size.y, size.x)
		var at := center + Util.vec2(it.at)
		var col := Util.color(String(it.get("color", "#8A7F70")))
		shapes.append({"rect": Rect2(at - size * 0.5, size), "color": col.lerp(Color("#C9C4BA"), 0.35)})
