class_name YardProps
extends RefCounted
## Objetos de ferro-velho e pátio industrial: contêineres de chapa ondulada, carcaças, pneus,
## tambores, fardos, barreiras, caçambas, bancadas, prateleiras, montes de sucata. Cada um desenha a
## malha e já registra a colisão, porque quase todos servem de abrigo. −Z = frente; `level` empilha.

const CONTAINER := Vector3(2.44, 2.59, 6.06)
const SHELL := Vector3(1.72, 1.26, 4.1)
const TRUCK := Vector3(2.35, 3.2, 7.6)
const BALE := Vector3(1.15, 0.92, 1.05)
const CRATE := 1.05
const RUST := Color(0.42, 0.23, 0.14)
const STEEL := Color(0.47, 0.48, 0.49, Materials.K_METAL)
const DARK := Color(0.09, 0.09, 0.1, Materials.K_MATTE)
const WOOD := Color(0.6, 0.46, 0.3, Materials.K_MATTE)
const CARD := Color(0.66, 0.5, 0.33, Materials.K_MATTE)
const SCRAP_COLORS := ["#6B4632", "#7D8285", "#54402F", "#8C3A2E", "#3E5A78", "#A8A292", "#5C6A5A", "#93702F", "#3A3C3F"]


static func build(b: CellBatcher, yard: YardLayout, it: Dictionary) -> void:
	build_at(b, yard.to_world(float(it.at[0]), float(it.at[1])), deg_to_rad(float(it.get("yaw", 0.0))), it)


static func build_at(b: CellBatcher, pos: Vector3, yaw: float, it: Dictionary) -> void:
	var level := int(it.get("level", 0))
	var rng := Util.pos_rng(pos + Vector3(0, level, 0), 911)
	var col := Util.color(String(it.get("color", "#8A8F92")))
	match String(it.type):
		"container":
			container(b, _xf(pos + Vector3(0, CONTAINER.y * level, 0), yaw), col, bool(it.get("open", false)), rng)
		"shell":
			shell(b, _xf(pos + Vector3(0, 1.02 * level, 0), yaw), col, rng)
		"truck":
			truck(b, _xf(pos, yaw), col, Util.color(String(it.box)), String(it.get("load", "")) == "sacos")
		"tyres":
			tyres(b, pos, int(it.count), rng)
		"barrier":
			barrier(b, _xf(pos, yaw))
		"bale":
			bale(b, _xf(pos + Vector3(0, BALE.y * level, 0), yaw), rng)
		"crate":
			crate(b, _xf(pos + Vector3(0, CRATE * level, 0), yaw))
		"skip":
			skip(b, _xf(pos, yaw), col, rng)
		"drum":
			drum(b, pos, col)
		"pallets":
			pallets(b, _xf(pos, yaw), int(it.count), rng)
		"shelf":
			shelf(b, _xf(pos, yaw), rng)
		"bench":
			bench(b, _xf(pos, yaw), rng)
		"boxes":
			boxes(b, _xf(pos, yaw), int(it.count), rng)
		"scrap":
			scrap(b, pos, Util.vec2(it.size), float(it.height), rng)
		"scale":
			scale(b, _xf(pos, yaw), Util.vec2(it.size))
			if it.has("dial"):
				scale_dial(b, _xf(pos, yaw).translated_local(Vector3(float(it.dial[0]), 0.0, float(it.dial[1]))))
		_:
			push_warning("YardProps: objeto desconhecido: %s" % it.type)


static func _xf(pos: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), pos)


static func paint(c: Color, kind: float = Materials.K_PLASTIC) -> Color:
	return Color(c.r, c.g, c.b, kind)


## Chapa ondulada (perfil trapezoidal) de `a` a `b`, no plano local de `xf`, com a face para `out`.
## A tinta queima de ferrugem perto do chão (`low`).
static func corrugated(m: MeshBuilder, xf: Transform3D, a: Vector3, b: Vector3, height: float, out: Vector3,
		depth: float, period: float, col: Color, low: Color) -> void:
	var length := a.distance_to(b)
	var n := maxi(1, roundi(length / period))
	var step := length / n
	var dir := (b - a) / length
	var cuts := [0.0, 0.34, 0.5, 0.84, 1.0]
	var deep := [0.0, 0.0, 1.0, 1.0, 0.0]
	var up := Vector3(0, height, 0)
	for i in n:
		for k in 4:
			var q0: Vector3 = a + dir * (i + float(cuts[k])) * step - out * depth * float(deep[k])
			var q1: Vector3 = a + dir * (i + float(cuts[k + 1])) * step - out * depth * float(deep[k + 1])
			var nn := (q1 - q0).cross(Vector3.UP).normalized()
			if nn.dot(out) < 0.0:
				nn = -nn
			nn = (nn + out * 1.1).normalized()       # vinco suave: a quina não estoura no sol rasante
			m.add_quad_colors(xf * q0, xf * q1, xf * (q1 + up), xf * (q0 + up), xf.basis * nn, low, low, col, col, Vector2.ZERO)


# ------------------------------------------------------------------ peças grandes

static func container(b: CellBatcher, xf: Transform3D, col: Color, open: bool, rng: RandomNumberGenerator) -> void:
	var m := b.mb("prop", xf.origin)
	var p := PropBuilder.P.new(m, xf)
	var h := CONTAINER * 0.5
	var c := paint(col)
	var low := paint(col.lerp(RUST, rng.randf_range(0.35, 0.75)))
	var frame := paint(col.darkened(0.22))
	var e := 0.13                       # perfis da estrutura
	for sx: float in [-1.0, 1.0]:
		corrugated(m, xf, Vector3(sx * (h.x - 0.02), 0.16, -h.z + e), Vector3(sx * (h.x - 0.02), 0.16, h.z - e), CONTAINER.y - 0.32,
			Vector3(sx, 0, 0), 0.055, 0.3, c, low)
		p.box(Vector3(sx * (h.x - 0.07), 0.08, 0), Vector3(0.14, 0.16, CONTAINER.z), frame)
		p.box(Vector3(sx * (h.x - 0.07), CONTAINER.y - 0.08, 0), Vector3(0.14, 0.16, CONTAINER.z), frame)
		for sz: float in [-1.0, 1.0]:
			p.box(Vector3(sx * (h.x - 0.075), h.y, sz * (h.z - 0.075)), Vector3(0.15, CONTAINER.y, 0.15), frame)
	corrugated(m, xf, Vector3(-h.x + e, 0.16, h.z - 0.03), Vector3(h.x - e, 0.16, h.z - 0.03), CONTAINER.y - 0.32, Vector3(0, 0, 1), 0.055, 0.3, c, low)
	p.box(Vector3(0, CONTAINER.y - 0.05, 0), Vector3(CONTAINER.x - 0.1, 0.05, CONTAINER.z - 0.1), c.darkened(0.08))
	if not open:
		p.box(Vector3(0, h.y, 0), CONTAINER - Vector3(0.3, 0.3, 0.3), DARK)      # miolo: nada vaza pelas frestas
	for sz: float in [-1.0, 1.0]:
		p.box(Vector3(0, 0.08, sz * (h.z - 0.07)), Vector3(CONTAINER.x, 0.16, 0.14), frame)
		p.box(Vector3(0, CONTAINER.y - 0.08, sz * (h.z - 0.07)), Vector3(CONTAINER.x, 0.16, 0.14), frame)
	# portas na ponta −Z: fechadas, ou escancaradas com o fundo escuro à mostra
	var leaf := Vector3(CONTAINER.x * 0.5 - 0.17, CONTAINER.y - 0.36, 0.05)
	if open:
		p.box(Vector3(0, h.y, -h.z + 0.6), Vector3(CONTAINER.x - 0.3, CONTAINER.y - 0.36, 0.03), DARK)
		for sx: float in [-1.0, 1.0]:
			var bs := Basis(Vector3.UP, sx * 1.95)
			var hinge := Vector3(sx * (h.x - 0.08), h.y, -h.z)
			p.box_r(hinge + bs * Vector3(-sx * leaf.x * 0.5, 0, 0), leaf, bs, c)
	else:
		for sx: float in [-1.0, 1.0]:
			p.box(Vector3(sx * (leaf.x * 0.5 + 0.015), h.y, -h.z + 0.03), leaf, c)
			for k in 2:
				var x := sx * (0.22 + k * 0.5)
				p.box(Vector3(x, h.y, -h.z - 0.03), Vector3(0.045, CONTAINER.y - 0.42, 0.045), STEEL)
			p.box(Vector3(sx * 0.46, 1.05, -h.z - 0.055), Vector3(0.42, 0.05, 0.03), STEEL)
	b.box_shape(xf * Vector3(0, h.y, 0), CONTAINER, xf.basis)


## Carcaça: sem rodas, sem vidros, capô aberto num buraco escuro, teto às vezes amassado. `fresh` é a que chegou há pouco:
## tem cor dos dois lados e o porta-malas de verdade, aberto à espera de uma tampa que se mexa.
static func shell(b: CellBatcher, xf: Transform3D, col: Color, rng: RandomNumberGenerator, fresh: bool = false) -> void:
	var p := PropBuilder.P.new(b.mb("prop", xf.origin), xf)
	var w := SHELL.x
	var l := SHELL.z
	var c := paint(col, Materials.K_MATTE)
	var worn := paint(col.lerp(RUST, rng.randf_range(0.45, 0.8) * (0.2 if fresh else 1.0)), Materials.K_MATTE)
	var crush := 0.0 if fresh else rng.randf_range(0.0, 0.16)
	p.box(Vector3(0, 0.12, 0), Vector3(w - 0.16, 0.24, l - 0.3), DARK)
	for sx: float in [-1.0, 1.0]:
		p.box(Vector3(sx * (w * 0.5 - 0.05), 0.46, 0), Vector3(0.1, 0.44, l - 0.1), c if sx > 0.0 else worn)
		for sz: float in [-1.0, 1.0]:      # caixas de roda vazias
			p.box(Vector3(sx * (w * 0.5 - 0.02), 0.3, sz * (l * 0.5 - 0.78)), Vector3(0.09, 0.4, 0.66), DARK)
	p.box(Vector3(0, 0.44, -l * 0.5 + 0.08), Vector3(w, 0.4, 0.14), worn)
	p.box(Vector3(0, 0.46, l * 0.5 - 0.08), Vector3(w, 0.44, 0.14), c)
	p.box(Vector3(0, 0.36, -l * 0.5 + 0.62), Vector3(w - 0.24, 0.24, 0.95), DARK)
	p.box_r(Vector3(0, 0.66, -l * 0.5 + 0.98), Vector3(w - 0.12, 0.035, 0.42), Basis(Vector3.RIGHT, 0.1), worn)
	if fresh:
		p.box(Vector3(0, 0.46, l * 0.5 - 0.86), Vector3(w - 0.18, 0.42, 0.04), DARK)
	else:
		p.box(Vector3(0, 0.67, l * 0.5 - 0.46), Vector3(w - 0.06, 0.04, 0.82), c)
	p.box(Vector3(0, 0.34, 0.35), Vector3(w - 0.2, 0.2, 1.9), paint(col.darkened(0.75), Materials.K_MATTE))
	# colunas e teto
	var top := SHELL.y - 0.05 - crush
	for sx: float in [-1.0, 1.0]:
		var x := sx * (w * 0.5 - 0.08)
		p.tube(Vector3(x, 0.66, -0.82), Vector3(x * 0.88, top, -0.3), 0.04, 0.035, 5, worn)
		p.tube(Vector3(x, 0.66, 0.42), Vector3(x * 0.88, top, 0.42), 0.035, 0.035, 5, c)
		p.tube(Vector3(x, 0.68, 1.42), Vector3(x * 0.88, top, 1.02), 0.05, 0.04, 5, worn)
	p.box_r(Vector3(0, top, 0.36), Vector3(w - 0.32, 0.05, 1.42), Basis(Vector3.RIGHT, crush * 0.5), worn)
	b.box_shape(xf * Vector3(0, 0.36, 0), Vector3(w, 0.72, l), xf.basis)
	b.box_shape(xf * Vector3(0, SHELL.y * 0.5, 0.36), Vector3(w - 0.2, SHELL.y, 2.1), xf.basis)


## Caminhão-baú estacionado.
static func truck(b: CellBatcher, xf: Transform3D, col: Color, box_col: Color, open: bool = false) -> void:
	var p := PropBuilder.P.new(b.mb("prop", xf.origin), xf)
	var c := paint(col, Materials.K_PAINT)
	var w := TRUCK.x
	var l := TRUCK.z
	p.box(Vector3(0, 0.62, 0.1), Vector3(0.9, 0.22, l - 0.4), DARK)
	p.box(Vector3(0, 1.05, -l * 0.5 + 0.95), Vector3(w - 0.2, 1.0, 1.7), c)
	p.box(Vector3(0, 1.95, -l * 0.5 + 1.05), Vector3(w - 0.3, 0.8, 1.44), Color(0.1, 0.12, 0.14, Materials.K_GLASS))
	p.box(Vector3(0, 2.38, -l * 0.5 + 1.08), Vector3(w - 0.34, 0.1, 1.4), c)
	p.box(Vector3(0, 0.66, -l * 0.5 + 0.07), Vector3(w - 0.16, 0.26, 0.14), Color(0.13, 0.13, 0.14, Materials.K_PLASTIC))
	for sx: float in [-1.0, 1.0]:
		p.box(Vector3(sx * (w * 0.5 - 0.36), 0.98, -l * 0.5 + 0.09), Vector3(0.34, 0.2, 0.05), Color(0.95, 0.95, 0.9, 1.0), Vector2.ZERO)
	var body := Vector3(w, 2.2, l - 2.15)
	var bc := paint(box_col)
	p.box(Vector3(0, 0.95 + body.y * 0.5, l * 0.5 - body.z * 0.5), body, bc)
	for k in 6:
		for sx: float in [-1.0, 1.0]:
			p.box(Vector3(sx * (w * 0.5 + 0.012), 0.95 + body.y * 0.5, l * 0.5 - 0.35 - k * (body.z - 0.7) / 5.0), Vector3(0.03, body.y - 0.1, 0.06), bc.darkened(0.16))
	if open:
		_truck_sacks(p, w, 0.95, body.y, l * 0.5, bc)
	else:
		p.box(Vector3(0, 0.95 + body.y * 0.5, l * 0.5 + 0.012), Vector3(0.04, body.y - 0.1, 0.03), bc.darkened(0.35))
	for sx: float in [-1.0, 1.0]:
		for z: float in [-l * 0.5 + 1.25, l * 0.5 - 1.5]:
			PropBuilder._wheel(p, Vector3(sx * (w * 0.5 - 0.1), 0.42, z), Vector3(sx, 0, 0))
	b.box_shape(xf * Vector3(0, TRUCK.y * 0.5, l * 0.5 - body.z * 0.5), Vector3(w, TRUCK.y, body.z), xf.basis)
	b.box_shape(xf * Vector3(0, 1.2, -l * 0.5 + 1.0), Vector3(w - 0.2, 2.4, 1.9), xf.basis)


## O baú aberto: portas viradas para os lados e a carga de sacos na beira.
static func _truck_sacks(p: PropBuilder.P, w: float, floor_y: float, h: float, back: float, col: Color) -> void:
	p.box(Vector3(0, floor_y + h * 0.5, back + 0.006), Vector3(w - 0.24, h - 0.2, 0.012), Color(0.05, 0.05, 0.055, Materials.K_MATTE))
	for sx: float in [-1.0, 1.0]:
		p.box_r(Vector3(sx * (w * 0.5 + 0.06), floor_y + h * 0.5, back - 0.5), Vector3(0.05, h - 0.12, w * 0.5 - 0.06), Basis(Vector3.UP, sx * 0.06), col.darkened(0.08))
	var jute := Color(0.71, 0.58, 0.4, Materials.K_MATTE)
	for row in 5:
		for k in 3 - row / 3:
			var x := (k - (2 - row / 3) * 0.5) * 0.68
			p.box_r(Vector3(x, floor_y + 0.23 + row * 0.25, back + 0.02), Vector3(0.64, 0.23, 0.3 - 0.03 * (row % 2)), Basis(Vector3.BACK, 0.05 * ((row + k) % 3 - 1)),
				jute.darkened(0.07 * ((row * 2 + k) % 3)))


## Caçamba de entulho com restos aparecendo por cima.
static func skip(b: CellBatcher, xf: Transform3D, col: Color, rng: RandomNumberGenerator) -> void:
	var m := b.mb("prop", xf.origin)
	var p := PropBuilder.P.new(m, xf)
	var c := paint(col)
	var low := paint(col.lerp(RUST, 0.6))
	var hw := 0.85
	var top := 1.24
	var lt := 1.75                      # meia-largura em cima e embaixo, no comprimento
	var lb := 1.25
	for sx: float in [-1.0, 1.0]:
		var a := Vector3(sx * hw, 0.1, -lb)
		var d := Vector3(sx * hw, 0.1, lb)
		m.add_quad_colors(xf * a, xf * d, xf * Vector3(sx * hw, top, lt), xf * Vector3(sx * hw, top, -lt), xf.basis * Vector3(sx, 0, 0), low, low, c, c, Vector2.ZERO)
		m.add_quad_colors(xf * a, xf * d, xf * Vector3(sx * (hw - 0.05), top, lt), xf * Vector3(sx * (hw - 0.05), top, -lt), xf.basis * Vector3(-sx, 0, 0), low, low, low, low, Vector2.ZERO)
		p.box(Vector3(sx * hw, top, 0), Vector3(0.12, 0.09, lt * 2.0), c.darkened(0.15))
		for k in 3:
			p.box(Vector3(sx * (hw + 0.03), 0.68, -0.95 + k * 0.95), Vector3(0.07, 1.06, 0.09), c.darkened(0.12))
	for sz: float in [-1.0, 1.0]:
		var n := Vector3(0, -0.4, sz).normalized()
		m.add_quad_colors(xf * Vector3(-hw, 0.1, sz * lb), xf * Vector3(hw, 0.1, sz * lb), xf * Vector3(hw, top, sz * lt), xf * Vector3(-hw, top, sz * lt), xf.basis * n, low, low, c, c, Vector2.ZERO)
		m.add_quad_colors(xf * Vector3(-hw, 0.1, sz * lb), xf * Vector3(hw, 0.1, sz * lb), xf * Vector3(hw, top, sz * (lt - 0.05)), xf * Vector3(-hw, top, sz * (lt - 0.05)), xf.basis * -n, low, low, low, low, Vector2.ZERO)
		p.box(Vector3(0, top, sz * lt), Vector3(hw * 2.0 + 0.12, 0.09, 0.12), c.darkened(0.15))
	p.box(Vector3(0, 0.95, 0), Vector3(hw * 2.0 - 0.08, 0.1, lt * 1.75), paint(RUST.darkened(0.35), Materials.K_MATTE))
	for k in 12:
		_junk(p, Vector3(rng.randf_range(-0.6, 0.6), 1.05 + rng.randf() * 0.2, rng.randf_range(-1.3, 1.3)), 0.75, rng)
	b.box_shape(xf * Vector3(0, top * 0.5, 0), Vector3(hw * 2.0, top, lt * 1.9), xf.basis)


# ------------------------------------------------------------------ peças médias

## Barreira de concreto de perfil inclinado.
static func barrier(b: CellBatcher, xf: Transform3D) -> void:
	var m := b.mb("prop", xf.origin)
	var c := Color(0.68, 0.67, 0.63, Materials.K_MATTE)
	var low := Color(0.47, 0.45, 0.41, Materials.K_MATTE)
	var prof := [Vector2(0.27, 0.0), Vector2(0.27, 0.13), Vector2(0.14, 0.4), Vector2(0.09, 0.92)]
	var hl := 1.0
	for s: float in [-1.0, 1.0]:
		for k in 3:
			var q0: Vector2 = prof[k]
			var q1: Vector2 = prof[k + 1]
			var n := Vector3(0, q0.x - q1.x, s * (q1.y - q0.y)).normalized()
			var c0 := low.lerp(c, float(k) / 3.0)
			var c1 := low.lerp(c, float(k + 1) / 3.0)
			m.add_quad_colors(xf * Vector3(-hl, q0.y, s * q0.x), xf * Vector3(hl, q0.y, s * q0.x), xf * Vector3(hl, q1.y, s * q1.x),
				xf * Vector3(-hl, q1.y, s * q1.x), xf.basis * n, c0, c0, c1, c1, Vector2.ZERO)
			m.add_quad(xf * Vector3(s * hl, q0.y, -q0.x), xf * Vector3(s * hl, q0.y, q0.x), xf * Vector3(s * hl, q1.y, q1.x), xf * Vector3(s * hl, q1.y, -q1.x),
				xf.basis * Vector3(s, 0, 0), c0, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	m.add_quad(xf * Vector3(-hl, 0.92, -0.09), xf * Vector3(hl, 0.92, -0.09), xf * Vector3(hl, 0.92, 0.09), xf * Vector3(-hl, 0.92, 0.09), Vector3.UP, c,
		Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	b.box_shape(xf * Vector3(0, 0.46, 0), Vector3(2.0, 0.92, 0.46), xf.basis)


## Fardo de sucata prensada, amarrado com fita de aço.
static func bale(b: CellBatcher, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	var p := PropBuilder.P.new(b.mb("prop", xf.origin), xf)
	var h := BALE * 0.5
	p.box(Vector3(0, h.y, 0), BALE - Vector3(0.06, 0.02, 0.06), paint(Color(0.33, 0.3, 0.28), Materials.K_MATTE))
	for k in 26:
		var face := k % 5
		var c := Util.color(String(SCRAP_COLORS[rng.randi() % SCRAP_COLORS.size()]))
		c.a = Materials.K_METAL if rng.randf() < 0.35 else Materials.K_MATTE
		var s := Vector2(rng.randf_range(0.16, 0.5), rng.randf_range(0.08, 0.26))
		var o := Vector2(rng.randf_range(-0.34, 0.34), rng.randf_range(-0.3, 0.3))
		var tilt := rng.randf_range(-0.3, 0.3)
		match face:
			0, 1:
				var sx := 1.0 if face == 0 else -1.0
				p.box_r(Vector3(sx * (h.x - 0.02), h.y + o.y, o.x), Vector3(0.06, s.y, s.x), Basis(Vector3.RIGHT, tilt), c)
			2, 3:
				var sz := 1.0 if face == 2 else -1.0
				p.box_r(Vector3(o.x, h.y + o.y, sz * (h.z - 0.02)), Vector3(s.x, s.y, 0.06), Basis(Vector3.BACK, tilt), c)
			_:
				p.box_r(Vector3(o.x, BALE.y - 0.02, o.y), Vector3(s.x, 0.06, s.y), Basis(Vector3.UP, tilt * 3.0), c)
	for x: float in [-0.3, 0.3]:
		p.box(Vector3(x, h.y, 0), Vector3(0.035, BALE.y + 0.02, BALE.z + 0.03), STEEL)
	b.box_shape(xf * Vector3(0, h.y, 0), BALE, xf.basis)


static func crate(b: CellBatcher, xf: Transform3D) -> void:
	var p := PropBuilder.P.new(b.mb("prop", xf.origin), xf)
	var s := CRATE
	p.box(Vector3(0, s * 0.5, 0), Vector3(s - 0.08, s - 0.06, s - 0.08), WOOD.darkened(0.32))
	for side in 4:
		var bs := Basis(Vector3.UP, side * PI * 0.5)
		for k in 4:
			p.box_r(bs * Vector3(0, 0.14 + k * 0.255, s * 0.5 - 0.03), Vector3(s, 0.2, 0.035), bs, WOOD.darkened(0.04 * (k % 2)))
		p.box_r(bs * Vector3(s * 0.5 - 0.06, s * 0.5, s * 0.5 - 0.005), Vector3(0.1, s, 0.03), bs, WOOD.darkened(0.14))
	for k in 5:
		p.box(Vector3(-0.42 + k * 0.21, s - 0.01, 0), Vector3(0.185, 0.03, s), WOOD.lightened(0.04 * (k % 2)))
	b.box_shape(xf * Vector3(0, s * 0.5, 0), Vector3.ONE * s, xf.basis)


static func tyres(b: CellBatcher, pos: Vector3, count: int, rng: RandomNumberGenerator) -> void:
	var p := PropBuilder.P.new(b.mb("prop", pos), Transform3D(Basis.IDENTITY, pos))
	var rubber := Color(0.075, 0.075, 0.08, Materials.K_MATTE)
	var last := Vector3.ZERO
	for k in count:
		last = Vector3(rng.randf_range(-0.05, 0.05), k * 0.215, rng.randf_range(-0.05, 0.05))
		p.cyl(last, 0.31, 0.35, 0.07, 14, rubber)
		p.cyl(last + Vector3(0, 0.07, 0), 0.35, 0.31, 0.13, 14, rubber.lightened(0.02))
	p.disc(last + Vector3(0, 0.203, 0), Vector3.UP, 0.19, 12, Color(0.02, 0.02, 0.022, Materials.K_MATTE))
	b.cylinder_shape(pos, 0.34, count * 0.215)


static func drum(b: CellBatcher, pos: Vector3, col: Color) -> void:
	var p := PropBuilder.P.new(b.mb("prop", pos), Transform3D(Basis.IDENTITY, pos))
	var c := paint(col)
	p.cyl(Vector3.ZERO, 0.29, 0.29, 0.88, 14, c)
	for y: float in [0.0, 0.29, 0.58, 0.85]:
		p.cyl(Vector3(0, y, 0), 0.302, 0.302, 0.03, 14, c.darkened(0.2))
	p.disc(Vector3(0, 0.884, 0), Vector3.UP, 0.27, 12, c.darkened(0.1))
	b.cylinder_shape(pos, 0.3, 0.9)


static func pallets(b: CellBatcher, xf: Transform3D, count: int, rng: RandomNumberGenerator) -> void:
	var p := PropBuilder.P.new(b.mb("prop", xf.origin), xf)
	for n in count:
		var y := n * 0.145
		var o := Vector3(rng.randf_range(-0.03, 0.03), y, rng.randf_range(-0.03, 0.03))
		var c := WOOD.darkened(rng.randf_range(0.0, 0.25))
		for k in 3:
			p.box(o + Vector3(-0.5 + k * 0.5, 0.05, 0), Vector3(0.1, 0.09, 1.0), c.darkened(0.2))
		for k in 5:
			p.box(o + Vector3(0, 0.12, -0.44 + k * 0.22), Vector3(1.2, 0.022, 0.13), c)
	b.box_shape(xf * Vector3(0, count * 0.0725, 0), Vector3(1.2, count * 0.145, 1.0), xf.basis)


## Plataforma da balança de caminhões, rente ao chão (só visual).
static func scale(b: CellBatcher, xf: Transform3D, size: Vector2) -> void:
	var p := PropBuilder.P.new(b.mb("prop", xf.origin), xf)
	p.box(Vector3(0, 0.012, 0), Vector3(size.x, 0.024, size.y), Color(0.34, 0.35, 0.36, Materials.K_MATTE))
	for k in 5:
		p.box(Vector3(0, 0.026, -size.y * 0.5 + 0.1 + k * (size.y - 0.2) / 4.0), Vector3(size.x, 0.006, 0.12), Color(0.24, 0.24, 0.25, Materials.K_METAL))
	for sx: float in [-1.0, 1.0]:
		p.box(Vector3(sx * size.x * 0.5, 0.02, 0), Vector3(0.14, 0.05, size.y), Color(0.78, 0.6, 0.14, Materials.K_MATTE))


## O mostrador da balança, de pé ao lado da plataforma e virado para −Z. Sem nada em cima, o ponteiro não volta ao zero.
static func scale_dial(b: CellBatcher, xf: Transform3D) -> void:
	var p := PropBuilder.P.new(b.mb("prop", xf.origin), xf)
	var paint := Color(0.24, 0.34, 0.3, Materials.K_PAINT)
	var ink := Color(0.12, 0.12, 0.13, Materials.K_MATTE)
	var c := Vector3(0, 1.72, 0)
	p.box(Vector3(0, 0.05, 0), Vector3(0.5, 0.1, 0.42), Color(0.6, 0.59, 0.56, Materials.K_MATTE))
	p.box(Vector3(0, 0.72, 0), Vector3(0.24, 1.3, 0.16), paint)
	p.box(Vector3(0, 0.95, -0.09), Vector3(0.16, 0.1, 0.02), Color(0.72, 0.6, 0.3, Materials.K_METAL))
	p.tube(c + Vector3(0, 0, 0.11), c + Vector3(0, 0, -0.11), 0.46, 0.46, 28, paint)
	p.disc(c + Vector3(0, 0, 0.11), Vector3.BACK, 0.46, 28, paint)
	p.disc(c + Vector3(0, 0, -0.111), Vector3.FORWARD, 0.455, 28, Color(0.72, 0.6, 0.3, Materials.K_METAL))
	p.disc(c + Vector3(0, 0, -0.114), Vector3.FORWARD, 0.41, 28, Color(0.95, 0.94, 0.88, Materials.K_MATTE))
	for k in 40:
		var turn := Basis(Vector3.FORWARD, TAU * k / 40.0)
		var long := k % 5 == 0
		p.box_r(c + turn * Vector3(0, 0.36 if long else 0.375, 0) + Vector3(0, 0, -0.116), Vector3(0.016 if long else 0.007, 0.07 if long else 0.04, 0.003), turn, ink)
	var lean := Basis(Vector3.FORWARD, 0.16)
	p.box_r(c + lean * Vector3(0, 0.12, 0) + Vector3(0, 0, -0.122), Vector3(0.018, 0.42, 0.004), lean, Color(0.78, 0.12, 0.09, Materials.K_MATTE))
	p.disc(c + Vector3(0, 0, -0.126), Vector3.FORWARD, 0.035, 12, ink)
	b.box_shape(xf * Vector3(0, 1.1, 0), Vector3(0.5, 2.2, 0.42), xf.basis)


# ------------------------------------------------------------------ galpão

static func shelf(b: CellBatcher, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	var p := PropBuilder.P.new(b.mb("prop", xf.origin), xf)
	var frame := Color(0.2, 0.33, 0.45, Materials.K_PLASTIC)
	for sx: float in [-1.45, 1.45]:
		for sz: float in [-0.24, 0.24]:
			p.box(Vector3(sx, 1.15, sz), Vector3(0.05, 2.3, 0.05), frame)
	for k in 4:
		var y := 0.28 + k * 0.6
		p.box(Vector3(0, y, 0), Vector3(2.95, 0.035, 0.52), STEEL)
		var x := -1.28
		while x < 1.2:
			var w := rng.randf_range(0.28, 0.52)
			if rng.randf() < 0.8:
				var h := rng.randf_range(0.18, 0.42)
				var c := CARD.darkened(rng.randf_range(0.0, 0.3)) if rng.randf() < 0.75 else Color(0.2, 0.24, 0.3, Materials.K_PLASTIC)
				p.box(Vector3(x + w * 0.5, y + 0.02 + h * 0.5, rng.randf_range(-0.04, 0.04)), Vector3(w - 0.03, h, 0.42), c)
			x += w
	b.box_shape(xf * Vector3(0, 1.15, 0), Vector3(3.0, 2.3, 0.54), xf.basis)


## Bancada de desmonte: bandejas, celulares abertos, luminária.
static func bench(b: CellBatcher, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	var p := PropBuilder.P.new(b.mb("prop", xf.origin), xf)
	var top := 0.88
	p.box(Vector3(0, top - 0.03, 0), Vector3(3.4, 0.06, 1.1), WOOD.darkened(0.1))
	for sx: float in [-1.55, 1.55]:
		for sz: float in [-0.45, 0.45]:
			p.box(Vector3(sx, (top - 0.06) * 0.5, sz), Vector3(0.09, top - 0.06, 0.09), WOOD.darkened(0.3))
	p.box(Vector3(0, 0.28, 0), Vector3(3.1, 0.03, 0.85), WOOD.darkened(0.2))
	for k in 4:
		var c := Color([0.18, 0.62, 0.7, 0.16][k], [0.36, 0.2, 0.55, 0.42][k], [0.6, 0.16, 0.2, 0.3][k], Materials.K_PLASTIC)
		var x := -1.35 + k * 0.62
		p.box(Vector3(x, top + 0.04, -0.3), Vector3(0.46, 0.08, 0.32), c)
		p.box(Vector3(x, top + 0.081, -0.3), Vector3(0.4, 0.004, 0.26), c.darkened(0.6))
		for n in 5:
			p.box_r(Vector3(x + rng.randf_range(-0.14, 0.14), top + 0.09, -0.3 + rng.randf_range(-0.08, 0.08)), Vector3(0.07, 0.012, 0.14),
				Basis(Vector3.UP, rng.randf() * TAU), Color(0.1, 0.1, 0.12, Materials.K_PLASTIC))
	for k in 14:
		p.box_r(Vector3(rng.randf_range(-1.5, 1.1), top + 0.008, rng.randf_range(0.02, 0.45)), Vector3(0.07, 0.014, 0.145),
			Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)), Color.from_hsv(rng.randf(), 0.15, rng.randf_range(0.08, 0.7), Materials.K_PLASTIC))
	p.tube(Vector3(1.45, top, -0.4), Vector3(1.45, top + 0.55, -0.32), 0.015, 0.015, 5, DARK)
	p.tube(Vector3(1.45, top + 0.55, -0.32), Vector3(1.1, top + 0.5, 0.0), 0.012, 0.012, 5, DARK)
	p.box(Vector3(1.05, top + 0.47, 0.03), Vector3(0.24, 0.05, 0.14), Color(0.95, 0.95, 0.88, Materials.K_EMISSIVE), Vector2(2.4, 1.2))
	b.box_shape(xf * Vector3(0, top * 0.5, 0), Vector3(3.4, top, 1.1), xf.basis)


## Caixas de papelão empilhadas em pirâmide irregular.
static func boxes(b: CellBatcher, xf: Transform3D, count: int, rng: RandomNumberGenerator) -> void:
	var p := PropBuilder.P.new(b.mb("prop", xf.origin), xf)
	var per := [ceili(count * 0.5), ceili(count * 0.32), count]
	var y := 0.0
	var left := count
	var widest := 0.0
	for row in 3:
		var n := mini(left, int(per[row]))
		if n <= 0:
			break
		var cols := maxi(1, ceili(n / 2.0))
		for k in n:
			var s := Vector3(rng.randf_range(0.46, 0.56), 0.42, rng.randf_range(0.4, 0.5))
			var at := Vector3((k % cols - (cols - 1) * 0.5) * 0.58, y + 0.21, (-0.26 if k < cols else 0.26) if n > 1 else 0.0)
			p.box_r(at, s, Basis(Vector3.UP, rng.randf_range(-0.09, 0.09)), CARD.darkened(rng.randf_range(0.0, 0.22)))
			p.box_r(at + Vector3(0, 0.212, 0), Vector3(s.x * 0.98, 0.004, 0.06), Basis(Vector3.UP, 0.0), CARD.lightened(0.3))
		widest = maxf(widest, cols * 0.58)
		left -= n
		y += 0.425
	b.box_shape(xf * Vector3(0, y * 0.5, 0), Vector3(widest, y, 1.05), xf.basis)


# ------------------------------------------------------------------ sucata

## Monte de sucata: um domo irregular de chapas, tubos e pedaços de lataria.
static func scrap(b: CellBatcher, pos: Vector3, size: Vector2, height: float, rng: RandomNumberGenerator) -> void:
	var m := b.mb("prop", pos)
	var p := PropBuilder.P.new(m, Transform3D(Basis.IDENTITY, pos))
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	# miolo escuro: garante que nada fica vazado
	var rings := 4
	var seg := 14
	for r in rings:
		var f0 := 1.0 - float(r) / rings
		var f1 := 1.0 - float(r + 1) / rings
		var y0 := height * 0.86 * (1.0 - f0 * f0)
		var y1 := height * 0.86 * (1.0 - f1 * f1)
		for i in seg:
			var a0 := TAU * i / seg
			var a1 := TAU * (i + 1) / seg
			var q := [Vector3(cos(a0) * hx * 0.88 * f0, y0, sin(a0) * hz * 0.88 * f0), Vector3(cos(a1) * hx * 0.88 * f0, y0, sin(a1) * hz * 0.88 * f0),
				Vector3(cos(a1) * hx * 0.88 * f1, y1, sin(a1) * hz * 0.88 * f1), Vector3(cos(a0) * hx * 0.88 * f1, y1, sin(a0) * hz * 0.88 * f1)]
			var n := Vector3(cos((a0 + a1) * 0.5), 0.9, sin((a0 + a1) * 0.5)).normalized()
			var c := paint(RUST.darkened(0.3 + 0.12 * float((i + r) % 3)), Materials.K_MATTE)
			m.add_quad(pos + q[0], pos + q[1], pos + q[2], pos + q[3], n, c, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	for k in int(size.x * size.y * 1.5):
		var a := rng.randf() * TAU
		var f := sqrt(rng.randf())
		var at := Vector3(cos(a) * hx * f, 0.0, sin(a) * hz * f)
		at.y = maxf(0.08, height * 0.88 * (1.0 - f * f) + rng.randf_range(-0.05, 0.2))
		_junk(p, at, 1.0 if f < 0.8 else 0.7, rng)
	# colisão em degraus (o monte serve de abrigo por todos os lados)
	b.box_shape(pos + Vector3(0, height * 0.2, 0), Vector3(size.x * 0.84, height * 0.4, size.y * 0.62))
	b.box_shape(pos + Vector3(0, height * 0.2, 0), Vector3(size.x * 0.62, height * 0.4, size.y * 0.84))
	b.box_shape(pos + Vector3(0, height * 0.42, 0), Vector3(size.x * 0.5, height * 0.84, size.y * 0.5))


static func _junk(p: PropBuilder.P, at: Vector3, scale_by: float, rng: RandomNumberGenerator) -> void:
	var c := Util.color(String(SCRAP_COLORS[rng.randi() % SCRAP_COLORS.size()]))
	c.a = Materials.K_METAL if rng.randf() < 0.3 else Materials.K_MATTE
	var bs := Basis.from_euler(Vector3(rng.randf_range(-0.7, 0.7), rng.randf() * TAU, rng.randf_range(-0.7, 0.7)))
	var roll := rng.randf()
	if roll < 0.55:
		p.box_r(at, Vector3(rng.randf_range(0.4, 1.2), rng.randf_range(0.03, 0.09), rng.randf_range(0.3, 0.8)) * scale_by, bs, c)
	elif roll < 0.8:
		var d := bs * Vector3(0, 0, rng.randf_range(0.5, 1.3) * scale_by)
		p.tube(at - d * 0.5, at + d * 0.5, 0.045, 0.045, 5, c)
	else:
		p.box_r(at, Vector3(rng.randf_range(0.25, 0.6), rng.randf_range(0.2, 0.42), rng.randf_range(0.25, 0.6)) * scale_by, bs, c)
