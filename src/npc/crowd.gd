class_name Crowd
extends Node3D
## População de pedestres e moradores perto do jogador.
## Densidade = perfil de qualidade (npc_density) × hora do dia × clima. Primeiro vêm os moradores
## com agenda (CityRoutine: indo ao trabalho, no balcão da padaria, no bar); a multidão de
## passagem completa a lotação: NPCs que surgem fora da visão (ou longe), em rotas de calçada ou
## em pontos de convivência (bancos, pontos de ônibus, escadarias). Todos saem do mesmo pool.
## Sirene ligada por perto: param e olham. Operação policial num bairro (EventBus.district_alert):
## os moradores de lá vão para casa e ninguém novo aparece por lá.

const BASE_POPULATION := 22
const SIREN_RANGE := 32.0
const SPAWN_MIN := 24.0
const SPAWN_MAX := 85.0
const DESPAWN := 105.0
const APPEARANCES_PER_GROUP := 10
const SPAWN_CELL := 64.0                 # índice espacial das rotas e dos bancos
const TICK := 0.5
const GROUPS: Array[String] = ["praia", "princesa", "centro", "arcos", "sabia"]
const UMBRELLA_COLORS: Array[Color] = [Color(0.08, 0.08, 0.1), Color(0.12, 0.2, 0.42), Color(0.7, 0.12, 0.12),
	Color(0.95, 0.72, 0.1), Color(0.2, 0.45, 0.3), Color(0.55, 0.2, 0.5)]

var layout: CityLayout
var time_of_day: TimeOfDay
var weather: Weather
var enabled := true
var active: Array[NPC] = []             # multidão de passagem (os moradores ficam na rotina)
var routine: CityRoutine
var alerts: Dictionary = {}             # bairro → true (operação policial em andamento)

var _pool: Array[NPC] = []
var _routes: Array[Dictionary] = []      # amostras de rota: {pos, loop, next, district}
var _spots: Array[Dictionary] = []
var _spot_taken: Dictionary = {}
var _appearances: Dictionary = {}
var _barks: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _accum := 0.0
var _noticed: Dictionary = {}           # id da instância do NPC → ms da última reação à sirene
var _route_grid: Dictionary = {}        # Vector2i → PackedInt32Array (amostras de rota na célula)
var _spot_grid: Dictionary = {}         # Vector2i → PackedInt32Array (pontos de convivência)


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
	for i in _routes.size():
		_grid_add(_route_grid, _routes[i].pos, i)
	for i in _spots.size():
		_grid_add(_spot_grid, _spots[i].pos, i)
	var b: Variant = Util.load_json("res://data/narrative/barks.json")
	if b is Dictionary:
		_barks = b
	for g in GROUPS:
		var arr: Array[Dictionary] = []
		for k in APPEARANCES_PER_GROUP:
			arr.append(Appearance.random(_rng, g))
		_appearances[g] = arr
	EventBus.weather_changed.connect(func(_id: String) -> void: _refresh_umbrellas())
	EventBus.district_alert.connect(_on_district_alert)
	if layout.citizens != null:
		routine = CityRoutine.new()
		routine.setup(self, layout.citizens)


func clear() -> void:
	if routine != null:
		routine.clear()
	for n in active.duplicate():
		_recycle(n)


## Moradores com agenda na rua agora.
func routine_count() -> int:
	return routine.agents.size() if routine != null else 0


func _on_district_alert(district: String, on: bool) -> void:
	if on:
		alerts[district] = true
	else:
		alerts.erase(district)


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
	var busy := 0
	if routine != null:
		var h := time_of_day.hour if time_of_day != null else 12.0
		busy = routine.tick(center, h, weather != null and weather.rain > 0.3, alerts, target)
	var filler := maxi(0, target - busy)
	# Reciclagem: longe demais, excesso fora da visão ou bairro em operação policial
	for i in range(active.size() - 1, -1, -1):
		var n := active[i]
		if n.is_in_dialogue():
			continue
		var d := n.global_position.distance_to(center)
		var seen := _in_view(n.global_position)
		if d > DESPAWN or (active.size() > filler + 2 and d > 45.0 and not seen) \
				or (alerts.has(n.district) and d > 20.0 and not seen):
			_recycle(n)
	_react_to_sirens()
	if not enabled:
		return
	var spawned := 0
	if active.size() < filler:
		var near_routes := _near(_route_grid, center)
		var near_spots := _near(_spot_grid, center)
		while active.size() < filler and spawned < 2:
			if not _spawn_one(center, near_routes, near_spots):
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


func _grid_add(grid: Dictionary, p: Vector3, i: int) -> void:
	var k := Vector2i(floori(p.x / SPAWN_CELL), floori(p.z / SPAWN_CELL))
	var arr: PackedInt32Array = grid.get(k, PackedInt32Array())
	arr.append(i)
	grid[k] = arr


## Índices do índice espacial a até SPAWN_MAX (aprox.) do centro.
func _near(grid: Dictionary, center: Vector3) -> PackedInt32Array:
	var out := PackedInt32Array()
	var r := ceili(SPAWN_MAX / SPAWN_CELL)
	var k0 := Vector2i(floori(center.x / SPAWN_CELL), floori(center.z / SPAWN_CELL))
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var c: Variant = grid.get(Vector2i(k0.x + dx, k0.y + dz))
			if c != null:
				out.append_array(c)
	return out


## Um pedestre de passagem: num ponto de convivência livre ou andando por uma rota de calçada,
## sorteado entre os que ficam ao alcance do jogador.
func _spawn_one(center: Vector3, near_routes: PackedInt32Array, near_spots: PackedInt32Array) -> bool:
	var use_spot := _rng.randf() < 0.42 and not near_spots.is_empty()
	if near_routes.is_empty() and not use_spot:
		return false
	for attempt in 14:
		if use_spot:
			var si := near_spots[_rng.randi() % near_spots.size()]
			if _spot_taken.has(si):
				continue
			# banco reservado por um morador nesta hora (ele está a caminho ou vai chegar)
			if routine != null and routine.citizens.spot_booked(si, time_of_day.hour if time_of_day != null else 12.0):
				continue
			var s: Dictionary = _spots[si]
			var p: Vector3 = s["pos"]
			if not _valid_spawn(p, center, str(s.get("district", ""))):
				continue
			var npc := _take(str(s.get("district", "")))
			npc.place(p, float(s.get("yaw", 0.0)), false)
			npc.set_pose(str(s.get("pose", "idle")))
			npc.spot_index = si
			_spot_taken[si] = npc
			_update_umbrella(npc, false)
			return true
		else:
			var r: Dictionary = _routes[near_routes[_rng.randi() % near_routes.size()]]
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
	if alerts.has(district):
		return false
	if district == "praia" and weather != null and weather.rain > 0.3 and _rng.randf() < 0.7:
		return false
	return d > 55.0 or not _in_view(p)


func _in_view(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(p + Vector3(0, 1.0, 0))


func _take(district: String) -> NPC:
	var group := district if _appearances.has(district) else "princesa"
	var list: Array = _appearances[group]
	var npc := _acquire(list[_rng.randi() % list.size()], district)
	active.append(npc)
	return npc


## NPC do pool (ou novo) com a aparência dada, pronto para ser posicionado.
func _acquire(a: Dictionary, district: String) -> NPC:
	var npc: NPC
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
	return npc


func _recycle(npc: NPC) -> void:
	active.erase(npc)
	_park(npc)


## Devolve o NPC ao pool (escondido, sem física).
func _park(npc: NPC) -> void:
	release_spot(npc)
	npc.stop_walking()
	npc.set_umbrella(false)
	npc.set_pose("idle")
	npc.visible = false
	npc.collision_layer = 0
	npc.process_mode = Node.PROCESS_MODE_DISABLED
	npc.global_position = Vector3(0, -500, 0)
	_noticed.erase(npc.get_instance_id())
	_pool.append(npc)


## O ponto de convivência pode ser usado? Se alguém da multidão de passagem estiver lá e ninguém
## estiver vendo, ele dá lugar.
func free_spot(si: int) -> bool:
	if not _spot_taken.has(si):
		return true
	var who: Variant = _spot_taken[si]
	if who is NPC and active.has(who) and not _in_view((who as NPC).global_position):
		_recycle(who)
		return true
	return false


func claim_spot(si: int, npc: NPC) -> void:
	release_spot(npc)
	_spot_taken[si] = npc
	npc.spot_index = si


func release_spot(npc: NPC) -> void:
	if npc.spot_index >= 0:
		if _spot_taken.get(npc.spot_index) == npc:
			_spot_taken.erase(npc.spot_index)
		npc.spot_index = -1


## Sirene ligada por perto (viaturas no grupo "sirene"): quem está em volta para e olha, uma vez a
## cada tanto.
func _react_to_sirens() -> void:
	var sirens := get_tree().get_nodes_in_group("sirene")
	if sirens.is_empty():
		return
	var people: Array[NPC] = active.duplicate()
	if routine != null:
		people.append_array(routine.npcs())
	var now := Time.get_ticks_msec()
	for s: Node in sirens:
		if not (s is Node3D) or not (s as Node3D).is_visible_in_tree():
			continue
		var sp := (s as Node3D).global_position
		for n in people:
			if n.is_in_dialogue() or n.is_noticing():
				continue
			if n.global_position.distance_to(sp) > SIREN_RANGE:
				continue
			var key := n.get_instance_id()
			if now - int(_noticed.get(key, -100000)) < 12000:
				continue
			_noticed[key] = now
			n.notice(sp, _rng.randf_range(1.8, 3.5))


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
	if routine != null:
		for n in routine.npcs():
			_update_umbrella(n, n.is_walking())
