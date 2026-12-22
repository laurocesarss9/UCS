class_name BusCabin
extends RefCounted
## Salão do ônibus, visto pelas janelas e pelas portas abertas: piso, degraus, bancos aos pares, barras amarelas,
## roleta, posto do motorista e passageiros. Tudo o que é do salão usa os materiais IN_*, que a luz de dentro
## clareia à noite.

const Mat := CarShell.Mat
const PITCH := 0.8                     # de um banco ao de trás (m)
const PAIR := 0.43                     # meia largura de um par de bancos
const AISLE := 0.42                    # meia largura do corredor, na altura dos degraus
const WALL := 0.06                     # espessura da parede


static func fit(b: CarBody) -> void:
	var c: Dictionary = b.model.cabin
	var hero := b.detail == CarBody.Detail.HERO
	_shell(b, c)
	for g in b.form.gates:
		_steps(b, c, g)
	_cockpit(b, c)
	_seats(b, c, hero)
	_bars(b, c, hero)


static func _box(b: CarBody, at: Vector3, size: Vector3, mat: int, tilt: float = 0.0) -> void:
	b.shell.builder(CarShell.Part.BODY).add_box_xf(Transform3D(Basis(Vector3.RIGHT, tilt), at), size, CarShell.look(mat), CarShell.channel(mat))


static func _tube(b: CarBody, p0: Vector3, p1: Vector3, r: float, hero: bool, mat: int = Mat.IN_POLE) -> void:
	b.shell.builder(CarShell.Part.BODY).add_tube(p0, p1, r, r, 8 if hero else 5, CarShell.look(mat), CarShell.channel(mat))


## Meia largura por dentro, na altura y.
static func _wide(f: CarForm, z: float, y: float) -> float:
	return f.hull(clampf(f.s_at_z(z), 1.0, 2.0), y).x - WALL


## Piso, paredes com os vãos das janelas e das portas, teto e o fundo.
static func _shell(b: CarBody, c: Dictionary) -> void:
	var f := b.form
	var floor_y := float(c.floor)
	var top := f.eaves() - 0.13
	var zs := PackedFloat32Array([f.z_side0 - 0.12])
	for p in f.panes:
		zs.append_array([p.x, p.y])
	zs.append(f.z_side1)
	var low := PackedVector3Array()
	var sill := PackedVector3Array()
	var head := PackedVector3Array()
	var high := PackedVector3Array()
	var axis := PackedVector3Array()
	var edge := PackedVector3Array()
	var mid := PackedVector3Array()
	for z in zs:
		low.append(Vector3(_wide(f, z, floor_y), floor_y, z))
		sill.append(Vector3(_wide(f, z, f.belt.at(z)), f.belt.at(z) + 0.01, z))
		head.append(Vector3(_wide(f, z, f.glass_y), f.glass_y - 0.01, z))
		high.append(Vector3(_wide(f, z, top), top, z))
		axis.append(Vector3(0, floor_y, z))
		edge.append(Vector3(AISLE, floor_y, z))
		mid.append(Vector3(0, top + 0.03, z))
	var at := func(j: int) -> float: return (zs[j] + zs[j + 1]) * 0.5
	b.shell.grid([low, sill, head, high], func(i: int, j: int) -> int:
		var z: float = at.call(j)
		if i == 1 and f.panes.any(func(p: Vector2) -> bool: return z > p.x and z < p.y):
			return CarShell.HOLE
		return CarShell.code(Mat.IN_WALL) + (CarShell.LEFT_ONLY if i < 2 and f.in_gate(z) else 0), b.new_group(), Vector3.LEFT, Vector2i(2, 0))
	b.shell.grid([axis, edge, low], func(i: int, j: int) -> int:
		return CarShell.code(Mat.IN_FLOOR) + (CarShell.LEFT_ONLY if i == 1 and f.in_gate(at.call(j)) else 0), b.new_group(), Vector3.UP)
	b.shell.grid([high, mid], func(_i: int, _j: int) -> int: return CarShell.code(Mat.IN_WALL), b.new_group(), Vector3.DOWN)
	# parede do fundo, com o vão do vidro traseiro
	var z1 := f.z_side1
	var rows: Array = []
	for y: float in [floor_y, lerpf(f.belt.at(z1), f.shield_y, TallBody.PANE_ROWS[b.detail][0]), f.shield_y, top]:
		var x := _wide(f, z1, y)
		rows.append(PackedVector3Array([Vector3(0, y, z1), Vector3(x * 0.82, y, z1), Vector3(x, y, z1)]))
	b.shell.grid(rows, func(i: int, j: int) -> int:
		return CarShell.HOLE if i == 1 and j == 0 else CarShell.code(Mat.IN_WALL), b.new_group(), Vector3.FORWARD)


## Altura do degrau de baixo nas portas de um modelo (para quem sobe e desce).
static func low_step(model: Dictionary) -> float:
	var f: Dictionary = model.form
	var g: Array = f.tall.gates[0]
	return CarForm.Profile.new(f.sill).at((float(g[0]) + float(g[1])) * 0.5) + 0.03


## Dois degraus da porta ao corredor, com a borda amarela.
static func _steps(b: CarBody, c: Dictionary, g: Vector2) -> void:
	var f := b.form
	var mb := b.shell.builder(CarShell.Part.BODY)
	var top := float(c.floor)
	var y0 := f.sill.at((g.x + g.y) * 0.5) + 0.03
	var x1 := f.belt_x((g.x + g.y) * 0.5) - 0.03
	var x0 := AISLE
	var xm := lerpf(x0, x1, 0.5)
	var ym := lerpf(y0, top, 0.5)
	var quad := func(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3, mat: int) -> void:
		mb.add_quad(p0, p1, p2, p3, n, CarShell.look(mat), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, CarShell.channel(mat))
	for s: Array in [[xm, x1, y0], [x0, xm, ym]]:              # pisos
		quad.call(Vector3(s[0], s[2], g.x), Vector3(s[1], s[2], g.x), Vector3(s[1], s[2], g.y), Vector3(s[0], s[2], g.y), Vector3.UP, Mat.IN_FLOOR)
	for s: Array in [[xm, y0, ym], [x0, ym, top]]:             # espelhos
		quad.call(Vector3(s[0], s[1], g.x), Vector3(s[0], s[1], g.y), Vector3(s[0], s[2], g.y), Vector3(s[0], s[2], g.x), Vector3.RIGHT, Mat.IN_SHELL)
		_box(b, Vector3(float(s[0]) - 0.015, float(s[2]) + 0.004, (g.x + g.y) * 0.5), Vector3(0.04, 0.012, g.y - g.x - 0.02), Mat.IN_POLE)
	for z: float in [g.x, g.y]:                                # lados
		var n := Vector3(0, 0, 1 if z == g.x else -1)
		quad.call(Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, top, z), Vector3(x0, top, z), n, Mat.IN_SHELL)


## Painel, volante, banco e a parede atrás do motorista; a tampa do motor ao lado dele.
static func _cockpit(b: CarBody, c: Dictionary) -> void:
	var f := b.form
	var z := float(c.dash)
	var top := f.belt.at(z) + 0.02
	# tampo do painel: acompanha o para-brisa por dentro
	var rim := PackedVector3Array()
	var lip := PackedVector3Array()
	var foot := PackedVector3Array()
	for s: float in [0.0, 0.3, 0.5, 0.68, 0.84, 1.0]:
		var p := f.wall(s, f.belt.at(f.z_at(s)) + 0.02)
		rim.append(Vector3(p.x * 0.97, top - 0.01, p.z + 0.03))
		lip.append(Vector3(p.x * 0.95, top - 0.01, maxf(z, p.z + 0.03)))
		foot.append(Vector3(p.x * 0.95, float(c.floor), maxf(z, p.z + 0.03)))
	b.shell.grid([rim, lip], func(_i: int, _j: int) -> int: return CarShell.code(Mat.PANEL), b.new_group(), Vector3.UP)
	b.shell.grid([lip, foot], func(_i: int, _j: int) -> int: return CarShell.code(Mat.PANEL), b.new_group(), Vector3.BACK)
	var seat: Array = c.seats[0]
	var hip := Vector3(seat[0], seat[1], seat[2])
	CarTrim.box(b, Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(hip.x, top + 0.14, z + 0.0)), Vector3(0.74, 0.34, 0.2), 0.06, Mat.PANEL)
	CarCabin._screen(b, Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(hip.x, top + 0.24, z + 0.055)), Vector2(0.4, 0.106), 0.0)
	CarCabin._seat(b, hip, 0.5)
	_box(b, hip + Vector3(0, -0.36, -0.1), Vector3(0.3, 0.3, 0.3), Mat.TRIM)
	var floor_y := float(c.floor)
	_box(b, Vector3(0.02, floor_y + 0.17, f.z_side0 + 0.28), Vector3(0.62, 0.34, 1.0), Mat.IN_SHELL)
	var back := hip.z + 0.52
	_box(b, Vector3((hip.x * 2.0 - 0.02) * 0.5, floor_y + 0.62, back), Vector3(0.86, 1.24, 0.03), Mat.IN_SHELL)
	_tube(b, Vector3(hip.x + 0.42, floor_y, back), Vector3(hip.x + 0.42, f.eaves() - 0.12, back), 0.018, b.detail == CarBody.Detail.HERO)
	var ring := CarCabin.wheel_xf(b)
	var r := float(c.get("wheel_r", 0.18))
	if b.detail != CarBody.Detail.HERO:
		CarCabin.wheel_ring(b.shell.builder(CarShell.Part.BODY), ring, r)
	CarPeople.driver(b.shell.builder(CarShell.Part.BODY), hip, ring, r, b.detail == CarBody.Detail.HERO)


## Bancos aos pares dos dois lados, menos onde há porta ou roleta; em alguns, gente.
static func _seats(b: CarBody, c: Dictionary, hero: bool) -> void:
	var f := b.form
	var mb := b.shell.builder(CarShell.Part.BODY)
	var y := float(c.floor) + 0.44                             # altura do assento
	var z := float(c.first)
	var seat := 1
	var row := 0
	while z < f.z_side1 - 0.42:
		for side: float in [-1.0, 1.0]:
			var x := side * (_wide(f, z, y) - PAIR - 0.03)
			if side > 0.0 and (z < float(c.first) + 0.5 or f.gates.any(func(g: Vector2) -> bool: return z > g.x - 0.3 and z < g.y + 0.5)):
				continue
			_box(b, Vector3(x, y - 0.05, z - 0.1), Vector3(PAIR * 2.0, 0.08, 0.42), Mat.IN_SEAT)
			_box(b, Vector3(x, y + 0.29, z + 0.19), Vector3(PAIR * 2.0, 0.6, 0.05), Mat.IN_SEAT, 0.14)
			if hero:
				_box(b, Vector3(x, y - 0.27, z - 0.08), Vector3(0.34, 0.34, 0.3), Mat.IN_SHELL)
			_tube(b, Vector3(x - PAIR * 0.9, y + 0.64, z + 0.24), Vector3(x + PAIR * 0.9, y + 0.64, z + 0.24), 0.014, hero)
			# alternando janela e corredor, para o salão não parecer uma fila de iguais
			for k in 2:
				if (row * 3 + int(side > 0.0) * 2 + k) % 5 in [0, 2]:
					var at := Vector3(x + (0.215 if k == 0 else -0.215), y + 0.09, z - 0.02)
					CarPeople.passenger(mb, seat, at, hero)
					seat += 1
		z += PITCH
		row += 1
	for s: Array in [[-1.75, 0.12, 1.4], [0.35, -0.1, -1.45], [2.45, 0.1, 1.7]]:     # em pé: [z, x, rumo]
		var hold := Vector3(signf(s[1]) * 0.3, f.eaves() - 0.36, float(s[0]) + 0.1)
		CarPeople.standing(mb, seat, Vector3(s[1], c.floor, s[0]), s[2], hold, hero)
		seat += 1


## Barras amarelas do teto e do corredor, a roleta e as lâmpadas.
static func _bars(b: CarBody, c: Dictionary, hero: bool) -> void:
	var f := b.form
	var floor_y := float(c.floor)
	var top := f.eaves() - 0.12
	var y := top - 0.22
	var z0 := float(c.first) - 0.3
	var z1 := f.z_side1 - 0.3
	for side: float in [-1.0, 1.0]:
		_tube(b, Vector3(side * 0.3, y, z0), Vector3(side * 0.3, y, z1), 0.016, hero)
		var z := z0
		while z < z1 + 0.1:
			_tube(b, Vector3(side * 0.3, floor_y, z), Vector3(side * 0.3, top, z), 0.017, hero)
			z += PITCH * 2.5
		z = z0 + 0.2
		while z < z1 - 1.0:
			_box(b, Vector3(side * 0.68, top - 0.005, z + 0.6), Vector3(0.13, 0.025, 1.2), Mat.IN_LAMP)
			z += 1.9
	for g in f.gates:                                          # corrimão de cada porta
		for z: float in [g.x + 0.06, g.y - 0.06]:
			_tube(b, Vector3(AISLE + 0.02, floor_y, z), Vector3(AISLE + 0.02, top, z), 0.017, hero)
	# roleta: caixa, três braços e o validador do cartão
	var at := Vector3(0.12, floor_y, float(c.first) - 0.12)
	_box(b, at + Vector3(0.62, 0.5, 0.0), Vector3(0.3, 1.0, 0.34), Mat.IN_SHELL)
	_box(b, at + Vector3(0.62, 1.12, -0.05), Vector3(0.17, 0.26, 0.12), Mat.IN_POLE)
	for a: float in [0.0, TAU / 3.0, TAU * 2.0 / 3.0]:
		var root := at + Vector3(0.46, 0.82, 0.0)
		_tube(b, root, root + Vector3(-0.42 * cos(a * 0.5), 0.12 - 0.3 * sin(a * 0.5), 0.26 * sin(a)), 0.018, hero, Mat.METAL)
