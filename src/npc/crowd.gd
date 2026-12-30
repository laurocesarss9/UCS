class_name Crowd
extends Node3D
## População de pedestres e moradores perto do jogador.
## Densidade = perfil de qualidade (npc_density) × hora do dia × clima. Primeiro vêm os moradores
## com agenda (CityRoutine: indo ao trabalho, no balcão da padaria, no bar); a multidão de
## passagem completa a lotação: NPCs que surgem fora da visão (ou longe), em rotas de calçada ou
## em pontos de convivência (bancos, pontos de ônibus, escadarias). Todos saem do mesmo pool.
## Sirene ligada por perto: param e olham. Operação policial num bairro (EventBus.district_alert):
## os moradores de lá vão para casa e ninguém novo aparece por lá.
##
## Nível de detalhe: com a figuração de fundo ligada (FarCrowd, perfil npc_far), os NPCs completos
## da multidão de passagem ficam a até ~45 m; mais longe, quem passa é figurante (uma MultiMesh
## com animação no shader). O figurante que chega perto vira NPC com a mesma aparência e rota, e o
## NPC que se afasta vira figurante.

const BASE_POPULATION := 30
const SIREN_RANGE := 32.0
const SPAWN_MIN := 24.0
const SPAWN_MAX := 85.0
const NEAR_SPAWN_MAX := 44.0             # com figuração de fundo: completos só aqui dentro
const DEMOTE := 46.0                     # NPC de passagem andando além disso vira figurante
const BLOCK_WEIGHT := 0.4                # calçada de quarteirão × calçadão e avenida (mais gente)
const FAR_BLOCK_WEIGHT := 0.15           # na figuração de fundo: o que se vê de longe é a orla
const DESPAWN := 105.0
const LET_GO := 45.0                     # com gente demais, quem está fora da vista e além disto sai da rua
const LET_GO_NEAR := 26.0
const WARM_TIME := 1.5                   # após teleporte/recomeço: pode surgir à vista e perto
const WARM_SPAWN_MIN := 6.0
const APPEARANCES_PER_GROUP := 16         # por bairro (com menos, a repetição aparece na calçada)
const SPAWN_CELL := 64.0                 # índice espacial das rotas e dos bancos
const TICK := 0.5
const LEAD := 1.3                        # de carro, a multidão se forma isto à frente (s)
const MAX_LEAD := 30.0
const TO_POLICE := "policial"             # um comentário com esta palavra é para quem está de farda
const GROUPS: Array[String] = ["praia", "princesa", "centro", "arcos", "sabia", "porto"]
const UMBRELLA_COLORS: Array[Color] = [Color(0.08, 0.08, 0.1), Color(0.12, 0.2, 0.42), Color(0.7, 0.12, 0.12),
	Color(0.95, 0.72, 0.1), Color(0.2, 0.45, 0.3), Color(0.55, 0.2, 0.5)]

var layout: CityLayout
var time_of_day: TimeOfDay
var weather: Weather
var enabled := true
var active: Array[NPC] = []             # multidão de passagem (os moradores ficam na rotina)
var guests: Array[NPC] = []             # gente de cena (chamados, apoio): fora da lotação e da reciclagem
var routine: CityRoutine
var far: FarCrowd                        # figuração de fundo (pedestres distantes)
var sense: RoadSense                     # quem está a pé diante de um carro
var manners: SidewalkSense               # e diante de outra pessoa
var alerts: Dictionary = {}             # bairro → true (operação policial em andamento)

var _pool: Array[NPC] = []
var _routes: Array[Dictionary] = []      # amostras de rota: {pos, loop, next, prev, district, side, width}
var _spots: Array[Dictionary] = []
var _spot_taken: Dictionary = {}
var _appearances: Dictionary = {}
var _at_work: Dictionary = {}           # bairro → quantas das aparências dele são de gente de serviço (as primeiras)
var _barks: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _accum := 0.0
var _noticed: Dictionary = {}           # id da instância do NPC → ms da última reação à sirene
var _route_grid: Dictionary = {}        # Vector2i → PackedInt32Array (amostras de rota na célula)
var _spot_grid: Dictionary = {}         # Vector2i → PackedInt32Array (pontos de convivência)
var _filler := 0                         # lotação da multidão de passagem no último tique
var _warm := WARM_TIME                   # segundos de recomeço restantes (a imagem está trocando)
var _warm_now := false                   # este tique é de recomeço
var _next_person := 0                    # numera quem passa (semente da ficha de cada um)
var _running: Array[NPC] = []            # quem está fugindo de cena (run_off)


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
		var room: PackedFloat32Array = loop["room"]
		loop["sides"] = sides_of(pts, closed, room)
		for i in count:
			var j := (i + 1) % pts.size()
			var seg := pts[j] - pts[i]
			var n := maxi(1, int(seg.length() / 11.0))
			var side := Vector3(seg.z, 0.0, -seg.x).normalized()
			for k in n:
				_routes.append({"pos": pts[i] + seg * (float(k) / n), "loop": li, "next": j,
					"prev": i, "district": str(loop.get("district", "")), "closed": closed,
					"side": side, "width": float(loop.get("width", 0.8)) * minf(room[i], room[j])})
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
		_dress_workers(g, arr)
		_appearances[g] = arr
	EventBus.weather_changed.connect(func(_id: String) -> void: _refresh_umbrellas())
	EventBus.district_alert.connect(_on_district_alert)
	EventBus.settings_changed.connect(_on_settings_changed)
	EventBus.player_teleported.connect(func(_p: Vector3) -> void: _warm = WARM_TIME)
	if layout.citizens != null:
		routine = CityRoutine.new()
		routine.setup(self, layout.citizens)
	far = FarCrowd.new()
	add_child(far)
	far.setup(self)
	sense = RoadSense.new(self)
	manners = SidewalkSense.new(self)


func _exit_tree() -> void:
	HumanoidMesh.drop_jobs()


func clear() -> void:
	for n in guests + _running:
		dismiss(n, false)
	_running.clear()
	if routine != null:
		routine.clear()
		routine.away.clear()
	for n in active.duplicate():
		_recycle(n)
	if far != null:
		far.clear()
	_warm = WARM_TIME


func _on_settings_changed() -> void:
	if far != null:
		far.apply_profile()


## Figuração de fundo ligada no perfil atual?
func far_enabled() -> bool:
	return far != null and int(Settings.profile.get("npc_far", 0)) > 0


## Até onde vão os NPCs completos (com figuração de fundo, mais perto: a lotação fica à vista).
func near_radius() -> float:
	return NEAR_SPAWN_MAX if far_enabled() else SPAWN_MAX


## Sorteio de uma amostra de rota: calçadão e avenida pesam mais que a calçada dos quarteirões.
func route_weight_ok(r: Dictionary, block_weight: float = BLOCK_WEIGHT) -> bool:
	return not bool(r.get("closed", true)) or _rng.randf() < block_weight


## Em cada ponto de uma rota, o vetor de um metro para o lado dela, para quem anda em paralelo (nas quinas, mais
## comprido: a paralela dobra junto).
static func sides_of(pts: PackedVector3Array, closed: bool, room: PackedFloat32Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := pts.size()
	for i in n:
		var into := pts[i] - pts[posmod(i - 1, n)] if i > 0 or closed else pts[1] - pts[0]
		var on := pts[(i + 1) % n] - pts[i] if i + 1 < n or closed else into
		var a := Vector3(into.z, 0.0, -into.x).normalized()
		var b := Vector3(on.z, 0.0, -on.x).normalized()
		out.append((a + b) / maxf(1.0 + a.dot(b), 0.5) * room[i])
	return out


## Faixa da calçada em que uma pessoa anda: tantos metros para o lado da linha da rota (o calçadão é largo).
func route_lane(r: Dictionary, rng: RandomNumberGenerator) -> float:
	return rng.randf_range(-0.5, 0.5) * float(r["width"])


## Moradores com agenda na rua agora.
func routine_count() -> int:
	return routine.agents.size() if routine != null else 0


func _on_district_alert(district: String, on: bool) -> void:
	if on:
		alerts[district] = true
	else:
		alerts.erase(district)


func _physics_process(delta: float) -> void:
	sense.tick(delta)
	if WorldRegistry.player != null:
		manners.tick(WorldRegistry.player.global_position)


## Onde a rua precisa estar cheia: em volta do jogador ou, de carro, à frente dele.
func focus() -> Vector3:
	var at := WorldRegistry.player.global_position
	var p := WorldRegistry.player as Player
	return at if p == null or p.ride == null else at + (p.ride.linear_velocity * LEAD).limit_length(MAX_LEAD)


func _process(delta: float) -> void:
	_accum += delta
	if _accum < TICK:
		return
	_accum = 0.0
	if WorldRegistry.player == null:
		return
	var center := focus()
	var target := target_population()
	var busy := 0
	_warm_now = _warm > 0.0
	if routine != null:
		var h := time_of_day.hour if time_of_day != null else 12.0
		busy = routine.tick(center, h, weather != null and weather.rain > 0.3, alerts, target)
	var filler := maxi(0, target - busy)
	_filler = filler
	_warm -= TICK
	var demote := far_enabled()
	# Depois de um corte de imagem, a multidão de passagem chega antes de quem tem posto ou horário ali (a feira): com
	# sobra grande, quem está fora da vista sai mais de perto.
	var spare := LET_GO_NEAR if active.size() > filler + 6 else LET_GO
	# Reciclagem: longe demais, excesso fora da visão ou bairro em operação policial. Quem anda por
	# uma rota e se afastou continua como figurante (de longe a troca não aparece).
	for i in range(active.size() - 1, -1, -1):
		var n := active[i]
		if n.is_busy():
			continue
		var d := n.global_position.distance_to(center)
		var seen := _in_view(n.global_position)
		if demote and d > DEMOTE and n.spot_index < 0 and not alerts.has(n.district) \
				and n.route_state().size() > 0 and (far.adopt(n) or not seen):
			_recycle(n)     # (sem vaga na figuração e fora da vista: só sai)
			continue
		if d > DESPAWN or (active.size() > filler + 2 and d > spare and not seen) \
				or (alerts.has(n.district) and d > 20.0 and not seen):
			_recycle(n)
	_react_to_sirens()
	_step_running(center)
	if not enabled:
		return
	var spawned := 0
	if active.size() < filler:
		var lo := WARM_SPAWN_MIN if _warm_now else SPAWN_MIN
		var near_routes := route_samples_near(center, near_radius(), lo)
		var near_spots := _within(_spots, _near(_spot_grid, center, near_radius()), center, lo, near_radius())
		# recomeço: a lotação de uma vez (inclusive à vista); depois, dois por tique e fora da visão
		while active.size() < filler and spawned < (16 if _warm_now else 2):
			if not _spawn_one(center, near_routes, near_spots):
				break
			spawned += 1


func target_population() -> int:
	if not enabled:
		return 0
	var density := float(Settings.profile.get("npc_density", 1.0))
	return int(round(BASE_POPULATION * density * activity_factor()))


## Movimento da rua conforme a hora e o clima (madrugada vazia, chuva espanta), de 0 a 1.
func activity_factor() -> float:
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
	return tf * wf


func is_raining() -> bool:
	return weather != null and weather.rain > 0.25


func _grid_add(grid: Dictionary, p: Vector3, i: int) -> void:
	var k := Vector2i(floori(p.x / SPAWN_CELL), floori(p.z / SPAWN_CELL))
	var arr: PackedInt32Array = grid.get(k, PackedInt32Array())
	arr.append(i)
	grid[k] = arr


## Índices do índice espacial a até `radius` (aprox., por células) do centro.
func _near(grid: Dictionary, center: Vector3, radius: float = SPAWN_MAX) -> PackedInt32Array:
	var out := PackedInt32Array()
	var r := ceili(radius / SPAWN_CELL)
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
	# ~40% em pontos de convivência; sem banco livre por perto, anda por uma rota
	if not near_spots.is_empty() and _rng.randf() < 0.42 and _spawn_at_spot(center, near_spots):
		return true
	return not near_routes.is_empty() and _spawn_on_route(center, near_routes)


func _spawn_at_spot(center: Vector3, near_spots: PackedInt32Array) -> bool:
	var h := time_of_day.hour if time_of_day != null else 12.0
	for attempt in 10:
		var si := near_spots[_rng.randi() % near_spots.size()]
		if _spot_taken.has(si):
			continue
		# banco reservado por um morador nesta hora (ele está a caminho ou vai chegar)
		if routine != null and routine.citizens.spot_booked(si, h):
			continue
		var s: Dictionary = _spots[si]
		if s.has("hours") and (h < s.hours.x or h >= s.hours.y):
			continue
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
	return false


func _spawn_on_route(center: Vector3, near_routes: PackedInt32Array) -> bool:
	for attempt in 14:
		var r: Dictionary = _routes[near_routes[_rng.randi() % near_routes.size()]]
		if not route_weight_ok(r):
			continue
		var lane := route_lane(r, _rng)
		var p: Vector3 = r["pos"] + r["side"] * lane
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
		npc.place(p, 0.0, false)
		npc.set_pose("idle")
		npc.follow_route(pts, closed, target_i, dir, _rng.randf_range(1.05, 1.5), loop["sides"], lane)
		npc.route_loop = int(r["loop"])
		_update_umbrella(npc, true)
		return true
	return false


func _valid_spawn(p: Vector3, center: Vector3, district: String) -> bool:
	var d := p.distance_to(center)
	if d < (WARM_SPAWN_MIN if _warm_now else SPAWN_MIN) or d > near_radius():
		return false
	if absf(p.y - center.y) > 30.0:
		return false
	if alerts.has(district):
		return false
	if district == "praia" and weather != null and weather.rain > 0.3 and _rng.randf() < 0.7:
		return false
	return _warm_now or d > 55.0 or not _in_view(p)


func _in_view(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(p + Vector3(0, 1.0, 0))


func _take(district: String) -> NPC:
	var row := random_row(district)
	var npc := _acquire(appearance_of_row(row), district)
	npc.appearance_row = row
	active.append(npc)
	return npc


## Aparências da multidão de passagem, numeradas (linhas da paleta da figuração de fundo).
func appearance_rows() -> int:
	return GROUPS.size() * APPEARANCES_PER_GROUP


## Todas elas, para montar as malhas na carga (HumanoidMesh.prebuild): gente nova na calçada não
## trava o quadro.
func looks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row in appearance_rows():
		out.append(appearance_of_row(row))
	return out


func appearance_of_row(row: int) -> Dictionary:
	return _appearances[GROUPS[row / APPEARANCES_PER_GROUP]][row % APPEARANCES_PER_GROUP]


## Parte de quem passa pelo bairro está com a roupa do trabalho (Trades). Essas são as primeiras linhas do grupo.
func _dress_workers(district: String, looks_of: Array[Dictionary]) -> void:
	var p := Trades.passing(district)
	if p.is_empty():
		return
	var n := int(round(float(p.parte) * looks_of.size()))
	_at_work[district] = n
	for k in n:
		looks_of[k] = Trades.dress(looks_of[k], String(p.oficios[k % (p.oficios as Array).size()]), layout.seed_value + k, false)


## Aparência sorteada para quem passa no bairro (cada bairro tem o seu jeito de vestir). De noite, ninguém de serviço.
func random_row(district: String) -> int:
	var gi := GROUPS.find(district)
	if gi < 0:
		gi = GROUPS.find("princesa")
	var from := 0 if Trades.about(district, time_of_day.hour if time_of_day != null else 12.0) else int(_at_work.get(district, 0))
	return gi * APPEARANCES_PER_GROUP + from + _rng.randi() % (APPEARANCES_PER_GROUP - from)


## Amostras de rota (a cada ~11 m) entre `min_d` e `radius` metros do centro (com folga da largura da calçada),
## para o sorteio de onde surgir não desperdiçar tentativas.
func route_samples_near(center: Vector3, radius: float, min_d: float = 0.0) -> PackedInt32Array:
	return _within(_routes, _near(_route_grid, center, radius), center, min_d, radius)


func _within(items: Array[Dictionary], idx: PackedInt32Array, center: Vector3, lo: float, hi: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var lo2 := maxf(0.0, lo - 4.0)
	lo2 *= lo2
	var hi2 := (hi + 4.0) * (hi + 4.0)
	for i in idx:
		var d2 := (items[i]["pos"] as Vector3).distance_squared_to(center)
		if d2 >= lo2 and d2 <= hi2:
			out.append(i)
	return out


## {pos, loop, next, prev, district}
func route_sample(i: int) -> Dictionary:
	return _routes[i]


## Figurante que chegou perto: vira NPC completo com a mesma aparência, rota e passo. Com a
## multidão cheia só entra se `force` (perto demais para continuar figurante).
func adopt_far(row: int, district: String, pos: Vector3, yaw: float, loop: int, target_i: int, dir: int, lane: float,
		speed: float, phase: float, umbrella: bool, umbrella_col: Color, force: bool) -> bool:
	if not enabled or (not force and active.size() >= _filler + 3):
		return false
	var l: Dictionary = layout.walk_loops[loop]
	var npc := _acquire(appearance_of_row(row), district)
	npc.appearance_row = row
	active.append(npc)
	npc.place(pos, yaw, false)
	npc.set_pose("idle")
	npc.follow_route(l["points"], bool(l.get("closed", false)), target_i, dir, maxf(speed, 1.0), l["sides"], lane)
	npc.route_loop = loop
	npc.set_current_speed(speed)
	npc.set_umbrella(umbrella, umbrella_col)
	npc.sync_walk(phase)
	return true


## NPC do pool (ou novo) com a aparência dada, pronto para ser posicionado.
func _acquire(a: Dictionary, district: String) -> NPC:
	var npc: NPC
	var lines := _bark_lines(district, String(a.get("trade", "")))
	if _pool.is_empty():
		npc = NPC.new()
		npc.manners = manners
		npc.setup_ambient(a, lines, district)
		add_child(npc)
	else:
		npc = _pool.pop_back()
		npc.setup_ambient(a, lines, district)
		npc.visible = true
		npc.process_mode = Node.PROCESS_MODE_INHERIT
		npc.collision_layer = 4
	npc.spot_index = -1
	npc.appearance_row = -1
	npc.route_loop = -1
	_next_person += 1
	npc.new_identity(hash([layout.seed_value, "passagem", _next_person]))
	return npc


func _recycle(npc: NPC) -> void:
	active.erase(npc)
	_park(npc)


# ------------------------------------------------------------------ quem está por perto e custódia

## Pessoas à vista a até `radius` m de um ponto (multidão de passagem e moradores da rotina), sem os
## figurantes de fundo nem quem está dentro de um carro.
func people_near(center: Vector3, radius: float) -> Array[NPC]:
	var out: Array[NPC] = []
	var r2 := radius * radius
	for list: Array[NPC] in [active, guests]:
		for n in list:
			if n.visible and n.seating == null and n.global_position.distance_squared_to(center) <= r2:
				out.append(n)
	if routine != null:
		for a: Dictionary in routine.agents.values():
			var n: NPC = a.npc
			if n.visible and n.global_position.distance_squared_to(center) <= r2:
				out.append(n)
	return out


## Deixa livre o lugar de uma conversa (chamar num corte de câmera): quem está só de passagem em volta
## dos `points` reaparece adiante, no próprio caminho.
func clear_stage(points: Array[Vector3], radius: float) -> void:
	for p in points:
		for n in people_near(p, radius):
			if n.busy_by == null and n.scene == null and not n.is_seated() and not n.is_in_dialogue():
				n.walk_past(points, radius + 1.5)


## Tira a pessoa da multidão (foi conduzida, está numa cena): quem chamou cuida dela até devolver
## com reattach() ou dispensar com dismiss(). O morador da agenda não reaparece enquanto isso.
func detach(npc: NPC) -> void:
	release_spot(npc)
	active.erase(npc)
	guests.erase(npc)
	if npc.citizen_id >= 0 and routine != null:
		routine.set_away(npc.citizen_id, true)


## A pessoa volta a andar pela cidade a partir de onde está.
func reattach(npc: NPC) -> void:
	npc.busy_by = null
	npc.held = false
	guests.erase(npc)
	if npc.citizen_id >= 0 and routine != null:
		routine.take_back(npc)
		return
	if not active.has(npc):
		active.append(npc)
	send_walking(npc)


## A pessoa ficou longe de onde ia (correu, foi conduzida): recomeça o caminho a partir daqui.
func settle(npc: NPC) -> void:
	npc.held = false
	npc.rig.look_target = null
	npc.set_pose("idle")
	if npc.citizen_id >= 0 and routine != null:
		routine.take_back(npc)
		return
	# primeiro sai de onde está pela rede de calçadas e becos; depois segue uma rota comum
	var g := layout.ped
	var a := _reachable_node(npc.global_position)
	var near := route_samples_near(npc.global_position, 70.0)
	if a >= 0 and not near.is_empty():
		var r: Dictionary = _routes[near[_rng.randi() % near.size()]]
		var path := g.find_path(a, g.nearest(r["pos"], 20.0))
		# não vai até o ponto mais próximo só para dar meia-volta
		while path.size() > 2 and path[1].distance_to(npc.global_position) < 12.0 \
				and WalkProbe.clear(npc.get_world_3d().direct_space_state, npc.global_position, path[1]):
			path.remove_at(0)
		if path.size() > 1:
			npc.walk_path(path, false, 1.3)
			npc.arrived.connect(func() -> void:
				if npc.busy_by == null and npc.visible:
					send_walking(npc), CONNECT_ONE_SHOT)
			return
	send_walking(npc)


## Ponto da rede de pedestres a que dá para ir em linha reta daqui (o mais perto que der).
func _reachable_node(p: Vector3) -> int:
	var g := layout.ped
	var space := get_world_3d().direct_space_state
	for r: float in [6.0, 12.0, 20.0]:
		for id in g.nodes_near(p, r):
			if WalkProbe.clear(space, p, g.position(id)):
				return id
	return g.nearest(p, 30.0)


## Dispensa a pessoa destacada (entrou na viatura, no hospital). `gone`: o morador da agenda fica
## fora o resto do dia.
func dismiss(npc: NPC, gone: bool = true) -> void:
	active.erase(npc)
	guests.erase(npc)
	if npc.citizen_id >= 0 and routine != null:
		routine.set_away(npc.citizen_id, gone)
	npc.busy_by = null
	npc.held = false
	if not _pool.has(npc):
		_park(npc)


## Pessoa criada para uma cena (chamado, apoio), fora da lotação da rua. Devolver com dismiss() ou
## deixar seguir pela cidade com reattach().
func borrow(appearance: Dictionary, district: String) -> NPC:
	var n := _acquire(appearance, district)
	guests.append(n)
	return n


## A pessoa foge correndo pela rede de calçadas, para longe de `from`, e some quando ninguém estiver
## vendo. Enquanto corre, não atende ninguém.
func run_off(npc: NPC, from: Vector3) -> void:
	detach(npc)
	npc.held = false
	npc.busy_by = self
	npc.rig.look_target = null
	npc.set_pose("idle")
	_running.append(npc)
	_run_on(npc, from)


func _run_on(npc: NPC, from: Vector3) -> void:
	var g := layout.ped
	var a := _reachable_node(npc.global_position)
	var away := npc.global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3.RIGHT
	for i in 10:
		var q := npc.global_position + away.rotated(Vector3.UP, _rng.randf_range(-0.8, 0.8)) * _rng.randf_range(70.0, 150.0)
		q.y = layout.surface_height(q.x, q.z)
		var b := g.nearest(q, 40.0)
		if a < 0 or b < 0:
			continue
		var path := g.find_path(a, b)
		if path.size() > 2:
			npc.walk_path(path, false, 4.6)
			npc.set_current_speed(4.0)
			return


func _step_running(center: Vector3) -> void:
	for i in range(_running.size() - 1, -1, -1):
		var n := _running[i]
		if n.busy_by != self or not n.visible:
			_running.remove_at(i)
			continue
		var d := n.global_position.distance_to(center)
		if d > 95.0 or (d > 22.0 and not _in_view(n.global_position)):
			_running.remove_at(i)
			dismiss(n, true)
		elif not n.is_walking():
			_run_on(n, center)


func npc_prompt(_n: NPC) -> String:
	return ""


## Manda andar pela calçada mais próxima (sem rota por perto, fica onde está).
func send_walking(npc: NPC, speed: float = 1.35) -> void:
	var best := -1
	var best_d := INF
	for i in route_samples_near(npc.global_position, 60.0):
		var d := (_routes[i]["pos"] as Vector3).distance_squared_to(npc.global_position)
		if d < best_d:
			best_d = d
			best = i
	npc.set_pose("idle")
	if best < 0:
		return
	var r: Dictionary = _routes[best]
	var loop: Dictionary = layout.walk_loops[int(r["loop"])]
	var half := float(r["width"]) * 0.5
	npc.follow_route(loop["points"], bool(loop.get("closed", false)), int(r["next"]), 1, speed, loop["sides"],
		clampf((npc.global_position - (r["pos"] as Vector3)).dot(r["side"]), -half, half))
	npc.route_loop = int(r["loop"])


## Devolve o NPC ao pool (escondido, sem física).
func _park(npc: NPC) -> void:
	release_spot(npc)
	if npc.seating != null:
		npc.stand_free()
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
			if n.is_busy() or n.is_noticing():
				continue
			if n.global_position.distance_to(sp) > SIREN_RANGE:
				continue
			var key := n.get_instance_id()
			if now - int(_noticed.get(key, -100000)) < 12000:
				continue
			_noticed[key] = now
			n.notice(sp, _rng.randf_range(1.8, 3.5))


## O que a pessoa comenta: coisas do bairro, da hora e do tempo. Quem está de serviço fala do trabalho.
func _bark_lines(district: String, trade: String = "") -> Array[String]:
	if trade != "":
		return Trades.lines(trade)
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
			if not (GameState.off_duty and str(line).contains(TO_POLICE)):
				out.append(str(line))
	return out


## Ventura vestiu ou tirou a farda: quem não o conhece passa a comentar outras coisas.
func refresh_remarks() -> void:
	for n: NPC in active + (routine.npcs() if routine != null else [] as Array[NPC]):
		n.barks = _bark_lines(n.district, String(n.rig.appearance.get("trade", "")))


func _update_umbrella(npc: NPC, walker: bool) -> void:
	var raining := weather != null and weather.rain > 0.25
	var want := raining and walker and _rng.randf() < 0.7 and npc.rig.pose != "carry"      # com os braços ocupados, não
	npc.set_umbrella(want, UMBRELLA_COLORS[_rng.randi() % UMBRELLA_COLORS.size()])


## Abre ou fecha o guarda-chuva de quem começou ou parou de andar.
func refresh_umbrella(npc: NPC) -> void:
	_update_umbrella(npc, npc.is_walking())


func _refresh_umbrellas() -> void:
	for n in active:
		_update_umbrella(n, n.is_walking())
	if routine != null:
		for n in routine.npcs():
			_update_umbrella(n, n.is_walking())
	if far != null:
		far.refresh_umbrellas(is_raining())
