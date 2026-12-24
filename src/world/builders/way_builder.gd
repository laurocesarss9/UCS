class_name WayBuilder
extends RefCounted
## Constrói as vias por trajeto (RoadWay): a pista e a pintura, as muretas, o tabuleiro do elevado com os pilares, as
## rampas entre muros, o túnel com as duas bocas e a trincheira por onde se chega a ele. Tudo sai de perfis (afastamento
## do eixo, altura sobre a pista) arrastados pelo trajeto; o que é de dentro do túnel vai para os materiais "tunnel_*",
## que não recebem sol nem chuva. O que fica solto em cima (postes, placas) é da camada de detalhe, como na cidade.

const PLAIN := MeshBuilder.STYLE_PLAIN
const CONCRETE := Color(0.62, 0.605, 0.57)
const CONCRETE_DARK := Color(0.5, 0.49, 0.46)
const GRANITE := Color(0.66, 0.62, 0.57)
const TILE := Color(0.86, 0.87, 0.85)
const TILE_BLUE := Color(0.2, 0.36, 0.55)
const TILE_SKY := Color(0.55, 0.68, 0.76)
const VAULT := Color(0.56, 0.55, 0.52)
const WHITE := CityBuilder.WHITE
const YELLOW := CityBuilder.YELLOW
const PAINT_Y := 0.012
const STEP := 8.0            # nenhum trecho construído é mais comprido que isto (m)
const EDGE := WayLayout.RAIL                     # espessura da mureta
const RAIL_H := WayLayout.RAIL_H
const FASCIA := 0.32         # altura da borda do tabuleiro
const WALL_H := 3.4          # no túnel, onde a parede vira abóbada
const ARCH := 14             # faces da abóbada
const PANEL := 2.1           # largura dos painéis de azulejo do túnel
const DOOR := 0.7            # quanto a boca do túnel sai da rocha
## Mural dos pilares: três cores de cada vez, em triângulos.
const MURALS := [["#1F5C7A", "#E8B23A", "#F1E9D6"], ["#B5402E", "#F0D9A8", "#2E3B4E"], ["#2F7D5B", "#F2E3BC", "#D9622B"],
	["#5B3A78", "#E9A9B8", "#F4EBD9"], ["#20586B", "#E0683C", "#F2E8CF"]]

var layout: CityLayout
var batcher: CellBatcher
var way: RoadWay
var hw := 8.0


static func build(city: CityLayout, cells: CellBatcher) -> Dictionary:
	var meters := 0.0
	for w in city.ways:
		var b := WayBuilder.new()
		b.layout = city
		b.batcher = cells
		b.way = w
		b.hw = w.width * 0.5
		b._build()
		meters += w.length
	for p in city.pillars:
		_pillar(cells, p)
	return {"metros": roundi(meters), "pilares": city.pillars.size()}


func _build() -> void:
	for p in way.parts:
		var from := float(p.from)
		var to := float(p.to)
		if p.kind == RoadWay.Part.TUNNEL:
			_road("tunnel_ground", from, to)
			_tunnel(from, to)
			_mouth(from, -1.0)
			_mouth(to, 1.0)
			_rail_ends(from, 1.0, hw - 0.19)
			_rail_ends(to, -1.0, hw - 0.19)
		else:
			_road("ground", from, to)
			_open_air(from, to)
	for c: Dictionary in layout.entries("cuts"):
		if float(c.level) < 0.5:
			_trench(c)


# ------------------------------------------------------------------ perfis arrastados

## Os metros em que um trecho é cortado: os pontos do eixo e, entre eles, no máximo `step`.
func _rings(from: float, to: float, step: float = STEP) -> PackedFloat32Array:
	var out := PackedFloat32Array([from])
	var marks := PackedFloat32Array()
	for c in way.cum:
		if c > from + 0.05 and c < to - 0.05:
			marks.append(c)
	marks.append(to)
	for m in marks:
		var a := out[out.size() - 1]
		var n := ceili((m - a) / step - 0.01)
		for k in range(1, n + 1):
			out.append(lerpf(a, m, float(k) / n))
	return out


func _right(s: float) -> Vector3:
	var d := way.heading(s)
	return Vector3(-d.z, 0.0, d.x)


func _at(s: float, p: Vector2) -> Vector3:
	return way.at(s, p.x) + Vector3(0.0, p.y, 0.0)


## Uma faixa entre as linhas `a` e `b` (afastamento, altura sobre a pista), de `s0` a `s1`. A face visível é a da esquerda de
## quem vai de `a` para `b` olhando no sentido da via; `v` soma à altura que o material usa para a sujeira do pé da parede.
func _band(mat: String, s0: float, s1: float, a: Vector2, b: Vector2, col: Color, kind: int, solid: bool = false, v: float = 0.0,
		a1: Vector2 = Vector2.INF, b1: Vector2 = Vector2.INF) -> void:
	if a1 == Vector2.INF:
		a1 = a
		b1 = b
	var p := PackedVector3Array([_at(s0, a), _at(s1, a1), _at(s1, b1), _at(s0, b)])
	var d := (b - a).normalized() if a.distance_squared_to(b) > 0.0001 else (b1 - a1).normalized()
	var n := (_right((s0 + s1) * 0.5) * -d.y + Vector3.UP * d.x).normalized()
	var wide := a.distance_to(b)
	var mid := (p[0] + p[2]) * 0.5
	var y0 := maxf(minf(a.y, b.y), 0.0) + v
	var lying := absf(d.y) < 0.3
	batcher.mb(mat, mid).add_quad(p[0], p[1], p[2], p[3], n, col,
		Vector2(s0, y0 if lying else a.y + v), Vector2(s1, y0 if lying else a1.y + v),
		Vector2(s1, y0 + wide if lying else b1.y + v), Vector2(s0, y0 + wide if lying else b.y + v), Vector2(s0 * 0.013, kind))
	if solid:
		batcher.quad_faces(p[0], p[1], p[2], p[3])


func _sweep(mat: String, rings: PackedFloat32Array, line: Array, col: Color, kind: int, solid: bool = false, v: float = 0.0) -> void:
	for i in rings.size() - 1:
		for k in line.size() - 1:
			_band(mat, rings[i], rings[i + 1], line[k], line[k + 1], col, kind, solid, v)


# ------------------------------------------------------------------ pista

func _road(mat: String, from: float, to: float) -> void:
	var rings := _rings(from, to)
	for i in rings.size() - 1:
		_band(mat, rings[i], rings[i + 1], Vector2(-hw, 0.0), Vector2(hw, 0.0), Color.WHITE, MeshBuilder.G_ASPHALT, true)
	var edge := hw - 0.34
	for side: float in [-1.0, 1.0]:
		_paint(mat, rings, side * edge, 0.06, WHITE)
		_paint(mat, rings, side * 0.14, 0.06, YELLOW)
	for i in way.lanes.size() - 1:
		var between := (way.lanes[i] + way.lanes[i + 1]) * 0.5
		var s := ceilf(from / 9.0) * 9.0 + 3.0
		while s + 3.0 < to:
			for side: float in [-1.0, 1.0]:
				_paint(mat, _rings(s, s + 3.0), side * between, 0.07, WHITE)
			s += 9.0


func _paint(mat: String, rings: PackedFloat32Array, off: float, half: float, col: Color) -> void:
	for i in rings.size() - 1:
		_band(mat, rings[i], rings[i + 1], Vector2(off - half, PAINT_Y), Vector2(off + half, PAINT_Y), col, MeshBuilder.G_PAINT)


# ------------------------------------------------------------------ elevado e rampas

## Fora do túnel: ao nível da rua não há o que construir; pouco acima dele, a rampa entre dois muros; dali para cima, o
## tabuleiro sobre os pilares.
func _open_air(from: float, to: float) -> void:
	var rings := _rings(from, to, 6.0)
	var was := -1
	for i in rings.size() - 1:
		var s0 := rings[i]
		var s1 := rings[i + 1]
		var high := WayLayout.gap(layout, way, (s0 + s1) * 0.5)
		var kind := 0 if high < 0.3 else (1 if high < WayLayout.SOLID else 2)
		if kind > 0:
			_rails(s0, s1)
			if kind == 1:
				_skirt(s0, s1)
			else:
				_girder(s0, s1)
		if was >= 0 and kind != was:
			if kind == 2 or was == 2:
				_abutment(s0, 1.0 if was == 2 else -1.0)
			if kind == 0 or was == 0:
				_rail_ends(s0, -1.0 if kind == 0 else 1.0, hw + EDGE * 0.5)
		was = kind
	for p in layout.pillars:                      # juntas de dilatação, em cima de cada pilar
		var s := float(p.s)
		if p.way == way and s > from and s < to:
			_band("ground", s - 0.06, s + 0.06, Vector2(-hw, PAINT_Y - 0.002), Vector2(hw, PAINT_Y - 0.002), Color(0.13, 0.13, 0.14), MeshBuilder.G_PAINT)


## Mureta dos dois lados: por dentro inclinada (New Jersey), o topo e a borda do tabuleiro por fora.
func _rails(s0: float, s1: float) -> void:
	var rings := PackedFloat32Array([s0, s1])
	var out := hw + EDGE
	_sweep("facade", rings, [Vector2(hw, 0.0), Vector2(hw + 0.1, 0.26), Vector2(hw + 0.18, RAIL_H), Vector2(out, RAIL_H), Vector2(out, -FASCIA)],
		CONCRETE, PLAIN, false, 1.2)
	_sweep("facade", rings, [Vector2(-out, -FASCIA), Vector2(-out, RAIL_H), Vector2(-hw - 0.18, RAIL_H), Vector2(-hw - 0.1, 0.26), Vector2(-hw, 0.0)],
		CONCRETE, PLAIN, false, 1.2)
	_stop_wall(s0, s1, hw + 0.02, out, -FASCIA)


## O que segura um carro: parede a prumo, de `a` a `b` metros do meio, dos dois lados. Na mureta inclinada, a roda subia.
func _stop_wall(s0: float, s1: float, a: float, b: float, low: float) -> void:
	for side: float in [-1.0, 1.0]:
		var xf := _frame((s0 + s1) * 0.5, Vector2(side * (a + b) * 0.5, (RAIL_H + low) * 0.5))
		var ends := _at(s0, Vector2(side * b, 0.0)).distance_to(_at(s1, Vector2(side * b, 0.0)))
		batcher.box_shape(xf.origin, Vector3(b - a, RAIL_H - low, ends + 0.1), xf.basis)


## Os muros da rampa, da borda do tabuleiro ao chão.
func _skirt(s0: float, s1: float) -> void:
	for side: float in [-1.0, 1.0]:
		var off := side * (hw + EDGE - 0.06)
		var low0 := _ground(s0, off) - 0.4
		var low1 := _ground(s1, off) - 0.4
		var top := Vector2(off, -FASCIA)
		if side > 0.0:
			_band("facade", s0, s1, top, Vector2(off, low0), CONCRETE_DARK, PLAIN, true, -low0, top, Vector2(off, low1))
		else:
			_band("facade", s0, s1, Vector2(off, low0), top, CONCRETE_DARK, PLAIN, true, -low0, Vector2(off, low1), top)


## A altura do chão embaixo deste ponto da via, contada da pista.
func _ground(s: float, off: float) -> float:
	var p := way.at(s, off)
	return minf(WayLayout.ground_at(layout, p) - p.y, 0.0)


## Por baixo do tabuleiro: as abas e a viga-caixão.
func _girder(s0: float, s1: float) -> void:
	var out := hw + EDGE
	var low := -WayLayout.DECK
	_sweep("facade", PackedFloat32Array([s0, s1]), [Vector2(out, -FASCIA), Vector2(4.5, -0.56), Vector2(3.7, low), Vector2(-3.7, low), Vector2(-4.5, -0.56), Vector2(-out, -FASCIA)],
		CONCRETE_DARK, PLAIN, true, 5.0)


## Onde a rampa acaba e o vão começa, o muro que a fecha. `to` = +1 se o vão fica antes de `s`.
func _abutment(s: float, to: float) -> void:
	var out := hw + EDGE - 0.06
	var low := minf(_ground(s, -out), _ground(s, out)) - 0.4
	var a := _at(s, Vector2(-out, low))
	var b := _at(s, Vector2(out, low))
	var up := Vector3(0.0, -FASCIA - low, 0.0)
	batcher.mb("facade", a).add_quad(a, b, b + up, a + up, way.heading(s) * -to, CONCRETE_DARK,
		Vector2.ZERO, Vector2(out * 2.0, 0.0), Vector2(out * 2.0, up.y), Vector2(0.0, up.y), Vector2(0.37, PLAIN))
	batcher.quad_faces(a, b, b + up, a + up)


## A ponta de cada mureta: um bloco listrado que se vê de longe. `out` = para que lado ela acaba; `off` = a quanto do meio.
func _rail_ends(s: float, out: float, off: float) -> void:
	var d := way.heading(s) * -out
	for side: float in [-1.0, 1.0]:
		var at := way.at(s, side * off) + d * 0.3
		var xf := Transform3D(Basis(Vector3.UP, CityLayout.yaw_from_dir(d)), at)
		var g := batcher.mb("prop_big", at)
		for k in 4:
			g.add_box_xf(xf.translated_local(Vector3(0.0, 0.115 + k * 0.215, 0.0)), Vector3(EDGE + 0.06, 0.215, 0.6),
				Color(0.93, 0.72, 0.12, Materials.K_PLASTIC) if k % 2 == 0 else Color(0.1, 0.1, 0.1, Materials.K_PLASTIC))
		batcher.box_shape(at + Vector3(0.0, 0.43, 0.0), Vector3(EDGE + 0.06, 0.86, 0.6), xf.basis)


## Pilar em T: a travessa que recebe a viga e um fuste de cantos chanfrados, com mural até onde a mão alcança.
static func _pillar(cells: CellBatcher, p: Dictionary) -> void:
	var foot: Vector3 = p.pos
	var top := float(p.top)
	var xf := Transform3D(Basis(Vector3.UP, float(p.yaw)), foot)
	var f := cells.mb("facade", foot)
	var seed := Vector2(fposmod(foot.x * 0.137, 1.0), PLAIN)
	var beam := 1.3
	var neck := top - foot.y - beam
	var half := WayLayout.FOOT * 0.5
	# travessa, com as pontas afinando para cima
	var line := [Vector2(-5.6, beam), Vector2(-5.6, beam - 0.5), Vector2(-half.x, 0.0), Vector2(half.x, 0.0), Vector2(5.6, beam - 0.5), Vector2(5.6, beam)]
	var z := 1.05
	for i in line.size() - 1:
		var a: Vector2 = line[i]
		var b: Vector2 = line[i + 1]
		var n := Vector2(b.y - a.y, a.x - b.x).normalized()
		f.add_quad(xf * Vector3(a.x, neck + a.y, -z), xf * Vector3(b.x, neck + b.y, -z), xf * Vector3(b.x, neck + b.y, z), xf * Vector3(a.x, neck + a.y, z),
			xf.basis * Vector3(n.x, n.y, 0.0), CONCRETE_DARK, Vector2(0, 5), Vector2(a.distance_to(b), 5), Vector2(a.distance_to(b), 6.9), Vector2(0, 6.9), seed)
	for s: float in [-1.0, 1.0]:
		for i in 2:
			var a: Vector2 = line[i]
			var b: Vector2 = line[line.size() - 1 - i]
			var c: Vector2 = line[line.size() - 2 - i]
			var d: Vector2 = line[i + 1]
			f.add_quad(xf * Vector3(a.x, neck + a.y, s * z), xf * Vector3(b.x, neck + b.y, s * z), xf * Vector3(c.x, neck + c.y, s * z),
				xf * Vector3(d.x, neck + d.y, s * z), xf.basis * Vector3(0, 0, s), CONCRETE_DARK, Vector2(a.x, 5.0 + a.y), Vector2(b.x, 5.0 + b.y),
				Vector2(c.x, 5.0 + c.y), Vector2(d.x, 5.0 + d.y), seed)
	# fuste
	var cut := 0.34
	var ring: Array[Vector2] = [Vector2(-half.x + cut, -half.y), Vector2(half.x - cut, -half.y), Vector2(half.x, -half.y + cut), Vector2(half.x, half.y - cut),
		Vector2(half.x - cut, half.y), Vector2(-half.x + cut, half.y), Vector2(-half.x, half.y - cut), Vector2(-half.x, -half.y + cut)]
	var mural := minf(3.3, neck - 0.6)
	var colors: Array = MURALS[absi(roundi(foot.x * 3.0 + foot.z)) % MURALS.size()]
	var rng := Util.pos_rng(foot, 77)
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		var n3 := xf.basis * Vector3(b.y - a.y, 0.0, a.x - b.x).normalized()
		var wide := a.distance_to(b)
		_face(f, xf, a, b, -0.4, 0.35, n3, CONCRETE_DARK, seed)
		_face(f, xf, a, b, mural, neck, n3, CONCRETE, seed)
		var cols := maxi(1, roundi(wide / 0.6))
		var rows := maxi(1, roundi((mural - 0.35) / 0.74))
		for c in cols:
			for r in rows:
				var p0 := a.lerp(b, float(c) / cols)
				var p1 := a.lerp(b, float(c + 1) / cols)
				var y0 := lerpf(0.35, mural, float(r) / rows)
				var y1 := lerpf(0.35, mural, float(r + 1) / rows)
				var q := [xf * Vector3(p0.x, y0, p0.y), xf * Vector3(p1.x, y0, p1.y), xf * Vector3(p1.x, y1, p1.y), xf * Vector3(p0.x, y1, p0.y)]
				var flip := (c + r) % 2
				for t in 2:
					var tri: Array = [q[0], q[1], q[2]] if t == 0 else [q[0], q[2], q[3]]
					if flip == 1:
						tri = [q[0], q[1], q[3]] if t == 0 else [q[1], q[2], q[3]]
					f.add_tri(tri[0], tri[1], tri[2], n3, Util.color(colors[rng.randi() % 3]), Vector2(0.3, 2.2), Vector2(0.6, 2.2), Vector2(0.6, 2.6), seed)
	cells.box_shape(foot + Vector3(0.0, neck * 0.5, 0.0), Vector3(WayLayout.FOOT.x, neck, WayLayout.FOOT.y), xf.basis)
	cells.box_shape(foot + Vector3(0.0, neck + beam * 0.5, 0.0), Vector3(11.2, beam, z * 2.0), xf.basis)


static func _face(f: MeshBuilder, xf: Transform3D, a: Vector2, b: Vector2, y0: float, y1: float, n: Vector3, col: Color, seed: Vector2) -> void:
	var wide := a.distance_to(b)
	f.add_quad(xf * Vector3(a.x, y0, a.y), xf * Vector3(b.x, y0, b.y), xf * Vector3(b.x, y1, b.y), xf * Vector3(a.x, y1, a.y), n, col,
		Vector2(0, y0), Vector2(wide, y0), Vector2(wide, y1), Vector2(0, y1), seed)


# ------------------------------------------------------------------ túnel

## A linha da abóbada, da parede direita à esquerda.
func _arch() -> Array:
	var out := []
	for i in ARCH + 1:
		var a := PI * i / ARCH
		out.append(Vector2(cos(a) * hw, WALL_H + sin(a) * (RoadWay.CROWN - WALL_H)))
	return out


## O perfil dos morros, em azulejo, ao longo das duas paredes.
static func _skyline(s: float) -> float:
	return 1.72 + 0.5 * sin(s / 23.0) + 0.28 * sin(s / 9.1 + 1.0) + 0.14 * sin(s / 3.7)


func _tunnel(from: float, to: float) -> void:
	var rings := _rings(from, to)
	var arch := _arch()
	var foot := [Vector2(hw - 0.38, 0.0), Vector2(hw - 0.3, 0.3), Vector2(hw - 0.18, 0.86), Vector2(hw, 0.86)]
	_sweep("tunnel_facade", rings, foot, CONCRETE, PLAIN, false, 1.5)
	var back := foot.map(func(p: Vector2) -> Vector2: return Vector2(-p.x, p.y))
	back.reverse()
	_sweep("tunnel_facade", rings, back, CONCRETE, PLAIN, false, 1.5)
	for i in rings.size() - 1:
		_stop_wall(rings[i], rings[i + 1], hw - 0.36, hw + 0.1, -0.1)
	_sweep("tunnel_facade", rings, arch, VAULT, PLAIN, true, 1.5)
	var n := roundi((to - from) / PANEL)
	for i in n:
		var s0 := lerpf(from, to, float(i) / n)
		var s1 := lerpf(from, to, float(i + 1) / n)
		var tone := 0.95 + 0.1 * fposmod(sin(i * 12.9898) * 43758.5453, 1.0)
		for side: float in [-1.0, 1.0]:
			var h0 := _skyline(s0 + (60.0 if side > 0.0 else 0.0))
			var h1 := _skyline(s1 + (60.0 if side > 0.0 else 0.0))
			var x := side * hw
			var col := TILE_BLUE * tone
			col.a = 1.0
			var sky := TILE_SKY.lerp(TILE, 0.55) * tone
			sky.a = 1.0
			for strip: Array in [[0.86, 0.86, h0, h1, col], [h0, h1, 2.9, 2.9, sky], [2.9, 2.9, WALL_H, WALL_H, TILE]]:
				var a := [Vector2(x, strip[0]), Vector2(x, strip[1])]
				var b := [Vector2(x, strip[2]), Vector2(x, strip[3])]
				if side > 0.0:
					_band("tunnel_facade", s0, s1, a[0], b[0], strip[4], PLAIN, false, 1.5, a[1], b[1])
				else:
					_band("tunnel_facade", s0, s1, b[0], a[0], strip[4], PLAIN, false, 1.5, b[1], a[1])
	for i in rings.size() - 1:                     # a parede, lisa, para quem encosta nela
		for side: float in [-1.0, 1.0]:
			batcher.quad_faces(_at(rings[i], Vector2(side * hw, 0.86)), _at(rings[i + 1], Vector2(side * hw, 0.86)),
				_at(rings[i + 1], Vector2(side * hw, WALL_H)), _at(rings[i], Vector2(side * hw, WALL_H)))
	_tunnel_fittings(from, to)


## Luminárias em duas fileiras, ventiladores no alto, eletrocalha e os armários de emergência na parede.
func _tunnel_fittings(from: float, to: float) -> void:
	var dark := Color(0.2, 0.21, 0.22, Materials.K_METAL)
	var s := from + 2.5
	while s < to:
		for side: float in [-1.0, 1.0]:
			var xf := _frame(s, Vector2(side * 3.1, WALL_H + 2.5))
			var g := batcher.mb("tunnel_prop", xf.origin)
			g.add_box_xf(xf, Vector3(0.34, 0.14, 1.7), dark)
			g.add_box_xf(xf.translated_local(Vector3(0.0, -0.075, 0.0)), Vector3(0.26, 0.02, 1.6), Color(1.0, 0.96, 0.88, Materials.K_EMISSIVE), Vector2(3.4, 3.4))
		s += 5.0
	var r := _rings(from, to)
	for i in r.size() - 1:
		_band("tunnel_prop", r[i], r[i + 1], Vector2(hw - 0.62, WALL_H + 0.62), Vector2(hw - 0.24, WALL_H + 0.62), dark, 0)
		_band("tunnel_prop", r[i], r[i + 1], Vector2(hw - 0.24, WALL_H + 0.5), Vector2(hw - 0.62, WALL_H + 0.5), dark, 0)
		_band("tunnel_prop", r[i], r[i + 1], Vector2(hw - 0.62, WALL_H + 0.5), Vector2(hw - 0.62, WALL_H + 0.62), dark, 0)
	var fans := maxi(1, floori((to - from) / 70.0))
	for i in fans:
		var at := lerpf(from, to, (i + 0.5) / fans)
		for side: float in [-1.0, 1.0]:
			var a := _at(at - 1.7, Vector2(side * 1.15, 5.42))
			var b := _at(at + 1.7, Vector2(side * 1.15, 5.42))
			var g := batcher.mb("tunnel_prop", a)
			g.add_tube(a, b, 0.46, 0.46, 14, Color(0.72, 0.74, 0.74, Materials.K_METAL))
			for e: Array in [[a, a - (b - a).normalized() * 0.3], [b, b + (b - a).normalized() * 0.3]]:
				g.add_tube(e[0], e[1], 0.46, 0.54, 14, dark)
				g.add_tube(e[0], (e[0] as Vector3).lerp(e[1], 0.02), 0.45, 0.01, 14, Color(0.05, 0.05, 0.06, Materials.K_MATTE))
				g.add_tube(e[1], (e[1] as Vector3).lerp(e[0], 0.5), 0.52, 0.02, 14, Color(0.08, 0.08, 0.09, Materials.K_MATTE))
			g.add_box_xf(_frame(at, Vector2(side * 1.15, 5.98)), Vector3(0.14, 0.5, 2.2), dark)
	s = from + 26.0
	while s < to - 12.0:
		for side: float in [-1.0, 1.0]:
			var xf := _frame(s + (26.0 if side > 0.0 else 0.0), Vector2(side * (hw - 0.1), 1.95))
			var g := batcher.mb("tunnel_prop", xf.origin)
			g.add_box_xf(xf, Vector3(0.24, 1.1, 0.8), Color(0.72, 0.12, 0.1, Materials.K_PAINT))
			g.add_box_xf(xf.translated_local(Vector3(-side * 0.13, 0.0, 0.0)), Vector3(0.02, 0.9, 0.62), Color(0.82, 0.18, 0.14, Materials.K_PAINT))
			g.add_box_xf(xf.translated_local(Vector3(-side * 0.02, 0.86, 0.0)), Vector3(0.12, 0.34, 0.8), Color(0.95, 0.5, 0.12, Materials.K_EMISSIVE), Vector2(2.2, 2.2))
		s += 52.0


## Eixos locais num ponto da via: x para a direita, y para cima (acompanhando a rampa), −z para a frente.
func _frame(s: float, p: Vector2) -> Transform3D:
	var ahead := (way.at(minf(s + 0.5, way.length)) - way.at(maxf(s - 0.5, 0.0))).normalized()
	var right := ahead.cross(Vector3.UP).normalized()
	return Transform3D(Basis(right, right.cross(ahead), -ahead), _at(s, p))


## A boca do túnel: a parede de concreto encostada na rocha, com o arco, a cornija, as pilastras e o nome. `out` = +1 no fim
## da via, −1 no começo.
func _mouth(s: float, out: float) -> void:
	var d := way.heading(s) * out                  # para fora do morro
	var r := Vector3(-d.z, 0.0, d.x)                # para a direita de quem sai
	var o := way.at(s)
	var wide := hw + 3.3
	var high := RoadWay.CROWN + 2.7
	var low := _low(o, r, wide)
	var f := batcher.mb("facade", o + d)
	var kind := Vector2(0.41, PLAIN)
	var put := func(x: float, y: float, z: float) -> Vector3: return o + r * x + Vector3(0.0, y, 0.0) + d * z
	var arch := _arch()
	arch.insert(0, Vector2(hw, 0.0))
	arch.append(Vector2(-hw, 0.0))
	for i in arch.size() - 1:
		var a: Vector2 = arch[i]
		var b: Vector2 = arch[i + 1]
		if absf(a.x - b.x) > 0.001:                  # do arco até o alto da parede
			f.add_quad(put.call(a.x, a.y, DOOR), put.call(b.x, b.y, DOOR), put.call(b.x, high, DOOR), put.call(a.x, high, DOOR), d, GRANITE,
				Vector2(a.x, a.y + 1.0), Vector2(b.x, b.y + 1.0), Vector2(b.x, high + 1.0), Vector2(a.x, high + 1.0), kind)
		var mid := (a + b) * 0.5 - Vector2(0.0, WALL_H * 0.6)
		var n := (r * -mid.x + Vector3.UP * -maxf(mid.y, 0.0)).normalized() if absf(a.x - b.x) > 0.001 else r * -signf(a.x)
		f.add_quad(put.call(a.x, a.y, DOOR), put.call(b.x, b.y, DOOR), put.call(b.x, b.y, -0.05), put.call(a.x, a.y, -0.05), n, GRANITE.darkened(0.12),
			Vector2(0, a.y + 1.0), Vector2(1, b.y + 1.0), Vector2(1, b.y + 1.7), Vector2(0, a.y + 1.7), kind)
		batcher.quad_faces(put.call(a.x, a.y, DOOR), put.call(b.x, b.y, DOOR), put.call(b.x, b.y, -0.05), put.call(a.x, a.y, -0.05))
	for side: float in [-1.0, 1.0]:
		var x0 := side * hw
		var x1 := side * wide
		f.add_quad(put.call(x0, low, DOOR), put.call(x1, low, DOOR), put.call(x1, high, DOOR), put.call(x0, high, DOOR), d, GRANITE,
			Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, high - low), Vector2(x0, high - low), kind)
		f.add_quad(put.call(x1, low, DOOR), put.call(x1, low, -1.0), put.call(x1, high, -1.0), put.call(x1, high, DOOR), r * side, GRANITE,
			Vector2(0, 0), Vector2(DOOR + 1.0, 0), Vector2(DOOR + 1.0, high - low), Vector2(0, high - low), kind)
		# pilastra
		var px := side * (hw + 1.75)
		var pz := DOOR + 0.2
		_box(f, put.call(px, (low + high + 0.5) * 0.5, pz), r, d, Vector3(1.5, high + 0.5 - low, 0.44), GRANITE.lightened(0.06), kind)
		_box(f, put.call(px, high + 0.62, pz), r, d, Vector3(1.9, 0.3, 0.8), GRANITE.lightened(0.1), kind)
		var c := put.call((x0 + x1) * 0.5, (low + high) * 0.5, DOOR * 0.5 + 0.1) as Vector3
		batcher.box_shape(c, Vector3(wide - hw, high - low, DOOR + 0.6), Basis(r, Vector3.UP, r.cross(Vector3.UP)))
	_box(f, put.call(0.0, high + 0.12, DOOR * 0.5 - 0.2), r, d, Vector3(wide * 2.0 + 0.3, 0.4, DOOR + 1.1), GRANITE.lightened(0.1), kind)
	_box(f, put.call(0.0, RoadWay.CROWN + 0.42, DOOR + 0.1), r, d, Vector3(0.9, 1.1, 0.36), GRANITE.lightened(0.1), kind)      # pedra do fecho
	batcher.box_shape(put.call(0.0, high - 0.6, DOOR * 0.5), Vector3(wide * 2.0, 1.4, DOOR), Basis(r, Vector3.UP, r.cross(Vector3.UP)))
	batcher.add_sign({"text": way.name_at(s - out * 0.5).to_upper(), "pos": put.call(0.0, high - 0.95, DOOR + 0.02), "yaw": CityLayout.yaw_from_dir(d),
		"width": 9.0, "height": 1.0, "color": Color(0.16, 0.15, 0.14), "bg": Color(0, 0, 0, 0), "kind": "special"})


## O chão mais baixo ao pé da boca, contado da pista.
func _low(o: Vector3, r: Vector3, wide: float) -> float:
	var y := 0.0
	for k: float in [-1.0, -0.8, 0.8, 1.0]:
		var p := o + r * wide * k
		y = minf(y, layout.terrain.height(p.x, p.z) - o.y)
	return y - 0.5


static func _box(f: MeshBuilder, c: Vector3, right: Vector3, out: Vector3, size: Vector3, col: Color, kind: Vector2) -> void:
	f.add_box_xf(Transform3D(Basis(right, Vector3.UP, out), c), size, col, kind)


# ------------------------------------------------------------------ trincheira

## O corte por onde a via entra no morro ao nível da rua: calçada dos dois lados e muro de arrimo até o chão de cima.
func _trench(cut: Dictionary) -> void:
	var r := layout.rect_from(cut.rect)
	var h := layout.sidewalk_h
	var x0 := r.position.x
	var x1 := r.end.x
	var z0 := r.position.y
	var z1 := minf(r.end.y, way.pts[0].z - 0.0) if way.pts[0].z < r.end.y else r.end.y
	var c := way.at(0.0).x
	var walk := Vector2(0, MeshBuilder.G_CONCRETE)
	var g := batcher.mb("ground", Vector3(c, 0, (z0 + z1) * 0.5))
	for side: float in [-1.0, 1.0]:
		var curb := c + side * hw
		var wall := x1 if side > 0.0 else x0
		var a := minf(curb, wall)
		var b := maxf(curb, wall)
		g.add_floor(a, z0, b, z1, h, Color.WHITE, walk)
		g.add_quad(Vector3(curb, 0, z0), Vector3(curb, 0, z1), Vector3(curb, h, z1), Vector3(curb, h, z0), Vector3(-side, 0, 0), Color.WHITE,
			Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(0, MeshBuilder.G_CURB))
		g.add_quad(Vector3(a, 0, z1), Vector3(b, 0, z1), Vector3(b, h, z1), Vector3(a, h, z1), Vector3.BACK, Color.WHITE,
			Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(0, MeshBuilder.G_CURB))
		batcher.box_shape(Vector3((a + b) * 0.5, h - 0.4, (z0 + z1) * 0.5), Vector3(b - a, 0.8, z1 - z0))
		_retaining(wall, side, z0, z1, float(cut.get("blend", 2.0)))


func _retaining(x: float, side: float, z0: float, z1: float, blend: float) -> void:
	var f := batcher.mb("facade", Vector3(x, 0, (z0 + z1) * 0.5))
	var kind := Vector2(0.23, PLAIN)
	var n := ceili((z1 - z0) / 2.0)
	var tops := PackedFloat32Array()
	for i in n + 1:
		var z := lerpf(z0, z1, float(i) / n)
		var top := 0.0
		for k: float in [0.6, 1.0, 1.6]:
			top = maxf(top, layout.terrain.height(x + side * (blend * k + 0.2), z))
		tops.append(top + 0.45 if top > 0.25 else 0.0)
	var thick := 0.36
	for i in n:
		if tops[i] <= 0.0 and tops[i + 1] <= 0.0:
			continue
		var a0 := maxf(tops[i], 0.6)
		var a1 := maxf(tops[i + 1], 0.6)
		var za := lerpf(z0, z1, float(i) / n)
		var zb := lerpf(z0, z1, float(i + 1) / n)
		var xo := x + side * thick
		f.add_quad(Vector3(x, 0, za), Vector3(x, 0, zb), Vector3(x, a1, zb), Vector3(x, a0, za), Vector3(-side, 0, 0), CONCRETE_DARK,
			Vector2(za, 0), Vector2(zb, 0), Vector2(zb, a1), Vector2(za, a0), kind)
		f.add_quad(Vector3(x, a0, za), Vector3(x, a1, zb), Vector3(xo, a1, zb), Vector3(xo, a0, za), Vector3.UP, CONCRETE,
			Vector2(za, 2), Vector2(zb, 2), Vector2(zb, 2.4), Vector2(za, 2.4), kind)
		f.add_quad(Vector3(xo, -0.5, za), Vector3(xo, -0.5, zb), Vector3(xo, a1, zb), Vector3(xo, a0, za), Vector3(side, 0, 0), CONCRETE_DARK,
			Vector2(za, 1), Vector2(zb, 1), Vector2(zb, a1 + 1.0), Vector2(za, a0 + 1.0), kind)
		batcher.quad_faces(Vector3(x, 0, za), Vector3(x, 0, zb), Vector3(x, a1, zb), Vector3(x, a0, za))
		if i == n - 1 or tops[i + 1] <= 0.0 and (i + 2 > n or tops[i + 2] <= 0.0):
			f.add_quad(Vector3(x, -0.2, zb), Vector3(xo, -0.2, zb), Vector3(xo, a1, zb), Vector3(x, a1, zb), Vector3.BACK, CONCRETE_DARK,
				Vector2(0, 0), Vector2(thick, 0), Vector2(thick, a1), Vector2(0, a1), kind)
