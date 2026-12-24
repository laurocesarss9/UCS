class_name Workwear
extends RefCounted
## Roupa de serviço, por cima da roupa comum: colete refletivo e avental (o capacete é de Headwear). Mesma pose de
## repouso e mesmos ossos do HumanoidMesh. As peças acompanham o contorno do tronco, com folga.

const SILVER := Color(0.8, 0.82, 0.84, HumanoidMesh.K_LEATHER)
## Contorno do colete, de baixo para cima: [y, meia largura, meia profundidade, z do centro, quanto sobe atrás].
const VEST := [[0.955, 0.176, 0.131, 0.0, 0.0], [1.08, 0.169, 0.126, 0.0, 0.0], [1.18, 0.171, 0.127, 0.0, 0.0], [1.3, 0.180, 0.131, 0.0, 0.0],
	[1.4, 0.186, 0.129, 0.003, 0.0], [1.452, 0.179, 0.119, 0.008, 0.0], [1.494, 0.147, 0.109, 0.008, 0.008], [1.518, 0.110, 0.095, 0.008, 0.016]]
## Faixas refletivas em volta do corpo: [de, até] (m).
const BANDS := [[1.055, 1.1], [1.185, 1.23]]
const BRACE := [0.5, 0.74]                # e as que sobem pelo peito e pelas costas (ângulo a partir da frente)
const BUST := 0.016                       # quanto o peito feminino avança sob o colete
## Contorno do avental: [y, meia largura, meia profundidade, até que ângulo ele fecha, quanto segue as pernas].
const APRON := [[1.36, 0.170, 0.128, 0.60, 0.0], [1.3, 0.176, 0.128, 0.68, 0.0], [1.18, 0.162, 0.118, 0.82, 0.0], [1.075, 0.158, 0.114, 1.25, 0.0],
	[1.0, 0.180, 0.132, 1.42, 0.0], [0.9, 0.196, 0.144, 1.42, 0.1], [0.78, 0.202, 0.152, 1.38, 0.4], [0.64, 0.206, 0.158, 1.3, 0.7]]


static func wear(w: HumanoidMesh.W, a: Dictionary, s: float, fem: float) -> void:
	var extras: Array = a.get("extras", [])
	if "apron" in extras:
		_apron(w, HumanoidMesh._c(a.get("apron_color", "#E9E3D2"), HumanoidMesh.K_FABRIC), s, fem)
	if "hi_vis" in extras:
		_vest(w, HumanoidMesh._c(a.get("vest_color", "#F26A1B"), HumanoidMesh.K_FABRIC), s, fem)


# ------------------------------------------------------------------ colete refletivo

## O colete é uma casca aberta em V na frente. Cada coluna sobe da barra até onde o decote ou o ombro a corta; as cores
## mudam em colunas e linhas dobradas, para as faixas terem borda reta.
static func _vest(w: HumanoidMesh.W, col: Color, s: float, fem: float) -> void:
	var angles: Array[float] = []
	var silver: Array[bool] = []                  # a faixa vertical começa nesta coluna
	for side: float in [1.0, -1.0]:
		var half := [0.0, 0.26, BRACE[0], BRACE[0], BRACE[1], BRACE[1], 1.15, 1.57, 2.0, PI - BRACE[1], PI - BRACE[1], PI - BRACE[0], PI - BRACE[0], PI - 0.26]
		var marks := [false, false, false, true, true, false, false, false, false, false, true, true, false, false]
		if side < 0.0:                              # a volta fecha pelo outro lado, de trás para a frente
			half = half.slice(1)
			marks = marks.slice(1)
			half.reverse()
			marks.reverse()
			angles.append(PI)
			silver.append(false)
		for k in half.size():
			angles.append(half[k] * side)
			silver.append(marks[k])
	var bands: Array = [[VEST[0][0], false]]
	for b: Array in BANDS:
		bands.append_array([[b[0], false], [b[0], true], [b[1], true], [b[1], false]])
	bands.append([1.25, false])
	var pts: Array = []
	var cols: Array = []
	var wts: Array = []
	var upper := 5                                 # linhas do peito para cima, entre a última faixa e o decote
	for i in bands.size() + upper:
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		var wrow: Array = []
		for j in angles.size():
			var y := float(bands[i][0]) if i < bands.size() else lerpf(1.25, _neckline(angles[j]), (i - bands.size() + 1.0) / upper)
			var band := bool(bands[i][1]) if i < bands.size() else silver[j]
			row.append(_on_vest(y, angles[j], s, fem))
			crow.append(SILVER if band else col)
			wrow.append(_torso_weights(y))
		pts.append(row)
		cols.append(crow)
		wts.append(wrow)
	w.grid(pts, cols, wts, true, true, [], Vector3(0, 1.2, 0))
	var trim := Color(col.r * 0.55, col.g * 0.55, col.b * 0.5, col.a)
	var neck := PackedVector3Array()
	var hem := PackedVector3Array()
	var radii := PackedFloat32Array()
	for k in 32:
		var a := TAU * k / 32.0
		neck.append(_on_vest(_neckline(wrapf(a, -PI, PI)), a, s, fem))
		hem.append(_on_vest(VEST[0][0], a, s, fem))
		radii.append(0.0045)
	w.tube(neck, radii, 5, trim, HumanoidMesh._w(HumanoidMesh.CHEST), false, false, PackedColorArray(), true)
	w.tube(hem, radii, 5, trim, _torso_weights(VEST[0][0]), false, false, PackedColorArray(), true)
	var zip := PackedVector3Array()
	for y: float in [0.96, 1.08, 1.18, 1.262]:
		zip.append(_on_vest(y, 0.0, s, fem))
	w.tube(zip, PackedFloat32Array([0.004, 0.004, 0.004, 0.004]), 5, trim, HumanoidMesh._w(HumanoidMesh.SPINE, 0.6, HumanoidMesh.CHEST, 0.4), false)
	# por cima do ombro, do pescoço até a costura da manga
	for side: float in [-1.0, 1.0]:
		var over := PackedVector3Array([Vector3(0.066 * side * s, 1.512, 0.012), Vector3(0.1 * side * s, 1.502, 0.01),
			Vector3(0.14 * side * s, 1.489, 0.006), Vector3(0.166 * side * s, 1.478, 0.003)])
		w.tube(over, PackedFloat32Array([0.05, 0.052 * s, 0.054 * s, 0.05 * s]), 10, col, HumanoidMesh._w(HumanoidMesh.CHEST), true, false,
			PackedColorArray([col, SILVER, SILVER, col]), false, 0.66)


## Até onde o colete sobe em cada direção (0 = frente): o V do decote e, dos lados e atrás, a base do pescoço.
static func _neckline(a: float) -> float:
	var t := clampf(absf(a) / 0.62, 0.0, 1.0)
	return lerpf(1.262, 1.506, t)


static func _on_vest(y: float, a: float, s: float, fem: float) -> Vector3:
	var r := _ring(VEST, y)
	var front := maxf(0.0, cos(a))
	var bust := BUST * fem * front * front * smoothstep(1.12, 1.28, y) * smoothstep(1.5, 1.36, y)
	return Vector3(sin(a) * float(r[1]) * s, y - cos(a) * float(r[4]), float(r[3]) - cos(a) * float(r[2]) * s - bust)


static func _ring(rows: Array, y: float) -> Array:
	var up := (rows[1][0] as float) > (rows[0][0] as float)
	for i in range(1, rows.size()):
		var a: Array = rows[i - 1]
		var b: Array = rows[i]
		if (y <= float(b[0]) if up else y >= float(b[0])) or i == rows.size() - 1:
			var t := clampf((y - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0)
			var out: Array = []
			for k in a.size():
				out.append(lerpf(float(a[k]), float(b[k]), t))
			return out
	return rows[0]


## O tronco: da bacia ao peito.
static func _torso_weights(y: float) -> Dictionary:
	if y < 1.08:
		var h := clampf((1.08 - y) / 0.12, 0.0, 1.0) * 0.6
		return HumanoidMesh._w(HumanoidMesh.SPINE, 1.0 - h, HumanoidMesh.HIPS, h)
	var c := clampf((y - 1.08) / 0.2, 0.0, 1.0)
	return HumanoidMesh._w(HumanoidMesh.CHEST, c, HumanoidMesh.SPINE, 1.0 - c) if c > 0.0 else HumanoidMesh._w(HumanoidMesh.SPINE)


# ------------------------------------------------------------------ avental

## Avental de peito: pano na frente, do peito ao joelho, alça no pescoço e laço na cintura. Embaixo tem frente e verso.
static func _apron(w: HumanoidMesh.W, col: Color, s: float, fem: float) -> void:
	var n := 9
	var pts: Array = []
	var cols: Array = []
	var wts: Array = []
	for r: Array in APRON:
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		var wrow: Array = []
		var y := float(r[0])
		for j in n:
			var u := lerpf(1.0, -1.0, j / float(n - 1))
			var a := u * float(r[3])
			var bust := BUST * fem * cos(a) * cos(a) * smoothstep(1.12, 1.28, y)
			var hip := 1.0 + 0.09 * fem * smoothstep(1.04, 0.98, y)
			row.append(Vector3(sin(a) * float(r[1]) * s * hip, y, -cos(a) * float(r[2]) * s * hip - bust))
			var fold := 0.95 + 0.05 * cos(u * 9.0) if y < 1.0 else 1.0
			crow.append(Color(col.r * fold, col.g * fold, col.b * fold, col.a))
			wrow.append(_torso_weights(y) if y > 0.95 else HumanoidMesh._skirt(sin(a), float(r[4])))
		pts.append(row)
		cols.append(crow)
		wts.append(wrow)
	w.grid(pts, cols, wts, false, true, [], Vector3(0, 1.0, 0.2))
	var hem := APRON.size() - 4
	w.grid(pts.slice(hem), cols.slice(hem), wts.slice(hem), false, false, [], Vector3(0, 1.0, -1.0))
	var band := Color(col.r * 0.72, col.g * 0.72, col.b * 0.72, col.a)
	# bolso
	w.box(Vector3(0, 0.93, -0.143 * s), Vector3(0.17, 0.12, 0.006), band, HumanoidMesh._w(HumanoidMesh.HIPS))
	var top: Array = APRON[0]
	for side: float in [-1.0, 1.0]:
		var a := float(top[3]) * side
		var strap := PackedVector3Array([Vector3(sin(a) * float(top[1]) * s, float(top[0]) - 0.006, -cos(a) * float(top[2]) * s),
			Vector3(0.088 * side * s, 1.46, -0.098 * s), Vector3(0.078 * side * s, 1.53, -0.04), Vector3(0.072 * side * s, 1.553, 0.02),
			Vector3(0.036 * side * s, 1.562, 0.076), Vector3(0.0, 1.562, 0.084)])
		w.tube(strap, PackedFloat32Array([0.007, 0.007, 0.007, 0.007, 0.007, 0.007]), 5, band,
			HumanoidMesh._w(HumanoidMesh.CHEST, 0.8, HumanoidMesh.NECK, 0.2), false)
	var belt := PackedVector3Array()
	var radii := PackedFloat32Array()
	for k in 20:
		var a := TAU * k / 20.0
		belt.append(Vector3(sin(a) * 0.156 * s, 1.06, -cos(a) * 0.112 * s))
		radii.append(0.0085)
	w.tube(belt, radii, 5, band, HumanoidMesh._w(HumanoidMesh.SPINE), false, false, PackedColorArray(), true)
	for side: float in [-1.0, 1.0]:                # laço atrás
		w.ellipsoid(Vector3(0.035 * side, 1.056, 0.121 * s), Vector3(0.034, 0.018, 0.009), band, HumanoidMesh._w(HumanoidMesh.SPINE),
			Basis(Vector3.BACK, 0.35 * side), true)
		w.box(Vector3(0.018 * side, 0.99, 0.124 * s), Vector3(0.018, 0.13, 0.005), band, HumanoidMesh._w(HumanoidMesh.SPINE, 0.5, HumanoidMesh.HIPS, 0.5),
			Basis(Vector3.BACK, 0.12 * side))
