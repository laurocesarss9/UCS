class_name HumanoidMesh
extends RefCounted
## Gera personagens procedurais com esqueleto de 17 ossos: corpo em anéis (loft) com pesos
## suavizados nas juntas, cabeça com rosto simples, cabelo, roupas e equipamentos por cores de
## vértice (ver shaders/character.gdshader). A malha é compartilhada entre personagens iguais.
##
## Pose de repouso: em pé, braços ao longo do corpo, olhando para −Z (direita do personagem = +X).

const BONES := [
	["Hips", -1, Vector3(0, 0.98, 0)],
	["Spine", 0, Vector3(0, 0.10, 0)],
	["Chest", 1, Vector3(0, 0.20, 0)],
	["Neck", 2, Vector3(0, 0.25, 0)],
	["Head", 3, Vector3(0, 0.08, 0)],
	["UpperArm.L", 2, Vector3(-0.2, 0.21, 0)],
	["LowerArm.L", 5, Vector3(0, -0.29, 0)],
	["Hand.L", 6, Vector3(0, -0.26, 0)],
	["UpperArm.R", 2, Vector3(0.2, 0.21, 0)],
	["LowerArm.R", 8, Vector3(0, -0.29, 0)],
	["Hand.R", 9, Vector3(0, -0.26, 0)],
	["UpperLeg.L", 0, Vector3(-0.095, -0.05, 0)],
	["LowerLeg.L", 11, Vector3(0, -0.44, 0)],
	["Foot.L", 12, Vector3(0, -0.43, 0)],
	["UpperLeg.R", 0, Vector3(0.095, -0.05, 0)],
	["LowerLeg.R", 14, Vector3(0, -0.44, 0)],
	["Foot.R", 15, Vector3(0, -0.43, 0)],
]
const HIPS := 0
const SPINE := 1
const CHEST := 2
const NECK := 3
const HEAD := 4
const UARM_L := 5
const LARM_L := 6
const HAND_L := 7
const UARM_R := 8
const LARM_R := 9
const HAND_R := 10
const ULEG_L := 11
const LLEG_L := 12
const FOOT_L := 13
const ULEG_R := 14
const LLEG_R := 15
const FOOT_R := 16

const K_SKIN := 0.0
const K_FABRIC := 0.2
const K_CAMO := 0.4
const K_LEATHER := 0.6
const K_HAIR := 0.8
const K_EYE := 1.0

static var _cache: Dictionary = {}
static var _sphere: Array = []


static func create_skeleton() -> Skeleton3D:
	var sk := Skeleton3D.new()
	for b: Array in BONES:
		var idx := sk.add_bone(b[0])
		if int(b[1]) >= 0:
			sk.set_bone_parent(idx, int(b[1]))
		sk.set_bone_rest(idx, Transform3D(Basis.IDENTITY, b[2]))
	sk.reset_bone_poses()
	return sk


static func get_mesh(a: Dictionary) -> ArrayMesh:
	var k := Appearance.key(a)
	if not _cache.has(k):
		_cache[k] = _build(a)
	return _cache[k]


static func clear_cache() -> void:
	_cache.clear()


# --- Escritor de geometria com pesos -------------------------------------------------------------

class W:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()

	func push(p: Vector3, n: Vector3, c: Color, w: Dictionary) -> int:
		verts.append(p)
		normals.append(n)
		colors.append(c)
		uvs.append(Vector2(p.x, p.y))
		uv2s.append(Vector2(p.z, 0.0))
		var keys: Array = w.keys()
		keys.sort_custom(func(x: int, y: int) -> bool: return float(w[x]) > float(w[y]))
		var total := 0.0
		for i in mini(4, keys.size()):
			total += float(w[keys[i]])
		for i in 4:
			if i < keys.size():
				bones.append(int(keys[i]))
				weights.append(float(w[keys[i]]) / maxf(total, 0.0001))
			else:
				bones.append(0)
				weights.append(0.0)
		return verts.size() - 1

	func tri(a: int, b: int, c: int, outward: Vector3) -> void:
		if (verts[b] - verts[a]).cross(verts[c] - verts[a]).dot(outward) > 0.0:
			indices.append_array([a, c, b])
		else:
			indices.append_array([a, b, c])

	## Anéis horizontais empilhados (em pose de repouso todos os membros são verticais).
	## ring = [centro: Vector3, rx: float, rz: float, cor: Color, pesos: Dictionary]
	func loft(rings: Array, segs: int, cap_bottom: bool = false, cap_top: bool = false) -> void:
		var start := verts.size()
		for r: Array in rings:
			var c: Vector3 = r[0]
			var rx := float(r[1])
			var rz := float(r[2])
			for j in segs:
				var a := TAU * j / segs
				var p := c + Vector3(cos(a) * rx, 0.0, sin(a) * rz)
				var n := Vector3(cos(a) / maxf(rx, 0.001), 0.0, sin(a) / maxf(rz, 0.001)).normalized()
				push(p, n, r[3], r[4])
		for i in rings.size() - 1:
			var ca: Vector3 = rings[i][0]
			var cb: Vector3 = rings[i + 1][0]
			if ca.distance_to(cb) < 0.0001:
				continue  # anel duplicado (troca de cor): sem faces entre eles
			for j in segs:
				var j1 := (j + 1) % segs
				var a := start + i * segs + j
				var b := start + i * segs + j1
				var c := start + (i + 1) * segs + j1
				var d := start + (i + 1) * segs + j
				var out := ((verts[a] + verts[c]) * 0.5 - (ca + cb) * 0.5)
				out.y = 0.0
				tri(a, b, c, out)
				tri(a, c, d, out)
		if cap_bottom:
			_cap(rings[0], start, segs, -1.0)
		if cap_top:
			_cap(rings[rings.size() - 1], start + (rings.size() - 1) * segs, segs, 1.0)

	func _cap(r: Array, first: int, segs: int, dir: float) -> void:
		var c: Vector3 = r[0]
		var tip := push(c + Vector3(0, 0.02 * dir, 0), Vector3(0, dir, 0), r[3], r[4])
		for j in segs:
			tri(first + j, first + (j + 1) % segs, tip, Vector3(0, dir, 0))

	func ellipsoid(c: Vector3, rad: Vector3, col: Color, w: Dictionary, basis: Basis = Basis.IDENTITY) -> void:
		var arr := HumanoidMesh.sphere_arrays()
		var pv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var pi: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var start := verts.size()
		var b := basis * Basis.from_scale(rad)
		var nb := b.inverse().transposed()
		for i in pv.size():
			push(c + b * pv[i], (nb * pn[i]).normalized(), col, w)
		for idx in pi:
			indices.append(start + idx)

	func box(c: Vector3, size: Vector3, col: Color, w: Dictionary, basis: Basis = Basis.IDENTITY) -> void:
		var h := size * 0.5
		var faces := [
			[Vector3.UP, [Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]],
			[Vector3.DOWN, [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z)]],
			[Vector3.BACK, [Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]],
			[Vector3.FORWARD, [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z)]],
			[Vector3.RIGHT, [Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z)]],
			[Vector3.LEFT, [Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, h.y, -h.z)]],
		]
		for f: Array in faces:
			var n: Vector3 = basis * (f[0] as Vector3)
			var q: Array = f[1]
			var i0 := push(c + basis * (q[0] as Vector3), n, col, w)
			var i1 := push(c + basis * (q[1] as Vector3), n, col, w)
			var i2 := push(c + basis * (q[2] as Vector3), n, col, w)
			var i3 := push(c + basis * (q[3] as Vector3), n, col, w)
			tri(i0, i1, i2, n)
			tri(i0, i2, i3, n)

	## Superfície em grade: pts[i] é a linha i (PackedVector3Array, mesmo número de colunas em todas);
	## cols[i] (PackedColorArray) as cores e wts[i][j] os pesos de cada ponto. Com `ring`, a última
	## coluna liga na primeira. Normais lisas pela própria grade (du × dv; `flip` inverte), ou dadas
	## em `nrm` (mesmo formato de pts). `center`: para onde a normal NÃO aponta, se a grade degenerar
	## (polo). `keep(i, j)` falso pula o quadrado que começa em (i, j) (cascas recortadas).
	func grid(pts: Array, cols: Array, wts: Array, ring: bool, flip: bool = false, nrm: Array = [],
			center: Vector3 = Vector3.INF, keep: Callable = Callable()) -> void:
		var rows := pts.size()
		var ncol := (pts[0] as PackedVector3Array).size()
		var start := verts.size()
		for i in rows:
			var row: PackedVector3Array = pts[i]
			var crow: PackedColorArray = cols[i]
			var wrow: Array = wts[i]
			for j in ncol:
				var n: Vector3
				if not nrm.is_empty():
					n = (nrm[i] as PackedVector3Array)[j]
				else:
					var jp := (j + 1) % ncol if ring else mini(j + 1, ncol - 1)
					var jm := (j - 1 + ncol) % ncol if ring else maxi(j - 1, 0)
					var du: Vector3 = row[jp] - row[jm]
					var dv: Vector3 = (pts[mini(i + 1, rows - 1)] as PackedVector3Array)[j] \
						- (pts[maxi(i - 1, 0)] as PackedVector3Array)[j]
					n = du.cross(dv)
					if flip:
						n = -n
					if n.length_squared() < 1e-14:
						n = (row[j] - center) if center.is_finite() else Vector3.UP
				push(row[j], n.normalized(), crow[j], wrow[j])
		for i in rows - 1:
			for j in (ncol if ring else ncol - 1):
				if keep.is_valid() and not keep.call(i, j):
					continue
				var j1 := (j + 1) % ncol
				var a := start + i * ncol + j
				var b := start + i * ncol + j1
				var c := start + (i + 1) * ncol + j1
				var d := start + (i + 1) * ncol + j
				var out: Vector3 = normals[a] + normals[b] + normals[c] + normals[d]
				tri(a, b, c, out)
				tri(a, c, d, out)

	## Tubo ao longo de um caminho (anéis perpendiculares, transporte paralelo): dedos, golas,
	## bainhas, alças e armações. `ring_cols` (opcional) dá uma cor por anel. `closed`: o caminho é
	## um laço (gola, bainha). Pontas arredondadas com `cap_end`/`cap_start`.
	func tube(path: PackedVector3Array, radii: PackedFloat32Array, segs: int, col: Color, wt: Dictionary,
			cap_end: bool = true, cap_start: bool = false, ring_cols: PackedColorArray = PackedColorArray(),
			closed: bool = false, flat: float = 1.0) -> void:
		var n := path.size()
		var start := verts.size()
		var t0 := ((path[1] - path[n - 1]) if closed else (path[1] - path[0])).normalized()
		var refv := Vector3.UP if absf(t0.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
		var u := t0.cross(refv).normalized()
		var tangents: Array[Vector3] = []
		for i in n:
			var a: Vector3 = path[(i - 1 + n) % n] if (closed or i > 0) else path[0]
			var b: Vector3 = path[(i + 1) % n] if (closed or i < n - 1) else path[n - 1]
			var t := (b - a).normalized()
			tangents.append(t)
			u = (u - t * u.dot(t)).normalized()
			var v := t.cross(u)
			var c: Color = ring_cols[i] if i < ring_cols.size() else col
			for k in segs:
				var ang := TAU * k / segs
				var dir := u * cos(ang) + v * sin(ang)
				var off := u * cos(ang) * radii[i] + v * sin(ang) * radii[i] * flat
				push(path[i] + off, dir, c, wt)
		var last := n if closed else n - 1
		for i in last:
			var i1 := (i + 1) % n
			for k in segs:
				var k1 := (k + 1) % segs
				var a := start + i * segs + k
				var b := start + i * segs + k1
				var c := start + i1 * segs + k1
				var d := start + i1 * segs + k
				var out: Vector3 = normals[a] + normals[c]
				tri(a, b, c, out)
				tri(a, c, d, out)
		if closed:
			return
		if cap_end:
			var te: Vector3 = tangents[n - 1]
			var ce: Color = ring_cols[n - 1] if ring_cols.size() >= n else col
			var tip := push(path[n - 1] + te * radii[n - 1] * 0.8, te, ce, wt)
			for k in segs:
				tri(start + (n - 1) * segs + k, start + (n - 1) * segs + (k + 1) % segs, tip, te)
		if cap_start:
			var ts: Vector3 = -tangents[0]
			var cs: Color = ring_cols[0] if ring_cols.size() > 0 else col
			var tip0 := push(path[0] + ts * radii[0] * 0.6, ts, cs, wt)
			for k in segs:
				tri(start + k, start + (k + 1) % segs, tip0, ts)

	func commit(material: Material) -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		arrays[Mesh.ARRAY_INDEX] = indices
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		m.surface_set_material(0, material)
		m.custom_aabb = AABB(Vector3(-1.2, -0.3, -1.2), Vector3(2.4, 2.6, 2.4))
		return m


static func sphere_arrays() -> Array:
	if _sphere.is_empty():
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 12
		sm.rings = 7
		_sphere = sm.get_mesh_arrays()
	return _sphere


static func _c(hex: Variant, kind: float, mul: float = 1.0) -> Color:
	var c := Util.color(hex)
	return Color(c.r * mul, c.g * mul, c.b * mul, kind)


static func _w(a: int, wa: float = 1.0, b: int = -1, wb: float = 0.0) -> Dictionary:
	var d := {a: wa}
	if b >= 0 and wb > 0.0:
		d[b] = wb
	return d


# --- Corpo -----------------------------------------------------------------------------------------

static func _build(a: Dictionary) -> ArrayMesh:
	var w := W.new()
	var s := float(a.build)
	var outfit: String = a.outfit
	var extras: Array = a.get("extras", [])
	var tactical := outfit == "tactical"
	var top_kind := K_CAMO if tactical else K_FABRIC
	var skin := _c(a.skin, K_SKIN)
	var top := _c(a.top, top_kind)
	var bottom := _c(a.bottom, K_CAMO if tactical else K_FABRIC)
	var shoes := _c(a.shoes, K_LEATHER)
	var hair := _c(a.hair_color, K_HAIR)
	var long_sleeves := outfit in ["tactical", "social", "hoodie"]
	var shorts := outfit == "beach"
	var dress := outfit == "dress"
	var shirtless := false
	var hero := bool(a.get("hero", false))
	var fem := float((a.get("face", {}) as Dictionary).get("fem", 0.0)) if hero else 0.0

	# Tronco (da virilha aos ombros)
	var waist_top := top if not dress else bottom
	var rings := [
		[Vector3(0, 0.84, 0), 0.15 * s, 0.105 * s, bottom, _w(HIPS)],
		[Vector3(0, 0.92, 0), 0.165 * s, 0.115 * s, bottom, _w(HIPS)],
		[Vector3(0, 0.99, 0), 0.155 * s, 0.11 * s, bottom, _w(HIPS, 0.7, SPINE, 0.3)],
		[Vector3(0, 0.99, 0), 0.155 * s, 0.11 * s, waist_top, _w(HIPS, 0.7, SPINE, 0.3)],
		[Vector3(0, 1.08, 0), 0.145 * s, 0.1 * s, waist_top, _w(SPINE)],
		[Vector3(0, 1.18, 0), 0.15 * s, 0.105 * s, top, _w(SPINE, 0.5, CHEST, 0.5)],
		[Vector3(0, 1.3, 0), 0.165 * s, 0.115 * s, top, _w(CHEST)],
		[Vector3(0, 1.4, 0), 0.172 * s, 0.115 * s, top, _w(CHEST)],
		[Vector3(0, 1.47, 0), 0.16 * s, 0.1 * s, top, _w(CHEST)],
		[Vector3(0, 1.52, 0), 0.1 * s, 0.075 * s, top, _w(CHEST, 0.6, NECK, 0.4)],
	]
	if fem > 0.5:
		# cintura mais fina e quadril mais largo
		rings[1][1] *= 1.06
		for k in [4, 5]:
			rings[k][1] *= 0.88
		if not tactical:
			# busto: o peito avança na frente (anéis mais fundos, centro um pouco à frente)
			rings[6][0] = Vector3(0, 1.3, -0.012 * s)
			rings[6][2] *= 1.12
			rings[7][0] = Vector3(0, 1.4, -0.006 * s)
			rings[7][2] *= 1.06
	w.loft(rings, 14, true, true)
	HeroBody.shoulders(w, s, top)
	# Pescoço e cabeça
	var neck_col := top if outfit == "hoodie" else skin
	var nr := (1.12 - 0.1 * fem) if hero else 1.0
	w.loft([
		[Vector3(0, 1.5, 0.005), 0.056 * nr, 0.056 * nr, neck_col, _w(NECK, 0.6, CHEST, 0.4)],
		[Vector3(0, 1.58, 0.005), 0.052 * nr, 0.054 * nr, skin, _w(NECK)],
		[Vector3(0, 1.645, 0.0), 0.05 * nr, 0.052 * nr, skin, _w(NECK, 0.4, HEAD, 0.6)],
	], 10)
	if hero:
		HeroHead.build(w, a, skin, hair, extras)   # personagens principais: rosto esculpido
	else:
		_head(w, a, skin, hair, extras)
	# Braços
	for side: float in [-1.0, 1.0]:
		var ua := UARM_L if side < 0.0 else UARM_R
		var la := LARM_L if side < 0.0 else LARM_R
		var hd := HAND_L if side < 0.0 else HAND_R
		var x := 0.2 * side * (0.92 + 0.08 * s)
		var arm_r := 0.92 + 0.12 * s
		var sleeve_end := 0.97 if long_sleeves else (1.36 if not shirtless else 1.5)
		# o braço começa numa cúpula (deltoide) na altura do ombro; o trapézio de HeroBody.shoulders
		# liga essa cúpula ao pescoço
		var arm_rings := [
			[Vector3(x - 0.014 * side, 1.499, 0), 0.006 * arm_r, 0.006 * arm_r, top, _w(CHEST, 0.5, ua, 0.5)],
			[Vector3(x - 0.012 * side, 1.494, 0), 0.026 * arm_r, 0.027 * arm_r, top, _w(CHEST, 0.45, ua, 0.55)],
			[Vector3(x - 0.008 * side, 1.482, 0), 0.043 * arm_r, 0.045 * arm_r, top, _w(CHEST, 0.35, ua, 0.65)],
			[Vector3(x - 0.004 * side, 1.465, 0), 0.053 * arm_r, 0.055 * arm_r, top, _w(ua, 0.75, CHEST, 0.25)],
			[Vector3(x, 1.445, 0), 0.056 * arm_r, 0.058 * arm_r, top, _w(ua, 0.8, CHEST, 0.2)],
			[Vector3(x, 1.36, 0), 0.051 * arm_r, 0.054 * arm_r, top, _w(ua)],
		]
		if not long_sleeves:
			arm_rings.append([Vector3(x, 1.36, 0), 0.049 * arm_r, 0.052 * arm_r, skin, _w(ua)])
		var lower := skin if not long_sleeves else top
		var hand_col := _c("#1C1D20", K_LEATHER) if tactical else skin
		var wrist := hand_col if tactical else skin      # luva tática cobre o pulso
		arm_rings.append_array([
			[Vector3(x, 1.23, 0), 0.045 * arm_r, 0.047 * arm_r, lower, _w(ua, 0.55, la, 0.45)],
			[Vector3(x, 1.13, -0.003), 0.043 * arm_r, 0.045 * arm_r, lower, _w(la, 0.85, ua, 0.15)],
			[Vector3(x, 1.02, -0.005), 0.036 * arm_r, 0.037 * arm_r, lower, _w(la)],
		])
		if long_sleeves:
			arm_rings.append([Vector3(x, 0.975, -0.005), 0.036 * arm_r, 0.037 * arm_r, lower, _w(la, 0.8, hd, 0.2)])
			arm_rings.append([Vector3(x, 0.975, -0.005), 0.031 * arm_r, 0.031 * arm_r, wrist, _w(la, 0.8, hd, 0.2)])
		arm_rings.append([Vector3(x, 0.955, -0.005), 0.03 * arm_r, 0.028 * arm_r, wrist, _w(la, 0.5, hd, 0.5)])
		w.loft(arm_rings, 10)
		if hero:
			HeroBody.hand(w, x, side, hand_col, hd, tactical)
		else:
			w.ellipsoid(Vector3(x, 0.885, -0.006), Vector3(0.03, 0.062, 0.046), hand_col, _w(hd))
			w.ellipsoid(Vector3(x - 0.004 * side, 0.915, -0.04), Vector3(0.014, 0.032, 0.014), hand_col, _w(hd), Basis(Vector3.RIGHT, -0.35))
	# Pernas
	for side: float in [-1.0, 1.0]:
		var ul := ULEG_L if side < 0.0 else ULEG_R
		var ll := LLEG_L if side < 0.0 else LLEG_R
		var ft := FOOT_L if side < 0.0 else FOOT_R
		var x := 0.095 * side * (0.94 + 0.06 * s)
		var leg_r := 0.9 + 0.14 * s
		var leg_col := bottom
		var lower_leg := bottom if not (shorts or dress) else skin
		var thigh_low := bottom if not dress else skin
		var leg_rings := [
			[Vector3(x, 0.9, 0), 0.086 * leg_r, 0.09 * leg_r, leg_col if not dress else skin, _w(ul, 0.7, HIPS, 0.3)],
			[Vector3(x, 0.78, 0), 0.077 * leg_r, 0.081 * leg_r, thigh_low, _w(ul)],
		]
		if shorts:
			leg_rings.append([Vector3(x, 0.64, 0), 0.07 * leg_r, 0.073 * leg_r, bottom, _w(ul)])
			leg_rings.append([Vector3(x, 0.64, 0), 0.064 * leg_r, 0.067 * leg_r, skin, _w(ul)])
		var boot_top := 0.24 if tactical else 0.13
		leg_rings.append_array([
			[Vector3(x, 0.51, 0.005), 0.056 * leg_r, 0.06 * leg_r, lower_leg, _w(ul, 0.5, ll, 0.5)],
			[Vector3(x, 0.4, 0.012), 0.052 * leg_r, 0.058 * leg_r, lower_leg, _w(ll)],
			[Vector3(x, boot_top, 0.005), 0.043 * leg_r, 0.046 * leg_r, lower_leg, _w(ll)],
			[Vector3(x, boot_top, 0.005), 0.046 * leg_r, 0.049 * leg_r, shoes, _w(ll)],
			[Vector3(x, 0.09, 0.0), 0.042 * leg_r, 0.045 * leg_r, shoes, _w(ll, 0.6, ft, 0.4)],
		])
		w.loft(leg_rings, 10)
		# Calçado
		if outfit == "beach" and not tactical:
			w.ellipsoid(Vector3(x, 0.035, -0.045), Vector3(0.042, 0.032, 0.115), skin, _w(ft))
			w.box(Vector3(x, 0.008, -0.045), Vector3(0.09, 0.016, 0.26), shoes, _w(ft))
		else:
			w.ellipsoid(Vector3(x, 0.05, -0.048), Vector3(0.05, 0.05, 0.135), shoes, _w(ft))
			if not hero:
				w.box(Vector3(x, 0.013, -0.045), Vector3(0.096, 0.026, 0.275), _c("#1A1A1A", K_LEATHER), _w(ft))
	# Saia / vestido
	if dress:
		w.loft([
			[Vector3(0, 1.0, 0), 0.158 * s, 0.113 * s, bottom, _w(HIPS, 0.8, SPINE, 0.2)],
			[Vector3(0, 0.86, 0), 0.19 * s, 0.15 * s, bottom, _w(HIPS)],
			[Vector3(0, 0.62, 0.0), 0.22 * s, 0.18 * s, bottom, _w(HIPS)],
			[Vector3(0, 0.52, 0.0), 0.225 * s, 0.185 * s, bottom, _w(HIPS)],
		], 16)
	# Moletom com capuz: barra mais larga
	if outfit == "hoodie":
		w.loft([
			[Vector3(0, 0.93, 0), 0.168 * s, 0.122 * s, top, _w(HIPS, 0.6, SPINE, 0.4)],
			[Vector3(0, 1.02, 0), 0.162 * s, 0.118 * s, top, _w(SPINE)],
		], 14)
		w.ellipsoid(Vector3(0, 1.49, 0.07), Vector3(0.13, 0.06, 0.08), top, _w(CHEST))
	# Estampa
	if "shirt_print" in extras:
		var pc := Color.from_hsv(fmod(Util.color(a.top).h + 0.45, 1.0), 0.65, 0.85, K_FABRIC)
		var pz := -0.141 * s if (fem > 0.5 and not tactical) else -0.118 * s
		w.box(Vector3(0, 1.33, pz), Vector3(0.12, 0.1, 0.006), pc, _w(CHEST))
	if outfit == "social":
		w.box(Vector3(0, 1.33, -0.117 * s), Vector3(0.035, 0.26, 0.008), _c(a.bottom, K_FABRIC, 0.8), _w(CHEST))
	# Equipamento tático
	if tactical:
		_tactical(w, a, s, extras)
	if "bag" in extras:
		w.box(Vector3(0.19 * s, 0.98, 0.02), Vector3(0.06, 0.2, 0.24), _c("#5A4636", K_LEATHER), _w(HIPS))
	if hero:
		HeroBody.details(w, a, s, top, bottom, shoes, skin)
	return w.commit(Materials.get_material("character"))


static func _head(w: W, a: Dictionary, skin: Color, hair: Color, extras: Array) -> void:
	var hw := _w(HEAD)
	w.ellipsoid(Vector3(0, 1.705, -0.004), Vector3(0.09, 0.115, 0.102), skin, hw)
	w.ellipsoid(Vector3(0, 1.645, -0.032), Vector3(0.067, 0.05, 0.07), skin, hw)
	w.box(Vector3(0, 1.69, -0.106), Vector3(0.022, 0.04, 0.026), Color(skin.r * 0.93, skin.g * 0.9, skin.b * 0.88, K_SKIN), hw, Basis(Vector3.RIGHT, -0.18))
	for sx: float in [-1.0, 1.0]:
		w.ellipsoid(Vector3(0.033 * sx, 1.716, -0.089), Vector3(0.014, 0.009, 0.006), Color(0.93, 0.92, 0.9, K_EYE), hw)
		w.ellipsoid(Vector3(0.033 * sx, 1.716, -0.094), Vector3(0.0075, 0.0075, 0.003), Color(0.12, 0.08, 0.05, K_EYE), hw)
		w.box(Vector3(0.034 * sx, 1.737, -0.096), Vector3(0.032, 0.007, 0.008), hair, hw, Basis(Vector3.FORWARD, -0.08 * sx))
		w.ellipsoid(Vector3(0.09 * sx, 1.7, 0.002), Vector3(0.013, 0.028, 0.02), skin, hw)
	w.box(Vector3(0, 1.652, -0.098), Vector3(0.038, 0.007, 0.006), Color(skin.r * 0.72, skin.g * 0.55, skin.b * 0.52, K_SKIN), hw)
	match String(a.get("facial_hair", "")):
		"mustache":
			w.box(Vector3(0, 1.666, -0.101), Vector3(0.05, 0.013, 0.012), hair, hw)
		"beard":
			w.ellipsoid(Vector3(0, 1.646, -0.036), Vector3(0.074, 0.056, 0.074), hair, hw)
	var covered := "cap" in extras or "cap_flat" in extras or "hood" in extras
	match String(a.hair):
		"short":
			w.ellipsoid(Vector3(0, 1.762, 0.012), Vector3(0.097, 0.076, 0.104), hair, hw)
		"buzz":
			w.ellipsoid(Vector3(0, 1.758, 0.01), Vector3(0.093, 0.072, 0.1), hair, hw)
		"curly":
			w.ellipsoid(Vector3(0, 1.775, 0.012), Vector3(0.118, 0.088, 0.122), hair, hw)
		"bun":
			w.ellipsoid(Vector3(0, 1.762, 0.012), Vector3(0.097, 0.076, 0.104), hair, hw)
			if not covered:
				w.ellipsoid(Vector3(0, 1.78, 0.1), Vector3(0.046, 0.044, 0.042), hair, hw)
		"long":
			w.ellipsoid(Vector3(0, 1.762, 0.012), Vector3(0.099, 0.078, 0.106), hair, hw)
			w.ellipsoid(Vector3(0, 1.63, 0.055), Vector3(0.1, 0.14, 0.06), hair, _w(HEAD, 0.7, NECK, 0.3))
		"wrap":
			var cloth := Color(hair.r, hair.g, hair.b, K_FABRIC)
			w.ellipsoid(Vector3(0, 1.785, 0.018), Vector3(0.106, 0.085, 0.114), cloth, hw)
			w.ellipsoid(Vector3(0, 1.84, -0.04), Vector3(0.05, 0.035, 0.045), cloth, hw)
	if "glasses" in extras:
		var frame := Color(0.1, 0.1, 0.11, K_LEATHER)
		w.box(Vector3(0, 1.72, -0.101), Vector3(0.1, 0.007, 0.006), frame, hw)
		for sx: float in [-1.0, 1.0]:
			w.box(Vector3(0.033 * sx, 1.716, -0.102), Vector3(0.032, 0.024, 0.003), Color(0.15, 0.18, 0.2, K_LEATHER), hw)
	if "cap" in extras:
		var cc := _c("#2E3238" if a.outfit == "tactical" else a.top, K_FABRIC, 0.9)
		w.ellipsoid(Vector3(0, 1.776, 0.006), Vector3(0.1, 0.062, 0.108), cc, hw)
		w.box(Vector3(0, 1.763, -0.112), Vector3(0.11, 0.012, 0.085), cc, hw, Basis(Vector3.RIGHT, 0.12))
	elif "cap_flat" in extras:
		var cc := _c("#5C5446", K_FABRIC)
		w.ellipsoid(Vector3(0, 1.79, -0.008), Vector3(0.106, 0.042, 0.118), cc, hw)
		w.box(Vector3(0, 1.772, -0.112), Vector3(0.1, 0.01, 0.05), cc, hw, Basis(Vector3.RIGHT, 0.2))
	if "hood" in extras:
		w.ellipsoid(Vector3(0, 1.735, 0.03), Vector3(0.112, 0.118, 0.112), _c(a.top, K_FABRIC), hw)


static func _tactical(w: W, a: Dictionary, s: float, extras: Array) -> void:
	var vest := _c("#2A2E33", K_LEATHER)
	var strap := _c("#1E1F22", K_LEATHER)
	if "vest" in extras:
		w.loft([
			[Vector3(0, 1.02, 0), 0.165 * s, 0.122 * s, vest, _w(SPINE, 0.6, HIPS, 0.4)],
			[Vector3(0, 1.18, 0), 0.172 * s, 0.128 * s, vest, _w(SPINE, 0.5, CHEST, 0.5)],
			[Vector3(0, 1.3, 0), 0.186 * s, 0.137 * s, vest, _w(CHEST)],
			[Vector3(0, 1.43, 0), 0.178 * s, 0.13 * s, vest, _w(CHEST)],
			[Vector3(0, 1.47, 0), 0.12 * s, 0.1 * s, vest, _w(CHEST)],
		], 14, false, true)
		for k in 3:
			w.box(Vector3(-0.08 + k * 0.08, 1.12, -0.13 * s), Vector3(0.065, 0.085, 0.04), strap, _w(SPINE, 0.6, CHEST, 0.4))
		w.box(Vector3(0.0, 1.47, -0.07 * s), Vector3(0.2 * s, 0.03, 0.03), strap, _w(CHEST))
	if "radio" in extras:
		w.box(Vector3(-0.09, 1.39, -0.15 * s), Vector3(0.045, 0.09, 0.03), _c("#141414", K_LEATHER), _w(CHEST))
		w.box(Vector3(-0.1, 1.455, -0.15 * s), Vector3(0.008, 0.06, 0.008), _c("#141414", K_LEATHER), _w(CHEST))
	if "belt" in extras:
		w.loft([
			[Vector3(0, 0.955, 0), 0.165 * s, 0.118 * s, strap, _w(HIPS)],
			[Vector3(0, 1.0, 0), 0.159 * s, 0.114 * s, strap, _w(HIPS, 0.7, SPINE, 0.3)],
		], 14)
		w.box(Vector3(0.175 * s, 0.92, 0.0), Vector3(0.05, 0.15, 0.09), strap, _w(HIPS))
		w.box(Vector3(-0.17 * s, 0.94, -0.03), Vector3(0.045, 0.08, 0.07), strap, _w(HIPS))
	if "backpack" in extras:
		w.box(Vector3(0, 1.26, 0.16 * s), Vector3(0.26, 0.34, 0.11), _c("#33383E", K_FABRIC), _w(CHEST))
