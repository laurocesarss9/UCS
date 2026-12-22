class_name PropBuilder
extends RefCounted
## Biblioteca procedural de objetos do cenário, gerados em espaço local (−Z = frente) e
## mesclados por célula: postes, árvores, lixeiras, orelhões, pontos de ônibus, semáforos,
## placas de rua, bancas, quiosques, postos de salva-vidas, barracas, mesas, bancos, chafariz,
## portão, guarita, mastros, rede de vôlei, toldos e veículos estacionados.

const C_METAL_DARK := Color(0.16, 0.17, 0.18, 0.6)
const C_METAL := Color(0.55, 0.56, 0.57, 0.6)
const C_WARM := Color(1.0, 0.8, 0.52, 1.0)
const C_WHITE_LIGHT := Color(0.92, 0.95, 1.0, 1.0)

static var _arrays_cache: Dictionary = {}


## Pincel: MeshBuilder + transformação local → mundo.
class P:
	var m: MeshBuilder
	var xf: Transform3D
	## Materiais com cull_disabled (vegetação) dispensam a face de trás duplicada.
	var two_sided := true

	func _init(mb: MeshBuilder, t: Transform3D, double_faces: bool = true) -> void:
		m = mb
		xf = t
		two_sided = double_faces

	func box(center: Vector3, size: Vector3, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
		m.add_box_xf(xf.translated_local(center), size, col, uv2)

	func box_r(center: Vector3, size: Vector3, basis: Basis, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
		m.add_box_xf(xf * Transform3D(basis, center), size, col, uv2)

	func cyl(base: Vector3, r0: float, r1: float, h: float, seg: int, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
		m.add_cylinder(xf * base, r0, r1, h, seg, col, uv2, true)

	func tube(a: Vector3, b: Vector3, r0: float, r1: float, seg: int, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
		m.add_tube(xf * a, xf * b, r0, r1, seg, col, uv2)

	## Disco com a face para `n` (calota, tampa).
	func disc(center: Vector3, n: Vector3, r: float, seg: int, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
		var u := (Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT).cross(n).normalized()
		var v := n.cross(u)
		var wc := xf * center
		var wn := (xf.basis * n).normalized()
		for i in seg:
			var a0 := TAU * float(i) / seg
			var a1 := TAU * float(i + 1) / seg
			m.add_tri(wc, xf * (center + (u * cos(a0) + v * sin(a0)) * r), xf * (center + (u * cos(a1) + v * sin(a1)) * r), wn, col,
				Vector2(0.5, 0.5), Vector2(cos(a0), sin(a0)) * 0.5, Vector2(cos(a1), sin(a1)) * 0.5, uv2)

	func blob(center: Vector3, scale: Vector3, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
		m.add_mesh_arrays(PropBuilder.sphere_arrays(), xf * Transform3D(Basis.from_scale(scale), center), col, uv2)

	## Quadrilátero com as duas faces (tecido, folhas, bandeiras).
	func quad2(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
		var wa := xf * a
		var wb := xf * b
		var wc := xf * c
		var wd := xf * d
		var n := (wb - wa).cross(wd - wa).normalized()
		m.add_quad(wa, wb, wc, wd, n, col, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), uv2)
		if two_sided:
			m.add_quad(wa, wb, wc, wd, -n, col, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), uv2)


static func sphere_arrays() -> Array:
	if not _arrays_cache.has("sphere"):
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 8
		sm.rings = 5
		_arrays_cache["sphere"] = sm.get_mesh_arrays()
		# versão leve para objetos pequenos (pães, frutas)
		var lo := SphereMesh.new()
		lo.radius = 1.0
		lo.height = 2.0
		lo.radial_segments = 6
		lo.rings = 3
		_arrays_cache["sphere_lo"] = lo.get_mesh_arrays()
	return _arrays_cache["sphere"]


## Esfera de poucos polígonos (cache aquecido por sphere_arrays()).
static func small_sphere_arrays() -> Array:
	if not _arrays_cache.has("sphere_lo"):
		sphere_arrays()
	return _arrays_cache["sphere_lo"]


## Monta os itens indicados (índices em layout.lamps/trees/props/cars). Cada item tem o próprio
## gerador aleatório, derivado da posição: a célula sai igual em qualquer ordem de montagem.
static func build_items(layout: CityLayout, batcher: CellBatcher, idx: Dictionary) -> Dictionary:
	var stats := {"lamps": 0, "trees": 0, "props": 0, "cars": 0}
	for i: int in idx.get("lamps", []):
		_lamp(layout, batcher, layout.lamps[i])
		stats.lamps += 1
	for i: int in idx.get("trees", []):
		var tr: Dictionary = layout.trees[i]
		_tree(batcher, tr, Util.pos_rng(tr.pos, 404))
		stats.trees += 1
	for i: int in idx.get("props", []):
		var pr: Dictionary = layout.props[i]
		_prop(layout, batcher, pr, Util.pos_rng(pr.pos, 405))
		stats.props += 1
	for i: int in idx.get("cars", []):
		var car: Dictionary = layout.cars[i]
		if car.get("id", "") != "":
			continue  # veículos de missão viram nós próprios (World)
		var xf := Transform3D(Basis(Vector3.UP, float(car.yaw)), car.pos)
		var dims := car_mesh(batcher.mb("prop", car.pos), xf, car)
		batcher.box_shape(xf * Vector3(0, dims.y * 0.5, 0), dims, xf.basis)
		stats.cars += 1
	return stats


static func _xf(pos: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), pos)


# --- Iluminação pública ----------------------------------------------------------------------

static func _lamp(layout: CityLayout, batcher: CellBatcher, lamp: Dictionary) -> void:
	var pos: Vector3 = lamp.pos
	var xf := _xf(pos, float(lamp.yaw))
	var p := P.new(batcher.mb("prop", pos), xf)
	var glow := Vector2(7.0, 0.0)
	var pool_r := 7.5
	var pool_c := Color(1.0, 0.78, 0.5) * 0.55
	match lamp.type:
		"street":
			p.cyl(Vector3.ZERO, 0.11, 0.07, 7.2, 8, C_METAL)
			p.tube(Vector3(0, 7.1, 0), Vector3(0, 7.55, -0.6), 0.06, 0.055, 6, C_METAL)
			p.tube(Vector3(0, 7.55, -0.6), Vector3(0, 7.6, -1.6), 0.055, 0.05, 6, C_METAL)
			p.box(Vector3(0, 7.5, -1.75), Vector3(0.36, 0.14, 0.75), C_METAL_DARK)
			p.box(Vector3(0, 7.42, -1.75), Vector3(0.28, 0.03, 0.6), C_WARM, glow)
			batcher.cylinder_shape(pos, 0.12, 7.0)
		"colonial":
			p.box(Vector3(0, 0.25, 0), Vector3(0.34, 0.5, 0.34), Color(0.08, 0.08, 0.09, 0.6))
			p.cyl(Vector3(0, 0.5, 0), 0.08, 0.06, 3.1, 8, Color(0.08, 0.08, 0.09, 0.6))
			p.box(Vector3(0, 3.62, 0), Vector3(0.3, 0.06, 0.3), Color(0.08, 0.08, 0.09, 0.6))
			p.box(Vector3(0, 3.92, 0), Vector3(0.26, 0.56, 0.26), Color(1.0, 0.84, 0.55, 1.0), Vector2(5.0, 0.0))
			p.cyl(Vector3(0, 4.2, 0), 0.24, 0.02, 0.32, 4, Color(0.08, 0.08, 0.09, 0.6))
			batcher.cylinder_shape(pos, 0.14, 3.6)
			pool_r = 5.0
		"beach":
			p.cyl(Vector3.ZERO, 0.12, 0.08, 8.2, 8, Color(0.85, 0.86, 0.86, 0.6))
			p.tube(Vector3(0, 8.1, 0), Vector3(0, 8.2, -1.6), 0.06, 0.05, 6, Color(0.85, 0.86, 0.86, 0.6))
			p.box(Vector3(0, 8.1, -1.7), Vector3(0.4, 0.16, 0.8), C_METAL)
			p.box(Vector3(0, 8.02, -1.7), Vector3(0.3, 0.03, 0.62), C_WHITE_LIGHT, glow)
			batcher.cylinder_shape(pos, 0.13, 8.0)
			pool_r = 8.5
			pool_c = Color(0.85, 0.9, 1.0) * 0.45
		"avenue":
			p.cyl(Vector3.ZERO, 0.14, 0.09, 9.6, 8, C_METAL)
			for s: float in [-1.0, 1.0]:
				p.tube(Vector3(0, 9.4, 0), Vector3(0, 9.7, -2.3 * s), 0.06, 0.05, 6, C_METAL)
				p.box(Vector3(0, 9.6, -2.45 * s), Vector3(0.38, 0.15, 0.8), C_METAL_DARK)
				p.box(Vector3(0, 9.52, -2.45 * s), Vector3(0.3, 0.03, 0.64), C_WARM, glow)
			batcher.cylinder_shape(pos, 0.15, 9.4)
			pool_r = 9.0
		"yard":
			p.box(Vector3(0, 0.3, 0), Vector3(0.42, 0.6, 0.42), Color(0.62, 0.6, 0.55, 0.0))
			p.cyl(Vector3(0, 0.6, 0), 0.09, 0.06, 6.4, 8, C_METAL_DARK)
			p.box_r(Vector3(0, 7.0, -0.42), Vector3(0.62, 0.16, 0.42), Basis(Vector3.RIGHT, 0.45), C_METAL_DARK)
			p.box_r(Vector3(0, 6.91, -0.46), Vector3(0.54, 0.03, 0.34), Basis(Vector3.RIGHT, 0.45), C_WHITE_LIGHT, glow)
			batcher.cylinder_shape(pos, 0.24, 6.0)
			pool_r = 8.5
			pool_c = Color(0.9, 0.92, 0.95) * 0.5
		"favela_wall":
			p.tube(Vector3(0, 0, 0), Vector3(0, -0.05, -0.42), 0.02, 0.02, 4, C_METAL_DARK)
			p.box(Vector3(0, -0.12, -0.45), Vector3(0.12, 0.12, 0.12), Color(1.0, 0.86, 0.6, 1.0), Vector2(6.0, 0.0))
			pool_r = 3.6
			pool_c = Color(1.0, 0.75, 0.45) * 0.5
	for key: String in ["head", "head2"]:
		if not lamp.has(key):
			continue
		var head: Vector3 = lamp[key]
		var gy := layout.surface_height(head.x, head.z)
		if head.y - gy > 14.0:
			continue
		var segs := clampi(ceili(pool_r * 2.0 / 2.5), 3, 6)
		var hf := func(x: float, z: float) -> float: return layout.surface_height(x, z) + 0.05
		batcher.mb("light_pool", head).add_height_grid(head.x, head.z, pool_r, segs, hf, pool_c)


# --- Vegetação -----------------------------------------------------------------------------------

static func _tree(batcher: CellBatcher, tr: Dictionary, rng: RandomNumberGenerator) -> void:
	var pos: Vector3 = tr.pos
	var s := float(tr.get("scale", 1.0))
	var xf := Transform3D(Basis(Vector3.UP, float(tr.get("yaw", 0.0))).scaled(Vector3(s, s, s)), pos)
	var f := P.new(batcher.mb("foliage", pos), xf, false)
	var seed := Vector2(rng.randf(), 0)
	var bark := Color(0.32, 0.25, 0.19, 0.0)
	match tr.type:
		"amendoeira":
			f.tube(Vector3.ZERO, Vector3(0.15, 3.0, 0.1), 0.17, 0.11, 6, bark, seed)
			f.tube(Vector3(0.15, 2.6, 0.1), Vector3(1.4, 3.6, 0.3), 0.08, 0.05, 5, bark, seed)
			f.tube(Vector3(0.15, 2.9, 0.1), Vector3(-1.2, 3.9, -0.5), 0.08, 0.05, 5, bark, seed)
			var tiers := [[3.4, 3.3, 0.7], [4.3, 2.7, 0.6], [5.1, 1.9, 0.55]]
			for i in tiers.size():
				var t: Array = tiers[i]
				var leaf := Color(0.2, 0.4, 0.13).lerp(Color(0.34, 0.5, 0.16), rng.randf())
				if rng.randf() < 0.18:
					leaf = Color(0.62, 0.28, 0.12)
				leaf.a = 0.55 + i * 0.15
				f.blob(Vector3(rng.randf_range(-0.3, 0.3), t[0], rng.randf_range(-0.3, 0.3)), Vector3(t[1], t[2], t[1] * 0.92), leaf, seed)
			batcher.cylinder_shape(pos, 0.22 * s, 3.0 * s)
		"oiti":
			f.tube(Vector3.ZERO, Vector3(0, 2.4, 0), 0.2, 0.14, 6, bark, seed)
			for i in 4:
				var a := TAU * i / 4.0 + rng.randf()
				var leaf := Color(0.12, 0.3, 0.1).lerp(Color(0.2, 0.38, 0.12), rng.randf())
				leaf.a = 0.6
				f.blob(Vector3(cos(a) * 1.1, 3.6 + rng.randf_range(-0.3, 0.4), sin(a) * 1.1), Vector3(1.9, 1.5, 1.9), leaf, seed)
			var top := Color(0.16, 0.35, 0.11, 0.8)
			f.blob(Vector3(0, 4.5, 0), Vector3(1.8, 1.4, 1.8), top, seed)
			batcher.cylinder_shape(pos, 0.24 * s, 2.4 * s)
		"coqueiro":
			var lean := Vector3(rng.randf_range(-0.9, 0.9), 0, rng.randf_range(0.4, 1.4))
			var prev := Vector3.ZERO
			var trunk_h := 7.5 + rng.randf() * 2.5
			for k in range(1, 6):
				var t := k / 5.0
				var q := Vector3(lean.x * t * t, trunk_h * t, lean.z * t * t)
				var c := Color(0.45, 0.39, 0.3, t * 0.25)
				f.tube(prev, q, 0.17 - t * 0.04, 0.17 - (t + 0.2) * 0.04, 6, c, seed)
				prev = q
			_fronds(f, prev, 9, 3.4, Color(0.3, 0.45, 0.14), rng, seed, 0.95)
			for k in 4:
				var a := TAU * k / 4.0
				f.blob(prev + Vector3(cos(a) * 0.22, -0.25, sin(a) * 0.22), Vector3(0.16, 0.18, 0.16), Color(0.42, 0.33, 0.12, 0.3), seed)
			batcher.cylinder_shape(pos, 0.2 * s, trunk_h * s)
		"palmeira_imperial":
			var h := 13.0 + rng.randf() * 2.0
			f.tube(Vector3.ZERO, Vector3(0, h * 0.5, 0), 0.34, 0.27, 8, Color(0.66, 0.65, 0.62, 0.0), seed)
			f.tube(Vector3(0, h * 0.5, 0), Vector3(0, h, 0), 0.27, 0.24, 8, Color(0.62, 0.61, 0.58, 0.05), seed)
			f.tube(Vector3(0, h, 0), Vector3(0, h + 1.8, 0), 0.26, 0.2, 8, Color(0.28, 0.42, 0.16, 0.2), seed)
			_fronds(f, Vector3(0, h + 1.8, 0), 10, 3.6, Color(0.24, 0.4, 0.13), rng, seed, 0.9)
			batcher.cylinder_shape(pos, 0.34, h)
		_:
			f.tube(Vector3.ZERO, Vector3(0, 3.0, 0), 0.25, 0.15, 6, bark, seed)
			var leaf := Color(0.14, 0.3, 0.1, 0.6)
			f.blob(Vector3(0, 4.5, 0), Vector3(2.6, 2.2, 2.6), leaf, seed)


static func _fronds(f: P, top: Vector3, count: int, length: float, col: Color, rng: RandomNumberGenerator,
		seed: Vector2, droop: float) -> void:
	for i in count:
		var a := TAU * i / count + rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var segs := 4
		var prev := top
		var lift := rng.randf_range(0.2, 0.6)
		for k in range(1, segs + 1):
			var t := float(k) / segs
			var q := top + dir * length * t + Vector3(0, lift * length * t - droop * length * t * t, 0)
			var w0 := 0.45 * (1.0 - (t - 1.0 / segs) * 0.7)
			var w1 := 0.45 * (1.0 - t * 0.7)
			var c := col.lerp(Color(0.5, 0.55, 0.2), rng.randf() * 0.3)
			c.a = 0.4 + t * 0.6
			f.quad2(prev - side * w0, prev + side * w0, q + side * w1, q - side * w1, c, seed)
			prev = q


# --- Mobiliário e equipamentos -----------------------------------------------------------------------

static func _prop(layout: CityLayout, batcher: CellBatcher, pr: Dictionary, rng: RandomNumberGenerator) -> void:
	var pos: Vector3 = pr.pos
	var yaw := float(pr.get("yaw", 0.0))
	var xf := _xf(pos, yaw)
	var mb := batcher.mb("prop", pos)
	var p := P.new(mb, xf)
	match pr.type:
		"bin":
			p.cyl(Vector3.ZERO, 0.035, 0.035, 0.95, 5, C_METAL)
			p.cyl(Vector3(0, 0.42, -0.24), 0.21, 0.24, 0.55, 10, Color(0.95, 0.45, 0.08, 0.2))
			batcher.cylinder_shape(xf * Vector3(0, 0, -0.24), 0.25, 1.0)
		"orelhao":
			p.cyl(Vector3.ZERO, 0.05, 0.05, 2.0, 6, C_METAL)
			p.blob(Vector3(0, 1.75, -0.25), Vector3(0.48, 0.62, 0.42), Color(0.96, 0.5, 0.1, 0.2))
			p.box(Vector3(0, 1.45, -0.3), Vector3(0.22, 0.32, 0.12), Color(0.15, 0.15, 0.16, 0.2))
			batcher.cylinder_shape(pos, 0.3, 2.2)
		"bus_stop":
			for sx: float in [-1.7, 1.7]:
				p.box(Vector3(sx, 1.25, 0.55), Vector3(0.08, 2.5, 0.08), C_METAL)
			p.box_r(Vector3(0, 2.55, 0.2), Vector3(3.8, 0.08, 1.7), Basis(Vector3.RIGHT, -0.08), Color(0.22, 0.24, 0.26, 0.6))
			p.box(Vector3(0, 1.4, 0.6), Vector3(3.4, 2.0, 0.03), Color(0.7, 0.8, 0.85, 0.8))
			p.box(Vector3(0, 0.45, 0.35), Vector3(2.6, 0.06, 0.4), Color(0.6, 0.45, 0.3, 0.0))
			p.box(Vector3(1.9, 2.2, -0.2), Vector3(0.5, 0.5, 0.04), Color(0.1, 0.35, 0.7, 0.2))
			batcher.box_shape(xf * Vector3(0, 1.3, 0.6), Vector3(3.6, 2.6, 0.2), xf.basis)
		"traffic_light":
			p.cyl(Vector3.ZERO, 0.08, 0.07, 3.0, 8, C_METAL_DARK)
			p.box(Vector3(0, 3.4, 0), Vector3(0.32, 0.95, 0.3), Color(0.08, 0.08, 0.08, 0.2))
			var phase := float(pr.get("phase", 0.0))
			var red_on := phase < 0.25
			p.box(Vector3(0, 3.7, -0.16), Vector3(0.18, 0.18, 0.02), Color(1.0, 0.12, 0.08, 1.0), Vector2(4.0, 3.0) if red_on else Vector2(0.15, 0.05))
			p.box(Vector3(0, 3.42, -0.16), Vector3(0.18, 0.18, 0.02), Color(1.0, 0.7, 0.05, 1.0), Vector2(0.15, 0.05))
			p.box(Vector3(0, 3.14, -0.16), Vector3(0.18, 0.18, 0.02), Color(0.1, 1.0, 0.45, 1.0), Vector2(4.0, 3.0) if not red_on else Vector2(0.15, 0.05))
			batcher.cylinder_shape(pos, 0.1, 3.0)
		"street_sign":
			p.cyl(Vector3.ZERO, 0.04, 0.04, 2.9, 6, C_METAL)
			var blue := Color(0.08, 0.27, 0.6, 0.2)
			if pr.get("name_x", "") != "":
				p.box(Vector3(0, 2.72, 0), Vector3(1.05, 0.26, 0.03), blue)
				for s: float in [-1.0, 1.0]:
					batcher.add_sign({"text": pr.name_x, "pos": xf * Vector3(0, 2.72, 0.025 * s), "yaw": yaw + (0.0 if s < 0.0 else PI),
						"width": 1.0, "height": 0.24, "color": Color(1, 1, 1), "bg": Color(0, 0, 0, 0), "kind": "street"})
			if pr.get("name_z", "") != "":
				p.box(Vector3(0, 2.42, 0), Vector3(0.03, 0.26, 1.05), blue)
				for s: float in [-1.0, 1.0]:
					batcher.add_sign({"text": pr.name_z, "pos": xf * Vector3(0.025 * s, 2.42, 0), "yaw": yaw - PI * 0.5 * s,
						"width": 1.0, "height": 0.24, "color": Color(1, 1, 1), "bg": Color(0, 0, 0, 0), "kind": "street"})
		"banca":
			var green := Color(0.12, 0.38, 0.24, 0.6)
			p.box(Vector3(0, 1.1, 0), Vector3(2.6, 2.2, 1.6), green)
			p.box_r(Vector3(0, 2.25, 0.95), Vector3(2.8, 0.05, 0.7), Basis(Vector3.RIGHT, 0.25), green.darkened(0.2))
			for k in 10:
				var c := Color.from_hsv(rng.randf(), 0.6, 0.85, 0.0)
				p.box(Vector3(-1.1 + k * 0.24, 1.2 + (k % 2) * 0.35, 0.81), Vector3(0.2, 0.28, 0.02), c)
			batcher.box_shape(xf * Vector3(0, 1.1, 0), Vector3(2.6, 2.2, 1.6), xf.basis)
		"kiosk":
			p.box(Vector3(0, 1.4, 0), Vector3(6.0, 2.8, 3.8), Color(0.93, 0.93, 0.9, 0.2))
			p.box(Vector3(0, 1.6, -1.91), Vector3(5.2, 1.4, 0.03), Color(0.6, 0.75, 0.8, 0.8))
			p.box(Vector3(0, 3.0, 0), Vector3(7.2, 0.3, 5.0), Color(0.15, 0.48, 0.55, 0.2))
			p.box(Vector3(0, 1.05, -2.25), Vector3(5.4, 0.08, 0.6), Color(0.85, 0.85, 0.82, 0.2))
			batcher.box_shape(xf * Vector3(0, 1.5, 0), Vector3(6.0, 3.0, 3.8), xf.basis)
			if pr.get("name", "") != "":
				batcher.add_sign({"text": pr.name, "pos": xf * Vector3(0, 3.0, -2.52), "yaw": yaw, "width": 5.0, "height": 0.28,
					"color": Color(1, 1, 1), "bg": Color(0, 0, 0, 0), "kind": "shop"})
		"coffee_cart":
			_coffee_cart(p)
			batcher.box_shape(xf * Vector3(0, 0.5, 0), Vector3(1.2, 1.0, 0.62), xf.basis)
			if pr.get("name", "") != "":
				batcher.add_sign({"text": pr.name, "pos": xf * Vector3(0, 0.62, -0.315), "yaw": yaw, "width": 0.92, "height": 0.2,
					"color": Color(0.99, 0.95, 0.84), "bg": Color(0, 0, 0, 0), "kind": "shop"})
		"lifeguard":
			for k in 4:
				var lx := -1.2 if k % 2 == 0 else 1.2
				var lz := -1.0 if k < 2 else 1.0
				p.box(Vector3(lx, 1.5, lz), Vector3(0.14, 3.0, 0.14), Color(0.9, 0.9, 0.88, 0.2))
			p.box(Vector3(0, 4.0, 0), Vector3(3.2, 2.0, 2.6), Color(0.96, 0.96, 0.94, 0.2))
			p.box(Vector3(0, 4.3, -1.31), Vector3(2.8, 0.7, 0.03), Color(0.5, 0.65, 0.75, 0.8))
			p.box(Vector3(0, 3.15, 0), Vector3(3.3, 0.3, 2.7), Color(0.85, 0.12, 0.1, 0.2))
			p.box(Vector3(0, 5.1, 0), Vector3(3.5, 0.2, 2.9), Color(0.85, 0.12, 0.1, 0.2))
			p.box_r(Vector3(1.9, 1.5, 0.2), Vector3(0.8, 0.06, 3.4), Basis(Vector3.RIGHT, 0.95), Color(0.75, 0.75, 0.72, 0.6))
			batcher.box_shape(xf * Vector3(0, 2.5, 0), Vector3(2.6, 5.0, 2.2), xf.basis)
			for s: float in [-1.0, 1.0]:
				batcher.add_sign({"text": pr.get("label", "POSTO"), "pos": xf * Vector3(0, 3.15, 1.37 * s), "yaw": yaw + (PI if s > 0.0 else 0.0),
					"width": 2.6, "height": 0.28, "color": Color(1, 1, 1), "bg": Color(0, 0, 0, 0), "kind": "shop"})
		"umbrella":
			var col: Color = pr.get("color", Color(0.9, 0.3, 0.2))
			col.a = 0.0
			p.cyl(Vector3.ZERO, 0.025, 0.025, 2.2, 5, Color(0.9, 0.9, 0.9, 0.2))
			var r := 1.15
			for k in 8:
				var a0 := TAU * k / 8.0
				var a1 := TAU * (k + 1) / 8.0
				var c := col if k % 2 == 0 else Color(0.97, 0.96, 0.92, 0.0)
				var tip := Vector3(0, 2.35, 0)
				var e0 := Vector3(cos(a0) * r, 1.95, sin(a0) * r)
				var e1 := Vector3(cos(a1) * r, 1.95, sin(a1) * r)
				p.quad2(tip, e0, e1, tip, c)
			if rng.randf() < 0.6:
				p.box_r(Vector3(0.9, 0.22, 0.6), Vector3(0.55, 0.06, 1.5), Basis(Vector3.RIGHT, 0.12), Color.from_hsv(rng.randf(), 0.5, 0.9, 0.2))
			if rng.randf() < 0.5:
				p.box(Vector3(-0.8, 0.012, 0.7), Vector3(0.9, 0.02, 1.7), Color.from_hsv(rng.randf(), 0.7, 0.85, 0.0))
		"bar_table":
			var red := Color(0.82, 0.12, 0.1, 0.2) if rng.randf() < 0.7 else Color(0.95, 0.75, 0.08, 0.2)
			p.box(Vector3(0, 0.72, 0), Vector3(0.75, 0.04, 0.75), red)
			p.cyl(Vector3(0, 0, 0), 0.05, 0.05, 0.72, 6, red)
			for k in 4:
				var a := TAU * k / 4.0 + 0.4
				var cp := Vector3(cos(a) * 0.75, 0, sin(a) * 0.75)
				p.box(cp + Vector3(0, 0.42, 0), Vector3(0.42, 0.04, 0.42), red)
				p.box(cp + Vector3(0, 0.21, 0), Vector3(0.36, 0.42, 0.36), Color(red.r * 0.9, red.g * 0.9, red.b * 0.9, 0.2))
			batcher.cylinder_shape(pos, 0.45, 0.75)
		"bench":
			for sx: float in [-0.75, 0.75]:
				p.box(Vector3(sx, 0.22, 0), Vector3(0.08, 0.44, 0.5), C_METAL_DARK)
			for k in 3:
				p.box(Vector3(0, 0.46, -0.16 + k * 0.16), Vector3(1.8, 0.04, 0.12), Color(0.45, 0.3, 0.18, 0.0))
			for k in 2:
				p.box(Vector3(0, 0.62 + k * 0.16, 0.27), Vector3(1.8, 0.1, 0.03), Color(0.45, 0.3, 0.18, 0.0))
			batcher.box_shape(xf * Vector3(0, 0.3, 0), Vector3(1.8, 0.6, 0.6), xf.basis)
		"fountain":
			var stone := Color(0.78, 0.75, 0.68, 0.0)
			for k in 16:
				var a0 := TAU * k / 16.0
				var a1 := TAU * (k + 1) / 16.0
				var mid := (a0 + a1) * 0.5
				p.box_r(Vector3(cos(mid) * 4.2, 0.35, sin(mid) * 4.2), Vector3(0.45, 0.7, 4.2 * (a1 - a0) + 0.08), Basis(Vector3.UP, -mid), stone)
			p.cyl(Vector3(0, 0.0, 0), 4.0, 4.0, 0.45, 16, Color(0.25, 0.45, 0.5, 0.8))
			p.cyl(Vector3(0, 0, 0), 0.5, 0.35, 2.2, 10, stone)
			p.cyl(Vector3(0, 2.2, 0), 0.4, 1.4, 0.35, 12, stone)
			p.cyl(Vector3(0, 2.55, 0), 1.2, 1.2, 0.05, 12, Color(0.3, 0.5, 0.55, 0.8))
			batcher.cylinder_shape(pos, 4.4, 0.75)
			batcher.cylinder_shape(pos, 0.5, 2.6)
		"gate":
			var w := float(pr.get("width", 8.0))
			for sx: float in [-w * 0.5 - 0.3, w * 0.5 + 0.3]:
				p.box(Vector3(sx, 1.6, 0), Vector3(0.5, 3.2, 0.5), Color(0.86, 0.84, 0.78, 0.0))
			p.box(Vector3(-w * 0.5 - 2.2, 1.3, -0.35), Vector3(w * 0.5, 2.4, 0.06), Color(0.2, 0.22, 0.24, 0.6))
			p.box(Vector3(0, 3.6, 0), Vector3(w + 1.2, 0.5, 0.4), Color(0.14, 0.16, 0.2, 0.2))
		"guard_booth":
			p.box(Vector3(0, 1.3, 0), Vector3(2.2, 2.6, 2.2), Color(0.88, 0.86, 0.8, 0.0))
			p.box(Vector3(0, 1.6, 1.11), Vector3(1.8, 0.8, 0.03), Color(0.4, 0.5, 0.55, 0.8))
			p.box(Vector3(0, 2.7, 0), Vector3(2.6, 0.2, 2.6), Color(0.3, 0.32, 0.34, 0.2))
			batcher.box_shape(xf * Vector3(0, 1.3, 0), Vector3(2.2, 2.6, 2.2), xf.basis)
		"flagpole":
			p.cyl(Vector3.ZERO, 0.06, 0.04, 9.0, 6, Color(0.85, 0.85, 0.85, 0.6))
			var fcol: Color = pr.get("color", Color(0.1, 0.4, 0.2))
			var c0 := Color(fcol.r, fcol.g, fcol.b, 0.05)
			var c1 := Color(fcol.r, fcol.g, fcol.b, 1.0)
			var fm := batcher.mb("foliage", pos)
			fm.add_quad_colors(xf * Vector3(0, 8.8, 0), xf * Vector3(1.8, 8.8, 0), xf * Vector3(1.8, 7.6, 0), xf * Vector3(0, 7.6, 0),
				xf.basis * Vector3.BACK, c0, c1, c1, c0, Vector2(rng.randf(), 0))
			batcher.cylinder_shape(pos, 0.08, 9.0)
		"volley_net":
			for sx: float in [-4.5, 4.5]:
				p.cyl(Vector3(sx, 0, 0), 0.05, 0.05, 2.5, 6, Color(0.9, 0.9, 0.9, 0.6))
			p.quad2(Vector3(-4.5, 2.43, 0), Vector3(4.5, 2.43, 0), Vector3(4.5, 1.5, 0), Vector3(-4.5, 1.5, 0), Color(0.1, 0.1, 0.1, 0.0))
		"awning":
			var w := float(pr.get("width", 4.0))
			var col: Color = pr.get("color", Color(0.8, 0.2, 0.2))
			col.a = 0.2
			p.box_r(Vector3(0, 0, 0), Vector3(w, 0.04, 1.3), Basis(Vector3.RIGHT, 0.3), col)
		"church":
			pass  # LandmarkBuilder
		"viatura":
			pass


## Carrinho de café: caixa pintada, tampo, garrafas térmicas, copos, bolo e guarda-sol.
static func _coffee_cart(p: P) -> void:
	var paint := Color(0.42, 0.2, 0.13, Materials.K_PAINT)
	var steel := Color(0.72, 0.73, 0.74, Materials.K_METAL)
	p.box(Vector3(0, 0.56, 0), Vector3(1.16, 0.56, 0.58), paint)
	p.box(Vector3(0, 0.86, 0), Vector3(1.24, 0.04, 0.66), steel)
	for sx: float in [-0.44, 0.44]:
		p.tube(Vector3(sx - 0.03, 0.2, 0.31), Vector3(sx + 0.03, 0.2, 0.31), 0.2, 0.2, 14, Color(0.08, 0.08, 0.09, Materials.K_MATTE))
		p.disc(Vector3(sx + (0.032 if sx > 0.0 else -0.032), 0.2, 0.31), Vector3(signf(sx), 0, 0), 0.12, 10, steel)
	p.box(Vector3(0, 0.14, -0.22), Vector3(0.9, 0.28, 0.06), Color(0.2, 0.2, 0.21, Materials.K_METAL))
	p.tube(Vector3(-0.5, 0.86, 0.36), Vector3(0.5, 0.86, 0.36), 0.02, 0.02, 6, steel)
	for k in 3:
		var c := Color([0.75, 0.14, 0.2][k], [0.16, 0.32, 0.5][k], [0.13, 0.55, 0.36][k], Materials.K_PLASTIC)
		p.cyl(Vector3(-0.42 + k * 0.2, 0.88, 0.1), 0.07, 0.066, 0.26, 10, c)
		p.cyl(Vector3(-0.42 + k * 0.2, 1.14, 0.1), 0.05, 0.04, 0.05, 8, Color(0.12, 0.12, 0.13, Materials.K_PLASTIC))
	for k in 3:
		p.cyl(Vector3(0.24 + k * 0.1, 0.88, -0.17), 0.032, 0.036, 0.16 + 0.03 * (k % 2), 8, Color(0.95, 0.95, 0.93, Materials.K_PLASTIC))
	p.box(Vector3(0.36, 0.94, 0.12), Vector3(0.36, 0.12, 0.24), Color(0.8, 0.88, 0.9, Materials.K_GLASS))
	p.box(Vector3(0.36, 0.905, 0.12), Vector3(0.3, 0.05, 0.18), Color(0.72, 0.46, 0.2, Materials.K_MATTE))
	p.cyl(Vector3(-0.54, 0.86, 0.26), 0.022, 0.022, 1.36, 6, steel)
	for k in 8:
		var a0 := TAU * k / 8.0
		var a1 := TAU * (k + 1) / 8.0
		var c := Color(0.88, 0.36, 0.16, Materials.K_MATTE) if k % 2 == 0 else Color(0.97, 0.94, 0.86, Materials.K_MATTE)
		var tip := Vector3(-0.54, 2.32, 0.26)
		p.quad2(tip, tip + Vector3(cos(a0) * 0.95, -0.3, sin(a0) * 0.95), tip + Vector3(cos(a1) * 0.95, -0.3, sin(a1) * 0.95), tip, c)


# --- Veículos -----------------------------------------------------------------------------------

## Roda encostada na lateral do carro (`at` = centro, no plano da lataria): caixa de roda escura,
## pneu saltado, aro e calota.
static func _wheel(p: P, at: Vector3, out: Vector3) -> void:
	var rubber := Color(0.055, 0.055, 0.06, Materials.K_MATTE)
	p.disc(at + out * 0.004, out, 0.4, 14, Color(0.03, 0.03, 0.035, Materials.K_MATTE))
	p.tube(at - out * 0.18, at + out * 0.045, 0.33, 0.33, 14, rubber)
	p.disc(at + out * 0.045, out, 0.33, 14, rubber)
	p.disc(at + out * 0.05, out, 0.205, 10, Color(0.52, 0.53, 0.55, Materials.K_METAL))
	p.disc(at + out * 0.054, out, 0.07, 6, Color(0.16, 0.16, 0.17, Materials.K_PLASTIC))


## Malha do veículo (−Z = frente). Retorna as dimensões da caixa de colisão.
static func car_mesh(mb: MeshBuilder, xf: Transform3D, car: Dictionary, lights_on: bool = false) -> Vector3:
	var p := P.new(mb, xf)
	var kind: String = car.get("kind", "sedan")
	var col: Color = car.get("color", Color(0.8, 0.8, 0.8))
	col.a = Materials.K_PAINT
	var L := 4.5
	var W := 1.8
	var body_h := 0.62
	var cab_len := 2.3
	var cab_off := 0.25
	var cab_h := 0.5
	match kind:
		"hatch":
			L = 3.9
			cab_len = 2.1
			cab_off = 0.45
		"van":
			L = 4.9
			W = 1.9
			body_h = 0.9
			cab_len = 3.9
			cab_off = 0.35
			cab_h = 0.8
		"ambulancia":
			L = 5.4
			W = 2.0
			body_h = 1.05
			cab_len = 4.5
			cab_off = 0.3
			cab_h = 0.95
		"viatura":
			L = 4.6
			W = 1.86
			body_h = 0.7
			cab_len = 2.6
			cab_off = 0.3
			cab_h = 0.55
	var y0 := 0.3
	p.box(Vector3(0, y0 + body_h * 0.5, 0), Vector3(W, body_h, L), col)
	p.box(Vector3(0, y0 + body_h + cab_h * 0.5, cab_off), Vector3(W - 0.14, cab_h, cab_len), Color(0.1, 0.12, 0.14, Materials.K_GLASS))
	p.box(Vector3(0, y0 + body_h + cab_h + 0.03, cab_off), Vector3(W - 0.2, 0.06, cab_len - 0.2), col)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_wheel(p, Vector3(sx * W * 0.5, 0.33, sz * (L * 0.5 - 0.85)), Vector3(sx, 0, 0))
	var head := Vector2(3.0, 0.0) if lights_on else Vector2(0.0, 0.0)
	for sx: float in [-1.0, 1.0]:
		p.box(Vector3(sx * (W * 0.5 - 0.3), y0 + body_h - 0.15, -L * 0.5 - 0.01), Vector3(0.32, 0.12, 0.04), Color(0.95, 0.95, 0.9, 1.0), head)
		p.box(Vector3(sx * (W * 0.5 - 0.25), y0 + body_h - 0.12, L * 0.5 + 0.01), Vector3(0.3, 0.12, 0.04), Color(0.8, 0.05, 0.05, 1.0), head * 0.6)
	p.box(Vector3(0, y0 + 0.12, -L * 0.5 - 0.02), Vector3(W - 0.1, 0.18, 0.06), Color(0.12, 0.12, 0.12, Materials.K_PLASTIC))
	p.box(Vector3(0, y0 + 0.12, L * 0.5 + 0.02), Vector3(W - 0.1, 0.18, 0.06), Color(0.12, 0.12, 0.12, Materials.K_PLASTIC))
	if kind == "taxi":
		for sx: float in [-1.0, 1.0]:
			p.box(Vector3(sx * (W * 0.5 + 0.005), y0 + body_h * 0.55, 0), Vector3(0.01, 0.12, L * 0.92), Color(0.1, 0.3, 0.72, Materials.K_PAINT))
		p.box(Vector3(0, y0 + body_h + cab_h + 0.16, cab_off), Vector3(0.6, 0.18, 0.22), Color(0.95, 0.95, 0.92, Materials.K_PLASTIC))
	elif kind == "ambulancia":
		var white := Color(0.94, 0.94, 0.93, Materials.K_PAINT)
		var red := Color(0.8, 0.1, 0.08, Materials.K_PAINT)
		# baú fechado atrás da cabine, com faixa e cruz
		p.box(Vector3(0, y0 + body_h + cab_h * 0.5, cab_off + 0.75), Vector3(W - 0.1, cab_h + 0.02, cab_len - 1.5), white)
		for sx: float in [-1.0, 1.0]:
			p.box(Vector3(sx * (W * 0.5 + 0.006), y0 + body_h * 0.62, 0), Vector3(0.012, 0.2, L * 0.94), red)
			p.box(Vector3(sx * (W * 0.5 - 0.04), y0 + body_h + cab_h * 0.5, 1.1), Vector3(0.02, 0.5, 0.16), red)
			p.box(Vector3(sx * (W * 0.5 - 0.04), y0 + body_h + cab_h * 0.5, 1.1), Vector3(0.02, 0.16, 0.5), red)
		var bar := y0 + body_h + cab_h + 0.12
		var la := Vector2(4.0, 2.0) if lights_on else Vector2(0.4, 0.2)
		p.box(Vector3(-0.4, bar, -1.2), Vector3(0.6, 0.14, 0.28), Color(0.95, 0.08, 0.08, 1.0), la)
		p.box(Vector3(0.4, bar, -1.2), Vector3(0.6, 0.14, 0.28), Color(0.95, 0.08, 0.08, 1.0), la)
	elif kind == "viatura":
		for sx: float in [-1.0, 1.0]:
			p.box(Vector3(sx * (W * 0.5 + 0.005), y0 + body_h * 0.62, 0), Vector3(0.01, 0.16, L * 0.94), Color(0.06, 0.2, 0.5, Materials.K_PAINT))
			p.box(Vector3(sx * (W * 0.5 + 0.006), y0 + body_h * 0.4, 0), Vector3(0.01, 0.06, L * 0.94), Color(0.95, 0.55, 0.05, Materials.K_PAINT))
		p.box(Vector3(0, y0 + 0.1, 0), Vector3(W + 0.01, 0.2, L * 0.98), Color(0.08, 0.08, 0.09, Materials.K_PLASTIC))
		var bar_y := y0 + body_h + cab_h + 0.12
		p.box(Vector3(0, bar_y - 0.04, cab_off - 0.3), Vector3(1.2, 0.06, 0.3), Color(0.12, 0.12, 0.12, Materials.K_PLASTIC))
		var lb := Vector2(4.0, 2.0) if lights_on else Vector2(0.4, 0.2)
		p.box(Vector3(-0.32, bar_y + 0.05, cab_off - 0.3), Vector3(0.5, 0.12, 0.26), Color(0.95, 0.08, 0.08, 1.0), lb)
		p.box(Vector3(0.32, bar_y + 0.05, cab_off - 0.3), Vector3(0.5, 0.12, 0.26), Color(0.1, 0.3, 1.0, 1.0), lb)
	return Vector3(W, y0 + body_h + cab_h, L)
