class_name TrafficStop
extends Node
## Um carro que Ventura mandou encostar, da ordem ao fim. O motorista procura onde parar (PullOver); Ventura desce,
## vai até uma das janelas e conversa (StopTalk). Dali a pessoa segue viagem, com ou sem multa, ou desce: para continuar
## a conversa na calçada, que é uma abordagem comum (Encounter) com este nó como cena, ou para ir embora a pé, se o
## carro ficar retido. Quem está de moto desce antes, e a conversa é em pé (RiderStop).
##
## Tem quem não encoste: finge que obedece e acelera (CarChase). Alcançada, a pessoa para e a conversa é a mesma, com
## mais uma pergunta; ou larga o carro e corre (Pursuit).

signal resolved(outcome: String)

enum Phase { ORDERED, FLEEING, WAITING, COMING, TALKING, STEPPING_OUT, ON_FOOT, BACK, BAILING, RUNNING }

const MARKER := "parada"
const PLATE := "placa"                     # consulta pelo rádio
const CHASE_PLATE := "fuga_inicio"       # a conversa pelo rádio em que a Central responde sobre a placa de quem fugiu
const LOST := 130.0                      # a viatura ficou para trás antes de ele parar (m): segue a vida
const LIMIT := 80.0                      # idem, sem achar onde parar (s)
const INSIST := 6.0                      # dá para repetir a ordem depois de tantos segundos
const PLATE_AT := 2.6                    # consulta a placa pouco depois da ordem (s)
const LEFT_BEHIND := 70.0                # Ventura foi embora e o deixou esperando (m)...
const LEFT_BY := 30.0                    # ... se já chegou mais perto que isso: quem ainda vem vindo não foi embora (m)
const LEFT_TIME := 1.5
const PATIENCE := 75.0                   # e quanto espera por ele (s)
const NEAR := 18.0
const BESIDE := 0.44                     # da lataria até onde Ventura fica, na janela (m)
const STEP_LIMIT := 1.8                  # segundos para cada trecho da caminhada até ela
const HELD := 2.0                        # parado no sinal por tanto tempo: a HUD ensina a repetir a ordem (s)
const NO_WAY := 12.0                     # quem ia fugir e não achou brecha por tanto tempo acaba encostando (s)

var road: RoadDuty
var director: PoliceDirector
var player: Player
var other: TrafficCar
var car: Vehicle                         # o carro parado
var trip := PullOver.new()
var file: CarFile
var person: PersonFile
var npc: NPC                             # quem dirige, depois de parar
var habit := Motorist.Habit.NONE         # o que Ventura o viu fazer
var talk: StopTalk
var rider: RiderStop                     # quem encostou está de moto (nulo num carro)
var phase := Phase.ORDERED
var orders := 0
var checked := false                     # a Central já respondeu sobre a placa
var chase: CarChase                      # a perseguição, enquanto ele foge
var fled := false                        # tentou fugir, e como terminou: rendeu, cercado, bateu, achado
var fled_how := ""
var hurt := false                        # atropelou alguém no caminho
var kept := false                        # o carro ficou, sem ninguém: retido ou largado
var texts := ""                          # falas próprias desta fuga (PoliceText), se é a história que a conduz (StoryChase)

var _t := 0.0                            # segundos nesta fase
var _order_t := 0.0                      # e desde a última ordem
var _asked_plate := false
var _away := 0.0
var _alone := 0.0
var _nearest := INF                      # o mais perto que Ventura chegou do carro parado
var _side := -1.0                        # de que lado do carro Ventura está: −1 motorista, 1 passageiro
var _steps: Array[Vector3] = []          # por onde ele vai até a janela, no espaço do carro
var _back: BackToCar                     # a pessoa a caminho do volante
var _walks_off := false                  # a pessoa desce e vai embora: o carro fica
var _bolts_at := INF                     # acelera em vez de encostar, a tantos segundos da ordem
var _district := ""
var _before := {}                        # como terminou a última vez que parou este carro


func begin(p_road: RoadDuty, c: TrafficCar, p_habit: Motorist.Habit) -> void:
	name = "Parada"
	road = p_road
	director = road.director
	player = director.player
	other = c
	habit = p_habit
	_district = director.world.district_at(c.position())
	_district = _district if _district != "" else "princesa"
	file = CarFile.of(c, _district, director.layout)
	person = file.driver
	if file.bike:
		rider = RiderStop.new(self)
	_before = road.memory.get(file.seed, {})
	checked = not _before.is_empty() or director.calls.wants_car(c)      # a Central já falou deste
	trip.notice = randf_range(0.7, 1.5)
	if file.slow and _before.is_empty():
		trip.notice += 2.5
		trip.skip = 1
	if file.flight != "" and not bool(_before.get("gentil", false)):
		_bolts_at = trip.notice + randf_range(1.2, 2.6)      # quem já foi bem tratado uma vez não foge
		trip.skip = 1
	trip.arrived.connect(_on_docked)
	Traffic.current.assign(c, trip)
	director.witnesses.begin()
	director.witnesses.lines.assign((PoliceText.node("transito/plateia") as Array).map(func(s: String) -> String: return person.format(s)))
	director.radio_net.finished.connect(_on_radio)
	DialogueManager.choice_made.connect(_on_choice)
	DialogueManager.line_started.connect(_on_line)
	DialogueManager.finished.connect(_on_talk_over)
	DialogueManager.stopped.connect(_on_talk_over)
	GameState.service_count("paradas")
	order()


## Pelo alto-falante, com as luzes ligadas.
func order() -> void:
	orders += 1
	_order_t = 0.0
	var patrol := player.ride
	if patrol != null:
		if patrol.siren == Vehicle.Siren.OFF:
			patrol.set_siren_mode(Vehicle.Siren.LIGHTS)
		AudioManager.play_sfx_3d("sirene_curta", patrol.global_position, -2.0, 1.0, 60.0)
	DialogueManager.bark_as("Ventura, no alto-falante", PoliceText.line("transito/ordem" + ("" if orders == 1 else "_de_novo"), person, file.words()), player)
	if orders > 1:
		trip.skip = 0
		trip.anywhere = true
		trip.notice = minf(trip.notice, 0.4)


## Quem ia fugir não espera mais: ouviu a sirene chegando.
func spook() -> void:
	_bolts_at = minf(_bolts_at, _t + 0.8)


func can_insist() -> bool:
	return phase == Phase.ORDERED and not fled and _order_t > (HELD if is_held_by_light() else INSIST)


## A história está no meio de uma fala: a rua no rádio e quem passa na calçada esperam.
func is_speaking() -> bool:
	return false


## O que quem foge tem de diferente dos outros (StoryChase).
func brief(_flight: Getaway) -> void:
	pass


## A conversa agora é com a abordagem, ou a corrida é a pé: o PoliceDirector está livre para elas.
func is_handed_over() -> bool:
	return phase == Phase.ON_FOOT or phase == Phase.RUNNING


func place() -> Vector3:
	return other.position()


## O carro não tem mais condição de rodar?
func is_wrecked() -> bool:
	return is_instance_valid(car) and car.condition <= Traffic.WRECK


## Obedecendo, mas esperando a vez num cruzamento?
func is_held_by_light() -> bool:
	return phase == Phase.ORDERED and trip.is_obeying() and other.barred and other.waiting > HELD


## Já não há por que fazer barulho: só o giroflex.
func _hush() -> void:
	if player.ride != null and player.ride.siren == Vehicle.Siren.SOUND:
		player.ride.set_siren_mode(Vehicle.Siren.LIGHTS)


# ------------------------------------------------------------------ o que a HUD mostra

func status_text() -> String:
	match phase:
		Phase.ORDERED:
			if can_insist() and trip.skip > 0:
				return "Ele não parou. Repita a ordem"
			if is_held_by_light() and not other.waved:
				return "Preso no sinal: repita a ordem"
			return "Procurando onde encostar"
		Phase.WAITING:
			return record_text() + ("\n" if checked else "") \
				+ (file.either("Pare perto, desça e vá até a janela", "Pare perto, desça e vá até a moto") if player.ride != null
					else file.either("Fale com quem dirige, pela janela", "Fale com quem pilota, na calçada"))
		Phase.STEPPING_OUT, Phase.ON_FOOT:
			return person.format(file.either("{Ele} vai a pé: o carro fica", "{Ele} vai a pé: a moto fica") if _walks_off else "Continue a conversa na calçada")
		Phase.RUNNING:
			return file.either("Largou o carro e correu. O guincho recolhe", "Largou a moto e correu. O guincho recolhe") if director.pursuit != null else ""
	return ""


## Resposta da Central sobre a placa ("": ainda não respondeu).
func record_text() -> String:
	return {"limpo": "Sem queixa, em dia", "atrasado": "Licenciamento atrasado", "queixa": "QUEIXA DE FURTO"}[file.record()] if checked else ""


# ------------------------------------------------------------------ ciclo

func _physics_process(delta: float) -> void:
	if phase != Phase.RUNNING and (not Traffic.current.cars.has(other) or phase not in [Phase.ORDERED, Phase.FLEEING] and not is_instance_valid(car)):
		cancel()
		return
	_t += delta
	_order_t += delta
	match phase:
		Phase.ORDERED:
			_follow_order()
			return
		Phase.BAILING:
			_bail_out()
		Phase.RUNNING:
			_watch_run()
			return
		Phase.WAITING:
			if _t > 1.2 and car.engine_on:
				car.set_engine(false)
			if player.ride == null and player.global_position.distance_to(car.global_position) < 8.0:
				npc.rig.look_target = player.head_position()
			if rider != null:
				rider.wait(delta)
			_watch_leaving(delta)
		Phase.COMING:
			_come_closer()
		Phase.TALKING:
			npc.rig.look_target = player.head_position()
			_lean_on_sill()
		Phase.STEPPING_OUT:
			_step_out()
		Phase.ON_FOOT:
			_watch_encounter()
			return
		Phase.BACK:
			if _back.tick(delta):
				_drive_off()
				return
	if is_physics_processing():              # acabou agora: a plateia já se desfez
		director.witnesses.watch(place(), 0)


func _enter(p: Phase) -> void:
	phase = p
	_t = 0.0


func _follow_order() -> void:
	if _t > _bolts_at + NO_WAY:
		_bolts_at = INF
		trip.skip = 0
	elif _t > _bolts_at and other.why != "carro" and not other.loose:
		_bolt()                              # um sinal fechado não segura quem vai fugir; uma fila, sim
		return
	if not _asked_plate and _t > PLATE_AT and not checked:
		_asked_plate = true
		director.radio(PLATE, [["ventura", PoliceText.line("transito/consulta", person, file.words())], _plate_answer()])
	if _is_stranded():
		_on_docked()
		return
	var far := player.global_position.distance_to(place()) > LOST
	if far or _t > LIMIT:
		director.last_outcome = "nao_parou"
		_let_go()


## Bateu no caminho e já parou: fica onde está.
func _is_stranded() -> bool:
	return other.loose and other.body.awake != null and other.body.awake.is_parked() and other.loose_t > 1.0


func _plate_answer() -> Array:
	return ["central", PoliceText.line("transito/central/" + file.record(), person, file.words())]


## A resposta sobre a placa, para outra conversa do rádio que a leve no lugar da consulta que estava na fila.
func take_plate_talk() -> Array:
	if checked:
		return []
	_asked_plate = true
	director.radio_net.drop(PLATE)
	return [_plate_answer()]


func _on_radio(id: String) -> void:
	if id not in [PLATE, CHASE_PLATE] or checked:
		return
	checked = true
	if phase == Phase.RUNNING:
		person.reason.merge(talk.reason(), true)
	if file.record() != "limpo":
		AudioManager.play_ui("anotar" if file.complaint == "" else "objetivo")


## Encostou.
func _on_docked() -> void:
	if phase != Phase.ORDERED:
		return
	_enter(Phase.WAITING)
	_nearest = INF
	_hush()
	_embody()
	WorldRegistry.set_marker(MARKER, car.global_position, {"label": file.label()})


## O boneco da malha dá lugar à pessoa, sentada ao volante.
func _embody() -> void:
	car = other.body.awake
	other.tended = true
	npc = director.crowd.borrow(person.appearance, _district)
	npc.person = person
	npc.person_seed = person.seed
	npc.busy_by = self
	npc.place(car.global_position, car.rotation.y, false)
	npc.sit_in(car, 0, true)
	npc.rig.mood = "dor" if fled_how == "bateu" else ("medo" if fled or person.fear > 0.66 else "serio")
	car.manned = false
	car.refresh_lights()


## Ventura foi embora sem resolver?
func _watch_leaving(delta: float) -> void:
	var d := player.global_position.distance_to(place())
	_nearest = minf(_nearest, d)
	_away = _away + delta if d > maxf(LEFT_BEHIND, _nearest + LEFT_BY) else 0.0
	_alone = _alone + delta if d > NEAR else 0.0
	if _away < LEFT_TIME and _alone < PATIENCE:
		return
	npc.comment(PoliceText.line("transito/largado", person, file.words()))
	_conclude("largou")
	_send_off()


# ------------------------------------------------------------------ fuga

func _bolt() -> void:
	_bolts_at = INF
	fled = true
	_enter(Phase.FLEEING)
	director.last_outcome = "fugiu"
	chase = CarChase.new()
	add_child(chase)
	chase.ended.connect(_on_chase_ended)
	chase.begin(self)


func _on_chase_ended(outcome: String, how: String) -> void:
	var c := chase
	chase = null
	c.queue_free()
	fled_how = how
	_hush()
	if outcome in ["parou", "desceu"]:
		GameState.service_count("alcancados")
		_judge("fuga_alcancou" + ("_batendo" if c.hits >= 3 or c.worst > CarChase.DAZED else ""), null)
	_after_chase(outcome, c.hide)


## `hidden`: onde ele já estava parado, se foi achado no esconderijo.
func _after_chase(outcome: String, hidden: PullOver) -> void:
	match outcome:
		"parou":
			_enter(Phase.ORDERED)
			_pull_in(hidden)
		"desceu":
			_embody()
			_enter(Phase.BAILING)
		"vazio":
			car = other.body.awake
			_conclude("reteve_furto" if file.complaint == "furto" and checked else "fuga_carro_vazio")
			_leave_car()
			_finish("vazio")
		"escapou", "desistiu":
			_conclude(_way_out(outcome))
			_let_go()


## Sem alcançar ninguém: perdeu de vista, desistiu, ou desistiu porque havia gente demais na rua.
func _way_out(outcome: String) -> String:
	return "fuga_carro_escapou" if outcome == "escapou" else "fuga_desistiu" + ("_risco" if fled_how == "risco" else "")


## Desistiu de fugir: encosta onde der. `hidden`: já estava parado, escondido.
func _pull_in(hidden: PullOver) -> void:
	if hidden != null and not other.loose:
		trip = hidden
		_on_docked()
		return
	trip = PullOver.new()
	trip.anywhere = true
	trip.notice = 0.0
	trip.arrived.connect(_on_docked)
	Traffic.current.assign(other, trip)
	other.tended = other.loose


## Abre a porta e corre; de uma moto, salta e a deixa cair.
func _bail_out() -> void:
	if npc.seating == null:
		_start_running()
	elif not npc.seating.leaving and _t > 0.25:
		if rider != null:
			(npc.seating as Saddle).jump(_out_spot())
			return
		car.swing_door(0)
		npc.get_out(_out_spot())


func _start_running() -> void:
	director.radio("fuga_a_pe", ["radio", "central"].map(func(who: String) -> Array:
		return ["ventura" if who == "radio" else "central", PoliceText.line("transito/fuga/%s_a_pe" % who, person,
			file.words().merged({"na_rua": director.where(place())}))]))
	talk = StopTalk.new(self)
	talk.explained = true
	person.reason = {"kind": "transito", "scene": self, "opening": PoliceText.line("transito/fuga/abertura_atropelou" if hurt else "ventura/abertura/fuga", person, file.words()),
		"why": PoliceText.line("transito/fuga/" + ("atropelou" if hurt else "motivos/" + file.flight), person, file.words())}.merged(talk.reason())
	npc.busy_by = null
	npc.rig.mood = ""
	_enter(Phase.RUNNING)
	if director.start_pursuit(npc) == null:
		director.crowd.settle(npc)


## A corrida, a conversa e a custódia são de outros; o carro fica onde ele largou.
func _watch_run() -> void:
	if director.pursuit != null or director.encounter != null:
		return
	npc = null
	if director.custody == null and talk.outcome != "":
		_conclude(talk.outcome)
	else:
		_remember(false)
	if Traffic.current.cars.has(other) and is_instance_valid(car):
		_leave_car()
	_finish("custodia" if director.custody != null else director.last_outcome)


# ------------------------------------------------------------------ até a janela

func npc_prompt(_n: NPC) -> String:
	if phase != Phase.WAITING or player.ride != null or DialogueManager.is_active() or rider != null and not rider.is_ready():
		return ""
	return person.format(file.either("Falar com {o} motorista", "Falar com {o} motociclista"))


func npc_interacted(n: NPC, _by: Node) -> void:
	if npc_prompt(n) == "":
		return
	_enter(Phase.COMING)
	WorldRegistry.clear_marker(MARKER)
	director.gunplay.holster(true)
	player.set_control(false)
	if rider != null:
		_steps.clear()
		for p in rider.way_to_face():
			_steps.append(car.to_local(p))
		_walk_on()
		return
	var at := car.to_local(player.global_position)
	var edge := car.dims.x * 0.5
	_side = signf(at.x) if absf(at.x) > edge * 0.6 else (1.0 if trip.car.side >= 0.0 else -1.0)
	var door := _door()
	car.visual.set_window(door, true)
	AudioManager.play_sfx_3d("vidro", car.global_position + Vector3(0, 1.0, 0), -8.0)
	var spot := Vector3(_side * (edge + BESIDE), 0.0, lerpf(car.visual.sill_of(door).z, car.seat(0).z, 0.45))
	_steps.clear()
	if absf(at.x) < edge + 0.3 and absf(at.z - spot.z) > 1.0:
		_steps.append(Vector3(spot.x + _side * 0.15, 0.0, at.z))      # veio por trás ou pela frente: contorna a quina
	_steps.append(spot)
	_walk_on()


func _door() -> int:
	return CarShell.Part.DOOR_FL if _side < 0.0 else CarShell.Part.DOOR_FR


func _walk_on() -> void:
	_t = 0.0
	player.glide_to(_ground(_steps.pop_front()), 1.9)


## Ponto no chão, a partir do espaço do carro.
func _ground(local: Vector3) -> Vector3:
	var p := car.to_global(local)
	p.y = director.layout.floor_at(p)
	return p


func _come_closer() -> void:
	if player.is_gliding() and _t < STEP_LIMIT:
		return
	if not _steps.is_empty():
		_walk_on()
		return
	player.glide_to(null)
	_enter(Phase.TALKING)
	if rider != null:
		rider.face_to_face()
	else:
		player.face_towards(car.to_global(Vector3(0.0, 0.0, car.to_local(player.global_position).z)))
		var eyes := npc.head_position().y - player.global_position.y
		player.rig.bow = clampf((1.66 - eyes) * 1.25, 0.1, 0.72)
		player.rig.pose = "window"
	if talk == null:
		talk = StopTalk.new(self)
	talk.start(_before)


## O braço de Ventura apoiado no peitoril da janela.
func _lean_on_sill() -> void:
	if rider != null:
		return
	if player.rig.pose != "window":
		player.rig.reach = {}
		return
	var sill := car.visual.sill_of(_door())
	var p := car.to_global(sill + Vector3(_side * 0.05, 0.05, 0.16 * -_side))
	player.rig.reach = {"mao_d": player.rig.global_transform.affine_inverse() * p}


func _on_line(line: Dictionary) -> void:
	if phase != Phase.TALKING or DialogueManager.active_id != StopTalk.ID:
		return
	var giving := String(line.get("stage", "")) == "papeis"
	if rider != null:
		rider.hand_over(giving)
		return
	# entrega os documentos pela janela
	npc.rig.set_prop("documento", giving, _side < 0.0)
	npc.seating.limbs = {"mao_e" if _side < 0.0 else "mao_d": car.visual.sill_of(_door()) + Vector3(-_side * 0.06, 0.1, 0.02)} if giving else {}


func _on_choice(id: String, c: Dictionary) -> void:
	if id == StopTalk.ID and phase == Phase.TALKING:
		talk.on_choice(c)


func _on_talk_over(id: String) -> void:
	if id != StopTalk.ID or phase != Phase.TALKING:
		return
	_straighten()
	if talk.steps_out:
		talk.steps_out = false
		_enter(Phase.STEPPING_OUT)
		if rider != null:
			return
		player.glide_to(_ground(Vector3(_side * (car.dims.x * 0.5 + 1.5), 0.0, car.to_local(player.global_position).z + 1.2)), 1.7)
		return
	if talk.outcome == "":
		_enter(Phase.WAITING)                # a conversa foi interrompida: continua esperando
		return
	_settle(talk.outcome)


## Ventura se endireita.
func _straighten() -> void:
	player.rig.reach = {}
	if player.rig.pose == "window":
		player.rig.pose = "idle"
	if rider != null:
		rider.hand_over(false)
	elif npc != null and npc.seating != null:
		npc.seating.limbs = {}
		npc.rig.set_prop("documento", false, _side < 0.0)


## Decidido: segue viagem, ou deixa o carro e vai a pé.
func _settle(outcome: String) -> void:
	_conclude(outcome)
	_walks_off = outcome.begins_with("reteve")
	if _walks_off and npc.seating != null:
		_enter(Phase.STEPPING_OUT)
	elif _walks_off:
		_walk_off()
	else:
		_send_off()


## Segue viagem. Quem já está de pé volta antes para o carro.
func _send_off() -> void:
	if npc.seating != null:
		_drive_off()
	else:
		_go_back()


# ------------------------------------------------------------------ descer e voltar

func _step_out() -> void:
	if npc.seating != null:
		if not npc.seating.leaving and _t > 0.35:
			car.swing_door(0)
			npc.get_out(_out_spot())
			npc.rig.look_target = null
			_t = 0.0
		return
	if not npc.is_walking() and _t < 1.6:
		if rider != null:
			rider.step_away()
		else:
			_walk_to(sidewalk())
		_t = 1.6
		return
	if npc.is_walking() and _t < 14.0:
		return
	if player.is_gliding() and _t < 16.0:
		return
	if _walks_off:
		_walk_off()
		return
	_enter(Phase.ON_FOOT)
	person.reason = {"kind": "transito", "scene": self,
		"opening": PoliceText.line("transito/a_pe/" + ("abertura_queixa" if talk.must_ask() else "abertura"), person, file.words()),
		"answer": PoliceText.line("transito/a_pe/" + ("resposta_orgulho" if person.pride > 0.6 else "resposta"), person, file.words())}.merged(talk.reason())
	npc.busy_by = null
	director.open_talk(npc, true)


## Onde põe os pés quem desce do volante: ao lado da porta ou, de uma moto, do lado da calçada.
func _out_spot() -> Vector3:
	return rider.side_spot() if rider != null else _ground(Vector3(signf(car.seat(0).x) * (car.dims.x * 0.5 + 0.5), 0.0, car.seat(0).z))


## De que lado do carro fica a calçada: 1 direita, −1 esquerda (rua de mão única).
func curb_side() -> float:
	return -1.0 if not other.loose and other.side < -0.2 and other.lane.count == 1 and other.lane.road.has("oneway") else 1.0


## Na calçada, ao lado do carro.
func sidewalk() -> Vector3:
	if other.loose:
		return _ground(Vector3(car.dims.x * 0.5 + 1.1, 0.0, 0.0))
	var left := curb_side() < 0.0
	return Curb.sidewalk(director.layout, other.lane if left else LanePath.curbside(other.lane), other.s, left)


## Contorna o carro pela frente ou, se não houver espaço, por trás.
func _walk_to(goal: Vector3) -> void:
	var path := PackedVector3Array([npc.global_position])
	var from := car.to_local(npc.global_position)
	var to := car.to_local(goal)
	var out := car.dims.x * 0.5 + 0.5
	if absf(from.x) > car.dims.x * 0.4 and absf(to.x) > car.dims.x * 0.4 and signf(from.x) != signf(to.x):
		for ahead: float in [-1.0, 1.0]:
			var z := ahead * (car.dims.z * 0.5 + 0.6)
			var a := _ground(Vector3(signf(from.x) * out, 0.0, z))
			var b := _ground(Vector3(signf(to.x) * out, 0.0, z))
			if ahead > 0.0 or npc.fits_at(a) and npc.fits_at(b):
				path.append_array([a, b])
				break
	path.append(goal)
	npc.walk_path(path, false, 1.4)


func _watch_encounter() -> void:
	if director.encounter != null or director.custody != null or director.pursuit != null:
		if director.encounter == null:
			_leave_car()                     # foi detida ou saiu correndo
			_finish("custodia" if director.custody != null else "fugiu")
		return
	if not is_instance_valid(npc) or not npc.take_over(self):
		_leave_car()
		_finish("")
		return
	if talk.outcome != "":
		_settle(talk.outcome)
	else:
		_remember(true)
		_go_back()


func _go_back() -> void:
	_enter(Phase.BACK)
	_back = BackToCar.new(npc, car)


## Vai embora a pé, e o carro fica.
func _walk_off() -> void:
	npc.busy_by = null
	npc.rig.look_target = null
	director.crowd.reattach(npc)
	npc = null
	_leave_car()
	_finish(director.last_outcome)


# ------------------------------------------------------------------ fim

## Consequências do desfecho.
func _conclude(outcome: String) -> void:
	_judge(outcome, person)
	director.last_outcome = outcome
	if outcome.begins_with("multou") or outcome in ["suborno_recusou", "suborno_registrou"]:
		GameState.service_count("multas")
	elif outcome.begins_with("reteve"):
		GameState.service_count("carros_retidos")
	_remember(outcome in ["orientou", "liberou", "multou"])


## Reputação, XP e o que fica anotado, com as palavras deste veículo.
func _judge(outcome: String, who: PersonFile) -> void:
	director.apply_outcome("transito/" + outcome, who, "", file.words().veiculo)


func _remember(kind: bool) -> void:
	road.memory[file.seed] = {"gentil": kind, "fugiu": fled}
	road.watch.noted.erase(other)


## O motorista volta a ser o boneco da malha e o carro segue viagem.
func _drive_off() -> void:
	if car != null:
		for part: int in [CarShell.Part.DOOR_FL, CarShell.Part.DOOR_FR]:
			car.visual.set_window(part, false)
		car.set_engine(true)
		car.manned = true
	if npc != null:
		npc.rig.set_prop("documento", false)
		director.crowd.dismiss(npc, false)
		npc = null
	_let_go()


## Solta o carro para o trânsito.
func _let_go() -> void:
	other.tended = false
	other.calm_t = 0.0
	if not fled or talk != null:
		other.mend_ways()
	_release()
	_finish(director.last_outcome)


## A viagem de quem estava com a polícia acabou: volta a ser um carro comum.
func _release() -> void:
	var pulled := other.trip as PullOver
	if pulled != null:
		if other.body.awake != null:
			other.body.awake.set_engine(true)
		pulled.leave()
	elif other.trip != null:
		Traffic.current.end_trip(other)


## O carro fica onde está, sem ninguém, até o guincho: some quando Ventura não estiver vendo.
func _leave_car() -> void:
	kept = true
	other.tended = false
	if other.trip != null:
		other.trip.needed = false
	car.manned = false
	car.set_engine(false)


func _finish(outcome: String) -> void:
	set_physics_process(false)
	director.witnesses.release()
	WorldRegistry.clear_marker(MARKER)
	resolved.emit(outcome)


## A moto foi ao chão com quem ia nela: a parada, ou a fuga, acaba aqui, e quem cuida da pessoa é o socorro (Accident).
## Devolve essa pessoa; nulo, se ela ainda era o boneco da malha.
func give_up() -> NPC:
	var n := npc
	npc = null
	car = other.body.awake
	if chase != null:
		fled_how = "caiu"
		chase.cancel()
		chase.queue_free()
		chase = null
	_hush()
	_remember(false)
	_leave_car()
	_finish("caiu")
	return n


## Desfaz na hora, sem consequências.
func cancel() -> void:
	if chase != null:
		chase.cancel()
	if DialogueManager.active_id == StopTalk.ID:
		phase = Phase.BACK                   # ninguém trata o fim desta conversa
		DialogueManager.stop()
	_straighten()
	if phase in [Phase.COMING, Phase.STEPPING_OUT]:
		player.glide_to(null)
		if phase == Phase.COMING:
			player.set_control(player.health > 0.0)
	if npc != null and is_instance_valid(npc) and npc.busy_by in [self, null]:
		director.crowd.dismiss(npc, false)
		npc = null
	if Traffic.current != null and Traffic.current.cars.has(other):
		if is_instance_valid(car):
			car.manned = true
			car.set_engine(true)
		other.tended = false
		_release()
	_finish("")


# ------------------------------------------------------------------ cena da abordagem na calçada (Encounter)

func encounter_choices(_enc: Encounter) -> Array:
	return talk.choices_on_foot()


func encounter_act(enc: Encounter, act: String) -> String:
	return talk.act_on_foot(enc, act)


func _exit_tree() -> void:
	for pair: Array in [[director.radio_net.finished, _on_radio], [DialogueManager.choice_made, _on_choice], [DialogueManager.line_started, _on_line],
			[DialogueManager.finished, _on_talk_over], [DialogueManager.stopped, _on_talk_over]]:
		var s: Signal = pair[0]
		if s.is_connected(pair[1]):
			s.disconnect(pair[1])
