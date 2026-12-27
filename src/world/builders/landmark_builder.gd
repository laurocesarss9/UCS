class_name LandmarkBuilder
extends RefCounted
## Marcos e paisagem: os Arcos (aqueduto caiado em dois níveis), a Igreja do Rosário, o Mirante do
## Sabiá, os morros de granito no horizonte e a cidade distante além dos limites jogáveis.

const PLASTER := Color(0.94, 0.92, 0.87)
const STONE := Color(0.6, 0.58, 0.54, 0.0)
const DARK_WOOD := Color(0.24, 0.15, 0.09, 0.0)
const OPENING := Color(0.05, 0.05, 0.06, 0.0)
const ACROSS := 16                       # faixas da malha de uma serra, de um pé ao outro


static func build(layout: CityLayout, batcher: CellBatcher, parent: Node3D) -> Dictionary:
	var stats := {"arcos_pilares": 0, "igrejas": 0, "morros": 0, "predios_distantes": 0}
	var lm: Dictionary = layout.data.get("landmarks", {})
	if lm.has("arcos"):
		stats.arcos_pilares = _arcos(layout, batcher, lm.arcos)
	for pr in layout.props:
		if pr.type == "church":
			_church(layout, batcher, pr)
			stats.igrejas += 1
	if lm.has("mirante"):
		_mirante(layout, batcher, lm.mirante)
	stats.morros = _backdrop(layout, parent)
	stats.predios_distantes = _far_city(layout, batcher, parent)
	return stats


# --- Os Arcos ---------------------------------------------------------------------------------------

static func _arcos(layout: CityLayout, batcher: CellBatcher, cfg: Dictionary) -> int:
	var zc := Util.vec2(cfg.a).y
	var half_t := float(cfg.get("thickness", 4.0)) * 0.5
	var deck := float(cfg.get("height", 17.5)) - 1.3
	var base_y := layout.sidewalk_h
	var pillars := Aqueduct.pillars(layout)
	if pillars.is_empty():
		return 0
	var zf := zc - half_t
	var zb := zc + half_t
	var col := PLASTER
	var uvw := Vector2(5.0, MeshBuilder.STYLE_PLAIN)
	var tiers := [[base_y, 5.6, 9.4, 2.6], [9.75, 12.0, deck, 2.4]]
	for i in pillars.size():
		var p := pillars[i]
		var f := batcher.mb("facade", Vector3((p.x + p.y) * 0.5, 0, zc))
		_vquad(f, Vector2(p.x, zf), Vector2(p.y, zf), base_y, deck, base_y, col, uvw, Vector3.FORWARD)
		_vquad(f, Vector2(p.x, zb), Vector2(p.y, zb), base_y, deck, base_y, col, uvw, Vector3.BACK)
		batcher.box_shape(Vector3((p.x + p.y) * 0.5, (base_y + deck) * 0.5, zc), Vector3(p.y - p.x, deck - base_y, half_t * 2.0))
		if i == pillars.size() - 1:
			continue
		var o0 := p.y
		var o1 := pillars[i + 1].x
		var xm := (o0 + o1) * 0.5
		var w := (o1 - o0) * 0.5
		for tier: Array in tiers:
			var yb := float(tier[0])
			var ys := float(tier[1])
			var yt := float(tier[2])
			var rise := minf(w, float(tier[3]))
			var g := batcher.mb("facade", Vector3(xm, 0, zc))
			# ombreiras
			_vquad(g, Vector2(o0, zf), Vector2(o0, zb), yb, ys, base_y, col, uvw, Vector3.RIGHT)
			_vquad(g, Vector2(o1, zf), Vector2(o1, zb), yb, ys, base_y, col, uvw, Vector3.LEFT)
			var segs := 10
			for k in segs:
				var th0 := PI - PI * k / segs
				var th1 := PI - PI * (k + 1) / segs
				var ax := xm + w * cos(th0)
				var ay := ys + rise * sin(th0)
				var bx := xm + w * cos(th1)
				var by := ys + rise * sin(th1)
				# tímpanos (frente e fundo)
				for side in [[zf, Vector3.FORWARD], [zb, Vector3.BACK]]:
					var z := float(side[0])
					g.add_quad(Vector3(ax, ay, z), Vector3(bx, by, z), Vector3(bx, yt, z), Vector3(ax, yt, z), side[1], col,
						Vector2(ax, ay - base_y), Vector2(bx, by - base_y), Vector2(bx, yt - base_y), Vector2(ax, yt - base_y), uvw)
				# intradorso
				var thm := (th0 + th1) * 0.5
				var n := -Vector3(cos(thm) / w, sin(thm) / rise, 0).normalized()
				g.add_quad(Vector3(ax, ay, zf), Vector3(bx, by, zf), Vector3(bx, by, zb), Vector3(ax, ay, zb), n, col * 0.92,
					Vector2(ax, 2.0), Vector2(bx, 2.0), Vector2(bx, 2.0 + half_t * 2.0), Vector2(ax, 2.0 + half_t * 2.0), uvw)
	# Massa superior (colisão), cornijas, parapeitos e cabeceiras
	var xa := pillars[0].x
	var xb := pillars[pillars.size() - 1].y
	var length := xb - xa
	var cxm := (xa + xb) * 0.5
	batcher.box_shape(Vector3(cxm, (7.9 + deck + 1.3) * 0.5, zc), Vector3(length, deck + 1.3 - 7.9, half_t * 2.0))
	var chunk := 32.0
	var cx := xa
	while cx < xb - 0.01:
		var cx1 := minf(cx + chunk, xb)
		var f := batcher.mb("facade", Vector3((cx + cx1) * 0.5, 0, zc))
		f.add_box(Vector3(cx, 9.4, zf - 0.16), Vector3(cx1, 9.75, zb + 0.16), col * 0.96, uvw)
		f.add_box(Vector3(cx, deck, zf - 0.22), Vector3(cx1, deck + 0.4, zb + 0.22), col * 0.96, uvw)
		f.add_box(Vector3(cx, deck + 0.4, zf - 0.05), Vector3(cx1, deck + 1.3, zf + 0.3), col, uvw)
		f.add_box(Vector3(cx, deck + 0.4, zb - 0.3), Vector3(cx1, deck + 1.3, zb + 0.05), col, uvw)
		f.add_floor(cx, zf + 0.3, cx1, zb - 0.3, deck + 0.55, Color(0.55, 0.53, 0.5), Vector2(5.0, MeshBuilder.STYLE_ROOF_FLAT))
		cx = cx1
	var fa := batcher.mb("facade", Vector3(xa, 0, zc))
	_vquad(fa, Vector2(xa, zb), Vector2(xa, zf), base_y, deck + 1.3, base_y, col, uvw, Vector3.LEFT)
	var fb := batcher.mb("facade", Vector3(xb, 0, zc))
	_vquad(fb, Vector2(xb, zf), Vector2(xb, zb), base_y, deck + 1.3, base_y, col, uvw, Vector3.RIGHT)
	# Holofotes no pé dos pilares (iluminação cênica à noite)
	for i in range(0, pillars.size(), 3):
		var p := pillars[i]
		var px := (p.x + p.y) * 0.5
		for z: float in [zf - 0.5, zb + 0.5]:
			var m := batcher.mb("prop", Vector3(px, 0, z))
			m.add_box(Vector3(px - 0.2, base_y, z - 0.15), Vector3(px + 0.2, base_y + 0.25, z + 0.15), Color(1.0, 0.85, 0.6, 1.0), Vector2(3.0, 0.0))
	layout.ambient_spots.append({"pos": Vector3(cxm, base_y, zf - 1.2), "yaw": 0.0, "pose": "phone", "district": "arcos"})
	return pillars.size()


## Parede vertical simples (p0→p1 em xz) com UV em metros.
static func _vquad(m: MeshBuilder, p0: Vector2, p1: Vector2, y0: float, y1: float, ground_y: float, col: Color,
		uv2: Vector2, n: Vector3) -> void:
	m.add_wall(p0, p1, y0, y1, ground_y, col, uv2, n, p0.x + p0.y)


# --- Igreja do Rosário ------------------------------------------------------------------------------

static func _church(layout: CityLayout, batcher: CellBatcher, pr: Dictionary) -> void:
	var r: Rect2 = pr.rect
	var y := float((pr.pos as Vector3).y)
	var cx := r.get_center().x
	var z0 := r.position.y
	var z1 := r.end.y
	var at := Vector3(cx, y, (z0 + z1) * 0.5)
	var f := batcher.mb("facade", at)
	var p := batcher.mb("prop", at)
	var seed := 3.0
	var nave_top := y + 13.0
	# Nave
	f.add_building(cx - 7.0, z0 + 2.0, cx + 7.0, z1 - 0.6, y - 0.3, nave_top, y, PLASTER, seed, MeshBuilder.STYLE_PLAIN)
	f.add_hip_roof(cx - 7.0, z0 + 2.0, cx + 7.0, z1 - 1.2, nave_top, 4.2, Color(0.6, 0.3, 0.18), seed, 0.45)
	# Frontão triangular (frente e verso)
	var zf := z1 - 0.6
	for side in [[zf + 0.01, Vector3.BACK], [zf - 0.4, Vector3.FORWARD]]:
		var z := float(side[0])
		f.add_tri(Vector3(cx - 7.0, nave_top, z), Vector3(cx + 7.0, nave_top, z), Vector3(cx, nave_top + 4.4, z), side[1], PLASTER,
			Vector2(0, 13.0), Vector2(14.0, 13.0), Vector2(7.0, 17.4), Vector2(seed, MeshBuilder.STYLE_PLAIN))
	p.add_box(Vector3(cx - 7.4, nave_top - 0.1, zf - 0.1), Vector3(cx + 7.4, nave_top + 0.45, zf + 0.35), STONE)
	# Cruz no topo
	p.add_box(Vector3(cx - 0.12, nave_top + 4.3, zf - 0.2), Vector3(cx + 0.12, nave_top + 6.4, zf + 0.05), STONE)
	p.add_box(Vector3(cx - 0.7, nave_top + 5.4, zf - 0.2), Vector3(cx + 0.7, nave_top + 5.65, zf + 0.05), STONE)
	# Torres sineiras
	for sx: float in [-1.0, 1.0]:
		var tx0 := cx + sx * 6.5 - 2.6
		var tx1 := cx + sx * 6.5 + 2.6
		var tz0 := z1 - 5.8
		var tz1 := z1 - 0.2
		var top := y + 21.0
		f.add_building(tx0, tz0, tx1, tz1, y - 0.3, top, y, PLASTER, seed + sx, MeshBuilder.STYLE_PLAIN)
		var tcx := (tx0 + tx1) * 0.5
		var tcz := (tz0 + tz1) * 0.5
		# cunhais de cantaria
		for kx: float in [tx0, tx1]:
			p.add_box(Vector3(kx - 0.3, y, tz1 - 0.3), Vector3(kx + 0.3, top, tz1 + 0.1), STONE)
		# sineiras (aberturas nos quatro lados)
		for d: Vector3 in [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
			var c := Vector3(tcx, y + 16.6, tcz) + d * 2.62
			var size := Vector3(1.5, 3.2, 0.06) if d.z != 0.0 else Vector3(0.06, 3.2, 1.5)
			p.add_box(c - size * 0.5, c + size * 0.5, OPENING)
			var frame := size + Vector3(0.4, 0.4, 0.0) if d.z != 0.0 else size + Vector3(0.0, 0.4, 0.4)
			p.add_box(c - frame * 0.5 - d * 0.02, c + frame * 0.5 - d * 0.02, STONE)
		# janelas da torre
		p.add_box(Vector3(tcx - 0.6, y + 8.0, tz1 - 0.02), Vector3(tcx + 0.6, y + 10.2, tz1 + 0.06), OPENING)
		p.add_box(Vector3(tcx - 0.85, y + 7.8, tz1 - 0.04), Vector3(tcx + 0.85, y + 10.45, tz1 + 0.03), STONE)
		# cornija e coruchéu piramidal
		p.add_box(Vector3(tx0 - 0.3, top, tz0 - 0.3), Vector3(tx1 + 0.3, top + 0.5, tz1 + 0.3), STONE)
		var apex := Vector3(tcx, top + 5.0, tcz)
		var corners := [Vector3(tx0, top + 0.5, tz0), Vector3(tx1, top + 0.5, tz0), Vector3(tx1, top + 0.5, tz1), Vector3(tx0, top + 0.5, tz1)]
		for k in 4:
			var c0: Vector3 = corners[k]
			var c1: Vector3 = corners[(k + 1) % 4]
			var n := (c1 - c0).cross(apex - c0).normalized()
			var mid := (c0 + c1) * 0.5
			if n.dot(Vector3(mid.x - tcx, 0.0, mid.z - tcz)) < 0.0:
				n = -n
			p.add_tri(c0, c1, apex, n, Color(0.72, 0.7, 0.66, 0.2), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		p.add_box(apex + Vector3(-0.08, 0, -0.08), apex + Vector3(0.08, 1.4, 0.08), STONE)
	# Portada principal, óculo e janelas do coro
	var door_w := 3.2
	p.add_box(Vector3(cx - door_w * 0.5, y, zf - 0.02), Vector3(cx + door_w * 0.5, y + 5.0, zf + 0.08), DARK_WOOD)
	p.add_box(Vector3(cx - door_w * 0.5 - 0.5, y, zf - 0.04), Vector3(cx - door_w * 0.5, y + 5.6, zf + 0.2), STONE)
	p.add_box(Vector3(cx + door_w * 0.5, y, zf - 0.04), Vector3(cx + door_w * 0.5 + 0.5, y + 5.6, zf + 0.2), STONE)
	p.add_box(Vector3(cx - door_w * 0.5 - 0.5, y + 5.0, zf - 0.04), Vector3(cx + door_w * 0.5 + 0.5, y + 5.8, zf + 0.2), STONE)
	for sx: float in [-1.0, 1.0]:
		var wx := cx + sx * 2.4
		p.add_box(Vector3(wx - 0.65, y + 7.4, zf - 0.02), Vector3(wx + 0.65, y + 9.8, zf + 0.06), OPENING)
		p.add_box(Vector3(wx - 0.9, y + 7.2, zf - 0.04), Vector3(wx + 0.9, y + 10.1, zf + 0.03), STONE)
	p.add_box(Vector3(cx - 1.0, y + 9.0, zf - 0.02), Vector3(cx + 1.0, y + 11.0, zf + 0.06), OPENING)
	p.add_box(Vector3(cx - 1.25, y + 8.75, zf - 0.04), Vector3(cx + 1.25, y + 11.25, zf + 0.03), STONE)
	# Adro com degraus de granito
	var g := batcher.mb("ground", at)
	for k in 3:
		var sz0 := z1 + 0.5 * k
		var top_y := y + 0.45 - 0.15 * k
		g.add_box(Vector3(cx - 8.0 + k * 0.3, y - 0.2, sz0), Vector3(cx + 8.0 - k * 0.3, top_y, sz0 + 0.5),
			Color.WHITE, Vector2(0, MeshBuilder.G_GRANITE))
		batcher.box_shape(Vector3(cx, (y - 0.2 + top_y) * 0.5, sz0 + 0.25), Vector3(16.0 - k * 0.6, top_y - y + 0.2, 0.5))
	# Iluminação da fachada
	for sx: float in [-1.0, 1.0]:
		var lx := cx + sx * 5.0
		p.add_box(Vector3(lx - 0.25, y, z1 + 2.2), Vector3(lx + 0.25, y + 0.3, z1 + 2.6), Color(1.0, 0.86, 0.62, 1.0), Vector2(3.0, 0.0))


# --- Mirante do Sabiá ------------------------------------------------------------------------------

static func _mirante(layout: CityLayout, batcher: CellBatcher, cfg: Dictionary) -> void:
	var c := Util.vec2(cfg.pos)
	var h := layout.surface_height(c.x, c.y)
	var hw := 4.5
	var hd := 3.4
	var center := Vector3(c.x + hw - 0.5, h, c.y + 0.5)
	var top := h + 0.06
	var m := batcher.mb("prop", center)
	var g := batcher.mb("ground", center)
	g.add_box(Vector3(center.x - hw, top - 0.35, center.z - hd), Vector3(center.x + hw, top, center.z + hd),
		Color.WHITE, Vector2(0, MeshBuilder.G_CONCRETE))
	batcher.box_shape(Vector3(center.x, top - 0.175, center.z), Vector3(hw * 2.0, 0.35, hd * 2.0))
	# pilares até o terreno
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var px := center.x + sx * (hw - 0.3)
			var pz := center.z + sz * (hd - 0.3)
			var gy := layout.terrain.height(px, pz)
			if gy < top - 0.4:
				m.add_box(Vector3(px - 0.2, gy - 0.5, pz - 0.2), Vector3(px + 0.2, top - 0.35, pz + 0.2), Color(0.62, 0.61, 0.58, 0.0))
	# guarda-corpo em volta, com a entrada a oeste, onde a escadaria chega
	var rail := Color(0.2, 0.22, 0.24, Materials.K_METAL)
	var edges := [
		[Vector3(center.x - hw, top, center.z + hd), Vector3(center.x + hw, top, center.z + hd)],
		[Vector3(center.x + hw, top, center.z - hd), Vector3(center.x + hw, top, center.z + hd)],
		[Vector3(center.x - hw, top, center.z - hd), Vector3(center.x + hw, top, center.z - hd)],
		[Vector3(center.x - hw, top, center.z - hd), Vector3(center.x - hw, top, c.y - 2.0)],
		[Vector3(center.x - hw, top, c.y + 2.0), Vector3(center.x - hw, top, center.z + hd)],
	]
	for e: Array in edges:
		var e0: Vector3 = e[0]
		var e1: Vector3 = e[1]
		m.add_tube(e0 + Vector3(0, 1.05, 0), e1 + Vector3(0, 1.05, 0), 0.035, 0.035, 6, rail)
		m.add_tube(e0 + Vector3(0, 0.55, 0), e1 + Vector3(0, 0.55, 0), 0.02, 0.02, 4, rail)
		var n := maxi(1, int(e0.distance_to(e1) / 1.5))
		for k in n + 1:
			var q := e0.lerp(e1, float(k) / n)
			m.add_cylinder(q, 0.03, 0.03, 1.05, 5, rail)
		var mid := (e0 + e1) * 0.5 + Vector3(0, 0.6, 0)
		var size := Vector3(absf(e1.x - e0.x) + 0.1, 1.2, absf(e1.z - e0.z) + 0.1)
		batcher.box_shape(mid, size)
	# bancos voltados para o mar e placa
	for k in 2:
		layout.props.append({"type": "bench", "pos": Vector3(center.x - 2.0 + k * 4.0, top, center.z + 1.0), "yaw": PI})
	batcher.add_sign({"text": String(cfg.get("name", "Mirante")).to_upper(), "pos": Vector3(center.x - hw + 0.6, top + 2.1, center.z - hd + 0.3),
		"yaw": PI, "width": 2.4, "height": 0.42, "color": Color(1, 1, 1), "bg": Color(0.1, 0.35, 0.3), "kind": "special"})
	m.add_cylinder(Vector3(center.x - hw + 0.6, top, center.z - hd + 0.24), 0.04, 0.04, 1.9, 6, rail)
	layout.ambient_spots.append({"pos": Vector3(center.x + 2.6, top, center.z + 2.2), "yaw": PI, "pose": "phone", "district": "sabia"})


# --- Morros no horizonte -----------------------------------------------------------------------------

static func _backdrop(layout: CityLayout, parent: Node3D) -> int:
	var mb := MeshBuilder.new()
	var noise := _hill_noise(layout)
	var count := 0
	for m: Dictionary in layout.data.get("backdrop", []):
		if m.type == "ridge":
			_ridge(mb, m, noise)
		else:
			_radial_mountain(mb, m, noise)
		count += 1
	var mi := mb.to_instance(Materials.get_material("rock"), "Morros", false)
	if mi != null:
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		parent.add_child(mi)
	return count


static func _hill_noise(layout: CityLayout) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = layout.seed_value + 77
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0 / 240.0
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	return noise


static func _profile(kind: String, t: float) -> float:
	match kind:
		"dome":
			return pow(maxf(0.0, 1.0 - pow(t, 2.8)), 0.48)
		"peak":
			return pow(maxf(0.0, 1.0 - pow(t, 1.6)), 1.8)
		"mesa":
			if t < 0.42:
				return 1.0 - 0.08 * t / 0.42
			if t < 0.54:
				return lerpf(0.92, 0.5, smoothstep(0.42, 0.54, t))
			return 0.5 * pow(maxf(0.0, 1.0 - (t - 0.54) / 0.46), 1.25)
	return maxf(0.0, 1.0 - t)


static func _radial_mountain(mb: MeshBuilder, m: Dictionary, noise: FastNoiseLite) -> void:
	var c := Util.vec2(m.center)
	var radius := float(m.radius)
	var height := float(m.height)
	var st := Util.vec2(m.get("stretch", [1.0, 1.0]))
	var rot := deg_to_rad(float(m.get("rot", 0.0)))
	var kind: String = m.type
	var rings := 16
	var segs := 56
	var amp := 0.03 if kind == "dome" else 0.07
	var pts := PackedVector3Array()
	for i in rings + 2:
		var t := minf(float(i) / rings, 1.0)
		var skirt := i == rings + 1
		for j in segs:
			var phi := TAU * j / segs
			var lx := cos(phi) * radius * (t if not skirt else 1.12) * st.x
			var lz := sin(phi) * radius * (t if not skirt else 1.12) * st.y
			var x := c.x + lx * cos(rot) - lz * sin(rot)
			var z := c.y + lx * sin(rot) + lz * cos(rot)
			var hgt := height * _profile(kind, t)
			hgt += noise.get_noise_2d(x, z) * height * amp * (1.0 - t * 0.6)
			if skirt:
				hgt = -12.0
			pts.append(Vector3(x, maxf(hgt, -12.0), z))
	_grid(mb, pts, segs, rings + 2, true)


static func _ridge(mb: MeshBuilder, m: Dictionary, noise: FastNoiseLite) -> void:
	var pts := _ridge_points(m, noise)
	_grid(mb, pts, ACROSS + 1, pts.size() / (ACROSS + 1), false)


## Os pontos da malha de uma serra: uma fila de ACROSS + 1 pontos, de um pé ao outro, por passo ao longo da crista.
static func _ridge_points(m: Dictionary, noise: FastNoiseLite) -> PackedVector3Array:
	var a := Util.vec2(m.a)
	var b := Util.vec2(m.b)
	var width := float(m.width)
	var height := float(m.height)
	var dir := (b - a).normalized()
	var side := Vector2(-dir.y, dir.x)
	var length := a.distance_to(b)
	var along := maxi(24, int(length / 55.0))
	var across := ACROSS
	var pts := PackedVector3Array()
	for i in along + 1:
		var s := float(i) / along
		var taper := smoothstep(0.0, 0.14, s) * smoothstep(1.0, 0.86, s)
		var center := a.lerp(b, s)
		var crest := 0.72 + 0.55 * (noise.get_noise_1d(s * length * 0.35 + 1000.0) * 0.5 + 0.5)
		for j in across + 1:
			var u := float(j) / across * 2.0 - 1.0
			var p := center + side * u * width * 0.62
			var prof := pow(maxf(0.0, 1.0 - u * u), 1.25)
			var hgt := height * crest * prof * taper
			hgt += noise.get_noise_2d(p.x, p.y) * height * 0.12 * prof * taper
			if j == 0 or j == across:
				hgt = -12.0
			pts.append(Vector3(p.x, maxf(hgt, -12.0), p.y))
	return pts


## Altura da encosta de uma serra (`pts` de _ridge_points) em `p`; −INF fora dela.
static func _ridge_height(m: Dictionary, pts: PackedVector3Array, p: Vector2) -> float:
	var a := Util.vec2(m.a)
	var b := Util.vec2(m.b)
	var dir := (b - a).normalized()
	var rows := pts.size() / (ACROSS + 1)
	var s := (p - a).dot(dir) / a.distance_to(b) * (rows - 1)
	var u := ((p - a).dot(Vector2(-dir.y, dir.x)) / (float(m.width) * 0.62) + 1.0) * 0.5 * ACROSS
	if s < 0.0 or s >= rows - 1 or u < 0.0 or u >= ACROSS:
		return -INF
	var i := int(s) * (ACROSS + 1) + int(u)
	return lerpf(lerpf(pts[i].y, pts[i + 1].y, u - int(u)), lerpf(pts[i + ACROSS + 1].y, pts[i + ACROSS + 2].y, u - int(u)), s - int(s))


## Malha suave (vértices compartilhados, normais por vértice) a partir de uma grade rows×cols.
static func _grid(mb: MeshBuilder, pts: PackedVector3Array, cols: int, rows: int, wrap: bool) -> void:
	var start := mb.verts.size()
	var nrm := PackedVector3Array()
	nrm.resize(pts.size())
	var cw := cols if wrap else cols - 1
	for r in rows - 1:
		for cc in cw:
			var i0 := r * cols + cc
			var i1 := r * cols + (cc + 1) % cols
			var i2 := (r + 1) * cols + (cc + 1) % cols
			var i3 := (r + 1) * cols + cc
			var fn := (pts[i1] - pts[i0]).cross(pts[i3] - pts[i0])
			if fn.y < 0.0:
				fn = -fn
			for idx: int in [i0, i1, i2, i3]:
				nrm[idx] += fn
	for i in pts.size():
		var n := nrm[i].normalized() if nrm[i].length_squared() > 0.0 else Vector3.UP
		mb.verts.append(pts[i])
		mb.normals.append(n)
		mb.colors.append(Color.WHITE)
		mb.uvs.append(Vector2(pts[i].x, pts[i].z) * 0.01)
		mb.uv2s.append(Vector2.ZERO)
	for r in rows - 1:
		for cc in cw:
			var i0 := r * cols + cc
			var i1 := r * cols + (cc + 1) % cols
			var i2 := (r + 1) * cols + (cc + 1) % cols
			var i3 := (r + 1) * cols + cc
			for tri in [[i0, i1, i2], [i0, i2, i3]]:
				var pa := pts[tri[0]]
				var pb := pts[tri[1]]
				var pc := pts[tri[2]]
				var up := nrm[tri[0]] + nrm[tri[1]] + nrm[tri[2]]
				if (pb - pa).cross(pc - pa).dot(up) > 0.0:
					mb.indices.append_array([start + tri[0], start + tri[2], start + tri[1]])
				else:
					mb.indices.append_array([start + tri[0], start + tri[1], start + tri[2]])


# --- Cidade distante (além dos limites jogáveis) ------------------------------------------------------

static func _far_city(layout: CityLayout, batcher: CellBatcher, parent: Node3D) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = layout.seed_value + 991
	var ext := TerrainBuilder.EXTENT
	# Chão distante ao redor do terreno (abaixo do nível da cidade, acima do mar)
	var land := MeshBuilder.new()
	var y := -0.25
	var big := 5200.0
	var col := Color(0.0, 0.35, 0.3, 0.0)
	var bay := layout.terrain.bay_x(ext.position.y)                 # a terra acaba na margem da baía, a leste
	var strips := [
		Rect2(-big, -big, big + minf(bay, big), big - absf(ext.position.y)),
		Rect2(-big, ext.position.y, big - absf(ext.position.x), 250.0 - ext.position.y),
	]
	for r: Rect2 in strips:
		land.add_floor(r.position.x, r.position.y, r.end.x, r.end.y, y, col, Vector2.ZERO)
	if bay < big:
		land.add_wall(Vector2(bay, -big), Vector2(bay, ext.position.y), -6.0, y, 0.0, Color(0.0, 0.0, 0.0, 1.0), Vector2.ZERO, Vector3.RIGHT)
	var mi := land.to_instance(Materials.get_material("terrain"), "TerraDistante", false)
	if mi != null:
		parent.add_child(mi)
	# Prédios de preenchimento: Centro/Porto ao norte, Zona Sul a oeste, Botafogo a nordeste
	var regions := [
		{"rect": Rect2(-1000, -1060, 1900, 470), "h": [9.0, 34.0], "styles": [MeshBuilder.STYLE_COLONIAL_COMMERCIAL, MeshBuilder.STYLE_OFFICE, MeshBuilder.STYLE_RES_MODERN], "palette": "colonial"},
		{"rect": Rect2(-1240, -620, 600, 820), "h": [12.0, 42.0], "styles": [MeshBuilder.STYLE_RES_MODERN, MeshBuilder.STYLE_RES_COMMERCIAL], "palette": "zona_sul"},
		{"rect": Rect2(560, -1000, 700, 520), "h": [10.0, 38.0], "styles": [MeshBuilder.STYLE_RES_MODERN, MeshBuilder.STYLE_OFFICE], "palette": "zona_sul"},
	]
	var bounds := layout.regions[0].bounds.grow(18.0)
	var ridges: Array = (layout.data.get("backdrop", []) as Array).filter(func(m: Dictionary) -> bool: return m.type == "ridge")
	var slopes := ridges.map(func(m: Dictionary) -> PackedVector3Array: return _ridge_points(m, _hill_noise(layout)))
	var count := 0
	for reg: Dictionary in regions:
		var rr: Rect2 = reg.rect
		var palette: Array = CityLayout.PALETTES.get(reg.palette, ["#D8D2C4"])
		var cell := 24.0
		var gx := rr.position.x
		while gx < rr.end.x:
			var gz := rr.position.y
			while gz < rr.end.y:
				var street := fmod(absf(gx - rr.position.x), cell * 4.0) < 1.0 or fmod(absf(gz - rr.position.y), cell * 4.0) < 1.0
				if street or rng.randf() < 0.18:
					gz += cell
					continue
				var w := rng.randf_range(11.0, 20.0)
				var d := rng.randf_range(11.0, 20.0)
				var x0 := gx + rng.randf_range(1.0, cell - w * 0.6)
				var z0 := gz + rng.randf_range(1.0, cell - d * 0.6)
				var r := Rect2(x0, z0, w, d)
				gz += cell
				if bounds.intersects(r):
					continue
				var c := r.get_center()
				var base := y
				if ext.has_point(c):
					var hmax := -INF
					var hmin := INF
					for q: Vector2 in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), c]:
						var th := layout.terrain.height(q.x, q.y)
						hmax = maxf(hmax, th)
						hmin = minf(hmin, th)
					if hmax > 2.5 or hmin < layout.water_level + 0.3:
						continue
					base = hmin
				if _near_backdrop(layout, c):
					continue
				var hr: Array = reg.h
				var dist := maxf(0.0, -c.y - 600.0) + maxf(0.0, -c.x - 640.0)
				var hgt := rng.randf_range(float(hr[0]), float(hr[1])) * (1.0 + minf(dist / 900.0, 0.6))
				var styles: Array = reg.styles
				var style: int = styles[rng.randi() % styles.size()]
				var wall := Util.color(palette[rng.randi() % palette.size()])
				var look := rng.randf() * 100.0
				# por último, para o sorteio dos outros prédios não mudar quando o mapa cresce
				if r.end.x > layout.terrain.bay_x(c.y) - 12.0 or layout.regions.slice(1).any(func(o: CityLayout.Region) -> bool:
						return o.bounds.grow(18.0).intersects(r)):
					continue
				# no pé da serra o prédio assenta na encosta; onde ela é alta ou íngreme, não há prédio
				var low := INF
				var high := -INF
				for q: Vector2 in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
					for k in ridges.size():
						var th := maxf(_ridge_height(ridges[k], slopes[k], q), base)
						low = minf(low, th)
						high = maxf(high, th)
				if not ridges.is_empty():
					if high - low > 7.0 or low > 40.0:
						continue
					base = low
				var f := batcher.mb("facade", Vector3(c.x, 0, c.y))
				f.add_building(r.position.x, r.position.y, r.end.x, r.end.y, base - 0.3, base + hgt, base, wall, look, style)
				count += 1
			gx += cell
	return count


static func _near_backdrop(layout: CityLayout, p: Vector2) -> bool:
	for m: Dictionary in layout.data.get("backdrop", []):
		if m.type == "ridge":
			continue
		var c := Util.vec2(m.center)
		if p.distance_to(c) < float(m.radius) * 1.15:
			return true
	return false
