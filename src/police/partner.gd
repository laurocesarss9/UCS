class_name Partner
extends Node
## Quem patrulha com Ventura: anda ao lado dele, senta no banco do carona, toma posição numa ocorrência, corta o caminho
## de quem foge a pé e entra num confronto como aliado. Esquecido na rua, espera; se ninguém volta, pega
## carona e aparece depois.
##
## Aqui ficam a presença e o movimento. Onde se pôr é do PartnerPost; a corrida a pé, do PartnerChase; o que ele diz, do
## PartnerTalk; e quem conduz cada ocorrência continua sendo o PoliceDirector. Serve a qualquer personagem da história: join(npc).

enum State { NONE, BASE, JOIN, WALK, WAIT, BOARD, RIDE, ALIGHT, POST, CHASE, FIGHT, LOST, LIFT, HOME }

const DIALOGUE := "parceiro"
const WALKS_OUT := "vai_embora"        # o que ele diz ao largar a patrulha (parceiro.json/desfecho)...
const GOODBYE := 45.0                  # ... e quanto espera por uma brecha para dizê-lo; sem ela, vai calado (s)
const MARKER := "parceiro"
const SIDE := -1.4                     # anda a isto de Ventura, para a direita dele (negativo: esquerda) (m)
const GAP := 0.7                       # meio passo atrás
const ELBOW := 0.95                    # mais perto que isto, parado, abre espaço
const TIGHT_GAP := 4.6                 # sem lugar ao lado (beco, escada): atrás da câmera
const PACE := 6.6                      # corre até isto para acompanhar (m/s)
const NEAR := 14.0                     # daqui, com o caminho livre, acompanha pelo rastro
const CURB := 6.5                      # na calçada, espera por Ventura se ele está na pista a esta distância
const FAR := 45.0                      # mais longe que isto, procura caminho pela calçada
const SHORT := 48.0                    # até aqui, corta caminho em vez de dar a volta pela calçada
const TIRED := 24.0                    # comenta que ficou para trás
const HURRY := 4.8                     # indo para o carro com Ventura já ao volante (m/s)
const RUN_AFTER := 4.0                 # o carro arrancou sem ele: corre atrás por tanto tempo (s)...
const LEFT := 20.0                     # ... e até esta distância (m)
const PICK_UP := 15.0                  # viatura parada a esta distância: ele vai até ela
const GIVE_UP := Vector2(110.0, 25.0)  # Ventura longe assim (m), há tanto tempo (s): pega carona
const LIFT_TIME := 30.0
const ARRIVE := Vector2(24.0, 52.0)    # e aparece a esta distância dele, fora da vista (m)
const COVERS := 5.0                    # perto assim de alguém, ajuda a segurar
const CLOSE_BY := 7.0                  # já estava perto assim quando passou a acompanhar: vem de onde está (m)
const SEAT := 1

var director: PoliceDirector
var player: Player
var npc: NPC
var first_name := ""                   # "Pacheco"
var state := State.NONE
var talk: PartnerTalk
var posts: PartnerPost
var chase: PartnerChase
var follower: TrailFollower

var _home := {}                        # onde fica na base: {pos, yaw, pose}
var _t := 0.0                          # segundos neste estado
var _path := PackedVector3Array()
var _i := 0
var _goal := Vector3.INF               # aonde esse caminho leva
var _plan_t := 0.0
var _car: Vehicle                      # a viatura em que entra ou de que desce
var _seat_t := -1.0                    # segundos desde que começou a sentar (−1: ainda não)
var _late := 0.0
var _still := 0.0
var _mic := 0.0                        # segundos que ainda fica com o rádio na mão
var _regroup := false
var _by_bike := false                  # ficou porque Ventura saiu de moto
var _wish := ""                        # o que Ventura pediu na conversa
var _leaving := false                  # largou a patrulha e vai embora assim que der...
var _gone_at := -1                     # ... quando já se tinham fechado tantos turnos: até o próximo, não volta
var _resumes := false                  # ficou na base porque Ventura está de folga: volta com ele


func setup(d: PoliceDirector) -> void:
	name = "Parceiro"
	director = d
	player = d.player
	talk = PartnerTalk.new(self)
	posts = PartnerPost.new(self)
	chase = PartnerChase.new(self)
	DialogueManager.choice_made.connect(_on_choice)
	DialogueManager.finished.connect(_on_talked)


# ------------------------------------------------------------------ quem é

## Passa a patrulhar com Ventura a partir de agora: de onde está, se já está perto, ou direto ao lado dele.
func join(n: NPC) -> void:
	leave()
	npc = n
	first_name = n.display_name.get_slice(" ", n.display_name.get_slice_count(" ") - 1)
	_home = {"pos": n.global_position, "yaw": n.rotation.y, "pose": n.home_pose}
	n.stop_walking()
	n.busy_by = self
	n.interactable.interact_priority = -1       # quem está sempre perto não pode tomar a vez dos outros
	player.add_collision_exception_with(n)
	follower = TrailFollower.new(n, player)
	follower.gap = GAP
	follower.tight_gap = TIGHT_GAP
	follower.abreast = true
	follower.max_speed = PACE
	talk.begin()
	welcome_back()
	_regroup = not n.visible or distance() > CLOSE_BY or absf(n.global_position.y - player.global_position.y) > 1.0
	if not _regroup:
		_stand_up()
	_enter(State.WALK)


## Volta a ser só um personagem no lugar dele, ou ali mesmo (`stay`), se é a história que vai cuidar dele.
func leave(stay: bool = false) -> void:
	if npc == null:
		return
	talk.stop()
	WorldRegistry.clear_marker(MARKER)
	if DialogueManager.active_id == DIALOGUE:
		DialogueManager.stop()
	if stay:
		_stand_up()
	else:
		_take_home()
	npc.interactable.interact_priority = 0
	player.remove_collision_exception_with(npc)
	if npc.busy_by == self:
		npc.busy_by = null
	npc = null
	_car = null
	_resumes = false
	state = State.NONE


func _take_home() -> void:
	_stand_up()
	npc.place(_home.pos, _home.yaw)
	npc.set_pose(_home.pose)


func _stand_up() -> void:
	if npc.seating != null:
		npc.stand_free()
	_put_radio_down()
	npc.stop_walking()
	npc.set_low(false)
	npc.rig.look_target = null
	npc.set_present(true)


## Larga a patrulha até o turno fechar: diz por quê e, acabada a ocorrência, volta a pé para a base.
func walk_out() -> void:
	_leaving = true
	_gone_at = GameState.service_total("turnos")
	talk.judge(WALKS_OUT, GOODBYE)


func welcome_back() -> void:
	_leaving = false
	_gone_at = -1


## Largou a patrulha, e o turno ainda é o mesmo?
func has_walked_out() -> bool:
	return _gone_at == GameState.service_total("turnos")


## Desfaz o que ele estiver fazendo e o põe ao lado de Ventura (teletransporte, fim de cena, partida nova).
func regroup() -> void:
	if npc != null and state not in [State.BASE, State.HOME]:
		_regroup = true


## Está com Ventura agora, a pé ou no carro?
func is_around() -> bool:
	return state in [State.JOIN, State.WALK, State.POST, State.RIDE, State.ALIGHT, State.CHASE] and distance() < 16.0


func is_riding() -> bool:
	return state == State.RIDE and player.ride != null and npc.ride == player.ride


## Está com a porta aberta, sentando: a viatura espera.
func is_sitting_down() -> bool:
	return state == State.BOARD and _seat_t >= 0.0


## Perto o bastante de alguém para ajudar a segurar?
func covers(n: NPC) -> bool:
	return state in [State.WALK, State.POST, State.JOIN, State.CHASE] and npc.global_position.distance_to(n.global_position) < COVERS


## Está de guarda aqui (junto da viatura em que alguém espera)?
func keeps(p: Vector3) -> bool:
	return state in [State.WALK, State.POST, State.JOIN] and npc.global_position.distance_to(p) < COVERS


## Na corrida, está vendo quem foge?
func sees(n: NPC) -> bool:
	return state == State.CHASE and chase.sees(n)


## Onde barra o caminho de quem foge a pé (INF: não está nessa).
func blocks_at() -> Vector3:
	return npc.global_position if state == State.CHASE else Vector3.INF


func distance() -> float:
	return npc.global_position.distance_to(player.global_position)


# ------------------------------------------------------------------ ciclo

func _enter(s: State) -> void:
	state = s
	_t = 0.0
	_plan_t = 0.0
	_still = 0.0
	_late = 0.0
	_seat_t = -1.0
	posts.last = {}
	_drop_path()
	if s in [State.WAIT, State.LOST]:
		WorldRegistry.set_marker(MARKER, npc.global_position, {"kind": "point", "label": first_name, "near": 160.0})
	else:
		WorldRegistry.clear_marker(MARKER)
	if s != State.POST and npc.seating == null and npc.busy_by == self:
		npc.rig.pose = "idle"
		npc.rig.look_target = null


func _physics_process(delta: float) -> void:
	if npc == null or not director.active:
		return
	if _regroup:
		_regroup = false
		_come_to_side()
	_t += delta
	_plan_t -= delta
	if state != State.CHASE:
		chase.rest(delta)
	talk.tick(delta)
	if npc.is_in_dialogue() and npc.seating == null:
		npc.face_point(player.global_position)
		npc.rig.look_target = player.head_position()
		return
	if state in [State.JOIN, State.WALK, State.POST, State.CHASE] and _joins_fight():
		return
	if _leaving:
		_try_to_go()
	match state:
		State.JOIN:
			_catch_up(delta)
		State.WALK:
			_walk(delta)
		State.BOARD:
			_get_in(delta)
		State.RIDE:
			_ride(delta)
		State.ALIGHT:
			_get_out()
		State.POST:
			_hold_post(delta)
		State.CHASE:
			_run_after(delta)
		State.FIGHT:
			_after_fight()
		State.LOST, State.WAIT:
			_wait_there()
		State.LIFT:
			_ride_back()
		State.HOME:
			_go_home(delta)


## Ao lado de Ventura, já, sem andar até lá.
func _come_to_side() -> void:
	_stand_up()
	npc.busy_by = self
	var b := player.global_transform.basis
	var space := npc.get_world_3d().direct_space_state
	var at := player.global_position
	for o: Vector3 in [b.x * SIDE + b.z * 0.7, -b.x * SIDE + b.z * 0.7, b.z * 1.5, b.x * SIDE * 0.7, -b.z * 1.3]:
		if WalkProbe.clear(space, player.global_position, player.global_position + o):
			at = player.global_position + o
			break
	var y: Variant = WalkProbe.ground_y(space, at)
	npc.place(Vector3(at.x, float(y) if y != null else at.y, at.z), player.rotation.y, false)
	follower.reset()
	chase.breath = 1.0
	_enter(State.WALK)


# ------------------------------------------------------------------ andar

## Segue o caminho traçado. Verdadeiro quando acabou.
func follow_way(delta: float, pace: float) -> bool:
	if not has_way():
		return true
	if npc.is_dodging():
		return false
	if npc.drive(_path[_i], pace, delta) < 0.12:
		_i += 1
	_to_ground(delta)
	return not has_way()


## Ainda há caminho pela frente?
func has_way() -> bool:
	return _i < _path.size()


func _to_ground(delta: float) -> void:
	var y: Variant = WalkProbe.ground_y(npc.get_world_3d().direct_space_state, npc.global_position)
	if y != null:
		npc.global_position.y = move_toward(npc.global_position.y, float(y), delta * 6.0)


func _drop_path() -> void:
	_path = PackedVector3Array()
	_i = 0
	_goal = Vector3.INF


## Traça como ir até `to` e diz quantos metros dá: por aqui mesmo, contornando o que houver; em volta da viatura, se o
## lugar é junto dela; ou pela calçada, dando a volta.
func find_way(to: Vector3) -> float:
	var at := npc.global_position
	_goal = to
	_i = 0
	_path = PackedVector3Array()
	if at.distance_to(to) < SHORT:
		_path = WalkProbe.way(npc.get_world_3d().direct_space_state, at, to)
	if _path.is_empty():
		var car := _car_beside(at, to)
		_path = CarSteps.around(car, at, to) if car != null else director.layout.ped.route(at, to)
	return at.distance_to(_path[0]) + PedGraph.length_of(_path)


## Um carro parado aqui do lado, e o lugar também é junto dele.
func _car_beside(at: Vector3, to: Vector3) -> Vehicle:
	for m in RoadMover.near(at, 9.0):
		var car := m.owner as Vehicle
		if car != null and to.distance_to(car.global_position) < 9.0:
			return car
	return null


## Aconteceu alguma coisa que pede por ele?
func _is_needed() -> bool:
	if director.pursuit != null:
		_enter(State.CHASE)
		chase.begin()
	elif not posts.pick().is_empty():
		_enter(State.POST)
	else:
		return false
	return true


## Vai até Ventura por onde der; perto e com o caminho livre, passa a acompanhar.
func _catch_up(delta: float) -> void:
	var car := player.ride
	if car != null and not player.is_getting_out() and not _stays():
		if car.linear_velocity.length() > 1.5:
			_stay_behind()
		else:
			board(car)
		return
	if _is_needed():
		return
	if _waits_on_curb():
		_drop_path()
		_still += delta
		_stand_by()
		return
	_still = 0.0
	var to := player.global_position
	if _plan_t <= 0.0:
		_plan_t = 0.4
		if distance() < NEAR and WalkProbe.clear(npc.get_world_3d().direct_space_state, npc.global_position, to):
			follower.reset()
			_enter(State.WALK)
			return
		if not has_way() or _goal.distance_to(to) > 3.0:
			find_way(to)
	follow_way(delta, clampf(distance() * 0.8, 2.2, 5.6))
	if _t > 40.0:                           # não achou como chegar
		_enter(State.LIFT if not _is_seen(npc.global_position) else State.JOIN)


## Ventura está parado na pista, aqui do lado (na porta da viatura): ele espera na calçada.
func _waits_on_curb() -> bool:
	var a := npc.global_position
	var b := player.global_position
	return distance() < CURB and not director.layout.is_road(a) and director.layout.is_road(b)


func _walk(delta: float) -> void:
	if player.ride != null or distance() > FAR:
		_enter(State.JOIN)
		return
	if _is_needed():
		return
	if distance() > TIRED:
		talk.say("pe/correndo", 90.0)
	# com alguém sob custódia do lado esquerdo, vai pelo direito, e só por ele
	follower.side = -SIDE if _stays() else SIDE
	follower.abreast = not _stays()
	if npc.is_dodging():
		_still = 0.0
		return
	follower.tick(delta)
	if npc.current_speed() > 0.3:
		_still = 0.0
		npc.rig.pose = "idle"
		return
	_still += delta
	if distance() < ELBOW and _still < 3.0:
		_step_aside(delta)
	_stand_by()


## Parou colado nele: abre um passo.
func _step_aside(delta: float) -> void:
	var away := npc.global_position - player.global_position
	away.y = 0.0
	if away.length() < 0.05:
		away = -player.global_transform.basis.x
	var to := npc.global_position + away.normalized() * 0.4
	if npc.fits_at(to):
		npc.drive(to, 1.2, delta, false)
		_to_ground(delta)


## Parado ao lado de Ventura: olha para onde ele olha, cruza os braços, repara na rua.
func _stand_by() -> void:
	if _still < 0.6:
		return
	if fmod(_still, 2.0) < 0.05:
		npc.face_point(npc.global_position - player.global_transform.basis.z * 6.0)
	if npc.rig.pose in ["idle", "arms_crossed"]:
		npc.rig.pose = "arms_crossed" if fmod(_still, 21.0) > 9.0 else "idle"


# ------------------------------------------------------------------ na viatura

## Há alguém sob custódia a pé: se Ventura vai buscar a viatura, ele fica com a pessoa.
func _stays() -> bool:
	return director.custody != null and not director.custody.ride.is_aboard()


## Ventura foi para o volante: ele vai para o banco do carona. Numa moto ele não sobe.
func board(car: Vehicle) -> void:
	if npc == null or _stays():
		return
	if not car.has_seat(SEAT):
		_see_off()
		return
	var near := npc.global_position.distance_to(car.global_position) < PICK_UP
	if state in [State.JOIN, State.WALK, State.POST, State.ALIGHT, State.CHASE] or state == State.LOST and near:
		var back := state == State.LOST
		if npc.seating != null and npc.ride != car:
			npc.stand_free()
		_enter(State.BOARD)
		_car = car
		if npc.seating != null:                  # ainda estava descendo: volta a sentar
			_sit()
		if back:
			talk.say("carro/voltou", 30.0, true)


## Já no banco do carona, sem andar até a porta (Driving.start_at_wheel).
func ride_in(car: Vehicle) -> void:
	if npc == null:
		return
	_regroup = false
	_stand_up()
	npc.busy_by = self
	npc.place(car.global_position, car.rotation.y, false)
	npc.sit_in(car, SEAT, true)
	_car = car
	_enter(State.RIDE)
	talk.watch.begin(car)


func _get_in(delta: float) -> void:
	if _seat_t >= 0.0:
		_seat_t += delta
		if _seat_t > Seating.MOVE + 0.08:
			_shut_door()
			var car := _car
			_enter(State.RIDE)
			talk.on_board(car)
		return
	if not is_instance_valid(_car) or _car.driver != player:
		_enter(State.JOIN)                       # Ventura mudou de ideia
		return
	var door := _car.door_point(SEAT)
	var gap := Vector2(door.x - npc.global_position.x, door.z - npc.global_position.z).length()
	var speed := _car.linear_velocity.length()
	if speed > 1.2:
		_late += delta
		if gap < 1.3 and speed < 3.0:
			_sit()
		elif _late > RUN_AFTER or gap > LEFT:
			_stay_behind()
		elif not npc.is_dodging():
			npc.drive(door, PACE, delta)
			_to_ground(delta)
			_drop_path()
		return
	if gap < 0.25:
		_sit()
		return
	if _goal.distance_to(door) > 0.4 or not has_way():
		if npc.global_position.distance_to(_car.global_position) > 9.0:
			find_way(door)
		else:
			_goal = door
			_i = 0
			_path = CarSteps.around(_car, npc.global_position, door)
	if follow_way(delta, HURRY if gap > 2.5 else 3.2) and gap < 0.6:
		_sit()


func _sit() -> void:
	_car.visual.set_door(_car.visual.door_of(SEAT), true)
	AudioManager.play_sfx_3d("carro_porta_abre", _car.door_point(SEAT), -6.0)
	npc.sit_in(_car, SEAT)
	_seat_t = 0.0


func _shut_door() -> void:
	if is_instance_valid(_car):
		_car.visual.set_door(_car.visual.door_of(SEAT), false)
		AudioManager.play_sfx_3d("carro_porta", _car.door_point(SEAT), -5.0)


func _ride(delta: float) -> void:
	if npc.ride == null:
		_enter(State.JOIN)
		return
	if player.ride == null and _car.driver != player:
		alight()                                 # Ventura saiu sem passar por Driving (cena, socorro)
		return
	if _mic > 0.0:
		_mic -= delta
		var ear := npc.ride.to_local(npc.head_position())
		npc.seating.limbs = {"mao_e": ear + Vector3(-0.15, -0.23, -0.17)}
		if _mic <= 0.0:
			_put_radio_down()
	# olha a rua, e Ventura de vez em quando, falando com ele
	var glance := talk.is_speaking() and fmod(_t, 5.0) < 2.2
	npc.rig.look_target = player.head_position() if glance else npc.ride.to_global(Vector3(0.1, 1.0, -14.0))


## Ventura dirige; quem fala no rádio é ele.
func hold_radio(seconds: float) -> void:
	_mic = seconds
	npc.rig.set_prop("radio", true, true)


func _put_radio_down() -> void:
	_mic = 0.0
	npc.rig.set_prop("radio", false, true)
	if npc.seating != null:
		npc.seating.limbs = {}


## Ventura está descendo: ele também.
func alight() -> void:
	if npc == null:
		return
	var car := npc.ride
	if car == null:
		if state == State.BOARD:
			_enter(State.JOIN)
		return
	_put_radio_down()
	talk.on_leave(car)
	_enter(State.ALIGHT)
	_car = car
	car.visual.set_door(car.visual.door_of(SEAT), true)
	AudioManager.play_sfx_3d("carro_porta_abre", car.door_point(SEAT), -6.0)
	npc.get_out(car.exit_spot(SEAT))


func _get_out() -> void:
	if npc.seating != null:
		return
	if _seat_t < 0.0:
		_seat_t = _t                             # de pé: falta fechar a porta
	elif _t - _seat_t > 0.3:
		_shut_door()
		_enter(State.JOIN)


# ------------------------------------------------------------------ esquecido

func _stay_behind() -> void:
	if player.ride != null and not player.ride.has_seat(SEAT):
		_see_off()
		return
	_by_bike = false
	_enter(State.LOST)
	talk.say("carro/esqueceu", 20.0, true)
	talk.miss_ride(npc.global_position)


## Ventura saiu de moto: ele fica, e depois chega de carona.
func _see_off() -> void:
	if state in [State.BASE, State.HOME, State.LOST, State.LIFT, State.WAIT] or npc.seating != null:
		return
	_by_bike = true
	_enter(State.LOST)
	talk.say("carro/moto", 60.0, true)


## Esperando onde está: porque Ventura pediu ou porque foi embora sem ele.
func _wait_there() -> void:
	npc.face_point(player.global_position)
	npc.rig.pose = "arms_crossed" if _t > 2.0 else "idle"
	var car := player.ride
	var d := distance()
	if state == State.LOST:
		if car != null and car.has_seat(SEAT) and car.linear_velocity.length() < 0.7 and npc.global_position.distance_to(car.global_position) < PICK_UP:
			board(car)
			return
		if car == null and d < 7.0 and not player.urgent:
			talk.say("carro/moto_voltou" if _by_bike else "carro/voltou", 30.0, true)
			_enter(State.JOIN)
			return
	if d > GIVE_UP.x and _t > GIVE_UP.y * (1.0 if state == State.LOST else 6.0) and not _is_seen(npc.global_position):
		_enter(State.LIFT)


## De carona: aparece andando, vindo de um lugar que Ventura não estava vendo.
func _ride_back() -> void:
	if npc.visible:
		npc.set_present(false)
	if _t < LIFT_TIME or _plan_t > 0.0 or director.pursuit != null or director.confrontation != null:
		return
	_plan_t = 0.5
	var car := player.ride
	if car != null and (car.linear_velocity.length() > 0.7 or not car.has_seat(SEAT)):
		return
	var graph := director.layout.ped
	for k in 6:
		var a := randf() * TAU
		var p := player.global_position + Vector3(cos(a), 0.0, sin(a)) * randf_range(ARRIVE.x, ARRIVE.y)
		p.y = director.layout.surface_height(p.x, p.z)
		var node := graph.nearest(p, 8.0)
		if node < 0 or _is_seen(graph.position(node)):
			continue
		var way := graph.route(graph.position(node), player.global_position)
		if way.is_empty() or PedGraph.length_of(way) > ARRIVE.y * 1.8:
			continue
		npc.place(graph.position(node), player.rotation.y)
		npc.set_present(true)
		_enter(State.JOIN)
		talk.later("carro/moto_carona" if _by_bike else "carro/carona", 2.5, 15.0)
		return


func _is_seen(p: Vector3) -> bool:
	if not director.crowd._in_view(p):
		return false
	var q := PhysicsRayQueryParameters3D.create(player.global_position + Vector3(0, 1.6, 0), p + Vector3(0, 1.5, 0), 1)
	return npc.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# ------------------------------------------------------------------ dispensado, na base

## Ventura saiu de serviço: ele fica na base (chamado com a tela escura: ninguém o vê ir).
func stand_down() -> void:
	if npc == null or state in [State.BASE, State.HOME]:
		return
	_resumes = true
	_leaving = false
	_regroup = false
	_enter(State.BASE)
	_take_home()


## Ventura voltou ao serviço: quem patrulhava com ele volta ao lado dele, se não tiver largado a patrulha.
func report_in() -> void:
	_regroup = _regroup or _resumes and not has_walked_out()
	_resumes = false


## Já disse o que tinha para dizer e a ocorrência acabou: vai. Na viatura, desce assim que ela parar.
func _try_to_go() -> void:
	if not director.is_idle() or talk.is_speaking() or talk.is_about_to("desfecho/" + WALKS_OUT) or is_sitting_down():
		return
	if state == State.RIDE:
		if npc.ride.linear_velocity.length() < 0.7:
			alight()
	elif state in [State.JOIN, State.WALK, State.WAIT, State.BOARD, State.POST, State.LOST]:
		_leaving = false
		_enter(State.HOME)
		EventBus.notify("%s largou a patrulha até o fim do turno" % first_name, "negative")


func _go_home(delta: float) -> void:
	if _path.is_empty():
		_path = director.layout.ped.route(npc.global_position, _home.pos)
	if follow_way(delta, 1.5) or distance() > 40.0 and not _is_seen(npc.global_position):
		_enter(State.BASE)
		_take_home()


# ------------------------------------------------------------------ posição numa ocorrência

func _hold_post(delta: float) -> void:
	var post := posts.pick()
	if post.is_empty() or player.ride != null and not _stays():
		_enter(State.JOIN)
		return
	if posts.last.is_empty() or posts.last.key != post.key or (posts.last.pos as Vector3).distance_to(post.pos) > 0.5:
		posts.last = post
		_way_to_post()
	var far := npc.global_position.distance_to(post.pos)
	if not follow_way(delta, 1.9 if far < 3.0 else (5.4 if post.get("run", false) else 3.8)):
		npc.rig.pose = "idle"
		_still = 0.0
		return
	_still += delta
	npc.face_point(post.look)
	npc.rig.look_target = (post.look as Vector3) + Vector3(0, 1.45, 0)
	npc.rig.pose = String(post.get("pose", "idle"))
	talk.on_post(_still)
	if post.has("done"):
		(post.done as Callable).call(_still)


## Até o posto sem atravessar quem está em cena.
func _way_to_post() -> void:
	var to: Vector3 = posts.last.pos
	find_way(to)
	if _path.size() != 1:
		return
	var at := npc.global_position
	for who: Vector3 in [posts.last.ref, player.global_position]:
		var near := Geometry3D.get_closest_point_to_segment(who, at, to)
		if near.distance_to(who) < 0.75 and near.distance_to(to) > 0.5:
			var out := (near - who) * Vector3(1, 0, 1)
			out = out.normalized() if out.length() > 0.1 else (to - at).cross(Vector3.UP).normalized()
			_path = PackedVector3Array([who + out * 1.15, to])
			return


# ------------------------------------------------------------------ perseguição a pé

func _run_after(delta: float) -> void:
	var p := director.pursuit
	if p != null:
		chase.tick(delta, p)
	elif director.encounter != null:
		talk.later("perseguicao/pegou", 1.8, 6.0)
		_enter(State.POST)
	else:
		_enter(State.JOIN)


# ------------------------------------------------------------------ confronto

## Há um confronto e ele já está no lugar: entra como aliado (Ally cuida dele até o fim).
func _joins_fight() -> bool:
	var c := director.confrontation
	if c == null or c.phase == Confrontation.Phase.OVER or not c.grid.is_ready() or not c.grid.contains(npc.global_position):
		return false
	_enter(State.FIGHT)
	c.add_ally(npc, first_name)
	return true


func _after_fight() -> void:
	if director.confrontation != null:
		return
	npc.busy_by = self
	npc.held = false
	npc.set_low(false)
	_enter(State.JOIN)


# ------------------------------------------------------------------ conversa

func npc_prompt(_n: NPC) -> String:
	if DialogueManager.is_active() or player.ride != null or player.urgent:
		return ""
	if state == State.BASE and not GameState.off_duty:
		return "Chamar %s para a patrulha" % first_name
	return "Falar com %s" % first_name if state in [State.BASE, State.JOIN, State.WALK, State.WAIT, State.POST, State.LOST] else ""


func npc_interacted(n: NPC, by: Node) -> void:
	if npc_prompt(n) == "":
		return
	var story := MissionManager.get_dialogue_for(npc.npc_id)
	if story != "":
		npc.start_story_talk(story, by)         # a missão tem o que dizer: vem antes da conversa de patrulha
		return
	var me := npc.character_key
	_wish = ""
	var lines := {}
	if state == State.BASE:
		var says := "recusa" if has_walked_out() else ("folga" if GameState.off_duty else "chama")
		_wish = "vem" if says == "chama" else ""
		lines = {"a": {"speaker": me, "text": talk.line("menu/" + says), "next": "end"}}
	else:
		var waits := state == State.WAIT
		var choices := [{"text": "“O que você acha?”", "next": "dica"}]
		if director.is_idle() and not MissionManager.is_active():
			choices.append({"text": "“Vem comigo.”" if waits else "“Me espera aqui.”", "act": "vem" if waits else "espera", "next": "b"})
			choices.append({"text": "“Daqui eu sigo sozinho.”", "act": "base", "next": "c"})
		choices.append({"text": "Deixar para lá", "next": "end"})
		lines = {
			"a": {"speaker": me, "text": talk.line("menu/abertura"), "choices": choices},
			"dica": {"speaker": me, "text": talk.advice(), "next": "end"},
			"b": {"speaker": me, "text": talk.line("menu/vem" if waits else "menu/espera"), "next": "end"},
			"c": {"speaker": me, "text": talk.line("menu/base"), "next": "end"},
		}
	player.face_towards(npc.global_position)
	DialogueManager.start_inline(DIALOGUE, {"start": "a", "lines": lines}, {me: npc, "ventura": player})


func _on_choice(id: String, c: Dictionary) -> void:
	if id == DIALOGUE:
		_wish = String(c.get("act", ""))


func _on_talked(id: String) -> void:
	if id != DIALOGUE or npc == null:
		return
	match _wish:
		"vem":
			_enter(State.JOIN)
		"espera":
			_enter(State.WAIT)
		"base":
			_enter(State.HOME)
	_wish = ""
