class_name StreetGrid
extends RefCounted
## As grades de ruas de uma região ("grids"): linhas em x e em z, os cruzamentos entre elas e as quadras que ficam no
## meio. Cada linha tem nome e pode ter largura ("wide"), mão ("flow") e trechos ("spans") próprios; quadras vizinhas
## podem virar uma só ("merge") ou não existir ("skip_blocks"). Rua não sobe morro: acaba nele, a não ser que a grade
## abra caminho ("cut").


static func add(l: CityLayout, g: Dictionary, reg: CityLayout.Region) -> void:
	var gid: String = g.get("id", "grid")
	var style: String = g.get("style", "zona_sul")
	var district: String = g.get("district", "")
	var xs: Array = g.get("xs", [])
	var zs: Array = g.get("zs", [])
	var rw := float(g.get("road_width", 9.0))
	var sw := float(g.get("sidewalk", 3.0))
	var wide: Dictionary = g.get("wide", {})
	var skip_x: Array = g.get("skip_x_lines", [])
	var skip_z: Array = g.get("skip_z_lines", [])
	var x_names: Array = g.get("x_names", [])
	var z_names: Array = g.get("z_names", [])
	var south_edge := float(g.get("south_edge", zs[zs.size() - 1]))
	var south_sw := float(g.get("south_sidewalk", sw))
	var has_south := south_edge > float(zs[zs.size() - 1]) + 0.1
	var flow: Dictionary = g.get("flow", {})          # mão das ruas: "x:-560": "s", "z:26": "e"
	var spans: Dictionary = g.get("spans", {})        # rua que só existe em parte da grade: "x:816": [[-600, -540], [-480, -300]]
	var cut := bool(g.get("cut", false))              # abre caminho no morro, em vez de parar nele
	var before := l.roads.size()

	var wxs: Array[float] = []
	for x: Variant in xs:
		wxs.append(float(wide.get("x:%d" % int(x), rw)))
	var wzs: Array[float] = []
	for z: Variant in zs:
		wzs.append(float(wide.get("z:%d" % int(z), rw)))
	var zb: Array[float] = []
	for z: Variant in zs:
		zb.append(float(z))
	if has_south:
		zb.append(south_edge)

	# Ruas no sentido x (em cada linha z)
	for j in zs.size():
		if skip_z.has(zs[j]):
			continue
		var zc := float(zs[j])
		var i := 0
		while i < xs.size() - 1:
			var next := _next_line(spans, "x", xs, i, zc)
			var x0 := float(xs[i]) + wxs[i] * 0.5
			var x1 := float(xs[next]) - wxs[next] * 0.5
			i = next
			if _spans_over(spans, "z", zs[j], (x0 + x1) * 0.5):
				_road(l, Rect2(x0, zc - wzs[j] * 0.5, x1 - x0, wzs[j]), "x",
					z_names[j] if j < z_names.size() else "", wzs[j], district, gid, "segment", _flow_of(flow, "z", zs[j], wzs[j], j), reg, cut)
	# Ruas no sentido z (em cada linha x)
	for i in xs.size():
		if skip_x.has(xs[i]):
			continue
		var xc := float(xs[i])
		var r := 0
		while r < zb.size() - 1:
			var next := _next_line(spans, "z", zb, r, xc)
			var z0 := zb[r] + wzs[r] * 0.5
			var z1 := zb[next] - (wzs[next] * 0.5 if next < zs.size() else 0.0)
			r = next
			if _spans_over(spans, "x", xs[i], (z0 + z1) * 0.5):
				_road(l, Rect2(xc - wxs[i] * 0.5, z0, wxs[i], z1 - z0), "z",
					x_names[i] if i < x_names.size() else "", wxs[i], district, gid, "segment", _flow_of(flow, "x", xs[i], wxs[i], i), reg, cut)
	# Cruzamentos
	for i in xs.size():
		if skip_x.has(xs[i]):
			continue
		for j in zs.size():
			if skip_z.has(zs[j]):
				continue
			var r := Rect2(float(xs[i]) - wxs[i] * 0.5, float(zs[j]) - wzs[j] * 0.5, wxs[i], wzs[j])
			if _spans_over(spans, "x", xs[i], float(zs[j])) and _spans_over(spans, "z", zs[j], float(xs[i])):
				_road(l, r, "", "", maxf(wxs[i], wzs[j]), district, gid, "intersection", 0, reg, cut)
	for i in range(before, l.roads.size()):            # faixas e vagas fora do comum: {"lanes": [-2.2, 2.2], "parks": true}
		l.roads[i].merge(g.get("road", {}))
	# Quadras
	var merged := {}                                   # quadras que viram uma só: índice em "merge" → a primeira delas
	var skip_blocks: Array = g.get("skip_blocks", [])
	for i in xs.size() - 1:
		for r in zb.size() - 1:
			var x0 := float(xs[i]) + wxs[i] * 0.5
			var x1 := float(xs[i + 1]) - wxs[i + 1] * 0.5
			var z0 := zb[r] + wzs[r] * 0.5
			var at_south := r + 1 >= zs.size()
			var z1 := zb[r + 1] - (0.0 if at_south else wzs[r + 1] * 0.5)
			var rect := Rect2(x0, z0, x1 - x0, z1 - z0)
			if skip_blocks.any(func(p: Array) -> bool: return rect.has_point(Util.vec2(p))):
				continue
			var whole := -1
			for k in (g.get("merge", []) as Array).size():
				if l.rect_from(g.merge[k]).has_point(rect.get_center()):
					whole = k
			if whole >= 0 and merged.has(whole):
				_grow(l, merged[whole], rect)
				continue
			if whole >= 0:
				merged[whole] = l.blocks.size()
			var sws := [sw, sw, south_sw if at_south else sw, sw]  # n, e, s, w
			var inner := Rect2(x0 + sws[3], z0 + sws[0], rect.size.x - sws[1] - sws[3], rect.size.y - sws[0] - sws[2])
			var blk := {
				"rect": rect, "inner": inner, "sw": sws, "district": district, "style": style,
				"grid": gid, "ix": i, "iz": r, "beachfront": at_south, "special": "", "special_id": "",
				"name": "", "city": cut or _is_flat(l, rect, inner), "region": reg.index,
				"street_names": [z_names[r] if r < z_names.size() else "",
					x_names[i + 1] if i + 1 < x_names.size() else "",
					(z_names[r + 1] if r + 1 < z_names.size() else l.coast.get("avenue_name", "")),
					x_names[i] if i < x_names.size() else ""],
			}
			var reach := l.rect_from(g.merge[whole]) if whole >= 0 else rect
			for sb: Dictionary in reg.data.get("special_blocks", []):
				var at := Util.vec2(sb.get("at", [0, 0]))
				if reach.has_point(at):
					blk.special = sb.get("type", "")
					blk.special_id = sb.get("id", "")
					blk.name = sb.get("name", "")
					blk.church = sb.get("church", "")
					blk.plan = sb.get("plan", "")
					blk.city = true
			l.blocks.append(blk)
			l.register(l.block_buckets, rect, l.blocks.size() - 1)


## Junta mais um pedaço a uma quadra que ocupa várias casas da grade.
static func _grow(l: CityLayout, bi: int, rect: Rect2) -> void:
	var blk := l.blocks[bi]
	var whole := (blk.rect as Rect2).merge(rect)
	blk.rect = whole
	blk.inner = whole.grow_individual(-float(blk.sw[3]), -float(blk.sw[0]), -float(blk.sw[1]), -float(blk.sw[2]))
	l.register(l.block_buckets, whole, bi)


## A rua "x:816" (ou "z:-420") passa pela altura `at` da outra direção? Sem nada em "spans", passa pela grade toda.
static func _spans_over(spans: Dictionary, axis: String, line: Variant, at: float) -> bool:
	var runs: Variant = spans.get("%s:%d" % [axis, int(line)])
	return runs == null or (runs as Array).any(func(r: Array) -> bool: return at >= float(r[0]) - 0.1 and at <= float(r[1]) + 0.1)


## A linha onde acaba o trecho de rua que sai da linha `from`: a seguinte, ou uma mais adiante se a seguinte não chega ali.
static func _next_line(spans: Dictionary, axis: String, lines: Array, from: int, at: float) -> int:
	var k := from + 1
	while k < lines.size() - 1 and not _spans_over(spans, axis, lines[k], at):
		k += 1
	return k


## Sentido de uma rua (+1 leste ou sul, −1 oeste ou norte; 0 = mão dupla). Sem indicação no mapa, as estreitas alternam e
## as largas têm mão dupla.
static func _flow_of(flow: Dictionary, axis: String, at: Variant, width: float, index: int) -> int:
	var way := String(flow.get("%s:%d" % [axis, int(at)], ""))
	if way != "":
		return 1 if way in ["s", "e"] else -1
	if width >= RoadNetwork.NARROW:
		return 0
	return 1 if index % 2 == 0 else -1


## Registra um trecho de rua ou um cruzamento, se o morro deixar (`cut`: abre caminho nele). O que já existe não se repete, e o
## trecho onde uma via por trajeto desemboca ("joins" da região) é partido por um cruzamento.
static func _road(l: CityLayout, rect: Rect2, axis: String, road_name: String, width: float, district: String,
		gid: String, kind: String, oneway: int, reg: CityLayout.Region, cut: bool) -> void:
	if rect.size.x <= 0.1 or rect.size.y <= 0.1:
		return
	if not cut and highest(l, rect, 8.0) >= l.hill_limit:
		return
	var c := rect.get_center()
	if reg.index > 0 and (l.road_at(c.x, c.y).get("rect", Rect2()) as Rect2).is_equal_approx(rect):
		return
	if kind == "segment":
		for join: Array in reg.data.get("joins", []):
			var j := l.rect_from(join)
			if rect.grow(0.1).encloses(j):
				var before := Rect2(rect.position, Vector2(j.position.x - rect.position.x, rect.size.y) if axis == "x" else
					Vector2(rect.size.x, j.position.y - rect.position.y))
				var after := Rect2(Vector2(j.end.x, rect.position.y), Vector2(rect.end.x - j.end.x, rect.size.y)) if axis == "x" else \
					Rect2(Vector2(rect.position.x, j.end.y), Vector2(rect.size.x, rect.end.y - j.end.y))
				for part: Rect2 in [before, after]:
					_road(l, part, axis, road_name, width, district, gid, kind, oneway, reg, cut)
				_road(l, j, "", "", width, district, gid, "intersection", 0, reg, cut)
				return
	var rd := {"rect": rect, "axis": axis, "name": road_name, "width": width, "district": district, "grid": gid, "kind": kind,
		"region": reg.index}
	if oneway != 0:
		rd.oneway = float(oneway)
	l.roads.append(rd)
	l.register(l.road_buckets, rect, l.roads.size() - 1)


static func _is_flat(l: CityLayout, rect: Rect2, inner: Rect2) -> bool:
	if l.terrain.hill_height(rect.get_center().x, rect.get_center().y) >= 2.0:
		return false
	var ok := 0
	for fx: float in [0.04, 0.5, 0.96]:
		for fz: float in [0.04, 0.5, 0.96]:
			var p := inner.position + inner.size * Vector2(fx, fz)
			if l.terrain.hill_height(p.x, p.y) < l.hill_limit:
				ok += 1
	return ok >= 6


static func highest(l: CityLayout, r: Rect2, step: float) -> float:
	var nx := maxi(1, ceili(r.size.x / step))
	var nz := maxi(1, ceili(r.size.y / step))
	var m := 0.0
	for ix in nx + 1:
		for iz in nz + 1:
			var p := r.position + r.size * Vector2(float(ix) / nx, float(iz) / nz)
			m = maxf(m, l.terrain.hill_height(p.x, p.y))
	return m
