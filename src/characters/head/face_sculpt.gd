class_name FaceSculpt
extends RefCounted
## A forma da cabeça: perfil, relevo do rosto, cor da pele e a que ossos do rosto cada ponto obedece.
##
## A pele é uma grade de fatias horizontais: para cada altura, `PROFILE` diz quanto a cabeça vai para
## a frente, para trás e para os lados, e `relief` esculpe a frente (testa, órbitas, nariz, maçãs,
## lábios, queixo). A fatia da linha da boca existe duas vezes, uma em cada lábio: é por ali que a
## boca abre. Traços de cada pessoa em `params` (characters.json, "face").
##
## Coordenadas relativas a C (centro da cabeça em repouso), olhando para −Z, direita em +X.
## Dois níveis de detalhe: HERO (elenco da história) e CROWD (gente da rua).

const C := Vector3(0, 1.705, 0)
const HERO := 0
const CROWD := 1

# alturas dos traços do rosto
const BROW_Y := 0.0195
const EYE := Vector3(0.0322, -0.003, -0.0640)     # centro do globo ocular direito
const EYE_R := 0.0138
const NOSE_Y := -0.0365      # ponta do nariz
const BASE_Y := -0.0455      # base do nariz
const UPPER_Y := -0.0595     # lábio de cima
const MOUTH_Y := -0.0645     # linha entre os lábios
const LOWER_Y := -0.0705     # lábio de baixo
const CREASE_Y := -0.0795    # vinco entre o lábio e o queixo
const CHIN_Y := -0.0965

const COLS := [88, 28]       # colunas em volta, por nível de detalhe (mais juntas no rosto)
# perfil por altura: [y, frente, trás, meia-largura]
const PROFILE := [
	[0.120, 0.000, 0.000, 0.000],
	[0.114, 0.035, 0.046, 0.034],
	[0.100, 0.0595, 0.076, 0.054],
	[0.080, 0.0760, 0.094, 0.067],
	[0.055, 0.0855, 0.103, 0.0755],
	[0.030, 0.0890, 0.106, 0.0785],
	[0.008, 0.0885, 0.105, 0.0780],
	[-0.015, 0.0875, 0.099, 0.0755],
	[-0.035, 0.0870, 0.088, 0.0715],
	[-0.055, 0.0870, 0.071, 0.0665],
	[-0.075, 0.0855, 0.051, 0.0600],
	[-0.092, 0.0815, 0.031, 0.0515],
	[-0.106, 0.0745, 0.012, 0.0405],
	[-0.116, 0.0615, -0.006, 0.0295],
	[-0.123, 0.0420, -0.018, 0.0165],
	[-0.126, 0.0300, -0.022, 0.0000],
]
# alturas que caem exatamente numa fatia
const KEY_ROWS := [BROW_Y, -0.003, NOSE_Y, BASE_Y, UPPER_Y, MOUTH_Y, LOWER_Y, CREASE_Y, CHIN_Y]
const CROWD_ROWS := [0.12, 0.112, 0.096, 0.074, 0.056, 0.038, BROW_Y, 0.008, -0.003, -0.014, -0.0255, NOSE_Y,
	-0.0415, BASE_Y, -0.0535, UPPER_Y, MOUTH_Y, LOWER_Y, CREASE_Y, -0.088, CHIN_Y, -0.1075, -0.118, -0.126]
const DEFAULT := {"width": 1.0, "jaw": 1.0, "chin": 1.0, "nose_w": 1.0, "nose_len": 1.0,
	"lips": 1.0, "cheek": 1.0, "brow": 1.0, "eyes": "#3B2416", "age": 0.0, "fem": 0.0,
	"eye_open": 1.0, "eye_tilt": 1.0, "mouth_w": 1.0, "stubble": 0.45}

const LIP_TONE := Color(0.56, 0.22, 0.21)


static func params(a: Dictionary) -> Dictionary:
	var f := DEFAULT.duplicate()
	var d: Dictionary = a.get("face", {})
	for k in d:
		f[k] = d[k]
	return f


# ------------------------------------------------------------------ forma

## Perfil na altura y: x = frente, y = trás, z = meia-largura.
static func profile(y: float, f: Dictionary) -> Vector3:
	var n := PROFILE.size()
	var i := 0
	while i < n - 2 and y < float(PROFILE[i + 1][0]):
		i += 1
	var y0: float = PROFILE[i][0]
	var y1: float = PROFILE[i + 1][0]
	var t := clampf((y0 - y) / (y0 - y1), 0.0, 1.0)
	var out := Vector3()
	for k in 3:
		out[k] = _catmull(PROFILE[maxi(i - 1, 0)][k + 1], PROFILE[i][k + 1], PROFILE[i + 1][k + 1],
			PROFILE[mini(i + 2, n - 1)][k + 1], t)
	var jaw := lerpf(1.0, float(f.jaw) * (1.0 - 0.07 * float(f.fem)), smoothstep(-0.035, -0.095, y)) \
		* lerpf(1.0, 1.0 - 0.13 * float(f.fem), smoothstep(-0.094, -0.114, y))
	out.x = maxf(0.0, out.x)
	out.z = maxf(0.0, out.z * float(f.width) * jaw)
	return out


static func _catmull(p0: float, p1: float, p2: float, p3: float, t: float) -> float:
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t)


## Gaussiana 2D centrada em zero.
static func _g(dx: float, dy: float, sx: float, sy: float) -> float:
	return exp(-(dx * dx) / (2.0 * sx * sx) - (dy * dy) / (2.0 * sy * sy))


## Sulco entre a bochecha e a boca, da asa do nariz até fora do canto dos lábios (0 a 1).
static func fold(ax: float, y: float) -> float:
	if y > -0.036 or y < -0.077:
		return 0.0
	var xf := 0.0200 + (-0.038 - y) * 0.36
	var win := smoothstep(-0.036, -0.043, y) * smoothstep(-0.077, -0.066, y)
	return exp(-(ax - xf) * (ax - xf) / (2.0 * 0.0026 * 0.0026)) * win


## Meia-largura da boca.
static func mouth_w(f: Dictionary) -> float:
	return 0.0243 * float(f.mouth_w) * (1.0 - 0.03 * float(f.fem))


## Direção (φ) do canto da boca: a coluna da grade que cai ali é onde os dois lábios se juntam.
static func corner_angle(f: Dictionary) -> float:
	return asin(clampf(mouth_w(f) / profile(MOUTH_Y, f).z, 0.0, 0.95))


## r² das elipses dos lábios (< 1 = dentro): x = de cima (com o arco do cupido), y = de baixo.
static func lip_r2(x: float, y: float, f: Dictionary) -> Vector2:
	var lw := mouth_w(f)
	var lh := float(f.lips) * (1.0 + 0.16 * float(f.fem))
	var ax := absf(x)
	var u := ax / lw
	# contorno de cima: sobe até o arco do cupido e desce num V no meio
	var top := (0.0068 * lh) * pow(maxf(0.0, 1.0 - u * u), 0.8) \
		+ 0.0011 * exp(-(ax - 0.0055) * (ax - 0.0055) / 1.8e-5) - 0.0012 * exp(-x * x / 7e-6)
	var bot := (0.0088 * lh) * pow(maxf(0.0, 1.0 - u * u * 1.12), 0.72)
	var dy := y - MOUTH_Y
	var up := 4.0
	var lo := 4.0
	if u < 1.0:
		up = dy / maxf(top, 0.0004) if dy >= 0.0 else 4.0
		lo = -dy / maxf(bot, 0.0004) if dy <= 0.0 else 4.0
	return Vector2(up * up, lo * lo)


## Relevo do rosto (metros para a frente) no ponto (x, y) da frente da cabeça.
static func relief(x: float, y: float, f: Dictionary) -> float:
	var ax := absf(x)
	var fem := float(f.fem)
	var age := float(f.age)
	var d := 0.0
	if y > -0.075:
		# arco das sobrancelhas, glabela e raiz do nariz
		d += 0.0040 * float(f.brow) * (1.0 - 0.6 * fem) * _g(ax - 0.027, y - 0.0185, 0.019, 0.0072)
		d += 0.0018 * (1.0 - 0.6 * fem) * _g(ax, y - 0.0205, 0.012, 0.009)
		d -= 0.0052 * _g(ax, y - 0.0015, 0.0105, 0.0085)
		# órbitas (mais fundas em cima, abrindo para a bochecha)
		var up := y > EYE.y
		d -= 0.0158 * _g(ax - 0.0325, y - EYE.y, 0.0178, 0.0088 if up else 0.0112)
		d += 0.0062 * float(f.cheek) * _g(ax - 0.0475, y + 0.0265, 0.0165, 0.0115)
	if y < 0.016 and y > -0.056:
		# nariz: cresce da raiz até a ponta e volta para o lábio embaixo dela
		var nl := float(f.nose_len)
		var nw := float(f.nose_w) * (1.0 - 0.06 * fem)
		var t := clampf((0.003 - y) / (0.003 - NOSE_Y), 0.0, 1.0)
		# por baixo, o contorno desce na ponta e na base das asas e sobe em arco sobre as narinas
		var arc := 0.0030 * _g(ax - 0.0080 * nw, 0.0, 0.0030, 1.0)
		var under := 1.0 - smoothstep(NOSE_Y - 0.0012 + arc, BASE_Y - 0.0015 + arc, y)
		var h := (0.0048 + 0.0170 * pow(t, 1.2)) * under * nl
		var half := (0.0056 + 0.0030 * t * t) * nw
		d += h * exp(-0.5 * pow(ax / half, 2.5)) * (1.0 - smoothstep(0.003, 0.015, y))
		d += 0.0026 * nl * _g(ax, y - NOSE_Y - 0.0005, 0.0060 * nw, 0.0050)
		d += 0.0088 * nl * _g(ax - 0.0136 * nw, y + 0.0408, 0.0048, 0.0046)      # asas
		d -= 0.0014 * _g(ax - 0.0205 * nw, y + 0.0405, 0.0024, 0.0055)           # vinco das asas
		d -= 0.0030 * _g(ax - 0.0070 * nw, y + 0.0452, 0.0032, 0.0016)           # narinas
	if y < 0.0:
		d += 0.0030 * _g(ax - 0.043, y + 0.053, 0.017, 0.015) * (1.0 + 0.3 * fem - 0.5 * age)   # bochechas
		d += 0.0072 * _g(ax, y + 0.0640, 0.0215, 0.0140)                         # arcada dos dentes
		d += 0.0010 * _g(ax - 0.0042, y + 0.0520, 0.0020, 0.0042) - 0.0010 * _g(ax, y + 0.0520, 0.0020, 0.0042)
		var lr := lip_r2(x, y, f)
		# lábios: volume cheio no meio, sumindo para os cantos
		var mw := mouth_w(f)
		var u := ax / mw
		var full := sqrt(maxf(0.0, 1.0 - u * u)) * float(f.lips)
		d += 0.0034 * pow(maxf(0.0, 1.0 - lr.x), 0.6) * full
		d += 0.0042 * pow(maxf(0.0, 1.0 - lr.y), 0.55) * full
		var gap := (y - MOUTH_Y) / 0.0015
		d -= 0.0030 * exp(-0.5 * gap * gap) * (1.0 - smoothstep(0.55, 1.1, u))
		d -= 0.0015 * _g(ax - mw * 1.08, y - MOUTH_Y, 0.0050, 0.0048)            # cantos
		d -= (0.0006 + 0.0018 * age) * fold(ax, y)
		d -= 0.0030 * _g(ax, y - CREASE_Y, 0.0170, 0.0036)
		d += 0.0105 * float(f.chin) * (1.0 - 0.3 * fem) * _g(ax, y - CHIN_Y, 0.0180, 0.0110)
		d += 0.0022 * age * _g(ax - 0.043, y + 0.086, 0.0110, 0.0110)            # pele que cai na mandíbula
	return d


## Ponto da pele na altura y e na direção φ (0 = frente, ±π = nuca).
static func point(y: float, ph: float, f: Dictionary) -> Vector3:
	var pr := profile(y, f)
	var s := sin(ph)
	var c := cos(ph)
	var rz := lerpf(pr.y, pr.x, smoothstep(-0.35, 0.35, c))
	var e := lerpf(1.0, 0.8, smoothstep(0.0, 1.0, c))
	var z := -rz * signf(c) * pow(absf(c), e)
	var x := pr.z * s
	if c > 0.0:
		z -= relief(x, y, f) * pow(c, 1.5)
	return Vector3(x, y, z)


## Ponto da pele na frente do rosto em (x, y).
static func face_at(x: float, y: float, f: Dictionary) -> Vector3:
	var hw := profile(y, f).z
	return point(y, asin(clampf(x / maxf(hw, 0.001), -1.0, 1.0)), f)


# ------------------------------------------------------------------ grade

static func rows(lod: int) -> PackedFloat32Array:
	if lod == CROWD:
		return PackedFloat32Array(CROWD_ROWS)
	var ys: Array[float] = []
	var y := 0.12
	while y > -0.126:
		ys.append(y)
		if y > 0.08:
			y -= 0.0100
		elif y > 0.03:
			y -= 0.0062
		elif y > -0.032:
			y -= 0.0042
		elif y > -0.083:
			y -= 0.0021                       # nariz e boca: fatias finas para o contorno ficar nítido
		else:
			y -= 0.0042 if y > -0.1 else 0.0060
	ys.append(-0.126)
	for k: float in KEY_ROWS:
		ys.append(k)
	ys.sort()
	ys.reverse()
	var out := PackedFloat32Array()
	for v in ys:
		if out.is_empty() or out[out.size() - 1] - v > 0.0014:
			out.append(v)
		elif KEY_ROWS.has(v):
			out[out.size() - 1] = v
	return out


## Densidade de colunas por direção (0 = frente, π = nuca): boca e nariz finos, nuca larga.
static func _density(a: float) -> float:
	var front := lerpf(1.55, 1.0, smoothstep(0.28, 0.5, a))
	return lerpf(lerpf(front, 0.62, smoothstep(0.8, 1.15, a)), 0.26, smoothstep(1.7, 2.5, a))


## Direções das colunas, de −π até perto de π (anel fechado, sem repetir). Uma cai na frente e uma
## em cada canto da boca.
static func columns(f: Dictionary, lod: int) -> PackedFloat32Array:
	var n := 400
	var acc := PackedFloat32Array([0.0])
	for k in n:
		acc.append(acc[k] + _density(PI * (k + 0.5) / n) * PI / n)
	var half := int(COLS[lod]) / 2
	var pos := PackedFloat32Array()
	var k := 0
	for j in half + 1:
		var target := acc[n] * j / half
		while k < n - 1 and acc[k + 1] < target:
			k += 1
		var t := (target - acc[k]) / maxf(acc[k + 1] - acc[k], 1e-9)
		pos.append(PI * (k + clampf(t, 0.0, 1.0)) / n)
	# estica as colunas da boca para a mais próxima cair no canto
	var corner := corner_angle(f)
	var jc := 1
	for j in range(1, half):
		if absf(pos[j] - corner) < absf(pos[jc] - corner):
			jc = j
	var old := pos[jc]
	for j in half + 1:
		if j <= jc:
			pos[j] *= corner / old
		else:
			pos[j] = lerpf(corner, PI, (pos[j] - old) / (PI - old))
	var out := PackedFloat32Array()
	for j in range(half, 0, -1):
		out.append(-pos[j])
	for j in half:
		out.append(pos[j])
	return out


## A pele em grade: alturas, direções, pontos, normais e pesos nos ossos, por fatia e coluna.
## `mouth` é o índice da fatia da boca no lábio de cima; a do lábio de baixo é a seguinte.
static func surface(f: Dictionary, lod: int = HERO) -> Dictionary:
	var ys := rows(lod)
	var ph := columns(f, lod)
	var pts: Array = []
	for y in ys:
		var row := PackedVector3Array()
		for p in ph:
			row.append(point(y, p, f))
		pts.append(row)
	var nrm := normals(pts, ys)
	var m := ys.find(MOUTH_Y)
	ys.insert(m, ys[m])
	pts.insert(m, (pts[m] as PackedVector3Array).duplicate())
	nrm.insert(m, (nrm[m] as PackedVector3Array).duplicate())
	var corner := corner_angle(f)
	# os lábios se encostam com uma sobra de meio milímetro: fechada, a boca não deixa fresta
	for side in 2:
		var row: PackedVector3Array = pts[m + side]
		for j in ph.size():
			var t := ph[j] / corner
			if absf(t) < 1.0:
				row[j] += Vector3(0.0, 0.0005 if side == 1 else -0.0005, 0.0006 if side == 1 else 0.0) * (1.0 - t * t)
		pts[m + side] = row
	var wts: Array = []
	for i in ys.size():
		var row: Array = []
		var src: PackedVector3Array = pts[i]
		for j in ph.size():
			row.append(weights(src[j], ph[j], corner, f, i > m))
		wts.append(row)
	return {"ys": ys, "ph": ph, "pts": pts, "nrm": nrm, "wts": wts, "mouth": m, "corner": corner}


## Normais lisas da grade em anel. As fatias não são igualmente espaçadas: a inclinação leva em conta
## a distância a cada vizinha, senão a luz mostra riscos onde o espaçamento muda.
static func normals(pts: Array, ys: PackedFloat32Array) -> Array:
	var n_rows := pts.size()
	var ncol := (pts[0] as PackedVector3Array).size()
	var out: Array = []
	for i in n_rows:
		var row: PackedVector3Array = pts[i]
		var above: PackedVector3Array = pts[maxi(i - 1, 0)]
		var below: PackedVector3Array = pts[mini(i + 1, n_rows - 1)]
		var h1 := maxf(ys[maxi(i - 1, 0)] - ys[i], 0.0)
		var h2 := maxf(ys[i] - ys[mini(i + 1, n_rows - 1)], 0.0)
		var wa := h2 * h2 if h2 > 0.0 else 1.0
		var wb := h1 * h1 if h1 > 0.0 else 1.0
		var nr := PackedVector3Array()
		for j in ncol:
			var dv := (below[j] - row[j]) * wb + (row[j] - above[j]) * wa
			var n := (dv * 1e5).cross((row[(j + 1) % ncol] - row[(j - 1 + ncol) % ncol]) * 1e2)
			var out_dir := row[j] - Vector3(0, -0.02, 0)
			if n.length_squared() < 1e-14:
				n = out_dir
			if n.dot(out_dir) < 0.0:
				n = -n
			nr.append(n.normalized())
		out.append(nr)
	return out


## Quanto cada osso move este ponto: mandíbula, lábios, cantos da boca e sobrancelhas; o que sobra é
## da cabeça (e um pouco do pescoço, embaixo do queixo). `lower`: do lado de baixo da linha da boca.
static func weights(p: Vector3, ph: float, corner: float, f: Dictionary, lower: bool) -> Dictionary:
	var neck := 0.3 * smoothstep(-0.095, -0.126, p.y)
	var c := cos(ph)
	if c <= -0.25 or p.y > 0.07:
		return {HumanoidMesh.HEAD: 1.0 - neck, HumanoidMesh.NECK: neck} if neck > 0.0 else {HumanoidMesh.HEAD: 1.0}
	var ax := absf(p.x)
	var t := absf(ph) / corner
	var edge := smoothstep(0.45, 1.0, t)
	var jaw := lerpf(1.0 if lower else 0.0, smoothstep(MOUTH_Y + 0.032, MOUTH_Y - 0.032, p.y), edge)
	jaw *= smoothstep(-0.25, 0.45, c) * (1.0 - 0.75 * smoothstep(-0.108, -0.124, p.y))
	var out := {}
	var used := 0.0
	if p.y < -0.02:
		var mw := mouth_w(f)
		var lips := 1.0 - smoothstep(0.55, 1.0, t)
		var up := 0.85 * lips * _g(0.0, p.y - UPPER_Y, 1.0, 0.0070) if not lower else 0.0
		var low := 0.85 * lips * _g(0.0, p.y - LOWER_Y, 1.0, 0.0062) if lower else 0.0
		var side := 0.85 * _g(ax - mw, p.y - MOUTH_Y, 0.0085, 0.0095) + 0.34 * _g(ax - 0.037, p.y + 0.045, 0.0120, 0.0115)
		if up > 0.01:
			out[HumanoidMesh.LIP_UP] = up
		if low > 0.01:
			out[HumanoidMesh.LIP_LOW] = low
		if side > 0.01:
			out[HumanoidMesh.MOUTH_R if p.x > 0.0 else HumanoidMesh.MOUTH_L] = side
		used = up + low + side
	elif p.y > 0.0:
		var b := 0.92 * _g(ax - 0.028, p.y - BROW_Y, 0.0195, 0.0085) + 0.35 * _g(ax - 0.02, p.y - 0.036, 0.02, 0.011)
		var right := smoothstep(-0.009, 0.009, p.x)
		if b * right > 0.01:
			out[HumanoidMesh.BROW_R] = b * right
		if b * (1.0 - right) > 0.01:
			out[HumanoidMesh.BROW_L] = b * (1.0 - right)
		used = b
	if used > 0.95:
		for k: int in out:
			out[k] *= 0.95 / used
		used = 0.95
	var rest := 1.0 - used
	if rest * jaw > 0.004:
		out[HumanoidMesh.JAW] = rest * jaw
	out[HumanoidMesh.HEAD] = maxf(rest * (1.0 - jaw) * (1.0 - neck), 0.0001)
	if neck > 0.0:
		out[HumanoidMesh.NECK] = rest * (1.0 - jaw) * neck
	return out


# ------------------------------------------------------------------ cor da pele

## O que muda na cor da pele neste ponto: x = lábio, y = escuro (linha da boca, narinas), z = sombra
## (órbita, olheira, sulcos, barba por fazer), w = corado da bochecha. Ver `tint`.
static func mask_at(x: float, y: float, c: float, f: Dictionary) -> Vector4:
	if c < 0.1 or y > 0.03:
		return Vector4.ZERO
	var fem := float(f.fem)
	var age := float(f.age)
	var ax := absf(x)
	var lr := lip_r2(x, y, f)
	var u := ax / mouth_w(f)
	var lip := maxf(1.0 - smoothstep(0.72, 1.05, lr.x), 1.0 - smoothstep(0.72, 1.05, lr.y)) * (1.0 - smoothstep(0.86, 0.99, u))
	var gap := (y - MOUTH_Y) / 0.0012
	var dark := 0.60 * exp(-0.5 * gap * gap) * (1.0 - 0.5 * smoothstep(0.8, 1.0, u)) * (1.0 - smoothstep(1.0, 1.1, u))
	dark = maxf(dark, 0.72 * _g(ax - 0.0070 * float(f.nose_w), y + 0.0453, 0.0026, 0.0013))
	var shade := 0.10 * _g(ax - 0.032, y + 0.003, 0.0165, 0.0095)
	shade += (0.02 + 0.08 * age) * _g(ax - 0.033, y + 0.0195, 0.0125, 0.0045)
	shade += (0.04 + 0.10 * age) * fold(ax, y)
	shade += 0.07 * _g(ax - 0.0195 * float(f.nose_w), y + 0.0425, 0.0026, 0.0055)
	shade -= 0.12 * _g(ax, y + 0.0425, 0.0105 * float(f.nose_w), 0.0030)        # luz que volta do lábio para baixo do nariz
	if fem < 0.5:
		# barba por fazer: buço, queixo e mandíbula
		var zone := smoothstep(-0.043, -0.056, y) * (1.0 - lip) * (1.0 - 0.9 * _g(ax - 0.046, y + 0.045, 0.016, 0.014))
		shade += 0.17 * float(f.stubble) * zone * smoothstep(0.1, 0.35, c)
	var blush := (0.05 + 0.08 * fem) * _g(ax - 0.046, y + 0.034, 0.0170, 0.0130)
	return Vector4(lip, dark, shade, blush)


## Cor da pele com o que `mask_at` marcou.
static func tint(skin: Color, m: Vector4, fem: float) -> Color:
	var col := Color(skin.r, skin.g, skin.b)
	if m != Vector4.ZERO:
		col = col.lerp(Color(skin.r, skin.g * 0.72, skin.b * 0.72), m.w)
		col = Color(col.r * (1.0 - m.z), col.g * (1.0 - m.z * 1.02), col.b * (1.0 - m.z * 0.94))
		col = col.lerp(skin.lerp(LIP_TONE, 0.25 + 0.25 * fem), m.x)
		col = col.lerp(Color(skin.r * 0.24, skin.g * 0.15, skin.b * 0.15), m.y)
	col.a = HumanoidMesh.K_SKIN
	return col
