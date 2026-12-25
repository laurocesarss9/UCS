class_name MotoBody
extends RefCounted
## Motocicleta em quatro peças: o quadro com motor, tanque, banco e rabeta (BODY); a mesa do garfo com guidão, painel e
## farol, que gira no eixo inclinado da direção (FORK); as canelas do garfo, que além de girar sobem com a roda (LEGS); e
## a balança de trás, que sobe e desce em volta do quadro (SWING). O descanso lateral (STAND) é a quinta. Só a moto
## dirigível as separa: na frota vai tudo numa malha só, e o sombreador vira a frente (CarShell.Moves.FORK) e recolhe o
## descanso de quem está rodando (Moves.STAND).
##
## As formas vêm de "form.moto" (data/vehicles/modelos.json): peças roliças são listas de seções, da frente para trás
## (SoftMesh.loft). Medidas em metros; frente em −Z, chão em y = 0.

const Mat := CarShell.Mat
const Part := CarShell.Part
const Moves := CarShell.Moves
const Detail := CarBody.Detail

const SIDES := [16, 10, 6, 4]                # lados das peças roliças, por nível
const PIPES := [10, 6, 4, 3]                 # e dos canos
const STEPS := [5, 3, 1, 1]                  # trechos entre dois pontos de um cano curvo
const SPRING := Color(0.62, 0.07, 0.05, CarShell.PLASTIC)
const GOLD := Color(0.56, 0.43, 0.2, CarShell.METAL)
const PLATE_W := 0.1                         # meia largura da placa

var model: Dictionary
var f: Dictionary                            # model.form.moto
var detail := Detail.HERO
var shell := CarShell.new()
var wheel_r := 0.32
var wheel_w := 0.11
var fine := true                             # de perto: peças pequenas
var hero := true

var _axle0 := 0.0
var _axle1 := 0.0
var _head := Vector3.ZERO                    # onde o eixo da direção cruza a mesa de cima
var _down := Vector3.DOWN                    # e para onde ele desce
var _lead := 0.0                             # quanto o garfo fica à frente dele


func _init(m: Dictionary, p_detail: int) -> void:
	model = m
	f = m.form.moto
	detail = p_detail as Detail
	fine = detail <= Detail.NEAR
	hero = detail == Detail.HERO
	shell.clear_glass = fine
	wheel_r = float(m.form.wheel[0])
	wheel_w = float(m.form.wheel[1])
	_axle0 = float(m.form.axles[0])
	_axle1 = float(m.form.axles[1])
	var rake := deg_to_rad(float(f.fork.rake))
	_head = Vector3(0.0, f.fork.head[0], f.fork.head[1])
	_down = Vector3(0.0, -cos(rake), -sin(rake))
	var foot := _head + _down * ((_head.y - wheel_r) / cos(rake))
	_lead = foot.z - _axle0


static func build(m: Dictionary, p_detail: int) -> MotoBody:
	var b := MotoBody.new(m, p_detail)
	b._frame()
	b._engine()
	b._bodywork()
	b._rear()
	b._swing()
	b._fork()
	b._controls()
	b._face()
	b._fender()
	b._stand()
	if m.has("trim"):
		b._kit(m.trim)
	return b


# ------------------------------------------------------------------ medidas

## Rodas: a da frente e a de trás.
func hubs() -> PackedVector3Array:
	return PackedVector3Array([Vector3(0.0, wheel_r, _axle0), Vector3(0.0, wheel_r, _axle1)])


func dims() -> Vector3:
	return Vector3(float(model.form.width), float(f.get("height", 1.15)), float(model.form.length))


## Onde cada peça que se mexe está presa, e em volta de que eixo: {peça: [ponto, eixo]}.
func joints() -> Dictionary:
	return {Part.FORK: [_head, -_down], Part.LEGS: [Vector3(0.0, wheel_r, _axle0), -_down], Part.SWING: [Util.vec3(f.swing[0]), Vector3.RIGHT],
		Part.STAND: [Util.vec3(f.stand[0]), Vector3.RIGHT]}


## Um ponto do garfo à altura `y`, de lado `x` (à frente do eixo da direção).
func on_fork(x: float, y: float) -> Vector3:
	var p := _head + _down * ((_head.y - y) / -_down.y)
	return Vector3(x, y, p.z - _lead)


## Punho de cada lado (o meio da manopla), com a direção reta.
func grip(side: float) -> Vector3:
	var pts: Array = f.bars
	var tip := Util.vec3(pts[pts.size() - 1])
	var before := Util.vec3(pts[pts.size() - 2])
	var at := tip + (before - tip).normalized() * 0.065
	return Vector3(at.x * side, at.y, at.z)


## O quadril de quem dirige.
func hip() -> Vector3:
	return Util.vec3(f.hip)


## Quem dirige, dentro da malha (aparece com FleetCar.DRIVER).
func crew(mb: MeshBuilder) -> void:
	CarPeople.rider(mb, hip(), grip(1.0) + Vector3(-0.02, 0.01, 0.02), Util.vec3(f.pegs[0]), float(f.get("lean", 0.16)), fine)


## Volumes convexos: o corpo estreito, o guidão e, se tiver, o baú.
func collision_hulls() -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	var half := float(model.form.length) * 0.5
	for side: float in [-1.0, 1.0]:
		for p: Array in [[0.1, 0.3, -half + 0.1], [0.1, 0.62, -half + 0.02], [0.25, 0.33, float(f.pegs[0][2])], [0.17, 0.86, -0.1], [0.16, 0.92, 0.5], [0.1, 0.3, half - 0.12],
				[0.12, 0.85, half - 0.02]]:
			low.append(Vector3(float(p[0]) * side, p[1], p[2]))
		var g := grip(side)
		for y: float in [-0.12, 0.05]:
			for z: float in [-0.1, 0.06]:
				high.append(g + Vector3(0.05 * side, y, z))
	out.append(low)
	out.append(high)
	if model.has("trim") and (model.trim as Dictionary).has("case"):
		var c: Array = model.trim.case
		var box := PackedVector3Array()
		for x: float in [-0.5, 0.5]:
			for y: float in [-0.5, 0.5]:
				for z: float in [-0.5, 0.5]:
					box.append(Vector3(float(c[2]) * x, float(c[0]) + float(c[3]) * y, float(c[1]) + float(c[4]) * z))
		out.append(box)
	return out


# ------------------------------------------------------------------ ferramentas

func _mb(part: int) -> MeshBuilder:
	return shell.builder(part if hero else Part.BODY)


## Canal de luz e movimento de uma peça.
func _uv2(part: int, mat: int) -> Vector2:
	var moves := Moves.NO
	if not hero:
		moves = Moves.FORK if part in [Part.FORK, Part.LEGS] else (Moves.STAND if part == Part.STAND else Moves.NO)
	return Vector2(CarShell.channel(mat).x, float(moves))


func _loft(part: int, rings: Array, mat: int, xf: Transform3D = Transform3D.IDENTITY, tint: Color = Color(0, 0, 0, -1)) -> void:
	SoftMesh.loft(_mb(part), xf, rings, SIDES[detail], CarShell.look(mat) if tint.a < 0.0 else tint, _uv2(part, mat))


func _pipe(part: int, pts: Array, r: float, mat: int, tint: Color = Color(0, 0, 0, -1), side: float = 1.0) -> void:
	var line := PackedVector3Array()
	for p: Variant in pts:
		var at: Vector3 = p if p is Vector3 else Util.vec3(p)
		line.append(Vector3(at.x * side, at.y, at.z))
	SoftMesh.pipe(_mb(part), Transform3D.IDENTITY, SoftMesh.curve(line, STEPS[detail]), PackedFloat32Array([r]), PIPES[detail],
		CarShell.look(mat) if tint.a < 0.0 else tint, _uv2(part, mat))


## O mesmo cano dos dois lados.
func _pair(part: int, pts: Array, r: float, mat: int, tint: Color = Color(0, 0, 0, -1)) -> void:
	for side: float in [1.0, -1.0]:
		_pipe(part, pts, r, mat, tint, side)


func _box(part: int, at: Vector3, size: Vector3, radius: float, mat: int, turn: Vector3 = Vector3.ZERO, tint: Color = Color(0, 0, 0, -1)) -> void:
	var col := CarShell.look(mat) if tint.a < 0.0 else tint
	var xf := Transform3D(Basis.from_euler(turn), at)
	if fine and radius > 0.0:
		_mb(part).add_rounded_box(xf, size, radius, col, 2 if hero else 1, _uv2(part, mat))
	else:
		_mb(part).add_box_xf(xf, size, col, _uv2(part, mat))


func _boxes(part: int, at: Vector3, size: Vector3, radius: float, mat: int, turn: Vector3 = Vector3.ZERO, tint: Color = Color(0, 0, 0, -1)) -> void:
	for side: float in [1.0, -1.0]:
		var m := int(CarShell.MIRROR_MAT.get(mat, mat)) if side < 0.0 else mat
		_box(part, Vector3(at.x * side, at.y, at.z), size, radius, m, Vector3(turn.x, turn.y * side, turn.z * side), tint)


## Disco com a face virada para `n`.
func _disc(part: int, at: Vector3, n: Vector3, r: float, thick: float, mat: int, tint: Color = Color(0, 0, 0, -1)) -> void:
	var y := n.normalized()
	var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.FORWARD).normalized()
	var xf := Transform3D(Basis(x, y, x.cross(y)), at)
	_mb(part).add_lathe(xf, [Vector2(r, -thick), Vector2(r, 0.0), Vector2(r * 0.92, thick * 0.25), Vector2(0.0, thick * 0.3)], SIDES[detail],
		CarShell.look(mat) if tint.a < 0.0 else tint, _uv2(part, mat))


## Chapa fina espelhada: `rows` na metade direita.
func _sheets(part: int, rows: Array, out: Vector3, mat: int, inside: int = Mat.TRIM) -> void:
	for side: float in [1.0, -1.0]:
		var list: Array[PackedVector3Array] = []
		for r: Array in rows:
			var line := PackedVector3Array()
			for p: Variant in r:
				var at := Util.vec3(p)
				line.append(Vector3(at.x * side, at.y, at.z))
			list.append(SoftMesh.curve(line, STEPS[detail]))
		SoftMesh.sheet(_mb(part), Transform3D.IDENTITY, list, Vector3(out.x * side, out.y, out.z), 0.006, CarShell.look(mat), CarShell.look(inside), _uv2(part, mat))


# ------------------------------------------------------------------ quadro e motor

func _frame() -> void:
	if detail >= Detail.FAR:
		return
	var g: Dictionary = f.frame
	for p: Array in g.get("pipes", []):
		_pipe(Part.BODY, p.slice(1), float(p[0]), Mat.TRIM)
	for p: Array in g.get("pairs", []):
		_pair(Part.BODY, p.slice(1), float(p[0]), Mat.TRIM)
	if detail > Detail.NEAR:
		return
	for i in (f.pegs as Array).size():                       # pedaleiras: as de quem dirige e as da garupa
		var at := Util.vec3(f.pegs[i])
		_pair(Part.BODY, [[0.1, at.y + 0.015, at.z - 0.02], [at.x - 0.09, at.y, at.z]], 0.009, Mat.METAL)
		_pair(Part.BODY, [[at.x - 0.09, at.y, at.z], [at.x + 0.02, at.y, at.z]], 0.014, Mat.RUBBER)


func _engine() -> void:
	var e: Dictionary = f.engine
	for b: Array in e.boxes:                                 # [x, y, z, largura, altura, comprimento, raio, tom (0 escuro, 1 claro), inclinação]
		var tone := Color(0.13, 0.13, 0.135, CarShell.METAL).lerp(Color(0.5, 0.5, 0.51, CarShell.METAL), float(b[7]))
		_box(Part.BODY, Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]), float(b[6]), Mat.METAL, Vector3(deg_to_rad(float(b[8]) if b.size() > 8 else 0.0), 0, 0), tone)
	if not fine:
		return
	for c: Array in e.get("covers", []):                     # tampas redondas: [x, y, z, raio]
		_disc(Part.BODY, Vector3(c[0], c[1], c[2]), Vector3(signf(float(c[0])), 0, 0), float(c[3]), 0.03, Mat.METAL, Color(0.3, 0.3, 0.31, CarShell.METAL))
		if hero:
			_disc(Part.BODY, Vector3(float(c[0]) + signf(float(c[0])) * 0.01, c[1], c[2]), Vector3(signf(float(c[0])), 0, 0), float(c[3]) * 0.55, 0.012, Mat.METAL,
				Color(0.2, 0.2, 0.21, CarShell.METAL))
	var v: Array = e.fins                                    # aletas: [y de baixo, y de cima, z, largura, comprimento, quantas, inclinação]
	var count := int(v[5]) if hero else int(v[5]) / 2
	var tilt := deg_to_rad(float(v[6]))
	for i in count:
		var y := lerpf(float(v[0]), float(v[1]), (i + 0.5) / count)
		_box(Part.BODY, Vector3(0, y, float(v[2]) - (y - float(v[0])) * tan(-tilt)), Vector3(v[3], 0.007 if hero else 0.012, v[4]), 0.0, Mat.METAL, Vector3(tilt, 0, 0),
			Color(0.24, 0.24, 0.25, CarShell.METAL))


# ------------------------------------------------------------------ tanque, banco e rabeta

func _bodywork() -> void:
	_loft(Part.BODY, f.tank, Mat.PAINT)
	_loft(Part.BODY, f.seat, Mat.FABRIC, Transform3D.IDENTITY, Color(0.045, 0.045, 0.05, CarShell.FABRIC))
	_loft(Part.BODY, f.tail, Mat.PAINT)
	if f.has("cover"):                                       # tampas laterais, de plástico, por baixo do banco
		_loft(Part.BODY, f.cover, Mat.TRIM)
	if detail <= Detail.MID:
		for s: Dictionary in f.get("shrouds", []):
			_sheets(Part.BODY, s.rows, Util.vec3(s.get("out", [1, 0.1, -0.1])), CarShell.mat_named(String(s.get("mat", "PAINT"))))
	if fine:
		var cap: Array = f.cap
		_disc(Part.BODY, Vector3(0, cap[0], cap[1]), Vector3(0, 1, 0.12), 0.032, 0.014, Mat.CHROME)


func _rear() -> void:
	var r: Dictionary = f.rear
	var at := Util.vec3(r.lamp)
	_box(Part.BODY, at, Vector3(0.13, 0.055, 0.05), 0.018, Mat.STOP if not fine else Mat.TAIL_LENS)
	if fine:
		_box(Part.BODY, at + Vector3(0, 0.008, 0.012), Vector3(0.105, 0.018, 0.03), 0.004, Mat.STOP)
		_box(Part.BODY, at + Vector3(0, -0.014, 0.012), Vector3(0.105, 0.01, 0.03), 0.003, Mat.TAIL)
	if detail <= Detail.MID:                                 # para-lama de trás, com a placa
		var line: Array = r.fender
		var rows: Array[PackedVector3Array] = []
		for p: Array in line:                                # [y, z, meia largura]
			rows.append(PackedVector3Array([Vector3(-float(p[2]), float(p[0]) - 0.02, p[1]), Vector3(-float(p[2]) * 0.6, p[0], p[1]), Vector3(float(p[2]) * 0.6, p[0], p[1]),
				Vector3(float(p[2]), float(p[0]) - 0.02, p[1])]))
		SoftMesh.sheet(_mb(Part.BODY), Transform3D.IDENTITY, rows, Vector3(0, 1, 0.6), 0.006, CarShell.look(Mat.TRIM), CarShell.look(Mat.DARK), Vector2.ZERO)
		_plate(Util.vec3(r.plate), float(r.get("plate_tilt", 24.0)))
	if fine:
		var t := Util.vec3(r.turn)
		_pair(Part.BODY, [[t.x - 0.1, t.y, t.z], [t.x - 0.02, t.y, t.z]], 0.007, Mat.TRIM)
		_boxes(Part.BODY, t, Vector3(0.055, 0.034, 0.04), 0.014, Mat.TURN_R)
		if r.has("rack"):
			_pair(Part.BODY, r.rack, 0.011, Mat.TRIM)


## Placa de moto: os três primeiros sinais em cima e os outros embaixo, tirados da mesma arte das placas dos carros.
func _plate(at: Vector3, tilt: float) -> void:
	var n := Vector3(0, -sin(deg_to_rad(tilt)), cos(deg_to_rad(tilt)))
	var up := n.cross(Vector3.RIGHT).normalized()
	var mb := _mb(Part.BODY)
	var h := 0.082
	if fine:
		mb.add_box_xf(Transform3D(Basis(Vector3.RIGHT, up, n), at - n * 0.006), Vector3(PLATE_W * 2.0 + 0.014, h * 2.0 + 0.014, 0.008), CarShell.look(Mat.TRIM))
	var col := Color(0.93, 0.93, 0.92, 0.7)
	var uv2 := Vector2(CarShell.Lamp.SIGN, 0.0)
	var rows := [[0.62, 1.0, 0.0, 1.0, 0.0, 0.24], [-0.14, 0.62, 0.03, 0.46, 0.27, 0.95], [-1.0, -0.14, 0.45, 0.98, 0.27, 0.95]]     # altura (de −1 a 1) e recorte da arte
	for r: Array in rows:
		var a := at + up * h * float(r[0])
		var b := at + up * h * float(r[1])
		var x := Vector3.RIGHT * PLATE_W
		mb.add_quad(a - x, a + x, b + x, b - x, n, col, Vector2(r[2], r[5]), Vector2(r[3], r[5]), Vector2(r[3], r[4]), Vector2(r[2], r[4]), uv2)


## Balança, corrente, amortecedor e a capa da corrente.
func _swing() -> void:
	if detail >= Detail.FAR:
		return
	var from := Util.vec3(f.swing[0])
	var to := Vector3(0.0, wheel_r, _axle1)
	var x0 := float(f.swing[1])
	var x1 := wheel_w * 0.5 + 0.045
	_pair(Part.SWING, [Vector3(x0, from.y, from.z), Vector3(x1, lerpf(from.y, to.y, 0.55), lerpf(from.z, to.z, 0.55)), Vector3(x1, to.y, to.z + 0.03)], 0.02, Mat.METAL,
		Color(0.2, 0.2, 0.21, CarShell.METAL))
	if not fine:
		return
	_pipe(Part.SWING, [Vector3(-x1 - 0.02, to.y, to.z), Vector3(x1 + 0.02, to.y, to.z)], 0.012, Mat.METAL)
	var x := -x1 + 0.012                                     # corrente, à esquerda
	var chain := Color(0.16, 0.15, 0.14, CarShell.METAL)
	for k: float in [1.0, -1.0]:
		_pipe(Part.SWING, [Vector3(x, from.y + 0.035 * k, from.z - 0.02), Vector3(x, to.y + 0.07 * k, to.z)], 0.0055, Mat.METAL, chain)
	_disc(Part.SWING, Vector3(x + 0.004, to.y, to.z), Vector3.LEFT, 0.078, 0.004, Mat.METAL, chain)
	var s: Array = f.shock                                   # [x, ponta de cima, ponta de baixo, raio]
	var a := Util.vec3(s[1])
	var b := Util.vec3(s[2])
	for side: float in [1.0, -1.0] if float(s[0]) > 0.0 else [0.0]:
		var top := Vector3(float(s[0]) * side, a.y, a.z)
		var low := Vector3(float(s[0]) * side, b.y, b.z)
		_pipe(Part.BODY, [top, low], float(s[3]) * 0.45, Mat.CHROME)
		if hero:
			var coil: Array = []
			for i in 41:
				var t := i / 40.0
				var turn := t * TAU * 6.0
				coil.append(top.lerp(low, lerpf(0.12, 0.86, t)) + Vector3(cos(turn), 0, sin(turn)) * float(s[3]))
			var line := PackedVector3Array()
			for p: Vector3 in coil:
				line.append(p)
			SoftMesh.pipe(_mb(Part.BODY), Transform3D.IDENTITY, line, PackedFloat32Array([0.006]), 5, SPRING)
		else:
			_pipe(Part.BODY, [top.lerp(low, 0.12), top.lerp(low, 0.86)], float(s[3]), Mat.TRIM, SPRING)


# ------------------------------------------------------------------ frente

func _fork() -> void:
	var g: Dictionary = f.fork
	var x := float(g.spread)
	var split := float(g.get("split", 0.62))                 # onde o tubo entra na canela
	var top := float(g.head[0])
	if detail >= Detail.FAR:
		_pipe(Part.FORK, [on_fork(0.0, top), on_fork(0.0, wheel_r)], 0.05, Mat.METAL)
		return
	_pair(Part.FORK, [on_fork(x, top + 0.01), on_fork(x, split - 0.12)], float(g.tube), Mat.CHROME)
	_pair(Part.LEGS, [on_fork(x, split), on_fork(x, wheel_r + 0.04), on_fork(x, wheel_r - 0.025)], float(g.leg), Mat.METAL, GOLD if bool(g.get("gold", false)) else Color(0.12, 0.12, 0.125, CarShell.METAL))
	if not fine:
		return
	var tilt := -deg_to_rad(float(g.rake))
	for y: float in g.clamps:
		_box(Part.FORK, on_fork(0.0, y) + Vector3(0, 0, _lead * 0.4), Vector3(x * 2.0 + 0.07, 0.034, 0.085), 0.014, Mat.TRIM, Vector3(tilt, 0, 0))
	_pipe(Part.LEGS, [Vector3(-x - 0.02, wheel_r, _axle0), Vector3(x + 0.02, wheel_r, _axle0)], 0.011, Mat.METAL)
	_box(Part.LEGS, on_fork(-x + 0.012, wheel_r + 0.1) + Vector3(0, 0, 0.045), Vector3(0.045, 0.085, 0.05), 0.012, Mat.TRIM, Vector3(tilt, 0, 0))       # pinça do freio
	if bool(g.get("boots", false)):                          # sanfonas de borracha
		_pair(Part.FORK, [on_fork(x, split + 0.17), on_fork(x, split)], float(g.leg) * 1.05, Mat.RUBBER)


## Guidão, manoplas, manetes, protetores e retrovisores.
func _controls() -> void:
	var pts: Array = f.bars
	if detail >= Detail.FAR:
		_pipe(Part.FORK, [Vector3(-grip(1.0).x, grip(1.0).y, grip(1.0).z), grip(1.0)], 0.02, Mat.TRIM)
		return
	var line: Array = []
	for i in range(pts.size() - 1, 0, -1):
		var p := Util.vec3(pts[i])
		line.append(Vector3(-p.x, p.y, p.z))
	for p: Array in pts:
		line.append(Util.vec3(p))
	_pipe(Part.FORK, line, 0.0115, Mat.TRIM if not bool(f.get("bright_bars", false)) else Mat.CHROME)
	var tip := Util.vec3(pts[pts.size() - 1])
	var along := (Util.vec3(pts[pts.size() - 2]) - tip).normalized()
	_pair(Part.FORK, [tip - along * 0.004, tip + along * 0.125], 0.0185, Mat.RUBBER)
	if fine:
		_pair(Part.FORK, [tip - along * 0.02, tip - along * 0.003], 0.016, Mat.METAL)
		_boxes(Part.FORK, tip + along * 0.165 + Vector3(0, 0.0, -0.004), Vector3(0.05, 0.036, 0.042), 0.012, Mat.TRIM)
		var lever := tip + along * 0.15 + Vector3(0, -0.004, -0.03)
		_pair(Part.FORK, [lever, lever - along * 0.06 + Vector3(0, -0.002, -0.022), tip + along * 0.0 + Vector3(0, -0.004, -0.052)], 0.0058, Mat.METAL, Color(0.45, 0.45, 0.46, CarShell.METAL))
	if detail <= Detail.MID and f.has("guards"):
		_sheets(Part.FORK, f.guards, Vector3(0.1, 0, -1), CarShell.mat_named(String(f.get("guard_mat", "PAINT"))))
	if detail <= Detail.MID and f.has("mirror"):             # [pé, cotovelo, centro do espelho, largura, altura]
		var m: Array = f.mirror
		_pair(Part.FORK, [m[0], m[1], m[2]], 0.0065, Mat.TRIM)
		var c := Util.vec3(m[2])
		_boxes(Part.FORK, c, Vector3(m[3], m[4], 0.026), 0.012, Mat.TRIM, Vector3(0.05, -0.16, 0))
		if fine:
			_boxes(Part.FORK, c + Vector3(0, 0, 0.0135), Vector3(float(m[3]) - 0.018, float(m[4]) - 0.018, 0.004), 0.0015, Mat.CHROME, Vector3(0.05, -0.16, 0))


## Farol, carenagem dele, painel, para-brisa e setas da frente.
func _face() -> void:
	var l: Dictionary = f.lamp
	_loft(Part.FORK, l.shell, CarShell.mat_named(String(l.get("mat", "PAINT"))))
	var at := Util.vec3(l.at)
	var size: Array = l.size
	if fine:
		var rim: Array = [[at.z + 0.02, at.y, float(size[0]) + 0.012, float(size[1]) + 0.012, l.get("n", 2.6)], [at.z - 0.004, at.y, float(size[0]) + 0.012, float(size[1]) + 0.012, l.get("n", 2.6)],
			[at.z - 0.004, at.y, 0.0, 0.0, 2.0]]
		_loft(Part.FORK, rim, Mat.TRIM)
	var lens: Array = [[at.z + 0.01, at.y, size[0], size[1], l.get("n", 2.6)], [at.z - 0.012, at.y, float(size[0]) * 0.94, float(size[1]) * 0.94, l.get("n", 2.6)],
		[at.z - 0.02, at.y, float(size[0]) * 0.6, float(size[1]) * 0.6, 2.2], [at.z - 0.022, at.y, 0.0, 0.0, 2.0]]
	_loft(Part.FORK, lens, Mat.HEAD)
	if fine and l.has("day"):                                # fio de luz do dia, por baixo do farol
		_box(Part.FORK, at + Vector3(0, -float(size[1]) - 0.02, 0.0), Vector3(float(size[0]) * 1.3, 0.01, 0.02), 0.0, Mat.DAY)
	if fine:
		var d: Array = f.dash                                # [y, z, largura, altura, inclinação]
		var turn := Vector3(-deg_to_rad(float(d[4])), 0, 0)
		var c := Vector3(0, d[0], d[1])
		_box(Part.FORK, c, Vector3(float(d[2]) + 0.03, float(d[3]) + 0.03, 0.05), 0.016, Mat.TRIM, turn)
		var bs := Basis.from_euler(turn)
		var mb := _mb(Part.FORK)
		var o := c + bs.z * 0.0262
		var x := bs.x * float(d[2]) * 0.5
		var y := bs.y * float(d[3]) * 0.5
		mb.add_quad(o - x - y, o + x - y, o + x + y, o - x + y, bs.z, CarShell.look(Mat.DASH), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), _uv2(Part.FORK, Mat.DASH))
		var t := Util.vec3(f.turn)
		_pair(Part.FORK, [[t.x - 0.1, t.y, t.z], [t.x - 0.02, t.y, t.z]], 0.007, Mat.TRIM)
		_boxes(Part.FORK, t, Vector3(0.055, 0.034, 0.04), 0.014, Mat.TURN_R)
	if fine and f.has("screen"):                             # linhas de baixo para cima: [y, z, meia largura, recuo das pontas]; de longe não se vê
		var rows: Array[PackedVector3Array] = []
		for r: Array in f.screen:
			var line := PackedVector3Array()
			for k: float in ([-1.0, -0.66, -0.3, 0.0, 0.3, 0.66, 1.0] if hero else [-1.0, -0.5, 0.0, 0.5, 1.0]):
				line.append(Vector3(k * float(r[2]), r[0], float(r[1]) + k * k * float(r[3])))
			rows.append(line)
		var clear := shell.builder(Part.FORK if hero else Part.BODY, true)
		SoftMesh.sheet(clear, Transform3D.IDENTITY, rows, Vector3(0, 0.4, -1), 0.003, CarShell.look(Mat.GLASS), CarShell.look(Mat.GLASS), _uv2(Part.FORK, Mat.GLASS))


## Para-lama da frente: alto, em bico ("bico"), preso à mesa; ou baixo, abraçado à roda ("arco"), que sobe com ela.
func _fender() -> void:
	if f.has("beak"):
		var rows: Array[PackedVector3Array] = []
		for p: Array in f.beak:                              # [y, z, meia largura]
			var w := float(p[2])
			rows.append(PackedVector3Array([Vector3(-w, float(p[0]) - 0.022, p[1]), Vector3(-w * 0.72, p[0], p[1]), Vector3(0, float(p[0]) + 0.012, p[1]), Vector3(w * 0.72, p[0], p[1]),
				Vector3(w, float(p[0]) - 0.022, p[1])]))
		SoftMesh.sheet(_mb(Part.FORK), Transform3D.IDENTITY, rows, Vector3.UP, 0.005, CarShell.look(Mat.PAINT), CarShell.look(Mat.TRIM), _uv2(Part.FORK, Mat.PAINT))
	if f.has("arc") and detail <= Detail.MID:
		var a: Array = f.arc                                 # [folga, ângulo da frente, ângulo de trás, meia largura]
		var steps: int = [12, 7, 4, 2][detail]
		var rows: Array[PackedVector3Array] = []
		for i in steps + 1:
			var t := deg_to_rad(lerpf(float(a[1]), float(a[2]), float(i) / steps))        # 0 = em cima, positivo para trás
			var out := Vector3(0, cos(t), sin(t))
			var c := Vector3(0, wheel_r, _axle0)
			var line := PackedVector3Array()
			for k: Array in [[-1.0, -0.045], [-0.86, -0.008], [0.0, 0.006], [0.86, -0.008], [1.0, -0.045]]:
				line.append(c + out * (wheel_r + float(a[0]) + float(k[1])) + Vector3(float(k[0]) * float(a[3]), 0, 0))
			rows.append(line)
		SoftMesh.sheet(_mb(Part.LEGS), Transform3D.IDENTITY, rows, Vector3.UP, 0.005, CarShell.look(Mat.PAINT if not bool(f.get("arc_dark", false)) else Mat.TRIM), CarShell.look(Mat.TRIM),
			_uv2(Part.LEGS, Mat.PAINT))


## Descanso lateral, aberto: [eixo, pé no chão com a moto deitada sobre ele].
func _stand() -> void:
	if detail > Detail.MID:
		return
	var a := Util.vec3(f.stand[0])
	var b := Util.vec3(f.stand[1])
	_pipe(Part.STAND, [a, b], 0.0125, Mat.METAL, Color(0.2, 0.2, 0.21, CarShell.METAL))
	_box(Part.STAND, b + Vector3(-0.012, -0.004, 0.0), Vector3(0.05, 0.012, 0.04), 0.0, Mat.METAL, Vector3(0, 0, 0.19), Color(0.2, 0.2, 0.21, CarShell.METAL))


# ------------------------------------------------------------------ equipamento

## Escapamento, protetores, bauleto, mastro da sirene e o que mais o modelo levar.
func _kit(t: Dictionary) -> void:
	if t.has("exhaust") and detail <= Detail.MID:
		var x: Dictionary = t.exhaust
		_pipe(Part.BODY, x.pipe, float(x.get("r", 0.019)), Mat.METAL, Color(0.36, 0.33, 0.3, CarShell.METAL))
		var a := Util.vec3(x.can[0])
		var b := Util.vec3(x.can[1])
		var r0 := float(x.can[2])
		var r1 := float(x.can[3])
		var pts := PackedVector3Array([a - (b - a).normalized() * 0.05, a, b, b + (b - a).normalized() * 0.03])
		SoftMesh.pipe(_mb(Part.BODY), Transform3D.IDENTITY, pts, PackedFloat32Array([r0 * 0.5, r0, r1, r1 * 0.72]), SIDES[detail],
			Color(0.15, 0.15, 0.155, CarShell.METAL) if not bool(x.get("chrome", false)) else CarShell.look(Mat.CHROME))
		if hero:
			var way := (b - a).normalized()
			_disc(Part.BODY, b + way * 0.031, way, r1 * 0.4, 0.004, Mat.DARK)
		if fine and x.has("guard"):                          # chapa contra o calor
			_sheets_one(x.guard, Vector3(1, 0, 0), Mat.METAL)
	if t.has("case"):                                        # bauleto: [y, z, largura, altura, comprimento]
		var c: Array = t.case
		_box(Part.BODY, Vector3(0, c[0], c[1]), Vector3(c[2], c[3], c[4]), 0.05, CarShell.mat_named(String(t.get("case_mat", "TRIM"))))
		if fine:
			_box(Part.BODY, Vector3(0, float(c[0]) + float(c[3]) * 0.12, c[1]), Vector3(float(c[2]) + 0.008, 0.012, float(c[4]) + 0.008), 0.0, Mat.DARK)
			_box(Part.BODY, Vector3(0, float(c[0]) - float(c[3]) * 0.1, float(c[1]) + float(c[4]) * 0.5), Vector3(0.09, 0.05, 0.016), 0.006, Mat.TRIM)
	if t.has("bags"):                                        # alforjes rígidos: [x, y, z, largura, altura, comprimento]
		var c: Array = t.bags
		_boxes(Part.BODY, Vector3(c[0], c[1], c[2]), Vector3(c[3], c[4], c[5]), 0.045, CarShell.mat_named(String(t.get("case_mat", "TRIM"))))
	if t.has("mast"):                                        # mastro com o sinalizador: [x, y do pé, z, altura]
		var m: Array = t.mast
		var top := Vector3(m[0], float(m[1]) + float(m[3]), m[2])
		_pipe(Part.BODY, [Vector3(m[0], m[1], m[2]), top], 0.011, Mat.TRIM)
		_lamp_pot(top, 0.036, Mat.SIREN_B)
	if t.has("strobes"):                                     # dois faroletes na frente, vermelho e azul
		var s := Util.vec3(t.strobes)
		_box(Part.FORK, s, Vector3(0.075, 0.05, 0.035), 0.014, Mat.SIREN_A)
		_box(Part.FORK, Vector3(-s.x, s.y, s.z), Vector3(0.075, 0.05, 0.035), 0.014, Mat.SIREN_B)
	if t.has("crash") and fine:                              # barra de proteção das pernas
		_pair(Part.BODY, t.crash, 0.0145, Mat.TRIM)


func _lamp_pot(at: Vector3, r: float, mat: int) -> void:
	var seg: int = SIDES[detail]
	_mb(Part.BODY).add_lathe(Transform3D(Basis.IDENTITY, at), [Vector2(r, 0.018), Vector2(r, -0.004), Vector2(0.0, -0.004)], seg, CarShell.look(Mat.TRIM))
	SoftMesh.turn(_mb(Part.BODY), Transform3D(Basis.IDENTITY, at), [Vector2(r * 0.92, 0.012), Vector2(r * 0.92, 0.07), Vector2(r * 0.6, 0.095), Vector2(0.0, 0.1)], seg, CarShell.look(mat), CarShell.channel(mat))


## Uma chapa só, na direita.
func _sheets_one(rows: Array, out: Vector3, mat: int) -> void:
	var list: Array[PackedVector3Array] = []
	for r: Array in rows:
		var line := PackedVector3Array()
		for p: Variant in r:
			line.append(Util.vec3(p))
		list.append(SoftMesh.curve(line, STEPS[detail]))
	SoftMesh.sheet(_mb(Part.BODY), Transform3D.IDENTITY, list, out, 0.004, CarShell.look(mat), CarShell.look(Mat.DARK), Vector2.ZERO)
