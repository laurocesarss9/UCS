class_name Crowd
extends Node3D
## População de pedestres e moradores perto do jogador.
## Densidade = perfil de qualidade (npc_density) × hora do dia × clima. Os NPCs surgem fora
## da visão (ou longe), em rotas de calçada ou em pontos de convivência (bancos, pontos de
## ônibus, escadarias), e são reaproveitados (pool) quando ficam longe demais.

const BASE_POPULATION := 22
const SPAWN_MIN := 24.0
const SPAWN_MAX := 85.0
const DESPAWN := 105.0
const APPEARANCES_PER_GROUP := 10
const TICK := 0.5
const GROUPS: Array[String] = ["praia", "princesa", "centro", "arcos", "sabia"]
const UMBRELLA_COLORS: Array[Color] = [Color(0.08, 0.08, 0.1), Color(0.12, 0.2, 0.42), Color(0.7, 0.12, 0.12),
	Color(0.95, 0.72, 0.1), Color(0.2, 0.45, 0.3), Color(0.55, 0.2, 0.5)]

var layout: CityLayout
var time_of_day: TimeOfDay
var weather: Weather
var enabled := true
var active: Array[NPC] = []

var _pool: Array[NPC] = []
var _routes: Array[Dictionary] = []      # amostras de rota: {pos, loop, next, district}
var _spots: Array[Dictionary] = []
var _spot_taken: Dictionary = {}
var _appearances: Dictionary = {}
var _barks: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _accum := 0.0


func setup(l: CityLayout, tod: TimeOfDay, w: Weather) -> void:
	name = "Multidao"
	layout = l
	time_of_day = tod
	weather = w
	_rng.seed = layout.seed_value + 77
	for li in layout.walk_loops.size():
		var loop: Dictionary = layout.walk_loops[li]
		var pts: PackedVector3Array = loop["points"]
		var closed := bool(loop.get("closed", false))
		var count := pts.size() if closed else pts.size() - 1
		for i in count:
			var j := (i + 1) % pts.size()
			var seg := pts[j] - pts[i]
			var n := maxi(1, int(seg.length() / 11.0))
			for k in n:
				_routes.append({"pos": pts[i] + seg * (float(k) / n), "loop": li, "next": j,
					"prev": i, "district": str(loop.get("district", ""))})
	_spots = layout.ambient_spots
	var b: Variant = Util.load_json("res://data/narrative/barks.json")
	if b is Dictionary:
		_barks = b
	for g in GROUPS:
		var arr: Array[Dictionary] = []
		for k in APPEARANCES_PER_GROUP:
			arr.append(Appearance.random(_rng, g))
		_appearances[g] = arr
	EventBus.weather_changed.connect(func(_id: String) -> void: _refresh_umbrellas())


func clear() -> void:
	for n in active.duplicate():
		_recycle(n)


func _process(delta: float) -> void:
	_accum += delta
	if _accum < TICK:
		return
	_accum = 0.0
	var player := WorldRegistry.player
	if player == null:
		return
	var center := player.global_position
	var target := target_population()
	# Reciclagem: longe demais, ou excesso fora da visão
	for i in range(active.size() - 1, -1, -1):
		var n := active[i]
		if n.is_in_dialogue():
			continue
		var d := n.global_position.distance_to(center)
		if d > DESPAWN or (active.size() > target + 2 and d > 45.0 and not _in_view(n.global_position)):
			_recycle(n)
	if not enabled:
		return
	var spawned := 0
	while active.size() < target and spawned < 2:
		if not _spawn_one(center):
			break
		spawned += 1


func target_population() -> int:
	if not enabled:
		return 0
	var density := float(Settings.profile.get("npc_density", 1.0))
	var h := time_of_day.hour if time_of_day != null else 12.0
	var tf := 1.0
	if h < 5.0:
		tf = 0.25
	elif h < 7.0:
		tf = 0.6
	elif h >= 23.0:
		tf = 0.4
	elif h >= 20.0:
		tf = 0.7
	var wf := 1.0
	if weather != null and weather.rain > 0.3:
		wf = 0.6
	return int(round(BASE_POPULATION * density * tf * wf))


func _spawn_one(center: Vector3) -> bool:
	var use_spot := _rng.randf() < 0.42 and not _spots.is_empty()
	for attempt in 14:
		if use_spot:
			var si := _rng.randi() % _spots.size()
			if _spot_taken.has(si):
				continue
			var s: Dictionary = _spots[si]
			var p: Vector3 = s["pos"]
			if not _valid_spawn(p, center, str(s.get("district", ""))):
				continue
			var npc := _take(str(s.get("district", "")))
			npc.place(p, float(s.get("yaw", 0.0)), false)
			npc.set_pose(str(s.get("pose", "idle")))
			npc.spot_index = si
			_spot_taken[si] = true
			_update_umbrella(npc, false)
			return true
		elif not _routes.is_empty():
			var r: Dictionary = _routes[_rng.randi() % _routes.size()]
			var p: Vector3 = r["pos"]
			if not _valid_spawn(p, center, str(r.get("district", ""))):
				continue
			var loop: Dictionary = layout.walk_loops[int(r["loop"])]
			var pts: PackedVector3Array = loop["points"]
			var closed := bool(loop.get("closed", false))
			var dir := 1
			var target_i := int(r["next"])
			if _rng.randf() < 0.5:
				dir = -1
				target_i = int(r["prev"])
			var npc := _take(str(r.get("district", "")))
			var side := Vector3(_rng.randf_range(-0.5, 0.5), 0.0, _rng.randf_range(-0.5, 0.5))
			npc.place(p + side, 0.0, false)
			npc.set_pose("idle")
			npc.follow_route(pts, closed, target_i, dir, _rng.randf_range(1.05, 1.5))
			_update_umbrella(npc, true)
			return true
	return false


func _valid_spawn(p: Vector3, center: Vector3, district: String) -> bool:
	var d := p.distance_to(center)
	if d < SPAWN_MIN or d > SPAWN_MAX:
		return false
	if absf(p.y - center.y) > 30.0:
		return false
	if district == "praia" and weather != null and weather.rain > 0.3 and _rng.randf() < 0.7:
		return false
	return d > 55.0 or not _in_view(p)


func _in_view(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(p + Vector3(0, 1.0, 0))


func _take(district: String) -> NPC:
	var npc: NPC
	var group := district if _appearances.has(district) else "princesa"
	var list: Array = _appearances[group]
	var a: Dictionary = list[_rng.randi() % list.size()]
	if _pool.is_empty():
		npc = NPC.new()
		npc.setup_ambient(a, _bark_lines(district), district)
		add_child(npc)
	else:
		npc = _pool.pop_back()
		npc.setup_ambient(a, _bark_lines(district), district)
		npc.visible = true
		npc.process_mode = Node.PROCESS_MODE_INHERIT
		npc.collision_layer = 4
	npc.spot_index = -1
	active.append(npc)
	return npc


func _recycle(npc: NPC) -> void:
	active.erase(npc)
	if npc.spot_index >= 0:
		_spot_taken.erase(npc.spot_index)
		npc.spot_index = -1
	npc.stop_walking()
	npc.set_umbrella(false)
	npc.visible = false
	npc.collision_layer = 0
	npc.process_mode = Node.PROCESS_MODE_DISABLED
	npc.global_position = Vector3(0, -500, 0)
	_pool.append(npc)


func _bark_lines(district: String) -> Array[String]:
	var out: Array[String] = []
	var keys: Array[String] = ["geral", district]
	if weather != null and weather.rain > 0.25:
		keys.append("chuva")
	if time_of_day != null:
		if time_of_day.night_factor > 0.5:
			keys.append("noite")
		elif time_of_day.hour >= 5.0 and time_of_day.hour < 10.0:
			keys.append("manha")
	for k in keys:
		for line: Variant in _barks.get(k, []):
			out.append(str(line))
	return out


func _update_umbrella(npc: NPC, walker: bool) -> void:
	var raining := weather != null and weather.rain > 0.25
	var want := raining and walker and _rng.randf() < 0.7
	npc.set_umbrella(want, UMBRELLA_COLORS[_rng.randi() % UMBRELLA_COLORS.size()])


func _refresh_umbrellas() -> void:
	for n in active:
		_update_umbrella(n, n.is_walking())
