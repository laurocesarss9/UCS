class_name MotoHelmet
extends RefCounted
## Capacete fechado de motociclista: casco liso, queixeira, viseira escura com a borracha em volta, entradas de ar e a
## forração por baixo. Cobre a cabeça inteira: quem o veste não mostra rosto nem cabelo. Preso ao osso Head, nas
## medidas de FaceSculpt (metros a partir do meio dos olhos).

const MID := 0.016                     # altura do meio do casco
const UP := 0.15                       # do meio ao alto...
const DOWN := 0.21                     # ... e até onde ele se fecharia, embaixo
const SIDE := 0.126
const FRONT := 0.148
const BACK := 0.142
const ROUND := 2.4                     # 2 é uma elipse; mais, um casco mais cheio
const JAW := 0.024                     # quanto a queixeira avança
const EDGE := Vector2(-0.13, -0.106)   # a borda de baixo, na queixeira e na nuca
const VISOR := Vector3(0.007, 0.047, 1.2)       # altura do meio da viseira, meia altura e até que ângulo ela vai (rad)
const RUBBER := Color(0.035, 0.035, 0.04, HumanoidMesh.K_LEATHER)
const GLASS := Color(0.018, 0.022, 0.03, HumanoidMesh.K_EYE)
const FELT := Color(0.09, 0.09, 0.1, HumanoidMesh.K_FABRIC)
const NAVY := "#1E3A7A"                # a faixa e o fio da moto do Grupamento Carcará
const ORANGE := "#E08A24"
const POLICE := "#EEEFED"
## Faixas do casco, do meio até a borda (fração): onde cada cor termina. As linhas repetidas dão o corte seco entre elas.
const BANDS := [0.3, 0.58, 0.635, 1.0]


static var _props: Dictionary = {}     # cores → malha


## O capacete fora da cabeça, na mão ou em cima do banco. A origem do nó é o meio do casco.
static func prop(col: Array[Color]) -> Node3D:
	var key := str(col)
	if not _props.has(key):
		var w := HumanoidMesh.W.new()
		build(w, col[0], col[1], col[2], FaceSculpt.HERO)
		# vazio por dentro: o fundo da forração
		w.ellipsoid(FaceSculpt.C + Vector3(0.0, -0.05, 0.008), Vector3(0.08, 0.035, 0.08), FELT.darkened(0.4), HumanoidMesh._w(HumanoidMesh.HEAD), Basis.IDENTITY, true)
		_props[key] = HumanoidMesh._commit(w)
	var out := Node3D.new()
	out.name = "Capacete"
	var mi := MeshInstance3D.new()
	mi.mesh = _props[key]
	mi.position = -FaceSculpt.C - Vector3(0.0, MID, 0.0)
	mi.visibility_range_end = 60.0
	out.add_child(mi)
	return out


## Cores do capacete de alguém: casco, faixa e fio.
static func colors(a: Dictionary) -> Array[Color]:
	var shell := HumanoidMesh._c(a.get("helmet_color", POLICE), HumanoidMesh.K_LEATHER)
	if String(a.get("outfit", "")) == "tactical":
		return [shell, HumanoidMesh._c(NAVY, HumanoidMesh.K_LEATHER), HumanoidMesh._c(ORANGE, HumanoidMesh.K_LEATHER)]
	var band := Color(shell.r * 0.62, shell.g * 0.62, shell.b * 0.62, shell.a)
	return [shell, band, band]


static func build(w: HumanoidMesh.W, shell: Color, band: Color, line: Color, lod: int) -> void:
	var fine := lod == FaceSculpt.HERO
	_shell(w, shell, band, line, 44 if fine else 26, 9 if fine else 5)
	_visor(w, 22 if fine else 12, 7 if fine else 4)
	_lining(w, 36 if fine else 20)
	var wt := HumanoidMesh._w(HumanoidMesh.HEAD)
	var dark := Color(shell.r * 0.45, shell.g * 0.45, shell.b * 0.45, shell.a)
	for side: float in [-1.0, 1.0]:
		# o eixo da viseira
		var hub := at(VISOR.x, side * (VISOR.z + 0.12), 0.0)
		w.ellipsoid(hub, Vector3(0.007, 0.019, 0.019), RUBBER, wt, Basis.IDENTITY, not fine)
		if fine:
			w.ellipsoid(hub + Vector3(side * 0.004, 0, 0), Vector3(0.005, 0.0085, 0.0085), dark, wt, Basis.IDENTITY, true)
			w.ellipsoid(at(0.118, side * 0.42, 0.0), Vector3(0.012, 0.0045, 0.022), dark, wt, Basis(Vector3.RIGHT, 0.5), true)
	if fine:
		for side: float in [-1.0, 1.0]:
			w.ellipsoid(at(-0.088, side * 0.16, 0.0), Vector3(0.017, 0.0055, 0.004), RUBBER, wt, Basis(Vector3.UP, -side * 0.12), true)


## Ponto do casco à altura `y`, no ângulo `ph` (0 na frente), `off` metros para fora.
static func at(y: float, ph: float, off: float) -> Vector3:
	var v := (y - MID) / (UP if y > MID else DOWN)
	var r := pow(maxf(1.0 - pow(absf(v), ROUND), 0.0), 1.0 / ROUND)
	var c := cos(ph)
	var jaw := smoothstep(-0.01, -0.07, y)
	var depth := FRONT if c > 0.0 else BACK
	var p := Vector3(SIDE * sin(ph) * r * (1.0 - 0.06 * jaw), y, -depth * c * r - JAW * jaw * smoothstep(0.15, 0.95, c))
	if off != 0.0:
		p += Vector3(p.x / (SIDE * SIDE), (y - MID) / (UP * UP) * 0.7, p.z / (depth * depth)).normalized() * off
	return FaceSculpt.C + p


static func _edge(ph: float) -> float:
	return lerpf(EDGE.y, EDGE.x, smoothstep(-0.5, 0.8, cos(ph)))


static func _shell(w: HumanoidMesh.W, shell: Color, band: Color, line: Color, cols: int, rows: int) -> void:
	var pts: Array = []
	var tints: Array = []
	var wts: Array = []
	var wrow: Array = []
	for j in cols:
		wrow.append(HumanoidMesh._w(HumanoidMesh.HEAD))
	var add := func(level: Callable, col: Color) -> void:
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		for j in cols:
			var ph := -PI + TAU * j / cols
			row.append(at(level.call(ph), ph, 0.0))
			crow.append(col)
		pts.append(row)
		tints.append(crow)
		wts.append(wrow)
	for i in rows:
		var y := MID + UP * cos(PI * 0.5 * maxf(i, 0.04) / rows)
		add.call(func(_ph: float) -> float: return y, shell)
	var from := 0.0
	var paint: Array[Color] = [shell, band, line, shell]
	for k in BANDS.size():
		var to := float(BANDS[k])
		var steps := maxi(1, roundi((to - from) * rows * 0.9))
		for i in steps + 1:
			var t := lerpf(from, to, i / float(steps))
			add.call(func(ph: float) -> float: return lerpf(MID, _edge(ph), t), paint[k])
		from = to
	# as linhas repetidas não têm altura: não há o que desenhar entre elas
	var keep := func(i: int, _j: int) -> bool:
		return (pts[i] as PackedVector3Array)[0].distance_squared_to((pts[i + 1] as PackedVector3Array)[0]) > 1e-9
	w.grid(pts, tints, wts, true, false, _normals(pts), Vector3.INF, keep)
	# a borda de borracha
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	for j in cols:
		var ph := -PI + TAU * j / cols
		path.append(at(_edge(ph), ph, -0.002))
		radii.append(0.0055)
	w.tube(path, radii, 6, RUBBER, HumanoidMesh._w(HumanoidMesh.HEAD), false, false, PackedColorArray(), true)


## Normais do casco: pela superfície, para as cores não quebrarem o brilho.
static func _normals(pts: Array) -> Array:
	var out: Array = []
	for row: PackedVector3Array in pts:
		var n := PackedVector3Array()
		var count := row.size()
		for j in count:
			var ph := -PI + TAU * j / count
			var y := row[j].y - FaceSculpt.C.y
			var du := at(y, ph + 0.03, 0.0) - at(y, ph - 0.03, 0.0)
			var dv := at(minf(y + 0.003, MID + UP - 0.0005), ph, 0.0) - at(y - 0.003, ph, 0.0)
			var up := du.cross(dv)
			if up.length_squared() < 1e-12 or y > MID + UP * 0.985:
				up = Vector3(row[j].x, 0.06, row[j].z)
			elif up.dot(row[j] - FaceSculpt.C - Vector3(0, MID, 0)) < 0.0:
				up = -up
			n.append(up.normalized())
		out.append(n)
	return out


## Meia altura da viseira a `u` do meio (−1 a 1): cheia no meio, arredondada nas pontas.
static func _open(u: float) -> float:
	return VISOR.y * pow(maxf(1.0 - pow(absf(u), 5.0), 0.0), 0.42)


static func _visor(w: HumanoidMesh.W, cols: int, rows: int) -> void:
	var pts: Array = []
	var tints: Array = []
	var wts: Array = []
	for i in rows:
		var v := 1.0 - 2.0 * i / (rows - 1)
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		var wrow: Array = []
		for j in cols:
			var u := _spread(-1.0 + 2.0 * j / (cols - 1))
			row.append(at(VISOR.x + v * _open(u), u * VISOR.z, 0.0035 + 0.004 * (1.0 - u * u) * (1.0 - v * v)))
			crow.append(GLASS)
			wrow.append(HumanoidMesh._w(HumanoidMesh.HEAD))
		pts.append(row)
		tints.append(crow)
		wts.append(wrow)
	w.grid(pts, tints, wts, false, false, _facing(pts))
	# a borracha em volta
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	for k in cols * 2 - 2:
		var top := k < cols - 1
		var u := _spread(-1.0 + 2.0 * k / (cols - 1)) if top else _spread(1.0 - 2.0 * (k - cols + 1) / (cols - 1))
		path.append(at(VISOR.x + (1.0 if top else -1.0) * _open(u), u * VISOR.z, 0.002))
		radii.append(0.0042)
	w.tube(path, radii, 5, RUBBER, HumanoidMesh._w(HumanoidMesh.HEAD), false, false, PackedColorArray(), true)


## Colunas mais juntas nas pontas, onde a viseira faz a curva.
static func _spread(u: float) -> float:
	return sin(u * PI * 0.5)


static func _facing(pts: Array) -> Array:
	var out: Array = []
	for row: PackedVector3Array in pts:
		var n := PackedVector3Array()
		for p in row:
			var d := p - FaceSculpt.C - Vector3(0, MID, 0)
			n.append(Vector3(d.x / (SIDE * SIDE), d.y / (UP * UP) * 0.6, d.z / (FRONT * FRONT)).normalized())
		out.append(n)
	return out


## Forração: da borda para dentro, até o pescoço.
static func _lining(w: HumanoidMesh.W, cols: int) -> void:
	var pts: Array = []
	var tints: Array = []
	var wts: Array = []
	var down: Array = []
	for i in 3:
		var t := i / 2.0
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		var nrow := PackedVector3Array()
		var wrow: Array = []
		for j in cols:
			var ph := -PI + TAU * j / cols
			var rim := at(_edge(ph), ph, -0.002)
			var neck := FaceSculpt.C + Vector3(0.058 * sin(ph), -0.075, -0.058 * cos(ph) + 0.008)
			var p := rim.lerp(neck, t)
			p.y -= 0.006 * sin(PI * t)
			row.append(p)
			crow.append(FELT)
			nrow.append(Vector3(0, -1, 0))
			wrow.append(HumanoidMesh._w(HumanoidMesh.HEAD))
		pts.append(row)
		tints.append(crow)
		down.append(nrow)
		wts.append(wrow)
	w.grid(pts, tints, wts, true, false, down)
