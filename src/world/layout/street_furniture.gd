class_name StreetFurniture
extends RefCounted
## Popula o layout com mobiliário urbano e conteúdo das quadras especiais:
## postes, árvores, lixeiras, carros estacionados, pontos de ônibus, semáforos, placas de rua,
## faixas de pedestre, muros, orla (quiosques, postos, barracas) e caminhos de pedestres.

const CAR_COLORS := ["#F2F2F0", "#C9CCCF", "#8E9399", "#1E2226", "#7A1E22", "#24415F", "#5E6B5C", "#B9B1A3"]
const TAXI_YELLOW := "#F2C230"
const TREE_LINE := 1.1       # do meio-fio ao tronco das árvores da calçada (m)
const PASSAGE := 1.0         # folga de cada lado de uma subida que passa pelo muro de uma quadra (m)
const RAMP := 1.8            # comprimento da rampa de cimento dessa passagem, da calçada ao chão de trás (m)
const CURB := 0.2            # desnível que Ventura sobe também de viés; acima dele, a passagem ganha a rampa (m)
const LAMP_HEAD := {"street": Vector2(1.7, 7.4), "tall": Vector2(3.1, 9.4), "colonial": Vector2(0.0, 4.1)}   # braço e altura da luz (m)

static var _rng := RandomNumberGenerator.new()


## Uma região por vez, cada uma com o próprio sorteio. O lado de uma quadra que dá para a rua de uma região mais nova é
## mobiliado na vez dela.
static func populate(layout: CityLayout) -> void:
	var later: Array[Array] = []                       # [quadra, lado, rua]
	for reg in layout.regions:
		_rng.seed = reg.seed_value + 202
		for bi in range(reg.blocks.x, reg.blocks.y):
			var blk := layout.blocks[bi]
			if not blk.city:
				continue
			blk.index = bi
			var yard: YardLayout = null
			match blk.special:
				"base":
					_base_block(layout, blk)
					yard = YardLayout.place(layout, blk)
				"praca":
					_praca_block(layout, blk)
				"praca_small":
					_largo_block(layout, blk)
				"patio", "plano":
					yard = YardLayout.place(layout, blk)
			for s in 4:
				var rd := _faces_road(layout, blk, _side(blk, s))
				if int(rd.get("region", 0)) > reg.index:
					later.append([blk, s, rd])
				else:
					_block_edge(layout, blk, s, rd)
			if yard != null:
				yard.clear_curb(layout)
				PlanLayout.place(layout, yard, blk)
			_walk_loop(layout, blk)
		for side in later:
			if int(side[2].region) == reg.index:
				_block_edge(layout, side[0], side[1], side[2])
		_intersections(layout, reg.index)
		if reg.data.has("coast"):
			_coast(layout)
		_fixed_props(layout, reg)
	_clear_fixed_cars(layout)
	_way_ends(layout)


# --- Lados das quadras -------------------------------------------------------------------------

## Dados de um lado da quadra: 0 = norte, 1 = leste, 2 = sul, 3 = oeste.
static func _side(blk: Dictionary, s: int) -> Dictionary:
	var r: Rect2 = blk.rect
	var a: Vector2
	var b: Vector2
	var out: Vector2
	match s:
		0:
			a = Vector2(r.position.x, r.position.y)
			b = Vector2(r.end.x, r.position.y)
			out = Vector2(0, -1)
		1:
			a = Vector2(r.end.x, r.position.y)
			b = Vector2(r.end.x, r.end.y)
			out = Vector2(1, 0)
		2:
			a = Vector2(r.end.x, r.end.y)
			b = Vector2(r.position.x, r.end.y)
			out = Vector2(0, 1)
		_:
			a = Vector2(r.position.x, r.end.y)
			b = Vector2(r.position.x, r.position.y)
			out = Vector2(-1, 0)
	return {"a": a, "b": b, "out": out, "len": a.distance_to(b), "dir": (b - a).normalized(),
		"sw": float(blk.sw[s])}


static func _faces_road(layout: CityLayout, blk: Dictionary, sd: Dictionary) -> Dictionary:
	if blk.beachfront and (sd.out as Vector2).y > 0.5:
		return {"kind": "avenue", "width": 9.0, "name": layout.coast.get("avenue_name", "")}
	for f: float in [0.25, 0.5, 0.75]:
		var p: Vector2 = (sd.a as Vector2).lerp(sd.b, f) + (sd.out as Vector2) * 2.0
		var rd := layout.road_at(p.x, p.y)
		if not rd.is_empty():
			return rd
	return {}


## Os trechos do muro num lado sem rua, em metros a partir da ponta `a`: ele abre onde uma subida da comunidade desemboca
## atrás da quadra, que é por onde a rede de pedestres a liga à calçada (PedGraph._dock). Na esquina, dá-se a volta nele.
static func _wall_runs(layout: CityLayout, sd: Dictionary) -> Array[Vector2]:
	var gaps: Array[Vector2] = []
	for path in layout.favela.paths:
		var pts: PackedVector3Array = path.points
		var half := float(path.width) * 0.5 + PASSAGE
		for end: Vector3 in [pts[0], pts[pts.size() - 1]]:
			var v := Vector2(end.x, end.z) - (sd.a as Vector2)
			var along := v.dot(sd.dir)
			var off := v.dot(sd.out)
			if off > 0.0 and off < PedGraph.LINK_HILL and along > half and along < float(sd.len) - half:
				gaps.append(Vector2(along - half, along + half))
	gaps.sort_custom(func(x: Vector2, y: Vector2) -> bool: return x.x < y.x)
	var out: Array[Vector2] = []
	var from := 0.0
	for g in gaps:
		if g.x > from:
			out.append(Vector2(from, g.x))
		from = maxf(from, g.y)
	if from < float(sd.len):
		out.append(Vector2(from, sd.len))
	return out


## A rampa de uma passagem no muro, onde o chão de trás da quadra é mais baixo do que um meio-fio.
static func _passage(layout: CityLayout, at: Vector2, out: Vector2, width: float, y: float) -> void:
	var foot := at + out * RAMP
	var drop := y - layout.surface_height(foot.x, foot.y)
	if drop > CURB:
		layout.props.append({"type": "ramp", "pos": Vector3(at.x, y, at.y), "yaw": CityLayout.yaw_from_dir(Vector3(out.x, 0.0, out.y)),
			"size": Vector3(width, drop + 0.06, RAMP)})


## A calçada de um lado da quadra: postes, árvores, lixeiras, ponto de ônibus, carros parados e letreiros; ou um muro, se
## ali não passa rua.
static func _block_edge(layout: CityLayout, blk: Dictionary, s: int, rd: Dictionary) -> void:
	var colonial: bool = blk.style == "colonial"
	var y := layout.sidewalk_h
	var sd := _side(blk, s)
	var a: Vector2 = sd.a
	var dir: Vector2 = sd.dir
	var out: Vector2 = sd.out
	var length: float = sd.len
	if rd.is_empty():
		if not (YardLayout.plan_of(blk).get("sides", {}) as Dictionary).has("nesw"[s]):       # o plano cuida deste lado
			var runs := _wall_runs(layout, sd)
			for run in runs:
				layout.walls.append({"a": a + dir * run.x, "b": a + dir * run.y, "y0": y - 0.3, "y1": y + 2.2, "kind": "muro",
					"normal": out, "posts": [run.x > 0.0, run.y < length]})
			for k in runs.size() - 1:
				_passage(layout, a + dir * (runs[k].y + runs[k + 1].x) * 0.5, out, runs[k + 1].x - runs[k].y, y)
		return
	var special: String = blk.special
	var yaw_out := CityLayout.yaw_from_dir(Vector3(out.x, 0, out.y))
	# Postes
	var spacing := 24.0 if colonial or special != "" else 30.0
	var lamp_type := "colonial" if colonial or special == "praca" else "street"
	if float(rd.get("width", 9.0)) >= RoadNetwork.NARROW:
		lamp_type = "tall"
	var arm: Vector2 = LAMP_HEAD[lamp_type]
	var lamp_ts: Array[float] = []
	var t := 6.0 + (spacing * 0.5 if s % 2 == 1 else 0.0)
	while t < length - 5.0:
		lamp_ts.append(t)
		var p := a + dir * t - out * 0.55
		var head := p + out * arm.x
		layout.lamps.append({"pos": Vector3(p.x, y, p.y), "yaw": yaw_out, "type": lamp_type,
			"head": Vector3(head.x, y + arm.y, head.y)})
		t += spacing
	# Árvores (amendoeiras na Zona Sul, oitis no Centro)
	var tree_type := "oiti" if colonial else "amendoeira"
	var tree_chance := 0.35 if colonial else 0.92
	if special in ["", "patio"] and _rng.randf() < tree_chance and sd.sw >= 2.9:
		var ts := 9.0
		while ts < length - 8.0:
			var near_lamp := false
			for lt in lamp_ts:
				if absf(lt - ts) < 3.5:
					near_lamp = true
			if not near_lamp:
				var p := a + dir * ts - out * TREE_LINE
				layout.trees.append({"pos": Vector3(p.x, y, p.y), "type": tree_type,
					"scale": _rng.randf_range(0.8, 1.2), "yaw": _rng.randf() * TAU})
			ts += _rng.randf_range(13.0, 18.0)
	# Lixeira laranja e orelhão
	if length > 30.0:
		var p := a + dir * _rng.randf_range(10.0, length - 10.0) - out * 0.45
		layout.props.append({"type": "bin", "pos": Vector3(p.x, y, p.y), "yaw": yaw_out})
	if length > 40.0 and _rng.randf() < 0.18:
		var p := a + dir * _rng.randf_range(12.0, length - 12.0) - out * 0.6
		layout.props.append({"type": "orelhao", "pos": Vector3(p.x, y, p.y), "yaw": yaw_out})
	# Ponto de ônibus nas vias largas
	var rw := float(rd.get("width", 9.0))
	if rw >= 16.0 and length > 60.0 and _rng.randf() < 0.6:
		var p: Vector2 = a + dir * length * 0.5 - out * (float(sd.sw) * 0.55)
		layout.props.append({"type": "bus_stop", "pos": Vector3(p.x, y, p.y), "yaw": yaw_out})     # BusNetwork ajeita
	# Carros estacionados junto ao meio-fio, e motos onde eles deixaram vaga
	var first := layout.cars.size()
	if rd.get("kind", "") == "segment" and special != "base" and _rng.randf() < 0.62:
		var yaw_car := CityLayout.yaw_from_dir(RoadNetwork.parking_dir(rd, Vector3(out.x, 0, out.y)))
		var tc := 9.0
		while tc < length - 9.0:
			if _rng.randf() < 0.55:
				var p := a + dir * tc + out * 1.15
				var car := _make_car(Vector3(p.x, 0.0, p.y), yaw_car)
				if RoadNetwork.parks(rd) and not _in_junction(layout, p):
					layout.cars.append(car)
			tc += 5.8
	if rd.get("kind", "") == "segment" and special != "base" and RoadNetwork.parks(rd):
		MotoBays.fill(layout, blk, s, sd, rd, first)
	# Letreiros das lojas voltadas para este lado
	_shop_signs(layout, blk, s, sd)


## Cruzamento, ou a menos de um carro dele? Uma quadra comprida pode ter bocas de rua no meio do seu lado.
static func _in_junction(layout: CityLayout, p: Vector2) -> bool:
	return layout.streets.junctions.any(func(j: RoadNetwork.Junction) -> bool: return j.rect.grow(5.0).has_point(p))


static func _make_car(pos: Vector3, yaw: float) -> Dictionary:
	var roll := _rng.randf()
	var kind := "sedan"
	var color: String = CAR_COLORS[_rng.randi() % CAR_COLORS.size()]
	if roll < 0.14:
		kind = "taxi"
		color = TAXI_YELLOW
	elif roll < 0.21:
		kind = "van"
	elif roll < 0.3:
		kind = "picape"
	elif roll < 0.61:
		kind = "hatch"
	elif roll < 0.77:
		kind = "suv"
	return {"pos": pos, "yaw": yaw, "kind": kind, "color": Util.color(color), "seed": _rng.randf()}


static func _shop_signs(layout: CityLayout, blk: Dictionary, s: int, sd: Dictionary) -> void:
	var bit: int = [4, 2, 1, 8][s]
	var out: Vector2 = sd.out
	var yaw_out := CityLayout.yaw_from_dir(Vector3(out.x, 0, out.y))
	for li: int in layout.block_lots.get(int(blk.index), []):
		var lot := layout.lots[li]
		if not (int(lot.front) & bit) or lot.shop == "":
			continue
		var r: Rect2 = lot.rect
		var c := r.get_center()
		var edge := c
		match s:
			0:
				edge = Vector2(c.x, r.position.y)
			1:
				edge = Vector2(r.end.x, c.y)
			2:
				edge = Vector2(c.x, r.end.y)
			3:
				edge = Vector2(r.position.x, c.y)
		var width := r.size.x if s % 2 == 0 else r.size.y
		var colonial: bool = lot.style == MeshBuilder.STYLE_COLONIAL_COMMERCIAL or lot.style == MeshBuilder.STYLE_COLONIAL
		var h := (4.0 if colonial else 3.72) + float(lot.ground_y)
		if (lot.get("door", {}) as Dictionary).has("pos"):        # o letreiro fica em cima da porta
			var dp := Util.vec2(lot.door.pos)
			edge = Vector2(dp.x, edge.y) if s % 2 == 0 else Vector2(edge.x, dp.y)
		var p := edge + out * 0.12
		layout.signs.append({"text": lot.shop, "pos": Vector3(p.x, h, p.y), "yaw": yaw_out,
			"width": minf(width * 0.8, 9.0), "height": 0.75, "color": Color(1, 1, 1),
			"bg": lot.shop_color, "kind": "shop"})
		if not colonial and _rng.randf() < 0.45 and lot.get("awning", true):
			var ap := edge + out * 0.9
			layout.props.append({"type": "awning", "pos": Vector3(ap.x, float(lot.ground_y) + 3.0, ap.y),
				"yaw": yaw_out, "width": minf(width * 0.85, 10.0), "color": lot.shop_color})


## Por onde se anda em volta da quadra: no meio do que sobra da calçada entre as árvores e os prédios.
static func _walk_loop(layout: CityLayout, blk: Dictionary) -> void:
	var r: Rect2 = blk.rect
	var inset: Array = Array(blk.sw).map(func(sw: float) -> float: return clampf((TREE_LINE + sw) * 0.5, 1.5, 2.4))
	r = r.grow_individual(-inset[3], -inset[0], -inset[1], -inset[2])
	var y := layout.sidewalk_h
	var pts := PackedVector3Array([
		Vector3(r.position.x, y, r.position.y), Vector3(r.end.x, y, r.position.y),
		Vector3(r.end.x, y, r.end.y), Vector3(r.position.x, y, r.end.y)])
	var open := _open_loop(pts, layout.openings(blk.rect))
	if YardLayout.plan_of(blk).has("walk"):                  # só alguns lados têm calçada
		open = _some_sides(pts, String(YardLayout.plan_of(blk).walk))
		if open.is_empty():
			return
	layout.walk_loops.append({"points": pts if open.is_empty() else open, "closed": open.is_empty(), "district": blk.district, "block": int(blk.index),
		"width": clampf(float(Array(blk.sw).min()) - 2.2, 0.8, 1.4)})


## A volta da quadra aberta onde a boca de uma via a corta: de um lado da boca até o outro (vazia se nenhuma a corta).
static func _open_loop(pts: PackedVector3Array, holes: Array[Rect2]) -> PackedVector3Array:
	for hole in holes:
		var box := hole.grow(1.2)
		for i in 4:
			var a := pts[i]
			var b := pts[(i + 1) % 4]
			var d := (b - a).normalized()
			var from := INF
			var to := -INF
			for s in ceili(a.distance_to(b) * 4.0):
				var p := a + d * (s * 0.25)
				if box.has_point(Vector2(p.x, p.z)):
					from = minf(from, s * 0.25)
					to = maxf(to, s * 0.25)
			if from < to:
				return PackedVector3Array([a + d * to, pts[(i + 1) % 4], pts[(i + 2) % 4], pts[(i + 3) % 4], a, a + d * from])
	return PackedVector3Array()


## A calçada só nos lados `sides` ("sw"…), que têm de ser vizinhos.
static func _some_sides(pts: PackedVector3Array, sides: String) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 4:
		if sides.contains("nesw"[i]) and not sides.contains("nesw"[(i + 3) % 4]):
			out.append(pts[i])
			for k in 3:
				if not sides.contains("nesw"[(i + k) % 4]):
					break
				out.append(pts[(i + k + 1) % 4])
			break
	return out


## Onde uma via por trajeto chega à rua: faixa de pedestres, se há calçada dos dois lados, e nada parado na boca.
static func _way_ends(layout: CityLayout) -> void:
	for w in layout.ways:
		for s: float in [0.0, w.length]:
			var out := w.heading(s) * (-1.0 if s == 0.0 else 1.0)
			var right := Vector3(-out.z, 0.0, out.x)
			var c := w.at(s) - out * 2.3
			var sides := [c + right * (w.width * 0.5 + 1.5), c - right * (w.width * 0.5 + 1.5)]
			if sides.all(func(p: Vector3) -> bool: return bool(layout.block_at(p.x, p.z).get("city", false))):
				var size := Vector2(3.0, w.width - 0.8) if absf(out.x) > 0.5 else Vector2(w.width - 0.8, 3.0)
				layout.crossings.append({"rect": Rect2(Vector2(c.x, c.z) - size * 0.5, size), "stripes_along": "z" if absf(out.x) > 0.5 else "x"})
			var mouth := Rect2(c.x, c.z, 0.0, 0.0)
			for p: Vector3 in [w.at(s, -w.width * 0.5) - out * 9.0, w.at(s, w.width * 0.5) - out * 9.0, w.at(s, -w.width * 0.5) + out * 4.0, w.at(s, w.width * 0.5) + out * 4.0]:
				mouth = mouth.expand(Vector2(p.x, p.z))
			mouth = mouth.grow(0.8)
			for list: Array in [layout.lamps, layout.trees, layout.props, layout.cars]:
				for i in range(list.size() - 1, -1, -1):
					var p: Vector3 = list[i].pos
					if mouth.has_point(Vector2(p.x, p.z)) and list[i].get("type", "") not in ["traffic_light", "street_sign", "stop_sign"]:
						list.remove_at(i)


# --- Cruzamentos: faixas, semáforos, placas -----------------------------------------------------

## As faixas de uma esquina entram na vez da região mais nova que passa por ela.
static func _intersections(layout: CityLayout, region: int) -> void:
	var apart := layout.entries("unsigned").filter(func(it: Dictionary) -> bool: return not it.get("cross", true))
	for rd in layout.roads:
		if rd.kind != "intersection" or int(rd.region) > region:
			continue
		var r: Rect2 = rd.rect
		var c := r.get_center()
		var no_cross := apart.any(func(it: Dictionary) -> bool: return r.has_point(Vector2(it.at[0], it.at[1])))
		var names := {"x": "", "z": ""}
		for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			var half := r.size * 0.5
			var probe := c + d * (Vector2(half.x, half.y) * d.abs()).length() + d * 2.0
			var seg := layout.road_at(probe.x, probe.y)
			if seg.is_empty() or seg.kind != "segment":
				continue
			if seg.name != "":
				names[seg.axis] = seg.name
			if maxi(rd.region, seg.region) != region or no_cross and RoadNetwork.is_avenue(seg):
				continue
			# faixa de pedestre no início do segmento
			var band: Rect2
			if d.x != 0.0:
				var x0 := r.end.x + 0.8 if d.x > 0 else r.position.x - 3.8
				band = Rect2(x0, r.position.y + 0.4, 3.0, r.size.y - 0.8)
			else:
				var z0 := r.end.y + 0.8 if d.y > 0 else r.position.y - 3.8
				band = Rect2(r.position.x + 0.4, z0, r.size.x - 0.8, 3.0)
			layout.crossings.append({"rect": band, "stripes_along": "z" if d.x != 0.0 else "x"})
		# Placa azul de rua no canto nordeste
		var corner := Vector2(r.end.x + 0.6, r.position.y - 0.6)
		var blk := layout.block_at(corner.x, corner.y)
		if int(rd.region) == region and not blk.is_empty() and blk.city and (names.x != "" or names.z != ""):
			layout.props.append({"type": "street_sign", "pos": Vector3(corner.x, layout.sidewalk_h, corner.y),
				"yaw": 0.0, "name_x": names.x, "name_z": names.z})
	# Ruas que acabam numa avenida: a faixa atravessa a boca da rua; na orla, também a avenida, a leste dela
	for t in RoadNetwork.tees(layout):
		if int(t.mouth.region) != region:
			continue
		var m: Rect2 = t.mouth.rect
		var z0 := m.end.y - 3.8 if float(t.side) > 0.0 else m.position.y + 0.8
		layout.crossings.append({"rect": Rect2(m.position.x + 0.4, z0, m.size.x - 0.8, 3.0), "stripes_along": "x"})
		if (t.rect as Rect2).end.y < float(layout.coast.get("avenue_z", [INF])[0]):
			continue
		for strip: Dictionary in layout.avenue:
			var s: Rect2 = strip.rect
			if strip.kind == "segment":
				layout.crossings.append({"rect": Rect2(m.end.x + 0.8, s.position.y + 0.4, 3.0, s.size.y - 0.8), "stripes_along": "z"})
	_signals(layout, region)


## Semáforos: um poste para cada sentido que chega a um cruzamento com avenida, na calçada da direita de quem
## chega. Nas vias largas o poste tem braço sobre a pista. Quem acende é TrafficLights. Sem sinal, a rua tem placa de pare.
static func _signals(layout: CityLayout, region: int) -> void:
	for j in layout.streets.junctions:
		if not (j.lights or j.stop_sign) or layout.region_at(j.center.x, j.center.z).index != region:
			continue
		for l in j.into:
			if l.index != l.count - 1 or j.stop_sign and l.group == 0:
				continue
			var right := Vector3(-l.end_dir.z, 0, l.end_dir.x)
			var curb := RoadNetwork.width_of(l.road) * 0.5 - RoadNetwork.lane_offsets(l.road)[l.index]
			var p := l.pts[l.pts.size() - 1] + right * (curb + 0.55) + l.end_dir * 0.7
			if j.stop_sign:
				layout.props.append({"type": "stop_sign", "pos": Vector3(p.x, layout.sidewalk_h, p.z), "yaw": CityLayout.yaw_from_dir(-l.end_dir)})
				continue
			layout.props.append({"type": "traffic_light", "pos": Vector3(p.x, layout.sidewalk_h, p.z),
				"yaw": CityLayout.yaw_from_dir(-l.end_dir), "arm": 0.0 if l.count == 1 else curb + 1.6, "junction": j.id, "group": l.group})


# --- Quadras especiais ----------------------------------------------------------------------------

static func _base_block(layout: CityLayout, blk: Dictionary) -> void:
	var inner: Rect2 = blk.inner
	var y := layout.sidewalk_h
	var bld := Rect2(inner.position.x + 3.0, inner.position.y + 1.0, inner.size.x - 6.0, 18.0)
	layout.add_lot({
		"rect": bld, "front": 1, "district": blk.district, "block": int(blk.index), "ground_y": y,
		"seed": 42.0, "roof": "flat", "roof_color": Color(0.58, 0.57, 0.55), "special_id": "base_predio",
		"interior": "", "shop": "", "shop_color": Color.WHITE, "floors": 3,
		"style": MeshBuilder.STYLE_INSTITUTIONAL, "height": 3 * 3.5 + 0.8, "color": Util.color("#D9D4C5"),
	})
	# Muro com portão ao sul
	var gate_c := -245.0 if inner.has_point(Vector2(-245.0, inner.get_center().y)) else inner.get_center().x
	var gate_w := 9.0
	var x0 := inner.position.x
	var x1 := inner.end.x
	var z0 := inner.position.y
	var z1 := inner.end.y
	var wh := 2.8
	var segs := [
		[Vector2(x0, z0), Vector2(x1, z0), Vector2(0, -1)],
		[Vector2(x1, z0), Vector2(x1, z1), Vector2(1, 0)],
		[Vector2(x0, z1), Vector2(x0, z0), Vector2(-1, 0)],
		[Vector2(x1, z1), Vector2(gate_c + gate_w * 0.5, z1), Vector2(0, 1)],
		[Vector2(gate_c - gate_w * 0.5, z1), Vector2(x0, z1), Vector2(0, 1)],
	]
	for sg: Array in segs:
		layout.walls.append({"a": sg[0], "b": sg[1], "y0": y - 0.2, "y1": y + wh, "kind": "muro_base", "normal": sg[2]})
	layout.props.append({"type": "gate", "pos": Vector3(gate_c, y, z1), "yaw": 0.0, "width": gate_w})
	layout.props.append({"type": "guard_booth", "pos": Vector3(gate_c + gate_w * 0.5 + 2.2, y, z1 - 2.2), "yaw": 0.0})
	layout.signs.append({"text": "GRUPAMENTO CARCARÁ", "pos": Vector3(gate_c, y + 4.3, z1 + 0.2), "yaw": PI,
		"width": 8.5, "height": 1.0, "color": Color(1, 0.86, 0.2), "bg": Color(0.08, 0.1, 0.14), "kind": "special"})
	layout.signs.append({"text": "GRUPAMENTO DE OPERAÇÕES URBANAS CARCARÁ", "pos": Vector3(bld.get_center().x, y + 8.6, bld.end.y + 0.15),
		"yaw": PI, "width": 22.0, "height": 1.1, "color": Color(0.1, 0.12, 0.16), "bg": Color(0.95, 0.93, 0.86), "kind": "special"})
	# Viaturas no pátio
	for k in 4:
		var p := Vector3(x0 + 7.0 + k * 4.2, 0.0, z0 + 24.5)
		layout.cars.append({"pos": p + Vector3(0, y, 0), "yaw": PI, "kind": "viatura", "color": Color(0.95, 0.95, 0.95), "seed": float(k),
			"id": "viatura_base_%d" % (k + 1), "drive": true})
	layout.cars.append({"pos": Vector3(x1 - 9.0, y, z1 - 14.0), "yaw": deg_to_rad(-100.0), "kind": "viatura",
		"color": Color(0.95, 0.95, 0.95), "seed": 7.0, "id": "viatura_base_5", "drive": true})
	for k in 2:
		layout.props.append({"type": "flagpole", "pos": Vector3(bld.get_center().x - 16.0 + k * 32.0, y, bld.end.y + 4.0),
			"yaw": 0.0, "color": [Color(0.13, 0.45, 0.25), Color(0.96, 0.72, 0.04)][k]})
	layout.props.append({"type": "bench", "pos": Vector3(x1 - 4.0, y, z0 + 22.0), "yaw": -PI * 0.5})
	# Refletores junto ao muro e ao prédio, virados para o pátio
	for spot: Array in [[Vector2(x0 + 11.0, bld.end.y + 0.7), Vector2(0, 1)], [Vector2(gate_c, bld.end.y + 0.7), Vector2(0, 1)],
			[Vector2(x1 - 11.0, bld.end.y + 0.7), Vector2(0, 1)],
			[Vector2(x0 + 0.9, z0 + 36.0), Vector2(1, 0)], [Vector2(x0 + 0.9, z0 + 58.0), Vector2(1, 0)],
			[Vector2(x1 - 0.9, z0 + 34.0), Vector2(-1, 0)], [Vector2(x1 - 0.9, z0 + 56.0), Vector2(-1, 0)],
			[Vector2(gate_c - 15.0, z1 - 0.9), Vector2(0, -1)], [Vector2(gate_c + 15.0, z1 - 0.9), Vector2(0, -1)]]:
		layout.lamps.append(yard_lamp(Vector3(spot[0].x, y, spot[0].y), Vector3(spot[1].x, 0.0, spot[1].y)))


## Refletor de pátio em `at`, com a lâmpada para o lado de `to` (para dentro).
static func yard_lamp(at: Vector3, to: Vector3) -> Dictionary:
	return {"pos": at, "yaw": CityLayout.yaw_from_dir(to), "type": "yard", "head": at + to * 0.9 + Vector3(0.0, 6.9, 0.0)}


static func _praca_block(layout: CityLayout, blk: Dictionary) -> void:
	var inner: Rect2 = blk.inner
	var y := layout.sidewalk_h
	var c := inner.get_center()
	# Igreja ao norte
	var church_name: String = blk.get("church", "")
	if church_name != "":
		var cr := Rect2(c.x - 11.0, inner.position.y + 2.0, 22.0, 30.0)
		layout.props.append({"type": "church", "pos": Vector3(cr.get_center().x, y, cr.get_center().y), "yaw": 0.0,
			"rect": cr, "name": church_name})
		layout.add_lot({
			"rect": cr, "front": 1, "district": blk.district, "block": int(blk.index), "ground_y": y,
			"seed": 7.0, "roof": "none", "roof_color": Color.WHITE, "special_id": "igreja", "interior": "",
			"shop": "", "shop_color": Color.WHITE, "floors": 0, "style": -1, "height": 18.0, "color": Color.WHITE,
			"collision_only": true,
		})
	# Chafariz central e palmeiras imperiais em alamedas
	var fc := Vector2(c.x, inner.position.y + inner.size.y * 0.68)
	layout.props.append({"type": "fountain", "pos": Vector3(fc.x, y, fc.y), "yaw": 0.0})
	for row in 2:
		var px := inner.position.x + 6.0 if row == 0 else inner.end.x - 6.0
		var pz := inner.position.y + 38.0
		while pz < inner.end.y - 3.0:
			layout.trees.append({"pos": Vector3(px, y, pz), "type": "palmeira_imperial", "scale": _rng.randf_range(0.92, 1.08), "yaw": _rng.randf() * TAU})
			pz += 9.0
	# Bancos ao redor do chafariz, com frequentadores
	for k in 8:
		var a := TAU * float(k) / 8.0 + 0.2
		var p := fc + Vector2(cos(a), sin(a)) * 9.5
		var to_c := (fc - p).normalized()
		var yaw := CityLayout.yaw_from_dir(Vector3(to_c.x, 0, to_c.y))
		layout.props.append({"type": "bench", "pos": Vector3(p.x, y, p.y), "yaw": yaw})
		if k % 3 == 0:
			layout.ambient_spots.append({"pos": Vector3(p.x, y, p.y), "yaw": yaw, "pose": "sit", "district": blk.district})
	for k in 6:
		var a := TAU * float(k) / 6.0
		var p := fc + Vector2(cos(a), sin(a)) * 14.0
		layout.lamps.append({"pos": Vector3(p.x, y, p.y), "yaw": 0.0, "type": "colonial",
			"head": Vector3(p.x, y + 4.1, p.y)})
	layout.props.append({"type": "banca", "pos": Vector3(inner.end.x - 4.0, y, inner.end.y - 3.0), "yaw": 0.0})


static func _largo_block(layout: CityLayout, blk: Dictionary) -> void:
	var inner: Rect2 = blk.inner
	var y := layout.sidewalk_h
	var c := inner.get_center()
	# Bar com mesas de plástico (boemia) e árvores
	var bar := Rect2(inner.position.x + 2.0, inner.position.y + 2.0, 16.0, 12.0)
	layout.add_lot({
		"rect": bar, "front": 1 | 2, "district": blk.district, "block": int(blk.index), "ground_y": y,
		"seed": 13.0, "roof": "hip", "roof_color": Color(0.62, 0.3, 0.18), "special_id": "bar_arcos", "interior": "",
		"shop": "BAR DOS ARCOS", "shop_color": Util.color("#B3261E"), "floors": 2,
		"style": MeshBuilder.STYLE_COLONIAL_COMMERCIAL, "height": 4.6 + 4.0 + 1.0, "color": Util.color("#E8C872"),
	})
	layout.signs.append({"text": "BAR DOS ARCOS", "pos": Vector3(bar.get_center().x, y + 4.0, bar.end.y + 0.12), "yaw": PI,
		"width": 7.0, "height": 0.8, "color": Color(1, 0.95, 0.85), "bg": Util.color("#B3261E"), "kind": "shop"})
	for k in 6:
		var p := Vector2(bar.position.x + 2.0 + (k % 3) * 4.5, bar.end.y + 3.0 + floorf(k / 3.0) * 3.6)
		layout.props.append({"type": "bar_table", "pos": Vector3(p.x, y, p.y), "yaw": _rng.randf() * TAU})
		if k % 2 == 0:
			layout.ambient_spots.append({"pos": Vector3(p.x + 0.75, y, p.y), "yaw": PI * 0.5, "pose": "sit", "district": blk.district})
	for k in 7:
		var p := Vector2(inner.position.x + 26.0 + k * 9.0, inner.end.y - 6.0)
		if p.x > inner.end.x - 3.0:
			break
		layout.trees.append({"pos": Vector3(p.x, y, p.y), "type": "oiti", "scale": _rng.randf_range(0.9, 1.15), "yaw": _rng.randf() * TAU})
		layout.props.append({"type": "bench", "pos": Vector3(p.x + 3.5, y, p.y - 2.0), "yaw": 0.0})
	for k in 4:
		var p := c + Vector2(-18.0 + k * 12.0, 6.0)
		layout.lamps.append({"pos": Vector3(p.x, y, p.y), "yaw": 0.0, "type": "colonial", "head": Vector3(p.x, y + 4.1, p.y)})


# --- Orla ---------------------------------------------------------------------------------------------

static func _coast(layout: CityLayout) -> void:
	var co := layout.coast
	if co.is_empty():
		return
	var xr: Array = co.get("x_range", [-600, 600])
	var x0 := float(xr[0])
	var x1 := float(xr[1])
	var mz: Array = co.get("median_z", [205, 211])
	var cz: Array = co.get("calcadao_z", [220, 230])
	var y := layout.sidewalk_h
	var med_c := (float(mz[0]) + float(mz[1])) * 0.5
	var cal_edge := float(cz[1])
	var postos: Array = co.get("postos", [])
	var kiosks: Array = co.get("kiosks", [])
	# Postes duplos no canteiro central
	var x := x0 + 18.0
	while x < x1 - 6.0:
		var lx := x
		while layout.is_carriageway(lx - 1.0, med_c) or layout.is_carriageway(lx + 1.0, med_c):
			lx += 1.5
		if lx < x1 - 4.0:
			layout.lamps.append({"pos": Vector3(lx, y, med_c), "yaw": 0.0, "type": "avenue",
				"head": Vector3(lx, y + 9.5, med_c - 2.4), "head2": Vector3(lx, y + 9.5, med_c + 2.4)})
		x += 30.0
	# Postes da orla e coqueiros na borda do calçadão
	x = x0 + 10.0
	while x < x1:
		layout.lamps.append({"pos": Vector3(x, y, float(cz[0]) + 0.8), "yaw": PI, "type": "beach",
			"head": Vector3(x, y + 8.0, float(cz[0]) + 2.4)})
		x += 42.0
	x = x0 + 4.0
	while x < x1 + 30.0:
		var near_kiosk := false
		for k: Dictionary in kiosks:
			if absf(float(k.x) - x) < 9.0:
				near_kiosk = true
		if not near_kiosk:
			layout.trees.append({"pos": Vector3(x + _rng.randf_range(-1.5, 1.5), y, cal_edge - 1.2), "type": "coqueiro",
				"scale": _rng.randf_range(0.85, 1.15), "yaw": _rng.randf() * TAU})
		x += _rng.randf_range(15.0, 21.0)
	# Bancos voltados para o mar
	x = x0 + 25.0
	while x < x1:
		layout.props.append({"type": "bench", "pos": Vector3(x, y, cal_edge - 2.6), "yaw": PI})
		if _rng.randf() < 0.3:
			layout.ambient_spots.append({"pos": Vector3(x, y, cal_edge - 2.6), "yaw": PI, "pose": "sit", "district": "praia"})
		x += 44.0
	# Quiosques sobre a areia
	for k: Dictionary in kiosks:
		var kx := float(k.x)
		var kz := cal_edge + 3.8
		layout.props.append({"type": "kiosk", "pos": Vector3(kx, layout.terrain.height(kx, kz), kz), "yaw": 0.0, "name": k.get("name", "")})
		for t in 4:
			var tp := Vector2(kx - 6.0 + t * 4.0, kz + 5.5)
			layout.props.append({"type": "bar_table", "pos": Vector3(tp.x, layout.terrain.height(tp.x, tp.y), tp.y), "yaw": _rng.randf() * TAU})
	# Postos de salva-vidas, barracas e redes de vôlei
	for pd: Dictionary in postos:
		var px := float(pd.x)
		var pz := cal_edge + 15.0
		layout.props.append({"type": "lifeguard", "pos": Vector3(px, layout.terrain.height(px, pz), pz), "yaw": PI, "label": pd.get("label", "")})
		for i in 26:
			var bx := px + _rng.randf_range(-48.0, 48.0)
			var bz := cal_edge + _rng.randf_range(24.0, 46.0)
			if bz > layout.terrain.shore_z(bx) - 8.0:
				continue
			var col := Color.from_hsv(_rng.randf(), _rng.randf_range(0.55, 0.9), _rng.randf_range(0.75, 0.95))
			layout.props.append({"type": "umbrella", "pos": Vector3(bx, layout.terrain.height(bx, bz), bz), "yaw": _rng.randf() * TAU, "color": col})
			if _rng.randf() < 0.35:
				var sp := Vector3(bx + 1.2, layout.terrain.height(bx + 1.2, bz + 0.6), bz + 0.6)
				layout.ambient_spots.append({"pos": sp, "yaw": PI + _rng.randf_range(-0.6, 0.6), "pose": "sit_floor", "district": "praia"})
		var nx := px + 70.0
		var nz := cal_edge + 32.0
		layout.props.append({"type": "volley_net", "pos": Vector3(nx, layout.terrain.height(nx, nz), nz), "yaw": PI * 0.5})
	# Caminho de pedestres ao longo do calçadão
	var line := PackedVector3Array([Vector3(x0 + 20.0, y, 225.0), Vector3(x1 - 10.0, y, 225.0)])
	layout.walk_loops.append({"points": line, "closed": false, "district": "praia", "width": 8.0})
	var line2 := PackedVector3Array([Vector3(x0 + 20.0, y, 193.0), Vector3(x1 - 10.0, y, 193.0)])
	layout.walk_loops.append({"points": line2, "closed": false, "district": "princesa", "width": 3.0})


## Ninguém estaciona em cima dos carros que têm lugar marcado no mapa.
static func _clear_fixed_cars(layout: CityLayout) -> void:
	var fixed := layout.cars.filter(func(c: Dictionary) -> bool: return c.has("id"))
	layout.cars = layout.cars.filter(func(c: Dictionary) -> bool:
		return c.has("id") or not fixed.any(func(o: Dictionary) -> bool: return (o.pos as Vector3).distance_to(c.pos) < 6.0))


static func _fixed_props(layout: CityLayout, reg: CityLayout.Region) -> void:
	for pd: Dictionary in reg.data.get("props_fixed", []):
		var v := Util.vec2(pd.get("pos", [0, 0]))
		var p := pd.duplicate()
		var h := layout.surface_height(v.x, v.y)
		if pd.get("type", "") in ["viatura", "carro"]:      # "carro": o de um personagem ("kind", "paint" e "plate")
			var road := layout.road_at(v.x, v.y)
			h = 0.0 if not road.is_empty() else h
			var car := {"pos": Vector3(v.x, h, v.y), "yaw": deg_to_rad(float(pd.get("yaw", 0.0))),
				"kind": String(pd.get("kind", "viatura")), "color": Color(0.95, 0.95, 0.95), "seed": 3.0, "id": pd.get("id", ""),
				"hidden": bool(pd.get("hidden", false)), "drive": bool(pd.get("drive", false)), "locked": pd.get("locked", "")}
			if pd.has("paint"):
				car.color = Color(VehicleCatalog.PAINTS[VehicleCatalog.PAINT_NAMES.find(String(pd.paint))])
			if pd.has("plate"):
				car.plate = VehicleCatalog.plate_index(String(pd.plate))
			layout.cars.append(car)
			continue
		p.pos = Vector3(v.x, h, v.y)
		p.yaw = deg_to_rad(float(pd.get("yaw", 0.0)))
		layout.props.append(p)
		if pd.has("name") and pd.type == "banca":
			layout.signs.append({"text": pd.name, "pos": Vector3(v.x, h + 2.55, v.y + 0.86), "yaw": PI,
				"width": 2.4, "height": 0.4, "color": Color(1, 1, 1), "bg": Util.color("#1F6E43"), "kind": "shop"})
