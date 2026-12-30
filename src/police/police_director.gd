class_name PoliceDirector
extends Node
## Trabalho policial na rua: escolhe quem está na mira do olhar, dá a ordem de parada e cuida do
## que vem depois (abordagem, custódia, viatura de apoio, plateia), aplica as consequências e
## anota tudo na folha de serviço. Uma ocorrência por vez.
##
## Comando: a ação "order" é um verbo só, conforme a situação. "aim" aproxima a câmera para
## observar alguém de longe (roupa, o que está fazendo). Os chamados da Central ficam no
## CallDirector, que recebe daqui o fim de cada abordagem e custódia. Quem patrulha junto é o Partner; quem recebe os
## detidos na delegacia, o StationDesk; e nas bases dos bairros, os HandoverPost.

signal judged(outcome: String)    # um desfecho teve consequências ("conversa_gentil", "transito/multou")

const LOOK_RANGE := 26.0          # alcance do olhar de perto (botão de observar)
const ORDER_RANGE := 20.0         # até onde uma ordem é ouvida
const NEAR_RANGE := 8.0           # sem observar: só quem está à frente, perto
const HINTS := 3                  # primeiras abordagens em que a HUD explica o comando
const SCARE_RANGE := 11.0         # arma na mão sem motivo: quem está a esta distância se assusta
const SHOTS_ALLOWED := 2          # disparos sem motivo até a arma ser recolhida
const BASE_RANGE := 14.0           # a pé, a esta distância do meio do pátio de uma base, repõe munição e curativos (m)
const WORKSHOP := 45.0             # viaturas a esta distância dele são consertadas (m)
const REMIND := 3000               # de folga, de quanto em quanto tempo se repete o aviso de quem pede trabalho (ms)

var world: World
var layout: CityLayout
var crowd: Crowd
var player: Player
var camera_rig: CameraRig
var world_root: Node3D
var radio_net: PoliceRadio
var witnesses: Witnesses
var calls: CallDirector
var promises: Promises
var encounter: Encounter
var custody: Custody
var pursuit: Pursuit
var gunplay: Gunplay
var confrontation: Confrontation
var road: RoadDuty                # o que Ventura causa ao volante
var partner: Partner              # quem patrulha com ele (join), se houver alguém
var desk: StationDesk             # o balcão da delegacia
var desks: Array[CustodyDesk] = []     # todos os lugares que recebem alguém sob custódia: ela e as bases
var yards: Array[Vector3] = []         # o meio do pátio de cada base (Garage)
var struggle: Struggle            # alguém resistindo à algema agora
var active := false               # partida em andamento
var target: NPC                   # quem está na mira do olhar
var aiming := false
var last_outcome := ""            # último desfecho (testes e HUD)

var _scan := 0.0
var _level := 0                   # intensidade do que está acontecendo, para a plateia
var _watching_call := false       # a plateia está olhando a cena de um chamado
var _bared := 0.0                 # segundos com a arma na mão, sem motivo, perto dos outros
var _bared_cd := 0.0
var _wrong_shots := 0
var _panic: Panic                 # susto causado fora de um confronto
var _reminded := -REMIND          # quando se avisou que ele está de folga (ms)


func setup(w: World, p: Player, cam: CameraRig, c: Crowd) -> void:
	name = "Policia"
	world = w
	layout = w.layout
	player = p
	camera_rig = cam
	crowd = c
	world_root = w.entities_root
	yards = Garage.yards(layout)
	radio_net = PoliceRadio.new()
	add_child(radio_net)
	radio_net.setup(p)
	witnesses = Witnesses.new()
	add_child(witnesses)
	witnesses.setup(c)
	calls = CallDirector.new()
	add_child(calls)
	calls.setup(self)
	promises = Promises.new()
	add_child(promises)
	promises.setup(self)
	gunplay = Gunplay.new()
	add_child(gunplay)
	gunplay.setup(self)
	road = RoadDuty.new()
	add_child(road)
	road.setup(self)
	partner = Partner.new()
	add_child(partner)
	partner.setup(self)
	radio_net.partner = partner
	desk = StationDesk.new()
	add_child(desk)
	desk.setup(self)
	desks.append(desk)
	for poi in layout.pois:
		if poi.has("custody"):
			var post := HandoverPost.new()
			add_child(post)
			post.setup(self, poi)
			desks.append(post)
	WorldRegistry.world_clock = hour
	EventBus.player_teleported.connect(func(_p: Vector3) -> void: reset())
	EventBus.cinematic_started.connect(func(_id: String) -> void: reset())
	player.died.connect(reset)


## Encerra tudo o que estiver em andamento, sem consequências.
func reset() -> void:
	set_aim(false)
	target = null
	calls.cancel()
	promises.reset()
	if encounter != null:
		encounter.cancel()
	if custody != null:
		custody.cancel()
	for d in desks:
		d.reset()
	if pursuit != null:
		pursuit.cancel()
	if confrontation != null:
		confrontation.cancel()
	road.reset()
	end_struggle()
	gunplay.holster(true)
	for a in get_tree().get_nodes_in_group(Aftermath.GROUP):
		(a as Aftermath).cancel()
	if _panic != null and is_instance_valid(_panic):
		_panic.queue_free()
	_panic = null
	player.alert = false
	player.urgent = false
	# viaturas que já tinham se despedido e seguiam sozinhas
	for u in get_tree().get_nodes_in_group(SupportUnit.GROUP):
		(u as SupportUnit).remove_now()
	witnesses.release()
	radio_net.clear()
	partner.regroup()


func hour() -> float:
	return world.time_of_day.hour if world.time_of_day != null else 12.0


func radio(id: String, lines: Array) -> void:
	radio_net.say(id, lines)


func is_idle() -> bool:
	return encounter == null and custody == null and pursuit == null and confrontation == null and not road.is_busy()


## De serviço, de farda? De folga (Wardrobe), Ventura é mais um na rua: sem ordem, chamado, arma nem viatura.
static func on_duty() -> bool:
	return not GameState.off_duty


## Trabalho pedido por quem está de folga: avisa e devolve verdadeiro. De serviço, falso.
func refuses_work() -> bool:
	if on_duty():
		return false
	var now := Time.get_ticks_msec()
	if now - _reminded >= REMIND:
		_reminded = now
		EventBus.notify("De folga. A farda está no vestiário da base.", "info")
	return true


## Ventura saiu de serviço ou voltou (Wardrobe, com a tela escura): o parceiro fica na base ou volta com ele, e quem está na
## rua deixa de falar com um policial ou volta a falar.
func change_duty() -> void:
	gunplay.holster(true)
	target = null
	if on_duty():
		partner.report_in()
	else:
		partner.stand_down()
	crowd.refresh_remarks()


## O jogador está no controle, a pé, sem conversa nem cinemática.
func can_act() -> bool:
	return can_talk() and player.ride == null


## O mesmo, a pé ou ao volante (rádio, chamados).
func can_talk() -> bool:
	return active and player.control_enabled and player.health > 0.0 and not DialogueManager.is_active()


# ------------------------------------------------------------------ olhar e ordem

func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed("order") and can_act():
		if not refuses_work():
			give_order()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("drive_order") and can_talk() and player.ride != null:
		if not refuses_work():
			road.give_order()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not active:
		return
	set_aim(can_act() and not player.downed and (Input.is_action_pressed("aim") or gunplay.wants_aim()))
	camera_rig.aim_fov = CameraRig.WEAPON_FOV if gunplay.drawn else CameraRig.LOOK_FOV
	player.alert = gunplay.drawn or in_confrontation()
	player.urgent = player.alert or pursuit != null
	_watch_gun(delta)
	_scan -= delta
	if _scan <= 0.0 or aiming:
		_scan = 0.12
		target = pick_target() if can_act() and on_duty() else null
		if can_act() and is_idle() and on_duty():
			_visit_base()
	if confrontation != null:
		if confrontation.phase == Confrontation.Phase.AFTERMATH:
			witnesses.watch(confrontation.center, 3)
		return
	if encounter != null and is_instance_valid(encounter.npc):
		witnesses.watch(encounter.npc.global_position, _level)
	elif custody != null and not custody.ride.is_aboard():
		witnesses.watch(custody.npc.global_position, _level)
	elif calls.audience() >= 0:
		if not _watching_call:
			_watching_call = true
			witnesses.lines = calls.scene.audience_lines()
		witnesses.watch(calls.scene.place, calls.audience())
	elif _watching_call:
		_watching_call = false
		witnesses.lines.clear()
		witnesses.release()


## Intensidade do que está acontecendo, para a plateia (ver Witnesses).
func set_level(level: int) -> void:
	_level = level


func set_aim(on: bool) -> void:
	if on == aiming:
		return
	aiming = on
	player.aiming = on
	camera_rig.aim = on


## Quem está na mira do olhar: observando, a pessoa mais perto do centro da tela; sem observar, a
## mais próxima à frente. Personagens da história não contam (têm conversa própria).
func pick_target() -> NPC:
	var ray := camera_rig.view_ray()
	var from: Vector3 = ray[0]
	var dir: Vector3 = ray[1]
	var best: NPC = null
	var best_score := INF
	for n in crowd.people_near(player.global_position, LOOK_RANGE if aiming else NEAR_RANGE):
		if n.busy_by != null and (encounter == null or n != encounter.npc) and not (n.busy_by is Witnesses or n.busy_by is Pursuit):
			continue
		var p := n.global_position + Vector3(0, 1.0 if n.is_seated() else 1.25, 0)
		var to := p - from
		if to.dot(dir) <= 0.2:
			continue
		var off := to.length() * sin(minf(dir.angle_to(to), PI * 0.5))      # distância até o raio do olhar
		var d := player.global_position.distance_to(n.global_position)
		var score: float
		if aiming:
			if off > 0.75 + d * 0.035:
				continue
			# o olhar atravessa mais de uma pessoa: vale quem está na frente
			score = d * 0.001 if off < 0.4 else off + d * 0.02
		else:
			var flat := Vector3(dir.x, 0, dir.z).normalized()
			var pd := n.global_position - player.global_position
			pd.y = 0.0
			if pd.length() > 0.6 and flat.angle_to(pd.normalized()) > deg_to_rad(38.0):
				continue
			score = d + rad_to_deg(flat.angle_to(pd.normalized())) * 0.08
		if score < best_score and _visible(n):
			best_score = score
			best = n
	return best


func _visible(n: NPC) -> bool:
	var q := PhysicsRayQueryParameters3D.create(player.global_position + Vector3(0, 1.6, 0), n.global_position + Vector3(0, 1.3, 0), 1)
	return player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## O verbo do botão de ordem agora ("" = nada a fazer): a HUD mostra, give_order() executa. Ao volante, ver RoadDuty.
func order_verb() -> String:
	if confrontation != null:
		return confrontation.verb()
	if encounter != null:
		return "Mandar parar" if encounter.phase in [Encounter.Phase.ORDERED, Encounter.Phase.IGNORED] or encounter.mood == "duvida" \
			and encounter.phase == Encounter.Phase.HELD else ""
	if pursuit != null:
		return pursuit.verb()
	if custody != null or target == null:
		return ""
	return "Pedir para parar" if player.global_position.distance_to(target.global_position) <= NEAR_RANGE else "Mandar parar"


func give_order() -> void:
	if confrontation != null:
		confrontation.order()
		return
	if encounter != null:
		encounter.order_again()
		return
	if pursuit != null:
		pursuit.order()
		return
	if custody != null:
		EventBus.notify("Você já está com %s sob custódia." % custody.person.first_name, "info")
		return
	var n := target if target != null and is_instance_valid(target) else pick_target()
	if n == null or player.global_position.distance_to(n.global_position) > ORDER_RANGE:
		return
	start_encounter(n, player.global_position.distance_to(n.global_position) > NEAR_RANGE)


# ------------------------------------------------------------------ abordagem

## Ficha da pessoa (criada na primeira vez).
func person_for(n: NPC) -> PersonFile:
	if n.person == null:
		if n.citizen_id >= 0 and crowd.routine != null:
			n.person = PersonFile.resident(crowd.routine.citizens, n.citizen_id, n.rig.appearance, hour())
		else:
			n.person = PersonFile.passerby(n.person_seed, n.rig.appearance, n.district, layout)
	return n.person


func start_encounter(n: NPC, firm: bool = false) -> Encounter:
	if not _open(n):
		return null
	encounter.can_flee = can_chase(n)
	encounter.begin(self, n, person_for(n), firm)
	return encounter


## Conversa direto com quem já está parado (o chamado levou Ventura até a pessoa), sem dar ordem. `later`: a pessoa
## espera Ventura chegar perto e falar com ela.
func open_talk(n: NPC, later: bool = false) -> Encounter:
	if not _open(n):
		return null
	encounter.begin_held(self, n, person_for(n), "coopera")
	if not later:
		encounter.talk()
	return encounter


func _open(n: NPC) -> bool:
	if not is_idle() or (n.busy_by != null and not (n.busy_by is Witnesses)):
		return false
	witnesses.begin()
	n.busy_by = null
	_level = 0
	var p := person_for(n)
	var why := calls.reason_for(n, p)
	if not why.is_empty():
		p.reason = why
	encounter = Encounter.new()
	encounter.finished.connect(_on_encounter_finished)
	encounter.custody_requested.connect(_on_custody_requested)
	encounter.fled.connect(_on_fled)
	add_child(encounter)
	return true


func _on_encounter_finished(outcome: String) -> void:
	var e := encounter
	encounter = null
	e.queue_free()
	if outcome != "":
		GameState.service_count("abordagens")
		if not e.has_reason() and not e.found and (e.searched or e.person.reason.is_empty()):
			GameState.service_count("sem_motivo")
		if e.searched:
			GameState.service_count("revistas")
		if e.seized:
			GameState.service_count("apreensoes")
		e.person.stops += 1
		e.person.last_polite = e.polite
		GameState.remember_person(e.person.cid, e.polite)
		if outcome != Encounter.BY_SCENE:
			apply_outcome(outcome, e.person)
	last_outcome = outcome
	witnesses.release()
	_resettle(e.npc, e.person)
	calls.on_encounter_ended(e, outcome)
	_drop_scene(e.person)


func _on_custody_requested(justified: bool) -> void:
	var e := encounter
	encounter = null
	GameState.service_count("abordagens")
	if e.searched:
		GameState.service_count("revistas")
	if not justified:
		GameState.service_count("sem_motivo")
	e.person.stops += 1
	GameState.remember_person(e.person.cid, false)
	custody = Custody.new()
	custody.weak = e.searched and not e.has_reason() and String(e.person.issue.get("tipo", "")) == "objeto"
	custody.ended.connect(_on_custody_ended)
	add_child(custody)
	custody.begin(self, e.npc, e.person, justified, e.ground_text())
	e.queue_free()


func _on_custody_ended(outcome: String) -> void:
	var c := custody
	custody = null
	var what := outcome.get_slice("/", outcome.get_slice_count("/") - 1)       # "distrital/soltura" → "soltura"
	if outcome != "":
		if what.begins_with("conducao"):
			GameState.service_count("conducoes")
		apply_outcome(outcome, c.person)
		for extra in c.extras:
			apply_outcome(extra if extra.contains("/") else "distrital/" + extra, c.person)
	last_outcome = what
	_level = 0
	c.queue_free()
	witnesses.release()
	_resettle(c.npc, c.person)
	calls.on_custody_ended(c.person, what)
	_drop_scene(c.person)


## Quem está sob custódia já está no banco de trás: a plateia se desfaz e o chamado que levou a isso segue adiante.
func on_custody_secured(p: PersonFile) -> void:
	witnesses.release()
	calls.on_custody_secured(p)


## A viatura mais perto daqui, a até `r` metros, em que Ventura pode levar alguém (null: nenhuma).
static func patrol_car(p: Vector3, r: float) -> Vehicle:
	var best: Vehicle = null
	for m in RoadMover.near(p, r):
		var car := m.owner as Vehicle
		if car == null or not car.drivable or not car.has_siren() or not car.visible or car.locked != "" or car.condition <= 0.0 or not car.has_rear():
			continue
		if best == null or car.global_position.distance_squared_to(p) < best.global_position.distance_squared_to(p):
			best = car
	return best


## O que a porta de trás de uma viatura oferece agora (Vehicle.add_rear_handles).
func rear_door_text(car: Vehicle, door: int) -> String:
	return custody.door_text(car, door) if custody != null else ""


func use_rear_door(car: Vehicle, door: int) -> void:
	if custody != null:
		custody.use_door(car, door)


## O motivo que veio de um chamado vale só para aquela abordagem.
func _drop_scene(p: PersonFile) -> void:
	if p.reason.has("scene"):
		p.reason = {}


## Quem estava sendo abordado saiu correndo.
func _on_fled() -> void:
	var e := encounter
	encounter = null
	e.queue_free()
	start_pursuit(e.npc)


## Alguém resiste à algema (ver Struggle): quem chamou ouve `ended`.
func start_struggle(n: NPC, p: PersonFile) -> Struggle:
	end_struggle()
	struggle = Struggle.new()
	add_child(struggle)
	struggle.begin(self, n, p)
	struggle.ended.connect(func(_held: bool) -> void: end_struggle())
	return struggle


func end_struggle() -> void:
	if struggle == null:
		return
	struggle.cancel()
	struggle.queue_free()
	struggle = null


# ------------------------------------------------------------------ perseguição a pé

## Dá para fugir a pé daqui? (fora de missão e com calçada ou beco por perto)
func can_chase(n: NPC) -> bool:
	return can_chase_from(n.global_position)


func can_chase_from(p: Vector3) -> bool:
	return not MissionManager.is_active() and layout.ped.nearest(p, 20.0) >= 0


func start_pursuit(n: NPC) -> Pursuit:
	if not is_idle():
		return null
	witnesses.release()
	GameState.service_count("perseguicoes")
	pursuit = Pursuit.new()
	pursuit.ended.connect(_on_pursuit_ended)
	add_child(pursuit)
	pursuit.begin(self, n, person_for(n))
	return pursuit


func _on_pursuit_ended(outcome: String, how: String) -> void:
	var p := pursuit
	pursuit = null
	p.queue_free()
	last_outcome = outcome
	if outcome == "alcancada":
		_after_chase(p.npc, p.person, how)
		return
	if is_instance_valid(p.npc):
		crowd.settle(p.npc)
	p.person.fled = false
	if outcome == "escapou" and not calls.on_escaped(p.person):
		apply_outcome("fuga_escapou", null)


## Alcançada: a abordagem começa com a pessoa parada. Quem foi segurada já está na frente de
## Ventura; quem parou sozinha espera ele chegar.
func _after_chase(n: NPC, person: PersonFile, how: String) -> void:
	if not _open(n):
		crowd.settle(n)
		return
	if person.reason.is_empty():
		person.reason = {"kind": "fuga", "weak": true}
	var mood := "congela" if how in ["rendeu", "encurralada"] else ("reclama" if person.pride > 0.6 else "coopera")
	encounter.begin_held(self, n, person, mood)
	if how == "segurada":
		encounter.talk()


## Quem correu está longe de onde ia: recomeça o caminho dali, em vez de voltar à rota antiga.
func _resettle(n: NPC, person: PersonFile) -> void:
	if not person.fled:
		return
	person.fled = false
	if String(person.reason.get("kind", "")) == "fuga":
		person.reason = {}
	if is_instance_valid(n) and n.visible and n.busy_by == null:
		crowd.settle(n)


# ------------------------------------------------------------------ arma e confronto

func in_confrontation() -> bool:
	return confrontation != null and confrontation.phase in [Confrontation.Phase.SNEAK, Confrontation.Phase.STANDOFF, Confrontation.Phase.SHOOTOUT]


## Começa um confronto (ver Confrontation.begin). Nulo se já houver outra ocorrência em andamento.
func start_confrontation(spec: Dictionary) -> Confrontation:
	if not is_idle():
		return null
	witnesses.begin()
	confrontation = Confrontation.new()
	confrontation.ended.connect(_on_confrontation_ended)
	add_child(confrontation)
	confrontation.begin(self, spec)
	return confrontation


func _on_confrontation_ended(r: Dictionary) -> void:
	var c := confrontation
	confrontation = null
	witnesses.release()
	last_outcome = String(r.how)
	if r.how != "":
		if int(r.shots) == 0 and int(r.cuffed) > 0:
			GameState.service_count("rendicoes", int(r.cuffed))
		apply_outcome("confronto/" + String(r.how), null)
	c.queue_free()


## Alguém em quem Ventura pode apontar: armado, de pé, num confronto. Com a Enguia, basta estar
## envolvido.
func is_threat(n: Node) -> bool:
	if confrontation == null:
		return false
	return confrontation.is_stunnable(n) if gunplay.weapon().is_stun() else confrontation.is_threat(n)


## Por que não apontar para esta pessoa.
func calm_reason(n: NPC) -> String:
	return confrontation.calm_reason(n) if confrontation != null else "Não é ameaça"


## Motivo de não poder ficar com a arma na mão agora ("" = pode).
func why_not_draw() -> String:
	if not on_duty():
		return "De folga, a arma fica no cofre da base."
	if gunplay.locked != "":
		return gunplay.locked
	if encounter != null or custody != null:
		return "Não há por que sacar a arma agora."
	if pursuit != null:
		return "Quem foge está de mãos vazias. A arma fica no coldre."
	if player.speed_cap < Player.SPRINT or DialogueManager.is_active():
		return "Agora não."
	return ""


## Ventura disparou.
func on_shot(from: Vector3, hit: Dictionary, w: Firearm) -> void:
	if in_confrontation():
		confrontation.on_player_shot(from, hit, w)
		return
	if w.is_stun():
		return
	_scare(from, 45.0)
	_wrong_shots += 1
	if _wrong_shots <= SHOTS_ALLOWED + 1:
		witnesses.peak = maxi(witnesses.peak, _panic.count() if _panic != null else 0)
		apply_outcome("confronto/disparo_sem_motivo", null)
		DialogueManager.bark("ventura", PoliceText.line("confronto/ventura/erro"))
	if _wrong_shots > SHOTS_ALLOWED:
		gunplay.locked = "Sua arma foi recolhida até o fim do plantão."
		gunplay.holster()
		EventBus.notify("A Central mandou recolher sua arma até o fim do plantão.", "negative")


func _scare(at: Vector3, radius: float) -> void:
	if _panic != null and is_instance_valid(_panic) and _panic.active:
		_panic.center = at
		return
	_panic = Panic.start(self, crowd, at, radius)
	get_tree().create_timer(9.0, false).timeout.connect(_panic.calm)


## Arma na mão no meio da rua, sem ameaça nenhuma: as pessoas se afastam e isso pesa.
func _watch_gun(delta: float) -> void:
	_bared_cd = maxf(0.0, _bared_cd - delta)
	if not gunplay.drawn or confrontation != null or not active:
		_bared = 0.0
		return
	var near := crowd.people_near(player.global_position, SCARE_RANGE)
	if near.is_empty():
		return
	_bared += delta
	if _bared < 1.6 or _bared_cd > 0.0:
		return
	_bared_cd = 40.0
	_scare(player.global_position, SCARE_RANGE + 4.0)
	near[0].comment(PoliceText.line("plateia/arma"))
	apply_outcome("confronto/arma_em_punho", null)


func _visit_base() -> void:
	for at in yards:
		if player.global_position.distance_to(at) > BASE_RANGE:
			continue
		if gunplay.restock():
			EventBus.notify("Munição e curativos repostos na base.", "info")
		for m in RoadMover.near(at, WORKSHOP):
			var car := m.owner as Vehicle
			if car != null and car.drivable and car.has_siren() and car.condition < Garage.FINE:
				car.repair()
				EventBus.notify("A oficina da base consertou a viatura.", "positive")


## Novo plantão ou partida: equipamento completo e ficha limpa.
func begin_duty() -> void:
	_wrong_shots = 0
	_bared_cd = 0.0
	gunplay.resupply()
	road.memory.clear()


# ------------------------------------------------------------------ consequências

## Consequências do desfecho de uma abordagem ou custódia (abordagem.json/consequencias) ou, com um prefixo como
## "confronto/", do arquivo com esse nome (PoliceText.PARTS).
func apply_outcome(outcome: String, person: PersonFile, note: String = "", what: String = PoliceText.CAR) -> void:
	var part := outcome.get_slice("/", 0) + "/" if outcome.contains("/") else ""
	var c: Variant = PoliceText.node(part + "consequencias/" + outcome.trim_prefix(part))
	if c is Dictionary:
		apply(c, person, note if note != "" else PoliceText.version(c.registro, what))
		judged.emit(outcome)
	else:
		push_warning("[PoliceDirector] desfecho sem consequência: %s" % outcome)


## Reputação, XP e registro de um desfecho {rep, xp, registro, plateia?, filmado?}, com o peso de
## quem viu.
func apply(c: Dictionary, person: PersonFile = null, note: String = "") -> void:
	var rep: Dictionary = (c.rep as Dictionary).duplicate()
	if witnesses.had_audience() and c.has("plateia"):
		_add(rep, c.plateia)
	if witnesses.filmed and c.has("filmado"):
		_add(rep, c.filmado)
	var total := 0
	for f: String in rep:
		total += int(rep[f])
		GameState.add_reputation(f, int(rep[f]))
	if int(c.xp) > 0:
		GameState.add_xp(int(c.xp))
	var text := note if note != "" else PoliceText.version(c.registro, PoliceText.CAR)
	if person != null and person.name_known:
		text += " · " + person.full_name()
	if witnesses.filmed and (c.has("filmado") or total < 0):
		text += " · filmado por quem passava"
	GameState.service_note(text, place_name(player.global_position), hour(),
		"positivo" if total > 0 else ("negativo" if total < 0 else "neutro"))
	# fora de missão não há pontos de salvamento: guarda a carreira a cada ocorrência
	if not MissionManager.is_active():
		SaveSystem.save_game.call_deferred()


static func _add(into: Dictionary, more: Dictionary) -> void:
	for f: String in more:
		into[f] = int(into.get(f, 0)) + int(more[f])


## "na Rua das Amendoeiras" ou "no Morro do Sabiá" (falas do rádio).
func where(p: Vector3) -> String:
	return "no Morro do Sabiá" if world.district_at(p) == "sabia" else PersonFile.in_street(PersonFile.street_near(layout, p))


## Para que lado fica `dir`, como se fala no bairro de `from` ("rumos" do mapa): {sentido: "praia", de_sentido: "da praia"}.
func toward(from: Vector3, dir: Vector3) -> Dictionary:
	var side := ("s" if dir.z > 0.0 else "n") if absf(dir.z) >= absf(dir.x) else ("e" if dir.x > 0.0 else "w")
	var ways: Dictionary = world.district_info(world.district_at(from)).get("rumos", layout.data.rumos)
	var way := String(ways[side])                 # com o artigo: "a praia", "os trilhos"
	return {"sentido": way.substr(way.find(" ") + 1), "de_sentido": "d" + way}


## "Rua das Amendoeiras, Princesa" ou "Morro do Sabiá".
func place_name(p: Vector3) -> String:
	var id := world.district_at(p)
	var info: Dictionary = world.district_info(id)
	var d := String(info.get("name", ""))
	return d if id == "sabia" else "%s, %s" % [PersonFile.street_near(layout, p), d]
