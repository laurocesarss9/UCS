class_name SupportUnit
extends Node3D
## Viatura de apoio: vem pela rua com o giroflex ligado, para perto de quem chamou, um policial
## desce, recebe quem vai ser levado e a viatura vai embora. No morro, onde não entra carro, ela
## espera na boca da comunidade (a saída mais próxima pela rede de pedestres). Também serve de
## ambulância (kind "ambulancia"), com um socorrista que vai até o paciente (`attend`).
##
## O trajeto é uma reta ao longo da via (dirigir de verdade é da Fase 4): começa o mais longe que a
## rua permitir, de preferência fora da vista.

const GROUP := "apoio"                 # todas as viaturas em serviço (PoliceDirector.reset() as remove)

signal ready_to_receive()
signal handed_over(npc: NPC)
signal left()

enum Phase { WAITING, COMING, ON_SCENE, BOARDING, LEAVING }

const SPEED := 10.0
const BRAKE := 4.2
const MAX_RUN := 95.0
const MIN_RUN := 24.0
const RECEIVE_RANGE := 5.0
const DELAY := 5.0
const UNSEEN := 90.0                   # a esta distância e fora da vista, quem está a pé chega na hora
const ASK_AFTER := 2.5                 # presa atrás de alguém: pede passagem depois disto (s)
const ASK_EVERY := 8.0                 # e de novo a cada tanto
const CHOICES := 8                     # quantas ruas em volta compara antes de escolher onde parar
const ENTRANCE := 16.0                 # quanto se aceita andar a mais por uma chegada melhor da viatura (m)
const FAR_WALK := 14.0                 # além disso, a pé vai pela calçada em vez de reto

var kind := "viatura"
var delay := DELAY                     # segundos entre o pedido e a viatura aparecer na rua
var attend: Variant = null             # NPC ou ponto até onde vai quem desce (senão, espera na calçada)
var walk: WalkGrid = null              # malha do lugar (um pátio murado): caminho a pé até a pessoa
var layout: CityLayout
var crowd: Crowd
var phase := Phase.WAITING
var stop_point := Vector3.ZERO         # onde a viatura para
var street := ""
var vehicle: ParkedVehicle
var officer: NPC
var officer_name := "Sd. Amaral"
var officer_gender := "m"
## () -> Dictionary {npc, prompt} da pessoa a entregar agora (vazio se não houver ninguém perto)
var delivery: Callable
signal delivery_requested()

var _dir := Vector3.FORWARD
var _s := 0.0                          # metros até o ponto de parada
var _v := 0.0
var _timer := DELAY
var _wait_t := 0.0                     # há quanto tempo alguém está na frente
var _passengers: Array[Dictionary] = []  # {npc, path, i, wait}: quem está indo para a porta de trás
var _side := Vector3.RIGHT             # lado da calçada
var _walk_i := 0
var _officer_path := PackedVector3Array()
var _stuck := 0.0                  # segundos parada por causa de alguém na pista
var _walk_t := 0.0                 # tempo que o policial ainda tem para chegar (depois, dá-se por chegado)
var _engine: AudioStreamPlayer3D


## Escolhe a rua e o ponto de parada perto de `near`. Devolve falso se não houver rua.
func request(p_layout: CityLayout, p_crowd: Crowd, near: Vector3, p_kind: String = "viatura") -> bool:
	name = "Apoio"
	add_to_group(GROUP)
	kind = p_kind
	_timer = delay
	layout = p_layout
	crowd = p_crowd
	var base := near
	# no morro, a referência é a saída para o asfalto
	if layout.ped != null and not layout.is_carriageway(near.x, near.z):
		var n := layout.ped.nearest(near, 40.0)
		if n >= 0:
			var ex := layout.ped.exit_of(n)
			if float(ex[0]) >= 0.0:
				base = ex[1]
	if not _choose_stop(base):
		return false
	var list: Array = PoliceText.node("apoio/socorristas" if kind == "ambulancia" else "apoio/oficiais")
	var o: Dictionary = list[randi() % list.size()]
	officer_name = String(o.nome)
	officer_gender = String(o.genero)
	return true


## Compara os pontos de parada das ruas em volta, nos dois sentidos, e fica com o de menor caminhada. Em linha
## reta não serve: a rua mais próxima pode estar do outro lado do quarteirão, e a pessoa daria a volta inteira.
## Uma chegada melhor (mais pista à frente, começo fora da vista) compensa uns metros a mais a pé.
func _choose_stop(base: Vector3) -> bool:
	var q := Vector2(base.x, base.z)
	var roads: Array = []
	for rd: Dictionary in layout.roads + layout.avenue:
		var r: Rect2 = rd.rect
		if rd.kind == "segment" and maxf(r.size.x, r.size.y) >= 20.0:
			roads.append([q.distance_to(q.clamp(r.position, r.end)), rd])
	roads.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var best: Dictionary = {}
	for o: Array in roads.slice(0, CHOICES):
		if not best.is_empty() and float(o[0]) - ENTRANCE > float(best.cost):
			break          # nem em linha reta compensaria
		for stop: Dictionary in _stops(o[1], q):
			var path := _on_foot(base, _beside(stop))
			stop.cost += base.distance_to(path[0]) + PedGraph.length_of(path)
			if best.is_empty() or stop.cost < best.cost:
				best = stop
	if best.is_empty():
		return false
	street = String(best.street)
	stop_point = best.point
	_dir = best.dir
	_side = best.side
	_s = best.run
	return true


## Os pontos de parada de uma rua, na mão da direita de cada sentido. "cost" sai negativo: o quanto a chegada
## por ali é boa; com pista de menos à frente, piora (a viatura surgiria perto demais).
func _stops(rd: Dictionary, q: Vector2) -> Array[Dictionary]:
	var r: Rect2 = rd.rect
	var along_x := String(rd.axis) == "x"
	var out: Array[Dictionary] = []
	for sgn: float in ([rd.oneway] if rd.has("oneway") else [1.0, -1.0]):
		var dir := Vector3(sgn, 0, 0) if along_x else Vector3(0, 0, sgn)
		var right := Vector3(-dir.z, 0, dir.x)
		var half := (r.size.y if along_x else r.size.x) * 0.5
		# ao lado dos carros parados; na avenida da orla não há, e ela encosta no meio-fio
		var lane := maxf(half - 3.5, 1.2) if half < 7.0 else half - 3.6
		if rd.has("oneway"):
			lane = half - 1.5
		var c := r.get_center()
		var p := Vector3(clampf(q.x, r.position.x + 8.0, r.end.x - 8.0), 0.0, c.y) if along_x \
			else Vector3(c.x, 0.0, clampf(q.y, r.position.y + 8.0, r.end.y - 8.0))
		p += right * lane
		var run := 0.0
		while run < MAX_RUN:
			var b := p - dir * (run + 4.0)
			if not layout.is_carriageway(b.x, b.z):
				break
			run += 4.0
		var good := 0.6 * minf(run / 60.0, 1.0) + (0.0 if crowd._in_view(p - dir * run) else 0.4)
		out.append({"street": rd.name, "point": p, "dir": dir, "side": right, "run": maxf(run, MIN_RUN),
			"cost": maxf(MIN_RUN - run, 0.0) - ENTRANCE * good})
	return out


## Onde o policial espera: na calçada, ao lado da viatura.
func meeting_point() -> Vector3:
	return _beside({"point": stop_point, "dir": _dir, "side": _side})


func _beside(stop: Dictionary) -> Vector3:
	var p: Vector3 = stop.point + stop.side * 2.6 + stop.dir * 0.4
	p.y = layout.surface_height(p.x, p.z)
	return p


func is_ready() -> bool:
	return phase == Phase.ON_SCENE


## A viatura para longe de `place` (no morro, onde não entra carro)? Quem desce vai até lá buscar.
func fetch_if_far(place: Vector3) -> void:
	if meeting_point().distance_to(place) > FAR_WALK:
		attend = place


func _physics_process(delta: float) -> void:
	match phase:
		Phase.WAITING:
			_timer -= delta
			if _timer <= 0.0:
				_spawn_vehicle()
		Phase.COMING:
			var want := minf(SPEED, sqrt(maxf(0.0, 2.0 * BRAKE * _s)) + 0.25)
			_v = move_toward(_v, 0.0, delta * 11.0) if _blocked() else minf(want, _v + delta * 6.0)
			_s = maxf(0.0, _s - _v * delta)
			vehicle.position = stop_point - _dir * _s
			_stuck = _stuck + delta if _v < 0.1 and _s > 0.02 else 0.0
			if _stuck > 2.5:
				stop_point -= _dir * _s          # há alguém parado na pista: para antes e segue a pé
				_s = 0.0
			if _s <= 0.02:
				_arrive()
		Phase.ON_SCENE:
			_walk_officer(delta)
		Phase.BOARDING:
			_walk_officer(delta)
			_board(delta)
		Phase.LEAVING:
			var stuck := _blocked()
			_v = move_toward(_v, 0.0, delta * 11.0) if stuck else move_toward(_v, SPEED, delta * 2.6)
			_ask_way(delta if stuck else -1.0)
			vehicle.position += _dir * _v * delta
			_s += _v * delta
			var p := vehicle.global_position + _dir * 4.0
			if _s > 30.0 and (_s > 140.0 or not layout.is_carriageway(p.x, p.z) or not crowd._in_view(vehicle.global_position)):
				left.emit()
				queue_free()
	if _engine != null and _engine.playing:
		_engine.pitch_scale = 0.8 + _v * 0.075


## Parada atrás de alguém: de tempos em tempos, um toque curto de sirene para pedir passagem.
func _ask_way(delta: float) -> void:
	if delta < 0.0:
		_wait_t = 0.0
		return
	var before := _wait_t
	_wait_t += delta
	if fmod(before, ASK_EVERY) < ASK_AFTER and fmod(_wait_t, ASK_EVERY) >= ASK_AFTER:
		AudioManager.play_sfx_3d("sirene_curta", vehicle.global_position, -4.0, 1.1, 60.0)


## Alguém na frente da viatura: ela freia e espera passar.
func _blocked() -> bool:
	return blocker() != null


func blocker() -> Node3D:
	var nose := vehicle.global_position + _dir * 2.3
	var reach := 2.0 + _v * _v / 16.0
	var list: Array[Node3D] = []
	list.assign(crowd.people_near(nose + _dir * reach * 0.5, reach))
	if WorldRegistry.player != null:
		list.append(WorldRegistry.player)
	for p in list:
		var d := p.global_position - nose
		var ahead := d.dot(_dir)
		if ahead > -0.6 and ahead < reach and absf(d.dot(_side)) < 1.25 and absf(d.y) < 2.0:
			return p
	return null


func _spawn_vehicle() -> void:
	phase = Phase.COMING
	_v = SPEED
	vehicle = ParkedVehicle.new()
	vehicle.setup({"id": "", "kind": kind, "pos": stop_point - _dir * _s, "yaw": CityLayout.yaw_from_dir(_dir),
		"color": Color(0.95, 0.95, 0.95), "seed": 5.0})
	add_child(vehicle)
	vehicle.set_siren(true)
	_engine = AudioStreamPlayer3D.new()
	_engine.stream = AudioManager.get_stream("motor_viatura", true)
	_engine.bus = "SFX"
	_engine.unit_size = 5.0
	_engine.max_distance = 70.0
	_engine.position = Vector3(0, 0.8, -1.4)
	vehicle.add_child(_engine)
	if _engine.stream != null:
		_engine.play()
	AudioManager.play_sfx_3d("sirene_curta", stop_point - _dir * minf(_s, 30.0), 2.0, 1.0, 140.0)


## Farda do Grupamento para quem vem ajudar; o rosto e a pele são sorteados.
static func officer_look(gender: String) -> Dictionary:
	return {
		"skin": Appearance.SKIN_TONES[randi() % Appearance.SKIN_TONES.size()], "hair": "bun" if gender == "f" else "buzz",
		"hair_color": Appearance.HAIR_COLORS[randi() % 4], "outfit": "tactical", "top": "#4B525B", "bottom": "#454B53",
		"shoes": "#141414", "height": 0.96 if gender == "f" else 1.0, "extras": ["vest", "belt", "radio", "cap"],
	}


func _arrive() -> void:
	phase = Phase.ON_SCENE
	_engine.stop()
	AudioManager.play_sfx_3d("carro_porta", vehicle.global_position, -2.0)
	var look := officer_look(officer_gender)
	if kind == "ambulancia":
		look.merge({"outfit": "hoodie", "top": "#C8401E", "bottom": "#23395B", "extras": ["belt", "radio"]}, true)
	var a := Appearance.from_dict(look)
	officer = crowd.borrow(a, "princesa")
	officer.take_over(self)
	officer.display_name = officer_name
	# desce pelo lado do motorista (a pista) e dá a volta pela frente do carro
	var door := stop_point - _side * 1.35 + _dir * 0.3
	officer.place(door, CityLayout.yaw_from_dir(_dir), false)
	officer.rig.pose = "idle"
	_officer_path = PackedVector3Array([stop_point - _side * 1.3 + _dir * 2.9, stop_point + _side * 1.3 + _dir * 2.9, meeting_point()])
	if attend != null:
		var to := _attend_point()
		var back := meeting_point() - to
		back.y = 0.0
		_officer_path.append_array(_on_foot(meeting_point(), to + back.normalized() * minf(0.85, back.length())))
	_walk_i = 0
	_walk_t = 10.0 + PedGraph.length_of(_officer_path) / 1.1


func _attend_point() -> Vector3:
	return (attend as Node3D).global_position if attend is Node3D else attend


## Caminho a pé entre dois pontos: reto quando é perto; senão, pela calçada.
func _on_foot(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	if walk != null and walk.contains(from) and walk.contains(to):
		out = walk.path(from, to)
		if not out.is_empty():
			out.append(to)
			return out
	if layout.ped != null and from.distance_to(to) > FAR_WALK:
		return layout.ped.route(from, to)
	out.append(to)
	return out


func _walk_officer(delta: float) -> void:
	if officer == null or _walk_i >= _officer_path.size():
		return
	# quem foi buscar alguém volta no passo da pessoa; o socorrista, indo atender, tem pressa
	var speed := 1.7
	if attend != null and not _passengers.is_empty():
		speed = 1.05 if kind == "ambulancia" else 1.2
	elif kind == "ambulancia":
		speed = 2.6
	_walk_t = _walk_t - delta if not _unseen() else 0.0
	if phase == Phase.ON_SCENE and _walk_t <= 0.0:
		_walk_i = _officer_path.size() - 1        # algo no caminho: chegou o mais perto que deu
	if officer.drive(_officer_path[_walk_i], speed, delta) < 0.12 or phase == Phase.ON_SCENE and _walk_t <= 0.0:
		_walk_i += 1
		if _walk_i >= _officer_path.size() and phase == Phase.ON_SCENE:
			officer.rig.pose = "idle"
			if attend != null:
				officer.face_point(_attend_point())
			elif WorldRegistry.player != null:
				officer.face_point(WorldRegistry.player.global_position)
			ready_to_receive.emit()


# ------------------------------------------------------------------ entrega

func npc_prompt(_n: NPC) -> String:
	if phase != Phase.ON_SCENE or _walk_i < _officer_path.size() or not delivery.is_valid():
		return ""
	return String((delivery.call() as Dictionary).get("prompt", ""))


func npc_interacted(_n: NPC, _by: Node) -> void:
	if npc_prompt(officer) != "":
		delivery_requested.emit()


## A pessoa conduzida entra na viatura, o policial volta ao volante e vão embora.
func take(npc: NPC) -> void:
	take_all([npc])


func take_all(list: Array[NPC]) -> void:
	var longest := 0.0
	for i in list.size():
		var n := list[i]
		n.take_over(self)
		n.rig.look_target = null
		var seated := n.is_seated()
		n.stand_up()
		var door := stop_point + _side * 1.15 - _dir * (0.7 if i == 0 else 1.5)
		door.y = layout.surface_height(door.x, door.z)
		var path := _on_foot(n.global_position, door)
		longest = maxf(longest, n.global_position.distance_to(path[0]) + PedGraph.length_of(path))
		_passengers.append({"npc": n, "path": path, "i": 0, "wait": 0.7 * i + (0.6 if seated else 0.0)})
	_go_back(longest)


## Quem desceu volta ao volante. `walk`: metros que os passageiros têm de andar.
func _go_back(walk: float = 0.0) -> void:
	phase = Phase.BOARDING
	_timer = 8.0 + walk / 0.9
	_officer_path = PackedVector3Array()
	if officer != null and officer.global_position.distance_to(meeting_point()) > 3.0:
		_officer_path.append_array(_on_foot(officer.global_position, meeting_point()))
	_officer_path.append_array(PackedVector3Array([stop_point + _side * 1.3 + _dir * 2.9, stop_point - _side * 1.3 + _dir * 2.9,
		stop_point - _side * 1.35 + _dir * 0.3]))
	_walk_i = 0


## Ainda não saiu: sai em no máximo `seconds`.
func hurry(seconds: float) -> void:
	if phase == Phase.WAITING:
		_timer = minf(_timer, seconds)


## Ninguém para levar: vai embora vazia.
func dismiss() -> void:
	if phase == Phase.WAITING:
		left.emit()
		queue_free()
	elif phase == Phase.ON_SCENE:
		_go_back(officer.global_position.distance_to(meeting_point()))
	elif phase == Phase.COMING:
		phase = Phase.LEAVING
		_s = 0.0


## Ninguém para ver: as caminhadas acabam na hora, para não segurar a rua à toa.
func _unseen() -> bool:
	return WorldRegistry.player != null and WorldRegistry.player.global_position.distance_to(stop_point) > UNSEEN \
		and not crowd._in_view(vehicle.global_position)


func _board(delta: float) -> void:
	_timer -= delta
	if _unseen():
		_timer = minf(_timer, 0.0)
	for k in range(_passengers.size() - 1, -1, -1):
		var p := _passengers[k]
		p.wait = float(p.wait) - delta
		if float(p.wait) > 0.0:
			continue
		var path: PackedVector3Array = p.path
		if (p.npc as NPC).drive(path[p.i], 1.2 if kind != "ambulancia" else 1.0, delta) < 0.12:
			p.i = int(p.i) + 1
		if int(p.i) >= path.size() or _timer <= 0.0:
			AudioManager.play_sfx_3d("carro_porta", vehicle.global_position, -2.0)
			_passengers.remove_at(k)
			crowd.dismiss(p.npc, true)
			handed_over.emit(p.npc)
	if _passengers.is_empty() and (_walk_i >= _officer_path.size() or _timer <= -4.0):
		if officer != null:
			AudioManager.play_sfx_3d("carro_porta", vehicle.global_position, -2.0, 0.95)
			crowd.dismiss(officer, false)
			officer = null
		vehicle.set_siren(false)
		if _engine.stream != null:
			_engine.play()
		phase = Phase.LEAVING
		_s = 0.0
		_v = 0.0


## Remove tudo na hora (teletransporte, fim da partida).
func remove_now() -> void:
	_send_people_away()
	left.emit()
	queue_free()


func _send_people_away() -> void:
	if officer != null and is_instance_valid(officer):
		crowd.dismiss(officer, false)
	officer = null
	for p in _passengers:
		if is_instance_valid(p.npc):
			crowd.dismiss(p.npc, true)
	_passengers.clear()


func _exit_tree() -> void:
	_send_people_away()      # a viatura some junto; os NPCs voltam ao pool
