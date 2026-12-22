class_name HeroBody
extends RefCounted
## Detalhes de corpo e roupa: ombros com trapézio (todos os personagens) e, nos personagens
## principais, mãos com dedos, gola, bainhas, cós e cinto, bolsos, solado e cadarço, bolso e cordão
## de moletom, emblema e tarja de nome na farda, e o corpo feminino ("face.fem").
## Mesma pose de repouso e mesmos ossos do HumanoidMesh (braços ao longo do corpo, olhando −Z).

# de dentro da gola (encostada no pescoço) para fora: [y, rx, rz, quanto sobe atrás, peso do pescoço]
const YOKE := [[1.508, 0.0470, 0.0450, 0.018, 0.5], [1.536, 0.0660, 0.0630, 0.023, 0.45], [1.531, 0.0750, 0.0700, 0.022, 0.35],
	[1.518, 0.0980, 0.0830, 0.016, 0.2], [1.494, 0.1340, 0.0970, 0.008, 0.0], [1.452, 0.1660, 0.1060, 0.0, 0.0]]


## Ombros (todos os personagens): a roupa sobe do peito até o pescoço, mais alta atrás, onde fica o
## trapézio, e ele continua até a cúpula do ombro, para o ombro não virar uma bola solta.
static func shoulders(w: HumanoidMesh.W, s: float, col: Color, hero: bool) -> void:
	var n := 24 if hero else 12
	var pts: Array = []
	var cols: Array = []
	var wts: Array = []
	for r: Array in YOKE:
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		var wrow: Array = []
		var wt := HumanoidMesh._w(HumanoidMesh.CHEST, 1.0 - float(r[4]), HumanoidMesh.NECK, float(r[4]))
		for k in n:
			var a := TAU * k / n
			row.append(Vector3(sin(a) * float(r[1]) * s, float(r[0]) - cos(a) * float(r[3]), 0.008 - cos(a) * float(r[2]) * s))
			crow.append(col)
			wrow.append(wt)
		pts.append(row)
		cols.append(crow)
		wts.append(wrow)
	w.grid(pts, cols, wts, true, false, [], Vector3(0, 1.4, 0))
	for side: float in [-1.0, 1.0]:
		var path := PackedVector3Array([
			Vector3(0.05 * side, 1.516, 0.014),
			Vector3(0.1 * side * s, 1.5, 0.01),
			Vector3(0.152 * side * s, 1.484, 0.004),
			Vector3(0.192 * side * (0.92 + 0.08 * s), 1.466, 0.0),
		])
		var radii := PackedFloat32Array([0.03, 0.036 * s, 0.04 * s, 0.04 * s])
		w.tube(path, radii, 10, col, HumanoidMesh._w(HumanoidMesh.CHEST), false, false, PackedColorArray(), false, 0.62)


## Mão aberta e relaxada: palma, quatro dedos levemente dobrados e o polegar (repouso: pendurada,
## palma para dentro, polegar para a frente). Luva tática: tudo na cor da luva, sem unhas.
static func hand(w: HumanoidMesh.W, x: float, side: float, col: Color, bone: int, glove: bool) -> void:
	var wt := HumanoidMesh._w(bone)
	var inward := -side          # a palma olha para o corpo
	var palm := [
		[Vector3(x, 0.952, -0.005), 0.0165, 0.025, col, wt],
		[Vector3(x, 0.93, -0.007), 0.0185, 0.035, col, wt],
		[Vector3(x + 0.001 * inward, 0.9, -0.007), 0.0185, 0.039, col, wt],
		[Vector3(x + 0.002 * inward, 0.872, -0.006), 0.0165, 0.04, col, wt],
		[Vector3(x + 0.003 * inward, 0.862, -0.006), 0.012, 0.036, col, wt],
	]
	w.loft(palm, 10, false, false)
	var nail := Color(minf(col.r * 1.12, 1.0), col.g * 0.95, col.b * 0.95, HumanoidMesh.K_LEATHER) if not glove else col
	# dedos: [z na palma, comprimento, raio]
	var fingers := [[-0.028, 0.068, 0.0084], [-0.0095, 0.076, 0.0088], [0.0085, 0.071, 0.0082], [0.025, 0.056, 0.0071]]
	for fd: Array in fingers:
		var z0: float = fd[0] - 0.006
		var length: float = fd[1]
		var r: float = fd[2] * (1.12 if glove else 1.0)
		var p := Vector3(x + 0.002 * inward, 0.868, z0)
		var path := PackedVector3Array([p])
		var segs := [0.46, 0.3, 0.24]
		var bend := [0.22, 0.5, 0.82]
		for k in 3:
			var a: float = bend[k]
			var d := Vector3(sin(a) * inward, -cos(a), 0.0)
			p += d * length * float(segs[k])
			path.append(p)
		var radii := PackedFloat32Array([r * 1.05, r, r * 0.92, r * 0.82])
		w.tube(path, radii, 7, col, wt)
		if not glove:
			var tip: Vector3 = path[3]
			w.ellipsoid(tip + Vector3(-inward * r * 0.75, 0.004, 0.0), Vector3(0.0016, 0.0075, r * 0.85),
				nail, wt, Basis(Vector3.BACK, 0.82 * inward))
	# polegar: da base da palma, para a frente e para dentro
	var tp := PackedVector3Array([
		Vector3(x + 0.006 * inward, 0.935, -0.03),
		Vector3(x + 0.012 * inward, 0.912, -0.045),
		Vector3(x + 0.017 * inward, 0.888, -0.052),
		Vector3(x + 0.02 * inward, 0.868, -0.053),
	])
	var tr := 1.1 if glove else 1.0
	w.tube(tp, PackedFloat32Array([0.0125 * tr, 0.0105 * tr, 0.0092 * tr, 0.0082 * tr]), 7, col, wt)


## Detalhes da roupa dos personagens principais.
static func details(w: HumanoidMesh.W, a: Dictionary, s: float, top: Color, bottom: Color, shoes: Color, skin: Color) -> void:
	var outfit := String(a.get("outfit", "casual"))
	var extras: Array = a.get("extras", [])
	var tactical := outfit == "tactical"
	var fem := float((a.get("face", {}) as Dictionary).get("fem", 0.0))
	var long_sleeves := outfit in ["tactical", "social", "hoodie"]
	var dark_top := Color(top.r * 0.82, top.g * 0.82, top.b * 0.82, top.a)
	var dark_bottom := Color(bottom.r * 0.78, bottom.g * 0.78, bottom.b * 0.78, bottom.a)
	# gola
	if outfit in ["casual", "beach"] and not ("hood" in extras):
		_loop(w, Vector3(0, 1.535, 0.008), 0.066 * s, 0.063 * s, 0.0050, dark_top, HumanoidMesh._w(HumanoidMesh.CHEST, 0.6, HumanoidMesh.NECK, 0.4), -0.008, 0.023)
	elif outfit == "social":
		for side: float in [-1.0, 1.0]:
			w.box(Vector3(0.032 * side, 1.505, -0.058 * s), Vector3(0.05, 0.012, 0.04), Color(top.r * 0.95, top.g * 0.95, top.b * 0.95, top.a),
				HumanoidMesh._w(HumanoidMesh.CHEST), Basis(Vector3.BACK, 0.5 * side) * Basis(Vector3.RIGHT, 0.6))
	elif tactical:
		_loop(w, Vector3(0, 1.537, 0.008), 0.0665 * s, 0.0635 * s, 0.0085, dark_top, HumanoidMesh._w(HumanoidMesh.CHEST, 0.6, HumanoidMesh.NECK, 0.4), 0.0, 0.023)
	# bainhas das mangas
	for side: float in [-1.0, 1.0]:
		var ua := HumanoidMesh.UARM_L if side < 0.0 else HumanoidMesh.UARM_R
		var la := HumanoidMesh.LARM_L if side < 0.0 else HumanoidMesh.LARM_R
		var x := 0.2 * side * (0.92 + 0.08 * s)
		var arm_r := 0.92 + 0.12 * s
		if long_sleeves:
			_loop(w, Vector3(x, 0.978, -0.005), 0.039 * arm_r, 0.04 * arm_r, 0.0045, dark_top, HumanoidMesh._w(la), 0.0)
		else:
			_loop(w, Vector3(x, 1.362, 0.0), 0.054 * arm_r, 0.057 * arm_r, 0.0042, dark_top, HumanoidMesh._w(ua), 0.0)
	# cós, cinto, braguilha e bolsos
	if outfit != "dress":
		var belt := HumanoidMesh._c("#2A1E16", HumanoidMesh.K_LEATHER) if not tactical else HumanoidMesh._c("#1E1F22", HumanoidMesh.K_LEATHER)
		_loop(w, Vector3(0, 0.99, 0.0), 0.157 * s, 0.113 * s, 0.009, belt if outfit in ["casual", "social"] else dark_bottom,
			HumanoidMesh._w(HumanoidMesh.HIPS, 0.7, HumanoidMesh.SPINE, 0.3), 0.0)
		if outfit in ["casual", "social"]:
			w.box(Vector3(0, 0.99, -0.122 * s), Vector3(0.034, 0.024, 0.008), HumanoidMesh._c("#B8A15A", HumanoidMesh.K_LEATHER), HumanoidMesh._w(HumanoidMesh.HIPS))
		if not tactical and outfit != "beach":
			w.box(Vector3(0.012, 0.93, -0.113 * s), Vector3(0.006, 0.1, 0.006), dark_bottom, HumanoidMesh._w(HumanoidMesh.HIPS))
			for side: float in [-1.0, 1.0]:
				# bolsos da frente (abertura) e de trás
				var pocket := PackedVector3Array([Vector3(0.07 * side * s, 0.975, -0.1 * s), Vector3(0.115 * side * s, 0.93, -0.07 * s),
					Vector3(0.135 * side * s, 0.905, -0.03 * s)])
				w.tube(pocket, PackedFloat32Array([0.003, 0.003, 0.003]), 4, dark_bottom, HumanoidMesh._w(HumanoidMesh.HIPS), false)
				w.box(Vector3(0.075 * side * s, 0.905, 0.112 * s), Vector3(0.085, 0.095, 0.008), dark_bottom, HumanoidMesh._w(HumanoidMesh.HIPS),
					Basis(Vector3.UP, 0.25 * side))
		if tactical:
			for side: float in [-1.0, 1.0]:
				# bolsos de carga nas coxas
				w.box(Vector3(0.125 * side * (0.94 + 0.06 * s), 0.7, -0.01), Vector3(0.03, 0.13, 0.11), dark_bottom,
					HumanoidMesh._w(HumanoidMesh.ULEG_L if side < 0.0 else HumanoidMesh.ULEG_R))
				w.ellipsoid(Vector3(0.095 * side * (0.94 + 0.06 * s), 0.505, -0.052), Vector3(0.044, 0.064, 0.02),
					HumanoidMesh._c("#24272B", HumanoidMesh.K_LEATHER), HumanoidMesh._w(HumanoidMesh.ULEG_L if side < 0.0 else HumanoidMesh.ULEG_R, 0.5, HumanoidMesh.LLEG_L if side < 0.0 else HumanoidMesh.LLEG_R, 0.5))
	# moletom: bolso canguru e cordões do capuz
	if outfit == "hoodie":
		w.box(Vector3(0, 1.06, -0.118 * s), Vector3(0.19, 0.11, 0.012), dark_top, HumanoidMesh._w(HumanoidMesh.SPINE))
		for side: float in [-1.0, 1.0]:
			var cord := PackedVector3Array([Vector3(0.022 * side, 1.505, -0.062), Vector3(0.026 * side, 1.44, -0.1 * s),
				Vector3(0.028 * side, 1.37, -0.118 * s)])
			w.tube(cord, PackedFloat32Array([0.0028, 0.0028, 0.0028]), 4, HumanoidMesh._c("#D9D4C5", HumanoidMesh.K_FABRIC), HumanoidMesh._w(HumanoidMesh.CHEST))
		_loop(w, Vector3(0, 1.545, 0.014), 0.086 * s, 0.078 * s, 0.021, top, HumanoidMesh._w(HumanoidMesh.CHEST, 0.6, HumanoidMesh.NECK, 0.4), 0.0, 0.02)
	# farda: emblema no braço e tarja de nome no peito
	if tactical:
		var x := 0.2 * (0.92 + 0.08 * s)
		var arm_r := 0.92 + 0.12 * s
		w.box(Vector3(-x - 0.055 * arm_r, 1.37, -0.002), Vector3(0.006, 0.055, 0.045), HumanoidMesh._c("#1E1F22", HumanoidMesh.K_LEATHER),
			HumanoidMesh._w(HumanoidMesh.UARM_L), Basis(Vector3.BACK, -0.05))
		w.box(Vector3(-x - 0.058 * arm_r, 1.372, -0.002), Vector3(0.004, 0.036, 0.03), HumanoidMesh._c("#C9A227", HumanoidMesh.K_FABRIC),
			HumanoidMesh._w(HumanoidMesh.UARM_L), Basis(Vector3.BACK, -0.05))
		if "vest" in extras:
			w.box(Vector3(0.075, 1.39, -0.14 * s), Vector3(0.075, 0.018, 0.006), HumanoidMesh._c("#14161A", HumanoidMesh.K_FABRIC), HumanoidMesh._w(HumanoidMesh.CHEST))
	# calçados: solado e cadarço
	for side: float in [-1.0, 1.0]:
		var ft := HumanoidMesh.FOOT_L if side < 0.0 else HumanoidMesh.FOOT_R
		var x := 0.095 * side * (0.94 + 0.06 * s)
		if outfit == "beach":
			continue
		var sneaker := not tactical and Util.color(a.shoes).get_luminance() > 0.6
		# solado de borracha: contorno do calçado (elipsoide de HumanoidMesh) com 5 mm de beirada
		var sole := HumanoidMesh._c("#ECECEC" if sneaker else "#151515", HumanoidMesh.K_FABRIC)
		w.loft([
			[Vector3(x, 0.0, -0.048), 0.044, 0.124, sole, HumanoidMesh._w(ft)],
			[Vector3(x, 0.024, -0.048), 0.046, 0.127, sole, HumanoidMesh._w(ft)],
		], 16, true, true)
		if sneaker or tactical:
			# cadarço sobre o peito do pé, acompanhando a curva do calçado
			var lace := HumanoidMesh._c("#F2F0EA" if sneaker else "#2A2A2A", HumanoidMesh.K_FABRIC)
			for k in 4:
				var z := -0.07 - k * 0.016
				var u := (z + 0.048) / 0.135
				var y := 0.05 + 0.05 * sqrt(maxf(0.0, 1.0 - u * u)) + 0.0012
				var slope := atan(0.05 * u / maxf(0.135 * sqrt(maxf(0.05, 1.0 - u * u)), 0.001))
				w.box(Vector3(x, y, z), Vector3(0.03, 0.003, 0.006), lace, HumanoidMesh._w(ft), Basis(Vector3.RIGHT, slope))


## Laço em volta do corpo (gola, bainha, cós): elipse no plano horizontal em `c`, com tubo de raio
## `r`; `front_dip` abaixa a frente (gola careca cai um pouco no peito) e `tilt` levanta atrás e
## abaixa na frente.
static func _loop(w: HumanoidMesh.W, c: Vector3, rx: float, rz: float, r: float, col: Color, wt: Dictionary,
		front_dip: float, tilt: float = 0.0) -> void:
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	for k in 18:
		var t := TAU * k / 18.0
		var front := maxf(0.0, -sin(t))
		path.append(c + Vector3(cos(t) * rx, front_dip * front * front + tilt * sin(t), sin(t) * rz))
		radii.append(r)
	w.tube(path, radii, 5, col, wt, false, false, PackedColorArray(), true)
