class_name PortProps
extends RefCounted
## Peças do porto e da ferrovia: guindastes, navio, barcos, vagões, trilhos, carretas, cabeços de amarração, e as
## máquinas do ferro-velho. −Z = frente (a proa, a cabine); nos guindastes, +X = lado da água.

const STEEL := Color(0.5, 0.52, 0.54, Materials.K_METAL)
const DARK := Color(0.1, 0.1, 0.11, Materials.K_MATTE)
const WHITE := Color(0.92, 0.92, 0.9, Materials.K_PAINT)
const GLASS := Color(0.16, 0.24, 0.3, Materials.K_GLASS)
const RUST := Color(0.4, 0.24, 0.15, Materials.K_MATTE)
const CONCRETE := Color(0.66, 0.65, 0.61, Materials.K_MATTE)
const YELLOW := Color(0.92, 0.68, 0.1, Materials.K_PAINT)
const PRESS_STACK := 4.7                 # altura do escapamento da prensa que trabalha (m)
const LOADS := ["#8A3B2A", "#2E5E7E", "#4B6B4F", "#A8782C", "#B9B2A0", "#6E2F3A", "#35516B", "#C46A2B", "#D8D5CC", "#2F7F86"]


static func _p(b: CellBatcher, xf: Transform3D, group: String = "prop") -> PropBuilder.P:
	return PropBuilder.P.new(b.mb(group, xf.origin), xf)


static func _paint(c: Color, kind: float = Materials.K_PAINT) -> Color:
	return Color(c.r, c.g, c.b, kind)


# ------------------------------------------------------------------ guindastes

## Pórtico de cais: quatro pernas sobre trilhos, lança dupla por cima do navio, torre com tirantes, casa de máquinas, cabine
## e o quadro que pega o contêiner.
static func quay_crane(b: CellBatcher, xf: Transform3D, col: Color) -> void:
	var p := _p(b, xf, "prop_big")
	var c := _paint(col)
	var low := _paint(col.darkened(0.25))
	var h := 24.0
	for sz: float in [-8.0, 8.0]:
		for sx: float in [-7.0, 7.0]:
			p.box(Vector3(sx, h * 0.5 + 1.0, sz), Vector3(1.0, h - 1.0, 1.2), c)
			p.box(Vector3(sx, 0.75, sz), Vector3(0.9, 0.9, 4.2), low)
			for k in 4:
				p.tube(Vector3(sx - 0.18, 0.32, sz - 1.65 + k * 1.1), Vector3(sx + 0.18, 0.32, sz - 1.65 + k * 1.1), 0.32, 0.32, 10, DARK)
			b.box_shape(xf * Vector3(sx, 2.0, sz), Vector3(1.4, 4.0, 4.2), xf.basis)
		p.box(Vector3(0, 11.0, sz), Vector3(13.2, 1.1, 0.9), c)
		p.box(Vector3(0, h + 0.4, sz), Vector3(15.0, 1.4, 1.1), c)
		p.tube(Vector3(-6.6, 12.0, sz), Vector3(6.6, h - 0.4, sz), 0.26, 0.26, 6, c)
	for sx: float in [-7.0, 7.0]:
		p.box(Vector3(sx, 2.6, 0), Vector3(0.8, 1.0, 15.0), c)
		p.box(Vector3(sx, h + 0.4, 0), Vector3(1.1, 1.4, 15.0), c)
	for sz: float in [-2.7, 2.7]:                          # a lança, de −15 a 44
		p.box(Vector3(14.5, h + 2.2, sz), Vector3(59.0, 1.7, 0.6), c)
		for k in 3:
			p.box(Vector3(30.0 + k * 6.0, h + 2.2, sz), Vector3(1.6, 1.74, 0.64), WHITE)
	for k in 12:
		p.box(Vector3(-14.0 + k * 5.2, h + 1.7, 0), Vector3(0.4, 0.5, 5.4), low)
	var top := h + 17.0
	for sz: float in [-2.7, 2.7]:
		p.tube(Vector3(7.0, h + 1.0, sz * 2.2), Vector3(4.6, top, sz), 0.42, 0.36, 6, c)
		p.tube(Vector3(-7.0, h + 1.0, sz * 2.2), Vector3(4.0, top - 0.6, sz), 0.36, 0.3, 6, c)
		p.tube(Vector3(4.6, top, sz), Vector3(24.0, h + 3.0, sz), 0.14, 0.14, 5, low)
		p.tube(Vector3(4.6, top, sz), Vector3(41.0, h + 3.0, sz), 0.14, 0.14, 5, low)
		p.tube(Vector3(4.6, top, sz), Vector3(-13.6, h + 3.0, sz), 0.14, 0.14, 5, low)
	p.box(Vector3(4.6, top, 0), Vector3(1.0, 1.0, 6.4), c)
	p.box(Vector3(4.6, top + 1.3, 0), Vector3(0.3, 1.8, 0.3), Color(1.0, 0.25, 0.15, Materials.K_EMISSIVE), Vector2(3.0, 0.2))
	p.box(Vector3(-9.0, h + 4.7, 0), Vector3(8.0, 3.4, 6.0), WHITE)
	p.box(Vector3(-9.0, h + 5.0, 0), Vector3(8.04, 0.7, 6.04), low)
	var trolley := 19.0
	p.box(Vector3(trolley, h + 1.2, 0), Vector3(4.0, 0.9, 5.2), low)
	p.box(Vector3(trolley + 3.6, h - 0.6, 1.4), Vector3(2.2, 2.3, 2.0), WHITE)
	p.box(Vector3(trolley + 4.0, h - 0.7, 1.4), Vector3(1.6, 1.5, 2.06), GLASS)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-2.2, 2.2]:
			p.tube(Vector3(trolley + sx, h + 1.0, sz), Vector3(trolley + sx * 0.8, 16.2, sz), 0.03, 0.03, 4, DARK)
	p.box(Vector3(trolley, 16.0, 0), Vector3(1.9, 0.4, 6.0), YELLOW)


## Guindaste antigo, de torre giratória, que ficou de lembrança no passeio do cais.
static func old_crane(b: CellBatcher, xf: Transform3D, col: Color) -> void:
	var p := _p(b, xf, "prop_big")
	var c := _paint(col, Materials.K_PLASTIC)
	var low := _paint(col.lerp(Color(0.4, 0.24, 0.15), 0.4), Materials.K_MATTE)
	for sx: float in [-2.8, 2.8]:
		for sz: float in [-2.8, 2.8]:
			p.tube(Vector3(sx, 0.7, sz), Vector3(sx * 0.62, 6.2, sz * 0.62), 0.24, 0.2, 6, c)
			p.box(Vector3(sx, 0.36, sz), Vector3(0.6, 0.72, 1.3), low)
			b.box_shape(xf * Vector3(sx, 1.5, sz), Vector3(0.7, 3.0, 1.3), xf.basis)
		p.tube(Vector3(sx, 1.1, -2.8), Vector3(sx, 1.1, 2.8), 0.13, 0.13, 5, c)
		p.tube(Vector3(sx * 0.95, 1.6, -2.7), Vector3(sx * 0.66, 5.7, 1.9), 0.08, 0.08, 4, low)
	p.box(Vector3(0, 6.4, 0), Vector3(4.6, 0.5, 4.6), c)
	p.cyl(Vector3(0, 6.65, 0), 1.7, 1.7, 0.5, 14, low)
	var turn := Basis(Vector3.UP, 0.5)
	p.box_r(Vector3(0, 8.6, 0) + turn * Vector3(-0.8, 0, 0), Vector3(4.6, 2.9, 2.9), turn, c)
	p.box_r(Vector3(0, 8.9, 0) + turn * Vector3(1.55, 0, 0), Vector3(0.1, 1.1, 2.3), turn, GLASS)
	p.box_r(Vector3(0, 10.2, 0) + turn * Vector3(-0.8, 0, 0), Vector3(5.0, 0.3, 3.3), turn, low)
	var tip := turn * Vector3(13.0, 0, 0) + Vector3(0, 21.0, 0)
	for sz: float in [-1.0, 1.0]:                           # lança em treliça
		var root := turn * Vector3(1.3, 0, sz) + Vector3(0, 7.6, 0)
		var up := turn * Vector3(0.6, 0, sz * 0.7) + Vector3(0, 9.0, 0)
		p.tube(root, tip, 0.11, 0.08, 5, c)
		p.tube(up, tip, 0.09, 0.07, 5, c)
		for k in 9:
			p.tube(root.lerp(tip, k / 9.0), up.lerp(tip, (k + 0.5) / 9.0), 0.04, 0.04, 4, c)
			p.tube(up.lerp(tip, (k + 0.5) / 9.0), root.lerp(tip, (k + 1.0) / 9.0), 0.04, 0.04, 4, c)
	p.tube(turn * Vector3(-2.2, 0, 0) + Vector3(0, 10.3, 0), turn * Vector3(-1.6, 0, 0) + Vector3(0, 14.6, 0), 0.14, 0.12, 5, c)
	p.tube(turn * Vector3(-1.6, 0, 0) + Vector3(0, 14.6, 0), tip, 0.03, 0.03, 4, DARK)
	p.tube(tip, tip - Vector3(0, 9.0, 0), 0.03, 0.03, 4, DARK)
	p.box(tip - Vector3(0, 9.4, 0), Vector3(0.4, 0.9, 0.4), YELLOW)


# ------------------------------------------------------------------ navio e barcos

## Casco por seções, da popa à proa: cada uma é [z, meia boca no fundo, na linha d'água, no convés, altura do convés]. A
## linha d'água é y = 0 e o fundo, −draft. `bands` são as cores do fundo, do costado e do convés.
static func _hull(p: PropBuilder.P, stations: Array, draft: float, bands: Array, rail: float) -> void:
	var rows := func(st: Array) -> Array:
		return [Vector2(st[1], -draft), Vector2(st[2] * 0.96, -draft * 0.55), Vector2(st[2], 0.0), Vector2(lerpf(st[2], st[3], 0.7), st[4] * 0.6),
			Vector2(st[3], st[4]), Vector2(st[3], st[4] + rail)]
	var cols := [bands[0], bands[0], bands[1], bands[1], bands[1]]
	for i in stations.size() - 1:
		var a: Array = rows.call(stations[i])
		var c: Array = rows.call(stations[i + 1])
		var za := float(stations[i][0])
		var zc := float(stations[i + 1][0])
		for s: float in [-1.0, 1.0]:
			for k in 5:
				var q := [Vector3(s * a[k].x, a[k].y, za), Vector3(s * c[k].x, c[k].y, zc), Vector3(s * c[k + 1].x, c[k + 1].y, zc), Vector3(s * a[k + 1].x, a[k + 1].y, za)]
				var n: Vector3 = ((q[2] - q[0]) as Vector3).cross(q[3] - q[1]).normalized()
				if n.x * s < 0.0 or (absf(n.x) < 0.05 and n.z * (za + zc) < 0.0):
					n = -n
				p.m.add_quad(p.xf * q[0], p.xf * q[1], p.xf * q[2], p.xf * q[3], p.xf.basis * n, cols[k], Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
			if rail > 0.0:                              # a borda por dentro
				p.quad2(Vector3(s * (a[4].x - 0.12), a[4].y, za), Vector3(s * (c[4].x - 0.12), c[4].y, zc), Vector3(s * (c[4].x - 0.12), c[4].y + rail, zc),
					Vector3(s * (a[4].x - 0.12), a[4].y + rail, za), bands[1])
		p.m.add_quad(p.xf * Vector3(-a[4].x, a[4].y, za), p.xf * Vector3(a[4].x, a[4].y, za), p.xf * Vector3(c[4].x, c[4].y, zc), p.xf * Vector3(-c[4].x, c[4].y, zc),
			Vector3.UP, bands[2], Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	var e: Array = rows.call(stations[0])                   # espelho da popa
	for k in 5:
		p.m.add_quad(p.xf * Vector3(-e[k].x, e[k].y, stations[0][0]), p.xf * Vector3(e[k].x, e[k].y, stations[0][0]), p.xf * Vector3(e[k + 1].x, e[k + 1].y, stations[0][0]),
			p.xf * Vector3(-e[k + 1].x, e[k + 1].y, stations[0][0]), p.xf.basis * Vector3(0, 0, 1), cols[k], Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)


## Cargueiro de 112 m com contêineres no convés. y = 0 é a linha d'água; o cais fica do lado −X.
static func ship(b: CellBatcher, xf: Transform3D, col: Color, rng: RandomNumberGenerator) -> void:
	var p := _p(b, xf, "prop_big")
	var hull := _paint(col)
	var deck := Color(0.36, 0.42, 0.38, Materials.K_PLASTIC)
	_hull(p, [[55.0, 3.4, 7.4, 8.5, 6.4], [46.0, 7.0, 8.9, 9.0, 6.4], [0.0, 7.6, 9.0, 9.0, 6.4], [-31.0, 7.0, 9.0, 9.0, 6.4], [-32.0, 6.9, 8.8, 9.0, 8.4],
		[-44.0, 3.6, 6.2, 8.2, 8.6], [-52.0, 0.9, 2.4, 5.0, 9.2], [-57.0, 0.1, 0.2, 0.9, 9.8]], 4.4, [Color(0.5, 0.16, 0.13, Materials.K_PLASTIC), hull, deck], 1.0)
	p.box(Vector3(0, 7.4, -31.6), Vector3(17.8, 2.0, 0.3), hull)
	# castelo da popa: cinco conveses, passadiço com asas, chaminé e mastro
	for k in 5:
		var w := 15.4 - k * 0.7
		var y := 6.4 + k * 2.8
		p.box(Vector3(0, y + 1.4, 42.0 + k * 0.35), Vector3(w, 2.75, 11.6 - k * 0.9), WHITE)
		p.box(Vector3(0, y + 1.7, 42.0 + k * 0.35), Vector3(w + 0.05, 0.75, 11.65 - k * 0.9), Color(0.13, 0.17, 0.2, Materials.K_GLASS) if k == 4 else WHITE.darkened(0.08))
		for i in 7:
			for s: float in [-1.0, 1.0]:
				p.box(Vector3(s * (w * 0.5 + 0.01), y + 1.7, 37.6 + i * 1.5), Vector3(0.06, 0.6, 0.6), GLASS)
			p.box(Vector3(-6.0 + i * 2.0, y + 1.7, 42.0 + k * 0.35 - (11.6 - k * 0.9) * 0.5 - 0.01), Vector3(0.8, 0.62, 0.06), GLASS)
		p.box(Vector3(0, y + 2.76, 42.0), Vector3(w + 1.2, 0.1, 12.6 - k * 0.9), Color(0.55, 0.6, 0.56, Materials.K_PLASTIC))
	p.box(Vector3(0, 19.2, 39.6), Vector3(18.4, 0.3, 2.6), WHITE)
	p.box(Vector3(0, 23.2, 46.0), Vector3(3.6, 5.4, 4.0), _paint(Color(0.86, 0.6, 0.14)))
	p.box(Vector3(0, 24.4, 46.0), Vector3(3.66, 1.3, 4.06), hull)
	p.box(Vector3(0, 26.0, 46.0), Vector3(3.0, 0.5, 3.4), DARK)
	p.tube(Vector3(0, 20.4, 40.6), Vector3(0, 28.0, 40.6), 0.16, 0.08, 6, WHITE)
	p.box(Vector3(0, 25.4, 40.4), Vector3(3.2, 0.24, 0.3), WHITE)
	for s: float in [-1.0, 1.0]:
		p.blob(Vector3(s * 8.3, 13.2, 43.0), Vector3(1.0, 1.0, 2.9), Color(0.95, 0.42, 0.1, Materials.K_PLASTIC))
	p.tube(Vector3(0, 8.6, -45.0), Vector3(0, 17.0, -45.0), 0.16, 0.08, 6, WHITE)
	# carga
	for bay in 9:
		var z := -25.6 + bay * 6.5
		p.box(Vector3(0, 7.0, z), Vector3(15.4, 1.2, 6.1), Color(0.44, 0.24, 0.18, Materials.K_PLASTIC))
		for i in 6:
			for level in rng.randi_range(1, 3) + (1 if bay % 3 == 1 else 0):
				var load := Util.color(String(LOADS[rng.randi() % LOADS.size()]))
				p.box(Vector3(-6.25 + i * 2.5, 8.9 + level * 2.6, z), Vector3(2.42, 2.56, 6.0), _paint(load, Materials.K_PLASTIC))
				for s: float in [-1.0, 1.0]:                # as portas e a quina dão a escala
					p.box(Vector3(-6.25 + i * 2.5, 8.9 + level * 2.6, z + s * 3.01), Vector3(2.1, 2.2, 0.03), _paint(load.darkened(0.16), Materials.K_PLASTIC))
	# cabos de amarração até o cais e a escada de portaló
	for e: Array in [[-50.0, -5.0, -56.0], [-46.0, -7.4, -38.0], [50.0, -8.6, 57.0], [46.0, -8.9, 36.0]]:
		p.tube(Vector3(e[1], 7.6 if e[0] > 0.0 else 9.4, e[0]), Vector3(-12.6, 1.6, e[2]), 0.05, 0.05, 4, Color(0.75, 0.7, 0.55, Materials.K_MATTE))
	p.tube(Vector3(-9.2, 6.6, 32.0), Vector3(-11.6, 1.5, 24.0), 0.1, 0.1, 4, STEEL)
	p.box_r(Vector3(-10.4, 4.0, 28.0), Vector3(0.9, 0.1, 9.8), Basis.looking_at(Vector3(2.4, 5.1, 8.0).normalized()), STEEL)
	b.box_shape(xf * Vector3(0, 3.0, 0), Vector3(18.0, 14.0, 108.0), xf.basis)


## Traineira de pesca. y = 0 é a linha d'água.
static func boat(b: CellBatcher, xf: Transform3D, col: Color, rng: RandomNumberGenerator) -> void:
	var p := _p(b, xf)
	var trim := Color.from_hsv(rng.randf(), 0.6, 0.8, Materials.K_PAINT)
	_hull(p, [[4.6, 0.7, 1.3, 1.5, 0.9], [2.0, 1.0, 1.6, 1.7, 0.85], [-1.5, 0.8, 1.45, 1.65, 1.0], [-3.6, 0.3, 0.7, 1.15, 1.35], [-4.9, 0.05, 0.1, 0.2, 1.75]], 0.8,
		[Color(0.45, 0.14, 0.12, Materials.K_PLASTIC), _paint(col), Color(0.55, 0.42, 0.28, Materials.K_MATTE)], 0.35)
	p.box(Vector3(0, 1.95, 1.6), Vector3(2.0, 2.0, 2.4), WHITE)
	p.box(Vector3(0, 2.3, 1.6), Vector3(2.04, 0.6, 2.44), GLASS)
	p.box(Vector3(0, 3.0, 1.5), Vector3(2.4, 0.12, 3.0), trim)
	p.tube(Vector3(0, 0.9, -0.6), Vector3(0, 5.4, -0.6), 0.07, 0.04, 6, WHITE)
	p.tube(Vector3(0, 1.8, -0.6), Vector3(0, 4.4, -3.4), 0.05, 0.04, 5, WHITE)
	for s: float in [-1.0, 1.0]:
		p.tube(Vector3(0, 5.2, -0.6), Vector3(s * 1.4, 1.3, 2.6), 0.012, 0.012, 3, DARK)
		for k in 3:
			p.tube(Vector3(s * 1.7, 0.6, -1.4 + k * 1.5), Vector3(s * 1.86, 0.6, -1.4 + k * 1.5), 0.28, 0.28, 10, DARK)
	p.blob(Vector3(0.2, 1.15, -1.9), Vector3(0.9, 0.34, 0.8), Color(0.2, 0.44, 0.4, Materials.K_MATTE))
	p.box(Vector3(-0.7, 1.15, 3.7), Vector3(0.7, 0.4, 0.5), Color(0.9, 0.5, 0.14, Materials.K_PLASTIC))


# ------------------------------------------------------------------ beira do cais

static func bollard(b: CellBatcher, xf: Transform3D) -> void:
	var p := _p(b, xf)
	var c := Color(0.17, 0.18, 0.2, Materials.K_PLASTIC)
	p.cyl(Vector3.ZERO, 0.36, 0.36, 0.06, 12, c)
	p.cyl(Vector3(0, 0.06, 0), 0.2, 0.17, 0.36, 12, c)
	p.cyl(Vector3(0, 0.42, 0), 0.17, 0.3, 0.1, 12, c)
	p.cyl(Vector3(0, 0.52, 0), 0.3, 0.2, 0.08, 12, YELLOW)
	b.cylinder_shape(xf.origin, 0.28, 0.6)


## Defensa: pneu de caminhão pendurado na parede do cais (a peça fica na borda, com a água em −Z).
static func fender(b: CellBatcher, xf: Transform3D) -> void:
	var p := _p(b, xf)
	p.tube(Vector3(0, -0.75, -0.02), Vector3(0, -0.75, -0.3), 0.52, 0.52, 14, DARK)
	p.disc(Vector3(0, -0.75, -0.31), Vector3.FORWARD, 0.5, 14, DARK.lightened(0.05))
	p.disc(Vector3(0, -0.75, -0.315), Vector3.FORWARD, 0.24, 10, Color(0.03, 0.03, 0.03, Materials.K_MATTE))
	for s: float in [-0.3, 0.3]:
		p.tube(Vector3(s, 0.02, 0.1), Vector3(s, -0.5, -0.15), 0.02, 0.02, 4, RUST)


## Escada de marinheiro que desce à água, com os corrimãos subindo na borda.
static func ladder(b: CellBatcher, xf: Transform3D) -> void:
	var p := _p(b, xf)
	for s: float in [-0.26, 0.26]:
		p.tube(Vector3(s, -2.6, -0.12), Vector3(s, 0.75, -0.12), 0.026, 0.026, 6, YELLOW)
		p.tube(Vector3(s, 0.75, -0.12), Vector3(s, 0.75, 0.35), 0.026, 0.026, 6, YELLOW)
		p.tube(Vector3(s, 0.75, 0.35), Vector3(s, 0.0, 0.35), 0.026, 0.026, 6, YELLOW)
	for k in 11:
		p.tube(Vector3(-0.26, -2.5 + k * 0.27, -0.12), Vector3(0.26, -2.5 + k * 0.27, -0.12), 0.018, 0.018, 5, YELLOW)


## A âncora do Cais: pedestal redondo e uma âncora de almirantado em pé.
static func anchor(b: CellBatcher, xf: Transform3D) -> void:
	var p := _p(b, xf)
	var c := Color(0.14, 0.15, 0.17, Materials.K_PLASTIC)
	p.cyl(Vector3.ZERO, 2.2, 2.2, 0.3, 20, CONCRETE)
	p.cyl(Vector3(0, 0.3, 0), 1.5, 1.4, 0.6, 20, CONCRETE.lightened(0.1))
	p.tube(Vector3(0, 0.9, 0), Vector3(0, 5.2, 0), 0.2, 0.15, 8, c)
	p.tube(Vector3(-1.3, 4.55, 0), Vector3(1.3, 4.55, 0), 0.11, 0.11, 8, c)
	for s: float in [-1.0, 1.0]:
		p.blob(Vector3(s * 1.34, 4.55, 0), Vector3(0.18, 0.18, 0.18), c)
		var prev := Vector3(0, 0.95, 0)
		for k in 6:
			var a := (k + 1) / 6.0 * 1.2
			var q := Vector3(s * sin(a) * 1.95, 0.95 + (1.0 - cos(a)) * 1.9, 0)
			p.tube(prev, q, 0.2 - k * 0.014, 0.19 - k * 0.014, 8, c)
			prev = q
		p.box_r(prev + Vector3(-s * 0.06, 0.1, 0), Vector3(0.12, 0.85, 0.75), Basis(Vector3.BACK, s * 0.42), c)
	for k in 14:
		var a := TAU * k / 14.0
		p.tube(Vector3(cos(a) * 0.3, 5.5 + sin(a) * 0.3, 0), Vector3(cos(a + 0.46) * 0.3, 5.5 + sin(a + 0.46) * 0.3, 0), 0.06, 0.06, 6, c)
	b.cylinder_shape(xf.origin, 2.2, 0.3)
	b.cylinder_shape(xf.origin, 1.5, 0.9)
	b.cylinder_shape(xf.origin, 0.4, 5.0)


# ------------------------------------------------------------------ ferrovia

## Um lance de linha de trem ao longo de X: dormentes e dois trilhos.
static func track(b: CellBatcher, xf: Transform3D, length: float) -> void:
	var p := _p(b, xf)
	var n := roundi(length / 0.8)
	for i in n:
		p.box(Vector3(-length * 0.5 + (i + 0.5) * length / n, 0.035, 0), Vector3(0.24, 0.07, 2.3), Color(0.32, 0.25, 0.19, Materials.K_MATTE).darkened(0.1 * float((i * 7) % 3)))
	for s: float in [-0.72, 0.72]:
		p.box(Vector3(0, 0.13, s), Vector3(length, 0.12, 0.07), Color(0.42, 0.32, 0.26, Materials.K_METAL))


## Vagão de carga ao longo de X: "box" (fechado), "tank" (tanque), "gondola" (caçamba) ou "flat" (plataforma com contêineres).
static func wagon(b: CellBatcher, xf: Transform3D, kind: String, col: Color, rng: RandomNumberGenerator) -> void:
	var p := _p(b, xf)
	var c := _paint(col, Materials.K_PLASTIC)
	var low := _paint(col.lerp(YardProps.RUST, rng.randf_range(0.35, 0.65)), Materials.K_MATTE)
	var l := 12.6
	p.box(Vector3(0, 1.02, 0), Vector3(l, 0.26, 2.5), DARK)
	for sx: float in [-1.0, 1.0]:
		p.box(Vector3(sx * 4.2, 0.62, 0), Vector3(2.7, 0.3, 2.0), low.darkened(0.3))
		p.box(Vector3(sx * (l * 0.5 + 0.28), 1.0, 0), Vector3(0.6, 0.26, 0.3), DARK)
		for x: float in [-0.9, 0.9]:
			for s: float in [-1.0, 1.0]:
				p.tube(Vector3(sx * 4.2 + x, 0.62, s * 0.68), Vector3(sx * 4.2 + x, 0.62, s * 0.82), 0.43, 0.43, 14, Color(0.24, 0.2, 0.18, Materials.K_METAL))
				p.disc(Vector3(sx * 4.2 + x, 0.62, s * 0.82), Vector3(0, 0, s), 0.43, 14, Color(0.2, 0.17, 0.15, Materials.K_METAL))
	var top := 1.15
	match kind:
		"tank":
			p.tube(Vector3(-l * 0.46, 2.45, 0), Vector3(l * 0.46, 2.45, 0), 1.25, 1.25, 16, c)
			for sx: float in [-1.0, 1.0]:
				p.disc(Vector3(sx * l * 0.46, 2.45, 0), Vector3(sx, 0, 0), 1.25, 16, c.darkened(0.12))
				p.box(Vector3(sx * 4.0, 1.4, 0), Vector3(0.4, 0.8, 2.3), low)
			p.cyl(Vector3(0, 3.62, 0), 0.4, 0.4, 0.4, 10, low)
			p.box(Vector3(0, 3.74, 0), Vector3(l * 0.7, 0.05, 0.6), STEEL)
			top = 3.8
		"gondola":
			for s: float in [-1.0, 1.0]:
				p.box(Vector3(0, 2.0, s * 1.3), Vector3(l, 1.7, 0.1), c)
				p.box(Vector3(s * l * 0.5, 2.0, 0), Vector3(0.1, 1.7, 2.6), c)
				for k in 9:
					p.box(Vector3(-l * 0.5 + 0.6 + k * (l - 1.2) / 8.0, 2.0, s * 1.38), Vector3(0.12, 1.7, 0.1), low)
			p.box(Vector3(0, 2.45, 0), Vector3(l - 0.2, 0.3, 2.5), RUST.darkened(0.25))
			top = 2.85
		"flat":
			for s: float in [-1.0, 1.0]:
				var load := Util.color(String(LOADS[rng.randi() % LOADS.size()]))
				YardProps.container(b, xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(s * 3.12, 1.15, 0)), load, false, rng)
		_:
			for s: float in [-1.0, 1.0]:
				YardProps.corrugated(p.m, xf, Vector3(-l * 0.5, 1.15, s * 1.36), Vector3(l * 0.5, 1.15, s * 1.36), 2.35, Vector3(0, 0, s), 0.05, 0.6, c, low)
				p.box(Vector3(s * l * 0.5, 2.32, 0), Vector3(0.1, 2.35, 2.68), c.darkened(0.1))
				p.box(Vector3(0.4, 2.25, s * 1.4), Vector3(2.4, 2.1, 0.08), low)
				p.box(Vector3(0.4, 3.34, s * 1.44), Vector3(5.0, 0.08, 0.06), STEEL)
			p.box(Vector3(0, 2.3, 0), Vector3(l - 0.1, 2.3, 2.56), DARK)
			p.box(Vector3(0, 3.54, 0), Vector3(l + 0.1, 0.12, 2.8), c.darkened(0.25))
			top = 3.6
	if kind != "flat":
		b.box_shape(xf * Vector3(0, top * 0.5 + 0.2, 0), Vector3(l + 0.4, top - 0.4, 2.7), xf.basis)
	b.box_shape(xf * Vector3(0, 0.7, 0), Vector3(l + 0.4, 1.0, 2.5), xf.basis)


# ------------------------------------------------------------------ veículos de carga (parados)

## Carreta: cavalo mecânico e prancha, com contêiner em cima quando há `load`.
static func trailer(b: CellBatcher, xf: Transform3D, col: Color, load: String, rng: RandomNumberGenerator) -> void:
	var p := _p(b, xf)
	var c := _paint(col)
	p.box(Vector3(0, 0.78, -5.2), Vector3(0.9, 0.24, 4.0), DARK)
	p.box(Vector3(0, 1.55, -6.1), Vector3(2.4, 1.5, 1.9), c)
	p.box(Vector3(0, 2.7, -6.0), Vector3(2.34, 0.95, 1.7), c)
	p.box(Vector3(0, 2.62, -6.9), Vector3(2.1, 0.75, 0.1), GLASS)
	for s: float in [-1.0, 1.0]:
		p.box(Vector3(s * 1.19, 2.55, -6.2), Vector3(0.05, 0.7, 1.0), GLASS)
		p.box(Vector3(s * 0.85, 1.05, -7.06), Vector3(0.4, 0.24, 0.06), Color(0.95, 0.95, 0.9, Materials.K_EMISSIVE))
		p.box(Vector3(s * 1.35, 2.6, -6.95), Vector3(0.14, 0.5, 0.1), DARK)
	p.box(Vector3(0, 0.8, -7.06), Vector3(2.4, 0.4, 0.14), DARK)
	p.box(Vector3(0, 1.22, 1.3), Vector3(1.0, 0.24, 11.6), RUST.darkened(0.2))
	for k in 5:
		p.box(Vector3(0, 1.3, -3.8 + k * 2.7), Vector3(2.4, 0.12, 0.3), RUST)
	for z: float in [-6.2, -3.9, 3.6, 4.8, 6.0]:
		for s: float in [-1.0, 1.0]:
			PropBuilder._wheel(p, Vector3(s * 1.08, 0.5, z), Vector3(s, 0, 0))
	p.box(Vector3(0, 0.95, 7.1), Vector3(2.3, 0.16, 0.08), Color(0.7, 0.1, 0.08, Materials.K_PLASTIC))
	if load != "":
		for s: float in [-1.0, 1.0]:
			YardProps.container(b, xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.36, 1.3 + s * 3.05)), Util.color(load), false, rng)
	b.box_shape(xf * Vector3(0, 1.6, -5.9), Vector3(2.4, 3.2, 2.6), xf.basis)
	b.box_shape(xf * Vector3(0, 0.75, 1.3), Vector3(2.4, 1.3, 11.8), xf.basis)


## Empilhadeira de contêiner: corpo, cabine e a lança com o quadro na frente.
static func stacker(b: CellBatcher, xf: Transform3D, col: Color) -> void:
	var p := _p(b, xf)
	var c := _paint(col)
	p.box(Vector3(0, 1.5, 1.0), Vector3(2.6, 1.0, 6.2), c)
	p.box(Vector3(0, 2.1, 3.4), Vector3(2.8, 1.5, 1.7), DARK)
	p.box(Vector3(0, 2.95, 0.6), Vector3(1.5, 1.7, 1.7), c)
	p.box(Vector3(0, 3.1, 0.6), Vector3(1.54, 1.1, 1.4), GLASS)
	p.box(Vector3(0, 3.1, 0.6), Vector3(1.3, 1.1, 1.74), GLASS)
	for z: float in [-1.6, 3.2]:
		for s: float in [-1.0, 1.0]:
			p.tube(Vector3(s * 1.2, 0.85, z), Vector3(s * 1.95, 0.85, z), 0.85, 0.85, 14, DARK)
			p.disc(Vector3(s * 1.95, 0.85, z), Vector3(s, 0, 0), 0.85, 14, DARK)
			p.disc(Vector3(s * 1.96, 0.85, z), Vector3(s, 0, 0), 0.4, 10, YELLOW)
	p.tube(Vector3(0, 3.2, 3.6), Vector3(0, 5.4, -4.2), 0.34, 0.26, 6, c.darkened(0.15))
	for s: float in [-1.0, 1.0]:
		p.tube(Vector3(s * 0.7, 1.9, -0.6), Vector3(s * 0.24, 4.4, -1.4), 0.12, 0.09, 6, STEEL)
	p.box(Vector3(0, 4.7, -4.3), Vector3(0.7, 1.0, 0.7), DARK)
	p.box(Vector3(0, 4.15, -4.3), Vector3(6.0, 0.36, 1.2), YELLOW)
	b.box_shape(xf * Vector3(0, 1.5, 0.9), Vector3(3.9, 3.0, 7.0), xf.basis)


# ------------------------------------------------------------------ ferro-velho

## Prensa de sucata: caixa de aço aberta em cima, tampa levantada pelos pistões e o motor ao lado.
## Prensa de sucata: a caixa aberta na frente (−Z), por onde os carros entram. Com `live`, a tampa e os braços dela são de
## quem a faz andar (PressLine).
static func press(b: CellBatcher, xf: Transform3D, col: Color, live: bool = false) -> void:
	var p := _p(b, xf)
	var c := _paint(col, Materials.K_PLASTIC)
	var low := _paint(col.lerp(YardProps.RUST, 0.5), Materials.K_MATTE)
	p.box(Vector3(0, 0.3, 0), Vector3(3.2, 0.6, 5.4), low)
	for s: float in [-1.0, 1.0]:
		p.box(Vector3(s * 1.5, 1.2, 0), Vector3(0.2, 1.4, 5.4), c)
		for k in 6:
			p.box(Vector3(s * 1.62, 1.2, -2.4 + k * 0.96), Vector3(0.08, 1.4, 0.14), low)
		if not live:
			p.tube(Vector3(s * 1.3, 1.7, 2.2), Vector3(s * 1.2, 3.5, 0.7), 0.1, 0.07, 6, STEEL)
	p.box(Vector3(0, 1.2, 2.6), Vector3(3.2, 1.4, 0.2), c)
	if not live:
		p.box_r(Vector3(0, 3.0, 1.6), Vector3(2.9, 0.22, 4.4), Basis(Vector3.RIGHT, -0.95), c.darkened(0.1))
	p.box(Vector3(2.35, 0.75, 1.4), Vector3(1.1, 1.5, 1.8), YELLOW)
	p.box(Vector3(2.92, 1.0, 1.0), Vector3(0.05, 0.5, 0.5), DARK)
	p.tube(Vector3(2.35, 1.5, 2.0), Vector3(2.35, PRESS_STACK if live else 2.5, 2.0), 0.08, 0.08, 6, DARK)
	if live:                                 # o abafador e as cintas que prendem o cano à parede da caixa
		p.tube(Vector3(2.35, 2.3, 2.0), Vector3(2.35, 3.3, 2.0), 0.16, 0.16, 10, RUST)
		p.box(Vector3(1.98, 1.75, 2.0), Vector3(0.75, 0.05, 0.08), STEEL)
	b.box_shape(xf * Vector3(0, 0.95, 0), Vector3(3.2, 1.9, 5.4), xf.basis)
	b.box_shape(xf * Vector3(2.35, 0.75, 1.4), Vector3(1.1, 1.5, 1.8), xf.basis)


## Esteira de roletes que leva os carros até a prensa: `size.x` de largura, `size.y` de comprimento.
static func conveyor(b: CellBatcher, xf: Transform3D, size: Vector2, col: Color) -> void:
	var p := _p(b, xf)
	var c := _paint(col, Materials.K_PLASTIC)
	var hw := size.x * 0.5
	var hl := size.y * 0.5
	for s: float in [-1.0, 1.0]:
		p.box(Vector3(s * (hw - 0.06), 0.46, 0), Vector3(0.12, 0.24, size.y), c)
		p.box(Vector3(s * (hw - 0.06), 0.585, 0), Vector3(0.14, 0.02, size.y), YELLOW)
		for k in roundi(size.y / 2.2) + 1:
			var z := lerpf(-hl + 0.15, hl - 0.15, k / roundf(size.y / 2.2))
			p.box(Vector3(s * (hw - 0.06), 0.17, z), Vector3(0.1, 0.34, 0.12), c.darkened(0.25))
			p.box(Vector3(s * (hw - 0.06), 0.02, z), Vector3(0.24, 0.04, 0.24), DARK)
	var rolls := roundi(size.y / 0.45)
	for k in rolls:
		var z := -hl + (k + 0.5) * size.y / rolls
		p.tube(Vector3(-hw + 0.12, 0.52, z), Vector3(hw - 0.12, 0.52, z), 0.07, 0.07, 6, STEEL)
	b.box_shape(xf * Vector3(0, 0.3, 0), Vector3(size.x, 0.6, size.y), xf.basis)


## Elevador automotivo de duas colunas, com um carro sem rodas em cima.
static func car_lift(b: CellBatcher, xf: Transform3D, col: Color) -> void:
	var p := _p(b, xf)
	var blue := Color(0.12, 0.28, 0.52, Materials.K_PAINT)
	for s: float in [-1.0, 1.0]:
		p.box(Vector3(s * 1.5, 1.6, 0), Vector3(0.3, 3.2, 0.4), blue)
		p.box(Vector3(s * 1.5, 0.03, 0), Vector3(0.7, 0.06, 1.0), blue.darkened(0.2))
		for z: float in [-1.0, 1.0]:
			p.tube(Vector3(s * 1.4, 1.42, 0), Vector3(s * 0.7, 1.42, z * 1.1), 0.06, 0.06, 5, YELLOW)
		b.box_shape(xf * Vector3(s * 1.5, 1.6, 0), Vector3(0.4, 3.2, 0.5), xf.basis)
	p.box(Vector3(0, 3.2, 0), Vector3(3.3, 0.18, 0.3), blue)
	YardProps.shell(b, xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.48, 0)), col, Util.pos_rng(xf.origin, 31))


## Bancada de mecânico, com a frente em −Z: gaveteiro, torno, painel de ferramentas na parede e um rádio de pilha.
static func tool_bench(b: CellBatcher, xf: Transform3D, col: Color) -> void:
	var p := _p(b, xf)
	var red := Color(col.r, col.g, col.b, Materials.K_PAINT)
	var wood := Color(0.44, 0.33, 0.22, Materials.K_MATTE)
	var board := Color(0.72, 0.66, 0.52, Materials.K_MATTE)
	p.box(Vector3(0, 0.88, 0), Vector3(3.0, 0.07, 0.8), wood)
	p.box(Vector3(0, 0.26, 0), Vector3(2.9, 0.04, 0.7), wood.darkened(0.25))
	for sx: float in [-1.42, 1.42]:
		for sz: float in [-0.33, 0.33]:
			p.box(Vector3(sx, 0.42, sz), Vector3(0.08, 0.84, 0.08), STEEL.darkened(0.35))
	# gaveteiro, latas e uma caixa de ferramentas na prateleira de baixo
	p.box(Vector3(-0.98, 0.45, 0.02), Vector3(0.74, 0.78, 0.66), red)
	for k in 5:
		p.box(Vector3(-0.98, 0.15 + k * 0.15, -0.318), Vector3(0.66, 0.012, 0.02), red.darkened(0.55))
		p.box(Vector3(-0.98, 0.21 + k * 0.15, -0.325), Vector3(0.3, 0.02, 0.03), STEEL)
	p.box(Vector3(0.1, 0.4, 0.0), Vector3(0.52, 0.22, 0.26), Color(0.14, 0.3, 0.5, Materials.K_PAINT))
	p.tube(Vector3(-0.08, 0.55, 0.0), Vector3(0.28, 0.55, 0.0), 0.016, 0.016, 5, STEEL)
	for k in 3:
		p.cyl(Vector3(0.62 + k * 0.24, 0.28, 0.06 * (k % 2)), 0.09, 0.09, 0.24, 10, [YELLOW, Color(0.2, 0.42, 0.3, Materials.K_PAINT), STEEL][k])
	# em cima: o torno, estopa, uma lata de óleo e o rádio, com a antena esticada
	p.box(Vector3(1.08, 0.97, -0.22), Vector3(0.18, 0.12, 0.26), Color(0.2, 0.34, 0.42, Materials.K_PAINT))
	p.box(Vector3(1.08, 1.06, -0.3), Vector3(0.22, 0.08, 0.05), STEEL)
	p.box(Vector3(1.08, 1.06, -0.2), Vector3(0.22, 0.08, 0.05), STEEL)
	p.tube(Vector3(1.08, 0.99, -0.33), Vector3(1.08, 0.99, -0.5), 0.014, 0.014, 6, STEEL)
	p.tube(Vector3(0.98, 0.99, -0.49), Vector3(1.18, 0.99, -0.49), 0.01, 0.01, 5, STEEL)
	p.box_r(Vector3(0.45, 0.935, -0.12), Vector3(0.3, 0.04, 0.22), Basis(Vector3.UP, 0.4), Color(0.78, 0.74, 0.66, Materials.K_MATTE))
	p.cyl(Vector3(0.12, 0.915, 0.1), 0.055, 0.055, 0.13, 10, Color(0.75, 0.2, 0.14, Materials.K_PAINT))
	p.tube(Vector3(0.12, 1.045, 0.1), Vector3(0.05, 1.17, 0.02), 0.02, 0.006, 6, STEEL)
	var radio := Vector3(-0.42, 0.915, 0.08)
	p.box(radio + Vector3(0, 0.08, 0), Vector3(0.27, 0.16, 0.08), Color(0.16, 0.16, 0.17, Materials.K_PLASTIC))
	p.disc(radio + Vector3(-0.06, 0.075, -0.042), Vector3.FORWARD, 0.052, 14, STEEL.darkened(0.2))
	p.box(radio + Vector3(0.065, 0.11, -0.042), Vector3(0.1, 0.035, 0.006), Color(0.93, 0.88, 0.7, Materials.K_PLASTIC))
	p.tube(radio + Vector3(0.12, 0.16, 0.02), radio + Vector3(0.34, 0.52, 0.02), 0.004, 0.003, 4, STEEL)
	# painel na parede: chaves da maior para a menor, martelo, alicates e um cabo enrolado
	p.box(Vector3(0, 1.62, 0.37), Vector3(2.8, 0.95, 0.04), board)
	for k in 8:
		var tall := 0.42 - k * 0.032
		var at := Vector3(-1.2 + k * 0.15, 1.95 - tall * 0.5, 0.335)
		p.box(at, Vector3(0.03, tall, 0.014), STEEL)
		p.box(at + Vector3(0, tall * 0.5, 0), Vector3(0.062, 0.05, 0.016), STEEL)
		p.box(at - Vector3(0, tall * 0.5, 0), Vector3(0.055, 0.04, 0.016), STEEL)
	p.box(Vector3(0.22, 1.74, 0.33), Vector3(0.035, 0.4, 0.03), wood)
	p.box(Vector3(0.22, 1.95, 0.32), Vector3(0.2, 0.06, 0.05), STEEL.darkened(0.3))
	for k in 3:
		var at := Vector3(0.46 + k * 0.16, 1.72, 0.335)
		for s: float in [-1.0, 1.0]:
			p.tube(at + Vector3(s * 0.04, -0.13, 0), at + Vector3(-s * 0.012, 0.06, 0), 0.012, 0.01, 5, [red, YELLOW, Color(0.14, 0.3, 0.5, Materials.K_PLASTIC)][k])
		p.box(at + Vector3(0, 0.1, 0), Vector3(0.035, 0.09, 0.016), STEEL)
	for k in 12:
		var a0 := TAU * k / 12.0
		var a1 := TAU * (k + 1) / 12.0
		p.tube(Vector3(1.12 + cos(a0) * 0.17, 1.68 + sin(a0) * 0.17, 0.32), Vector3(1.12 + cos(a1) * 0.17, 1.68 + sin(a1) * 0.17, 0.32), 0.022, 0.022, 5, Color(0.85, 0.42, 0.1, Materials.K_PLASTIC))
	b.box_shape(xf * Vector3(0, 0.46, 0), Vector3(3.0, 0.92, 0.8), xf.basis)
	b.box_shape(xf * Vector3(0, 1.5, 0.37), Vector3(2.8, 1.2, 0.08), xf.basis)


## Guarita de portão: por cima do balcão, na janela aberta para −Z, o telefone da portaria; ao lado dele fica o bloco.
static func gatehouse(b: CellBatcher, xf: Transform3D, col: Color) -> void:
	var p := _p(b, xf)
	var wall := Color(col.r, col.g, col.b, Materials.K_MATTE)
	var inside := Color(0.8, 0.78, 0.69, Materials.K_MATTE)
	var wood := Color(0.42, 0.3, 0.2, Materials.K_MATTE)
	var cream := Color(0.86, 0.82, 0.7, Materials.K_PLASTIC)
	p.box(Vector3(0, 0.05, 0), Vector3(2.12, 0.1, 1.92), CONCRETE)
	p.box(Vector3(0, 1.25, 0.85), Vector3(2.0, 2.3, 0.1), wall)
	p.box(Vector3(0, 1.25, 0.79), Vector3(1.8, 2.3, 0.02), inside)
	for s: float in [-1.0, 1.0]:
		p.box(Vector3(s * 0.95, 1.25, -0.03), Vector3(0.1, 2.3, 1.74), wall)
		p.box(Vector3(s * 0.89, 1.25, -0.03), Vector3(0.02, 2.3, 1.66), inside)
	p.box(Vector3(0, 0.55, -0.85), Vector3(2.0, 0.9, 0.1), wall)
	p.box(Vector3(0, 2.2, -0.85), Vector3(2.0, 0.4, 0.1), wall)
	p.box(Vector3(0, 0.3, -0.905), Vector3(2.0, 0.4, 0.02), wall.darkened(0.35))
	p.box(Vector3(0, 1.03, -0.98), Vector3(1.96, 0.06, 0.56), wood)
	p.box(Vector3(0, 2.45, -0.1), Vector3(2.44, 0.1, 2.4), Color(0.48, 0.44, 0.38, Materials.K_MATTE))
	p.box(Vector3(0, 2.37, -0.2), Vector3(0.7, 0.05, 0.12), Color(1.0, 0.96, 0.86, Materials.K_EMISSIVE), Vector2(2.2, 1.2))
	# relógio de parede e calendário, ao fundo
	p.disc(Vector3(0.42, 1.82, 0.772), Vector3.FORWARD, 0.17, 20, DARK)
	p.disc(Vector3(0.42, 1.82, 0.768), Vector3.FORWARD, 0.15, 20, WHITE)
	p.box(Vector3(0.42, 1.872, 0.764), Vector3(0.011, 0.115, 0.004), DARK)
	p.box(Vector3(0.455, 1.82, 0.764), Vector3(0.078, 0.014, 0.004), DARK)
	p.box(Vector3(-0.4, 1.7, 0.772), Vector3(0.34, 0.46, 0.008), Color(0.72, 0.2, 0.16, Materials.K_MATTE))
	p.box(Vector3(-0.4, 1.6, 0.766), Vector3(0.28, 0.22, 0.008), WHITE)
	# telefone de mesa, com o fone no gancho e o fio descendo pelo balcão
	var at := Vector3(-0.52, 1.06, -0.98)
	p.box_r(at + Vector3(0, 0.035, 0), Vector3(0.2, 0.06, 0.2), Basis(Vector3.RIGHT, 0.12), cream)
	p.box_r(at + Vector3(0.0, 0.068, -0.04), Vector3(0.11, 0.008, 0.09), Basis(Vector3.RIGHT, 0.12), DARK)
	p.tube(at + Vector3(-0.1, 0.105, 0.055), at + Vector3(0.1, 0.105, 0.055), 0.017, 0.017, 7, cream.darkened(0.08))
	for s: float in [-1.0, 1.0]:
		p.box(at + Vector3(s * 0.095, 0.088, 0.055), Vector3(0.05, 0.036, 0.056), cream.darkened(0.08))
	p.tube(at + Vector3(-0.1, 0.03, 0.06), at + Vector3(-0.26, 0.012, 0.13), 0.006, 0.006, 4, DARK)
	p.tube(at + Vector3(-0.26, 0.012, 0.13), at + Vector3(-0.3, 0.012, 0.3), 0.006, 0.006, 4, DARK)
	b.add_sign({"text": "PORTARIA", "pos": xf * Vector3(0, 2.2, -0.908), "yaw": xf.basis.get_euler().y, "width": 1.3, "height": 0.24,
		"color": Color(0.95, 0.94, 0.88), "bg": Color(0, 0, 0, 0), "kind": "street"})
	b.box_shape(xf * Vector3(0, 1.25, 0), Vector3(2.0, 2.5, 1.8), xf.basis)
	b.box_shape(xf * Vector3(0, 0.53, -1.05), Vector3(1.96, 1.06, 0.42), xf.basis)
