class_name FaceParts
extends RefCounted
## As peças do rosto que se mexem sozinhas: globos oculares (osso Eye), pálpebras (Lid e LowLid),
## sobrancelhas (Brow), dentes, língua e o lado de dentro da boca (mandíbula e lábios), e as orelhas.
##
## Cada cor recebida serve de base e é multiplicada: com a cor de verdade sai a peça pronta; com
## branco sai uma peça para tingir depois (HeadBuilder, gente da rua).

# abertura dos olhos, em radianos no globo: até onde vai de cada lado e em cima e embaixo do centro
const SIDE_IN := 0.92
const SIDE_OUT := 1.08
const OPEN_UP := 0.375
const OPEN_LOW := 0.425
const TILT := 0.075            # canto de fora um pouco mais alto
const TEETH := Color(0.80, 0.77, 0.70, HumanoidMesh.K_LEATHER)
const GUM := Color(0.30, 0.10, 0.10, HumanoidMesh.K_FABRIC)
const THROAT := Color(0.075, 0.022, 0.022, HumanoidMesh.K_FABRIC)


# ------------------------------------------------------------------ olhos

static func eyes(w: HumanoidMesh.W, f: Dictionary, lod: int) -> void:
	var iris := Util.color(f.eyes)
	var white := Color(0.86, 0.835, 0.80)
	var corner := Color(0.74, 0.62, 0.58)
	# anéis em volta do eixo do olhar: [ângulo, cor]
	var rings := [[0.0, Color(0.02, 0.018, 0.016)], [0.15, Color(0.02, 0.018, 0.016)],
		[0.165, iris * 1.35], [0.30, iris * 1.12], [0.415, iris * 0.8], [0.452, iris * 0.42],
		[0.475, white * 0.94], [0.62, white], [0.90, white], [1.15, white.lerp(corner, 0.45)], [1.45, corner], [1.9, corner]]
	if lod == FaceSculpt.CROWD:
		rings = [[0.0, Color(0.02, 0.018, 0.016)], [0.16, iris * 0.7], [0.30, iris * 1.05], [0.445, iris * 0.45],
			[0.475, white * 0.95], [0.95, white], [1.6, corner]]
	var segs := 20 if lod == FaceSculpt.HERO else 10
	for side: float in [-1.0, 1.0]:
		var ctr := FaceSculpt.C + Vector3(FaceSculpt.EYE.x * side, FaceSculpt.EYE.y, FaceSculpt.EYE.z)
		var wt := HumanoidMesh._w(HumanoidMesh.EYE_R if side > 0.0 else HumanoidMesh.EYE_L)
		var pts: Array = []
		var cols: Array = []
		var wts: Array = []
		var nrm: Array = []
		var wrow: Array = []
		wrow.resize(segs)
		wrow.fill(wt)
		for ring: Array in rings:
			var al := float(ring[0])
			var col: Color = ring[1]
			col.a = HumanoidMesh.K_EYE
			var row := PackedVector3Array()
			var nr := PackedVector3Array()
			var crow := PackedColorArray()
			for j in segs:
				var be := TAU * j / segs
				var d := Vector3(sin(al) * cos(be), sin(al) * sin(be), -cos(al))
				row.append(ctr + d * FaceSculpt.EYE_R)
				nr.append(d)
				crow.append(col)
			pts.append(row)
			cols.append(crow)
			wts.append(wrow)
			nrm.append(nr)
		w.grid(pts, cols, wts, true, false, nrm)


## Altura da borda da pálpebra (radianos acima do centro do globo) na direção `beta` (+ para fora).
static func lid_edge(beta: float, upper: bool, f: Dictionary) -> float:
	var u := clampf(beta / SIDE_OUT if beta > 0.0 else -beta / SIDE_IN, 0.0, 1.0)
	var tilt := TILT * float(f.eye_tilt) * clampf(beta / SIDE_OUT, -1.0, 1.0)
	var open := float(f.eye_open)
	if upper:
		# o ponto mais alto fica mais perto do nariz; com a idade a pálpebra pesa
		return tilt + OPEN_UP * open * (1.0 - 0.14 * float(f.age)) * pow(1.0 - u * u, 0.72) * (1.0 - 0.10 * beta)
	return tilt - OPEN_LOW * open * pow(1.0 - u * u, 0.88) * (1.0 + 0.08 * beta)


static func eyelids(w: HumanoidMesh.W, f: Dictionary, skin: Color, lod: int) -> void:
	for side: float in [-1.0, 1.0]:
		_lid(w, f, skin, side, true, lod)
		_lid(w, f, skin, side, false, lod)
		if lod == FaceSculpt.HERO:
			_lashes(w, f, side)


## Pálpebra: casca sobre o globo, da borda até bem para dentro da órbita (sobra casca para o olho
## fechar sem abrir uma fresta em cima).
static func _lid(w: HumanoidMesh.W, f: Dictionary, skin: Color, side: float, upper: bool, lod: int) -> void:
	var hero := lod == FaceSculpt.HERO
	# [ângulo a partir da borda, folga sobre o globo, tom]
	var thick := 0.0014 if upper else 0.0010
	var rows := [[0.0, 0.0002, 0], [0.02, thick, 1], [0.10, thick + 0.0002, 2], [0.22, thick + 0.0002, 2],
		[0.36, thick, 3], [0.55, thick, 2], [0.9, thick, 2], [1.4, thick, 2], [1.95, thick, 2]]
	if not hero:
		rows = [[0.0, 0.0002, 0], [0.05, thick, 1], [0.30, thick, 2], [0.8, thick, 2], [1.7, thick, 2]]
	var n := 21 if hero else 9
	var ctr := FaceSculpt.C + Vector3(FaceSculpt.EYE.x * side, FaceSculpt.EYE.y, FaceSculpt.EYE.z)
	var bone := HumanoidMesh.LID_R if upper else HumanoidMesh.LOWLID_R
	if side < 0.0:
		bone = HumanoidMesh.LID_L if upper else HumanoidMesh.LOWLID_L
	var wrow: Array = []
	wrow.resize(n)
	wrow.fill(HumanoidMesh._w(bone))
	var lid := Color(skin.r * 0.95, skin.g * 0.90, skin.b * 0.89)
	var crease := Color(skin.r * 0.80, skin.g * 0.73, skin.b * 0.72)
	var pts: Array = []
	var cols: Array = []
	var wts: Array = []
	var nrm: Array = []
	for r: Array in rows:
		var row := PackedVector3Array()
		var nr := PackedVector3Array()
		var crow := PackedColorArray()
		for j in n:
			var beta := _beta(j, n)
			var u := clampf(beta / SIDE_OUT if beta > 0.0 else -beta / SIDE_IN, 0.0, 1.0)
			var open := smoothstep(1.0, 0.86, u)
			var e := lid_edge(beta, upper, f) + float(r[0]) * (1.0 if upper else -1.0)
			var d := Vector3(sin(beta) * cos(e) * side, sin(e), -cos(beta) * cos(e))
			row.append(ctr + d * (FaceSculpt.EYE_R + float(r[1])))
			nr.append(d)
			var col := lid
			match int(r[2]):
				0:      # parte de dentro da borda
					col = lid.lerp(Color(skin.r * 0.22, skin.g * 0.17, skin.b * 0.17) if upper
						else Color(skin.r * 0.92, skin.g * 0.68, skin.b * 0.66), open)
				1:      # raiz dos cílios
					col = lid.lerp(Color(skin.r * (0.16 if upper else 0.84), skin.g * (0.12 if upper else 0.74),
						skin.b * (0.12 if upper else 0.73)), open)
				3:
					col = lid.lerp(crease, open)
			col.a = HumanoidMesh.K_SKIN
			crow.append(col)
		pts.append(row)
		cols.append(crow)
		wts.append(wrow)
		nrm.append(nr)
	w.grid(pts, cols, wts, false, false, nrm)


## Direções das colunas da pálpebra: juntas nos cantos do olho, e um pouco além deles.
static func _beta(j: int, n: int) -> float:
	var t := lerpf(-1.0, 1.0, j / float(n - 1))
	var lim := SIDE_OUT if t > 0.0 else SIDE_IN
	var a := absf(t)
	return signf(t) * (lim * sin(minf(a / 0.8, 1.0) * PI * 0.5) if a <= 0.8 else lerpf(lim, 1.65, (a - 0.8) / 0.2))


## Cílios de cima: uma franja curta que sai da borda (mais comprida nos rostos femininos).
static func _lashes(w: HumanoidMesh.W, f: Dictionary, side: float) -> void:
	var length := lerpf(0.0014, 0.0040, float(f.fem))
	var ctr := FaceSculpt.C + Vector3(FaceSculpt.EYE.x * side, FaceSculpt.EYE.y, FaceSculpt.EYE.z)
	var wt := HumanoidMesh._w(HumanoidMesh.LID_R if side > 0.0 else HumanoidMesh.LID_L)
	var col := Color(0.035, 0.028, 0.025, HumanoidMesh.K_HAIR)
	var n := 15
	var pts: Array = []
	var cols: Array = []
	var wts: Array = []
	for k in 3:
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		var wrow: Array = []
		for j in n:
			var beta := lerpf(-SIDE_IN * 0.93, SIDE_OUT * 1.02, j / float(n - 1))
			var u := absf(beta) / (SIDE_OUT if beta > 0.0 else SIDE_IN)
			var grow := length * (0.45 + 0.55 * smoothstep(-0.6, 0.9, beta)) * (1.0 - smoothstep(0.92, 1.05, u))
			var e := lid_edge(beta, true, f) + 0.015
			var d := Vector3(sin(beta) * cos(e) * side, sin(e), -cos(beta) * cos(e))
			var t := k / 2.0
			# sai reto e vira para cima na ponta
			row.append(ctr + d * (FaceSculpt.EYE_R + 0.0012 + grow * t) + Vector3(sin(beta) * side * 0.25, 0.35 * t * t - 0.12 * t, 0.0) * grow)
			crow.append(col)
			wrow.append(wt)
		pts.append(row)
		cols.append(crow)
		wts.append(wrow)
	w.grid(pts, cols, wts, false, false, [], ctr + Vector3(0, -0.05, 0))
	w.grid(pts, cols, wts, false, true, [], ctr + Vector3(0, 0.05, 0))


# ------------------------------------------------------------------ sobrancelhas

static func brows(w: HumanoidMesh.W, f: Dictionary, hair: Color, lod: int) -> void:
	var fem := float(f.fem)
	var cols_n := 13 if lod == FaceSculpt.HERO else 6
	var col := Color(hair.r * 0.85, hair.g * 0.85, hair.b * 0.85, HumanoidMesh.K_HAIR)
	for side: float in [-1.0, 1.0]:
		var wt := HumanoidMesh._w(HumanoidMesh.BROW_R if side > 0.0 else HumanoidMesh.BROW_L)
		var pts: Array = []
		var cols: Array = []
		var wts: Array = []
		for k in 4:
			var row := PackedVector3Array()
			var crow := PackedColorArray()
			var wrow: Array = []
			for j in cols_n:
				var t := j / float(cols_n - 1)
				var x := (0.0125 + 0.0385 * t) * side
				var yc := FaceSculpt.BROW_Y - 0.0028 + (0.0062 + 0.0018 * fem) * sin(PI * pow(t, 0.8)) - 0.0022 * t
				var body := smoothstep(0.0, 0.12, t) * 0.35 + 0.65
				var th := lerpf(0.0072, 0.0022, pow(t, 1.3)) * body * (1.0 - 0.38 * fem) * float(f.brow)
				var p := FaceSculpt.face_at(x, yc + th * (0.5 - k / 3.0), f)
				var lift := 0.0016 if k in [1, 2] else 0.0001
				row.append(FaceSculpt.C + p + Vector3(0, 0, -lift))
				var v := 0.9 + 0.12 * sin(t * 57.0 + k * 2.0)
				crow.append(Color(col.r * v, col.g * v, col.b * v, col.a))
				wrow.append(wt)
			pts.append(row)
			cols.append(crow)
			wts.append(wrow)
		w.grid(pts, cols, wts, false, side < 0.0, [], FaceSculpt.C)


# ------------------------------------------------------------------ boca

## O lado de dentro da boca: a borda dos lábios entra e abre para cima (céu da boca) e para baixo,
## até o fundo escuro. Os pontos da borda são os mesmos da pele e obedecem aos mesmos ossos, então a
## boca abre e fecha sem fresta. Dentes de cima presos à cabeça; de baixo e língua, à mandíbula.
static func mouth(w: HumanoidMesh.W, s: Dictionary, f: Dictionary, lod: int) -> void:
	var m: int = s.mouth
	var ph: PackedFloat32Array = s.ph
	var corner: float = s.corner
	var src: PackedVector3Array = s.pts[m]
	var cols_in: Array[int] = []
	for j in ph.size():
		if absf(ph[j]) <= corner + 1e-4:
			cols_in.append(j)
	# [para cima, para dentro, quanto já é da cabeça ou da mandíbula, cor]
	var lip := Color(0.40, 0.17, 0.16, HumanoidMesh.K_SKIN)
	var steps := [[0.0, 0.0, 0.0, lip], [0.0006, 0.0030, 0.15, Color(0.30, 0.11, 0.11, HumanoidMesh.K_SKIN)],
		[0.0046, 0.0072, 0.5, GUM], [0.0085, 0.0150, 0.9, Color(0.17, 0.055, 0.055, HumanoidMesh.K_FABRIC)],
		[0.0060, 0.0360, 1.0, THROAT]]
	if lod == FaceSculpt.CROWD:
		steps = [steps[0], steps[1], [0.0060, 0.0120, 0.8, GUM], steps[4]]
	var pts: Array = []
	var cols: Array = []
	var wts: Array = []
	var nrm: Array = []
	var total := steps.size() * 2
	for i in total:
		var lower := i >= steps.size()
		var st: Array = steps[i] if not lower else steps[total - 1 - i]
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		var wrow: Array = []
		var nr := PackedVector3Array()
		for j in cols_in:
			var t := ph[j] / corner
			var narrow := sqrt(maxf(0.0, 1.0 - t * t))
			var edge: Dictionary = (s.wts[m + 1] if lower else s.wts[m])[j]
			var deep := float(st[2]) * narrow
			var p := src[j] + Vector3(-src[j].x * 0.35 * float(st[1]) / 0.036, float(st[0]) * narrow * (-1.0 if lower else 1.0), float(st[1]))
			row.append(FaceSculpt.C + p)
			crow.append(st[3])
			wrow.append(_toward(edge, HumanoidMesh.JAW if lower else HumanoidMesh.HEAD, deep))
			nr.append(Vector3(0.0, 0.35 if lower else -0.35, -1.0).normalized())
		pts.append(row)
		cols.append(crow)
		wts.append(wrow)
		nrm.append(nr)
	w.grid(pts, cols, wts, false, false, nrm)
	_teeth(w, f, true, lod)
	_teeth(w, f, false, lod)
	w.ellipsoid(FaceSculpt.C + Vector3(0, FaceSculpt.MOUTH_Y - 0.0075, FaceSculpt.face_at(0, FaceSculpt.MOUTH_Y, f).z + 0.0295),
		Vector3(0.0145, 0.0044, 0.0165), Color(0.46, 0.19, 0.18, HumanoidMesh.K_FABRIC), HumanoidMesh._w(HumanoidMesh.JAW),
		Basis.IDENTITY, lod == FaceSculpt.CROWD)


## Mistura dos pesos de um ponto com um osso só.
static func _toward(wt: Dictionary, bone: int, t: float) -> Dictionary:
	if t <= 0.0:
		return wt
	var out := {}
	for b: int in wt:
		if float(wt[b]) * (1.0 - t) > 0.004:
			out[b] = float(wt[b]) * (1.0 - t)
	out[bone] = float(out.get(bone, 0.0)) + t
	return out


## Uma arcada: faixa curva atrás do lábio, com a borda de baixo (ou de cima) à mostra e um risco
## escuro entre os dentes.
static func _teeth(w: HumanoidMesh.W, f: Dictionary, upper: bool, lod: int) -> void:
	var z0 := FaceSculpt.face_at(0, FaceSculpt.MOUTH_Y, f).z + (0.0068 if upper else 0.0092)
	var half := 0.0215 if upper else 0.0185
	var tip := FaceSculpt.MOUTH_Y + (-0.0014 if upper else -0.0026)
	var root := FaceSculpt.MOUTH_Y + (0.0085 if upper else -0.0105)
	var n := (17 if upper else 15) if lod == FaceSculpt.HERO else 7
	var wt := HumanoidMesh._w(HumanoidMesh.HEAD if upper else HumanoidMesh.JAW)
	var dir := 1.0 if upper else -1.0
	# por dentro, borda, frente e raiz
	var rows := [[tip + 0.0010 * dir, 0.0024], [tip, 0.0012], [tip + 0.0008 * dir, 0.0], [lerpf(tip, root, 0.7), -0.0004], [root, 0.0004]]
	var pts: Array = []
	var cols: Array = []
	var wts: Array = []
	for i in rows.size():
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		var wrow: Array = []
		for j in n:
			var u := lerpf(-1.0, 1.0, j / float(n - 1))
			# arco dos dentes: quase reto na frente, fechando para trás nos cantos
			row.append(FaceSculpt.C + Vector3(half * u, rows[i][0], z0 + float(rows[i][1]) + 0.0125 * pow(absf(u), 2.4)))
			var v := (1.0 - 0.45 * pow(absf(u), 2.0)) * (0.86 if j % 2 == 1 and lod == FaceSculpt.HERO else 1.0)
			var col := Color(TEETH.r * v, TEETH.g * v, TEETH.b * v, TEETH.a)
			crow.append(col if i < 3 else col.lerp(GUM, 0.25 if i == 3 else 1.0))
			wrow.append(wt)
		pts.append(row)
		cols.append(crow)
		wts.append(wrow)
	w.grid(pts, cols, wts, false, not upper, [], FaceSculpt.C + Vector3(0, FaceSculpt.MOUTH_Y, 0))


# ------------------------------------------------------------------ orelhas

static func ears(w: HumanoidMesh.W, f: Dictionary, skin: Color, extras: Array, lod: int) -> void:
	var wt := HumanoidMesh._w(HumanoidMesh.HEAD)
	var inner := Color(skin.r * 0.82, skin.g * 0.72, skin.b * 0.70, HumanoidMesh.K_SKIN)
	var sk := Color(skin.r, skin.g, skin.b, HumanoidMesh.K_SKIN)
	var hw := FaceSculpt.profile(-0.012, f).z
	for side: float in [-1.0, 1.0]:
		var base := FaceSculpt.C + Vector3((hw - 0.002) * side, -0.013, 0.012)
		var tilt := Basis(Vector3.UP, -0.3 * side) * Basis(Vector3.FORWARD, 0.1 * side)
		if lod == FaceSculpt.CROWD:
			w.ellipsoid(base + Vector3(0.0040 * side, -0.002, 0), Vector3(0.0085, 0.0315, 0.0190), sk, wt, tilt, true)
			w.ellipsoid(base + Vector3(0.0085 * side, 0.001, -0.002), Vector3(0.0050, 0.0175, 0.0105), inner, wt, tilt, true)
			continue
		w.ellipsoid(base + Vector3(0.0030 * side, 0.001, 0), Vector3(0.0068, 0.0295, 0.0172), sk, wt, tilt)
		w.ellipsoid(base + Vector3(0.0070 * side, 0.000, -0.002), Vector3(0.0040, 0.0150, 0.0088), inner, wt, tilt)
		w.ellipsoid(base + Vector3(0.0062 * side, -0.003, -0.0118), Vector3(0.0036, 0.0062, 0.0036), sk, wt, tilt)
		# borda (hélice): da frente de cima, por trás, até o lóbulo
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		for k in 9:
			var t := lerpf(-0.75, PI + 0.12, k / 8.0)
			path.append(base + tilt * Vector3((0.0068 - 0.0022 * k / 8.0) * side, 0.001 + 0.0262 * cos(t), 0.0160 * sin(t) - 0.0015 * k / 8.0))
			radii.append([0.0022, 0.0028, 0.0030, 0.0030, 0.0029, 0.0028, 0.0030, 0.0037, 0.0042][k])
		w.tube(path, radii, 6, sk, wt, true, true)
	if "earrings" in extras:
		var gold := Color(0.85, 0.66, 0.25, HumanoidMesh.K_LEATHER)
		for side: float in [-1.0, 1.0]:
			w.ellipsoid(FaceSculpt.C + Vector3((hw + 0.0065) * side, -0.0465, 0.006), Vector3(0.0033, 0.0033, 0.0033), gold, wt)
