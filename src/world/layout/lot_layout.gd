class_name LotLayout
extends RefCounted
## Parte as quadras em lotes: fachadas para as quatro ruas, tamanho, estilo, altura, cor e loja de cada prédio, sorteados
## com a semente da região. Os lotes com lugar marcado no mapa ("special_lots") entram antes e os outros se ajeitam em
## volta.


static func populate(l: CityLayout) -> void:
	for reg in l.regions:
		l.rng.seed = reg.seed_value
		reg.lots.x = l.lots.size()
		for bi in range(reg.blocks.x, reg.blocks.y):
			var blk := l.blocks[bi]
			if blk.special == "plano":
				PlanLayout.lots(l, bi, blk)
			if not blk.city or (blk.special != "" and blk.special != "patio"):
				continue
			var first := l.lots.size()
			_subdivide(l, bi, blk)
			if blk.special == "patio":
				# os lotes são sorteados e descartados: assim o resto da cidade continua igual
				_drop(l, bi, first)
		reg.lots.y = l.lots.size()
	# Lotes especiais fora de quadras (ex.: favela) entram direto
	for id: String in l.special_lots:
		var sl: Dictionary = l.special_lots[id]
		if sl.get("kind", "") == "favela":
			continue
		var found := false
		for lot in l.lots:
			if lot.get("special_id", "") == id:
				found = true
		if not found:
			push_warning("CityLayout: lote especial %s não coube em nenhuma quadra" % id)


static func _drop(l: CityLayout, bi: int, first: int) -> void:
	l.lots.resize(first)
	l.block_lots.erase(bi)
	for k: Vector2i in l.lot_buckets:
		var arr: PackedInt32Array = l.lot_buckets[k]
		while not arr.is_empty() and arr[arr.size() - 1] >= first:
			arr.remove_at(arr.size() - 1)
		l.lot_buckets[k] = arr


static func _style_params(style: String) -> Dictionary:
	if style == "colonial":
		return {"dmin": 12.0, "dmax": 18.0, "fmin": 8.0, "fmax": 14.0}
	return {"dmin": 18.0, "dmax": 24.0, "fmin": 12.0, "fmax": 22.0}


static func _subdivide(l: CityLayout, bi: int, blk: Dictionary) -> void:
	var inner: Rect2 = blk.inner
	var style: String = blk.style
	var p := _style_params(style)
	var dn := l.rng.randf_range(p.dmin, p.dmax)
	var ds := l.rng.randf_range(p.dmin, p.dmax)
	if blk.beachfront:
		ds = l.rng.randf_range(22.0, 26.0)
	if inner.size.y < dn + ds + 4.0:
		dn = inner.size.y * 0.5
		ds = inner.size.y * 0.5
	var holes: Array[Rect2] = []
	var specials: Array[Dictionary] = []
	for id: String in l.special_lots:
		var sl: Dictionary = l.special_lots[id]
		if sl.get("kind", "") == "favela":
			continue
		var r := l.rect_from(sl.rect)
		if inner.grow(0.5).encloses(r):
			holes.append(r)
			specials.append(sl)
			if r.end.y >= inner.end.y - 0.5:
				ds = inner.end.y - r.position.y
			elif r.position.y <= inner.position.y + 0.5:
				dn = r.end.y - inner.position.y
	for i in specials.size():
		_special(l, bi, specials[i], holes[i])

	var x0 := inner.position.x
	var x1 := inner.end.x
	var z0 := inner.position.y
	var z1 := inner.end.y
	_strip(l, bi, blk, Rect2(x0, z1 - ds, x1 - x0, ds), "x", 1, holes, p)
	_strip(l, bi, blk, Rect2(x0, z0, x1 - x0, dn), "x", 4, holes, p)
	var mid := z1 - ds - (z0 + dn)
	if mid > 6.0:
		var dw := minf(l.rng.randf_range(p.dmin, p.dmax), inner.size.x * 0.5)
		var de := minf(l.rng.randf_range(p.dmin, p.dmax), inner.size.x * 0.5)
		_strip(l, bi, blk, Rect2(x0, z0 + dn, dw, mid), "z", 8, holes, p)
		_strip(l, bi, blk, Rect2(x1 - de, z0 + dn, de, mid), "z", 2, holes, p)


static func _strip(l: CityLayout, bi: int, blk: Dictionary, strip: Rect2, axis: String, front: int,
		holes: Array[Rect2], p: Dictionary) -> void:
	var a0 := strip.position.x if axis == "x" else strip.position.y
	var a1 := strip.end.x if axis == "x" else strip.end.y
	var intervals: Array[Vector2] = [Vector2(a0, a1)]
	for h in holes:
		if not h.intersects(strip.grow(-0.2)):
			continue
		var h0 := h.position.x if axis == "x" else h.position.y
		var h1 := h.end.x if axis == "x" else h.end.y
		var next: Array[Vector2] = []
		for iv in intervals:
			if h1 <= iv.x or h0 >= iv.y:
				next.append(iv)
				continue
			if h0 - iv.x > 0.5:
				next.append(Vector2(iv.x, h0))
			if iv.y - h1 > 0.5:
				next.append(Vector2(h1, iv.y))
		intervals = next
	for iv in intervals:
		var length := iv.y - iv.x
		if length < 3.0:
			continue
		var n := maxi(1, roundi(length / l.rng.randf_range(p.fmin, p.fmax)))
		var cuts: Array[float] = [iv.x]
		for k in range(1, n):
			var base := iv.x + length * float(k) / n
			cuts.append(base + l.rng.randf_range(-0.15, 0.15) * length / n)
		cuts.append(iv.y)
		for k in n:
			var r: Rect2
			if axis == "x":
				r = Rect2(cuts[k], strip.position.y, cuts[k + 1] - cuts[k], strip.size.y)
			else:
				r = Rect2(strip.position.x, cuts[k], strip.size.x, cuts[k + 1] - cuts[k])
			var f := front
			var inner: Rect2 = blk.inner
			if absf(r.position.x - inner.position.x) < 0.3:
				f |= 8
			if absf(r.end.x - inner.end.x) < 0.3:
				f |= 2
			if absf(r.position.y - inner.position.y) < 0.3:
				f |= 4
			if absf(r.end.y - inner.end.y) < 0.3:
				f |= 1
			_common(l, bi, blk, r, f)


static func _common(l: CityLayout, bi: int, blk: Dictionary, r: Rect2, front: int) -> void:
	var style: String = blk.style
	var lot := {
		"rect": r, "front": front, "district": blk.district, "block": bi, "ground_y": l.sidewalk_h,
		"seed": l.rng.randf() * 100.0, "roof": "flat", "roof_color": Color(0.6, 0.59, 0.56),
		"special_id": "", "interior": "", "shop": "", "shop_color": Color.WHITE,
	}
	var palette: Array = CityLayout.PALETTES[style if CityLayout.PALETTES.has(style) else "zona_sul"]
	lot.color = Util.color(palette[l.rng.randi() % palette.size()])
	if style == "colonial":
		var tower := r.size.x >= 12.0 and r.size.y >= 14.0 and l.rng.randf() < 0.12
		if tower:
			lot.floors = l.rng.randi_range(10, 22)
			lot.style = MeshBuilder.STYLE_OFFICE
			lot.height = lot.floors * 3.6 + 1.5
			lot.color = Util.color(CityLayout.PALETTES.office[l.rng.randi() % CityLayout.PALETTES.office.size()])
		else:
			lot.floors = l.rng.randi_range(2, 4)
			lot.style = MeshBuilder.STYLE_COLONIAL_COMMERCIAL if l.rng.randf() < 0.65 else MeshBuilder.STYLE_COLONIAL
			lot.height = 4.6 + (lot.floors - 1) * 4.0 + 1.0
			if lot.floors <= 3 and l.rng.randf() < 0.45:
				lot.roof = "hip"
				lot.roof_color = Color(0.62, 0.3, 0.18)
	else:
		if blk.beachfront and (front & 1):
			lot.floors = l.rng.randi_range(10, 16)
		elif l.rng.randf() < 0.18:
			lot.floors = l.rng.randi_range(3, 5)
		else:
			lot.floors = l.rng.randi_range(5, 13)
		var commercial := l.rng.randf() < 0.72
		lot.style = MeshBuilder.STYLE_RES_COMMERCIAL if commercial else MeshBuilder.STYLE_RES_MODERN
		lot.height = (4.2 if commercial else 0.0) + lot.floors * 2.95 + 0.9
	var shop_list: Array = CityLayout.SHOPS.get(style, CityLayout.SHOPS.zona_sul)
	if lot.style in [MeshBuilder.STYLE_RES_COMMERCIAL, MeshBuilder.STYLE_COLONIAL_COMMERCIAL] and l.rng.randf() < 0.55:
		lot.shop = shop_list[l.rng.randi() % shop_list.size()]
		lot.shop_color = Color.from_hsv(l.rng.randf(), l.rng.randf_range(0.45, 0.8), l.rng.randf_range(0.45, 0.85))
	l.add_lot(lot)


static func _special(l: CityLayout, bi: int, sl: Dictionary, r: Rect2) -> void:
	var style := int(sl.get("style", MeshBuilder.STYLE_RES_MODERN))
	var floors := int(sl.get("floors", 3))
	var h := 0.0
	match style:
		MeshBuilder.STYLE_RES_MODERN, MeshBuilder.STYLE_RES_COMMERCIAL:
			h = (4.2 if style == MeshBuilder.STYLE_RES_COMMERCIAL else 0.0) + floors * 2.95 + 0.9
		MeshBuilder.STYLE_COLONIAL, MeshBuilder.STYLE_COLONIAL_COMMERCIAL:
			h = 4.6 + (floors - 1) * 4.0 + 1.0
		MeshBuilder.STYLE_INSTITUTIONAL:
			h = floors * 3.5 + 0.8
		_:
			h = floors * 2.75 + 0.3
	var blk := l.blocks[bi]
	var lot := {
		"rect": r, "front": int(sl.get("front", 1)), "district": blk.district, "block": bi,
		"ground_y": l.sidewalk_h, "seed": l.rng.randf() * 100.0, "roof": "flat",
		"roof_color": Color(0.6, 0.59, 0.56), "special_id": sl.id, "interior": sl.get("interior", ""),
		"door": sl.get("door", {}), "floors": floors, "style": style, "height": h,
		"color": Util.color(sl.get("color", "#DDDDDD")), "shop": sl.get("shop", ""),
		"shop_color": Util.color(sl.get("shop_color", "#FFFFFF")), "awning": bool(sl.get("awning", true)),
	}
	if sl.has("room"):
		lot.room = l.rect_from(sl.room)
	if sl.has("annex"):
		lot.annex = l.rect_from(sl.annex)
		lot.annex_door = sl.annex_door
	l.add_lot(lot)
