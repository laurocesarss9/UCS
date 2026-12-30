class_name SquareProps
extends RefCounted
## Peças de praça, feira e quadra de esporte: coreto, barracas, mesas de jogo, aparelhos de ginástica, traves, rampas,
## cercas e o carro alegórico. −Z = frente. Cada uma desenha a malha e registra a colisão (PieceBuilder escolhe qual).

const STONE := Color(0.7, 0.68, 0.62, Materials.K_MATTE)
const IRON := Color(0.1, 0.16, 0.14, Materials.K_PLASTIC)
const STEEL := Color(0.62, 0.64, 0.66, Materials.K_METAL)
const DARK := Color(0.1, 0.1, 0.11, Materials.K_MATTE)
const WOOD := Color(0.46, 0.32, 0.2, Materials.K_MATTE)
const WHITE := Color(0.93, 0.92, 0.88, Materials.K_MATTE)
const CANVAS := [["#C8362B", "#F2EDE0"], ["#2C6FA8", "#F2EDE0"], ["#2E8B57", "#F4E9C8"], ["#E3A42B", "#F5F0E2"], ["#7A3E8E", "#F0E6EE"]]
const GOODS := {
	"fruta": ["#E8622A", "#F0C22E", "#C7291E", "#7DA83A", "#E9A23B"], "verdura": ["#4F8B32", "#7DB04A", "#B5C95A", "#C7291E", "#8A5A9A"],
	"peixe": ["#B9C3C9", "#8E9CA6", "#D59A8B", "#A9B4BB"], "flor": ["#E45C8C", "#F2D544", "#F4F1EA", "#C23A5A", "#9A62C0"],
	"roupa": ["#D8462F", "#2F6DB5", "#F0C74A", "#3F8F5F", "#F1EEE6"], "pastel": ["#D9A24A", "#C98A34", "#E4B867"],
}
const KEY_TAGS := ["#2F6DB5", "#F0C74A", "#C7291E", "#3F8F5F"]            # uma cor de etiqueta por fileira do quadro de chaves


static func _p(b: CellBatcher, xf: Transform3D, group: String = "prop") -> PropBuilder.P:
	return PropBuilder.P.new(b.mb(group, xf.origin), xf)


static func _c(hex: String, kind: float = Materials.K_MATTE) -> Color:
	var c := Util.color(hex)
	return Color(c.r, c.g, c.b, kind)


# ------------------------------------------------------------------ cercas

## Um lance de cerca ao longo de X, com a peça no meio dele: "rail" (guarda-corpo do cais), "mesh" (alambrado), "grille"
## (grade de ferro) ou "low" (mureta de assento).
static func fence(b: CellBatcher, xf: Transform3D, kind: String, length: float, height: float) -> void:
	var p := _p(b, xf)
	var hl := length * 0.5
	var posts := maxi(1, roundi(length / {"rail": 2.0, "mesh": 2.6, "grille": 2.4, "low": 99.0}[kind]))
	match kind:
		"low":
			p.box(Vector3(0, height * 0.5, 0), Vector3(length, height, 0.38), STONE)
			p.box(Vector3(0, height + 0.03, 0), Vector3(length, 0.07, 0.46), STONE.lightened(0.12))
			b.box_shape(xf * Vector3(0, height * 0.5, 0), Vector3(length, height, 0.42), xf.basis)
			return
		"rail":
			for i in posts + 1:
				p.box(Vector3(lerpf(-hl, hl, float(i) / posts), height * 0.5, 0), Vector3(0.07, height, 0.07), STEEL)
			for y: float in [0.28, 0.56, 0.84]:
				p.tube(Vector3(-hl, height * y, 0), Vector3(hl, height * y, 0), 0.018, 0.018, 4, STEEL)
			p.tube(Vector3(-hl, height, 0), Vector3(hl, height, 0), 0.04, 0.04, 6, STEEL)
		"mesh":
			for i in posts + 1:
				p.cyl(Vector3(lerpf(-hl, hl, float(i) / posts), 0, 0), 0.04, 0.04, height, 6, STEEL)
			for y: float in [0.05, 1.0]:
				p.tube(Vector3(-hl, height * y, 0), Vector3(hl, height * y, 0), 0.025, 0.025, 4, STEEL)
			var w := PropBuilder.P.new(b.mb("wires", xf.origin), xf)
			var step := 0.42
			var n := ceili((length + height) / step)
			for i in n:                                    # arames cruzados
				var x := -hl - height + i * step
				for s: float in [1.0, -1.0]:
					var a := Vector3(x, 0.05 * height, 0) if s > 0.0 else Vector3(x, height, 0)
					var z := a + Vector3(height * 0.95, height * 0.95 * s, 0)
					var from := clampf((-hl - a.x) / (z.x - a.x), 0.0, 1.0)
					var to := clampf((hl - a.x) / (z.x - a.x), 0.0, 1.0)
					if to > from:
						w.tube(a.lerp(z, from), a.lerp(z, to), 0.008, 0.008, 3, STEEL)
		"grille":
			p.box(Vector3(0, 0.2, 0), Vector3(length, 0.4, 0.24), STONE)
			for i in posts + 1:
				p.box(Vector3(lerpf(-hl, hl, float(i) / posts), height * 0.5 + 0.05, 0), Vector3(0.08, height + 0.1, 0.08), IRON)
			for y: float in [0.55, height - 0.18]:
				p.box(Vector3(0, y, 0), Vector3(length, 0.045, 0.03), IRON)
			var bars := maxi(1, roundi(length / 0.2))
			for i in bars:
				p.box(Vector3(lerpf(-hl, hl, (i + 0.5) / bars), (height + 0.4) * 0.5, 0), Vector3(0.022, height - 0.4, 0.022), IRON)
	b.box_shape(xf * Vector3(0, height * 0.5, 0), Vector3(length, height, 0.12), xf.basis)


# ------------------------------------------------------------------ praça

## Coreto de oito lados: base de pedra com degraus na frente, colunas de ferro, guarda-corpo e telhado em ponta.
static func bandstand(b: CellBatcher, xf: Transform3D, col: Color) -> void:
	var p := _p(b, xf)
	var r := 3.7
	var h := 0.96
	var c := Color(col.r, col.g, col.b, Materials.K_PAINT)
	p.cyl(Vector3.ZERO, r + 0.12, r + 0.12, h - 0.1, 8, STONE)
	p.cyl(Vector3(0, h - 0.1, 0), r + 0.28, r + 0.28, 0.1, 8, STONE.lightened(0.15))
	b.cylinder_shape(xf.origin, r, h)
	for k in 5:                                            # degraus, com uma rampa invisível para o pé não travar
		var y := h * (1.0 - k / 5.0)
		p.box(Vector3(0, y * 0.5, -r - 0.1 - k * 0.3), Vector3(2.2, y, 0.34), STONE.lightened(0.06))
	var foot := -r - 0.1 - 5 * 0.3
	b.faces(xf.origin, _slope(xf, 1.1, foot, 0.0, -r + 0.2, h))
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		var a1 := TAU * (k + 1.5) / 8.0
		var q := Vector3(cos(a), 0, sin(a)) * (r - 0.3)
		var q1 := Vector3(cos(a1), 0, sin(a1)) * (r - 0.3)
		p.cyl(q + Vector3(0, h, 0), 0.09, 0.07, 2.9, 8, c)
		p.cyl(q + Vector3(0, h, 0), 0.14, 0.12, 0.4, 8, c.darkened(0.2))
		p.tube(q + Vector3(0, h + 2.75, 0), q1 + Vector3(0, h + 2.75, 0), 0.06, 0.06, 5, c)
		var mid := (q + q1) * 0.5
		if mid.z > -r * 0.8:                               # a frente fica aberta para os degraus
			for y: float in [0.35, 0.95]:
				p.tube(q + Vector3(0, h + y, 0), q1 + Vector3(0, h + y, 0), 0.03, 0.03, 5, c)
			for i in 7:
				var s := q.lerp(q1, (i + 0.5) / 7.0)
				p.tube(s + Vector3(0, h + 0.35, 0), s + Vector3(0, h + 0.95, 0), 0.014, 0.014, 4, c)
			b.box_shape(xf * (mid + Vector3(0, h + 0.5, 0)), Vector3(0.1, 1.0, q.distance_to(q1)), xf.basis * Basis(Vector3.UP, -(a + a1) * 0.5))
	p.cyl(Vector3(0, h + 2.8, 0), r + 0.5, r + 0.42, 0.14, 8, WHITE)
	p.cyl(Vector3(0, h + 2.94, 0), r + 0.42, 0.5, 1.5, 8, Color(0.36, 0.5, 0.44, Materials.K_PLASTIC))
	p.cyl(Vector3(0, h + 4.44, 0), 0.42, 0.42, 0.5, 8, WHITE)
	p.cyl(Vector3(0, h + 4.94, 0), 0.6, 0.02, 0.7, 8, Color(0.36, 0.5, 0.44, Materials.K_PLASTIC))
	p.disc(Vector3(0, h + 2.79, 0), Vector3.DOWN, r + 0.4, 8, WHITE.darkened(0.12))
	p.cyl(Vector3(0, h + 2.55, 0), 0.16, 0.2, 0.2, 8, Color(1.0, 0.9, 0.7, Materials.K_EMISSIVE), Vector2(4.0, 0.0))


## Dois triângulos de uma rampa de `z0` (altura y0) a `z1` (y1), com `half` de meia largura.
static func _slope(xf: Transform3D, half: float, z0: float, y0: float, z1: float, y1: float) -> PackedVector3Array:
	var a := xf * Vector3(-half, y0, z0)
	var b := xf * Vector3(half, y0, z0)
	var c := xf * Vector3(half, y1, z1)
	var d := xf * Vector3(-half, y1, z1)
	return PackedVector3Array([a, b, c, a, c, d])


## Marco de pedra: degraus, pedestal com placa e a agulha.
static func obelisk(b: CellBatcher, xf: Transform3D, height: float) -> void:
	var p := _p(b, xf)
	p.box(Vector3(0, 0.12, 0), Vector3(2.6, 0.24, 2.6), STONE.darkened(0.12))
	p.box(Vector3(0, 0.36, 0), Vector3(2.0, 0.24, 2.0), STONE)
	p.box(Vector3(0, 0.98, 0), Vector3(1.15, 1.0, 1.15), STONE.lightened(0.08))
	p.box(Vector3(0, 1.52, 0), Vector3(1.35, 0.1, 1.35), STONE)
	p.box(Vector3(0, 1.02, -0.585), Vector3(0.7, 0.42, 0.03), Color(0.45, 0.33, 0.16, Materials.K_METAL))
	p.cyl(Vector3(0, 1.57, 0), 0.52, 0.34, height - 2.1, 4, STONE.lightened(0.1))
	p.cyl(Vector3(0, height - 0.53, 0), 0.34, 0.01, 0.53, 4, STONE.lightened(0.16))
	b.box_shape(xf * Vector3(0, 0.24, 0), Vector3(2.6, 0.48, 2.6), xf.basis)
	b.box_shape(xf * Vector3(0, height * 0.5, 0), Vector3(1.1, height, 1.1), xf.basis)


static func bush(b: CellBatcher, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	var f := PropBuilder.P.new(b.mb("foliage", xf.origin), xf, false)
	for k in 3:
		var leaf := Color(0.14, 0.32, 0.1).lerp(Color(0.32, 0.46, 0.16), rng.randf())
		leaf.a = 0.25
		var s := rng.randf_range(0.42, 0.62)
		f.blob(Vector3(rng.randf_range(-0.4, 0.4), s * 0.8, rng.randf_range(-0.35, 0.35)), Vector3(s * 1.15, s, s * 1.1), leaf, Vector2(rng.randf(), 0))


## Jardineira de concreto com folhagem.
static func planter(b: CellBatcher, xf: Transform3D, size: Vector2, rng: RandomNumberGenerator) -> void:
	var p := _p(b, xf)
	p.box(Vector3(0, 0.27, 0), Vector3(size.x, 0.54, size.y), STONE)
	p.box(Vector3(0, 0.55, 0), Vector3(size.x - 0.16, 0.03, size.y - 0.16), Color(0.2, 0.14, 0.09, Materials.K_MATTE))
	var f := PropBuilder.P.new(b.mb("foliage", xf.origin), xf, false)
	var n := maxi(2, roundi(size.x / 0.8))
	for k in n:
		var leaf := Color(0.16, 0.36, 0.12).lerp(Color(0.36, 0.48, 0.18), rng.randf())
		leaf.a = 0.3
		var s := rng.randf_range(0.3, 0.46)
		f.blob(Vector3(lerpf(-size.x, size.x, (k + 0.5) / n) * 0.44, 0.55 + s * 0.6, rng.randf_range(-0.1, 0.1)), Vector3(s * 1.1, s, s), leaf,
			Vector2(rng.randf(), 0))
	b.box_shape(xf * Vector3(0, 0.3, 0), Vector3(size.x, 0.6, size.y), xf.basis)


## Mesa de concreto com tabuleiro e quatro banquetas.
static func game_table(b: CellBatcher, xf: Transform3D) -> void:
	var p := _p(b, xf)
	p.cyl(Vector3.ZERO, 0.16, 0.13, 0.7, 8, STONE.darkened(0.1))
	p.box(Vector3(0, 0.74, 0), Vector3(0.86, 0.08, 0.86), STONE)
	for i in 6:
		for j in 6:
			if (i + j) % 2 == 0:
				p.box(Vector3(-0.25 + i * 0.1, 0.782, -0.25 + j * 0.1), Vector3(0.1, 0.004, 0.1), DARK)
	for k in 4:
		var a := TAU * k / 4.0
		p.cyl(Vector3(cos(a), 0, sin(a)) * 0.78, 0.17, 0.19, 0.44, 10, STONE.darkened(0.05))
		b.cylinder_shape(xf * (Vector3(cos(a), 0, sin(a)) * 0.78), 0.18, 0.44)
	b.cylinder_shape(xf.origin, 0.42, 0.78)


## Roda de samba montada: mesa comprida, cadeiras de plástico, surdo, pandeiros, cavaquinho e violão no apoio.
static func samba_table(b: CellBatcher, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	var p := _p(b, xf)
	var red := Color(0.8, 0.13, 0.1, Materials.K_PLASTIC)
	for k in 4:
		var x := -1.35 + k * 0.9
		p.box(Vector3(x, 0.72, 0), Vector3(0.86, 0.04, 0.8), red)
		for sx: float in [-0.36, 0.36]:
			for sz: float in [-0.33, 0.33]:
				p.box(Vector3(x + sx, 0.36, sz), Vector3(0.04, 0.72, 0.04), red.darkened(0.2))
		for s: float in [-1.0, 1.0]:
			plastic_chair(p, Vector3(x + rng.randf_range(-0.06, 0.06), 0, s * 0.95), 0.0 if s > 0.0 else PI, red if k % 3 else Color(0.94, 0.75, 0.1, Materials.K_PLASTIC))
	p.cyl(Vector3(2.35, 0, -0.5), 0.27, 0.27, 0.58, 14, Color(0.75, 0.76, 0.78, Materials.K_METAL))         # surdo
	p.disc(Vector3(2.35, 0.585, -0.5), Vector3.UP, 0.26, 14, WHITE)
	for q: Vector3 in [Vector3(-0.9, 0.75, 0.12), Vector3(0.5, 0.75, -0.14)]:                                   # pandeiros
		p.cyl(q, 0.13, 0.13, 0.05, 12, Color(0.55, 0.32, 0.14, Materials.K_PLASTIC))
		p.disc(q + Vector3(0, 0.052, 0), Vector3.UP, 0.12, 12, WHITE)
	p.box_r(Vector3(-2.3, 0.5, 0.4), Vector3(0.36, 0.5, 0.1), Basis(Vector3.RIGHT, 0.22), Color(0.72, 0.42, 0.16, Materials.K_PAINT))   # violão
	p.box_r(Vector3(-2.3, 0.98, 0.5), Vector3(0.06, 0.6, 0.04), Basis(Vector3.RIGHT, 0.22), WOOD.darkened(0.4))
	for k in 5:
		p.cyl(Vector3(rng.randf_range(-1.6, 1.6), 0.74, rng.randf_range(-0.3, 0.3)), 0.032, 0.026, 0.12, 8, Color(0.85, 0.62, 0.2, Materials.K_GLASS))
	b.box_shape(xf * Vector3(0, 0.38, 0), Vector3(3.6, 0.76, 0.8), xf.basis)
	b.cylinder_shape(xf * Vector3(2.35, 0, -0.5), 0.28, 0.6)


static func plastic_chair(p: PropBuilder.P, at: Vector3, yaw: float, col: Color) -> void:
	var bs := Basis(Vector3.UP, yaw)
	p.box_r(at + Vector3(0, 0.42, 0), Vector3(0.42, 0.04, 0.42), bs, col)
	p.box_r(at + bs * Vector3(0, 0.66, 0.2), Vector3(0.42, 0.4, 0.035), bs * Basis(Vector3.RIGHT, 0.12), col)
	for sx: float in [-0.19, 0.19]:
		for sz: float in [-0.19, 0.19]:
			p.box_r(at + bs * Vector3(sx, 0.21, sz), Vector3(0.04, 0.42, 0.04), bs, col.darkened(0.12))


## Quadro de informações (terminal, praça).
static func board(b: CellBatcher, xf: Transform3D, title: String, text: String) -> void:
	var p := _p(b, xf)
	for sx: float in [-0.75, 0.75]:
		p.box(Vector3(sx, 1.2, 0), Vector3(0.08, 2.4, 0.08), DARK)
	p.box(Vector3(0, 1.55, 0), Vector3(1.6, 1.5, 0.07), Color(0.12, 0.24, 0.36, Materials.K_PLASTIC))
	p.box(Vector3(0, 1.42, -0.04), Vector3(1.46, 1.08, 0.01), WHITE)
	var yaw := xf.basis.get_euler().y
	b.add_sign({"text": title, "pos": xf * Vector3(0, 2.14, -0.045), "yaw": yaw, "width": 1.4, "height": 0.2, "color": Color.WHITE,
		"bg": Color(0, 0, 0, 0), "kind": "street"})
	b.add_sign({"text": text, "pos": xf * Vector3(0, 1.42, -0.052), "yaw": yaw, "width": 1.36, "height": 0.9, "color": Color(0.1, 0.12, 0.16),
		"bg": Color(0, 0, 0, 0), "kind": "street"})
	b.box_shape(xf * Vector3(0, 1.2, 0), Vector3(1.6, 2.4, 0.14), xf.basis)


# ------------------------------------------------------------------ feira

## Barraca de feira: armação, lona listrada, balcão inclinado com a mercadoria e caixotes embaixo.
static func stall(b: CellBatcher, xf: Transform3D, goods: String, rng: RandomNumberGenerator) -> void:
	var p := _p(b, xf)
	var pair: Array = CANVAS[rng.randi() % CANVAS.size()]
	var w := 3.0
	for sx: float in [-1.42, 1.42]:
		p.tube(Vector3(sx, 0, 0.85), Vector3(sx, 2.35, 0.85), 0.025, 0.025, 5, STEEL)
		p.tube(Vector3(sx, 0, -0.75), Vector3(sx, 2.05, -0.75), 0.025, 0.025, 5, STEEL)
	for k in 10:                                               # lona em dez gomos
		var x0 := -w * 0.5 - 0.1 + k * 0.32
		var c := _c(pair[k % 2])
		p.quad2(Vector3(x0, 2.42, 1.0), Vector3(x0 + 0.32, 2.42, 1.0), Vector3(x0 + 0.32, 2.02, -1.15), Vector3(x0, 2.02, -1.15), c)
		p.quad2(Vector3(x0, 2.02, -1.15), Vector3(x0 + 0.32, 2.02, -1.15), Vector3(x0 + 0.32, 1.8, -1.17), Vector3(x0, 1.8, -1.17), c.darkened(0.08))
	var hues: Array = GOODS.get(goods, GOODS.fruta)
	p.box(Vector3(0, 0.38, -0.2), Vector3(2.8, 0.76, 0.9), _c(pair[1]).darkened(0.12))
	if goods == "roupa":
		for k in 9:
			var x := -1.25 + k * 0.31
			var c := _c(hues[rng.randi() % hues.size()])
			p.box(Vector3(x, 1.5, 0.7), Vector3(0.26, 0.66, 0.05), c)
			p.box(Vector3(x, 0.8, -0.2 + 0.2 * (k % 2)), Vector3(0.28, 0.06 + 0.04 * (k % 3), 0.3), _c(hues[rng.randi() % hues.size()]))
	elif goods == "flor":
		for k in 12:
			var q := Vector3(-1.2 + (k % 6) * 0.48, 0.76, -0.45 + floorf(k / 6.0) * 0.45)
			p.cyl(q, 0.1, 0.13, 0.2, 7, Color(0.3, 0.33, 0.35, Materials.K_PLASTIC))
			p.m.add_mesh_arrays(PropBuilder.small_sphere_arrays(), xf * Transform3D(Basis.from_scale(Vector3(0.2, 0.18, 0.2)), q + Vector3(0, 0.36, 0)),
				_c(hues[rng.randi() % hues.size()]))
	else:
		for i in 5:
			var c := _c(hues[i % hues.size()])
			var x := -1.1 + i * 0.55
			p.box_r(Vector3(x, 0.84, -0.2), Vector3(0.5, 0.12, 0.84), Basis(Vector3.RIGHT, 0.16), STEEL if goods == "pastel" else WOOD.lightened(0.15))
			for k in 9:
				var s := rng.randf_range(0.07, 0.095)
				var at := Vector3(x - 0.15 + (k % 3) * 0.15, 0.93 + floorf(k / 3.0) * 0.045, -0.46 + floorf(k / 3.0) * 0.24)
				var size: Vector3 = {"peixe": Vector3(s * 1.6, s * 0.5, s), "pastel": Vector3(s, s * 0.32, s * 1.5)}.get(goods, Vector3(s, s, s))
				at.y -= 0.045 if goods == "pastel" else 0.0      # chatos: encostam na bandeja
				p.m.add_mesh_arrays(PropBuilder.small_sphere_arrays(), xf * Transform3D(Basis.from_scale(size), at), c.lightened(rng.randf_range(-0.05, 0.12)))
	if goods == "pastel":
		p.box(Vector3(0, 1.91, -1.185), Vector3(2.0, 0.21, 0.02), WHITE)
		b.add_sign({"text": "PASTEL · CALDO DE CANA", "pos": xf * Vector3(0, 1.91, -1.2), "yaw": xf.basis.get_euler().y, "width": 1.86, "height": 0.15,
			"color": Color(0.72, 0.14, 0.1), "bg": Color(0, 0, 0, 0), "kind": "shop"})
	for k in 3:
		p.box(Vector3(-1.0 + k * 0.62, 0.14, 0.62), Vector3(0.55, 0.28, 0.36), WOOD.darkened(0.1 * k))
	b.box_shape(xf * Vector3(0, 0.45, -0.1), Vector3(2.9, 0.9, 1.3), xf.basis)


## Trailer de lanche com a janela aberta para −Z.
static func food_truck(b: CellBatcher, xf: Transform3D, col: Color, name: String) -> void:
	var p := _p(b, xf)
	var c := Color(col.r, col.g, col.b, Materials.K_PAINT)
	p.box(Vector3(0, 1.5, 0), Vector3(5.0, 2.1, 2.1), c)
	p.box(Vector3(0, 0.95, 0), Vector3(5.04, 0.5, 2.14), WHITE)
	p.box(Vector3(0, 2.58, 0), Vector3(5.1, 0.1, 2.2), WHITE)
	p.box(Vector3(-0.3, 1.78, -1.05), Vector3(3.2, 0.95, 0.06), DARK)
	p.box(Vector3(-0.3, 1.9, -1.04), Vector3(3.0, 0.5, 0.05), Color(1.0, 0.88, 0.62, Materials.K_EMISSIVE), Vector2(1.6, 0.25))
	p.box(Vector3(-0.3, 1.28, -1.22), Vector3(3.3, 0.05, 0.36), STEEL)
	p.box_r(Vector3(-0.3, 2.42, -1.55), Vector3(3.3, 0.05, 1.0), Basis(Vector3.RIGHT, 0.18), c.darkened(0.15))
	p.box(Vector3(2.0, 1.55, -1.05), Vector3(0.7, 1.7, 0.05), c.darkened(0.12))
	p.tube(Vector3(-2.5, 0.5, 0), Vector3(-3.3, 0.45, 0), 0.05, 0.05, 6, DARK)
	for x: float in [-0.55, 0.55]:
		for s: float in [-1.0, 1.0]:
			PropBuilder._wheel(p, Vector3(x, 0.33, s * 1.05), Vector3(0, 0, s))
	if name != "":
		b.add_sign({"text": name, "pos": xf * Vector3(-0.3, 2.28, -1.075), "yaw": xf.basis.get_euler().y, "width": 3.0, "height": 0.26,
			"color": Color(1, 0.96, 0.85), "bg": Color(0, 0, 0, 0), "kind": "shop"})
	b.box_shape(xf * Vector3(0, 1.3, 0), Vector3(5.0, 2.6, 2.1), xf.basis)


# ------------------------------------------------------------------ esporte

## Marcação pintada no chão: "court" (quadra), "bay" (vagas de carro ao longo de X) ou "h" (heliponto).
static func lines(b: CellBatcher, xf: Transform3D, size: Vector2, kind: String, col: Color) -> void:
	var g := b.mb("ground", xf.origin)
	var paint := Vector2(0, MeshBuilder.G_PAINT)
	var white := Color(0.9, 0.9, 0.86)
	var put := func(x0: float, z0: float, x1: float, z1: float, y: float, c: Color) -> void:
		var q := [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)].map(func(v: Vector3) -> Vector3: return xf * v)
		g.add_quad(q[0], q[1], q[2], q[3], Vector3.UP, c, Vector2(q[0].x, q[0].z), Vector2(q[1].x, q[1].z), Vector2(q[2].x, q[2].z),
			Vector2(q[3].x, q[3].z), paint)
	var h := size * 0.5
	var t := 0.05
	match kind:
		"court":
			put.call(-h.x, -h.y, h.x, h.y, 0.012, col)
			var e := h - Vector2(0.5, 0.5)
			for s: float in [-1.0, 1.0]:
				put.call(-e.x, s * e.y - t, e.x, s * e.y + t, 0.024, white)
				put.call(s * e.x - t, -e.y, s * e.x + t, e.y, 0.024, white)
				put.call(s * (e.x - 3.0) - t, -3.2, s * (e.x - 3.0) + t, 3.2, 0.024, white)
				for q: float in [-1.0, 1.0]:
					put.call(minf(s * e.x, s * (e.x - 3.0)), q * 3.2 - t, maxf(s * e.x, s * (e.x - 3.0)), q * 3.2 + t, 0.024, white)
			put.call(-t, -e.y, t, e.y, 0.024, white)
			for k in 20:
				var a := Vector2.from_angle(TAU * k / 20.0) * 2.4
				put.call(a.x - 0.09, a.y - 0.09, a.x + 0.09, a.y + 0.09, 0.024, white)
		"bay":
			var n := maxi(1, roundi(size.x / 2.6))
			for i in n + 1:
				var x := lerpf(-h.x, h.x, float(i) / n)
				put.call(x - t, -h.y, x + t, h.y, 0.014, white)
			put.call(-h.x, h.y - t, h.x, h.y + t, 0.014, white)
		"exit":                                        # a vaga por onde um veículo sai: a moldura e, na frente, a seta
			for s: float in [-1.0, 1.0]:
				put.call(s * h.x - t, -h.y, s * h.x + t, h.y, 0.014, col)
				put.call(-h.x, s * h.y - t, h.x, s * h.y + t, 0.014, col)
			put.call(-0.16, -h.y - 1.9, 0.16, -h.y - 0.6, 0.014, col)
			var tip := [Vector3(-0.5, 0.014, -h.y - 1.9), Vector3(0, 0.014, -h.y - 2.8), Vector3(0.5, 0.014, -h.y - 1.9)].map(
				func(v: Vector3) -> Vector3: return xf * v)
			g.add_tri(tip[0], tip[1], tip[2], Vector3.UP, col, Vector2(tip[0].x, tip[0].z), Vector2(tip[1].x, tip[1].z), Vector2(tip[2].x, tip[2].z), paint)


static func goal(b: CellBatcher, xf: Transform3D) -> void:
	var p := _p(b, xf)
	for sx: float in [-1.55, 1.55]:
		p.cyl(Vector3(sx, 0, 0), 0.045, 0.045, 2.05, 8, WHITE)
		p.tube(Vector3(sx, 2.05, 0), Vector3(sx, 0.02, 0.95), 0.02, 0.02, 4, WHITE)
	p.tube(Vector3(-1.55, 2.05, 0), Vector3(1.55, 2.05, 0), 0.045, 0.045, 8, WHITE)
	var w := PropBuilder.P.new(b.mb("wires", xf.origin), xf)
	for i in 16:
		var x := lerpf(-1.55, 1.55, i / 15.0)
		w.tube(Vector3(x, 2.05, 0), Vector3(x, 0.02, 0.95), 0.006, 0.006, 3, WHITE)
	for i in 11:
		var f := i / 10.0
		w.tube(Vector3(-1.55, 2.05 * (1.0 - f), 0.95 * f), Vector3(1.55, 2.05 * (1.0 - f), 0.95 * f), 0.006, 0.006, 3, WHITE)
	for sx: float in [-1.55, 1.55]:
		b.cylinder_shape(xf * Vector3(sx, 0, 0), 0.06, 2.05)
	b.faces(xf.origin, _slope(xf, 1.55, 0.95, 0.0, 0.0, 2.05))


## Rampa curva de skate: sobe para +Z, com um patamar em cima.
static func quarter_pipe(b: CellBatcher, xf: Transform3D, size: Vector2, height: float, col: Color) -> void:
	var p := _p(b, xf)
	var c := Color(col.r, col.g, col.b, Materials.K_MATTE)
	var hw := size.x * 0.5
	var run := size.y - 0.9
	var prev := Vector2(-size.y * 0.5, 0.015)
	for k in 8:
		var a := (k + 1) / 8.0 * 1.25
		var q := Vector2(-size.y * 0.5 + run * sin(a) / sin(1.25), height * (1.0 - cos(a)) / (1.0 - cos(1.25)))
		p.m.add_quad(xf * Vector3(-hw, prev.y, prev.x), xf * Vector3(hw, prev.y, prev.x), xf * Vector3(hw, q.y, q.x), xf * Vector3(-hw, q.y, q.x),
			xf.basis * Vector3(0, q.x - prev.x, prev.y - q.y).normalized(), c.lightened(0.05 * (k % 2)), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		b.quad_faces(xf * Vector3(-hw, prev.y, prev.x), xf * Vector3(hw, prev.y, prev.x), xf * Vector3(hw, q.y, q.x), xf * Vector3(-hw, q.y, q.x))
		for s: float in [-1.0, 1.0]:
			p.m.add_quad(xf * Vector3(s * hw, 0, prev.x), xf * Vector3(s * hw, 0, q.x), xf * Vector3(s * hw, q.y, q.x), xf * Vector3(s * hw, prev.y, prev.x),
				xf.basis * Vector3(s, 0, 0), c.darkened(0.25), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		prev = q
	p.box(Vector3(0, height * 0.5, size.y * 0.5 - 0.45), Vector3(size.x, height, 0.9), c.darkened(0.12))
	p.tube(Vector3(-hw, height, size.y * 0.5 - 0.9), Vector3(hw, height, size.y * 0.5 - 0.9), 0.04, 0.04, 6, STEEL)
	b.box_shape(xf * Vector3(0, height * 0.5, size.y * 0.5 - 0.45), Vector3(size.x, height, 0.9), xf.basis)


## Caixote de manobras com rampa nas duas pontas (ao longo de Z) e corrimão.
static func funbox(b: CellBatcher, xf: Transform3D, size: Vector2, height: float, col: Color) -> void:
	var p := _p(b, xf)
	var c := Color(col.r, col.g, col.b, Materials.K_MATTE)
	var hw := size.x * 0.5
	var hl := size.y * 0.5
	var top := size.y * 0.18
	p.box(Vector3(0, height * 0.5, 0), Vector3(size.x, height, top * 2.0), c)
	b.box_shape(xf * Vector3(0, height * 0.5, 0), Vector3(size.x, height, top * 2.0), xf.basis)
	for s: float in [-1.0, 1.0]:
		p.m.add_quad(xf * Vector3(-hw, 0.01, s * hl), xf * Vector3(hw, 0.01, s * hl), xf * Vector3(hw, height, s * top), xf * Vector3(-hw, height, s * top),
			xf.basis * Vector3(0, hl - top, s * height).normalized(), c.lightened(0.08), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		b.quad_faces(xf * Vector3(-hw, 0.0, s * hl), xf * Vector3(hw, 0.0, s * hl), xf * Vector3(hw, height, s * top), xf * Vector3(-hw, height, s * top))
		for sx: float in [-1.0, 1.0]:
			p.m.add_tri(xf * Vector3(sx * hw, 0, s * hl), xf * Vector3(sx * hw, height, s * top), xf * Vector3(sx * hw, 0, s * top), xf.basis * Vector3(sx, 0, 0),
				c.darkened(0.2), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	p.tube(Vector3(hw - 0.2, height + 0.35, -hl * 0.8), Vector3(hw - 0.2, height + 0.35, hl * 0.8), 0.03, 0.03, 6, STEEL)
	for z: float in [-top, top]:
		p.tube(Vector3(hw - 0.2, height, z), Vector3(hw - 0.2, height + 0.35, z), 0.025, 0.025, 5, STEEL)


## Aparelhos de ginástica ao ar livre, um por `kind`: barras, simulador de caminhada, remada e puxada.
static func gym(b: CellBatcher, xf: Transform3D, kind: int) -> void:
	var p := _p(b, xf)
	var blue := Color(0.1, 0.38, 0.62, Materials.K_PAINT)
	var yellow := Color(0.93, 0.72, 0.1, Materials.K_PAINT)
	match kind % 4:
		0:
			for sx: float in [-0.75, 0.75]:
				p.cyl(Vector3(sx, 0, 0), 0.05, 0.05, 2.3, 8, blue)
			p.tube(Vector3(-0.75, 2.25, 0), Vector3(0.75, 2.25, 0), 0.03, 0.03, 6, yellow)
			p.tube(Vector3(-0.75, 1.3, 0), Vector3(0.75, 1.3, 0), 0.03, 0.03, 6, yellow)
			b.cylinder_shape(xf * Vector3(-0.75, 0, 0), 0.07, 2.3)
			b.cylinder_shape(xf * Vector3(0.75, 0, 0), 0.07, 2.3)
		1:
			p.box(Vector3(0, 0.05, 0), Vector3(0.9, 0.1, 0.5), blue)
			p.cyl(Vector3(0, 0.1, 0), 0.05, 0.05, 1.25, 8, blue)
			p.tube(Vector3(-0.45, 1.3, 0), Vector3(0.45, 1.3, 0), 0.03, 0.03, 6, yellow)
			for s: float in [-1.0, 1.0]:
				p.tube(Vector3(s * 0.25, 1.1, 0), Vector3(s * 0.25, 0.22, s * 0.3), 0.03, 0.03, 6, yellow)
				p.box(Vector3(s * 0.25, 0.2, s * 0.32), Vector3(0.16, 0.05, 0.36), yellow)
			b.box_shape(xf * Vector3(0, 0.65, 0), Vector3(0.9, 1.3, 0.5), xf.basis)
		2:
			p.box(Vector3(0, 0.06, 0), Vector3(0.3, 0.12, 1.3), blue)
			p.box(Vector3(0, 0.45, 0.3), Vector3(0.36, 0.08, 0.36), yellow)
			p.cyl(Vector3(0, 0.1, 0.3), 0.05, 0.05, 0.34, 8, blue)
			p.tube(Vector3(0, 0.1, -0.5), Vector3(0, 0.95, -0.35), 0.04, 0.04, 6, blue)
			p.tube(Vector3(-0.3, 0.95, -0.35), Vector3(0.3, 0.95, -0.35), 0.028, 0.028, 6, yellow)
			b.box_shape(xf * Vector3(0, 0.45, 0), Vector3(0.5, 0.9, 1.3), xf.basis)
		_:
			p.cyl(Vector3.ZERO, 0.06, 0.06, 1.95, 8, blue)
			p.box(Vector3(0, 0.48, 0.42), Vector3(0.38, 0.06, 0.38), yellow)
			p.tube(Vector3(0, 0.3, 0), Vector3(0, 0.45, 0.42), 0.04, 0.04, 6, blue)
			p.tube(Vector3(-0.5, 1.75, 0.42), Vector3(0.5, 1.75, 0.42), 0.028, 0.028, 6, yellow)
			p.tube(Vector3(0, 1.9, 0), Vector3(0, 1.75, 0.42), 0.035, 0.035, 6, yellow)
			b.box_shape(xf * Vector3(0, 0.9, 0.2), Vector3(0.5, 1.8, 0.8), xf.basis)


# ------------------------------------------------------------------ barracão e canteiro

## Carro alegórico quase pronto: chassi com saia, degraus dourados e um sabiá gigante de asas abertas.
static func parade_float(b: CellBatcher, xf: Transform3D, col: Color, rng: RandomNumberGenerator, bare: bool = false) -> void:
	var p := _p(b, xf)
	var gold := Color(0.92, 0.7, 0.2, Materials.K_METAL)
	var c := Color(col.r, col.g, col.b, Materials.K_PAINT)
	var pink := Color(0.86, 0.2, 0.46, Materials.K_PAINT)
	p.box(Vector3(0, 0.75, 0), Vector3(6.0, 0.9, 12.6), c)
	p.box(Vector3(0, 0.26, 0), Vector3(5.7, 0.12, 12.2), DARK)
	for k in 14:
		for s: float in [-1.0, 1.0]:
			p.disc(Vector3(s * 3.012, 0.78, -5.6 + k * 0.86), Vector3(s, 0, 0), 0.34, 10, gold if k % 2 else pink)
	p.box(Vector3(0, 1.22, 0), Vector3(6.1, 0.08, 12.7), gold)
	for k in 4:
		p.box(Vector3(0, 1.45 + k * 0.42, 2.6 + k * 0.75), Vector3(5.2 - k * 0.7, 0.42, 5.6 - k * 1.2), c.lightened(0.08 * k) if k % 2 else pink)
	b.box_shape(xf * Vector3(0, 0.65, 0), Vector3(6.0, 1.3, 12.6), xf.basis)
	b.box_shape(xf * Vector3(0, 2.6, 1.0), Vector3(4.4, 3.0, 8.0), xf.basis)
	if bare:                                                  # ainda na armação de ferro
		for k in 7:
			var z := -4.6 + k * 1.3
			var r := 2.3 * sin(PI * (k + 0.8) / 7.6)
			for i in 6:
				var a0 := PI * i / 6.0
				var a1 := PI * (i + 1) / 6.0
				p.tube(Vector3(cos(a0) * r, 1.3 + sin(a0) * r * 1.5, z), Vector3(cos(a1) * r, 1.3 + sin(a1) * r * 1.5, z), 0.035, 0.035, 4, STEEL)
		for i in 5:
			var a := PI * (i + 1) / 6.0
			p.tube(Vector3(cos(a) * 1.5, 1.3 + sin(a) * 2.2, -4.2), Vector3(cos(a) * 1.5, 1.3 + sin(a) * 2.2, 2.8), 0.03, 0.03, 4, STEEL)
		return
	# o pássaro: corpo, peito laranja, cabeça, bico, cauda e asas em leque
	var brown := Color(0.46, 0.31, 0.18, Materials.K_MATTE)
	var orange := Color(0.9, 0.42, 0.12, Materials.K_MATTE)
	p.blob(Vector3(0, 3.7, -1.4), Vector3(1.25, 1.45, 2.3), brown)
	p.blob(Vector3(0, 3.3, -1.9), Vector3(1.12, 1.2, 1.9), orange)
	p.blob(Vector3(0, 5.2, -3.1), Vector3(0.85, 0.85, 0.95), brown)
	p.tube(Vector3(0, 5.15, -3.9), Vector3(0, 5.0, -4.9), 0.24, 0.03, 8, gold)
	for s: float in [-1.0, 1.0]:
		p.blob(Vector3(s * 0.62, 5.4, -3.62), Vector3(0.16, 0.16, 0.16), DARK)
		for k in 9:                                            # penas de cada asa
			var a := 0.15 + k * 0.15
			var tip := Vector3(s * (1.0 + cos(a) * 3.9), 3.9 + sin(a) * 3.2, -0.9 + k * 0.22)
			var root := Vector3(s * 0.9, 4.0, -1.5 + k * 0.2)
			var side := (tip - root).cross(Vector3(0, 0, 1)).normalized() * 0.32
			p.quad2(root - side * 0.5, root + side * 0.5, tip + side, tip - side, [brown, gold, orange][k % 3])
	for k in 7:
		var a := -0.45 + k * 0.15
		var tip := Vector3(sin(a) * 3.0, 4.4 + cos(a) * 1.2, 3.4)
		p.quad2(Vector3(sin(a) * 0.4 - 0.12, 3.8, 0.4), Vector3(sin(a) * 0.4 + 0.12, 3.8, 0.4), tip + Vector3(0.24, 0, 0), tip - Vector3(0.24, 0, 0),
			[brown, orange, gold][k % 3])
	for k in 16:                                               # plumas soltas na borda
		var a := rng.randf() * TAU
		p.quad2(Vector3(cos(a) * 2.6, 1.3, sin(a) * 5.8), Vector3(cos(a) * 2.6 + 0.1, 1.3, sin(a) * 5.8), Vector3(cos(a) * 2.9 + 0.3, 2.0, sin(a) * 6.0),
			Vector3(cos(a) * 2.9 - 0.1, 2.0, sin(a) * 6.0), pink if k % 2 else gold)


## Módulo de escritório (contêiner habitável) com porta, janelas e aparelho de ar, de frente para −Z.
static func module(b: CellBatcher, xf: Transform3D, col: Color) -> void:
	var p := _p(b, xf)
	var c := Color(col.r, col.g, col.b, Materials.K_PLASTIC)
	p.box(Vector3(0, 1.42, 0), Vector3(6.06, 2.6, 2.44), c)
	p.box(Vector3(0, 0.08, 0), Vector3(6.1, 0.16, 2.48), DARK)
	p.box(Vector3(0, 2.76, 0), Vector3(6.2, 0.1, 2.58), c.darkened(0.25))
	p.box(Vector3(-2.2, 1.2, -1.23), Vector3(0.9, 2.05, 0.05), c.darkened(0.35))
	p.box(Vector3(-1.86, 1.15, -1.27), Vector3(0.05, 0.14, 0.04), STEEL)
	for x: float in [-0.4, 1.7]:
		p.box(Vector3(x, 1.6, -1.225), Vector3(1.5, 0.95, 0.04), WHITE)
		p.box(Vector3(x, 1.6, -1.24), Vector3(1.36, 0.82, 0.04), Color(0.32, 0.42, 0.48, Materials.K_GLASS))
	p.box(Vector3(3.15, 1.9, 0.4), Vector3(0.3, 0.55, 0.8), WHITE)
	b.box_shape(xf * Vector3(0, 1.4, 0), Vector3(6.06, 2.8, 2.44), xf.basis)


## Portaria de prédio público, encostada na fachada (o fundo, z = 0, é a parede): testeira com o nome, vidro dos lados e, no
## meio, o vão com a porta de duas folhas, acesa por dentro.
static func entry(b: CellBatcher, xf: Transform3D, size: Vector2, height: float, col: Color, text: String) -> void:
	var p := _p(b, xf)
	var c := Color(col.r, col.g, col.b, Materials.K_PLASTIC)
	var glass := Color(0.16, 0.24, 0.29, Materials.K_GLASS)
	var d := size.y
	var open := minf(2.4, size.x * 0.42)
	var side := (size.x - open) * 0.5
	var top := height - 0.6
	p.box(Vector3(0, height - 0.3, -d * 0.5), Vector3(size.x, 0.6, d), c)
	p.box(Vector3(0, height + 0.03, -d * 0.5), Vector3(size.x + 0.1, 0.06, d + 0.1), c.darkened(0.3))
	p.box(Vector3(0, 0.02, -d * 0.5 - 0.2), Vector3(open + 0.3, 0.04, d + 0.4), DARK)
	p.box(Vector3(0, top - 0.04, -d * 0.5), Vector3(open, 0.05, 0.24), Color(1.0, 0.97, 0.9, Materials.K_EMISSIVE), Vector2(4.0, 0.6))
	p.box(Vector3(0, top * 0.5, -0.03), Vector3(open, top, 0.06), DARK)
	for s: float in [-1.0, 1.0]:                               # as duas folhas, com visor, puxador e chapa de chute
		var leaf := open * 0.5 - 0.04
		p.box(Vector3(s * open * 0.25, top * 0.5 - 0.05, -0.08), Vector3(leaf, top - 0.12, 0.05), WHITE.darkened(0.06))
		p.box(Vector3(s * open * 0.25, top * 0.62, -0.1), Vector3(leaf * 0.5, top * 0.42, 0.03), Color(0.86, 0.93, 0.88, Materials.K_EMISSIVE), Vector2(1.1, 0.3))
		p.box(Vector3(s * open * 0.25, 0.22, -0.108), Vector3(leaf, 0.32, 0.01), STEEL)
		p.box(Vector3(s * 0.1, 1.08, -0.13), Vector3(0.04, 0.46, 0.05), STEEL)
	for s: float in [-1.0, 1.0]:
		var x := s * (open + side) * 0.5
		p.box(Vector3(x, top * 0.5, -d + 0.12), Vector3(side, top, 0.04), glass)
		p.box(Vector3(x, 1.3, -d + 0.095), Vector3(side - 0.1, 0.66, 0.012), Color(0.88, 0.9, 0.84, Materials.K_EMISSIVE), Vector2(0.55, 0.3))   # faixa jateada
		p.box(Vector3(x, 0.1, -d + 0.12), Vector3(side, 0.2, 0.12), STEEL)
		p.box(Vector3(s * (open * 0.5 + 0.04), top * 0.5, -d * 0.5), Vector3(0.05, top, d), glass)
		for post: float in [open * 0.5 + 0.05, size.x * 0.5 - 0.05]:
			p.box(Vector3(s * post, top * 0.5, -d + 0.12), Vector3(0.1, top, 0.14), STEEL)
		b.box_shape(xf * Vector3(x, height * 0.5, -d * 0.5), Vector3(side, height, d), xf.basis)
	b.box_shape(xf * Vector3(0, height - 0.3, -d * 0.5), Vector3(size.x, 0.6, d), xf.basis)
	if text != "":
		b.add_sign({"text": text, "pos": xf * Vector3(0, height - 0.3, -d - 0.012), "yaw": xf.basis.get_euler().y, "width": size.x * 0.86, "height": 0.42,
			"color": Color(0.97, 0.97, 0.95), "bg": Color(0, 0, 0, 0), "kind": "shop"})


## Quadro de chaves na parede de uma base: armário de aço com a porta de enrolar recolhida no alto, as chaves penduradas em
## fileiras com uma etiqueta de cor, pala contra a chuva e a luz embaixo dela. Uma ou outra está sempre fora.
static func key_board(b: CellBatcher, xf: Transform3D, col: Color, rng: RandomNumberGenerator) -> void:
	var p := _p(b, xf)
	var paint := Color(col.r, col.g, col.b, Materials.K_PLASTIC)
	p.box(Vector3(0, 1.5, -0.015), Vector3(1.5, 1.12, 0.03), WHITE)
	for s: float in [-1.0, 1.0]:
		p.box(Vector3(s * 0.77, 1.5, -0.08), Vector3(0.04, 1.2, 0.16), paint)
	p.box(Vector3(0, 0.92, -0.08), Vector3(1.58, 0.04, 0.16), paint)
	p.box(Vector3(0, 2.16, -0.11), Vector3(1.58, 0.2, 0.22), paint)
	p.box_r(Vector3(0, 2.36, -0.24), Vector3(1.9, 0.03, 0.56), Basis(Vector3.RIGHT, -0.2), paint.darkened(0.25))
	p.box(Vector3(0, 2.29, -0.19), Vector3(1.2, 0.04, 0.07), Color(1.0, 0.97, 0.9, Materials.K_EMISSIVE), Vector2(4.0, 0.6))
	for row in 4:
		var y := 1.93 - row * 0.25
		p.box(Vector3(0, y, -0.04), Vector3(1.44, 0.035, 0.02), STEEL)
		for k in 9:
			var x := -0.64 + k * 0.16
			p.box(Vector3(x, y - 0.005, -0.06), Vector3(0.012, 0.012, 0.03), DARK)
			if rng.randf() < 0.16:
				continue
			p.box(Vector3(x, y - 0.055, -0.066), Vector3(0.05, 0.07, 0.01), _c(KEY_TAGS[row], Materials.K_PLASTIC))
			p.box(Vector3(x + 0.004, y - 0.125, -0.064), Vector3(0.02, 0.07, 0.006), STEEL)
	b.add_sign({"text": "QUADRO DE CHAVES", "pos": xf * Vector3(0, 2.16, -0.226), "yaw": xf.basis.get_euler().y, "width": 1.3, "height": 0.14,
		"color": Color(0.97, 0.97, 0.95), "bg": Color(0, 0, 0, 0), "kind": "street"})
	b.box_shape(xf * Vector3(0, 1.56, -0.09), Vector3(1.6, 1.32, 0.18), xf.basis)
