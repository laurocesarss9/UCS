class_name FavelaLayout
extends RefCounted
## Comunidade (Morro do Sabiá): escadarias e becos com perfil de altura, casas orientadas pela
## encosta, lajes, caixas d'água, postes e fiação. Respeita os lotes especiais e a cidade formal.
## Dados apenas; quem cria a geometria é FavelaBuilder.

const BUCKET := 16.0
const FLOOR_H := 2.75
const PALETTE := ["#E66A4A", "#F2B84B", "#4F7FB8", "#3FA7A0", "#E8E1D3", "#C94F7C", "#7DBB5C",
	"#F07F3C", "#9C7AC4", "#5BB0D8", "#E3D26F", "#D8D8D0", "#F4E4C1", "#B5D99C"]

var layout: CityLayout
var terrain: TerrainField
var hill: TerrainField.Hill
var cfg: Dictionary
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()

var paths: Array[Dictionary] = []
var houses: Array[Dictionary] = []
var poles: Array[Vector3] = []
var wires: Array[Dictionary] = []
var steps_total := 0

var min_h := 0.35
var max_h := 64.0
var max_h_noise := 8.0
var sector_dir := Vector2(-0.55, 0.83)
var sector_min_dot := -0.25
var bbox := Rect2()
var cell := 6.4

var _segs: Array[PackedFloat32Array] = []  # ax, az, bx, bz, ha, hb, half, path
var _seg_buckets: Dictionary = {}
var _house_buckets: Dictionary = {}
var _blocked: Array[Rect2] = []


func build(owner: CityLayout, c: Dictionary) -> void:
	layout = owner
	terrain = owner.terrain
	cfg = c
	rng.seed = owner.seed_value + 101
	noise.seed = owner.seed_value + 33
	noise.frequency = 1.0 / 60.0
	if c.is_empty():
		return
	for h in terrain.hills:
		if h.id == c.get("hill", ""):
			hill = h
	if hill == null:
		push_warning("FavelaLayout: morro '%s' não encontrado" % c.get("hill", ""))
		return
	min_h = float(c.get("min_h", 0.35))
	max_h = float(c.get("max_h", 64.0))
	max_h_noise = float(c.get("max_h_noise", 8.0))
	sector_dir = Util.vec2(c.get("sector_dir", [-0.55, 0.83])).normalized()
	sector_min_dot = float(c.get("sector_min_dot", -0.25))
	bbox = layout.rect_from(c.get("bbox", [-100, -100, 100, 100]))
	cell = float(c.get("cell", 6.4))
	for id: String in layout.special_lots:
		var sl: Dictionary = layout.special_lots[id]
		if sl.get("kind", "") == "favela":
			_blocked.append(layout.rect_from(sl.rect).grow(1.2))

	for pd: Dictionary in c.get("paths", []):
		_add_path(pd.get("name", ""), _to_v2(pd.get("points", [])), float(pd.get("width", 2.4)),
			bool(pd.get("stairs", true)), bool(pd.get("main", false)), false)
	_build_branches(c.get("branches", {}))
	_register_path_geometry()
	_build_houses()
	_build_poles_and_wires()
	_build_lamps_and_spots()


# --- Zona --------------------------------------------------------------------------------

func raw_height(x: float, z: float) -> float:
	return terrain.single_hill(hill, x, z)


func in_zone(x: float, z: float) -> bool:
	if hill == null or not bbox.has_point(Vector2(x, z)):
		return false
	if terrain.dominant_hill(x, z) != hill:
		return false
	var raw := raw_height(x, z)
	if raw < min_h or raw > max_h + max_h_noise * noise.get_noise_2d(x, z):
		return false
	var d := Vector2(x - hill.cx, z - hill.cz)
	if d.length() > 0.001 and d.normalized().dot(sector_dir) < sector_min_dot:
		return false
	if terrain.flat_factor(x, z) > 0.05:
		return false
	return terrain.rock_amount(x, z) < 0.3


## Área do distrito (inclui a mata acima da comunidade).
func in_district(x: float, z: float) -> bool:
	if hill == null:
		return false
	if terrain.dominant_hill(x, z) != hill or raw_height(x, z) < 0.6:
		return false
	return terrain.flat_factor(x, z) < 0.5


func label_position() -> Vector2:
	if houses.is_empty():
		return Vector2(hill.cx, hill.cz) if hill else Vector2.ZERO
	var acc := Vector2.ZERO
	for h in houses:
		acc += h.center
	return acc / houses.size()


# --- Caminhos ------------------------------------------------------------------------------

func _to_v2(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Variant in a:
		out.append(Util.vec2(p))
	return out


func _add_path(path_name: String, pts2: PackedVector2Array, width: float, stairs: bool, main: bool,
		branch: bool) -> void:
	if pts2.size() < 2:
		return
	var dense := PackedVector2Array()
	for i in pts2.size() - 1:
		var a := pts2[i]
		var b := pts2[i + 1]
		var n := maxi(1, ceili(a.distance_to(b) / 1.0))
		for k in n:
			dense.append(a.lerp(b, float(k) / n))
	dense.append(pts2[pts2.size() - 1])
	var hs := PackedFloat32Array()
	for p in dense:
		hs.append(terrain.height_no_carve(p.x, p.y))
	hs = _smooth(hs, 3)
	var pts := PackedVector3Array()
	for i in dense.size():
		pts.append(Vector3(dense[i].x, hs[i], dense[i].y))
	paths.append({"name": path_name, "width": width, "stairs": stairs, "main": main, "branch": branch,
		"points": pts})


func _smooth(v: PackedFloat32Array, radius: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(v.size())
	for i in v.size():
		var acc := 0.0
		var cnt := 0
		for k in range(-radius, radius + 1):
			var j := clampi(i + k, 0, v.size() - 1)
			acc += v[j]
			cnt += 1
		out[i] = acc / cnt
	# extremidades preservadas (encaixe com ruas e outros caminhos)
	if v.size() > 0:
		out[0] = v[0]
		out[v.size() - 1] = lerpf(out[v.size() - 1], v[v.size() - 1], 0.5)
	return out


func _gradient(x: float, z: float) -> Vector2:
	var e := 1.5
	return Vector2(raw_height(x + e, z) - raw_height(x - e, z), raw_height(x, z + e) - raw_height(x, z - e)) / (2.0 * e)


func _build_branches(bc: Dictionary) -> void:
	var count := int(bc.get("count", 0))
	var min_steps := int(bc.get("min_steps", 3))
	var max_steps := int(bc.get("max_steps", 8))
	var step := float(bc.get("step", 6.0))
	var width := float(bc.get("width", 2.0))
	var sources := paths.size()
	if sources == 0:
		return
	# índice provisório de segmentos para detectar encontros
	_register_path_segments_only()
	var made := 0
	var attempts := 0
	while made < count and attempts < count * 10:
		attempts += 1
		var src: Dictionary = paths[rng.randi() % sources]
		var pts: PackedVector3Array = src.points
		if pts.size() < 12:
			continue
		var i := rng.randi_range(5, pts.size() - 6)
		var p := Vector2(pts[i].x, pts[i].z)
		var tangent := Vector2(pts[i + 2].x - pts[i - 2].x, pts[i + 2].z - pts[i - 2].z).normalized()
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var dir := Vector2(-tangent.y, tangent.x) * side
		var poly := PackedVector2Array([p])
		var cur := p + dir * (float(src.width) * 0.5 + 0.3)
		var climb := 1.0 if rng.randf() < 0.5 else -1.0
		var steps := rng.randi_range(min_steps, max_steps)
		var joined := false
		for s in steps:
			var g := _gradient(cur.x, cur.y)
			var contour := dir
			if g.length() > 0.02:
				contour = Vector2(-g.y, g.x).normalized()
				if contour.dot(dir) < 0.0:
					contour = -contour
			var up := g.normalized() * climb if g.length() > 0.02 else Vector2.ZERO
			var jitter := Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 0.25
			dir = (dir * 0.5 + contour * 0.4 + up * 0.25 + jitter).normalized()
			var nxt := cur + dir * step
			if not in_zone(nxt.x, nxt.y) or _blocked_at(nxt, 1.5):
				break
			if s > 0 and path_distance(nxt.x, nxt.y) < 1.0:
				poly.append(nxt)
				joined = true
				break
			poly.append(nxt)
			cur = nxt
		if poly.size() >= 3 or (joined and poly.size() >= 2):
			_add_path("", poly, width, true, false, true)
			made += 1
			_register_path_segments_only()


func _register_path_segments_only() -> void:
	_segs.clear()
	_seg_buckets.clear()
	for pi in paths.size():
		var p := paths[pi]
		var pts: PackedVector3Array = p.points
		var half := float(p.width) * 0.5
		for i in pts.size() - 1:
			var s := PackedFloat32Array([pts[i].x, pts[i].z, pts[i + 1].x, pts[i + 1].z, pts[i].y, pts[i + 1].y, half, pi])
			_segs.append(s)
			var r := Rect2(Vector2(minf(s[0], s[2]), minf(s[1], s[3])), Vector2(absf(s[2] - s[0]), absf(s[3] - s[1]))).grow(half + 6.0)
			_register(_seg_buckets, r, _segs.size() - 1)


func _register_path_geometry() -> void:
	_register_path_segments_only()
	for p in paths:
		var pts: PackedVector3Array = p.points
		var half := float(p.width) * 0.5
		var i := 0
		while i < pts.size() - 1:
			var j := mini(i + 2, pts.size() - 1)
			terrain.add_carve(pts[i], pts[j], half + 0.9, 2.2)
			i = j
		if p.stairs:
			for k in pts.size() - 1:
				steps_total += ceili(absf(pts[k + 1].y - pts[k].y) / 0.2)


## Distância horizontal até a borda do caminho mais próximo (negativa = dentro).
func path_distance(x: float, z: float) -> float:
	var best := INF
	var list: Variant = _seg_buckets.get(_bucket_key(x, z))
	if list == null:
		return best
	for i: int in list:
		var s := _segs[i]
		var d := _seg_dist(s, x, z)
		best = minf(best, d - s[6])
	return best


## Altura do piso do caminho em (x, z) ou −INF se fora de qualquer caminho.
func path_height_at(x: float, z: float) -> float:
	var list: Variant = _seg_buckets.get(_bucket_key(x, z))
	if list == null:
		return -INF
	var best := INF
	var h := -INF
	for i: int in list:
		var s := _segs[i]
		var abx := s[2] - s[0]
		var abz := s[3] - s[1]
		var len2 := abx * abx + abz * abz
		var t := 0.0
		if len2 > 0.0001:
			t = clampf(((x - s[0]) * abx + (z - s[1]) * abz) / len2, 0.0, 1.0)
		var px := s[0] + abx * t - x
		var pz := s[1] + abz * t - z
		var d := sqrt(px * px + pz * pz)
		if d <= s[6] and d < best:
			best = d
			h = lerpf(s[4], s[5], t)
	return h


func _seg_dist(s: PackedFloat32Array, x: float, z: float) -> float:
	var abx := s[2] - s[0]
	var abz := s[3] - s[1]
	var len2 := abx * abx + abz * abz
	var t := 0.0
	if len2 > 0.0001:
		t = clampf(((x - s[0]) * abx + (z - s[1]) * abz) / len2, 0.0, 1.0)
	var px := s[0] + abx * t - x
	var pz := s[1] + abz * t - z
	return sqrt(px * px + pz * pz)


func _blocked_at(p: Vector2, margin: float) -> bool:
	for r in _blocked:
		if r.grow(margin).has_point(p):
			return true
	return false


# --- Casas -----------------------------------------------------------------------------------

func _build_houses() -> void:
	var nx := ceili(bbox.size.x / cell)
	var nz := ceili(bbox.size.y / cell)
	for ix in nx:
		for iz in nz:
			var c := bbox.position + Vector2(ix + 0.5, iz + 0.5) * cell
			c += Vector2(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.7, 0.7))
			if not in_zone(c.x, c.y) or rng.randf() < 0.06:
				continue
			if _blocked_at(c, 3.0):
				continue
			var w := rng.randf_range(4.0, 6.0)
			var d := rng.randf_range(4.0, 6.0)
			var g := _gradient(c.x, c.y)
			var downhill := -g.normalized() if g.length() > 0.01 else Vector2(0, 1)
			var ang := atan2(downhill.x, downhill.y)
			ang = snappedf(ang, deg_to_rad(15.0)) + rng.randf_range(-0.07, 0.07)
			var size := Vector2(w, d)
			var ok := false
			for attempt in 4:
				if _footprint_clear(c, size, ang, 0.35):
					ok = true
					break
				size *= 0.86
				if size.x < 3.0 or size.y < 3.0:
					break
			if ok:
				_add_house(c, size, ang, {})
	# Lotes especiais da favela (casa do Diego, associação)
	for id: String in layout.special_lots:
		var sl: Dictionary = layout.special_lots[id]
		if sl.get("kind", "") != "favela":
			continue
		var r := layout.rect_from(sl.rect)
		_add_house(r.get_center(), r.size, 0.0, sl)


func _add_house(c: Vector2, size: Vector2, ang: float, special: Dictionary) -> void:
	var corners := house_corners(c, size, ang)
	var hmin := INF
	var hmax := -INF
	for p in corners:
		var h := terrain.height(p.x, p.y)
		hmin = minf(hmin, h)
		hmax = maxf(hmax, h)
	var hc := terrain.height(c.x, c.y)
	hmin = minf(hmin, hc)
	hmax = maxf(hmax, hc)
	if special.is_empty() and hmax - hmin > 6.5:
		return
	var floors := 1
	var roll := rng.randf()
	if roll < 0.15:
		floors = 1
	elif roll < 0.55:
		floors = 2
	elif roll < 0.85:
		floors = 3
	elif roll < 0.97:
		floors = 4
	else:
		floors = 5
	var ground_y := hmin
	var style := MeshBuilder.STYLE_FAVELA_BRICK
	var sroll := rng.randf()
	if sroll > 0.55:
		style = MeshBuilder.STYLE_FAVELA_PAINTED if sroll < 0.93 else MeshBuilder.STYLE_FAVELA_BLOCK
	var color := Util.color(PALETTE[rng.randi() % PALETTE.size()])
	var house := {
		"center": c, "size": size, "angle": ang, "special_id": "", "interior": "",
		"seed": rng.randf() * 100.0,
	}
	if not special.is_empty():
		floors = int(special.get("floors", 2))
		style = int(special.get("style", MeshBuilder.STYLE_FAVELA_PAINTED))
		color = Util.color(special.get("color", "#FFFFFF"))
		ground_y = float(special.get("pad_level", hmin))
		house.special_id = special.id
		house.interior = special.get("interior", "")
		house.door = special.get("door", {})
		house.sign = special.get("sign", "")
		hmax = ground_y
	floors = maxi(floors, ceili((hmax - ground_y) / FLOOR_H) + 1)
	house.floors = floors
	house.style = style
	house.color = color
	house.ground_y = ground_y
	house.y0 = hmin - 0.6
	house.top = ground_y + floors * FLOOR_H + 0.25
	house.front = Vector2(sin(ang), cos(ang))
	var ex := {}
	ex.tank = rng.randf() < 0.7
	ex.tank_corner = rng.randi() % 4
	ex.rebar = rng.randf() < 0.25
	ex.antenna = rng.randf() < 0.15
	ex.puxadinho = rng.randf() < 0.2 and size.x > 4.4
	ex.slab = rng.randf() < 0.5
	ex.balcony = floors >= 2 and rng.randf() < 0.25
	ex.laundry = rng.randf() < 0.15
	if not special.is_empty():
		ex.puxadinho = false
		ex.balcony = false
		ex.laundry = false
	house.extras = ex
	house.shop = ""
	var dp := path_distance(c.x, c.y)
	var shops: Array = cfg.get("shops", [])
	if special.is_empty() and dp < 4.5 and rng.randf() < 0.14 and not shops.is_empty():
		house.shop = shops[rng.randi() % shops.size()]
	houses.append(house)
	var bb := _corners_rect(corners)
	_register(_house_buckets, bb, houses.size() - 1)


## A planta (com folga) não invade caminhos nem lotes especiais?
func _footprint_clear(c: Vector2, size: Vector2, ang: float, margin: float) -> bool:
	var cs := house_corners(c, size, ang)
	var probes := PackedVector2Array([c])
	for i in 4:
		var a := cs[i]
		var b := cs[(i + 1) % 4]
		probes.append(a)
		probes.append(a.lerp(b, 1.0 / 3.0))
		probes.append(a.lerp(b, 2.0 / 3.0))
	for p in probes:
		if path_distance(p.x, p.y) < margin or _blocked_at(p, 0.3):
			return false
	return true


static func house_corners(c: Vector2, size: Vector2, ang: float) -> PackedVector2Array:
	var fw := Vector2(sin(ang), cos(ang))  # frente (+z local)
	var rt := Vector2(cos(ang), -sin(ang))  # +x local
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	return PackedVector2Array([
		c - rt * hx - fw * hz, c + rt * hx - fw * hz, c + rt * hx + fw * hz, c - rt * hx + fw * hz])


func _corners_rect(cs: PackedVector2Array) -> Rect2:
	var r := Rect2(cs[0], Vector2.ZERO)
	for p in cs:
		r = r.expand(p)
	return r


## Índice da casa que contém (x, z) ou −1.
func house_at(x: float, z: float, margin: float = 0.0) -> int:
	var list: Variant = _house_buckets.get(_bucket_key(x, z))
	if list == null:
		return -1
	for i: int in list:
		var h := houses[i]
		var ang: float = h.angle
		var d := Vector2(x, z) - (h.center as Vector2)
		var lx := d.x * cos(ang) - d.y * sin(ang)
		var lz := d.x * sin(ang) + d.y * cos(ang)
		var s: Vector2 = h.size
		if absf(lx) <= s.x * 0.5 - margin and absf(lz) <= s.y * 0.5 - margin:
			return i
	return -1


# --- Postes, fios, luzes e pontos de convivência ---------------------------------------------

func _build_poles_and_wires() -> void:
	for p in paths:
		if p.branch:
			continue
		var pts: PackedVector3Array = p.points
		var half := float(p.width) * 0.5
		var side := 1.0
		var prev := Vector3.INF
		var i := 4
		while i < pts.size() - 2:
			var a := pts[i]
			var t := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)])
			t.y = 0.0
			t = t.normalized()
			var n := Vector3(-t.z, 0.0, t.x) * side
			var base := a + n * (half + 0.35)
			base.y = terrain.height(base.x, base.z)
			if house_at(base.x, base.z) >= 0:
				base = a + n * (half - 0.25)
				base.y = a.y
			var top := base + Vector3(0, 7.4, 0)
			poles.append(base)
			if prev != Vector3.INF:
				for k in 3:
					var off := Vector3(0, -0.25 * k, 0)
					wires.append({"a": prev + off, "b": top + off, "sag": rng.randf_range(0.35, 0.9)})
			# "gatos": fios do poste para lajes próximas
			var near := _houses_near(Vector2(base.x, base.z), 13.0)
			var links := mini(near.size(), rng.randi_range(1, 4))
			for k in links:
				var h := houses[near[rng.randi() % near.size()]]
				var hc: Vector2 = h.center
				var hp := Vector3(hc.x, float(h.top) - 0.3, hc.y)
				wires.append({"a": top + Vector3(0, -0.4, 0), "b": hp, "sag": rng.randf_range(0.2, 0.6)})
			prev = top
			side = -side
			i += rng.randi_range(18, 26)


func _houses_near(p: Vector2, radius: float) -> Array[int]:
	var out: Array[int] = []
	var a := _bucket_key(p.x - radius, p.y - radius)
	var b := _bucket_key(p.x + radius, p.y + radius)
	var seen := {}
	for bx in range(a.x, b.x + 1):
		for bz in range(a.y, b.y + 1):
			var list: Variant = _house_buckets.get(Vector2i(bx, bz))
			if list == null:
				continue
			for i: int in list:
				if seen.has(i):
					continue
				seen[i] = true
				if (houses[i].center as Vector2).distance_to(p) <= radius:
					out.append(i)
	return out


func _build_lamps_and_spots() -> void:
	# Luminárias de parede nas casas voltadas para os caminhos principais
	for p in paths:
		var pts: PackedVector3Array = p.points
		var every := 14 if not p.branch else 22
		var i := rng.randi_range(3, 8)
		while i < pts.size() - 1:
			var a := pts[i]
			var near := _houses_near(Vector2(a.x, a.z), 7.0)
			if not near.is_empty():
				var h := houses[near[0]]
				var hc: Vector2 = h.center
				var to_path := Vector2(a.x, a.z) - hc
				var dir := to_path.normalized()
				var s: Vector2 = h.size
				var wall_pt := hc + dir * (minf(s.x, s.y) * 0.5 + 0.05)
				var y := maxf(a.y + 2.6, float(h.ground_y) + 2.6)
				if y < float(h.top) - 0.2:
					layout.lamps.append({"pos": Vector3(wall_pt.x, y, wall_pt.y), "yaw": atan2(-dir.x, -dir.y),
						"type": "favela_wall", "head": Vector3(wall_pt.x + dir.x * 0.45, y - 0.15, wall_pt.y + dir.y * 0.45)})
			i += every
	# Moradores conversando nas escadarias principais
	var spots := 0
	for p in paths:
		if not p.main and spots > 3:
			continue
		var pts: PackedVector3Array = p.points
		for k in 3:
			var i := rng.randi_range(6, maxi(7, pts.size() - 6))
			if i >= pts.size() - 1:
				continue
			var a := pts[i]
			var t := pts[i + 1] - pts[i - 1]
			t.y = 0
			var n := Vector3(-t.z, 0, t.x).normalized() * (float(p.width) * 0.5 - 0.45)
			var pos := a + n
			layout.ambient_spots.append({"pos": pos, "yaw": CityLayout.yaw_from_dir(-n), "pose":
				["idle", "phone", "arms_crossed"][rng.randi() % 3], "district": "sabia"})
			spots += 1


func _bucket_key(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / BUCKET), floori(z / BUCKET))


func _register(store: Dictionary, r: Rect2, idx: int) -> void:
	var a := _bucket_key(r.position.x, r.position.y)
	var b := _bucket_key(r.end.x, r.end.y)
	for bx in range(a.x, b.x + 1):
		for bz in range(a.y, b.y + 1):
			var k := Vector2i(bx, bz)
			if not store.has(k):
				store[k] = PackedInt32Array()
			var arr: PackedInt32Array = store[k]
			arr.append(idx)
			store[k] = arr
