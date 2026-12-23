class_name HeadHair
extends RefCounted
## Cabelo e barba: cascas sobre a pele da cabeça (FaceSculpt.surface), recortadas pela linha do
## cabelo ou pelo desenho da barba, com os mesmos pesos da pele de baixo (a barba acompanha a
## mandíbula). `shell` também veste bonés, capuz e lenço (Headwear).


const LONG_TOP := 0.034        # o cabelo comprido, em relação ao centro da cabeça: onde nasce...
const LONG_LOW := -0.212       # ... e onde acaba, atrás
# altura, meia-largura, distância até a nuca, até onde vem para a frente (atrás da orelha, some; no ombro, volta)
const FALL := [[0.034, 0.080, 0.101, 1.34], [0.012, 0.081, 0.103, 1.32], [-0.022, 0.080, 0.101, 1.20], [-0.07, 0.077, 0.097, 1.34],
	[-0.12, 0.076, 0.099, 1.52], [-0.17, 0.084, 0.116, 1.52], [-0.212, 0.093, 0.133, 1.44]]


## Altura da linha do cabelo em cada direção em volta da cabeça (0 = frente, ±π = nuca).
static func hairline(ph: float, f: Dictionary) -> float:
	var a := absf(ph)
	var back := 0.004 * float(f.age) * (1.0 - float(f.fem))      # recua um pouco com a idade
	# frente, entradas, têmpora, costeleta (na frente da orelha), em cima da orelha, atrás dela e nuca
	var keys := [[0.0, 0.064 + back], [0.34, 0.0655 + back], [0.60, 0.0700 + back], [0.84, 0.056], [1.06, 0.040],
		[1.24, 0.008], [1.37, -0.018], [1.47, -0.014], [1.58, 0.024], [1.90, 0.026], [2.06, -0.012], [2.26, -0.060], [2.6, -0.078], [PI, -0.080]]
	if float(f.fem) > 0.5:
		keys = [[0.0, 0.061], [0.45, 0.062], [0.85, 0.050], [1.2, 0.020], [1.42, -0.004], [1.52, 0.006], [1.62, 0.024],
			[1.92, 0.024], [2.12, -0.018], [2.36, -0.058], [2.7, -0.076], [PI, -0.078]]
	for i in keys.size() - 1:
		var k1: Array = keys[i + 1]
		if a <= float(k1[0]):
			var k0: Array = keys[i]
			var t := (a - float(k0[0])) / (float(k1[0]) - float(k0[0]))
			return lerpf(float(k0[1]), float(k1[1]), smoothstep(0.0, 1.0, t))
	return float(keys[keys.size() - 1][1])


## Casca sobre a pele: `thick(y, φ, p)` metros para fora (≤ 0 fica por dentro: não aparece), da
## primeira linha até a linha `last`; quadrados sem nenhum canto para fora são descartados. Valores
## negativos proporcionais à distância até a borda deixam a borda lisa (cruza a pele no lugar certo,
## em vez de seguir a grade em degraus). `still`: presa só à cabeça, em vez de aos ossos da pele.
## `edge(φ)`: altura em que a casca termina; cada coluna acaba exatamente ali, sem degrau nenhum.
static func shell(w: HumanoidMesh.W, s: Dictionary, last: int, thick: Callable, color: Callable, still: bool = false,
		edge: Callable = Callable()) -> void:
	var ys: PackedFloat32Array = s.ys
	var ph: PackedFloat32Array = s.ph
	var ncol := ph.size()
	var mouth: int = s.mouth
	var ends := _edge_of(ys, ph, last, edge)     # por coluna: última fatia (fracionária)
	var pts: Array = []
	var cols: Array = []
	var wts: Array = []
	var out: Array = []          # espessura por ponto (para o recorte)
	for i in last + 1:
		var src: PackedVector3Array = s.pts[i]
		var nrm: PackedVector3Array = s.nrm[i]
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		var trow := PackedFloat32Array()
		var wrow: Array = []
		for j in ncol:
			trow.append(thick.call(ys[i], ph[j], src[j]))
		_close_top(trow, src)
		var tip := src[0].y > 0.06 and Vector2(src[0].x, src[0].z).length() < 0.003
		for j in ncol:
			var p := src[j]
			var out_dir := Vector3.UP if tip else nrm[j]
			var y := ys[i]
			var from := i
			if float(i) > ends[j]:
				# abaixo da borda: a coluna inteira se junta no ponto em que ela cruza a linha
				from = ceili(ends[j])
				var k := 1.0 - (from - ends[j])
				p = (s.pts[from - 1] as PackedVector3Array)[j].lerp((s.pts[from] as PackedVector3Array)[j], k)
				out_dir = (s.nrm[from - 1] as PackedVector3Array)[j].lerp((s.nrm[from] as PackedVector3Array)[j], k).normalized()
				y = lerpf(ys[from - 1], ys[from], k)
				trow[j] = 0.0002
			var t := trow[j]
			row.append(FaceSculpt.C + p + out_dir * (t if t > 0.0 else maxf(t, -0.004)))
			crow.append(color.call(y, ph[j], p))
			wrow.append(HumanoidMesh._w(HumanoidMesh.HEAD) if still else (s.wts[from] as Array)[j])
		pts.append(row)
		cols.append(crow)
		wts.append(wrow)
		out.append(trow)
	var keep := func(i: int, j: int) -> bool:
		if i == mouth:
			return false          # entre os lábios não passa casca nenhuma
		var j1 := (j + 1) % ncol
		if float(i) >= ends[j] and float(i) >= ends[j1]:
			return false
		return (out[i] as PackedFloat32Array)[j] > 0.0 or (out[i] as PackedFloat32Array)[j1] > 0.0 \
			or (out[i + 1] as PackedFloat32Array)[j] > 0.0 or (out[i + 1] as PackedFloat32Array)[j1] > 0.0
	w.grid(pts, cols, wts, true, false, [], FaceSculpt.C, keep)


## Em que fatia (fracionária) cada coluna cruza a borda da casca. Sem borda, nunca.
static func _edge_of(ys: PackedFloat32Array, ph: PackedFloat32Array, last: int, edge: Callable) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for a in ph:
		if not edge.is_valid():
			out.append(INF)
			continue
		var y: float = edge.call(a)
		var i := 1
		while i < last and ys[i] > y:
			i += 1
		out.append(i - 1 + clampf((ys[i - 1] - y) / maxf(ys[i - 1] - ys[i], 0.00001), 0.05, 1.0) if ys[i] <= y else INF)
	return out


## No alto da cabeça todos os lados se encontram num ponto: ali a espessura vai virando uma só, ou a
## casca se abriria numa fenda.
static func _close_top(thick: PackedFloat32Array, src: PackedVector3Array) -> void:
	var near := Vector2(src[0].x, src[0].z).length()
	if near > 0.055 or src[0].y < 0.06:
		return
	var sum := 0.0
	for t in thick:
		if t <= 0.0:
			return
		sum += t
	var k := smoothstep(0.055, 0.012, near)
	for j in thick.size():
		thick[j] = lerpf(thick[j], sum / thick.size(), k)


## Primeira fatia na altura `y` ou abaixo dela.
static func row_at(s: Dictionary, y: float) -> int:
	var ys: PackedFloat32Array = s.ys
	for i in ys.size():
		if ys[i] <= y:
			return i
	return ys.size() - 1


## O penteado deixa cabelo à mostra (careca e lenço, não).
static func has_hair(style: String) -> bool:
	return style not in ["bald", "wrap"]


## `flat`: amassado debaixo do boné ou do capuz, só uma faixa aparece.
static func hair(w: HumanoidMesh.W, s: Dictionary, f: Dictionary, style: String, col: Color, flat: bool, lod: int) -> void:
	var depth := {"short": 0.0105, "buzz": 0.0032, "curly": 0.021, "bun": 0.0060, "long": 0.0085}.get(style, 0.01) as float
	if flat:
		depth = minf(depth, 0.0055)
	var curly := style == "curly" and not flat
	var long := style == "long"
	# por coluna: a altura da linha do cabelo e quanto encurtar a distância até ela onde ela é íngreme
	var line := {}
	for ph: float in s.ph:
		var slope := (hairline(ph + 0.03, f) - hairline(ph - 0.03, f)) / (0.06 * 0.078)
		line[ph] = Vector2(hairline(ph, f), 1.0 / sqrt(1.0 + slope * slope))
	var thick := func(y: float, ph: float, _p: Vector3) -> float:
		var at: Vector2 = line[ph]
		var sd := (y - at.x) * at.y / 0.007         # 1 = 7 mm para dentro do cabelo
		if sd <= 0.0:
			return maxf(sd * 0.004, -0.004)
		var t := depth * (0.75 + 0.35 * smoothstep(-0.02, 0.09, y))
		if curly:
			t += 0.0035 * sin(ph * 15.0 + y * 85.0) * sin(ph * 9.0 - y * 140.0) + 0.006 * smoothstep(0.02, 0.1, y)
		elif long:
			t *= 1.0 - 0.7 * smoothstep(0.045, 0.0, y) * smoothstep(0.1, -0.3, cos(ph))      # atrás, some por baixo do comprido
		return t * minf(sd, 1.0)
	var color := func(y: float, ph: float, _p: Vector3) -> Color:
		var v := 0.92 + 0.1 * sin(ph * 31.0 + y * 400.0) * sin(ph * 7.0)
		return Color(col.r * v, col.g * v, col.b * v, HumanoidMesh.K_HAIR)
	shell(w, s, row_at(s, -0.082), thick, color, false, hairline.bind(f))
	if style in ["short", "buzz", "curly"]:
		_nape(w, float(f.fem), depth * 0.72, col, lod)
	if style == "bun" and not flat:
		_bun(w, col, lod)
	elif style == "long":
		_long(w, s, f, col, lod)


## Cabelo da nuca: desce do crânio pelo pescoço, até uma linha reta com os cantos arredondados. A
## última fila de pontos segue a linha, para a borda sair lisa.
static func _nape(w: HumanoidMesh.W, fem: float, depth: float, col: Color, lod: int) -> void:
	var rows := 9 if lod == FaceSculpt.HERO else 5
	var n := 19 if lod == FaceSculpt.HERO else 9
	var scale := HumanoidMesh.neck_scale(fem, 1.04)
	var top := FaceSculpt.C.y - 0.040
	var low := FaceSculpt.C.y - lerpf(0.104, 0.094, fem)
	var pts: Array = []
	var cols: Array = []
	var wts: Array = []
	for i in rows:
		var v := float(i) / (rows - 1)
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		var wrow: Array = []
		for j in n:
			var u := lerpf(-1.0, 1.0, float(j) / (n - 1))
			var a := u * lerpf(1.18, 0.94, smoothstep(0.0, 0.8, v))      # em cima, da largura do cabelo; embaixo, mais estreita
			var y := lerpf(top, low + 0.022 * pow(absf(u), 6.0), v)
			var ring := HumanoidMesh.neck_at(y, scale)
			# afina nas bordas; em cima, engrossa para emendar com a curva do crânio
			var t := depth * minf(1.0, (1.0 - v) * 5.0) * minf(1.0, (1.0 - absf(u)) * 6.0) + 0.0007
			t += 0.0085 * pow(maxf(0.0, 1.0 - v * 1.7), 2.0) * (1.0 - u * u)
			var nrm := Vector3(sin(a) / ring.y, 0.0, cos(a) / ring.z).normalized()
			row.append(Vector3(sin(a) * ring.y, y, ring.x + cos(a) * ring.z) + nrm * t)
			var tone := 0.92 + 0.1 * sin(a * 31.0 + y * 400.0) * sin(a * 7.0)
			crow.append(Color(col.r * tone, col.g * tone, col.b * tone, HumanoidMesh.K_HAIR))
			wrow.append(HumanoidMesh.neck_weights(y))
		pts.append(row)
		cols.append(crow)
		wts.append(wrow)
	w.grid(pts, cols, wts, false, true, [], Vector3(0, 1.6, 0))


static func _bun(w: HumanoidMesh.W, col: Color, lod: int) -> void:
	var wt := HumanoidMesh._w(HumanoidMesh.HEAD)
	var bc := FaceSculpt.C + Vector3(0, 0.05, 0.104)
	w.ellipsoid(bc, Vector3(0.034, 0.03, 0.028), Color(col.r, col.g, col.b, HumanoidMesh.K_HAIR), wt, Basis.IDENTITY, lod == FaceSculpt.CROWD)
	if lod == FaceSculpt.CROWD:
		return
	# laço na base do coque
	var ring := PackedVector3Array()
	var rad := PackedFloat32Array()
	for k in 12:
		var t := TAU * k / 12.0
		ring.append(bc + Vector3(cos(t) * 0.026, sin(t) * 0.022, -0.016))
		rad.append(0.004)
	w.tube(ring, rad, 5, Color(col.r * 0.6, col.g * 0.6, col.b * 0.6, HumanoidMesh.K_HAIR), wt, false, false, PackedColorArray(), true)


## Cabelo comprido: uma massa com espessura, que nasce por dentro do cabelo do crânio, passa por trás da orelha e cai em
## mechas até os ombros. Cada fila é um anel: por fora de uma ponta à outra e, por dentro, de volta.
static func _long(w: HumanoidMesh.W, s: Dictionary, f: Dictionary, col: Color, lod: int) -> void:
	# as mesmas colunas da cabeça, ou a emenda com o cabelo do crânio sairia em dentes
	var reach: float = FALL[0][3]
	var across := PackedFloat32Array([-1.0, 1.0])
	for ph: float in s.ph:
		var b := wrapf(PI - ph, -PI, PI)
		if absf(b) < reach - 0.06:
			across.append(b / reach)
	across.sort()
	var n := across.size()
	var rows := 14 if lod == FaceSculpt.HERO else 9
	var pts: Array = []
	var cols: Array = []
	var wts: Array = []
	for i in rows:
		var v := float(i) / (rows - 1)
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		var wrow: Array = []
		for k in n * 2:
			var outside := k < n
			var c := k if outside else n * 2 - 1 - k
			var u := across[c]
			var y := lerpf(LONG_TOP, LONG_LOW + 0.034 * pow(absf(u), 4.0), v)
			var fall := _fall(y)
			var b := u * fall.z                       # direção, a partir da nuca
			# rente ao crânio em cima; mais embaixo, cai por fora da nuca
			var skin := FaceSculpt.point(maxf(y, -0.05), PI - b, f)
			var hang := Vector3(sin(b) * fall.x * float(f.width), 0.0, cos(b) * fall.y)
			var at := skin.lerp(hang, smoothstep(0.0, -0.05, y))
			at.y = y
			var strand := (1.0 if c % 2 == 0 else -1.0) * smoothstep(-0.035, -0.10, y)
			var ends := 1.0 - pow(absf(u), 6.0)
			var thick := lerpf(0.004, 0.0135, smoothstep(0.034, -0.045, y)) * (1.0 - 0.75 * smoothstep(0.8, 1.0, v)) * lerpf(0.35, 1.0, ends)
			if outside:
				at += Vector3(sin(b), 0.0, cos(b)) * (thick + 0.0016 * strand * ends)
			row.append(FaceSculpt.C + at)
			var tone := 0.96 + 0.06 * strand - (0.0 if outside else 0.25)
			crow.append(Color(col.r * tone, col.g * tone, col.b * tone, HumanoidMesh.K_HAIR))
			var t := 0.6 * smoothstep(-0.03, -0.17, y)
			wrow.append(HumanoidMesh._w(HumanoidMesh.HEAD, 1.0 - t, HumanoidMesh.NECK, t))
		pts.append(row)
		cols.append(crow)
		wts.append(wrow)
	w.grid(pts, cols, wts, true, false, [], FaceSculpt.C + Vector3(0, -0.1, 0.04))


## O caimento do cabelo comprido na altura `y`: meia-largura, distância até a nuca e até que direção ele vem para a
## frente (radianos a partir da nuca).
static func _fall(y: float) -> Vector3:
	for i in range(1, FALL.size()):
		var b: Array = FALL[i]
		if y >= b[0] or i == FALL.size() - 1:
			var a: Array = FALL[i - 1]
			var t := smoothstep(0.0, 1.0, clampf((y - a[0]) / (b[0] - a[0]), 0.0, 1.0))
			return Vector3(lerpf(a[1], b[1], t), lerpf(a[2], b[2], t), lerpf(a[3], b[3], t))
	return Vector3.ZERO


## Bigode ou barba.
static func beard(w: HumanoidMesh.W, s: Dictionary, f: Dictionary, kind: String, col: Color) -> void:
	var base := Color(col.r, col.g, col.b, HumanoidMesh.K_HAIR)
	var mw := FaceSculpt.mouth_w(f)
	var thick := func(y: float, ph: float, p: Vector3) -> float:
		var c := cos(ph)
		if c < 0.0:
			return -1.0
		var ax := absf(p.x)
		if kind == "mustache":
			# do nariz até a borda do lábio, descendo e afinando para os cantos da boca
			var u := ax / (mw * 1.12)
			var top := FaceSculpt.BASE_Y - 0.0030 - 0.0050 * u * u
			var bot := FaceSculpt.UPPER_Y + 0.0022 - 0.0060 * pow(u, 1.5)
			var sd := minf(minf(y - bot, top - y) / 0.0022, (1.0 - u) * mw / 0.003)
			if sd <= 0.0:
				return maxf(sd * 0.002, -0.004)
			return 0.0046 * (1.0 - 0.5 * u * u) * minf(sd, 1.0)
		# barba: costeleta, mandíbula, queixo e buço, em volta dos lábios
		var lr := FaceSculpt.lip_r2(p.x, y, f)
		var lips := (sqrt(minf(lr.x, lr.y)) - 1.12) / 0.30 if ax < mw * 1.02 else (ax - mw * 1.02) / 0.004 + 0.4
		var cheek := lerpf(-0.0475, -0.020, smoothstep(0.020, 0.070, ax)) + 0.002 * sin(ax * 300.0)
		var sd2 := minf(minf((cheek - y) / 0.006, lips), (c - 0.02) / 0.12)
		if sd2 <= 0.0:
			return maxf(sd2 * 0.003, -0.004)
		return (0.0050 + 0.0035 * FaceSculpt._g(ax, y + 0.1, 0.03, 0.018)) * minf(sd2, 1.0)
	var color := func(y: float, ph: float, _p: Vector3) -> Color:
		var v := 0.90 + 0.13 * sin(ph * 47.0 + y * 520.0) * sin(ph * 13.0 - y * 210.0)
		return Color(base.r * v, base.g * v, base.b * v, base.a)
	shell(w, s, (s.ys as PackedFloat32Array).size() - 1, thick, color)
