class_name CarCabin
extends RefCounted
## Interior visto pelos vidros e pelas portas abertas: forro, colunas por dentro, painel, volante, bancos e o
## lado de dentro das portas. O volante fica à esquerda, como nos carros brasileiros.

const Mat := CarShell.Mat
const Part := CarShell.Part
const WHEEL_GAP := 0.43                # do quadril de quem dirige ao miolo do volante (m): dá para dobrar o cotovelo
const POST := Vector2(0.085, 0.06)     # largura da coluna dianteira por dentro, no pé e no topo (m)


static func fit(b: CarBody) -> void:
	var c: Dictionary = b.model.get("cabin", {})
	if c.is_empty():
		return
	_lining(b)
	_tub(b, c)
	if c.has("bulkhead"):          # furgão: chapa entre a cabine e a carga
		var z := float(c.bulkhead)
		var x := f_width(b, z)
		var top := b.form.roof_y(x * 0.8, z) - 0.05
		CarTrim.box(b, Transform3D(Basis.IDENTITY, Vector3(0, (float(c.floor) + top) * 0.5, z)), Vector3(x * 2.0, top - float(c.floor), 0.03), 0.0, Mat.PANEL)
	_dash(b, c)
	for s: Array in c.seats:
		_seat(b, Vector3(s[0], s[1], s[2]), float(s[3]) if s.size() > 3 else 0.5)
	var at: Array = c.seats[0]
	CarPeople.driver(b.shell.builder(Part.BODY), Vector3(at[0], at[1], at[2]), wheel_xf(b), 0.18, b.detail == CarBody.Detail.HERO)


static func f_width(b: CarBody, z: float) -> float:
	return minf(b.form.belt_x(z) - b.form.shelf, b.form.roof_half.at(z)) - 0.03


## Forro do teto e das colunas: a mesma volta da cabine, um dedo para dentro e virada para o interior.
static func _lining(b: CarBody) -> void:
	var f := b.form
	var bases := PackedVector3Array()
	var tops := PackedVector3Array()
	var open := PackedInt32Array()
	var fx := f.belt_x(f.cowl.y) - f.shelf - f.pillar
	var rx := f.belt_x(f.back.y) - f.shelf - f.pillar
	for k: float in [0.0, 0.5, 0.96]:
		bases.append(f.glass_base(k * fx, true))
		tops.append(f.glass_top(k, true))
		open.append(1 if k < 0.9 else 0)
	var w := f.windows
	for q in range(0, w.size() - 1, 2):
		var z0 := Util.vec2(w[q])
		var z1 := Util.vec2(w[q + 1])
		var foot := f.window_base(z0.x)
		var head := f.window_top(z0.y)
		if q == 0:
			# por dentro a coluna é mais fina que a chapa de fora, que daqui não aparece: não tapa a rua de quem dirige
			foot = bases[2] + (foot - bases[2]).limit_length(POST.x)
			head = tops[2] + (head - tops[2]).limit_length(POST.y)
		bases.append(foot)
		tops.append(head)
		open.append(0 if b.blind.has(q / 2) else 1)
		bases.append(f.window_base(z1.x))
		tops.append(f.window_top(z1.y))
		open.append(0)
	for k: float in [0.96, 0.5, 0.0]:
		bases.append(f.glass_base(k * rx, false))
		tops.append(f.glass_top(k, false))
		open.append(1)
	var inner := func(p: Vector3) -> Vector3:
		return Vector3(p.x - minf(0.03, p.x), p.y, p.z)
	var rows: Array = []
	for t: float in [0.0, 0.5, 0.9]:
		var line := PackedVector3Array()
		for j in bases.size():
			line.append(inner.call(bases[j].lerp(tops[j], t)) + Vector3(0, 0, 0.02 if j < 3 else (-0.02 if j >= bases.size() - 3 else 0.0)))
		rows.append(line)
	b.shell.grid(rows, func(_i: int, j: int) -> int:
		return CarShell.HOLE if open[j] == 1 else CarShell.code(Mat.PANEL), b.new_group(), Vector3.LEFT, Vector2i(0, 4))
	var top: PackedVector3Array = rows[2]
	var mid := PackedVector3Array()
	for p in top:
		mid.append(Vector3(0, f.roof_y(0.0, p.z) - 0.035, p.z))
	b.shell.grid([top, mid], func(_i: int, _j: int) -> int: return CarShell.code(Mat.LINER), b.new_group(), Vector3.DOWN)


## Assoalho e laterais internas (com o forro das portas nas peças das portas).
static func _tub(b: CarBody, c: Dictionary) -> void:
	var f := b.form
	var y := float(c.floor)
	var z0 := float(c.get("front", f.cowl.y - 0.25))
	var z1 := float(c.get("rear", f.back.y))
	var zs := PackedFloat32Array([z0])
	for d in f.doors:
		if d > z0 + 0.02 and d < z1 - 0.02:
			zs.append(d)
	zs.append(z1)
	var low := PackedVector3Array()
	var mid := PackedVector3Array()
	var arm := PackedVector3Array()
	var high := PackedVector3Array()
	var center := PackedVector3Array()
	for z in zs:
		var x := f.belt_x(z) - 0.075
		center.append(Vector3(0, y, z))
		low.append(Vector3(x, y, z))
		mid.append(Vector3(x, lerpf(y, f.belt.at(z), 0.55), z))
		arm.append(Vector3(x + 0.02, lerpf(y, f.belt.at(z), 0.62), z))
		high.append(Vector3(f.belt_x(z) - f.shelf + 0.012, f.belt.at(z) + 0.012, z))
	b.shell.grid([center, low], func(_i: int, _j: int) -> int: return CarShell.code(Mat.DARK), b.new_group(), Vector3.UP)
	b.shell.grid([low, mid, arm, high], func(i: int, j: int) -> int:
		return CarShell.code(Mat.PANEL if i != 1 else Mat.FABRIC, b.door_at((zs[j] + zs[j + 1]) * 0.5)), b.new_group(), Vector3.LEFT)


static func _dash(b: CarBody, c: Dictionary) -> void:
	var f := b.form
	var z := float(c.dash)                     # face do painel voltada para os bancos
	var top := f.belt.at(z) + 0.01
	var x := f.belt_x(z) - 0.08
	var deep := z - (f.cowl.y - 0.12)
	CarTrim.box(b, Transform3D(Basis.IDENTITY, Vector3(0, top - 0.13, z - deep * 0.5)), Vector3(x * 2.0, 0.24, deep), 0.05, Mat.PANEL)
	CarTrim.box(b, Transform3D(Basis.IDENTITY, Vector3(0, top - 0.32, z - 0.02)), Vector3(0.24, 0.4, 0.2), 0.03, Mat.PANEL)
	var seat: Array = c.seats[0]
	var dx := float(seat[0])
	# mostradores acesos à noite, rádio e volante
	CarTrim.box(b, Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3(dx, top + 0.015, z - 0.06)), Vector3(0.34, 0.12, 0.12), 0.03, Mat.PANEL)
	_screen(b, Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3(dx, top + 0.022, z + 0.004)), Vector2(0.27, 0.078), 0.0)
	_screen(b, Transform3D(Basis.IDENTITY, Vector3(0, top - 0.1, z + 0.004)), Vector2(0.18, 0.085), 2.0)
	if b.detail != CarBody.Detail.HERO:        # no carro dirigível o volante é uma peça à parte (gira)
		wheel_ring(b.shell.builder(Part.BODY), wheel_xf(b))


## Mostrador virado para os bancos. O sombreador do carro dirigível desenha nele: `u` = 0, os ponteiros; 2, o rádio.
static func _screen(b: CarBody, xf: Transform3D, size: Vector2, u: float) -> void:
	var h := size * 0.5
	b.shell.builder(Part.BODY).add_quad(xf * Vector3(-h.x, h.y, 0), xf * Vector3(h.x, h.y, 0), xf * Vector3(h.x, -h.y, 0), xf * Vector3(-h.x, -h.y, 0),
		xf.basis.z, CarShell.look(Mat.DASH), Vector2(u, 0), Vector2(u + 1.0, 0), Vector2(u + 1.0, 1), Vector2(u, 1), CarShell.channel(Mat.DASH))


## Lugar do volante, com o eixo Y ao longo da coluna de direção.
static func wheel_xf(b: CarBody) -> Transform3D:
	var c: Dictionary = b.model.cabin
	var z := float(c.dash)
	var y := b.form.belt.at(z) + float(c.get("wheel_y", -0.03))
	var axis := Vector3(0, 0.36, 1.0).normalized()
	return Transform3D(Basis(Vector3.RIGHT, axis, Vector3.RIGHT.cross(axis)), Vector3(float(c.seats[0][0]), y, float(c.seats[0][2]) - WHEEL_GAP))


## Volante: aro, miolo e três raios (Y = eixo da coluna).
static func wheel_ring(mb: MeshBuilder, xf: Transform3D, r: float = 0.18) -> void:
	var col := CarShell.look(Mat.RUBBER)
	var n := 20
	for i in n:
		var a := TAU * i / n
		var d := TAU * (i + 1) / n
		mb.add_tube(xf * Vector3(cos(a) * r, 0, sin(a) * r), xf * Vector3(cos(d) * r, 0, sin(d) * r), 0.014, 0.014, 6, col)
	mb.add_lathe(xf, [Vector2(0.06, -0.05), Vector2(0.06, -0.01), Vector2(0.045, 0.0), Vector2(0.0, 0.004)], 14, CarShell.look(Mat.PANEL))
	for a: float in [0.0, PI, -PI * 0.5]:      # raios: direita, esquerda e para baixo
		var d := Vector3(cos(a), 0, -sin(a))
		mb.add_tube(xf * (d * 0.04 + Vector3(0, -0.012, 0)), xf * (d * (r - 0.004)), 0.016, 0.011, 5, CarShell.look(Mat.PANEL))
	mb.add_tube(xf * Vector3(0, -0.04, 0), xf * Vector3(0, -0.42, 0), 0.03, 0.04, 8, CarShell.look(Mat.PANEL))


## Banco: assento, encosto inclinado e apoio de cabeça. `at` = ponto do quadril de quem senta.
static func _seat(b: CarBody, at: Vector3, wide: float) -> void:
	var lean := Basis(Vector3.RIGHT, 0.24)       # encosto cai para trás
	CarTrim.box(b, Transform3D(Basis(Vector3.RIGHT, -0.08), at + Vector3(0, -0.15, -0.16)), Vector3(wide, 0.15, 0.52), 0.05, Mat.FABRIC)
	CarTrim.box(b, Transform3D(lean, at + Vector3(0, 0.2, 0.2)), Vector3(wide, 0.62, 0.13), 0.05, Mat.FABRIC)
	if wide > 0.8:
		for x: float in [-wide * 0.3, wide * 0.3]:
			CarTrim.box(b, Transform3D(lean, at + Vector3(x, 0.56, 0.3)), Vector3(0.25, 0.15, 0.09), 0.035, Mat.FABRIC)
	else:
		CarTrim.box(b, Transform3D(lean, at + Vector3(0, 0.6, 0.3)), Vector3(0.26, 0.17, 0.09), 0.035, Mat.FABRIC)
