class_name TallBody
extends RefCounted
## Carroceria de parede alta (ônibus): o contorno do casco sobe quase a prumo até a calha e vira teto num quarto
## de elipse (CarForm.wall), sem capô, tampa nem coluna inclinada. As portas são vãos de verdade na lateral
## direita, com duas folhas cada, que dobram para dentro (CarShell.Moves). O salão é do BusCabin.

const Mat := CarShell.Mat
const Moves := CarShell.Moves
const Detail := CarBody.Detail

const RUBBER := 0.016                                       # borracha em volta dos vidros (m)
const LEAF := 0.035                                         # espessura da folha da porta
## Alturas do vidro (fração até o alto do para-brisa) e do quarto de elipse do teto, por nível de detalhe. A
## primeira altura é também o pé do vidro traseiro.
const PANE_ROWS := [[0.3, 0.55, 0.8], [0.3, 0.65], [0.3], [0.3]]
const COVE_ROWS := [[0.25, 0.5, 0.75, 1.0], [0.4, 0.75, 1.0], [0.6, 1.0], [1.0]]
const ROOF_ROWS := [[1.0, 0.85, 0.5, 0.0], [1.0, 0.6, 0.0], [1.0, 0.0], [1.0, 0.0]]


static func fit(b: CarBody) -> void:
	_walls(b)
	_roof(b)
	if b.detail <= Detail.NEAR:
		for g in b.form.gates:
			_gate(b, g)
	else:
		for g in b.form.gates:
			_flat_gate(b, g)


# ------------------------------------------------------------------ paredes e teto

## Alturas da parede numa coluna, da cintura à borda do teto. Todas as colunas têm o mesmo número delas.
static func _heights(b: CarBody, z: float) -> PackedFloat32Array:
	var f := b.form
	var y0 := f.belt.at(z)
	var fine := b.detail <= Detail.NEAR
	var out := PackedFloat32Array([y0])
	if fine:
		out.append(y0 + RUBBER)
	for k: float in PANE_ROWS[b.detail]:
		out.append(lerpf(y0, f.shield_y, k))
	if fine:
		out.append(f.shield_y - RUBBER)
	out.append(f.shield_y)
	if fine:
		out.append(f.glass_y - RUBBER)
	out.append_array([f.glass_y, f.cove_y])
	for k: float in COVE_ROWS[b.detail]:
		out.append(lerpf(f.cove_y, f.eaves(), sin(k * PI * 0.5)))
	return out


static func _walls(b: CarBody) -> void:
	var f := b.form
	var cols := b.cols
	var heights: Array[PackedFloat32Array] = []
	for c: Array in cols:
		heights.append(_heights(b, c[1]))
	var rows: Array = []
	for i in heights[0].size():
		var line := PackedVector3Array()
		for j in cols.size():
			line.append(f.wall(cols[j][0], heights[j][i]) if i > 0 else f.hull(cols[j][0], heights[j][0]))
		rows.append(line)
	var fine := b.detail <= Detail.NEAR
	var shield := f.s_of_lid(0.952, true) + 0.0001          # até onde vai o vidro da frente
	var rear := f.s_of_lid(0.81, false) - 0.0001
	var last := f.panes[f.panes.size() - 1].y
	var pane := Mat.GLASS if fine else Mat.PANE
	b.shell.grid(rows, func(i: int, j: int) -> int:
		var y := (heights[j][i] + heights[j][i + 1]) * 0.5
		var s := float(cols[j + 1][0])
		if s <= 1.0001:                                      # frente: para-brisa, colunas e a faixa do letreiro, pretas
			if y > f.cove_y:
				return CarShell.code(Mat.PAINT)
			if y > f.shield_y or s > shield or fine and (i == 0 or heights[j][i + 1] > f.shield_y - 0.001):
				return CarShell.code(Mat.TRIM)
			return CarShell.code(Mat.GLASS)
		s = float(cols[j][0])
		if s >= 1.9999:                                      # traseira: vidro menor, só na parte de cima
			var first := 2 if fine else 1
			if s >= rear and i >= first and y < f.shield_y:
				return CarShell.code(pane)
			return CarShell.code(Mat.PAINT)
		if y > f.glass_y:
			return CarShell.code(Mat.PAINT)
		var z := (float(cols[j][1]) + float(cols[j + 1][1])) * 0.5
		if fine and f.in_gate(z):
			return CarShell.code(_side_mat(b, z, y, i, heights[j][i + 1])) + CarShell.LEFT_ONLY
		if z > last:
			return CarShell.code(Mat.PAINT)
		return CarShell.code(_side_mat(b, z, y, i, heights[j][i + 1])), 0, Vector3.RIGHT, Vector2i(1, b._col_near(0.0)))


## Faixa das janelas: vidro, borracha e as colunas pretas entre um vidro e outro.
static func _side_mat(b: CarBody, z: float, _y: float, i: int, top: float) -> int:
	var f := b.form
	var fine := b.detail <= Detail.NEAR
	if b.detail == Detail.FAR:
		return Mat.PANE if z > f.panes[0].x else Mat.TRIM
	if fine and (i == 0 or top > f.glass_y - 0.001):
		return Mat.TRIM
	var edge := RUBBER if fine else 0.0
	for p in f.panes:
		if z > p.x + edge and z < p.y - edge:
			return Mat.GLASS if fine else Mat.PANE
	return Mat.TRIM


static func _roof(b: CarBody) -> void:
	var f := b.form
	var rows: Array = []
	var z0 := f.wall(0.0, f.eaves()).z
	var z1 := f.wall(3.0, f.eaves()).z
	for k: float in ROOF_ROWS[b.detail]:
		var line := PackedVector3Array()
		for c: Array in b.cols:
			var p := f.wall(c[0], f.eaves())
			var rise := f.roof_drop * (1.0 - pow(k, 2.5)) * smoothstep(0.0, 1.0, minf(p.z - z0, z1 - p.z))
			line.append(Vector3(p.x * k, p.y + rise, p.z))
		rows.append(line)
	b.shell.grid(rows, func(_i: int, _j: int) -> int: return CarShell.code(Mat.PAINT), 0, Vector3.UP, Vector2i(0, b._col_near(0.0)))


# ------------------------------------------------------------------ portas

## Batente de borracha e duas folhas de vidro no vão `g` (z da frente e de trás), só na direita.
static func _gate(b: CarBody, g: Vector2) -> void:
	var f := b.form
	var mb := b.shell.builder(CarShell.Part.BODY)
	var y0 := f.sill.at((g.x + g.y) * 0.5) + 0.012
	var y1 := f.glass_y
	var x := f.belt_x((g.x + g.y) * 0.5)
	var trim := CarShell.look(Mat.TRIM)
	for z: float in [g.x + 0.012, g.y - 0.012]:
		mb.add_box_xf(Transform3D(Basis.IDENTITY, Vector3(x - 0.05, (y0 + y1) * 0.5, z)), Vector3(0.09, y1 - y0, 0.024), trim)
	mb.add_box_xf(Transform3D(Basis.IDENTITY, Vector3(x - 0.055, y1 + 0.004, (g.x + g.y) * 0.5)), Vector3(0.1, 0.05, g.y - g.x), trim)
	mb.add_box_xf(Transform3D(Basis.IDENTITY, Vector3(x - 0.03, y0 - 0.012, (g.x + g.y) * 0.5)), Vector3(0.08, 0.03, g.y - g.x), CarShell.look(Mat.METAL))
	var mid := (g.x + g.y) * 0.5
	_leaf(mb, x - 0.03, y0 + 0.01, y1 - 0.03, g.x + 0.026, mid - 0.003, true, b.detail == Detail.HERO)
	_leaf(mb, x - 0.03, y0 + 0.01, y1 - 0.03, mid + 0.003, g.y - 0.026, false, b.detail == Detail.HERO)


## Folha da porta: moldura preta, vidro quase inteiro e a barra amarela por dentro. `front`: gira na borda da frente.
static func _leaf(to: MeshBuilder, x: float, y0: float, y1: float, z0: float, z1: float, front: bool, hero: bool) -> void:
	var mb := MeshBuilder.new()
	var uv2 := Vector2(0.0, Moves.LEAF_FRONT if front else Moves.LEAF_BACK)
	var trim := CarShell.look(Mat.TRIM)
	var rim := 0.05
	var zm := (z0 + z1) * 0.5
	var ym := (y0 + y1) * 0.5
	var foot := 0.28                                         # painel de baixo, contra pontapé
	for z: float in [z0 + rim * 0.5, z1 - rim * 0.5]:
		mb.add_box_xf(Transform3D(Basis.IDENTITY, Vector3(x, ym, z)), Vector3(LEAF, y1 - y0, rim), trim, uv2)
	mb.add_box_xf(Transform3D(Basis.IDENTITY, Vector3(x, y1 - rim * 0.5, zm)), Vector3(LEAF, rim, z1 - z0 - rim * 2.0), trim, uv2)
	mb.add_box_xf(Transform3D(Basis.IDENTITY, Vector3(x, y0 + foot * 0.5, zm)), Vector3(LEAF, foot, z1 - z0 - rim * 2.0), trim, uv2)
	mb.add_box_xf(Transform3D(Basis.IDENTITY, Vector3(x, (y0 + foot + y1 - rim) * 0.5, zm)),
		Vector3(0.012, y1 - rim - y0 - foot, z1 - z0 - rim * 2.0), CarShell.look(Mat.LENS), uv2)
	if hero:
		mb.add_tube(Vector3(x - 0.05, y0 + 0.5, zm), Vector3(x - 0.05, y1 - 0.45, zm), 0.014, 0.014, 6, CarShell.look(Mat.IN_POLE), uv2)
	mb.uvs.fill(Vector2(z0 if front else z1, x))
	to.append_builder(mb)


## De longe a porta é um remendo escuro sobre a lataria.
static func _flat_gate(b: CarBody, g: Vector2) -> void:
	var f := b.form
	var out := Vector3(float(CarTrim.LIFT[b.detail]), 0.0, 0.0)
	var y0 := f.sill.at(g.x) + 0.06
	var parts := 3 if b.detail == Detail.MID else 2
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	for k in parts + 1:                                      # a borda de cima acompanha a cintura, até o pé do vidro
		var z := lerpf(g.x + 0.04, g.y - 0.04, float(k) / parts)
		low.append(f.hull(f.s_at_z(z), y0) + out)
		high.append(f.wall(f.s_at_z(z), f.belt.at(z) + 0.02) + out)
	b.shell.grid([low, high], func(_i: int, _j: int) -> int: return CarShell.code(Mat.PANE), b.new_group(), Vector3.RIGHT, Vector2i.ZERO, false)


# ------------------------------------------------------------------ acabamentos

## Letreiros, número de ordem, espelhos de braço, caixas do teto e barras das janelas (campo "trim" do modelo).
static func trim(b: CarBody, t: Dictionary) -> void:
	var f := b.form
	var fine := b.detail <= Detail.NEAR
	var y := (f.shield_y + f.cove_y) * 0.5
	var nose := f.wall(0.0, y).z
	var stern := f.wall(3.0, y).z
	CarTrim.box(b, Transform3D(Basis.IDENTITY, Vector3(0, y, nose + 0.005)), Vector3(1.66, 0.25, 0.06), 0.0, Mat.TRIM)
	_print(b, Vector3(0, y, nose - 0.028), Vector3.FORWARD, Vector2(1.58, 0.232), Print.SIGN)
	_print(b, Vector3(0, y, stern + 0.012), Vector3.BACK, Vector2(0.46, 0.24), Print.LINE)
	if b.detail <= Detail.MID:
		var gate := f.gates[0]
		var z := gate.y + 0.72
		_print(b, Vector3(f.hull(f.s_at_z(z), y).x + 0.012, y, z), Vector3.RIGHT, Vector2(1.1, 0.162), Print.SIGN)
		for n: Array in t.get("numbers", []):               # [x ou z, y, largura, lado]
			var side := String(n[3])
			var size := Vector2(float(n[2]), float(n[2]) / 6.1)
			match side:
				"frente": _print(b, Vector3(n[0], n[1], f.hull(f.s_of_lid(0.5, true), n[1]).z - 0.02), Vector3.FORWARD, size, Print.NUMBER)
				"tras": _print(b, Vector3(n[0], n[1], f.hull(f.s_of_lid(0.5, false), n[1]).z + 0.02), Vector3.BACK, size, Print.NUMBER)
				_:
					for k: float in [1.0, -1.0]:
						_print(b, Vector3((f.side_x(n[1], n[0]) + 0.008) * k, n[1], n[0]), Vector3(k, 0, 0), size, Print.NUMBER)
	for p: Array in t.get("pods", []):                       # caixas do teto: [z, comprimento, largura, altura]
		CarTrim.box(b, Transform3D(Basis.IDENTITY, Vector3(0, f.roof_y(0.0, p[0]) + float(p[3]) * 0.5 - 0.03, p[0])), Vector3(p[2], p[3], p[1]), 0.07, Mat.PAINT)
	if b.detail <= Detail.MID and t.has("arms"):
		for side: float in [1.0, -1.0]:
			_arm_mirror(b, t.arms, side)
	if not fine:
		return
	for p in f.panes:                                        # caixilho: a parte de cima da janela corre
		var z := (p.x + p.y) * 0.5
		var h := lerpf(f.belt.at(z), f.glass_y, 0.66)
		var x := f.hull(f.s_at_z(z), h).x - 0.004
		for side: float in [1.0, -1.0]:
			if side > 0.0 and f.in_gate(z):
				continue
			CarTrim.box(b, Transform3D(Basis.IDENTITY, Vector3(x * side, h, z)), Vector3(0.022, 0.026, p.y - p.x - 0.01), 0.0, Mat.TRIM)
	for z: float in t.get("markers", []):
		var h := f.sill.at(z) + 0.2
		for side: float in [1.0, -1.0] if not f.in_gate(z) else [-1.0]:
			CarTrim.box(b, Transform3D(Basis.IDENTITY, Vector3((f.side_x(h, z) + 0.004) * side, h, z)), Vector3(0.018, 0.045, 0.1), 0.008, Mat.AMBER)


## O que os quadros impressos mostram: o letreiro inteiro, só o número da linha ou o número de ordem do carro.
enum Print { SIGN, LINE, NUMBER }

## Quadro impresso voltado para `n`. UV.x de 2 a 3 = letreiro da linha; de 4 a 5 = número de ordem (o de 0 a 1 é
## o da placa). O sombreador escolhe a linha e o número pela placa.
static func _print(b: CarBody, at: Vector3, n: Vector3, size: Vector2, what: int) -> void:
	var right := Vector3.UP.cross(n)
	var h := right * size.x * 0.5
	var v := Vector3.UP * size.y * 0.5
	var u0 := 4.0 if what == Print.NUMBER else 2.0
	var u1 := u0 + (0.26 if what == Print.LINE else 1.0)
	b.shell.builder(CarShell.Part.BODY).add_quad(at - h - v, at + h - v, at + h + v, at - h + v, n, Color(1, 1, 1, 0.7),
		Vector2(u0, 1), Vector2(u1, 1), Vector2(u1, 0), Vector2(u0, 0), Vector2(CarShell.Lamp.SIGN, 0.0))


## Espelho pendurado num braço que sai do canto da frente, por cima. `m` = [altura do braço, avanço, abertura].
static func _arm_mirror(b: CarBody, m: Array, side: float) -> void:
	var f := b.form
	var mb := b.shell.builder(CarShell.Part.BODY)
	var root := f.wall(0.62, float(m[0]))
	var tip := Vector3(f.width * 0.5 + float(m[2]), float(m[0]) - 0.06, f.z_front - float(m[1]))
	root.x *= side
	tip.x *= side
	var seg := 6 if b.detail <= Detail.NEAR else 3
	var bend := root.lerp(tip, 0.62) + Vector3(0, 0.07, -0.04)
	mb.add_tube(root, bend, 0.026, 0.024, seg, CarShell.look(Mat.TRIM))
	mb.add_tube(bend, tip, 0.024, 0.022, seg, CarShell.look(Mat.TRIM))
	var turn := Basis(Vector3.UP, -0.22 * side)
	CarTrim.box(b, Transform3D(turn, tip + Vector3(0, -0.24, 0.02)), Vector3(0.23, 0.44, 0.11), 0.045, Mat.TRIM, CarShell.Part.BODY, 1)
	if b.detail <= Detail.NEAR:
		CarTrim.box(b, Transform3D(turn, tip + turn * Vector3(0, -0.24, 0.076)), Vector3(0.185, 0.37, 0.01), 0.004, Mat.CHROME)
