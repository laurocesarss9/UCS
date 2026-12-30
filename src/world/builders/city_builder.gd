class_name CityBuilder
extends RefCounted
## Cidade formal: asfalto, sinalização, calçadas (pedra portuguesa / granito), meios-fios,
## prédios (fachadas procedurais, telhados, casas de máquinas), muros e lotes com interior.

const WHITE := Color(0.92, 0.92, 0.9)
const YELLOW := Color(0.95, 0.75, 0.15)


static func build(layout: CityLayout, batcher: CellBatcher) -> Dictionary:
	var stats := {"roads": 0, "buildings": 0, "interiors": 0, "shops": 0}
	for rd in layout.roads:
		_road(layout, batcher, rd)
		stats.roads += 1
	for cr in layout.crossings:
		_crossing(batcher, cr)
	for l in layout.streets.lanes:
		if l.junction == null:
			_lane_paint(layout, batcher, l)
	for bay: Dictionary in layout.entries("bays"):
		_bay(batcher, bay)
	for blk in layout.blocks:
		if blk.city:
			_block(layout, batcher, blk)
	for lot in layout.lots:
		if lot.get("collision_only", false):
			var r: Rect2 = lot.rect
			batcher.box_shape(Vector3(r.get_center().x, float(lot.height) * 0.5, r.get_center().y),
				Vector3(r.size.x, float(lot.height), r.size.y))
			continue
		if lot.get("interior", "") != "":
			InteriorBuilder.build_lot(layout, batcher, lot)
			stats.interiors += 1
		elif int(lot.get("shop_index", -1)) >= 0:
			ShopBuilder.build_shell(batcher, lot, layout.shops[int(lot.shop_index)])
			stats.shops += 1
		else:
			building(batcher, lot)
		stats.buildings += 1
	for wall in layout.walls:
		_wall(batcher, wall)
	return stats


# --- Ruas ----------------------------------------------------------------------------------------

static func _road(layout: CityLayout, batcher: CellBatcher, rd: Dictionary) -> void:
	var r: Rect2 = rd.rect
	var c3 := Vector3(r.get_center().x, 0, r.get_center().y)
	var g := batcher.mb("ground", c3)
	g.add_floor(r.position.x, r.position.y, r.end.x, r.end.y, 0.0, Color.WHITE, Vector2(0, MeshBuilder.G_ASPHALT))
	batcher.box_shape(Vector3(c3.x, -0.25, c3.z), Vector3(r.size.x, 0.5, r.size.y))
	if rd.kind != "segment":
		return
	var along_x: bool = rd.axis == "x"
	var length := r.size.x if along_x else r.size.y
	var width := r.size.y if along_x else r.size.x
	var y := 0.012
	if width >= 20.0:
		# Avenida com canteiro central (Rua dos Arcos)
		var mw := 4.6
		var m0 := (r.get_center().y if along_x else r.get_center().x) - mw * 0.5
		var mrect := Rect2(r.position.x, m0, r.size.x, mw) if along_x else Rect2(m0, r.position.y, mw, r.size.y)
		_raised(batcher, mrect, layout.sidewalk_h, MeshBuilder.G_CONCRETE)
		for side: float in [-1.0, 1.0]:
			_dashes(g, r, along_x, side * (mw * 0.5 + 3.4), length, y, WHITE)
	elif rd.has("lanes") and rd.has("oneway"):
		# larga e de mão única: uma linha entre cada duas faixas e as vagas dos lados
		var offs := RoadNetwork.lane_offsets(rd)
		for i in offs.size() - 1:
			_dashes(g, r, along_x, (offs[i] + offs[i + 1]) * 0.5, length, y, WHITE)
		if RoadNetwork.parks(rd):
			for side: float in [-1.0, 1.0]:
				_dashes(g, r, along_x, side * (width * 0.5 - 2.25), length, y, WHITE, 1.2, 3.6)
	elif width >= 14.0:
		_line(g, r, along_x, -0.14, length, y, YELLOW)
		_line(g, r, along_x, 0.14, length, y, YELLOW)
		_dashes(g, r, along_x, -3.9, length, y, WHITE)
		_dashes(g, r, along_x, 3.9, length, y, WHITE)
	else:
		# rua de mão única: só as vagas dos dois lados; as setas saem das faixas (_lane_paint)
		for side: float in [-1.0, 1.0]:
			_dashes(g, r, along_x, side * (width * 0.5 - 2.25), length, y, WHITE, 1.2, 3.6)


static func _line(g: MeshBuilder, r: Rect2, along_x: bool, offset: float, length: float, y: float, col: Color) -> void:
	var c := r.get_center()
	var hw := 0.06
	if along_x:
		g.add_floor(r.position.x + 1.0, c.y + offset - hw, r.end.x - 1.0, c.y + offset + hw, y, col, Vector2(0, MeshBuilder.G_PAINT))
	else:
		g.add_floor(c.x + offset - hw, r.position.y + 1.0, c.x + offset + hw, r.end.y - 1.0, y, col, Vector2(0, MeshBuilder.G_PAINT))


static func _dashes(g: MeshBuilder, r: Rect2, along_x: bool, offset: float, length: float, y: float, col: Color,
		dash: float = 3.0, step: float = 7.0) -> void:
	var c := r.get_center()
	var hw := 0.06
	var t := 6.0
	while t + dash < length - 6.0:
		if along_x:
			g.add_floor(r.position.x + t, c.y + offset - hw, r.position.x + t + dash, c.y + offset + hw, y, col, Vector2(0, MeshBuilder.G_PAINT))
		else:
			g.add_floor(c.x + offset - hw, r.position.y + t, c.x + offset + hw, r.position.y + t + dash, y, col, Vector2(0, MeshBuilder.G_PAINT))
		t += step


## O que uma faixa pinta no chão: a linha de retenção e as setas de para onde se pode ir.
static func _lane_paint(layout: CityLayout, batcher: CellBatcher, l: RoadNetwork.Lane) -> void:
	var end := l.pts[l.pts.size() - 1]
	var paint := Vector2(0, MeshBuilder.G_PAINT)
	var right := Vector3(-l.end_dir.z, 0, l.end_dir.x)                 # o que se pinta fica nas retas das pontas
	var place := func(at: Vector3, u: float, v: float) -> Vector3:     # u = para a frente, v = para a direita
		return at + l.end_dir * u + right * v + Vector3(0, 0.0125, 0)
	var quad := func(g: MeshBuilder, at: Vector3, u0: float, u1: float, v0: float, v1: float) -> void:
		var a: Vector3 = place.call(at, u0, v0)
		var b: Vector3 = place.call(at, u1, v1)
		g.add_floor(minf(a.x, b.x), minf(a.z, b.z), maxf(a.x, b.x), maxf(a.z, b.z), a.y, WHITE, paint)
	if l.to != null and l.open and not (l.to.stop_sign and l.group == 0):      # a avenida não para onde a rua tem placa de pare
		var half := 1.9 if l.count > 1 else 1.7
		quad.call(batcher.mb("ground", end), end, 0.35, 0.75, -half, half)
	if l.length < 26.0 or not l.open:
		return
	# setas: uma antes do cruzamento (para onde se pode ir) e uma no começo (a mão da rua)
	var turns := {}
	for t in l.next:
		turns[t.turn] = true
	for at: Vector3 in ([end - l.end_dir * 9.0, l.pts[0] + l.dir * 7.0] if l.count == 1 else [end - l.end_dir * 12.0]):
		var g := batcher.mb("ground", at)
		var ways: Dictionary = turns if at.distance_to(end) < 14.0 else {RoadNetwork.Turn.STRAIGHT: true}
		quad.call(g, at, -1.6, 0.4, -0.08, 0.08)
		for way: int in ways:
			match way:
				RoadNetwork.Turn.STRAIGHT:
					quad.call(g, at, 0.4, 1.1, -0.08, 0.08)
					g.add_tri(place.call(at, 1.0, -0.34), place.call(at, 2.1, 0.0), place.call(at, 1.0, 0.34), Vector3.UP, WHITE,
						Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, paint)
				RoadNetwork.Turn.LEFT, RoadNetwork.Turn.RIGHT, RoadNetwork.Turn.BACK:
					var side := 1.0 if way == RoadNetwork.Turn.RIGHT else -1.0
					quad.call(g, at, 0.22, 0.4, minf(0.0, side * 0.55), maxf(0.0, side * 0.55))
					g.add_tri(place.call(at, -0.1, side * 0.5), place.call(at, 0.31, side * 1.25), place.call(at, 0.72, side * 0.5), Vector3.UP, WHITE,
						Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, paint)


static func _crossing(batcher: CellBatcher, cr: Dictionary) -> void:
	var r: Rect2 = cr.rect
	var g := batcher.mb("ground", Vector3(r.get_center().x, 0, r.get_center().y))
	var y := 0.013
	if cr.stripes_along == "z":
		var z := r.position.y
		while z + 0.5 <= r.end.y:
			g.add_floor(r.position.x, z, r.end.x, z + 0.5, y, WHITE, Vector2(0, MeshBuilder.G_PAINT))
			z += 1.0
	else:
		var x := r.position.x
		while x + 0.5 <= r.end.x:
			g.add_floor(x, r.position.y, x + 0.5, r.end.y, y, WHITE, Vector2(0, MeshBuilder.G_PAINT))
			x += 1.0


## Laje elevada (calçada, canteiro) com meio-fio e colisão.
static func _raised(batcher: CellBatcher, r: Rect2, h: float, kind: int) -> void:
	var c3 := Vector3(r.get_center().x, 0, r.get_center().y)
	var g := batcher.mb("ground", c3)
	g.add_floor(r.position.x, r.position.y, r.end.x, r.end.y, h, Color.WHITE, Vector2(0, kind))
	_curbs(g, r, h)
	batcher.box_shape(Vector3(c3.x, (h - 0.3) * 0.5, c3.z), Vector3(r.size.x, h + 0.3, r.size.y))


## O degrau em volta da calçada. `holes`: por onde uma via passa rente ao chão (CityLayout.openings).
static func _curbs(g: MeshBuilder, r: Rect2, h: float, holes: Array[Rect2] = []) -> void:
	var uv := Vector2(0, MeshBuilder.G_CURB)
	for piece in Util.rect_minus(r, holes):
		var x0 := piece.position.x
		var x1 := piece.end.x
		var z0 := piece.position.y
		var z1 := piece.end.y
		for side: Array in [[Vector2(x0, z1), Vector2(x1, z1), Vector3.BACK], [Vector2(x1, z1), Vector2(x1, z0), Vector3.RIGHT],
				[Vector2(x1, z0), Vector2(x0, z0), Vector3.FORWARD], [Vector2(x0, z0), Vector2(x0, z1), Vector3.LEFT]]:
			var mid: Vector2 = ((side[0] as Vector2) + side[1]) * 0.5 + Vector2(side[2].x, side[2].z) * 0.05
			if not r.has_point(mid) or holes.any(func(o: Rect2) -> bool: return o.has_point(mid)):
				g.add_wall(side[0], side[1], -0.2, h, 0.0, Color.WHITE, uv, side[2])


## Vaga reservada, junto ao meio-fio: contorno amarelo e listras nas pontas. {rect: [x0, z0, x1, z1]}
static func _bay(batcher: CellBatcher, bay: Dictionary) -> void:
	var b: Array = bay.rect
	var x0 := float(b[0])
	var z0 := float(b[1])
	var x1 := float(b[2])
	var z1 := float(b[3])
	var g := batcher.mb("ground", Vector3((x0 + x1) * 0.5, 0, (z0 + z1) * 0.5))
	var paint := Vector2(0, MeshBuilder.G_PAINT)
	var t := 0.12
	for r: Array in [[x0, z0, x0 + t, z1], [x1 - t, z0, x1, z1], [x0, z1 - t, x1, z1], [(x0 + x1 - t) * 0.5, z0, (x0 + x1 + t) * 0.5, z1]]:
		g.add_floor(r[0], r[1], r[2], r[3], 0.013, YELLOW, paint)
	for e: float in [x0 - 0.55, x0 - 1.1, x1 + 0.55 - t, x1 + 1.1 - t]:
		g.add_floor(e, z0, e + t, z1, 0.013, YELLOW, paint)


# --- Quadras -------------------------------------------------------------------------------------

static func _block(layout: CityLayout, batcher: CellBatcher, blk: Dictionary) -> void:
	var r: Rect2 = blk.rect
	var inner: Rect2 = blk.inner
	var h := layout.sidewalk_h
	var c3 := Vector3(r.get_center().x, 0, r.get_center().y)
	var g := batcher.mb("ground", c3)
	var walk := MeshBuilder.G_GRANITE if blk.style == "colonial" else MeshBuilder.G_MOSAIC
	var center_kind := MeshBuilder.G_CONCRETE
	match blk.special:
		"praca":
			walk = MeshBuilder.G_MOSAIC
			center_kind = MeshBuilder.G_MOSAIC
		"praca_small":
			center_kind = MeshBuilder.G_GRANITE
		"base":
			center_kind = MeshBuilder.G_CONCRETE
		"patio":
			center_kind = MeshBuilder.G_YARD
		"plano":
			center_kind = PlanBuilder.KINDS[String(YardLayout.plan_of(blk).get("floor", "concrete"))]
	var uvw := Vector2(0, walk)
	var e := 0.2  # faixa de granito do meio-fio
	# Faixa externa (meio-fio) e calçada
	var x0 := r.position.x
	var x1 := r.end.x
	var z0 := r.position.y
	var z1 := r.end.y
	var curb := Vector2(0, MeshBuilder.G_CURB)
	var holes := layout.openings(r)
	for part: Array in [[x0, z0, x1, z0 + e, curb], [x0, z1 - e, x1, z1, curb], [x0, z0 + e, x0 + e, z1 - e, curb], [x1 - e, z0 + e, x1, z1 - e, curb],
			[x0 + e, z0 + e, x1 - e, inner.position.y, uvw], [x0 + e, inner.end.y, x1 - e, z1 - e, uvw],
			[x0 + e, inner.position.y, inner.position.x, inner.end.y, uvw], [inner.end.x, inner.position.y, x1 - e, inner.end.y, uvw],
			[inner.position.x, inner.position.y, inner.end.x, inner.end.y, Vector2(0, center_kind)]]:
		for p in Util.rect_minus(Rect2(part[0], part[1], float(part[2]) - float(part[0]), float(part[3]) - float(part[1])), holes):
			g.add_floor(p.position.x, p.position.y, p.end.x, p.end.y, h, Color.WHITE, part[4])
	_curbs(g, r, h, holes)
	for p in Util.rect_minus(r, holes):
		batcher.box_shape(Vector3(p.get_center().x, (h - 0.3) * 0.5, p.get_center().y), Vector3(p.size.x, h + 0.3, p.size.y))
	if blk.special == "praca":
		# canteiros de grama nas laterais do largo
		for side in 2:
			var gx := inner.position.x + 2.0 if side == 0 else inner.end.x - 10.0
			g.add_floor(gx, inner.position.y + 36.0, gx + 8.0, inner.end.y - 2.0, h + 0.02, Color.WHITE, Vector2(0, MeshBuilder.G_GRASS))


# --- Prédios -------------------------------------------------------------------------------------

## Prédio do lote. skip_faces: máscara de faces omitidas (1 sul, 2 leste, 4 norte, 8 oeste);
## collide = false deixa a colisão para quem chamou (lojas com interior).
static func building(batcher: CellBatcher, lot: Dictionary, skip_faces: int = 0, collide: bool = true) -> void:
	var r: Rect2 = lot.rect
	var gy := float(lot.ground_y)
	var top := gy + float(lot.height)
	var style := int(lot.style)
	var seed := float(lot.seed)
	var c3 := Vector3(r.get_center().x, 0, r.get_center().y)
	var f := batcher.mb("facade", c3)
	var x0 := r.position.x
	var z0 := r.position.y
	var x1 := r.end.x
	var z1 := r.end.y
	var roof_style := MeshBuilder.STYLE_ROOF_FLAT
	f.add_building(x0, z0, x1, z1, 0.0, top, gy, lot.color, seed, style, roof_style, lot.roof_color, skip_faces)
	if collide:
		batcher.box_shape(Vector3(c3.x, top * 0.5, c3.z), Vector3(r.size.x, top, r.size.y))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed * 1000.0)
	if lot.roof == "hip":
		f.add_hip_roof(x0, z0, x1, z1, top, minf(r.size.x, r.size.y) * 0.28, Color(0.62, 0.3, 0.18), seed)
	elif lot.height > 14.0:
		# casa de máquinas, caixa d'água e mureta da cobertura
		var mw := minf(5.0, r.size.x * 0.4)
		var md := minf(4.0, r.size.y * 0.4)
		var mx := lerpf(x0 + mw * 0.5 + 1.0, x1 - mw * 0.5 - 1.0, rng.randf())
		var mz := lerpf(z0 + md * 0.5 + 1.0, z1 - md * 0.5 - 1.0, rng.randf())
		f.add_building(mx - mw * 0.5, mz - md * 0.5, mx + mw * 0.5, mz + md * 0.5, top, top + 3.0, top,
			(lot.color as Color).darkened(0.08), seed + 1.0, MeshBuilder.STYLE_PLAIN)
		if rng.randf() < 0.6:
			var tx := lerpf(x0 + 2.0, x1 - 4.0, rng.randf())
			var tz := lerpf(z0 + 2.0, z1 - 3.0, rng.randf())
			f.add_building(tx, tz, tx + 2.6, tz + 1.8, top, top + 1.6, top, Color(0.74, 0.73, 0.7), seed + 2.0, MeshBuilder.STYLE_PLAIN)
		_parapet(f, r, top, (lot.color as Color).darkened(0.05), seed)
	# Toldo de loja de rua (letreiro vem como Label3D)


static func _parapet(f: MeshBuilder, r: Rect2, top: float, col: Color, seed: float) -> void:
	var t := 0.22
	var h := 0.9
	var x0 := r.position.x
	var z0 := r.position.y
	var x1 := r.end.x
	var z1 := r.end.y
	var uv := Vector2(seed, MeshBuilder.STYLE_PLAIN)
	# faces internas da mureta (a externa é a própria fachada que sobe 0,9 m)
	f.add_wall(Vector2(x0 + t, z1 - t), Vector2(x1 - t, z1 - t), top, top + h, top, col, uv, Vector3.FORWARD)
	f.add_wall(Vector2(x1 - t, z1 - t), Vector2(x1 - t, z0 + t), top, top + h, top, col, uv, Vector3.LEFT)
	f.add_wall(Vector2(x1 - t, z0 + t), Vector2(x0 + t, z0 + t), top, top + h, top, col, uv, Vector3.BACK)
	f.add_wall(Vector2(x0 + t, z0 + t), Vector2(x0 + t, z1 - t), top, top + h, top, col, uv, Vector3.RIGHT)
	f.add_wall(Vector2(x0, z1), Vector2(x1, z1), top, top + h, top, col, uv, Vector3.BACK)
	f.add_wall(Vector2(x1, z1), Vector2(x1, z0), top, top + h, top, col, uv, Vector3.RIGHT)
	f.add_wall(Vector2(x1, z0), Vector2(x0, z0), top, top + h, top, col, uv, Vector3.FORWARD)
	f.add_wall(Vector2(x0, z0), Vector2(x0, z1), top, top + h, top, col, uv, Vector3.LEFT)
	var cap := Vector2(seed, MeshBuilder.STYLE_ROOF_FLAT)
	f.add_floor(x0, z0, x1, z0 + t, top + h, col, cap)
	f.add_floor(x0, z1 - t, x1, z1, top + h, col, cap)
	f.add_floor(x0, z0 + t, x0 + t, z1 - t, top + h, col, cap)
	f.add_floor(x1 - t, z0 + t, x1, z1 - t, top + h, col, cap)


# --- Muros ---------------------------------------------------------------------------------------

static func _wall(batcher: CellBatcher, wall: Dictionary) -> void:
	var a: Vector2 = wall.a
	var b: Vector2 = wall.b
	var y0 := float(wall.y0)
	var y1 := float(wall.y1)
	var n: Vector2 = wall.get("normal", Vector2.ZERO)
	var t := 0.22
	var mid := (a + b) * 0.5
	var c3 := Vector3(mid.x, 0, mid.y)
	var f := batcher.mb("facade", c3)
	var col := Color(0.86, 0.84, 0.78) if wall.kind == "muro_base" else Color(0.78, 0.76, 0.7)
	if wall.kind == "muro_base":
		col = Color(0.9, 0.88, 0.82)
	col = wall.get("color", col)
	var uv := Vector2(mid.x * 0.13, MeshBuilder.STYLE_PLAIN)
	# o muro fica por dentro da borda (n aponta para fora da quadra)
	var a_in := a - n * t
	var b_in := b - n * t
	var out3 := Vector3(n.x, 0, n.y)
	f.add_wall(a, b, y0, y1, y0, col, uv, out3)
	f.add_wall(b_in, a_in, y0, y1, y0, col, uv, -out3)
	f.add_quad(Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), Vector3(b_in.x, y1, b_in.y), Vector3(a_in.x, y1, a_in.y),
		Vector3.UP, col.darkened(0.1), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2(0, MeshBuilder.STYLE_ROOF_FLAT))
	var length := a.distance_to(b)
	var dir := (b - a) / maxf(length, 0.001)
	var basis := Basis(Vector3.UP, atan2(dir.x, dir.y))
	var center := (a + b) * 0.5 - n * t * 0.5
	batcher.box_shape(Vector3(center.x, (y0 + y1) * 0.5, center.y), Vector3(t, y1 - y0, length), basis)
	# onde o muro abre para uma passagem, um pilar arremata a ponta
	var posts: Array = wall.get("posts", [false, false])
	for k in 2:
		if posts[k]:
			var at := (b if k == 1 else a) - n * t * 0.5
			var size := Vector3(YardLayout.PILLAR, y1 - y0 + 0.12, YardLayout.PILLAR)
			var c := Vector3(at.x, y0 + size.y * 0.5, at.y)
			batcher.mb("prop", c).add_box(c - size * 0.5, c + size * 0.5, YardProps.paint(col.darkened(0.12), Materials.K_MATTE))
			batcher.box_shape(c, size)
