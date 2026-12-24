class_name PlanBuilder
extends RefCounted
## Camada base das quadras com plano (YardLayout, PlanLayout): os pisos e a silhueta das peças que se veem de longe.
## Aqui também estão as construções que não são prédio da cidade: armazém de tijolo, marquise, heliponto, torre, escadaria e
## terraço.

const KINDS := {"concrete": MeshBuilder.G_CONCRETE, "granite": MeshBuilder.G_GRANITE, "mosaic": MeshBuilder.G_MOSAIC, "waves": MeshBuilder.G_WAVES,
	"grass": MeshBuilder.G_GRASS, "dirt": MeshBuilder.G_DIRT, "yard": MeshBuilder.G_YARD, "asphalt": MeshBuilder.G_ASPHALT, "tile": MeshBuilder.G_TILE,
	"paint": MeshBuilder.G_PAINT}
const LIFT := 0.016                      # cada piso posto por cima de outro, para não brigarem
const TRIM := Color(0.9, 0.87, 0.79)
const BAY := 5.5                         # vão entre pilastras do armazém (m)
const MURALS := [["#1E6E8C", "#E8B23A", "#D9512C", "#F2EBD9", "#23395B"], ["#2E7D4F", "#F0C64A", "#C7381F", "#F4EEDC", "#173F35"],
	["#7B3F8C", "#F08A3C", "#2FA3A0", "#F6EFE0", "#2B1F44"], ["#C2452D", "#2D5DA1", "#F2C230", "#EFE8D6", "#1D2B44"]]


static func build(layout: CityLayout, b: CellBatcher) -> Dictionary:
	for y in layout.yards:
		var level := 1
		for f: Dictionary in y.plan.get("floors", []):
			var r := y.rect_of(f.rect)
			var h := y.ground + LIFT * int(f.get("level", 1)) + float(f.get("raise", 0.0))
			b.mb("ground", Vector3(r.get_center().x, 0.0, r.get_center().y)).add_floor(r.position.x, r.position.y, r.end.x, r.end.y, h,
				Util.color(String(f.get("color", "#FFFFFF"))), Vector2(0, KINDS[String(f.kind)]))
			if f.has("curb"):
				_curb(b, r, y.ground, h, float(f.curb))
			level += 1
	for it in layout.pieces:
		PieceBuilder.far(b, it)
	return {"pecas": layout.pieces.size()}


## Meio-fio baixo em volta de um canteiro.
static func _curb(b: CellBatcher, r: Rect2, y0: float, y1: float, high: float) -> void:
	var c := Color(0.66, 0.64, 0.6, Materials.K_MATTE)
	var m := b.mb("prop_big", Vector3(r.get_center().x, 0.0, r.get_center().y))
	var t := 0.16
	for s: Array in [[r.position.x, r.position.y, r.end.x, r.position.y + t], [r.position.x, r.end.y - t, r.end.x, r.end.y],
			[r.position.x, r.position.y + t, r.position.x + t, r.end.y - t], [r.end.x - t, r.position.y + t, r.end.x, r.end.y - t]]:
		m.add_box(Vector3(s[0], y0 - 0.02, s[1]), Vector3(s[2], y1 + high, s[3]), c)
		b.box_shape(Vector3((s[0] + s[2]) * 0.5, (y0 + y1 + high) * 0.5, (s[1] + s[3]) * 0.5), Vector3(s[2] - s[0], y1 + high - y0, s[3] - s[1]))


# ------------------------------------------------------------------ armazém

## Armazém de tijolo do cais: pilastras e cornija claras, portões e janelas em arco, telhado de duas águas com lanternim e,
## nas empenas, o número e um mural. O comprido é o eixo Z.
static func hall(b: CellBatcher, xf: Transform3D, it: Dictionary) -> void:
	var size := Util.vec2(it.size)
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var h := float(it.get("height", 8.4))
	var rise := float(it.get("rise", 3.0))
	var col := Util.color(String(it.get("color", "#B4583D")))
	var f := b.mb("facade", xf.origin)
	var p := PropBuilder.P.new(b.mb("prop_big", xf.origin), xf)
	var g := xf.origin.y
	var brick := Vector2(fposmod(xf.origin.z * 0.137, 1.0) * 10.0, MeshBuilder.STYLE_BRICK)
	var trim := Color(TRIM.r, TRIM.g, TRIM.b, Materials.K_MATTE)
	var flat := func(x: float, z: float) -> Vector2:
		var w := xf * Vector3(x, 0, z)
		return Vector2(w.x, w.z)
	for s: float in [-1.0, 1.0]:
		f.add_wall(flat.call(s * hx, -hz), flat.call(s * hx, hz), g - 0.2, g + h, g, col, brick, xf.basis * Vector3(s, 0, 0))
		f.add_wall(flat.call(-hx, s * hz), flat.call(hx, s * hz), g - 0.2, g + h, g, col, brick, xf.basis * Vector3(0, 0, s))
		f.add_tri(xf * Vector3(-hx, h, s * hz), xf * Vector3(hx, h, s * hz), xf * Vector3(0, h + rise, s * hz), xf.basis * Vector3(0, 0, s), col,
			Vector2(0, h), Vector2(size.x, h), Vector2(hx, h + rise), brick)
		for k: float in [-1.0, 1.0]:                          # friso claro acompanhando a empena
			var a := Vector3(k * (hx + 0.3), h - 0.1, s * (hz + 0.08))
			var t := Vector3(0, h + rise + 0.1, s * (hz + 0.08))
			var mid := (a + t) * 0.5
			var dir := (t - a).normalized()
			p.box_r(mid, Vector3(a.distance_to(t), 0.4, 0.26), Basis(dir, Vector3(0, 0, 1).cross(dir), Vector3(0, 0, 1)), trim)
		# telhado: uma água de cada lado, com beiral
		var ox := 0.6
		f._roof_quad(xf * Vector3(s * (hx + ox), h - rise * ox / hx, -hz - 0.4), xf * Vector3(s * (hx + ox), h - rise * ox / hx, hz + 0.4),
			xf * Vector3(0, h + rise, hz + 0.4), xf * Vector3(0, h + rise, -hz - 0.4), Color(0.62, 0.3, 0.18), Vector2(brick.x, MeshBuilder.STYLE_ROOF_TILE))
		p.box(Vector3(s * (hx + 0.1), h - 0.3, 0), Vector3(0.36, 0.34, size.y + 0.3), trim)
		p.box(Vector3(s * (hx + 0.03), 0.3, 0), Vector3(0.14, 0.7, size.y + 0.1), Color(0.55, 0.53, 0.49, Materials.K_MATTE))
	p.box(Vector3(0, h + rise + 0.5, 0), Vector3(2.4, 0.9, size.y * 0.8), Color(0.3, 0.38, 0.42, Materials.K_GLASS))
	p.box(Vector3(0, h + rise + 1.02, 0), Vector3(3.2, 0.14, size.y * 0.8 + 0.6), Color(0.5, 0.27, 0.2, Materials.K_MATTE))
	# fachadas compridas: pilastras, portões e janelas
	var bays := maxi(2, roundi(size.y / BAY))
	var step := size.y / bays
	for s: float in [-1.0, 1.0]:
		var side := Basis(Vector3.UP, -s * PI * 0.5)             # −Z da peça da fachada = para fora
		for i in bays + 1:
			p.box(Vector3(s * (hx + 0.09), (h - 0.4) * 0.5, clampf(-hz + i * step, -hz + 0.3, hz - 0.3)), Vector3(0.22, h - 0.4, 0.62), trim)
		for i in bays:
			var at := Vector3(s * hx, 0, -hz + (i + 0.5) * step)
			if i % 2 == 0:
				_gate(p, at, side, 3.3, 4.1, Util.color(String(it.get("doors", "#2F5B4C"))))
			else:
				_window(p, at + Vector3(0, 2.3, 0), side, 2.3, 2.6)
	for s: float in [-1.0, 1.0]:
		var side := Basis(Vector3.UP, 0.0 if s < 0.0 else PI)
		var face := Vector3(0, 0, s * hz)
		_gate(p, face, side, 4.2, 4.8, Util.color(String(it.get("doors", "#2F5B4C"))))
		for k: float in [-1.0, 1.0]:
			_mural(p, face + side * Vector3(k * hx * 0.62, 3.5, -0.03), side, hx * 0.56, 5.6, Util.pos_rng(xf * face + Vector3(k, 0, 0), 17))
		p.disc(face + side * Vector3(0, h + rise * 0.3, -0.05), side * Vector3.FORWARD, 1.25, 20, trim)
		b.add_sign({"text": String(it.get("number", "")), "pos": xf * (face + side * Vector3(0, h + rise * 0.3, -0.09)),
			"yaw": (xf.basis * side).get_euler().y, "width": 1.7, "height": 1.5, "color": Color(0.16, 0.24, 0.24), "bg": Color(0, 0, 0, 0), "kind": "special"})
	b.box_shape(xf * Vector3(0, h * 0.5, 0), Vector3(size.x, h, size.y), xf.basis)
	b.box_shape(xf * Vector3(0, h + rise * 0.35, 0), Vector3(size.x * 0.62, rise * 0.7, size.y), xf.basis)


## Portão de madeira em arco, encostado na parede (`at` no chão, `side`: −Z para fora).
static func _gate(p: PropBuilder.P, at: Vector3, side: Basis, w: float, h: float, col: Color) -> void:
	var c := Color(col.r, col.g, col.b, Materials.K_PLASTIC)
	_arch(p, at, side, w + 0.7, h + 0.35, 0.05, Color(TRIM.r, TRIM.g, TRIM.b, Materials.K_MATTE))
	_arch(p, at, side, w, h, 0.09, c)
	for k: float in [-0.25, 0.25]:
		p.box_r(at + side * Vector3(k * w, h * 0.36, -0.11), Vector3(w * 0.42, h * 0.62, 0.04), side, c.lightened(0.08))
		p.box_r(at + side * Vector3(k * w, h * 0.36, -0.14), Vector3(0.09, h * 0.62, 0.03), side, c.darkened(0.25))
	p.box_r(at + side * Vector3(0, h * 0.35, -0.12), Vector3(0.05, h * 0.7, 0.06), side, c.darkened(0.45))


static func _window(p: PropBuilder.P, at: Vector3, side: Basis, w: float, h: float) -> void:
	_arch(p, at, side, w + 0.5, h + 0.25, 0.05, Color(TRIM.r, TRIM.g, TRIM.b, Materials.K_MATTE))
	_arch(p, at + Vector3(0, 0.2, 0), side, w, h - 0.2, 0.09, Color(0.2, 0.28, 0.32, Materials.K_GLASS))
	for k in 4:
		p.box_r(at + side * Vector3(-w * 0.375 + k * w * 0.25, h * 0.45, -0.11), Vector3(0.05, h * 0.86, 0.04), side, Color(0.86, 0.84, 0.78, Materials.K_MATTE))
	for k in 3:
		p.box_r(at + side * Vector3(0, 0.25 + k * h * 0.3, -0.11), Vector3(w, 0.05, 0.04), side, Color(0.86, 0.84, 0.78, Materials.K_MATTE))


## Retângulo com meia-lua em cima, chapado, a `out` metros da parede.
static func _arch(p: PropBuilder.P, at: Vector3, side: Basis, w: float, h: float, out: float, col: Color) -> void:
	var r := w * 0.5
	var flat := r * 0.55                                       # arco abatido
	var y := h - flat
	var n := p.xf.basis * (side * Vector3.FORWARD)
	var q := func(x: float, v: float) -> Vector3: return p.xf * (at + side * Vector3(x, v, -out))
	p.m.add_quad(q.call(-r, 0.0), q.call(r, 0.0), q.call(r, y), q.call(-r, y), n, col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	for k in 8:
		var a0 := PI * k / 8.0
		var a1 := PI * (k + 1) / 8.0
		p.m.add_tri(q.call(0.0, y), q.call(cos(a0) * r, y + sin(a0) * flat), q.call(cos(a1) * r, y + sin(a1) * flat), n, col,
			Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)


## Mural: um painel de triângulos em cores vivas com um sol e ondas por cima.
static func _mural(p: PropBuilder.P, at: Vector3, side: Basis, w: float, h: float, rng: RandomNumberGenerator) -> void:
	var tones: Array = MURALS[rng.randi() % MURALS.size()]
	var cols := maxi(2, roundi(w / 1.2))
	var rows := maxi(2, roundi(h / 1.2))
	var n := p.xf.basis * (side * Vector3.FORWARD)
	var q := func(x: float, y: float, out: float) -> Vector3: return p.xf * (at + side * Vector3(x, y, -out))
	var tone := func(i: int) -> Color:
		var c := Util.color(String(tones[i]))
		return Color(c.r, c.g, c.b, Materials.K_MATTE)
	for i in cols:
		for j in rows:
			var x0 := lerpf(-w, w, float(i) / cols) * 0.5
			var x1 := lerpf(-w, w, float(i + 1) / cols) * 0.5
			var y0 := lerpf(-h, h, float(j) / rows) * 0.5
			var y1 := lerpf(-h, h, float(j + 1) / rows) * 0.5
			var c: Array = [q.call(x0, y0, 0.02), q.call(x1, y0, 0.02), q.call(x1, y1, 0.02), q.call(x0, y1, 0.02)]
			var turn := (i + j) % 2
			for t in 2:
				p.m.add_tri(c[turn], c[turn + 1 + t], c[(turn + 2 + t) % 4], n, tone.call(rng.randi() % 5), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	var sun := Vector2(rng.randf_range(-0.12, 0.12) * w, h * 0.16)
	for k in 3:
		p.disc(at + side * Vector3(sun.x, sun.y, -0.04 - k * 0.012), side * Vector3.FORWARD, minf(w, h) * (0.34 - k * 0.09), 18, tone.call([1, 2, 3][k]))
	for k in 3:
		var y := -h * (0.18 + 0.12 * k)
		for i in 8:
			var x0 := lerpf(-w, w, i / 8.0) * 0.5
			var x1 := lerpf(-w, w, (i + 1) / 8.0) * 0.5
			var a0 := sin(i * 1.3 + k * 1.7) * 0.18
			var a1 := sin((i + 1) * 1.3 + k * 1.7) * 0.18
			p.m.add_quad(q.call(x0, y - h * 0.1, 0.05 + k * 0.012), q.call(x1, y - h * 0.1, 0.05 + k * 0.012), q.call(x1, y + a1, 0.05 + k * 0.012), q.call(x0, y + a0, 0.05 + k * 0.012),
				n, tone.call([0, 4, 3][k]), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)


# ------------------------------------------------------------------ marquise, heliponto, torre, escadaria, terraço

## Laje sobre colunas, com faixa colorida na borda e luzes embaixo.
static func canopy(b: CellBatcher, xf: Transform3D, it: Dictionary) -> void:
	var size := Util.vec2(it.size)
	var h := float(it.get("height", 4.2))
	var p := PropBuilder.P.new(b.mb("prop_big", xf.origin), xf)
	var c := Util.color(String(it.get("color", "#B3261E")))
	var white := Color(0.9, 0.89, 0.85, Materials.K_MATTE)
	p.box(Vector3(0, h + 0.2, 0), Vector3(size.x, 0.4, size.y), white)
	for s: float in [-1.0, 1.0]:
		p.box(Vector3(0, h + 0.2, s * (size.y * 0.5 + 0.02)), Vector3(size.x + 0.08, 0.5, 0.06), Color(c.r, c.g, c.b, Materials.K_PLASTIC))
		p.box(Vector3(s * (size.x * 0.5 + 0.02), h + 0.2, 0), Vector3(0.06, 0.5, size.y + 0.08), Color(c.r, c.g, c.b, Materials.K_PLASTIC))
	var nx := maxi(2, int(it.get("columns", [2, 2])[0]))
	var nz := maxi(1, int(it.get("columns", [2, 2])[1]))
	for i in nx:
		for j in nz:
			var at := Vector3(lerpf(-size.x * 0.5 + 0.7, size.x * 0.5 - 0.7, float(i) / (nx - 1)), 0, lerpf(-size.y * 0.5 + 0.7, size.y * 0.5 - 0.7, float(j) / (nz - 1)) if nz > 1 else 0.0)
			p.cyl(at, 0.17, 0.17, h, 10, white.darkened(0.12))
			b.cylinder_shape(xf * at, 0.2, h)
	for at in canopy_lamps(it):
		p.box(at, Vector3(1.6, 0.05, 0.3), Color(0.92, 0.95, 1.0, Materials.K_EMISSIVE), Vector2(5.0, 0.3))
	b.box_shape(xf * Vector3(0, h + 0.2, 0), Vector3(size.x, 0.4, size.y), xf.basis)


## As luminárias da marquise, uma em cada vão, no espaço dela.
static func canopy_lamps(it: Dictionary) -> PackedVector3Array:
	var half := Util.vec2(it.size).x * 0.5 - 0.7
	var spans := maxi(2, int(it.get("columns", [2, 2])[0])) - 1
	var out := PackedVector3Array()
	for i in spans:
		out.append(Vector3(lerpf(-half, half, (i + 0.5) / spans), float(it.get("height", 4.2)) - 0.03, 0.0))
	return out


## Heliponto sobre um prédio ("lift" é a altura do teto).
static func helipad(b: CellBatcher, xf: Transform3D, size: Vector2) -> void:
	var p := PropBuilder.P.new(b.mb("prop_big", xf.origin), xf)
	var white := Color(0.94, 0.94, 0.92, Materials.K_MATTE)
	p.box(Vector3(0, 0.75, 0), Vector3(size.x, 0.4, size.y), Color(0.3, 0.33, 0.35, Materials.K_MATTE))
	for sx: float in [-0.4, 0.4]:
		for sz: float in [-0.4, 0.4]:
			p.box(Vector3(size.x * sx, 0.28, size.y * sz), Vector3(0.5, 0.56, 0.5), Color(0.6, 0.6, 0.58, Materials.K_MATTE))
	for k in 28:
		var a := TAU * k / 28.0
		p.box_r(Vector3(cos(a), 0, sin(a)) * size.x * 0.4 + Vector3(0, 0.965, 0), Vector3(0.36, 0.02, size.x * 0.4 * TAU / 28.0 + 0.04), Basis(Vector3.UP, -a), Color(0.95, 0.75, 0.1, Materials.K_MATTE))
	for s: float in [-1.0, 1.0]:
		p.box(Vector3(s * size.x * 0.13, 0.965, 0), Vector3(0.7, 0.02, size.x * 0.42), white)
	p.box(Vector3(0, 0.965, 0), Vector3(size.x * 0.26, 0.02, 0.7), white)
	for sx: float in [-0.48, 0.48]:
		for sz: float in [-0.48, 0.48]:
			p.box(Vector3(size.x * sx, 1.05, size.y * sz), Vector3(0.2, 0.2, 0.2), Color(0.3, 1.0, 0.5, Materials.K_EMISSIVE), Vector2(2.5, 0.2))


## Torre em treliça com antenas e luz vermelha no topo.
static func mast(b: CellBatcher, xf: Transform3D, height: float) -> void:
	var p := PropBuilder.P.new(b.mb("prop_big", xf.origin), xf)
	var red := Color(0.8, 0.2, 0.14, Materials.K_PLASTIC)
	var white := Color(0.9, 0.9, 0.88, Materials.K_PLASTIC)
	var n := roundi(height / 2.6)
	var w := func(y: float) -> float: return lerpf(1.1, 0.24, y / height)
	for i in n:
		var y0 := height * i / n
		var y1 := height * (i + 1) / n
		var c := red if i % 4 < 2 else white
		for k in 4:
			var a := Basis(Vector3.UP, k * PI * 0.5) * Vector3(1, 0, 1)
			var z := Basis(Vector3.UP, (k + 1) * PI * 0.5) * Vector3(1, 0, 1)
			p.tube(a * float(w.call(y0)) + Vector3(0, y0, 0), a * float(w.call(y1)) + Vector3(0, y1, 0), 0.055, 0.055, 4, c)
			p.tube(a * float(w.call(y0)) + Vector3(0, y0, 0), z * float(w.call(y1)) + Vector3(0, y1, 0), 0.026, 0.026, 3, c)
	for k in 3:
		p.tube(Vector3(0.3 - k * 0.3, height, 0), Vector3(0.3 - k * 0.3, height + 1.6 + k * 0.7, 0), 0.025, 0.015, 4, white)
	p.disc(Vector3(0.6, height * 0.82, 0), Vector3(1, 0.1, 0).normalized(), 0.6, 14, white)
	p.box(Vector3(0, height + 0.15, 0), Vector3(0.22, 0.3, 0.22), Color(1.0, 0.16, 0.1, Materials.K_EMISSIVE), Vector2(4.0, 0.4))
	b.box_shape(xf * Vector3(0, 1.5, 0), Vector3(2.4, 3.0, 2.4), xf.basis)


## Escadaria de pedra que sobe para −Z a partir do ponto dela, entre muretas; a colisão é uma rampa. "size" é a planta e
## "rise", o desnível.
static func stairs(b: CellBatcher, xf: Transform3D, it: Dictionary) -> void:
	var size := Util.vec2(it.size)
	var rise := float(it.rise)
	var n := maxi(2, roundi(rise / 0.17))
	var p := PropBuilder.P.new(b.mb("prop_big", xf.origin), xf)
	var stone := Color(0.63, 0.61, 0.56, Materials.K_MATTE)
	var run := size.y
	for i in n:
		var y := rise * (i + 1) / n
		var z0 := run * 0.5 - run * i / n
		p.box(Vector3(0, y - 0.35, z0 - run / n * 0.5), Vector3(size.x, 0.7, run / n + 0.01), stone.darkened(0.05 * (i % 3)))
	var half := size.x * 0.5
	for s: float in [-1.0, 1.0]:
		for i in 6:                                          # mureta em degraus largos
			var y := rise * (i + 1) / 6.0 + 0.55
			var z := run * 0.5 - run * (i + 0.5) / 6.0
			p.box(Vector3(s * (half + 0.3), y * 0.5 - 0.1, z), Vector3(0.6, y + 0.2, run / 6.0 + 0.02), stone.lightened(0.1))
			p.box(Vector3(s * (half + 0.3), y + 0.04, z), Vector3(0.74, 0.1, run / 6.0 + 0.06), stone.lightened(0.2))
			b.box_shape(xf * Vector3(s * (half + 0.3), y * 0.5, z), Vector3(0.6, y, run / 6.0), xf.basis)
	b.faces(xf.origin, SquareProps._slope(xf, half, run * 0.5 + 0.1, 0.0, -run * 0.5, rise))
	b.box_shape(xf * Vector3(0, rise * 0.5 - 0.1, -run * 0.5 + 0.05), Vector3(size.x, rise - 0.2, 0.1), xf.basis)


## Terraço de pedra encostado no morro (frente em −Z): muro de arrimo com pilastras, piso e parapeito, aberto no meio por
## onde chega a escadaria ("gap"). "size" é a planta e "height", a altura do piso.
static func terrace(b: CellBatcher, xf: Transform3D, it: Dictionary) -> void:
	var size := Util.vec2(it.size)
	var h := float(it.height)
	var half := size.x * 0.5
	var hole := float(it.get("gap", 0.0)) * 0.5
	var front := -size.y * 0.5
	var c := Util.color(String(it.get("color", "#9C9486")))
	var stone := Color(c.r, c.g, c.b, Materials.K_MATTE)
	var trim := stone.lightened(0.25)
	var p := PropBuilder.P.new(b.mb("prop_big", xf.origin), xf)
	p.box(Vector3(0, h * 0.5 - 0.15, front + 0.3), Vector3(size.x, h + 0.3, 0.6), stone)
	for i in ceili(h / 0.62):                                # fiadas de pedra
		p.box(Vector3(0, i * 0.62 + 0.03, front - 0.01), Vector3(size.x, 0.05, 0.04), stone.darkened(0.3))
	for s: float in [-1.0, 1.0]:
		var from := hole
		var n := maxi(1, roundi((half - from) / 6.0))
		for i in n + 1:
			var x := s * lerpf(from + 0.3, half - 0.3, float(i) / n)
			p.box(Vector3(x, (h + 1.05) * 0.5 - 0.1, front + 0.1), Vector3(0.6, h + 1.25, 0.5), stone.lightened(0.1))
			p.box(Vector3(x, h + 1.12, front + 0.1), Vector3(0.76, 0.14, 0.66), trim)
		var mid := s * (from + half) * 0.5
		p.box(Vector3(mid, h + 0.42, front + 0.12), Vector3(half - from, 0.84, 0.24), stone.lightened(0.06))
		p.box(Vector3(mid, h + 0.9, front + 0.12), Vector3(half - from, 0.12, 0.4), trim)
		p.box(Vector3(mid, h - 0.08, front - 0.05), Vector3(half - from, 0.2, 0.2), trim)
		b.box_shape(xf * Vector3(mid, h + 0.5, front + 0.12), Vector3(half - from, 1.0, 0.3), xf.basis)
	var a := xf * Vector3(-half, h, front)
	var z := xf * Vector3(half, h, -front)
	b.mb("ground", xf.origin).add_floor(minf(a.x, z.x), minf(a.z, z.z), maxf(a.x, z.x), maxf(a.z, z.z), a.y, Color.WHITE,
		Vector2(0, MeshBuilder.G_MOSAIC))
	b.box_shape(xf * Vector3(0, h * 0.5, 0), Vector3(size.x, h, size.y), xf.basis)
