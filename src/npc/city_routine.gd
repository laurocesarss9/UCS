class_name CityRoutine
extends RefCounted
## Põe na rua, como NPC, os moradores (Citizens) que pela agenda estão perto do jogador: quem está
## a caminho aparece no ponto certo do trajeto e segue andando; quem está num lugar visível
## (balcão, mesa do bar, banco da praça, ponto de ônibus) fica lá com a pose do lugar. Ao chegar a
## uma porta (casa, trabalho, ônibus) ou ao ficar longe demais, o NPC volta para o pool da Crowd.
##
## A Crowd chama tick() a cada 0,5 s com a lotação do momento (perfil de qualidade × hora ×
## clima): a rotina tem prioridade e a multidão de passagem completa o resto.

const SPAWN_MAX := 85.0
const SPAWN_NEAR := 14.0        # mais perto que isso, ninguém surge do nada
const VIEW_SAFE := 55.0         # além disso pode surgir mesmo dentro da visão
const DESPAWN := 105.0
const GRID := 128.0
const MAX_SPAWNS := 3           # por tique
const MAX_NEW_PATHS := 12       # caminhos novos calculados por tique (os outros esperam)
const PATH_CACHE_MAX := 800
const HURRY := 1.4              # chuva ou operação policial
const MIN_STAY := 0.08          # h de jogo (~10 s) no lugar antes de seguir, mesmo atrasado
const BACK_BY_BUS := 0.8        # h depois da volta marcada em que ainda pode descer de um ônibus
const POST_SHARE := 0.6         # parte da lotação que pode ser de gente em posto de trabalho: a feira precisa de freguês
const ROOM_FROM := 35.0         # quem cede a vez a alguém de posto está, no mínimo, a esta distância
const CLOSER := 12.0            # e um posto só toma a vez de outro se estiver tanto assim mais perto
const RELIEVED := 2.6           # quem acabou o turno sai quando quem vem render está a esta distância do posto (m)

var crowd: Crowd
var citizens: Citizens
var ped: PedGraph
## id do morador → {npc, goal (lugar), arrived, stay (h até quando fica), hurry} e, num posto de trabalho, labor (Labor)
var agents: Dictionary = {}
var stats := {"agentes": 0, "candidatos": 0, "caminhos": 0}
var away: Dictionary = {}       # moradores fora da rua por algum acontecimento (conduzidos, em cena)

var _rides: Dictionary = {}     # quem já subiu no ônibus → hora em que a agenda também o dá por embarcado
var _returns: Dictionary = {}   # ponto de ônibus → [[hora da volta, morador], ...]
var _grid: Dictionary = {}      # Vector2i → PackedInt32Array (moradores cuja área toca a célula)
var _workers: Dictionary = {}   # o mesmo, só com quem trabalha num posto à vista
var _crews: Dictionary = {}     # posto (lugar) → PackedInt32Array de quem trabalha nele, um por turno
var _paths: Dictionary = {}     # Vector2i(nó menor, nó maior) → PackedVector3Array
var _new_paths := 0
var _asked := 0                 # malhas pedidas neste tique
var _hour := 12.0


func setup(c: Crowd, cit: Citizens) -> void:
	crowd = c
	citizens = cit
	ped = cit.ped
	for p: Dictionary in cit.people:
		var r: Rect2 = (p.bbox as Rect2).grow(SPAWN_MAX + 30.0)
		var k0 := Vector2i(floori(r.position.x / GRID), floori(r.position.y / GRID))
		var k1 := Vector2i(floori(r.end.x / GRID), floori(r.end.y / GRID))
		for x in range(k0.x, k1.x + 1):
			for z in range(k0.y, k1.y + 1):
				var k := Vector2i(x, z)
				var arr: PackedInt32Array = _grid.get(k, PackedInt32Array())
				arr.append(int(p.id))
				_grid[k] = arr
				if p.has("trade"):
					_workers[k] = _workers.get(k, PackedInt32Array()) + PackedInt32Array([int(p.id)])
		if p.has("trade"):
			_crews[int(p.job)] = _crews.get(int(p.job), PackedInt32Array()) + PackedInt32Array([int(p.id)])
		for seg: Array in p.plan:
			if cit.is_away(seg):
				var stop := int(cit.places[int(seg[3])].stop)
				if not _returns.has(stop):
					_returns[stop] = []
				(_returns[stop] as Array).append([float(seg[1]), int(p.id)])


## Um tique. `budget`: quantos moradores podem estar materializados agora. Devolve quantos estão.
func tick(center: Vector3, h: float, rain: bool, alerts: Dictionary, budget: int) -> int:
	_new_paths = 0
	_hour = h
	for cid: int in _rides.keys():
		var left := float(_rides[cid]) - Citizens._unwrap(h)
		if left < 0.0 or left > 4.0:
			_rides.erase(cid)
	_update_agents(center, h, rain, alerts, budget)
	_spawn(center, h, rain, alerts, budget)
	stats.agentes = agents.size()
	return agents.size()


## Libera todos (troca de cena, teletransporte).
func clear() -> void:
	for cid: int in agents.keys():
		_release(cid)


## Tira o morador da rua por um acontecimento (ou libera). O NPC dele, se houver, sai da rotina.
func set_away(cid: int, on: bool) -> void:
	if on:
		away[cid] = true
		_down_tools(cid)
		agents.erase(cid)
	else:
		away.erase(cid)


## O morador volta à rotina a partir de onde está: segue para onde deveria estar agora.
func take_back(npc: NPC) -> void:
	var cid := npc.citizen_id
	away.erase(cid)
	var p: Dictionary = citizens.people[cid]
	agents[cid] = {"npc": npc, "goal": int(p.home), "arrived": false, "stay": 0.0, "hurry": false}
	npc.set_pose("idle")
	var to := citizens.target_place(p, _hour)
	if int(citizens.places[to].stop) >= 0 and citizens.bus_trip_at(p, _hour) == Vector2.ZERO:
		to = int(p.home)         # acabou de voltar de ônibus: já pode ir para casa
	_go(cid, to, false)


## Lugar para onde o morador está indo ou onde está (−1 se não estiver na rua).
func goal_of(cid: int) -> int:
	return int(agents[cid].goal) if agents.has(cid) else -1


# ------------------------------------------------------------------ de ônibus (BusBoarding)

## Ponto em que o morador espera um ônibus agora, ou −1. Quem acabou de voltar não está esperando.
func stop_of(cid: int) -> int:
	if not agents.has(cid) or not agents[cid].arrived:
		return -1
	var stop := int(citizens.places[int(agents[cid].goal)].stop)
	return stop if stop >= 0 and citizens.bus_trip_at(citizens.people[cid], _hour) != Vector2.ZERO else -1


## Subiu: não aparece mais no ponto, mesmo que pela agenda ainda fosse esperar um pouco.
func board(cid: int) -> void:
	agents.erase(cid)
	_rides[cid] = citizens.bus_trip_at(citizens.people[cid], _hour).x


## Quem pela agenda voltou há pouco por este ponto e ninguém viu: pode descer do ônibus que chega.
func back_at_stop(stop: int) -> Array[int]:
	var out: Array[int] = []
	var hh := Citizens._unwrap(_hour)
	for r: Array in _returns.get(stop, []):
		var cid := int(r[1])
		if hh >= float(r[0]) and hh < float(r[0]) + BACK_BY_BUS and not agents.has(cid) and not away.has(cid):
			out.append(cid)
	return out


## Desce do ônibus em `pos`; quem chamou leva a pessoa até a calçada e a devolve com Crowd.reattach(). Nulo se ela já
## apareceu por outro caminho.
func alight(cid: int, pos: Vector3, yaw: float) -> NPC:
	if agents.has(cid) or away.has(cid):
		return null
	var npc := _embody(cid, pos, yaw)
	agents[cid] = {"npc": npc, "goal": int(citizens.people[cid].home), "arrived": false, "stay": 0.0, "hurry": false}
	return npc


func look_of(cid: int) -> Dictionary:
	return _appearance(citizens.people[cid])


func agent_npc(cid: int) -> NPC:
	return agents[cid].npc if agents.has(cid) else null


func npcs() -> Array[NPC]:
	var out: Array[NPC] = []
	for a: Dictionary in agents.values():
		out.append(a.npc)
	return out


# ------------------------------------------------------------------ quem já está na rua

func _update_agents(center: Vector3, h: float, rain: bool, alerts: Dictionary, budget: int) -> void:
	var over := agents.size() - budget
	for cid: int in agents.keys():
		var a: Dictionary = agents[cid]
		var npc: NPC = a.npc
		if npc.is_busy():
			continue
		var pos := npc.global_position
		var d := pos.distance_to(center)
		var seen := crowd._in_view(pos)
		if d > DESPAWN or (over > 0 and d > 45.0 and not seen):
			_release(cid)
			over -= 1
			continue
		var p: Dictionary = citizens.people[cid]
		var walking := npc.is_walking()
		if not a.arrived and not walking:
			a.arrived = true
			a.stay = Citizens._unwrap(h) + MIN_STAY
			if citizens.places[int(a.goal)].hidden:
				_release(cid)   # entrou em casa, no trabalho, no ônibus
				continue
		var st := citizens.state_at(p, h, rain, alerts)
		var goal_place: Dictionary = citizens.places[int(a.goal)]
		if a.arrived and int(goal_place.post) >= 0 and _waits_relief(cid, int(a.goal), h, rain, alerts):
			_work(a, goal_place)
			continue
		if not st.is_empty() and not goal_place.hidden and alerts.has(goal_place.district):
			# atrasado, ainda indo para um lugar que agora está em operação policial
			_go(cid, int(st.place), true)
			continue
		if st.is_empty():
			# pela agenda não está na rua (chegou a hora de entrar, chuva, operação policial)
			if goal_place.hidden:
				continue   # já está indo para uma porta
			if not seen and d > 30.0:
				_release(cid)
				continue
			var at_stop := int(goal_place.stop) >= 0
			if at_stop and a.arrived and not alerts.has(goal_place.district) and stop_of(cid) >= 0:
				continue   # o ônibus atrasou: ninguém some do ponto à vista
			var urgent: bool = rain or alerts.has(p.district) or alerts.has(goal_place.district)
			if a.arrived and not urgent and Citizens._unwrap(h) < float(a.stay):
				continue
			var tp := citizens.target_place(p, h)
			_go(cid, tp if citizens.places[tp].hidden and not at_stop else int(p.home), urgent)
			continue
		var want := int(st.place)
		if want == int(a.goal):
			if a.arrived and int(goal_place.post) >= 0:
				_work(a, goal_place)
			continue
		if walking:
			continue
		if Citizens._unwrap(h) < float(a.stay):
			continue
		_go(cid, want, false)


## Quem acabou o turno não larga o posto enquanto não chega quem vem render.
func _waits_relief(cid: int, place: int, h: float, rain: bool, alerts: Dictionary) -> bool:
	for other: int in _crews[place]:
		if other == cid or away.has(other):
			continue
		var st := citizens.state_at(citizens.people[other], h, rain, alerts)
		if st.is_empty() or int(st.place) != place or int(st.kind) != Citizens.EM:
			continue
		return not agents.has(other) or (agents[other].npc as NPC).global_position.distance_to(citizens.places[place].pos) > RELIEVED
	return false


## Quem está no posto trabalha.
func _work(a: Dictionary, place: Dictionary) -> void:
	if not a.has("labor"):
		a.labor = Labor.new(a.npc, citizens.layout.work_posts[int(place.post)])
	(a.labor as Labor).tick(Crowd.TICK)


func _down_tools(cid: int) -> void:
	if agents.has(cid) and agents[cid].has("labor"):
		(agents[cid].labor as Labor).stop()
		agents[cid].erase("labor")


func _go(cid: int, dest: int, hurry: bool) -> void:
	_down_tools(cid)
	var a: Dictionary = agents[cid]
	var npc: NPC = a.npc
	var pts := PackedVector3Array()
	if a.arrived:
		pts = _full_path(cid, int(a.goal), dest)
	else:
		# no meio do caminho: do ponto da rede mais próximo
		var here := npc.global_position
		var n0 := ped.nearest(here, 30.0)
		var place: Dictionary = citizens.places[dest]
		pts.append(here)
		if n0 >= 0:
			pts.append_array(PedGraph.offset_path(_graph_path(n0, int(place.node)), _lane(cid)))
		if (place.route as PackedVector3Array).is_empty():
			pts.append(place.pos)
		else:
			pts.append_array(place.route)
	crowd.release_spot(npc)
	a.goal = dest
	a.arrived = false
	a.hurry = hurry
	_walk(cid, pts)


## Começa a andar pelos pontos até o lugar `a.goal` (pose e direção do lugar na chegada). Quem
## vai para um banco já o reserva na saída, para a multidão de passagem não sentar lá.
func _walk(cid: int, pts: PackedVector3Array) -> void:
	var a: Dictionary = agents[cid]
	var npc: NPC = a.npc
	var place: Dictionary = citizens.places[int(a.goal)]
	var pose := ""
	var yaw := NAN
	if not place.hidden:
		var slot := _slot_for(int(a.goal), cid)
		pose = String(place.pose)
		yaw = float(place.yaw)
		# banco ocupado por alguém da multidão de passagem: ele sai (se ninguém estiver vendo)
		# ou o morador fica do lado
		var si := int(place.spot)
		if si >= 0 and slot == 0:
			if crowd.free_spot(si):
				crowd.claim_spot(si, npc)
			else:
				slot = 1
		if slot > 0 and not pts.is_empty():
			pts[pts.size() - 1] = _slot_pos(place, slot)
			if pose.begins_with("sit"):
				pose = "idle"
	var speed := _speed(cid) * (HURRY if a.hurry else 1.0)
	npc.walk_path(pts, false, speed, pose, yaw)
	crowd._update_umbrella(npc, true)


# ------------------------------------------------------------------ quem pode aparecer

## Com a lotação cheia, só quem está num posto de trabalho, ou a caminho de um, ainda entra, no lugar de alguém que
## ninguém está vendo.
func _spawn(center: Vector3, h: float, rain: bool, alerts: Dictionary, budget: int) -> void:
	var cell := Vector2i(floori(center.x / GRID), floori(center.z / GRID))
	var ids: PackedInt32Array = (_grid if agents.size() < budget else _workers).get(cell, PackedInt32Array())
	if ids.is_empty() or budget <= 0:
		return
	var cands: Array = []
	var c2 := Vector2(center.x, center.z)
	for cid in ids:
		if agents.has(cid) or away.has(cid) or _rides.has(cid):
			continue
		var p: Dictionary = citizens.people[cid]
		var st := citizens.state_at(p, h, rain, alerts)
		if st.is_empty():
			continue
		var place: Dictionary = citizens.places[int(st.place)]
		var q: Vector3 = place.pos
		var d := 0.0
		if int(st.kind) == Citizens.EM:
			d = q.distance_to(center)
		else:
			# o caminho fica (mais ou menos) no retângulo entre a origem e o destino
			var f: Vector3 = citizens.places[int(st.from)].pos
			var r := Rect2(Vector2(f.x, f.z), Vector2.ZERO).expand(Vector2(q.x, q.z)).grow(20.0)
			if not r.grow(SPAWN_MAX).has_point(c2):
				continue
			d = f.lerp(q, float(st.f)).distance_to(center)
		if d > SPAWN_MAX * 2.5:
			continue
		cands.append([d, cid, st])
	stats.candidatos = cands.size()
	cands.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var spawned := 0
	_asked = 0
	for c: Array in cands:
		if spawned + _asked >= MAX_SPAWNS:
			break
		var place := int(c[2].place)
		var to_post := _is_post(place)
		var keeper := _keeper(place) if to_post else -1
		var gives_way := -1
		if keeper >= 0 and int(c[2].kind) == Citizens.EM:
			# o turno virou longe da vista: um sai e o outro já está lá
			if _is_seen(agents[keeper].npc, center):
				continue
			gives_way = keeper
		elif agents.size() >= budget or (to_post and keeper < 0 and _on_posts() >= ceili(budget * POST_SHARE)):
			gives_way = _who_gives_way(center, float(c[0]), keeper < 0 and _on_posts() >= ceili(budget * POST_SHARE)) if to_post else -1
			if gives_way < 0:
				continue
		if _try_spawn(int(c[1]), c[2], center):
			spawned += 1
			if gives_way >= 0:
				_release(gives_way)


func _is_post(place: int) -> bool:
	return int(citizens.places[place].post) >= 0


## Quem está no posto agora, dentro ou fora da hora dele (−1: ninguém).
func _keeper(place: int) -> int:
	for cid: int in agents:
		if int(agents[cid].goal) == place and agents[cid].arrived:
			return cid
	return -1


func _is_seen(npc: NPC, center: Vector3) -> bool:
	return npc.global_position.distance_to(center) < VIEW_SAFE and crowd._in_view(npc.global_position)


## Quantos postos têm gente, ou alguém a caminho.
func _on_posts() -> int:
	var posts := {}
	for cid: int in agents:
		if _is_post(int(agents[cid].goal)):
			posts[int(agents[cid].goal)] = true
	return posts.size()


## Quem sai da rua para alguém aparecer num posto a `d` metros: o mais longe entre os que andam por aí ou, com postos
## demais (`crowded`), o do posto mais longe. Ninguém some à vista. −1 se não há quem.
func _who_gives_way(center: Vector3, d: float, crowded: bool) -> int:
	var best := -1
	var far := d + CLOSER if crowded else ROOM_FROM
	for cid: int in agents:
		var a: Dictionary = agents[cid]
		var npc: NPC = a.npc
		if _is_post(int(a.goal)) != crowded or npc.is_busy() or (not crowded and not npc.is_walking()):
			continue
		var away := npc.global_position.distance_to(center)
		if away > far and not crowd._in_view(npc.global_position):
			best = cid
			far = away
	return best


func _try_spawn(cid: int, st: Dictionary, center: Vector3) -> bool:
	var p: Dictionary = citizens.people[cid]
	var dest := int(st.place)
	var place: Dictionary = citizens.places[dest]
	var pos: Vector3
	var yaw: float
	var pts := PackedVector3Array()
	var slot := 0
	if int(st.kind) == Citizens.EM:
		slot = _slot_for(dest, cid)
		pos = _slot_pos(place, slot)
		yaw = float(place.yaw)
	else:
		var from: Dictionary = citizens.places[int(st.from)]
		if not _has_path(int(from.node), int(place.node)) and _new_paths >= MAX_NEW_PATHS:
			return false
		pts = _cut(_full_path(cid, int(st.from), dest), float(st.f))
		if pts.size() < 2:
			return false
		pos = pts[0]
		var dir := pts[1] - pts[0]
		dir.y = 0.0
		yaw = CityLayout.yaw_from_dir(dir) if dir.length() > 0.01 else float(place.yaw)
	var d := pos.distance_to(center)
	if d > SPAWN_MAX or absf(pos.y - center.y) > 30.0:
		return false
	if d < VIEW_SAFE and (d < SPAWN_NEAR or crowd._in_view(pos)):
		return false
	if int(place.spot) >= 0 and int(st.kind) == Citizens.EM and not crowd.free_spot(int(place.spot)):
		return false
	var look := _appearance(p)
	if not HumanoidMesh.request(look) and not crowd._warm_now:
		_asked += 1
		return false          # a malha fica pronta numa thread; a pessoa entra no próximo tique
	var npc := _embody(cid, pos, yaw)
	var a := {"npc": npc, "goal": dest, "arrived": int(st.kind) == Citizens.EM, "stay": 0.0, "hurry": false}
	agents[cid] = a
	if int(st.kind) == Citizens.EM:
		var pose := String(place.pose)
		npc.set_pose("idle" if slot > 0 and pose.begins_with("sit") else pose)
		a.stay = Citizens._unwrap(_hour) + MIN_STAY
		if int(place.spot) >= 0:
			crowd.claim_spot(int(place.spot), npc)
		crowd._update_umbrella(npc, false)
	else:
		npc.set_pose("idle")
		_walk(cid, pts)
	return true


## O corpo do morador, no lugar dado.
func _embody(cid: int, pos: Vector3, yaw: float) -> NPC:
	var p: Dictionary = citizens.people[cid]
	var npc := crowd._acquire(_appearance(p), String(p.group))
	npc.citizen_id = cid
	npc.person_seed = int(p.seed)
	npc.place(pos, yaw, false)
	return npc


func _release(cid: int) -> void:
	_down_tools(cid)
	var a: Dictionary = agents[cid]
	agents.erase(cid)
	crowd._park(a.npc)


# ------------------------------------------------------------------ caminhos

## Do lugar `a` ao lugar `b`: sai pela rota interna de `a` (de trás para a frente), segue a rede
## de calçadas (na faixa do morador) e entra pela rota interna de `b`.
func _full_path(cid: int, a: int, b: int) -> PackedVector3Array:
	var pa: Dictionary = citizens.places[a]
	var pb: Dictionary = citizens.places[b]
	var out := PackedVector3Array()
	var ra: PackedVector3Array = pa.route
	if ra.is_empty():
		out.append(pa.pos)
	else:
		for i in range(ra.size() - 1, -1, -1):
			out.append(ra[i])
	out.append_array(PedGraph.offset_path(_graph_path(int(pa.node), int(pb.node)), _lane(cid)))
	var rb: PackedVector3Array = pb.route
	if rb.is_empty():
		out.append(pb.pos)
	else:
		out.append_array(rb)
	return out


func _has_path(a: int, b: int) -> bool:
	return a == b or _paths.has(Vector2i(mini(a, b), maxi(a, b)))


func _graph_path(a: int, b: int) -> PackedVector3Array:
	if a < 0 or b < 0:
		return PackedVector3Array()
	if a == b:
		return PackedVector3Array([ped.position(a)])
	var key := Vector2i(mini(a, b), maxi(a, b))
	var pts: PackedVector3Array
	if _paths.has(key):
		pts = _paths[key]
	else:
		_new_paths += 1
		if _paths.size() >= PATH_CACHE_MAX:
			_paths.clear()
		pts = ped.find_path(key.x, key.y)
		_paths[key] = pts
		stats.caminhos = int(stats.caminhos) + 1
	if a > b:
		pts = pts.duplicate()
		pts.reverse()
	return pts


## O resto do caminho a partir da fração `f` do comprimento.
static func _cut(pts: PackedVector3Array, f: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	if pts.size() < 2:
		return pts
	var s := PedGraph.length_of(pts) * clampf(f, 0.0, 1.0)
	for i in range(1, pts.size()):
		var seg := pts[i - 1].distance_to(pts[i])
		if s <= seg:
			out.append(pts[i - 1].lerp(pts[i], s / seg if seg > 0.0001 else 1.0))
			for j in range(i, pts.size()):
				out.append(pts[j])
			return out
		s -= seg
	out.append(pts[pts.size() - 1])
	out.append(pts[pts.size() - 1])
	return out


# ------------------------------------------------------------------ detalhes de cada morador

## Quantos outros moradores já estão (ou estão indo) para o mesmo lugar: o segundo fica ao lado. Num posto, um rende o outro.
func _slot_for(place: int, cid: int) -> int:
	if _is_post(place):
		return 0
	var n := 0
	for other: int in agents:
		if other != cid and int(agents[other].goal) == place:
			n += 1
	return n


static func _slot_pos(place: Dictionary, slot: int) -> Vector3:
	var pos: Vector3 = place.pos
	if slot <= 0:
		return pos
	var yaw := float(place.yaw)
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var k := float((slot + 1) / 2)
	return pos + right * 0.75 * k * (1.0 if slot % 2 == 1 else -1.0)


func _hash01(cid: int, salt: int) -> float:
	var p: Dictionary = citizens.people[cid]
	return float(hash(int(p.seed) + salt) % 10000) / 10000.0


func _lane(cid: int) -> float:
	return 0.25 + 0.35 * _hash01(cid, 17)


func _speed(cid: int) -> float:
	return Citizens.WALK_SPEED * (0.88 + 0.24 * _hash01(cid, 29))


func _appearance(p: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p.seed)
	var a := Appearance.random(rng, String(p.group))
	return Trades.dress(a, String(p.trade), int(p.seed)) if p.has("trade") else a
