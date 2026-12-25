class_name Custody
extends Node
## Alguém algemado sob a guarda de Ventura. Com a viatura por perto, a pessoa vai no banco de trás (CustodyRide) até a
## delegacia ou a base mais perto (CustodyDesk). Sem viatura, ou se Ventura preferir, o rádio pede apoio (SupportUnit) e a entrega
## ao policial que chega encerra a condução. A pé, ela anda junto (TrailFollower) ou espera com o parceiro enquanto
## Ventura busca o carro, e dá para voltar atrás e soltar. Deixá-la sozinha e bater com ela dentro têm consequência.

signal ended(outcome: String)

const ESCORT_SPEED := 2.7
const WAIT_RANGE := 9.0                # além disso a pessoa para e espera
const LOST_RANGE := 38.0               # sozinha, some...
const GUARD_RANGE := 260.0             # ... e com o parceiro junto dela, espera até esta distância
const CAR_RANGE := 90.0                # viatura até aqui: vai nela; mais longe, pede apoio (m)
const STATION := 45.0                  # da porta de onde se entrega: já chegou (m)
const COMPLAIN := 22.0                 # sozinha na viatura, reclama; depois isso conta contra Ventura...
const NEGLECT := 75.0
const RESCUE := 200.0                  # ... e, por fim, outra equipe vem abrir a porta (s)
const BUMP := 3.6                      # batida que assusta quem não tem como se segurar...
const HURT := 8.0                      # ... e a que machuca (m/s)
const DIALOGUE := "custodia"
const HANDOVER := "entrega"
const RADIO := "apoio"
const MARKER := "custodia"

var director: PoliceDirector
var npc: NPC
var person: PersonFile
var player: Player
var justified := false
var ground := ""                       # motivo da condução, em uma frase
var weak := false                      # achado em revista sem motivo: vale menos
var hurt := false                      # machucou-se na viatura
var extras: Array[String] = []         # o que mais pesa no fim (distrital.json/consequencias)
var follower: TrailFollower
var ride: CustodyRide
var talk: CustodyTalk
var support: SupportUnit
var desk: CustodyDesk                  # para onde se leva a pessoa

var _over := false
var _radio_timer := 1.4                # até decidir como a pessoa vai
var _own: Vehicle                      # a viatura de Ventura, se está por perto
var _look := 0.0
var _alone := 0.0
var _warned := false
var _told := false                     # a Central já sabe que a pessoa vai para a delegacia
var _handing := false
var _wish := ""                        # o que Ventura escolheu na conversa com ela
var _stays := false                    # espera com o parceiro, até Ventura trazer a viatura...
var _fetched := false                  # ... em que ele já entrou


func begin(p_director: PoliceDirector, p_npc: NPC, p_person: PersonFile, p_justified: bool, p_ground: String) -> void:
	name = "Custodia"
	director = p_director
	npc = p_npc
	person = p_person
	player = director.player
	justified = p_justified
	ground = p_ground
	director.crowd.detach(npc)
	npc.busy_by = self
	npc.hold()
	npc.rig.pose = "cuffed"
	npc.rig.look_target = null
	follower = TrailFollower.new(npc, player)
	ride = CustodyRide.new(npc, player)
	ride.boarded.connect(_on_boarded)
	ride.stepped_out.connect(_on_stepped_out)
	talk = CustodyTalk.new(self)
	player.speed_cap = ESCORT_SPEED
	DialogueManager.finished.connect(_on_dialogue_finished)
	DialogueManager.choice_made.connect(_on_choice)
	for d in director.desks:
		d.received.connect(_on_received)
	_pick_desk()


## Como a condução começou: "justa", "fraca" (o que a justifica veio de uma revista sem motivo) ou "abuso".
func standing() -> String:
	return "abuso" if not justified else ("fraca" if weak else "justa")


## Uma coisa a mais que vai pesar no fim.
func note(what: String) -> void:
	if not extras.has(what):
		extras.append(what)


# ------------------------------------------------------------------ conversa com a pessoa

func npc_prompt(_n: NPC) -> String:
	return "" if _over or _handing or ride.step != CustodyRide.Step.ON_FOOT or DialogueManager.is_active() else "Falar com %s (sob custódia)" % person.first_name


func npc_interacted(n: NPC, _by: Node) -> void:
	if npc_prompt(n) == "":
		return
	npc.face_point(player.global_position)
	_wish = ""
	var choices := [{"text": "“A viatura já tá vindo. Vamos devagar.”" if support != null else "“Vamos devagar.”", "act": "vamos", "next": "end"}]
	if support == null:
		if _own != null and not _stays and director.partner.covers(npc):
			choices.append({"text": "“Espera aqui com %s. Eu trago a viatura.”" % director.partner.first_name, "act": "espera", "next": "end"})
		choices.append({"text": "Pedir uma viatura de apoio pelo rádio", "act": "apoio", "next": "end"})
	choices.append({"text": "Tirar as algemas e soltar", "act": "soltar", "next": "b"})
	DialogueManager.start_inline(DIALOGUE, {
		"speakers": {"pessoa": {"name": person.first_name, "color": "#C9CED6"}},
		"start": "a",
		"lines": {
			"a": {"speaker": "pessoa", "text": PoliceText.line("conducao", person), "choices": choices},
			"b": {"speaker": "ventura", "text": PoliceText.line("ventura/soltar", person), "next": "c", "sfx": "algema"},
			"c": {"speaker": "pessoa", "text": PoliceText.line("resposta/soltura", person), "next": "end"},
		},
	}, {"pessoa": npc, "ventura": player})


func _on_choice(id: String, c: Dictionary) -> void:
	if id == DIALOGUE:
		_wish = String(c.get("act", ""))


# ------------------------------------------------------------------ ciclo

func _physics_process(delta: float) -> void:
	if _over:
		return
	ride.tick(delta)
	talk.tick(delta)
	_look -= delta
	if _look <= 0.0:
		_look = 0.4
		_own = ride.car if ride.is_aboard() else director.patrol_car(npc.global_position, CAR_RANGE * (1.4 if _own != null else 1.0))
		_pick_desk()
	if _radio_timer > 0.0:
		_radio_timer -= delta
		if _radio_timer <= 0.0:
			if DialogueManager.is_active():
				_radio_timer = 0.5
			else:
				_choose_way()
	if ride.is_aboard():
		_watch_car(delta)
	elif not ride.is_busy():
		_escort(delta)
	if _over:
		return
	if support != null:
		WorldRegistry.set_marker("apoio", support.meeting_point(), {"label": "Viatura", "kind": "point"})
	_mark()


## Já está na porta de quem recebe? É só entrar. A viatura está logo ali? Vai nela. Senão, apoio.
func _choose_way() -> void:
	if support == null and _near_station():
		EventBus.notify("Leve %s até %s." % [person.first_name, desk.counter_text], "objective")
	elif _own != null or support != null:
		EventBus.notify("Leve %s até a viatura e abra a porta de trás." % person.first_name, "objective")
	else:
		call_support()


## Vai para a delegacia ou a base mais perto. Depois do aviso no rádio, só muda se Ventura parar na porta de outra.
func _pick_desk() -> void:
	if _handing:
		return
	for d in director.desks:
		var near := player.global_position.distance_to(d.arrival())
		if near < STATION or desk == null or not _told and near < player.global_position.distance_to(desk.arrival()):
			desk = d


## A pé: anda junto; se Ventura se afasta, espera.
func _escort(delta: float) -> void:
	var d := npc.global_position.distance_to(player.global_position)
	if player.ride != null:
		_fetched = true
	elif _fetched and d < WAIT_RANGE:
		_wait_here(false)                   # voltou com a viatura
	var away := _stays or player.ride != null or d > WAIT_RANGE
	var covered := director.partner.covers(npc)
	player.speed_cap = INF if away and covered else ESCORT_SPEED
	var wait := _stays or player.ride != null or away and not _behind_player_moving(d) or DialogueManager.is_active() and DialogueManager.active_id != RADIO
	if player.ride != null or follower.stopped and not wait and WalkProbe.clear(npc.get_world_3d().direct_space_state, npc.global_position, player.global_position):
		follower.reset()                    # de volta para buscar: não refaz as voltas que Ventura deu
	follower.stopped = wait
	follower.tick(delta)
	if away and not _warned:
		_warned = true
		if covered or director.partner.is_around():
			EventBus.notify("%s fica com %s até você voltar." % [director.partner.first_name, person.first_name], "info")
		else:
			EventBus.notify("%s ficou para trás. Volte para buscar." % person.first_name, "info")
	elif not away and d < WAIT_RANGE - 2.0:
		_warned = false
	if d > (GUARD_RANGE if covered else LOST_RANGE):
		_end("fuga_custodia")


func _wait_here(on: bool) -> void:
	_stays = on
	_fetched = false


## Um pouco de folga para quem corre ou sobe escada: só para de vez se Ventura se afasta.
func _behind_player_moving(d: float) -> bool:
	return d < WAIT_RANGE + 3.0 and not follower.stopped


## No banco de trás: ninguém fica trancado sozinho no sol à toa.
func _watch_car(delta: float) -> void:
	if not is_instance_valid(ride.car) or not ride.car.visible:
		ride.drop()
		_on_stepped_out()
		return
	if ride.car.condition <= 0.0 and support == null and _radio_timer <= 0.0 and not DialogueManager.is_active():
		EventBus.notify("A viatura não anda mais. Tire %s dela e espere o apoio." % person.first_name, "negative")
		call_support()
	var kept := player.ride == ride.car or player.global_position.distance_to(ride.car.global_position) < WAIT_RANGE + 4.0 \
		or director.partner.keeps(ride.car.global_position) or director.road.is_busy()
	var before := _alone
	_alone = maxf(0.0, _alone - delta * 3.0) if kept else _alone + delta
	if before < COMPLAIN and _alone >= COMPLAIN:
		EventBus.notify("%s está sozinh%s na viatura. Não demore." % [person.first_name, "a" if person.gender == "f" else "o"], "negative")
		talk.shout([["pessoa", talk.line("sozinho")]])
	elif before < NEGLECT and _alone >= NEGLECT:
		note("largou_no_carro")
		talk.shout([["pessoa", talk.line("sozinho")]])
	elif _alone > RESCUE:
		EventBus.notify("Outra equipe abriu a viatura e levou %s." % person.first_name, "negative")
		_end("distrital/esqueceu_no_carro")


## Precisa de alguém junto porque Ventura não está?
func needs_guard() -> bool:
	if ride.is_busy():
		return false
	if ride.is_aboard():
		return player.ride == null and player.global_position.distance_to(ride.car.global_position) > WAIT_RANGE + 4.0
	return _stays or player.ride != null or npc.global_position.distance_to(player.global_position) > WAIT_RANGE


# ------------------------------------------------------------------ a viatura de Ventura

## O que a porta de trás oferece agora ("" = nada).
func door_text(car: Vehicle, door: int) -> String:
	if _over or _handing or ride.is_busy() or DialogueManager.is_active():
		return ""
	if ride.is_aboard():
		return "Tirar %s da viatura" % person.first_name if car == ride.car else ""
	if car.locked != "" or car.condition <= 0.0 or not ride.can_reach(car, door):
		return ""
	return "Pôr %s no banco de trás" % person.first_name


func use_door(car: Vehicle, door: int) -> void:
	if door_text(car, door) == "":
		return
	if ride.is_aboard():
		ride.take_out(door)
		talk.shout([["ventura", talk.line("porta/tira")]])
	else:
		ride.put_in(car, door)
		talk.shout([["ventura", talk.line("porta/poe")]])


## Por que não dá para sair com este carro agora ("" = pode): com alguém algemado na calçada, só se o parceiro ficar.
func why_not_drive(car: Vehicle) -> String:
	if ride.is_aboard():
		return "" if car == ride.car else "%s está na outra viatura." % person.first_name
	if ride.is_busy():
		return "Espere %s sentar." % person.first_name
	if director.partner.covers(npc):
		return ""
	return ("Ponha %s no banco de trás antes de sair." if car.has_rear() else "Com %s sob custódia, não dá para sair de moto.") % person.first_name


func _on_boarded() -> void:
	_wait_here(false)
	player.speed_cap = INF
	_alone = 0.0
	ride.car.crashed.connect(_on_crashed)
	ride.car.dunked.connect(_on_dunked)
	talk.on_board()
	if support != null:
		support.dismiss()
		support = null
		WorldRegistry.clear_marker("apoio")
		_tell_central("cancela_apoio")
	elif not _told:
		_tell_central("a_caminho")
	director.on_custody_secured(person)


func _tell_central(what: String) -> void:
	_told = true
	var ext := {"na_rua": director.where(player.global_position), "destino": desk.on_radio}
	director.radio(RADIO, [["ventura", talk.line(what + "/ventura", ext)], ["central", talk.line(what + "/central", ext)]])


func _on_stepped_out() -> void:
	_leave_car()
	npc.rig.pose = "cuffed"
	follower.reset()
	follower.stopped = false
	_warned = false
	player.speed_cap = ESCORT_SPEED
	talk.on_foot()


func _leave_car() -> void:
	if is_instance_valid(ride.car) and ride.car.crashed.is_connected(_on_crashed):
		ride.car.crashed.disconnect(_on_crashed)
		ride.car.dunked.disconnect(_on_dunked)


func _on_dunked() -> void:
	_on_crashed(HURT, Vector3.ZERO, null)


## Quem está algemado não tem como se segurar.
func _on_crashed(strength: float, _point: Vector3, _other: Object) -> void:
	if _over or strength < BUMP:
		return
	if strength < HURT:
		talk.shout([["pessoa", talk.line("batida/leve")]])
		return
	if not hurt:
		EventBus.notify("%s se machucou na batida." % person.first_name, "negative")
	hurt = true
	talk.shout([["pessoa", talk.line("batida/forte")], ["ventura", talk.line("batida/ventura")]])


# ------------------------------------------------------------------ rádio e viatura de apoio

func call_support() -> void:
	if support != null or _over:
		return
	support = SupportUnit.new()
	director.world_root.add_child(support)
	if not support.request(director.layout, director.crowd, npc.global_position):
		support.queue_free()
		support = null
		_end("conducao_justa" if justified else "conducao_abusiva")
		return
	support.delivery = func() -> Dictionary:
		if _over or _handing or ride.step != CustodyRide.Step.ON_FOOT or npc.global_position.distance_to(support.meeting_point()) > SupportUnit.RECEIVE_RANGE:
			return {}
		return {"npc": npc, "prompt": "Entregar %s a %s" % [person.first_name, support.officer_name]}
	support.delivery_requested.connect(_hand_over)
	support.ready_to_receive.connect(func() -> void:
		if not DialogueManager.is_active():
			DialogueManager.bark_as(support.officer_name, PoliceText.line("apoio/chegada", person), support.officer))
	director.radio(RADIO, [
		["ventura", PoliceText.line("apoio/chamado", person)],
		["central", PoliceText.line("apoio/a_caminho", person, {"rua": support.street})],
	])


func _hand_over() -> void:
	if _handing or _over:
		return
	_handing = true
	if hurt:
		note("ferida_assumiu")            # quem chega vê a viatura batida
	var ext := {"motivo_conducao": ground}
	var tail := "justa" if justified else "abuso"
	DialogueManager.start_inline(HANDOVER, {
		"speakers": {"oficial": {"name": support.officer_name, "color": "#8FB7FF"},
			"pessoa": {"name": person.first_name, "color": "#C9CED6"}},
		"start": "a",
		"lines": {
			"a": {"speaker": "ventura", "text": PoliceText.line("apoio/relato_justo" if justified else "apoio/relato_abuso", person, ext), "next": "b"},
			"b": {"speaker": "oficial", "text": PoliceText.line("apoio/entrega_" + tail, person), "next": "end"},
		},
	}, {"oficial": support.officer, "ventura": player})


func _on_dialogue_finished(id: String) -> void:
	if _over:
		return
	if id == HANDOVER:
		support.take(npc)
		support = null      # segue sozinha e se remove
		_end({"justa": "conducao_justa", "fraca": "conducao_achado_fraco", "abuso": "conducao_abusiva"}[standing()])
	elif id == DIALOGUE:
		match _wish:
			"vamos":
				_wait_here(false)
			"espera":
				_wait_here(true)
			"apoio":
				_wait_here(false)
				call_support()
			"soltar":
				_release()


func _release() -> void:
	npc.rig.pose = "idle"
	director.crowd.reattach(npc)
	if support != null:
		support.dismiss()
		support = null
	_end("soltura" if not justified else "pendencia_ignorada")


# ------------------------------------------------------------------ na delegacia, na base e no hospital

## Alguém atende a pessoa: a conversa começou, foi interrompida ou acabou.
func on_desk(on: bool) -> void:
	_handing = on
	npc.hold()


## Saiu da emergência com o machucado visto (HealthCare). Quem a receber depois lê isso no papel.
func treated() -> void:
	hurt = false
	note(HealthCare.NOTE)
	on_desk(false)


func _on_received(outcome: String) -> void:
	if not _over and _handing:
		if support != null:
			support.dismiss()
			support = null
		_end(outcome)


func _near_station() -> bool:
	return player.global_position.distance_to(desk.arrival()) < STATION


# ------------------------------------------------------------------ o que mostrar

func status_text() -> String:
	var who := person.first_name
	if ride.is_busy():
		return "%s %s" % [who, "desce da viatura" if ride.step == CustodyRide.Step.GETTING_OUT else "entra na viatura"]
	if ride.is_aboard():
		if _near_station():
			return "Pare %s e desça" % desk.stop_text if player.ride != null else "Abra a porta de trás para %s descer" % who
		if ride.car.condition <= 0.0:
			return "A viatura não anda mais: tire %s dela" % who
		return "No banco de trás · leve à %s" % desk.title if player.ride != null else "Na viatura · assuma o volante"
	if support != null:
		return "Leve até %s, na %s" % [support.officer_name, support.street] if support.is_ready() else "Viatura a caminho da %s" % support.street
	if _near_station():
		return "Leve %s até %s" % [who, desk.counter_text]
	if player.ride != null:
		return "%s espera com %s: encoste perto deles" % [who, director.partner.first_name]
	if _stays:
		return "Traga a viatura: %s espera com %s" % [who, director.partner.first_name]
	return "Leve até a viatura" if _own != null else "Pedindo apoio pelo rádio..."


## O marcador do próximo passo: a viatura, a porta da delegacia (ou da base) ou quem atende lá.
func _mark() -> void:
	var to := Vector3.INF
	var label := ""
	if ride.is_busy():
		pass
	elif ride.is_aboard():
		if player.ride == ride.car or not _near_station():
			to = desk.arrival() if player.ride == ride.car else ride.car.global_position
			label = desk.title if player.ride == ride.car else "Viatura"
	elif player.ride != null:
		to = npc.global_position
		label = person.first_name
	elif _near_station():
		to = desk.counter()
		label = desk.counter_label
	elif _own != null and support == null:
		to = _own.global_position
		label = "Viatura"
	if to.is_finite():
		WorldRegistry.set_marker(MARKER, to, {"kind": "point", "label": label})
	else:
		WorldRegistry.clear_marker(MARKER)


# ------------------------------------------------------------------ fim

func _end(outcome: String) -> void:
	if _over:
		return
	_close()
	if outcome in ["fuga_custodia", "distrital/esqueceu_no_carro"]:
		ride.drop()
		npc.rig.pose = "idle"
		director.crowd.dismiss(npc, true)
		if support != null:
			support.dismiss()
			support = null
	ended.emit(outcome)


## Interrompe sem consequências (teletransporte, fim da partida).
func cancel() -> void:
	if _over:
		return
	_close()
	if DialogueManager.active_id in [DIALOGUE, HANDOVER, StationDesk.TALK, HandoverPost.TALK, HealthCare.TALK]:
		DialogueManager.stop()
	ride.drop()
	if support != null:
		support.remove_now()
		support = null
	director.crowd.dismiss(npc, false)
	ended.emit("")


func _close() -> void:
	_over = true
	player.speed_cap = INF
	_leave_car()
	WorldRegistry.clear_marker("apoio")
	WorldRegistry.clear_marker(MARKER)


func _exit_tree() -> void:
	for d in director.desks:
		if d.received.is_connected(_on_received):
			d.received.disconnect(_on_received)
	for s: Array in [[DialogueManager.finished, _on_dialogue_finished], [DialogueManager.choice_made, _on_choice]]:
		if (s[0] as Signal).is_connected(s[1]):
			(s[0] as Signal).disconnect(s[1])
