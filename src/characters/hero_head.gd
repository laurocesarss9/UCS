class_name HeroHead
extends RefCounted
## Cabeça detalhada dos personagens principais: rosto esculpido (testa, órbitas, maçãs, nariz com
## asas, lábios, queixo e mandíbula), olhos com íris, pupila e pálpebras, sobrancelhas, orelhas,
## cabelo com linha de cabelo de verdade, bigode e barba, boné, boina, capuz, lenço e óculos.
##
## A pele é uma superfície em fatias horizontais: para cada altura, o perfil diz quanto a cabeça vai
## para a frente, para trás e para os lados (`PROFILE`); os relevos do rosto (`_relief`) entram na
## frente. Cabelo, capuz e bonés são cascas sobre essa superfície, recortadas pela linha do cabelo.
## Traços por personagem em characters.json ("face"): largura, mandíbula, queixo, nariz (largura e
## projeção), lábios, maçãs, sobrancelha, cor dos olhos, idade e traço feminino ("fem").
## Tudo preso ao osso Head (a parte de baixo mistura um pouco com Neck). Pose de repouso olhando
## para −Z, direita do personagem em +X, como o resto do corpo (HumanoidMesh).

const C := Vector3(0, 1.705, 0)        # centro da cabeça em repouso
const COLS := 64                         # colunas em volta (mais juntas no rosto, ver _density)
# perfil por altura (relativa ao centro): [y, frente, trás, meia-largura]
const PROFILE := [
	[0.120, 0.000, 0.000, 0.000],
	[0.114, 0.036, 0.044, 0.034],
	[0.100, 0.062, 0.074, 0.054],
	[0.080, 0.080, 0.092, 0.067],
	[0.055, 0.090, 0.101, 0.075],
	[0.030, 0.094, 0.104, 0.078],
	[0.008, 0.094, 0.104, 0.079],
	[-0.015, 0.091, 0.100, 0.078],
	[-0.035, 0.090, 0.090, 0.075],
	[-0.055, 0.088, 0.072, 0.070],
	[-0.075, 0.086, 0.052, 0.064],
	[-0.092, 0.083, 0.032, 0.054],
	[-0.106, 0.077, 0.012, 0.041],
	[-0.116, 0.063, -0.006, 0.028],
	[-0.123, 0.042, -0.018, 0.014],
	[-0.126, 0.030, -0.022, 0.000],
]
# alturas que precisam cair exatamente numa fatia (traços do rosto)
const KEY_ROWS := [0.018, -0.003, -0.032, -0.0425, -0.0505, -0.059, -0.0695, -0.0755, -0.094]
const DEFAULT_FACE := {"width": 1.0, "jaw": 1.0, "chin": 1.0, "nose_w": 1.0, "nose_len": 1.0,
	"lips": 1.0, "cheek": 1.0, "brow": 1.0, "eyes": "#3B2416", "age": 0.0, "fem": 0.0}


static func build(w: HumanoidMesh.W, a: Dictionary, skin: Color, hair: Color, extras: Array) -> void:
	var f := params(a)
	var s := _surface(f)
	_skin(w, s, f, skin)
	_eyes(w, f, skin)
	_brows(w, f, hair)
	_ears(w, f, skin, extras)
	_hair(w, s, f, a, hair, extras)
	_facial_hair(w, s, f, a, hair)
	_headwear(w, s, f, a, extras)
	if "glasses" in extras:
		_glasses(w, f)


static func params(a: Dictionary) -> Dictionary:
	var f := DEFAULT_FACE.duplicate()
	var d: Dictionary = a.get("face", {})
	for k in d:
		f[k] = d[k]
	return f


# ------------------------------------------------------------------ forma

static func _prof(y: float, f: Dictionary) -> Vector3:
	var n := PROFILE.size()
	var i := 0
	while i < n - 2 and y < float(PROFILE[i + 1][0]):
		i += 1
	var y0: float = PROFILE[i][0]
	var y1: float = PROFILE[i + 1][0]
	var t := clampf((y0 - y) / (y0 - y1), 0.0, 1.0)
	var out := Vector3()
	for k in 3:
		var p0: float = PROFILE[maxi(i - 1, 0)][k + 1]
		var p1: float = PROFILE[i][k + 1]
		var p2: float = PROFILE[i + 1][k + 1]
		var p3: float = PROFILE[mini(i + 2, n - 1)][k + 1]
		out[k] = _catmull(p0, p1, p2, p3, t)
	var jaw := lerpf(1.0, float(f.jaw) * (1.0 - 0.1 * float(f.fem)), smoothstep(-0.035, -0.095, y))
	out.x = maxf(0.0, out.x)
	out.z = maxf(0.0, out.z * float(f.width) * jaw)
	return out


static func _catmull(p0: float, p1: float, p2: float, p3: float, t: float) -> float:
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t)


static func _g2(dx: float, dy: float, sx: float, sy: float) -> float:
	return exp(-(dx * dx) / (2.0 * sx * sx) - (dy * dy) / (2.0 * sy * sy))


## Elipse com borda suave: 1 dentro, 0 fora (r = 1); `soft` é a parte de r² que faz a transição.
static func _ell(dx: float, dy: float, rx: float, ry: float, soft: float = 0.45) -> float:
	var r2 := dx * dx / (rx * rx) + dy * dy / (ry * ry)
	return 1.0 - smoothstep(1.0 - soft, 1.0, r2)


## Sulco nasolabial: da asa do nariz até fora do canto da boca (0 a 1).
static func _fold(ax: float, y: float) -> float:
	if y > -0.034 or y < -0.07:
		return 0.0
	var xf := 0.0185 + (-0.036 - y) * 0.32
	var win := smoothstep(-0.034, -0.04, y) * smoothstep(-0.07, -0.062, y)
	return exp(-(ax - xf) * (ax - xf) / (2.0 * 0.0024 * 0.0024)) * win


static func _mouth_w(f: Dictionary) -> float:
	return 0.0205 * (1.0 + 0.06 * float(f.fem))


## r² das elipses dos lábios (< 1 = dentro): x = lábio de cima (com o arco do cupido), y = de baixo.
static func _lip_r2(x: float, y: float, f: Dictionary) -> Vector2:
	var lw := _mouth_w(f)
	var lh := float(f.lips) * (1.0 + 0.15 * float(f.fem))
	var ax := absf(x)
	var dy := y + 0.0552
	var bow := 0.0011 * exp(-(ax - 0.0058) * (ax - 0.0058) / 2.2e-5) - 0.0008 * exp(-x * x / 6e-6)
	var ry := (0.0044 * lh + bow) if dy > 0.0 else 0.0026 * lh
	var up := x * x / (lw * lw) + dy * dy / (ry * ry)
	var dy2 := y + 0.0638
	var ry2 := 0.0036 * lh if dy2 > 0.0 else 0.0058 * lh
	var lo := x * x / (lw * lw * 0.76) + dy2 * dy2 / (ry2 * ry2)
	return Vector2(up, lo)


## Relevo do rosto (metros para a frente) no ponto (x, y) da frente da cabeça.
static func _relief(x: float, y: float, f: Dictionary) -> float:
	var ax := absf(x)
	var fem := float(f.fem)
	var d := 0.0
	d += 0.0042 * float(f.brow) * (1.0 - 0.4 * fem) * _g2(ax - 0.03, y - 0.019, 0.022, 0.0075)   # arco das sobrancelhas
	d -= 0.0085 * _g2(ax - 0.032, y + 0.004, 0.0165, 0.0115)                                    # órbitas
	d += 0.006 * float(f.cheek) * _g2(ax - 0.047, y + 0.023, 0.017, 0.014)                       # maçãs do rosto
	d += 0.0025 * _g2(ax - 0.04, y + 0.05, 0.016, 0.012)                                         # bochechas
	# nariz: ponte que cresce até a ponta e volta para o rosto embaixo dela
	var nl := float(f.nose_len)
	var nw := float(f.nose_w)
	var ny := clampf((0.008 - y) / 0.04, 0.0, 1.0)
	var nh := (0.0028 + 0.0148 * pow(ny, 1.35)) * (1.0 - smoothstep(-0.028, -0.049, y)) * nl
	var ns := (0.0048 + 0.0024 * ny) * nw
	d += nh * exp(-x * x / (2.0 * ns * ns)) * (1.0 - smoothstep(0.004, 0.014, y))
	d += 0.0048 * nl * _g2(ax - 0.013 * nw, y + 0.0378, 0.0055, 0.0048)                          # asas do nariz
	# boca e queixo: lábios em elipses de borda nítida
	var lr := _lip_r2(x, y, f)
	d += 0.0028 * _g2(x, y + 0.047, 0.0065, 0.004)                                               # filtro (acima do lábio)
	d += 0.003 * maxf(0.0, 1.0 - lr.x)                                                           # lábio de cima
	d += 0.0038 * maxf(0.0, 1.0 - lr.y)                                                          # lábio de baixo
	d -= 0.0014 * _ell(x, y + 0.059, _mouth_w(f) * 1.02, 0.0013)                                 # entre os lábios
	d -= (0.0005 + 0.0012 * float(f.age)) * _fold(ax, y)                                          # sulco nariz-boca
	d -= 0.0016 * _g2(x, y + 0.0745, 0.016, 0.0028)                                              # vinco do queixo
	d += 0.0055 * float(f.chin) * (1.0 - 0.3 * fem) * _g2(x, y + 0.094, 0.018, 0.0105)            # queixo
	return d


static func _point(y: float, ph: float, f: Dictionary) -> Vector3:
	var pr := _prof(y, f)
	var s := sin(ph)
	var c := cos(ph)
	var rz := lerpf(pr.y, pr.x, smoothstep(-0.35, 0.35, c))
	var e := lerpf(1.0, 0.8, smoothstep(0.0, 1.0, c))
	var z := -rz * signf(c) * pow(absf(c), e)
	var x := pr.z * s
	if c > 0.0:
		z -= _relief(x, y, f) * pow(c, 1.5)
	return Vector3(x, y, z)


## Ponto da pele na frente do rosto em (x, y) (coordenadas da cabeça, relativas a C).
static func face_at(x: float, y: float, f: Dictionary) -> Vector3:
	var hw := _prof(y, f).z
	return _point(y, asin(clampf(x / maxf(hw, 0.001), -1.0, 1.0)), f)


static func _rows() -> PackedFloat32Array:
	var ys: Array[float] = []
	var y := 0.12
	while y > -0.126:
		ys.append(y)
		if y > 0.065:
			y -= 0.012
		elif y < -0.044 and y > -0.078:
			y -= 0.0025                       # boca: fatias finas para os lábios ficarem nítidos
		else:
			y -= 0.0048 if y > -0.1 else 0.0065
	ys.append(-0.126)
	for k: float in KEY_ROWS:
		ys.append(k)
	ys.sort()
	ys.reverse()
	var out := PackedFloat32Array()
	for v in ys:
		if out.is_empty() or out[out.size() - 1] - v > 0.0018:
			out.append(v)
		elif KEY_ROWS.has(v):
			out[out.size() - 1] = v
	return out


## Densidade de colunas por direção (0 = frente, π = nuca): rosto fino, lados médios, nuca larga.
static func _density(a: float) -> float:
	return lerpf(lerpf(1.0, 0.45, smoothstep(0.8, 1.25, a)), 0.22, smoothstep(2.0, 2.7, a))


static func _phis() -> PackedFloat32Array:
	# integra a densidade de 0 a π e reparte metade das colunas por igual nessa medida
	var n := 400
	var acc := PackedFloat32Array([0.0])
	for k in n:
		acc.append(acc[k] + _density(PI * (k + 0.5) / n) * PI / n)
	var half := COLS / 2
	var pos := PackedFloat32Array()
	var k := 0
	for j in half + 1:
		var target := acc[n] * j / half
		while k < n - 1 and acc[k + 1] < target:
			k += 1
		var t := (target - acc[k]) / maxf(acc[k + 1] - acc[k], 1e-9)
		pos.append(PI * (k + clampf(t, 0.0, 1.0)) / n)
	var out := PackedFloat32Array()      # de −π até perto de π (anel fechado, sem repetir)
	for j in range(half, 0, -1):
		out.append(-pos[j])
	for j in half:
		out.append(pos[j])
	return out


## Pele em grade: pontos (relativos a C), normais e os parâmetros (y, φ) de cada linha/coluna.
static func _surface(f: Dictionary) -> Dictionary:
	var ys := _rows()
	var ph := _phis()
	var pts: Array = []
	for y in ys:
		var row := PackedVector3Array()
		for p in ph:
			row.append(_point(y, p, f))
		pts.append(row)
	return {"ys": ys, "ph": ph, "pts": pts, "nrm": _normals(pts, true)}


static func _normals(pts: Array, ring: bool) -> Array:
	var rows := pts.size()
	var ncol := (pts[0] as PackedVector3Array).size()
	var out: Array = []
	for i in rows:
		var row: PackedVector3Array = pts[i]
		var nr := PackedVector3Array()
		for j in ncol:
			var jp := (j + 1) % ncol if ring else mini(j + 1, ncol - 1)
			var jm := (j - 1 + ncol) % ncol if ring else maxi(j - 1, 0)
			var du: Vector3 = row[jp] - row[jm]
			var dv: Vector3 = (pts[mini(i + 1, rows - 1)] as PackedVector3Array)[j] - (pts[maxi(i - 1, 0)] as PackedVector3Array)[j]
			var n := dv.cross(du)
			if n.length_squared() < 1e-14:
				n = row[j] - Vector3(0, -0.02, 0)
			if n.dot(row[j] - Vector3(0, -0.02, 0)) < 0.0:
				n = -n
			nr.append(n.normalized())
		out.append(nr)
	return out


static func _head_weight(y: float) -> Dictionary:
	var k := 0.3 * smoothstep(-0.095, -0.126, y)
	return HumanoidMesh._w(HumanoidMesh.HEAD, 1.0 - k, HumanoidMesh.NECK, k)


# ------------------------------------------------------------------ pele e olhos

static func _skin(w: HumanoidMesh.W, s: Dictionary, f: Dictionary, skin: Color) -> void:
	var ys: PackedFloat32Array = s.ys
	var pts: Array = []
	var cols: Array = []
	var wts: Array = []
	for i in ys.size():
		var src: PackedVector3Array = s.pts[i]
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		var wrow: Array = []
		var wt := _head_weight(ys[i])
		for j in src.size():
			var p := src[j]
			row.append(C + p)
			crow.append(_skin_at(p.x, p.y, cos((s.ph as PackedFloat32Array)[j]), skin, f))
			wrow.append(wt)
		pts.append(row)
		cols.append(crow)
		wts.append(wrow)
	w.grid(pts, cols, wts, true, false, s.nrm)


static func _skin_at(x: float, y: float, c: float, skin: Color, f: Dictionary) -> Color:
	var col := Color(skin.r, skin.g, skin.b)
	if c > 0.15:
		var fem := float(f.fem)
		var lum := skin.get_luminance()
		var lip_col := Color(skin.r * 0.8, skin.g * 0.56, skin.b * 0.57) if lum > 0.42 \
			else Color(skin.r * 0.8, skin.g * 0.6, skin.b * 0.68)
		if fem > 0.5:
			lip_col = lip_col.lerp(Color(lip_col.r * 1.1, lip_col.g * 0.85, lip_col.b * 0.9), 0.5)
		var lr := _lip_r2(x, y, f)
		var lip := maxf(1.0 - smoothstep(0.55, 1.0, lr.x), 1.0 - smoothstep(0.55, 1.0, lr.y))
		col = col.lerp(lip_col, lip)
		var mouth := exp(-0.5 * pow((y + 0.059) / 0.0011, 2.0)) * (1.0 - smoothstep(0.85, 1.05, absf(x) / _mouth_w(f)))
		col = col.lerp(Color(skin.r * 0.3, skin.g * 0.2, skin.b * 0.2), mouth * 0.8)
		var nos := _g2(absf(x) - 0.0072 * float(f.nose_w), y + 0.0428, 0.0022, 0.0014)
		col = col.lerp(Color(skin.r * 0.35, skin.g * 0.25, skin.b * 0.22), nos * 0.5)
		var under := _g2(absf(x) - 0.033, y + 0.017, 0.013, 0.0045) * (0.06 + 0.14 * float(f.age))
		col = col.darkened(under + _fold(absf(x), y) * (0.03 + 0.09 * float(f.age)))
		var blush := _g2(absf(x) - 0.046, y + 0.032, 0.017, 0.012) * (0.05 + 0.07 * fem)
		col = col.lerp(Color(skin.r, skin.g * 0.72, skin.b * 0.72), blush)
		var socket := _g2(absf(x) - 0.032, y + 0.002, 0.016, 0.01) * 0.07
		col = col.darkened(socket)
	col.a = HumanoidMesh.K_SKIN
	return col


static func _eyes(w: HumanoidMesh.W, f: Dictionary, skin: Color) -> void:
	var iris := Util.color(f.eyes)
	var r := 0.0118
	for sx: float in [-1.0, 1.0]:
		var ex := 0.0322 * sx
		var ey := -0.003
		var surf := face_at(ex, ey, f)
		var ctr := C + Vector3(ex, ey, surf.z + r - 0.0034)
		# globo: anéis em volta do eixo do olhar (íris e pupila redondas)
		var alphas := [0.0, 0.16, 0.2, 0.2, 0.33, 0.44, 0.5, 0.5, 0.62, 0.9, 1.3, 1.8, 2.4, PI]
		var pts: Array = []
		var cols: Array = []
		var wts: Array = []
		var nrm: Array = []
		var wt := HumanoidMesh._w(HumanoidMesh.HEAD)
		for k in alphas.size():
			var al: float = alphas[k]
			var col: Color
			if k < 3:
				col = Color(0.03, 0.025, 0.02)
			elif k < 7:
				col = iris.lerp(Color(iris.r * 1.35, iris.g * 1.3, iris.b * 1.2), float(k - 3) / 3.0)
				if k == 6:
					col = Color(iris.r * 0.5, iris.g * 0.5, iris.b * 0.5)
			else:
				col = Color(0.93, 0.9, 0.86) if k < 11 else Color(0.85, 0.78, 0.74)
			col.a = HumanoidMesh.K_EYE
			var row := PackedVector3Array()
			var nr := PackedVector3Array()
			var crow := PackedColorArray()
			var wrow: Array = []
			for j in 16:
				var be := TAU * j / 16.0
				var d := Vector3(sin(al) * cos(be), sin(al) * sin(be), -cos(al))
				row.append(ctr + d * r)
				nr.append(d)
				crow.append(col)
				wrow.append(wt)
			pts.append(row)
			cols.append(crow)
			wts.append(wrow)
			nrm.append(nr)
		w.grid(pts, cols, wts, true, false, nrm)
		_lid(w, ctr, r, sx, skin, true)
		_lid(w, ctr, r, sx, skin, false)


## Pálpebra: casca sobre o globo, da testa até a borda (com cílios escuros na de cima).
static func _lid(w: HumanoidMesh.W, ctr: Vector3, r: float, sx: float, skin: Color, upper: bool) -> void:
	var rr := r + 0.0011
	var t_edge := 1.22 if upper else 2.05        # ângulo a partir do alto onde fica a borda
	var thetas: Array = []
	if upper:
		thetas = [0.25, 0.55, 0.8, 0.98, t_edge - 0.07, t_edge]
	else:
		thetas = [PI - 0.3, PI - 0.6, 2.3, 2.15, t_edge + 0.06, t_edge]
	var lash := Color(0.07, 0.05, 0.04, HumanoidMesh.K_HAIR)
	var lid_col := Color(skin.r * 0.95, skin.g * 0.9, skin.b * 0.88, HumanoidMesh.K_SKIN)
	var pts: Array = []
	var cols: Array = []
	var wts: Array = []
	var nrm: Array = []
	var wt := HumanoidMesh._w(HumanoidMesh.HEAD)
	for k in thetas.size():
		var th: float = thetas[k]
		var row := PackedVector3Array()
		var nr := PackedVector3Array()
		var crow := PackedColorArray()
		var wrow: Array = []
		for j in 11:
			var be := lerpf(-1.75, 1.75, j / 10.0)
			# a borda sobe no canto de dentro e desce no de fora (olho amendoado)
			var tilt := 0.12 * (be * sx) / 1.75
			var t := th + (tilt if k >= thetas.size() - 2 else 0.0) * (1.0 if upper else -0.6)
			var d := Vector3(sin(t) * sin(be), cos(t), -sin(t) * cos(be))
			row.append(ctr + d * rr)
			nr.append(d)
			crow.append(lash if (upper and k >= thetas.size() - 2) else lid_col)
			wrow.append(wt)
		pts.append(row)
		cols.append(crow)
		wts.append(wrow)
		nrm.append(nr)
	w.grid(pts, cols, wts, false, false, nrm)


static func _brows(w: HumanoidMesh.W, f: Dictionary, hair: Color) -> void:
	var fem := float(f.fem)
	var col := Color(hair.r * 0.85, hair.g * 0.85, hair.b * 0.85, HumanoidMesh.K_HAIR)
	var wt := HumanoidMesh._w(HumanoidMesh.HEAD)
	for sx: float in [-1.0, 1.0]:
		var pts: Array = []
		var cols: Array = []
		var wts: Array = []
		for k in 3:
			var row := PackedVector3Array()
			var crow := PackedColorArray()
			var wrow: Array = []
			for j in 9:
				var t := j / 8.0
				var x := (0.012 + 0.041 * t) * sx
				var yc := 0.0165 + 0.0075 * sin(PI * pow(t, 0.75)) - 0.004 * t
				var th := (0.0068 * (1.0 - t) + 0.003 * t) * (1.0 - 0.35 * fem) * float(f.brow)
				var y := yc + th * (0.5 - k * 0.5)
				var p := face_at(x, y, f)
				var lift := 0.0012 + (0.0009 if k == 1 else 0.0)
				row.append(C + p + Vector3(0, 0, -lift))
				crow.append(col)
				wrow.append(wt)
			pts.append(row)
			cols.append(crow)
			wts.append(wrow)
		w.grid(pts, cols, wts, false, sx < 0.0, [], C)


static func _ears(w: HumanoidMesh.W, f: Dictionary, skin: Color, extras: Array) -> void:
	var wt := HumanoidMesh._w(HumanoidMesh.HEAD)
	var inner := Color(skin.r * 0.72, skin.g * 0.6, skin.b * 0.58, HumanoidMesh.K_SKIN)
	var sk := Color(skin.r, skin.g, skin.b, HumanoidMesh.K_SKIN)
	var hw := _prof(-0.012, f).z
	for sx: float in [-1.0, 1.0]:
		var base := C + Vector3((hw - 0.002) * sx, -0.013, 0.012)
		var tilt := Basis(Vector3.UP, -0.3 * sx) * Basis(Vector3.FORWARD, 0.1 * sx)
		w.ellipsoid(base + Vector3(0.004 * sx, 0, 0), Vector3(0.0075, 0.03, 0.019), sk, wt, tilt)
		w.ellipsoid(base + Vector3(0.0085 * sx, -0.002, -0.001), Vector3(0.004, 0.017, 0.0105), inner, wt, tilt)
		w.ellipsoid(base + Vector3(0.006 * sx, -0.026, -0.004), Vector3(0.006, 0.009, 0.008), sk, wt, tilt)
		# borda (hélice): da frente de cima, por trás, até o lóbulo
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		for k in 9:
			var t := lerpf(-0.5, PI - 0.35, k / 8.0)     # da frente de cima, por trás, até embaixo
			var local := Vector3(0.0075 * sx, 0.027 * cos(t), 0.0175 * sin(t))
			path.append(base + tilt * local)
			radii.append(0.0032 if k < 7 else 0.0024)
		w.tube(path, radii, 6, sk, wt, true, true)
		if "earrings" in extras:
			var gold := Color(0.85, 0.66, 0.25, HumanoidMesh.K_LEATHER)
			w.ellipsoid(base + Vector3(0.0085 * sx, -0.033, -0.006), Vector3(0.0035, 0.0035, 0.0035), gold, wt)


# ------------------------------------------------------------------ cabelo e acessórios

## Altura da linha do cabelo em cada direção em volta da cabeça (0 = frente, ±π = nuca).
static func _hairline(ph: float, f: Dictionary) -> float:
	var a := absf(ph)
	# frente, têmpora, costeleta (na frente da orelha), em cima da orelha, atrás dela e nuca
	var keys := [[0.0, 0.05], [0.45, 0.054], [0.8, 0.048], [1.15, 0.03], [1.3, 0.002], [1.42, -0.014],
		[1.5, -0.008], [1.6, 0.024], [1.95, 0.026], [2.15, -0.01], [2.5, -0.055], [PI, -0.074]]
	if float(f.fem) > 0.5:
		keys = [[0.0, 0.048], [0.5, 0.05], [0.9, 0.04], [1.3, 0.012], [1.5, 0.008], [1.6, 0.024],
			[1.95, 0.024], [2.2, -0.02], [2.6, -0.06], [PI, -0.072]]
	for i in keys.size() - 1:
		var k0: Array = keys[i]
		var k1: Array = keys[i + 1]
		if a <= float(k1[0]):
			var t := (a - float(k0[0])) / (float(k1[0]) - float(k0[0]))
			return lerpf(float(k0[1]), float(k1[1]), smoothstep(0.0, 1.0, t))
	return float(keys[keys.size() - 1][1])


## Casca sobre a pele: `thick(y, φ, p)` metros para fora (≤ 0 fica por dentro: não aparece), da
## primeira linha até a linha `last`; quadrados sem nenhum canto para fora são descartados. Valores
## negativos proporcionais à distância até a borda deixam a borda lisa (cruza a pele no lugar certo,
## em vez de seguir a grade em degraus).
static func _shell(w: HumanoidMesh.W, s: Dictionary, last: int, thick: Callable, color: Callable) -> void:
	var ys: PackedFloat32Array = s.ys
	var ph: PackedFloat32Array = s.ph
	var pts: Array = []
	var cols: Array = []
	var wts: Array = []
	var out: Array = []          # espessura por ponto (para o recorte)
	for i in last + 1:
		var src: PackedVector3Array = s.pts[i]
		var nrm: PackedVector3Array = s.nrm[i]
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		var wrow: Array = []
		var trow := PackedFloat32Array()
		var wt := _head_weight(ys[i])
		for j in src.size():
			var t: float = thick.call(ys[i], ph[j], src[j])
			var off := t if t > 0.0 else maxf(t, -0.004)
			row.append(C + src[j] + nrm[j] * off)
			crow.append(color.call(ys[i], ph[j], src[j]))
			wrow.append(wt)
			trow.append(t)
		pts.append(row)
		cols.append(crow)
		wts.append(wrow)
		out.append(trow)
	var ncol := ph.size()
	var keep := func(i: int, j: int) -> bool:
		var j1 := (j + 1) % ncol
		return (out[i] as PackedFloat32Array)[j] > 0.0 or (out[i] as PackedFloat32Array)[j1] > 0.0 \
			or (out[i + 1] as PackedFloat32Array)[j] > 0.0 or (out[i + 1] as PackedFloat32Array)[j1] > 0.0
	w.grid(pts, cols, wts, true, false, [], C, keep)


static func _row_at(s: Dictionary, y: float) -> int:
	var ys: PackedFloat32Array = s.ys
	for i in ys.size():
		if ys[i] <= y:
			return i
	return ys.size() - 1


static func _hair(w: HumanoidMesh.W, s: Dictionary, f: Dictionary, a: Dictionary, hair: Color, extras: Array) -> void:
	var style := String(a.get("hair", "short"))
	if style in ["bald", "wrap"]:
		if style == "wrap":
			_wrap(w, s, f, hair)
		return
	var base := Color(hair.r, hair.g, hair.b, HumanoidMesh.K_HAIR)
	var depth := {"short": 0.011, "buzz": 0.0035, "curly": 0.021, "bun": 0.0055, "long": 0.0085}.get(style, 0.01) as float
	var covered := "hood" in extras or "cap" in extras or "cap_flat" in extras
	if covered:
		depth = minf(depth, 0.0055)     # amassado debaixo do capuz ou do boné: só uma faixa aparece
	var thick := func(y: float, ph: float, p: Vector3) -> float:
		var sd := (y - _hairline(ph, f)) / 0.007     # 1 = 7 mm acima da linha do cabelo
		if sd <= 0.0:
			return maxf(sd * 0.004, -0.004)
		var t := depth * (0.75 + 0.35 * smoothstep(-0.02, 0.09, y))
		if style == "curly" and not covered:
			var n := sin(ph * 15.0 + y * 85.0) * sin(ph * 9.0 - y * 140.0)
			t += 0.0035 * n + 0.006 * smoothstep(0.02, 0.1, y)
		return t * minf(sd, 1.0)
	var color := func(y: float, ph: float, p: Vector3) -> Color:
		var v := 0.92 + 0.1 * sin(ph * 31.0 + y * 400.0) * sin(ph * 7.0)
		return Color(base.r * v, base.g * v, base.b * v, HumanoidMesh.K_HAIR)
	_shell(w, s, _row_at(s, -0.082), thick, color)
	var wt := HumanoidMesh._w(HumanoidMesh.HEAD)
	if style == "bun" and not ("cap" in extras or "hood" in extras):
		var bc := C + Vector3(0, 0.05, 0.098)
		w.ellipsoid(bc, Vector3(0.034, 0.03, 0.028), base, wt)
		# base do coque (laço)
		var ring := PackedVector3Array()
		var rad := PackedFloat32Array()
		for k in 12:
			var t := TAU * k / 12.0
			ring.append(bc + Vector3(cos(t) * 0.026, sin(t) * 0.022, -0.016))
			rad.append(0.004)
		w.tube(ring, rad, 5, Color(hair.r * 0.6, hair.g * 0.6, hair.b * 0.6, HumanoidMesh.K_HAIR), wt, false, false,
			PackedColorArray(), true)
	if style == "long":
		_long_hair(w, s, f, base)


## Cabelo comprido: cortina atrás, da nuca até os ombros.
static func _long_hair(w: HumanoidMesh.W, s: Dictionary, f: Dictionary, base: Color) -> void:
	var pts: Array = []
	var cols: Array = []
	var wts: Array = []
	var top := _row_at(s, -0.02)
	var src: PackedVector3Array = s.pts[top]
	var nrm: PackedVector3Array = s.nrm[top]
	var ph: PackedFloat32Array = s.ph
	var sel: Array[int] = []
	for j in ph.size():
		if absf(ph[j]) > 1.25:
			sel.append(j)
	sel.sort_custom(func(x: int, y: int) -> bool: return fposmod(ph[x], TAU) < fposmod(ph[y], TAU))
	for k in 6:
		var t := k / 5.0
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		var wrow: Array = []
		for j in sel:
			var p := src[j] + nrm[j] * 0.009
			p.y = -0.02 - 0.2 * t
			p.x *= 1.0 + 0.25 * t
			p.z = p.z * (1.0 + 0.1 * t) + 0.02 * t
			row.append(C + p)
			crow.append(base)
			wrow.append(HumanoidMesh._w(HumanoidMesh.HEAD, 1.0 - 0.6 * t, HumanoidMesh.NECK, 0.6 * t))
		pts.append(row)
		cols.append(crow)
		wts.append(wrow)
	w.grid(pts, cols, wts, false, false, [], C + Vector3(0, -0.1, 0))
	w.grid(pts, cols, wts, false, true, [], C + Vector3(0, -0.1, 0.2))


## Lenço amarrado na cabeça (turbante): volume para cima e para trás, dobras e o nó na frente.
static func _wrap(w: HumanoidMesh.W, s: Dictionary, f: Dictionary, cloth: Color) -> void:
	var c1 := Color(cloth.r, cloth.g, cloth.b, HumanoidMesh.K_FABRIC)
	var c2 := Color(cloth.r * 0.8, cloth.g * 0.76, cloth.b * 0.72, HumanoidMesh.K_FABRIC)
	# dobras em diagonal que se cruzam na testa (em V), como um pano enrolado
	var fold := func(y: float, ph: float) -> float:
		return sin(absf(ph) * 4.5 - y * 75.0)
	var thick := func(y: float, ph: float, p: Vector3) -> float:
		var sd := (y - (_hairline(ph, f) - 0.006)) / 0.006
		if sd <= 0.0:
			return maxf(sd * 0.004, -0.004)
		var vol := 0.01 + 0.044 * smoothstep(0.0, 0.11, y) * (0.5 + 0.5 * smoothstep(-1.0, 1.0, -cos(ph)))
		return (vol + 0.0045 * float(fold.call(y, ph))) * minf(sd, 1.0)
	var color := func(y: float, ph: float, p: Vector3) -> Color:
		var v: float = fold.call(y, ph)
		var k := 1.0 - 0.3 * smoothstep(-0.2, -0.95, v) + 0.06 * smoothstep(0.5, 1.0, v)
		return Color(c1.r * k, c1.g * k, c1.b * k, c1.a)
	_shell(w, s, _row_at(s, -0.06), thick, color)
	var wt := HumanoidMesh._w(HumanoidMesh.HEAD)
	# nó na frente, em cima da testa, por fora da casca
	var kp := _point(0.062, 0.12, f)
	var kn := (kp - Vector3(0, -0.02, 0)).normalized()
	var knot := C + kp + kn * (float(thick.call(0.062, 0.12, kp)) - 0.002)
	var kb := Basis(Vector3.RIGHT, -0.5) * Basis(Vector3.FORWARD, 0.5)
	w.ellipsoid(knot, Vector3(0.022, 0.014, 0.009), c2, wt, kb)
	w.ellipsoid(knot + Vector3(0.016, 0.006, 0.004), Vector3(0.016, 0.01, 0.008), c1, wt, kb * Basis(Vector3.FORWARD, -0.9))


static func _facial_hair(w: HumanoidMesh.W, s: Dictionary, f: Dictionary, a: Dictionary, hair: Color) -> void:
	var kind := String(a.get("facial_hair", ""))
	if kind == "":
		return
	var col := Color(hair.r, hair.g, hair.b, HumanoidMesh.K_HAIR)
	var thick := func(y: float, ph: float, p: Vector3) -> float:
		var c := cos(ph)
		if c < 0.2:
			return -1.0
		var ax := absf(p.x)
		if kind == "mustache":
			# do nariz até a borda do lábio, descendo e afinando para os cantos da boca
			var u := ax / 0.027
			var top := -0.0445 - 0.004 * u * u
			var bot := -0.0532 - 0.005 * pow(u, 1.5)
			var sd := minf(minf(y - bot, top - y) / 0.002, (1.0 - u) * 0.027 / 0.003)
			if sd <= 0.0:
				return maxf(sd * 0.002, -0.004)
			return 0.0042 * (1.0 - 0.55 * u * u) * minf(sd, 1.0)
		# barba: mandíbula, queixo e bochechas de baixo, sem os lábios
		var lips := _g2(p.x, y + 0.06, 0.03, 0.011)
		var m2 := smoothstep(-0.02, -0.04, y) * (1.0 - smoothstep(0.35, 0.6, lips))
		return 0.006 * m2 if m2 > 0.05 else -1.0
	var color := func(y: float, ph: float, p: Vector3) -> Color:
		return col
	_shell(w, s, s.ys.size() - 1, thick, color)


static func _headwear(w: HumanoidMesh.W, s: Dictionary, f: Dictionary, a: Dictionary, extras: Array) -> void:
	var wt := HumanoidMesh._w(HumanoidMesh.HEAD)
	if "hood" in extras:
		_hood(w, s, f, HumanoidMesh._c(a.top, HumanoidMesh.K_FABRIC))
		return
	if "cap" in extras:
		var cc := HumanoidMesh._c("#2E3238" if a.outfit == "tactical" else a.top, HumanoidMesh.K_FABRIC, 0.9)
		var line := func(ph: float) -> float:
			return lerpf(0.04, 0.012, smoothstep(0.4, 1.6, absf(ph)))
		var thick := func(y: float, ph: float, p: Vector3) -> float:
			var sd := (y - float(line.call(ph))) / 0.006
			return 0.012 * minf(sd, 1.0) if sd > 0.0 else maxf(sd * 0.004, -0.004)
		var color := func(y: float, ph: float, p: Vector3) -> Color:
			var seam := absf(sin(ph * 3.0)) < 0.06 and y > 0.05
			return Color(cc.r * 0.8, cc.g * 0.8, cc.b * 0.8, cc.a) if seam else cc
		_shell(w, s, _row_at(s, 0.0), thick, color)
		_rim(w, f, line, 0.0045, 0.0042, Color(cc.r * 0.85, cc.g * 0.85, cc.b * 0.85, cc.a))
		w.ellipsoid(C + Vector3(0, 0.132, 0.004), Vector3(0.008, 0.004, 0.008), cc, wt)
		_brim(w, f, cc, 0.04, 0.072, 0.95, 0.12)
	elif "cap_flat" in extras:
		var fc := HumanoidMesh._c("#5C5446", HumanoidMesh.K_FABRIC)
		var line2 := func(ph: float) -> float:
			return lerpf(0.044, 0.02, smoothstep(0.4, 1.6, absf(ph)))
		var thick2 := func(y: float, ph: float, p: Vector3) -> float:
			var sd := (y - float(line2.call(ph))) / 0.006
			if sd <= 0.0:
				return maxf(sd * 0.004, -0.004)
			# boina: chata em cima e cheia na frente, caindo sobre a aba
			var front := smoothstep(-0.3, 1.0, cos(ph))
			return (0.008 + 0.024 * smoothstep(0.035, 0.115, y) * (0.35 + 0.65 * front)) * minf(sd, 1.0)
		var color2 := func(y: float, ph: float, p: Vector3) -> Color:
			var v := 0.94 + 0.06 * sin(ph * 23.0 + y * 310.0) * sin(ph * 5.0 - y * 120.0)
			return Color(fc.r * v, fc.g * v, fc.b * v, fc.a)
		_shell(w, s, _row_at(s, 0.015), thick2, color2)
		_rim(w, f, line2, 0.004, 0.0038, Color(fc.r * 0.82, fc.g * 0.82, fc.b * 0.82, fc.a))
		_brim(w, f, fc, 0.044, 0.036, 0.8, 0.34)


## Borda de boné ou capuz: tubo seguindo a linha `line(φ)` em volta da cabeça, `off` para fora da
## pele (esconde a borda da casca e dá acabamento). Com `phi_max` < π, só o arco da frente.
static func _rim(w: HumanoidMesh.W, f: Dictionary, line: Callable, off: float, radius: float, col: Color,
		phi_max: float = PI) -> void:
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var closed := phi_max >= PI
	var n := 48 if closed else 25
	for k in n:
		var ph := -PI + TAU * k / n if closed else lerpf(-phi_max, phi_max, k / float(n - 1))
		var y: float = float(line.call(ph)) + 0.0015
		var p := _point(y, ph, f)
		var nrm := (p - Vector3(0, -0.02, 0)).normalized()
		path.append(C + p + nrm * off)
		radii.append(radius)
	w.tube(path, radii, 6, col, HumanoidMesh._w(HumanoidMesh.HEAD), not closed, not closed, PackedColorArray(), closed)


## Aba de boné: placa curva na frente, saindo da linha do boné.
static func _brim(w: HumanoidMesh.W, f: Dictionary, col: Color, y0: float, length: float, spread: float, droop: float) -> void:
	var wt := HumanoidMesh._w(HumanoidMesh.HEAD)
	var top: Array = []
	var bot: Array = []
	var cols: Array = []
	var wts: Array = []
	var under := Color(col.r * 0.7, col.g * 0.7, col.b * 0.7, col.a)
	var ncol := 11
	for k in 5:
		var t := k / 4.0
		var rt := PackedVector3Array()
		var rb := PackedVector3Array()
		var crow := PackedColorArray()
		var wrow: Array = []
		for j in ncol:
			var u := lerpf(-spread, spread, j / float(ncol - 1))
			var edge := _point(y0, u, f) + Vector3(0, 0, -0.012 * cos(u))
			var reach := length * (1.0 - 0.75 * pow(absf(u) / spread, 2.0)) * t
			var p := edge + Vector3(sin(u) * 0.2, 0.0, -cos(u)) * reach
			p.y = y0 - droop * reach - 0.012 * pow(absf(u) / spread, 2.0) * t
			rt.append(C + p + Vector3(0, 0.0015, 0))
			rb.append(C + p - Vector3(0, 0.0015, 0))
			crow.append(col)
			wrow.append(wt)
		top.append(rt)
		bot.append(rb)
		cols.append(crow)
		wts.append(wrow)
	w.grid(top, cols, wts, false, false, [], C + Vector3(0, -0.3, 0))
	var ucols: Array = []
	for crow: PackedColorArray in cols:
		var u2 := PackedColorArray()
		for c in crow:
			u2.append(under)
		ucols.append(u2)
	w.grid(bot, ucols, wts, false, true, [], C + Vector3(0, 0.3, 0))


## Capuz levantado: casca folgada sobre a cabeça, aberta em volta do rosto (com bainha), caindo
## atrás e dos lados até o pescoço, onde o moletom continua.
static func _hood(w: HumanoidMesh.W, s: Dictionary, f: Dictionary, col: Color) -> void:
	var rim := Color(col.r * 0.78, col.g * 0.78, col.b * 0.78, col.a)
	# abertura: > 0 dentro (na frente, abaixo da testa)
	var opening := func(y: float, ph: float) -> float:
		return minf((cos(ph) - 0.62) / 0.12, (0.072 - y) / 0.012)
	var loose := func(y: float, ph: float) -> float:
		var c := cos(ph)
		return 0.017 + 0.012 * smoothstep(-0.05, 0.1, y) * (0.5 - 0.5 * c) \
			+ 0.03 * smoothstep(-0.04, -0.12, y) * smoothstep(0.45, -0.4, c)
	var last := _row_at(s, -0.1)
	var thick := func(y: float, ph: float, p: Vector3) -> float:
		var g: float = opening.call(y, ph)
		if g > 0.0:
			return maxf(-g * 0.004, -0.004)
		return float(loose.call(y, ph)) * minf(-g + 0.25, 1.0)
	var color := func(y: float, ph: float, p: Vector3) -> Color:
		return rim if float(opening.call(y, ph)) > -0.9 else col
	_shell(w, s, last, thick, color)
	# bainha da abertura: dos dois lados do queixo, subindo pela bochecha e passando pela testa
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var steps := 21
	for k in steps:
		var t := k / float(steps - 1)
		var y: float
		var ph: float
		if t < 0.3:
			y = lerpf(-0.1, 0.06, t / 0.3)
			ph = -acos(0.62)
		elif t > 0.7:
			y = lerpf(0.06, -0.1, (t - 0.7) / 0.3)
			ph = acos(0.62)
		else:
			var u := (t - 0.3) / 0.4
			y = 0.072 + 0.006 * sin(PI * u)
			ph = lerpf(-acos(0.62), acos(0.62), u)
		var p := _point(y, ph, f)
		var nrm := (p - Vector3(0, -0.02, 0)).normalized()
		path.append(C + p + nrm * (float(loose.call(y, ph)) * 0.85))
		radii.append(0.0075)
	w.tube(path, radii, 7, rim, HumanoidMesh._w(HumanoidMesh.HEAD), true, true)
	# caimento: da borda de baixo do capuz até a gola, só atrás e dos lados (a frente fica aberta)
	var ys: PackedFloat32Array = s.ys
	var ph_all: PackedFloat32Array = s.ph
	var src: PackedVector3Array = s.pts[last]
	var nrm_row: PackedVector3Array = s.nrm[last]
	var sel: Array[int] = []
	for j in ph_all.size():
		if cos(ph_all[j]) < 0.66:
			sel.append(j)
	sel.sort_custom(func(x: int, y: int) -> bool: return fposmod(ph_all[x], TAU) < fposmod(ph_all[y], TAU))
	var pts: Array = []
	var cols: Array = []
	var wts: Array = []
	for k in 5:
		var t := k / 4.0
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		var wrow: Array = []
		for j in sel:
			var ph := ph_all[j]
			var top := src[j] + nrm_row[j] * float(loose.call(ys[last], ph))
			var collar := Vector3(0.1 * sin(ph), -0.19, -0.085 * cos(ph) + 0.012)
			var p := top.lerp(collar, t)
			p += Vector3(sin(ph), 0, -cos(ph)) * 0.012 * sin(PI * t)     # barriga do pano
			row.append(C + p)
			crow.append(col)
			wrow.append(HumanoidMesh._w(HumanoidMesh.HEAD, 1.0 - t, HumanoidMesh.NECK, t) if t < 0.75
				else HumanoidMesh._w(HumanoidMesh.NECK, 0.5, HumanoidMesh.CHEST, 0.5))
		pts.append(row)
		cols.append(crow)
		wts.append(wrow)
	w.grid(pts, cols, wts, false, false, [], C + Vector3(0, -0.1, 0))


static func _glasses(w: HumanoidMesh.W, f: Dictionary) -> void:
	var frame := Color(0.16, 0.1, 0.07, HumanoidMesh.K_LEATHER)
	var wt := HumanoidMesh._w(HumanoidMesh.HEAD)
	var z_front := 0.0
	for sx: float in [-1.0, 1.0]:
		var cx := 0.0322 * sx
		var surf := face_at(cx, -0.003, f)
		z_front = surf.z - 0.012
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		for k in 16:
			var t := TAU * k / 16.0
			var px := cos(t) * 0.0215
			var py := sin(t) * 0.0155
			path.append(C + Vector3(cx + px, -0.004 + py, z_front + 0.002 * absf(px) / 0.02))
			radii.append(0.0016)
		w.tube(path, radii, 5, frame, wt, false, false, PackedColorArray(), true)
		# haste até a orelha
		var hw := _prof(0.0, f).z
		var arm := PackedVector3Array([C + Vector3(cx + 0.0215 * sx, 0.0, z_front + 0.002),
			C + Vector3((hw + 0.004) * sx, 0.002, -0.04), C + Vector3((hw + 0.003) * sx, -0.004, 0.012)])
		w.tube(arm, PackedFloat32Array([0.0014, 0.0014, 0.0012]), 4, frame, wt)
	var bridge := PackedVector3Array([C + Vector3(-0.0107, 0.0005, z_front), C + Vector3(0, 0.003, z_front - 0.002),
		C + Vector3(0.0107, 0.0005, z_front)])
	w.tube(bridge, PackedFloat32Array([0.0015, 0.0015, 0.0015]), 4, frame, wt, false)
