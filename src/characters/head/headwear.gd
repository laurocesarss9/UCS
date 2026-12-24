class_name Headwear
extends RefCounted
## O que se veste na cabeça: boné, boina, capacete, capuz, lenço amarrado e óculos. Bonés, capuz e lenço são
## cascas sobre a pele (HeadHair.shell). Tudo preso ao osso Head: pano não acompanha a mandíbula nem
## as sobrancelhas.


static func cap(w: HumanoidMesh.W, s: Dictionary, f: Dictionary, cc: Color) -> void:
	var line := func(ph: float) -> float:
		return lerpf(0.045, 0.012, smoothstep(0.4, 1.6, absf(ph)))
	var thick := func(y: float, ph: float, _p: Vector3) -> float:
		var sd := (y - float(line.call(ph))) / 0.006
		return 0.012 * minf(sd, 1.0) if sd > 0.0 else maxf(sd * 0.004, -0.004)
	var color := func(y: float, ph: float, _p: Vector3) -> Color:
		var seam := absf(sin(ph * 3.0)) < 0.06 and y > 0.05
		return Color(cc.r * 0.8, cc.g * 0.8, cc.b * 0.8, cc.a) if seam else cc
	HeadHair.shell(w, s, HeadHair.row_at(s, 0.0), thick, color, true, line)
	_rim(w, f, line, 0.0045, 0.0042, Color(cc.r * 0.85, cc.g * 0.85, cc.b * 0.85, cc.a))
	w.ellipsoid(FaceSculpt.C + Vector3(0, 0.132, 0.004), Vector3(0.008, 0.004, 0.008), cc, HumanoidMesh._w(HumanoidMesh.HEAD), Basis.IDENTITY, true)
	_brim(w, f, cc, line, 0.070, 0.98, 0.10, 0.017)


static func beret(w: HumanoidMesh.W, s: Dictionary, f: Dictionary, fc: Color) -> void:
	var line := func(ph: float) -> float:
		return lerpf(0.049, 0.02, smoothstep(0.4, 1.6, absf(ph)))
	var thick := func(y: float, ph: float, _p: Vector3) -> float:
		var sd := (y - float(line.call(ph))) / 0.006
		if sd <= 0.0:
			return maxf(sd * 0.004, -0.004)
		# chata em cima e cheia na frente, caindo sobre a aba
		var front := smoothstep(-0.3, 1.0, cos(ph))
		return (0.008 + 0.024 * smoothstep(0.035, 0.115, y) * (0.35 + 0.65 * front)) * minf(sd, 1.0)
	var color := func(y: float, ph: float, _p: Vector3) -> Color:
		var v := 0.94 + 0.06 * sin(ph * 23.0 + y * 310.0) * sin(ph * 5.0 - y * 120.0)
		return Color(fc.r * v, fc.g * v, fc.b * v, fc.a)
	HeadHair.shell(w, s, HeadHair.row_at(s, 0.015), thick, color, true, line)
	_rim(w, f, line, 0.004, 0.0038, Color(fc.r * 0.82, fc.g * 0.82, fc.b * 0.82, fc.a))
	_brim(w, f, fc, line, 0.037, 0.92, 0.30, 0.007)


## Capacete de obra: casco liso, com folga da cabeça, três nervuras em cima, aba curta e a carneira por dentro.
static func helmet(w: HumanoidMesh.W, s: Dictionary, f: Dictionary, col: Color) -> void:
	var line := func(ph: float) -> float:
		return lerpf(0.052, 0.022, smoothstep(0.5, 1.7, absf(ph)))
	var thick := func(y: float, ph: float, p: Vector3) -> float:
		var sd := (y - float(line.call(ph))) / 0.006
		if sd <= 0.0:
			return maxf(sd * 0.004, -0.004)
		var rib := maxf(smoothstep(0.011, 0.006, absf(p.x)), smoothstep(0.007, 0.004, absf(absf(p.x) - 0.034))) * smoothstep(0.07, 0.1, y)
		return (0.017 + 0.011 * smoothstep(0.03, 0.12, y) + 0.004 * rib) * minf(sd, 1.0)
	var color := func(_y: float, _ph: float, _p: Vector3) -> Color:
		return col
	HeadHair.shell(w, s, HeadHair.row_at(s, 0.015), thick, color, true, line)
	_rim(w, f, line, 0.015, 0.0045, Color(col.r * 0.86, col.g * 0.86, col.b * 0.86, col.a))
	_rim(w, f, line, 0.004, 0.007, Color(0.12, 0.12, 0.13, col.a))
	_brim(w, f, col, line, 0.052, 1.15, 0.22, 0.012)


## Lenço amarrado na cabeça (turbante): volume para cima e para trás, dobras e o nó na frente.
static func wrap(w: HumanoidMesh.W, s: Dictionary, f: Dictionary, cloth: Color) -> void:
	var c1 := Color(cloth.r, cloth.g, cloth.b, HumanoidMesh.K_FABRIC)
	var c2 := Color(cloth.r * 0.8, cloth.g * 0.76, cloth.b * 0.72, HumanoidMesh.K_FABRIC)
	# dobras em diagonal que se cruzam na testa (em V), como um pano enrolado
	var fold := func(y: float, ph: float) -> float:
		return sin(absf(ph) * 4.5 - y * 75.0)
	var thick := func(y: float, ph: float, _p: Vector3) -> float:
		var sd := (y - wrap_line(ph)) / 0.006
		if sd <= 0.0:
			return maxf(sd * 0.004, -0.004)
		var vol := 0.01 + 0.044 * smoothstep(0.0, 0.11, y) * (0.5 + 0.5 * smoothstep(-1.0, 1.0, -cos(ph)))
		return (vol + 0.0045 * float(fold.call(y, ph))) * minf(sd, 1.0)
	var color := func(y: float, ph: float, _p: Vector3) -> Color:
		var v: float = fold.call(y, ph)
		var k := 1.0 - 0.3 * smoothstep(-0.2, -0.95, v) + 0.06 * smoothstep(0.5, 1.0, v)
		return Color(c1.r * k, c1.g * k, c1.b * k, c1.a)
	HeadHair.shell(w, s, HeadHair.row_at(s, -0.082), thick, color, true, wrap_line)
	_rim(w, f, wrap_line, 0.0055, 0.0052, Color(c1.r * 0.92, c1.g * 0.9, c1.b * 0.88, c1.a))
	var wt := HumanoidMesh._w(HumanoidMesh.HEAD)
	# nó na frente, em cima da testa, por fora da casca
	var kp := FaceSculpt.point(0.068, 0.12, f)
	var kn := (kp - Vector3(0, -0.02, 0)).normalized()
	var knot := FaceSculpt.C + kp + kn * (float(thick.call(0.068, 0.12, kp)) - 0.002)
	var kb := Basis(Vector3.RIGHT, -0.5) * Basis(Vector3.FORWARD, 0.5)
	w.ellipsoid(knot, Vector3(0.022, 0.014, 0.009), c2, wt, kb)
	w.ellipsoid(knot + Vector3(0.016, 0.006, 0.004), Vector3(0.016, 0.01, 0.008), c1, wt, kb * Basis(Vector3.FORWARD, -0.9))


## Barra do lenço: acima da testa, cobrindo a têmpora, por trás da orelha e até a nuca.
static func wrap_line(ph: float) -> float:
	var a := absf(ph)
	const KEYS := [[0.0, 0.051], [0.55, 0.049], [1.0, 0.031], [1.4, 0.010], [1.75, 0.003], [2.05, -0.014], [2.4, -0.046], [2.8, -0.064], [PI, -0.066]]
	for i in KEYS.size() - 1:
		if a <= float(KEYS[i + 1][0]):
			var t := (a - float(KEYS[i][0])) / (float(KEYS[i + 1][0]) - float(KEYS[i][0]))
			return lerpf(float(KEYS[i][1]), float(KEYS[i + 1][1]), smoothstep(0.0, 1.0, t))
	return float(KEYS[KEYS.size() - 1][1])


## Borda de boné, lenço ou capuz: tubo seguindo a linha `line(φ)` em volta da cabeça, `off` para fora da
## pele (esconde a borda da casca e dá acabamento).
static func _rim(w: HumanoidMesh.W, f: Dictionary, line: Callable, off: float, radius: float, col: Color) -> void:
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	for k in 48:
		var ph := -PI + TAU * k / 48.0
		var y: float = float(line.call(ph)) + 0.0015
		var p := FaceSculpt.point(y, ph, f)
		path.append(FaceSculpt.C + p + (p - Vector3(0, -0.02, 0)).normalized() * off)
		radii.append(radius)
	w.tube(path, radii, 6, col, HumanoidMesh._w(HumanoidMesh.HEAD), false, false, PackedColorArray(), true)


## Aba: meia-lua que nasce na linha do boné (`line`), avança `length`, cai com `droop` e se curva
## para baixo dos lados (`curve`, em metros).
static func _brim(w: HumanoidMesh.W, f: Dictionary, col: Color, line: Callable, length: float, spread: float, droop: float,
		curve: float) -> void:
	var wt := HumanoidMesh._w(HumanoidMesh.HEAD)
	var top: Array = []
	var bot: Array = []
	var cols: Array = []
	var ucols: Array = []
	var wts: Array = []
	var under := Color(col.r * 0.7, col.g * 0.7, col.b * 0.7, col.a)
	var ncol := 17
	for k in 6:
		var t := k / 5.0
		var rt := PackedVector3Array()
		var rb := PackedVector3Array()
		var crow := PackedColorArray()
		var urow := PackedColorArray()
		var wrow: Array = []
		for j in ncol:
			var u := lerpf(-1.0, 1.0, j / float(ncol - 1))
			var ph := u * spread
			var y0: float = line.call(ph)
			var edge := FaceSculpt.point(y0, ph, f)
			edge -= Vector3(edge.x, 0.0, edge.z).normalized() * 0.010      # nasce por dentro do boné
			var reach := (0.012 + length * pow(maxf(0.0, 1.0 - u * u), 0.55)) * t
			var p := edge + Vector3(sin(ph) * 0.35, 0.0, -cos(ph)).normalized() * reach
			p.y = y0 + 0.001 - droop * reach - curve * u * u * sqrt(t)
			var half := 0.0016 * (1.0 - pow(t, 6.0))                       # a borda fecha em cunha
			rt.append(FaceSculpt.C + p + Vector3(0, half, 0))
			rb.append(FaceSculpt.C + p - Vector3(0, half, 0))
			crow.append(col)
			urow.append(under)
			wrow.append(wt)
		top.append(rt)
		bot.append(rb)
		cols.append(crow)
		ucols.append(urow)
		wts.append(wrow)
	w.grid(top, cols, wts, false, false, [], FaceSculpt.C + Vector3(0, -0.3, 0))
	w.grid(bot, ucols, wts, false, true, [], FaceSculpt.C + Vector3(0, 0.3, 0))


## Capuz levantado: casca folgada sobre a cabeça, aberta em volta do rosto (com bainha), caindo
## atrás e dos lados até o pescoço, onde o moletom continua.
static func hood(w: HumanoidMesh.W, s: Dictionary, f: Dictionary, col: Color) -> void:
	var rim := Color(col.r * 0.78, col.g * 0.78, col.b * 0.78, col.a)
	# abertura: > 0 dentro (na frente, abaixo da testa)
	var opening := func(y: float, ph: float) -> float:
		return minf((cos(ph) - 0.60) / 0.12, (0.080 - y) / 0.012)
	var loose := func(y: float, ph: float) -> float:
		var c := cos(ph)
		return 0.017 + 0.012 * smoothstep(-0.05, 0.1, y) * (0.5 - 0.5 * c) \
			+ 0.03 * smoothstep(-0.04, -0.12, y) * smoothstep(0.45, -0.4, c)
	var last := HeadHair.row_at(s, -0.1)
	var thick := func(y: float, ph: float, _p: Vector3) -> float:
		var g: float = opening.call(y, ph)
		if g > 0.0:
			return maxf(-g * 0.004, -0.004)
		return float(loose.call(y, ph)) * minf(-g + 0.25, 1.0)
	var color := func(y: float, ph: float, _p: Vector3) -> Color:
		return rim if float(opening.call(y, ph)) > -0.9 else col
	HeadHair.shell(w, s, last, thick, color, true)
	# bainha da abertura: dos dois lados do queixo, subindo pela bochecha e passando pela testa
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var steps := 21
	var side := acos(0.60)
	for k in steps:
		var t := k / float(steps - 1)
		var y: float
		var ph: float
		if t < 0.3:
			y = lerpf(-0.1, 0.066, t / 0.3)
			ph = -side
		elif t > 0.7:
			y = lerpf(0.066, -0.1, (t - 0.7) / 0.3)
			ph = side
		else:
			var u := (t - 0.3) / 0.4
			y = 0.079 + 0.006 * sin(PI * u)
			ph = lerpf(-side, side, u)
		var p := FaceSculpt.point(y, ph, f)
		path.append(FaceSculpt.C + p + (p - Vector3(0, -0.02, 0)).normalized() * (float(loose.call(y, ph)) * 0.85))
		radii.append(0.0075)
	w.tube(path, radii, 7, rim, HumanoidMesh._w(HumanoidMesh.HEAD), true, true)
	# caimento até a gola, só atrás e dos lados (a frente fica aberta): dos lados, da borda de baixo do
	# capuz; atrás, de onde a cabeça é mais funda, para o pano cair reto em vez de entrar pela nuca
	var ph_all: PackedFloat32Array = s.ph
	var deep := HeadHair.row_at(s, -0.045)
	var sel: Array[int] = []
	for j in ph_all.size():
		if cos(ph_all[j]) < 0.66:
			sel.append(j)
	sel.sort_custom(func(x: int, y: int) -> bool: return fposmod(ph_all[x], TAU) < fposmod(ph_all[y], TAU))
	var pts: Array = []
	var cols: Array = []
	var wts: Array = []
	for k in 7:
		var t := k / 6.0
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		var wrow: Array = []
		for j in sel:
			var ph := ph_all[j]
			var top := _on_hood(s, last, j, loose).lerp(_on_hood(s, deep, j, loose), smoothstep(0.35, -0.35, cos(ph)))
			var collar := Vector3(0.112 * sin(ph), -0.195, -0.099 * cos(ph) + 0.012)
			var p := top.lerp(collar, smoothstep(0.0, 1.0, t))           # cai reto e só depois abre
			p.y = lerpf(top.y, collar.y, t)
			p += Vector3(sin(ph), 0, -cos(ph)) * 0.006 * sin(PI * t)     # barriga do pano
			row.append(FaceSculpt.C + p)
			crow.append(col)
			wrow.append(HumanoidMesh._w(HumanoidMesh.HEAD, 1.0 - t, HumanoidMesh.NECK, t) if t < 0.75
				else HumanoidMesh._w(HumanoidMesh.NECK, 0.5, HumanoidMesh.CHEST, 0.5))
		pts.append(row)
		cols.append(crow)
		wts.append(wrow)
	w.grid(pts, cols, wts, false, false, [], FaceSculpt.C + Vector3(0, -0.1, 0))


## Ponto da casca do capuz na linha `i`, coluna `j` da superfície da cabeça.
static func _on_hood(s: Dictionary, i: int, j: int, loose: Callable) -> Vector3:
	return (s.pts[i] as PackedVector3Array)[j] + (s.nrm[i] as PackedVector3Array)[j] * float(loose.call(s.ys[i], s.ph[j]))


static func glasses(w: HumanoidMesh.W, f: Dictionary) -> void:
	var frame := Color(0.16, 0.1, 0.07, HumanoidMesh.K_LEATHER)
	var wt := HumanoidMesh._w(HumanoidMesh.HEAD)
	# as lentes ficam na frente dos cílios, apoiadas no nariz
	var z_front := minf(FaceSculpt.EYE.z - FaceSculpt.EYE_R - 0.0115, FaceSculpt.face_at(0.0, 0.0, f).z - 0.002)
	for side: float in [-1.0, 1.0]:
		var cx := FaceSculpt.EYE.x * side
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		for k in 18:
			var t := TAU * k / 18.0
			var px := cos(t) * 0.0225
			path.append(FaceSculpt.C + Vector3(cx + px, -0.0045 + sin(t) * 0.0170, z_front + 0.0035 * maxf(0.0, px * side) / 0.02))
			radii.append(0.0016)
		w.tube(path, radii, 5, frame, wt, false, false, PackedColorArray(), true)
		# haste até a orelha
		var hw := FaceSculpt.profile(0.0, f).z
		w.tube(PackedVector3Array([FaceSculpt.C + Vector3(cx + 0.0225 * side, 0.0, z_front + 0.0035),
			FaceSculpt.C + Vector3((hw - 0.006) * side, 0.002, -0.05),
			FaceSculpt.C + Vector3((hw + 0.004) * side, 0.002, -0.02), FaceSculpt.C + Vector3((hw + 0.003) * side, -0.004, 0.012)]),
			PackedFloat32Array([0.0014, 0.0014, 0.0014, 0.0012]), 4, frame, wt)
	w.tube(PackedVector3Array([FaceSculpt.C + Vector3(-0.0098, 0.0008, z_front), FaceSculpt.C + Vector3(0, 0.0035, z_front - 0.002),
		FaceSculpt.C + Vector3(0.0098, 0.0008, z_front)]), PackedFloat32Array([0.0015, 0.0015, 0.0015]), 4, frame, wt, false)
