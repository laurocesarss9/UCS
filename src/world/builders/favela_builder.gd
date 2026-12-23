class_name FavelaBuilder
extends RefCounted
## Comunidade em 3D: casas rotacionadas pela encosta (tijolo, reboco pintado, bloco), lajes,
## caixas d'água, puxadinhos, varandas, varais, comércios; escadarias com degraus, rampas,
## muretas e colisão em rampa; postes de concreto e fiação.

const TANK_COLORS := [Color(0.18, 0.42, 0.72), Color(0.2, 0.47, 0.78), Color(0.55, 0.57, 0.6), Color(0.16, 0.38, 0.66)]


## Camada base (sempre carregada): paredes, lajes e colisão das casas, interiores especiais e
## escadarias. O detalhe de cada casa, os postes e os fios saem por célula (build_house_detail,
## build_pole, build_wire), montados pelo streaming.
static func build(layout: CityLayout, batcher: CellBatcher) -> Dictionary:
	var fav := layout.favela
	var stats := {"houses": 0, "steps": 0, "wires": fav.wires.size() if fav else 0}
	if fav == null or fav.hill == null:
		return stats
	var rng := RandomNumberGenerator.new()
	rng.seed = layout.seed_value + 303
	for h in fav.houses:
		if h.interior != "":
			InteriorBuilder.build_house(layout, batcher, h)
			_house_slab(batcher, h)
		else:
			_house(layout, batcher, h)
		stats.houses += 1
	for id in fav.paths.size():
		stats.steps += _path(layout, batcher, id, rng)
	return stats


## Detalhe de uma casa (camada de detalhe): caixa d'água, ferragens, antena, varal, guarda-corpo
## da varanda, fachada de comércio e placa.
static func build_house_detail(layout: CityLayout, batcher: CellBatcher, h: Dictionary) -> void:
	var c: Vector2 = h.center
	var rng := Util.pos_rng(Vector3(c.x, 0.0, c.y), 303)
	_roof_props(batcher, h, rng)
	if h.interior == "" and (h.extras as Dictionary).get("balcony", false):
		var s: Vector2 = h.size
		var ang: float = h.angle
		var by := float(h.ground_y) + FavelaLayout.FLOOR_H
		var rail_c := c + _rot(Vector2(0, s.y * 0.5 + 0.88), ang)
		batcher.mb("prop", Vector3(c.x, float(h.ground_y), c.y)).add_box_xf(
			Transform3D(Basis(Vector3.UP, ang), Vector3(rail_c.x, by + 0.45, rail_c.y)),
			Vector3(s.x * 0.7, 0.9, 0.04), Color(0.18, 0.2, 0.22, Materials.K_METAL))
	if h.interior == "" and h.shop != "":
		_shop_front(layout, batcher, h)
	if h.get("sign", "") != "":
		_special_sign(batcher, h)


# --- Casas ---------------------------------------------------------------------------------------

static func _house(layout: CityLayout, batcher: CellBatcher, h: Dictionary) -> void:
	var c: Vector2 = h.center
	var s: Vector2 = h.size
	var ang: float = h.angle
	var y0: float = h.y0
	var top: float = h.top
	var gy: float = h.ground_y
	var c3 := Vector3(c.x, gy, c.y)
	var f := batcher.mb("facade", c3)
	var uv := Vector2(float(h.seed), int(h.style))
	_rot_walls(f, c, s, ang, y0, top, gy, h.color, uv, true)
	batcher.box_shape(Vector3(c.x, (y0 + top) * 0.5, c.y), Vector3(s.x, top - y0, s.y), Basis(Vector3.UP, ang))
	_house_slab(batcher, h)
	var ex: Dictionary = h.extras
	var basis := Basis(Vector3.UP, ang)
	if ex.get("puxadinho", false):
		var pw := s.x * 0.55
		var pc := c + _rot(Vector2(-(s.x - pw) * 0.5 + 0.1, -0.3), ang)
		_rot_walls(f, pc, Vector2(pw, s.y * 0.75), ang, top, top + FavelaLayout.FLOOR_H, top, Color(0.7, 0.4, 0.28),
			Vector2(float(h.seed) + 3.0, MeshBuilder.STYLE_FAVELA_BRICK), true)
		batcher.box_shape(Vector3(pc.x, top + FavelaLayout.FLOOR_H * 0.5, pc.y), Vector3(pw, FavelaLayout.FLOOR_H, s.y * 0.75), basis)
	if ex.get("balcony", false):
		var by := gy + FavelaLayout.FLOOR_H
		var bc := c + _rot(Vector2(0, s.y * 0.5 + 0.45), ang)
		f.add_box_xf(Transform3D(basis, Vector3(bc.x, by - 0.07, bc.y)), Vector3(s.x * 0.7, 0.14, 0.9),
			Color(0.6, 0.59, 0.56), Vector2(float(h.seed), MeshBuilder.STYLE_ROOF_FLAT))


## Laje com beiral (camada base: faz parte da silhueta do morro vista de longe).
static func _house_slab(batcher: CellBatcher, h: Dictionary) -> void:
	var ex: Dictionary = h.extras
	if not ex.get("slab", false):
		return
	var c: Vector2 = h.center
	var s: Vector2 = h.size
	var top: float = h.top
	batcher.mb("facade", Vector3(c.x, top, c.y)).add_box_xf(
		Transform3D(Basis(Vector3.UP, float(h.angle)), Vector3(c.x, top - 0.09, c.y)),
		Vector3(s.x + 0.45, 0.18, s.y + 0.45), Color(0.62, 0.61, 0.58), Vector2(float(h.seed), MeshBuilder.STYLE_ROOF_FLAT))


## Objetos da laje (camada de detalhe).
static func _roof_props(batcher: CellBatcher, h: Dictionary, rng: RandomNumberGenerator) -> void:
	var c: Vector2 = h.center
	var s: Vector2 = h.size
	var ang: float = h.angle
	var top: float = h.top
	var ex: Dictionary = h.extras
	var p := batcher.mb("prop", Vector3(c.x, top, c.y))
	if ex.get("tank", false):
		var corner := int(ex.get("tank_corner", 0))
		var lx := (s.x * 0.5 - 0.9) * (1.0 if corner % 2 == 0 else -1.0)
		var lz := (s.y * 0.5 - 0.9) * (1.0 if corner < 2 else -1.0)
		var tp := c + _rot(Vector2(lx, lz), ang)
		var col: Color = TANK_COLORS[corner % TANK_COLORS.size()]
		col.a = Materials.K_PLASTIC
		p.add_cylinder(Vector3(tp.x, top, tp.y), 0.6, 0.66, 0.85, 10, col, Vector2.ZERO, true)
		p.add_cylinder(Vector3(tp.x, top + 0.85, tp.y), 0.62, 0.5, 0.12, 10, col.lightened(0.15), Vector2.ZERO, true)
	if ex.get("rebar", false):
		for k in 4:
			var lx := (s.x * 0.5 - 0.15) * (1.0 if k % 2 == 0 else -1.0)
			var lz := (s.y * 0.5 - 0.15) * (1.0 if k < 2 else -1.0)
			var rp := c + _rot(Vector2(lx, lz), ang)
			p.add_tube(Vector3(rp.x, top, rp.y), Vector3(rp.x + 0.03, top + 1.1, rp.y), 0.014, 0.014, 3, Color(0.42, 0.25, 0.16, Materials.K_METAL))
	if ex.get("antenna", false):
		var ap := c + _rot(Vector2(-s.x * 0.3, s.y * 0.3), ang)
		p.add_tube(Vector3(ap.x, top, ap.y), Vector3(ap.x, top + 1.8, ap.y), 0.025, 0.02, 4, Color(0.7, 0.7, 0.7, Materials.K_METAL))
		var dish := Transform3D(Basis(Vector3.UP, ang).rotated(Vector3.UP, 0.0) * Basis(Vector3.RIGHT, 1.1), Vector3(ap.x, top + 1.4, ap.y))
		p.add_box_xf(dish, Vector3(0.6, 0.6, 0.05), Color(0.85, 0.85, 0.83, Materials.K_PLASTIC))
	if ex.get("laundry", false):
		var a := c + _rot(Vector2(-s.x * 0.4, -s.y * 0.1), ang)
		var b := c + _rot(Vector2(s.x * 0.4, -s.y * 0.1), ang)
		p.add_tube(Vector3(a.x, top + 1.5, a.y), Vector3(b.x, top + 1.5, b.y), 0.008, 0.008, 3, Color(0.2, 0.2, 0.2, Materials.K_MATTE))
		for k in 5:
			var t := (k + 0.5) / 5.0
			var q := a.lerp(b, t)
			var cc := Color.from_hsv(rng.randf(), rng.randf_range(0.3, 0.8), rng.randf_range(0.5, 0.95), Materials.K_MATTE)
			_cloth(p, Vector3(q.x, top + 1.5, q.y), (b - a).normalized(), 0.45, rng.randf_range(0.5, 0.8), cc)


static func _cloth(p: MeshBuilder, at: Vector3, along: Vector2, w: float, h: float, col: Color) -> void:
	var d := Vector3(along.x, 0, along.y) * w * 0.5
	var a := at - d
	var b := at + d
	var n := Vector3(-along.y, 0, along.x)
	p.add_quad(a, b, b - Vector3(0, h, 0), a - Vector3(0, h, 0), n, col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	p.add_quad(a, b, b - Vector3(0, h, 0), a - Vector3(0, h, 0), -n, col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)


static func _shop_front(layout: CityLayout, batcher: CellBatcher, h: Dictionary) -> void:
	var c: Vector2 = h.center
	var s: Vector2 = h.size
	var ang: float = h.angle
	var gy: float = h.ground_y
	# face voltada para o caminho mais próximo
	var best := 0
	var best_d := INF
	var mids := [Vector2(0, s.y * 0.5), Vector2(s.x * 0.5, 0), Vector2(0, -s.y * 0.5), Vector2(-s.x * 0.5, 0)]
	for i in 4:
		var m: Vector2 = c + _rot(mids[i], ang)
		var d := layout.favela.path_distance(m.x, m.y)
		if d < best_d:
			best_d = d
			best = i
	var local_n: Vector2 = (mids[best] as Vector2).normalized()
	var n := _rot(local_n, ang)
	var edge: Vector2 = c + _rot(mids[best], ang)
	var floor_y := maxf(gy, layout.terrain.height(edge.x + n.x, edge.y + n.y))
	var yaw := CityLayout.yaw_from_dir(Vector3(n.x, 0, n.y))
	var width := s.x if best % 2 == 0 else s.y
	var p := batcher.mb("prop", Vector3(c.x, gy, c.y))
	var basis := Basis(Vector3.UP, yaw)
	var door_c := edge + n * 0.03
	p.add_box_xf(Transform3D(basis, Vector3(door_c.x, floor_y + 1.15, door_c.y)), Vector3(minf(width - 0.8, 2.6), 2.3, 0.04),
		Color(0.5, 0.52, 0.54, Materials.K_METAL))
	var aw := edge + n * 0.55
	p.add_box_xf(Transform3D(basis * Basis(Vector3.RIGHT, -0.35), Vector3(aw.x, floor_y + 2.55, aw.y)), Vector3(minf(width, 3.4), 0.03, 1.1),
		Color.from_hsv(fmod(float(h.seed) * 0.13, 1.0), 0.65, 0.75, Materials.K_PLASTIC))
	batcher.add_sign({"text": h.shop, "pos": Vector3(edge.x + n.x * 0.08, floor_y + 2.95, edge.y + n.y * 0.08), "yaw": yaw,
		"width": minf(width * 0.9, 4.0), "height": 0.5, "color": Color(1, 1, 1), "bg": Color.from_hsv(fmod(float(h.seed) * 0.29, 1.0), 0.7, 0.55),
		"kind": "shop"})


static func _special_sign(batcher: CellBatcher, h: Dictionary) -> void:
	var c: Vector2 = h.center
	var s: Vector2 = h.size
	var gy: float = h.ground_y
	# placa na face oeste (frente voltada para a escadaria)
	var edge := Vector2(c.x - s.x * 0.5 - 0.1, c.y)
	batcher.add_sign({"text": h.sign, "pos": Vector3(edge.x, gy + 3.1, edge.y), "yaw": PI * 0.5,
		"width": s.y * 0.92, "height": 0.7, "color": Color(1, 1, 1), "bg": Util.color("#1F6E5A"), "kind": "special"})


## Quatro paredes de uma caixa rotacionada + cobertura (laje).
static func _rot_walls(f: MeshBuilder, c: Vector2, s: Vector2, ang: float, y0: float, y1: float, gy: float,
		col: Color, uv: Vector2, roof: bool) -> void:
	var cs := FavelaLayout.house_corners(c, s, ang)
	var u := 0.0
	for i in 4:
		var a := cs[i]
		var b := cs[(i + 1) % 4]
		var mid := (a + b) * 0.5
		var n := (mid - c).normalized()
		f.add_wall(a, b, y0, y1, gy, col, uv, Vector3(n.x, 0, n.y), u)
		u += a.distance_to(b)
	if roof:
		f.add_quad(Vector3(cs[0].x, y1, cs[0].y), Vector3(cs[1].x, y1, cs[1].y), Vector3(cs[2].x, y1, cs[2].y),
			Vector3(cs[3].x, y1, cs[3].y), Vector3.UP, Color(0.6, 0.59, 0.56), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO,
			Vector2.ZERO, Vector2(uv.x, MeshBuilder.STYLE_ROOF_FLAT))


static func _rot(v: Vector2, ang: float) -> Vector2:
	# mesmo sentido de Basis(Vector3.UP, ang): +z local → (sin, cos), +x local → (cos, −sin)
	return Vector2(v.x * cos(ang) + v.y * sin(ang), -v.x * sin(ang) + v.y * cos(ang))


# --- Caminhos ------------------------------------------------------------------------------------

static func _path(layout: CityLayout, batcher: CellBatcher, id: int, rng: RandomNumberGenerator) -> int:
	var p := layout.favela.paths[id]
	var pts: PackedVector3Array = p.points
	var n := pts.size()
	if n < 2:
		return 0
	var half := float(p.width) * 0.5
	var fav := layout.favela
	# vetores laterais por ponto (média das normais dos segmentos adjacentes)
	var sides := PackedVector2Array()
	sides.resize(n)
	for i in n:
		var a := pts[maxi(i - 1, 0)]
		var b := pts[mini(i + 1, n - 1)]
		var d := Vector2(b.x - a.x, b.z - a.z).normalized()
		sides[i] = Vector2(-d.y, d.x)
	var wall_col := Color.from_hsv(rng.randf(), rng.randf_range(0.05, 0.3), rng.randf_range(0.6, 0.85))
	var steps := 0
	var prev_y := pts[0].y
	var arc := 0.0
	for i in n - 1:
		var p0 := pts[i]
		var p1 := pts[i + 1]
		if fav.covered(id, i):                   # em cima de outra trilha: já há piso ali
			prev_y = p1.y
			arc += Vector2(p1.x - p0.x, p1.z - p0.z).length()
			continue
		var c3 := (p0 + p1) * 0.5
		var g := batcher.mb("ground", c3)
		var f := batcher.mb("facade", c3)
		var l0 := Vector2(p0.x, p0.z) + sides[i] * half
		var r0 := Vector2(p0.x, p0.z) - sides[i] * half
		var l1 := Vector2(p1.x, p1.z) + sides[i + 1] * half
		var r1 := Vector2(p1.x, p1.z) - sides[i + 1] * half
		var dy := p1.y - p0.y
		var down := Vector2(p1.x - p0.x, p1.z - p0.z).normalized() * (-signf(dy))
		var kind := Vector2(0, MeshBuilder.G_CONCRETE)
		if absf(dy) < 0.07 or not p.stairs:
			g.add_quad(Vector3(l0.x, p0.y, l0.y), Vector3(l1.x, p1.y, l1.y), Vector3(r1.x, p1.y, r1.y), Vector3(r0.x, p0.y, r0.y),
				Vector3.UP, Color.WHITE, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, kind)
			if absf(prev_y - p0.y) > 0.01:
				_riser(f, l0, r0, prev_y, p0.y, Vector3(down.x, 0, down.y))
			prev_y = p1.y
		else:
			var k_count := ceili(absf(dy) / 0.19)
			for k in k_count:
				var t0 := float(k) / k_count
				var t1 := float(k + 1) / k_count
				var y := p0.y + dy * (k + 0.5) / k_count
				var a0 := l0.lerp(l1, t0)
				var a1 := l0.lerp(l1, t1)
				var b0 := r0.lerp(r1, t0)
				var b1 := r0.lerp(r1, t1)
				g.add_quad(Vector3(a0.x, y, a0.y), Vector3(a1.x, y, a1.y), Vector3(b1.x, y, b1.y), Vector3(b0.x, y, b0.y),
					Vector3.UP, Color.WHITE, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, kind)
				_riser(f, a0, b0, prev_y, y, Vector3(down.x, 0, down.y))
				prev_y = y
				steps += 1
		# Colisão em rampa sobre o perfil
		batcher.quad_faces(Vector3(l0.x, p0.y, l0.y), Vector3(l1.x, p1.y, l1.y), Vector3(r1.x, p1.y, r1.y), Vector3(r0.x, p0.y, r0.y))
		# Muretas laterais (omitidas junto a casas e a outros caminhos)
		var seg_len := Vector2(p1.x - p0.x, p1.z - p0.z).length()
		for side_sign: float in [1.0, -1.0]:
			var sv0: Vector2 = sides[i] * side_sign
			var sv1: Vector2 = sides[i + 1] * side_sign
			var mid := (Vector2(p0.x, p0.z) + Vector2(p1.x, p1.z)) * 0.5 + (sv0 + sv1).normalized() * (half + 0.6)
			if fav.house_at(mid.x, mid.y) >= 0 or fav.path_distance(mid.x, mid.y) < 0.35 or _in_passage(layout, mid):
				continue
			if layout.terrain.flat_factor(mid.x, mid.y) > 0.3:
				continue
			var e0 := Vector2(p0.x, p0.z) + sv0 * half
			var e1 := Vector2(p1.x, p1.z) + sv1 * half
			var o0 := e0 + sv0 * 0.14
			var o1 := e1 + sv1 * 0.14
			var yb0 := p0.y - 0.7
			var yb1 := p1.y - 0.7
			var yt0 := p0.y + 0.55
			var yt1 := p1.y + 0.55
			var inward := Vector3(-sv0.x, 0, -sv0.y)
			var uvw := Vector2(float(i) * 0.37, MeshBuilder.STYLE_PLAIN)
			f.add_quad(Vector3(e0.x, yb0, e0.y), Vector3(e1.x, yb1, e1.y), Vector3(e1.x, yt1, e1.y), Vector3(e0.x, yt0, e0.y),
				inward, wall_col, Vector2(arc, 0), Vector2(arc + seg_len, 0), Vector2(arc + seg_len, 1.25), Vector2(arc, 1.25), uvw)
			f.add_quad(Vector3(o0.x, yb0, o0.y), Vector3(o1.x, yb1, o1.y), Vector3(o1.x, yt1, o1.y), Vector3(o0.x, yt0, o0.y),
				-inward, wall_col, Vector2(arc, 0), Vector2(arc + seg_len, 0), Vector2(arc + seg_len, 1.25), Vector2(arc, 1.25), uvw)
			f.add_quad(Vector3(e0.x, yt0, e0.y), Vector3(e1.x, yt1, e1.y), Vector3(o1.x, yt1, o1.y), Vector3(o0.x, yt0, o0.y),
				Vector3.UP, wall_col.darkened(0.1), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2(0, MeshBuilder.STYLE_ROOF_FLAT))
			batcher.quad_faces(Vector3(e0.x, yb0, e0.y), Vector3(e1.x, yb1, e1.y), Vector3(e1.x, yt1 + 0.4, e1.y), Vector3(e0.x, yt0 + 0.4, e0.y))
		arc += seg_len
	return steps


## Alguém passa por ali de um beco para o outro?
static func _in_passage(layout: CityLayout, p: Vector2) -> bool:
	for way in layout.ped.passages:
		if absf(way[0].x - p.x) > 12.0 or absf(way[0].z - p.y) > 12.0:
			continue
		for i in way.size() - 1:
			var near := Geometry2D.get_closest_point_to_segment(p, Vector2(way[i].x, way[i].z), Vector2(way[i + 1].x, way[i + 1].z))
			if near.distance_to(p) < 1.35:
				return true
	return false


static func _riser(f: MeshBuilder, a: Vector2, b: Vector2, y0: float, y1: float, face: Vector3) -> void:
	if absf(y1 - y0) < 0.005:
		return
	var lo := minf(y0, y1)
	var hi := maxf(y0, y1)
	f.add_quad(Vector3(a.x, lo, a.y), Vector3(b.x, lo, b.y), Vector3(b.x, hi, b.y), Vector3(a.x, hi, a.y), face,
		Color(0.6, 0.59, 0.55), Vector2(0, 0), Vector2(1, 0), Vector2(1, hi - lo), Vector2(0, hi - lo),
		Vector2(a.x * 0.1, MeshBuilder.STYLE_PLAIN))


# --- Postes e fios -------------------------------------------------------------------------------

static func build_pole(batcher: CellBatcher, base: Vector3) -> void:
	var rng := Util.pos_rng(base, 307)
	var p := batcher.mb("prop", base)
	var col := Color(0.62, 0.61, 0.58, Materials.K_MATTE)
	p.add_cylinder(base + Vector3(0, -0.3, 0), 0.17, 0.1, 7.7, 6, col)
	p.add_box(base + Vector3(-0.7, 7.0, -0.05), base + Vector3(0.7, 7.12, 0.05), Color(0.4, 0.4, 0.4, Materials.K_METAL))
	if rng.randf() < 0.35:
		p.add_cylinder(base + Vector3(0.3, 5.4, 0), 0.25, 0.25, 0.8, 8, Color(0.45, 0.47, 0.46, Materials.K_METAL))
	batcher.cylinder_shape(base, 0.17, 7.4)


static func build_wire(batcher: CellBatcher, w: Dictionary) -> void:
	var a: Vector3 = w.a
	var b: Vector3 = w.b
	var sag := float(w.sag)
	var m := batcher.mb("wires", (a + b) * 0.5)
	var col := Color(0.06, 0.06, 0.07, Materials.K_MATTE)
	var segs := 6
	var prev := a
	for i in range(1, segs + 1):
		var t := float(i) / segs
		var q := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		m.add_tube(prev, q, 0.013, 0.013, 3, col)
		prev = q
