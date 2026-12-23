class_name Aqueduct
extends RefCounted
## Onde ficam os pilares dos Arcos: módulos de mais ou menos `span` metros, com vão livre sobre cada rua que passa por
## baixo. LandmarkBuilder ergue os pilares; WalkLines faz as pessoas passarem ao lado deles.

const PILLAR := 1.7          # largura de cada um (m)
const ABUTMENT := 1.6        # e quanto os das pontas têm a mais


## Onde cada pilar começa e acaba, no sentido x (vazio: o mapa não tem Arcos).
static func pillars(layout: CityLayout) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var cfg: Dictionary = (layout.data.get("landmarks", {}) as Dictionary).get("arcos", {})
	if cfg.is_empty():
		return out
	var x0 := Util.vec2(cfg.a).x
	var x1 := Util.vec2(cfg.b).x
	var zc := Util.vec2(cfg.a).y
	var gaps: Array[Vector2] = []
	for rd in layout.roads:
		var r: Rect2 = rd.rect
		if rd.kind == "intersection" and zc >= r.position.y and zc <= r.end.y and r.end.x >= x0 and r.position.x <= x1:
			gaps.append(Vector2(r.position.x - 0.3, r.end.x + 0.3))
	gaps.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var runs: Array[Vector2] = []                # trechos contínuos, de uma rua à outra
	var from := x0
	for g in gaps:
		if x1 > g.x and x1 < g.y + 2.0:
			x1 = g.x - 1.0
		elif from == x0 and x0 > g.x - 2.0 and x0 < g.y:
			from = g.y + 1.0
			x0 = from
		elif g.x > x0 and g.y < x1:
			runs.append(Vector2(from, g.x))
			from = g.y
	runs.append(Vector2(from, x1))
	var span := float(cfg.get("span", 6.4))
	for run in runs:
		var room := run.y - run.x - PILLAR
		if room < span * 0.75:
			if run.y - run.x > 0.5:
				out.append(run)
			continue
		var n := maxi(1, roundi(room / span))
		for k in n + 1:
			var x := run.x + k * room / n
			out.append(Vector2(x, x + PILLAR))
	if out.size() < 2:
		return []
	out[0].x -= ABUTMENT
	out[out.size() - 1].y += ABUTMENT
	return out


## Os mesmos pilares, em planta.
static func footprints(layout: CityLayout) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var all := pillars(layout)
	if all.is_empty():
		return out
	var cfg: Dictionary = layout.data.landmarks.arcos
	var thick := float(cfg.get("thickness", 4.0))
	for p in all:
		out.append(Rect2(p.x, Util.vec2(cfg.a).y - thick * 0.5, p.y - p.x, thick))
	return out
