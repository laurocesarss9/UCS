class_name WayLayout
extends RefCounted
## O que uma via por trajeto (RoadWay) põe no mapa além das faixas: onde pisa cada pilar do elevado e as lâmpadas, do
## tabuleiro, do túnel e de baixo do elevado. Quem constrói é WayBuilder.

const SPAN := 25.0           # de um pilar ao outro (m)
const SHIFT := 10.0          # quanto um pilar anda para não pisar numa rua (m)
const DECK := 1.25           # do piso à face de baixo do tabuleiro (m)
const SOLID := 3.6           # vão menor que isto embaixo do piso é fechado: rampa entre muros (m)
const RAIL := 0.42           # espessura e altura da mureta (m)
const RAIL_H := 0.86
const FOOT := Vector2(3.0, 1.6)                  # pilar, em planta: atravessado e ao longo da via (m)
const LAMP_EVERY := 28.0
const TUNNEL_LAMP := 10.0
const TUNNEL_LAMP_H := 5.7   # altura da luz do túnel sobre a pista


static func populate(layout: CityLayout) -> void:
	for w in layout.ways:
		for span in w.spans(RoadWay.Part.VIADUCT):
			_pillars(layout, w, span)
			_deck_lamps(layout, w, span)
		for span in w.spans(RoadWay.Part.TUNNEL):
			_tunnel_lamps(layout, w, span)
		for span in w.spans(RoadWay.Part.SURFACE):
			_trench_lamps(layout, w, span)


## Quanto há de vão embaixo do piso, a `s` metros do começo, contado do ponto mais alto do chão de lado a lado.
static func gap(layout: CityLayout, w: RoadWay, s: float) -> float:
	var top := w.at(s).y
	var ground := -INF
	for k: float in [-0.5, 0.0, 0.5]:
		ground = maxf(ground, ground_at(layout, w.at(s, w.width * k)))
	return top - ground


## O chão embaixo da via: a rua, a calçada ou o relevo.
static func ground_at(layout: CityLayout, p: Vector3) -> float:
	return layout.surface_height(p.x, p.z)


static func _pillars(layout: CityLayout, w: RoadWay, span: Vector2) -> void:
	var s := span.x
	while s < span.y and gap(layout, w, s) < SOLID:
		s += 1.0
	s = ceilf((s + SPAN * 0.5 - w.pier) / SPAN) * SPAN + w.pier
	while s < span.y:
		var at := _clear_foot(layout, w, s)
		if gap(layout, w, at) < SOLID:
			break
		var p := w.at(at)
		var d := w.heading(at)
		var y := ground_at(layout, p)
		layout.pillars.append({"pos": Vector3(p.x, y, p.z), "yaw": CityLayout.yaw_from_dir(d), "top": p.y - DECK, "way": w, "s": at})
		if gap(layout, w, s + SPAN * 0.5) > SOLID + 1.0:
			for side: float in [-1.0, 1.0]:
				var l := w.at(s + SPAN * 0.5, side * 3.0) - Vector3(0.0, DECK, 0.0)
				layout.lamps.append({"pos": l, "yaw": CityLayout.yaw_from_dir(d), "type": "underdeck", "head": l - Vector3(0.0, 0.2, 0.0),
					"raised": true})
		s += SPAN


## Os pilares em planta, para quem anda embaixo do elevado (WalkLines).
static func footprints(layout: CityLayout) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for p in layout.pillars:
		var c := absf(cos(float(p.yaw)))
		var n := absf(sin(float(p.yaw)))
		var size := Vector2(FOOT.x * c + FOOT.y * n, FOOT.x * n + FOOT.y * c)
		out.append(Rect2(Vector2(p.pos.x, p.pos.z) - size * 0.5, size))
	return out


## O que a chuva não atravessa: o tabuleiro do elevado e o túnel, em caixas que acompanham o trajeto. {xf, size}
static func roofs(layout: CityLayout) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for w in layout.ways:
		for kind: RoadWay.Part in [RoadWay.Part.VIADUCT, RoadWay.Part.TUNNEL]:
			for span in w.spans(kind):
				var s := span.x
				while s < span.y - 0.1:
					var to := minf(s + 6.0, span.y)
					while to < span.y and to - s < 60.0 and w.heading(to).dot(w.heading(s)) > 0.996:
						to = minf(to + 6.0, span.y)
					var a := w.at(s)
					var b := w.at(to)
					var high := DECK if kind == RoadWay.Part.VIADUCT else RoadWay.CROWN + 1.0
					var basis := Basis.looking_at(b - a, Vector3.UP)
					var up := basis.y * (-high * 0.5 if kind == RoadWay.Part.VIADUCT else high * 0.5 - 0.3)
					out.append({"xf": Transform3D(basis, (a + b) * 0.5 + up), "size": Vector3(w.width + RAIL * 2.0, high, a.distance_to(b) + 0.4)})
					s = to
	return out


## `p` está embaixo do elevado, onde não chove?
static func is_under_deck(layout: CityLayout, p: Vector3) -> bool:
	for w in layout.ways:
		var hit := w.locate(p.x, p.z)
		if hit != Vector2.INF and w.part_at(hit.x) == RoadWay.Part.VIADUCT and w.at(hit.x).y - DECK > p.y + 2.0:
			return true
	return false


## O pilar mais perto de `s` que não pisa em rua nem na beira dela.
static func _clear_foot(layout: CityLayout, w: RoadWay, s: float) -> float:
	for k in range(0, int(SHIFT) * 2 + 1):
		var at := s + ceilf(k * 0.5) * (1.0 if k % 2 == 0 else -1.0)
		var free := true
		for off: float in [-0.5, 0.0, 0.5]:
			for along: float in [-0.5, 0.5]:
				var p := w.at(at + along * (FOOT.y + 2.4), off * (FOOT.x + 2.4))
				free = free and layout.road_at(p.x, p.z).is_empty()
		if free:
			return at
	return s


## Postes no alto da mureta, um de cada lado por vez.
static func _deck_lamps(layout: CityLayout, w: RoadWay, span: Vector2) -> void:
	var s := span.x + LAMP_EVERY * 0.5
	var side := 1.0
	var arm: Vector2 = StreetFurniture.LAMP_HEAD.tall
	while s < span.y:
		var p := w.at(s, side * (w.width + RAIL) * 0.5) + Vector3(0.0, RAIL_H, 0.0)
		var d := w.heading(s)
		var inward := Vector3(d.z, 0.0, -d.x) * side
		layout.lamps.append({"pos": p, "yaw": CityLayout.yaw_from_dir(inward), "type": "tall",
			"head": p + inward * arm.x + Vector3(0.0, arm.y, 0.0), "raised": true})
		s += LAMP_EVERY
		side = -side


## Na trincheira por onde se chega ao túnel, um poste de cada lado.
static func _trench_lamps(layout: CityLayout, w: RoadWay, span: Vector2) -> void:
	var s := (span.x + span.y) * 0.5
	var high := 0.0
	for side: float in [-1.0, 1.0]:
		var p := w.at(s, side * (w.width * 0.5 + 6.0))
		high = maxf(high, layout.terrain.height(p.x, p.z) - p.y)
	if high < 1.5:
		return
	var arm: Vector2 = StreetFurniture.LAMP_HEAD.tall
	for side: float in [-1.0, 1.0]:
		var d := w.heading(s)
		var p := w.at(s, side * (w.width * 0.5 + 1.1)) + Vector3(0.0, layout.sidewalk_h, 0.0)
		var inward := Vector3(d.z, 0.0, -d.x) * side
		layout.lamps.append({"pos": p, "yaw": CityLayout.yaw_from_dir(inward), "type": "tall", "head": p + inward * arm.x + Vector3(0.0, arm.y, 0.0)})


static func _tunnel_lamps(layout: CityLayout, w: RoadWay, span: Vector2) -> void:
	var n := maxi(1, roundi((span.y - span.x) / TUNNEL_LAMP))
	for i in n:
		var s := lerpf(span.x, span.y, (i + 0.5) / n)
		var p := w.at(s) + Vector3(0.0, TUNNEL_LAMP_H, 0.0)
		layout.lamps.append({"pos": p, "yaw": 0.0, "type": "tunnel", "head": p, "way": w, "s": s, "raised": true})
