class_name FarFigure
extends RefCounted
## Figurante de fundo: uma pessoa em poucos polígonos (~400 triângulos) para a multidão distante.
## Uma malha só serve para todo mundo. As cores vêm de uma paleta (uma linha por aparência,
## Appearance) e a caminhada é animada no shader (shaders/far_figure.gdshader), sem esqueleto.
## Assim centenas de figurantes cabem numa MultiMesh: uma chamada de desenho.
##
## Mesmas proporções e pose de repouso do HumanoidMesh (em pé, olhando para −Z, direita = +X):
## de longe, trocar o figurante pelo NPC completo da mesma aparência não aparece na tela.
##
## Cor do vértice: r = região/15 (qual cor da paleta), g = membro/15 (o que se move junto).

# Regiões (colunas da paleta)
const R_SKIN := 0          # rosto, pescoço, mãos
const R_TOP := 1           # tronco, ombros
const R_FOREARM := 2       # manga comprida ou pele
const R_HIPS := 3          # quadril e coxa
const R_THIGH := 4         # parte de baixo da coxa (pele com short)
const R_SHIN := 5          # canela (pele com short ou vestido)
const R_SHOES := 6
const R_HAIR := 7
const PALETTE_SLOTS := 8
# Regiões que não vêm da paleta (o shader resolve)
const R_UMBRELLA := 8      # lona do guarda-chuva (cor da instância)
const R_UMBRELLA_IN := 9   # lado de dentro (mais escuro)
const R_METAL := 10        # cabo

# Membros (como se movem): 0 tronco e cabeça
const L_LEG_UP := 1
const L_LEG_LOW := 2
const R_LEG_UP := 3
const R_LEG_LOW := 4
const L_ARM_UP := 5
const L_ARM_LOW := 6
const R_ARM_UP := 7
const R_ARM_LOW := 8
const UMBRELLA := 9

const SEGS := 6

static var _mesh: ArrayMesh
static var _material: ShaderMaterial

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _i := PackedInt32Array()


## A malha compartilhada (com o material do shader de figurante já aplicado).
static func mesh() -> ArrayMesh:
	if _mesh == null:
		var f := FarFigure.new()
		f._build()
		_mesh = f._commit()
	return _mesh


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://shaders/far_figure.gdshader")
	return _material


## Cores de uma aparência por região (rgb em sRGB, a = tipo de material como no character.gdshader).
static func palette_row(a: Dictionary) -> PackedColorArray:
	var outfit := str(a.get("outfit", "casual"))
	var skin := _k(a.skin, HumanoidMesh.K_SKIN)
	var top := _k(a.top, HumanoidMesh.K_FABRIC)
	var bottom := _k(a.bottom, HumanoidMesh.K_FABRIC)
	var long_sleeves := outfit in ["tactical", "social", "hoodie"]
	var shorts := outfit == "beach"
	var dress := outfit == "dress"
	var extras: Array = a.get("extras", [])
	var hair := _k(a.hair_color, HumanoidMesh.K_HAIR)
	if str(a.get("hair", "")) == "bald":
		hair = skin
	if "cap" in extras or "cap_flat" in extras or "hood" in extras:
		hair = _k(a.top, HumanoidMesh.K_FABRIC)
		hair = Color(hair.r * 0.9, hair.g * 0.9, hair.b * 0.9, HumanoidMesh.K_FABRIC)
	if "helmet" in extras or "moto_helmet" in extras:
		hair = _k(a.helmet_color, HumanoidMesh.K_LEATHER)
	var row := PackedColorArray()
	row.resize(PALETTE_SLOTS)
	row[R_SKIN] = skin
	row[R_TOP] = _k(a.vest_color, HumanoidMesh.K_FABRIC) if "hi_vis" in extras else top
	row[R_FOREARM] = top if long_sleeves else skin
	row[R_HIPS] = _k(a.apron_color, HumanoidMesh.K_FABRIC) if "apron" in extras else bottom
	row[R_THIGH] = skin if shorts else bottom
	row[R_SHIN] = skin if (shorts or dress) else bottom
	row[R_SHOES] = _k(a.shoes, HumanoidMesh.K_LEATHER)
	row[R_HAIR] = hair
	return row


## Escala da instância para a aparência: altura igual à do rig; largura segue o porte.
static func instance_scale(a: Dictionary) -> Vector3:
	var h := float(a.get("height", 1.0))
	var w := h * (0.6 + 0.4 * float(a.get("build", 1.0)))
	return Vector3(w, h, w)


static func _k(hex: Variant, kind: float) -> Color:
	var c := Util.color(hex)
	return Color(c.r, c.g, c.b, kind)


# ------------------------------------------------------------------ geometria

func _build() -> void:
	# Tronco (quadril → ombros)
	_loft([
		[Vector3(0, 0.84, 0), 0.15, 0.105, R_HIPS, 0],
		[Vector3(0, 0.99, 0), 0.155, 0.11, R_HIPS, 0],
		[Vector3(0, 0.99, 0), 0.155, 0.11, R_TOP, 0],
		[Vector3(0, 1.18, 0), 0.15, 0.105, R_TOP, 0],
		[Vector3(0, 1.4, 0), 0.172, 0.115, R_TOP, 0],
		[Vector3(0, 1.49, 0), 0.15, 0.098, R_TOP, 0],
		[Vector3(0, 1.53, 0), 0.09, 0.07, R_TOP, 0],
	], true, true)
	# Pescoço, cabeça e cabelo (o cabelo é um elipsoide um pouco maior, recuado: o rosto aparece)
	_loft([
		[Vector3(0, 1.51, 0.005), 0.055, 0.055, R_SKIN, 0],
		[Vector3(0, 1.64, 0.0), 0.05, 0.052, R_SKIN, 0],
	], false, false)
	_ellipsoid(Vector3(0, 1.705, -0.004), Vector3(0.09, 0.115, 0.102), R_SKIN, 0, 8, 5)
	_ellipsoid(Vector3(0, 1.735, 0.012), Vector3(0.097, 0.105, 0.105), R_HAIR, 0, 8, 5)
	# Braços (ombro em y 1,49; cotovelo em 1,20, como no esqueleto)
	for side: float in [-1.0, 1.0]:
		var x := 0.2 * side
		var up := L_ARM_UP if side < 0.0 else R_ARM_UP
		var low := L_ARM_LOW if side < 0.0 else R_ARM_LOW
		_loft([
			[Vector3(x, 1.5, 0), 0.058, 0.06, R_TOP, up],
			[Vector3(x, 1.36, 0), 0.052, 0.055, R_TOP, up],
			[Vector3(x, 1.36, 0), 0.05, 0.053, R_FOREARM, up],
			[Vector3(x, 1.2, 0), 0.045, 0.047, R_FOREARM, up],
		], true, false)
		_loft([
			[Vector3(x, 1.2, 0), 0.045, 0.047, R_FOREARM, low],
			[Vector3(x, 0.98, -0.005), 0.035, 0.036, R_FOREARM, low],
			[Vector3(x, 0.98, -0.005), 0.032, 0.033, R_SKIN, low],
			[Vector3(x, 0.84, -0.006), 0.026, 0.036, R_SKIN, low],
		], false, true)
	# Pernas (quadril em y 0,93; joelho em 0,49)
	for side: float in [-1.0, 1.0]:
		var x := 0.095 * side
		var up := L_LEG_UP if side < 0.0 else R_LEG_UP
		var low := L_LEG_LOW if side < 0.0 else R_LEG_LOW
		_loft([
			[Vector3(x, 0.93, 0), 0.088, 0.09, R_HIPS, up],
			[Vector3(x, 0.7, 0), 0.077, 0.08, R_HIPS, up],
			[Vector3(x, 0.7, 0), 0.075, 0.078, R_THIGH, up],
			[Vector3(x, 0.49, 0.005), 0.058, 0.062, R_THIGH, up],
		], false, false)
		_loft([
			[Vector3(x, 0.49, 0.005), 0.058, 0.062, R_SHIN, low],
			[Vector3(x, 0.13, 0.005), 0.043, 0.046, R_SHIN, low],
			[Vector3(x, 0.13, 0.005), 0.047, 0.05, R_SHOES, low],
			[Vector3(x, 0.07, 0.0), 0.047, 0.05, R_SHOES, low],
		], false, false)
		_box(Vector3(x, 0.035, -0.045), Vector3(0.095, 0.07, 0.27), R_SHOES, low)
	# Guarda-chuva (o shader esconde quando a instância não usa): mesma geometria do Umbrella
	var grip := Umbrella.GRIP
	var top := Umbrella.TOP
	_stick(grip, top, 0.012, R_METAL, UMBRELLA)
	var apex := top + Vector3(0, 0.02, 0)
	var segs := Umbrella.SEGMENTS
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var p0 := top + Vector3(cos(a0) * Umbrella.RADIUS, -Umbrella.DROP, sin(a0) * Umbrella.RADIUS)
		var p1 := top + Vector3(cos(a1) * Umbrella.RADIUS, -Umbrella.DROP, sin(a1) * Umbrella.RADIUS)
		var n := (p0 - apex).cross(p1 - apex).normalized()
		if n.y < 0.0:
			n = -n
		_tri_flat(apex, p0, p1, n, R_UMBRELLA, UMBRELLA)
		_tri_flat(apex, p1, p0, -n, R_UMBRELLA_IN, UMBRELLA)


func _col(region: int, limb: int) -> Color:
	return Color(region / 15.0, limb / 15.0, 0.0, 1.0)


func _push(p: Vector3, n: Vector3, region: int, limb: int) -> int:
	_v.append(p)
	_n.append(n)
	_c.append(_col(region, limb))
	return _v.size() - 1


func _tri(a: int, b: int, c: int, outward: Vector3) -> void:
	if (_v[b] - _v[a]).cross(_v[c] - _v[a]).dot(outward) > 0.0:
		_i.append_array([a, c, b])
	else:
		_i.append_array([a, b, c])


## Anéis horizontais empilhados; ring = [centro, rx, rz, região, membro]. Anéis repetidos na mesma
## altura só trocam a cor (sem faces entre eles).
func _loft(rings: Array, cap_first: bool, cap_last: bool) -> void:
	var start := _v.size()
	for r: Array in rings:
		var c: Vector3 = r[0]
		var rx := float(r[1])
		var rz := float(r[2])
		for j in SEGS:
			var a := TAU * j / SEGS
			var n := Vector3(cos(a) / rx, 0.0, sin(a) / rz).normalized()
			_push(c + Vector3(cos(a) * rx, 0.0, sin(a) * rz), n, int(r[3]), int(r[4]))
	for i in rings.size() - 1:
		var ca: Vector3 = rings[i][0]
		var cb: Vector3 = rings[i + 1][0]
		if ca.distance_to(cb) < 0.0001:
			continue
		for j in SEGS:
			var j1 := (j + 1) % SEGS
			var a := start + i * SEGS + j
			var b := start + i * SEGS + j1
			var c := start + (i + 1) * SEGS + j1
			var d := start + (i + 1) * SEGS + j
			var out := (_v[a] + _v[c]) * 0.5 - (ca + cb) * 0.5
			out.y = 0.0
			_tri(a, b, c, out)
			_tri(a, c, d, out)
	var last := rings.size() - 1
	if cap_first:
		var y0 := (rings[0][0] as Vector3).y
		_cap(rings[0], start, 1.0 if y0 > (rings[1][0] as Vector3).y else -1.0)
	if cap_last:
		var y1 := (rings[last][0] as Vector3).y
		_cap(rings[last], start + last * SEGS, 1.0 if y1 > (rings[last - 1][0] as Vector3).y else -1.0)


## Tampa de um anel (dir: +1 para cima, −1 para baixo).
func _cap(r: Array, first: int, dir: float) -> void:
	var c: Vector3 = r[0]
	var tip := _push(c + Vector3(0, 0.015 * dir, 0), Vector3(0, dir, 0), int(r[3]), int(r[4]))
	for j in SEGS:
		_tri(first + j, first + (j + 1) % SEGS, tip, Vector3(0, dir, 0))


func _ellipsoid(c: Vector3, rad: Vector3, region: int, limb: int, around: int, rings: int) -> void:
	var start := _v.size()
	for i in rings + 1:
		var lat := PI * float(i) / rings - PI * 0.5
		for j in around:
			var lon := TAU * float(j) / around
			var u := Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
			var n := Vector3(u.x / rad.x, u.y / rad.y, u.z / rad.z).normalized()
			_push(c + u * rad, n, region, limb)
	for i in rings:
		for j in around:
			var j1 := (j + 1) % around
			var a := start + i * around + j
			var b := start + i * around + j1
			var d := start + (i + 1) * around + j
			var e := start + (i + 1) * around + j1
			var out := (_v[a] + _v[e]) * 0.5 - c
			if i > 0:
				_tri(a, b, e, out)
			if i < rings - 1:
				_tri(a, e, d, out)


func _box(c: Vector3, size: Vector3, region: int, limb: int) -> void:
	var h := size * 0.5
	for f: Array in [
		[Vector3.UP, [Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]],
		[Vector3.BACK, [Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]],
		[Vector3.FORWARD, [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z)]],
		[Vector3.RIGHT, [Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z)]],
		[Vector3.LEFT, [Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, h.y, -h.z)]],
	]:
		var n: Vector3 = f[0]
		var q: Array = f[1]
		var i0 := _push(c + (q[0] as Vector3), n, region, limb)
		var i1 := _push(c + (q[1] as Vector3), n, region, limb)
		var i2 := _push(c + (q[2] as Vector3), n, region, limb)
		var i3 := _push(c + (q[3] as Vector3), n, region, limb)
		_tri(i0, i1, i2, n)
		_tri(i0, i2, i3, n)


## Haste fina de seção quadrada entre dois pontos.
func _stick(a: Vector3, b: Vector3, r: float, region: int, limb: int) -> void:
	var axis := (b - a).normalized()
	var side := axis.cross(Vector3.FORWARD).normalized()
	var side2 := axis.cross(side).normalized()
	var offs := [side * r, side2 * r, -side * r, -side2 * r]
	var start := _v.size()
	for o: Vector3 in offs:
		_push(a + o, o.normalized(), region, limb)
		_push(b + o, o.normalized(), region, limb)
	for k in 4:
		var k1 := (k + 1) % 4
		var p0 := start + k * 2
		var p1 := start + k1 * 2
		var out: Vector3 = (offs[k] as Vector3) + (offs[k1] as Vector3)
		_tri(p0, p1, p1 + 1, out)
		_tri(p0, p1 + 1, p0 + 1, out)


func _tri_flat(a: Vector3, b: Vector3, c: Vector3, n: Vector3, region: int, limb: int) -> void:
	var i0 := _push(a, n, region, limb)
	var i1 := _push(b, n, region, limb)
	var i2 := _push(c, n, region, limb)
	_tri(i0, i1, i2, n)


func _commit() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_COLOR] = _c
	arrays[Mesh.ARRAY_INDEX] = _i
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.surface_set_material(0, material())
	# membros e guarda-chuva se movem no shader: caixa folgada
	m.custom_aabb = AABB(Vector3(-0.9, -0.1, -0.9), Vector3(1.8, 2.4, 1.8))
	return m
