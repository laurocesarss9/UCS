class_name CarCrash
extends Node
## Batida da viatura num carro do trânsito. O motorista desce, olha o estrago e espera Ventura. Assumir, mandar
## para a perícia, empurrar a culpa ou ir embora: cada saída muda o que pensam dele. A caminho de um chamado,
## com a sirene ligada, basta avisar a Central.
##
## Numa moto que levou o tranco e não caiu é igual: a pessoa a apoia no descanso, tira o capacete e desce. Se caiu, não há
## conversa: é socorro (Accident).
##
## De folga, no carro dele, quem assume a culpa paga o conserto do outro, com o que tiver na carteira.

signal resolved(outcome: String)

const MARKER := "batida"
const DIALOGUE := "batida"
const FLEE_DIST := 75.0
const FLEE_TIME := 1.5
const PATIENCE := 50.0                  # sem Ventura por perto, o motorista desiste e liga ele mesmo
const STAY := 16.0
const DAZED := 9.0                      # m/s: o motorista sai tonto
const REPAIR := 18.0                    # o conserto do outro custa isto por m/s da batida (R$)...
const NOTES := 10                       # ... em notas de tanto

enum Phase { STOPPING, GETTING_OFF, OUT, WAITING, TALKING, BACK }

var director: PoliceDirector
var player: Player
var other: TrafficCar
var car: Vehicle                        # a viatura ou, de folga, o carro de Ventura
var npc: NPC
var person: PersonFile
var phase := Phase.STOPPING
var strength := 0.0
var with_siren := false
var was_still := false

var _t := 0.0
var _away := 0.0
var _alone := 0.0
var _asked := false
var _outcome := ""
var _cost := 0                          # o que Ventura paga do bolso se assumir a culpa agora (R$; 0: nada)
var _wreck: Vehicle
var _file: CarFile                      # o que se sabe dele, e as palavras: carro ou moto
var _back: BackToCar                    # o motorista a caminho do volante
var _lines := {}
var _def := {}


func begin(p_director: PoliceDirector, p_other: TrafficCar, p_car: Vehicle, p_strength: float) -> void:
	name = "Batida"
	director = p_director
	player = director.player
	other = p_other
	car = p_car
	strength = p_strength
	with_siren = car.siren_on
	was_still = other.was_still
	other.tended = true
	_wreck = other.body.awake
	_file = CarFile.of(other, "princesa", director.layout)
	director.witnesses.begin()
	director.witnesses.lines.assign(PoliceText.fitting(PoliceText.node("direcao/plateia_batida"), PoliceText.CAR))
	DialogueManager.choice_made.connect(_on_choice)
	DialogueManager.finished.connect(_on_talk_over)
	DialogueManager.stopped.connect(_on_talk_over)


func add(more: float) -> void:
	strength = maxf(strength, more)


func place() -> Vector3:
	return _wreck.global_position if is_instance_valid(_wreck) else player.global_position


func status_text() -> String:
	match phase:
		Phase.WAITING, Phase.OUT, Phase.GETTING_OFF:
			var who := _file.either("o motorista", "quem pilota")
			return "Pare, desça e fale com " + who if player.ride != null else "Fale com " + who
	return ""


## Uma fala dele (ou para ele), com as palavras deste veículo.
func _line(path: String) -> String:
	return PoliceText.line("direcao/" + path, person, _file.words())


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_wreck):
		_finish("")
		return
	_t += delta
	if phase != Phase.BACK:
		director.witnesses.watch(place(), 1)
	match phase:
		Phase.STOPPING:
			if _wreck.is_parked() and _t > 1.0 or _t > 6.0:
				_step_out()
		Phase.GETTING_OFF:
			if npc.seating == null:
				_go_look(npc.global_position)
		Phase.OUT:
			if not npc.is_walking() or _t > 6.0:
				phase = Phase.WAITING
				npc.hold(_wreck.global_position)
				npc.rig.pose = "palms" if strength < DAZED else "tired"
		Phase.WAITING:
			if player.global_position.distance_to(npc.global_position) < 7.0 and player.ride == null:
				npc.face_point(player.global_position)
				npc.rig.look_target = player.head_position()
		Phase.BACK:
			if _back.tick(delta):
				_drive_off()
			return
	if phase != Phase.TALKING:
		_watch_leaving(delta)


## O motorista abre a porta e sai; de moto, passa a perna e deixa o capacete no banco.
func _step_out() -> void:
	npc = director.road.bring_out(other)
	person = npc.person
	npc.busy_by = self
	npc.rig.mood = "irritado" if strength < DAZED else "dor"
	_wreck.manned = false
	_wreck.refresh_lights()
	if _file.bike:
		phase = Phase.GETTING_OFF
		npc.place(_wreck.global_position, _wreck.rotation.y, false)
		npc.sit_in(_wreck, 0, true)
		npc.get_out(_wreck.exit_spot(1))
		return
	var at := _wreck.door_point(0)
	at.y = director.layout.floor_at(at)
	npc.place(at, CityLayout.yaw_from_dir(_wreck.global_transform.basis.x * signf(_wreck.to_local(at).x)))
	_wreck.swing_door(0)
	_go_look(at)


## De `at`, ao lado do carro, vai olhar onde amassou.
func _go_look(at: Vector3) -> void:
	phase = Phase.OUT
	_t = 0.0
	var side := signf(_wreck.to_local(at).x)
	var local := _wreck.to_local(car.global_position)
	var spot := at
	for z: float in [signf(local.z) * _wreck.dims.z * 0.34, signf(local.z) * _wreck.dims.z * 0.18]:
		var p := _wreck.global_transform * Vector3((_wreck.dims.x * 0.5 + 0.6) * side, 0.0, z)
		p.y = director.layout.floor_at(p)
		if npc.fits_at(p):
			spot = p
			break
	npc.walk_path(PackedVector3Array([at, spot]), false, 1.3)
	WorldRegistry.set_marker(MARKER, spot, {"kind": "point", "label": _file.either("Motorista", "Motociclista")})
	npc.comment(_line("batida/" + ("tonto" if strength >= DAZED else ("desce_parado" if was_still else ("desce_sirene" if with_siren else "desce")))))


## Ventura foi embora? A caminho de um chamado e com a sirene, é aviso; senão, é fuga.
func _watch_leaving(delta: float) -> void:
	var d := player.global_position.distance_to(place())
	_away = _away + delta if d > FLEE_DIST else 0.0
	_alone = _alone + delta if d > STAY else 0.0
	if _away < FLEE_TIME and _alone < PATIENCE:
		return
	var at := {"na_rua": director.where(place()), "veiculo": _file.words().veiculo}
	if car.siren_on and director.calls.state == CallDirector.State.ACTIVE:
		director.radio("batida", [["ventura", PoliceText.line("direcao/ventura/batida_chamado", null, at)],
			["central", PoliceText.line("direcao/central/batida_chamado", null, at)]])
		_end("batida_chamado")
		return
	director.radio("batida", [["central", PoliceText.line("direcao/central/batida_fuga", null, at)]])
	_end("batida_fugiu")


# ------------------------------------------------------------------ conversa

func npc_prompt(_n: NPC) -> String:
	if phase not in [Phase.OUT, Phase.WAITING] or player.ride != null or DialogueManager.is_active():
		return ""
	return person.format(_file.either("Falar com {o} motorista", "Falar com {o} motociclista"))


func npc_interacted(n: NPC, _by: Node) -> void:
	if npc_prompt(n) == "":
		return
	phase = Phase.TALKING
	WorldRegistry.clear_marker(MARKER)
	npc.hold(player.global_position)
	npc.rig.pose = "idle"
	player.face_towards(npc.global_position)
	director.gunplay.holster(true)
	var kind := "fala_parado" if was_still else ("fala_sirene" if with_siren else "fala")
	_lines = {"start": {"speaker": "pessoa", "text": _line("batida/" + kind), "next": "hub"}}
	_build_hub()
	_def = {"start": "start", "speakers": {"pessoa": {"name": person.label()}}, "lines": _lines}
	DialogueManager.start_inline(DIALOGUE, _def, {"pessoa": npc, "ventura": player})


func _build_hub() -> void:
	var list: Array = []
	if not _asked:
		list.append({"text": person.format("Perguntar se {ele} se machucou"), "act": "perguntar"})
	list.append({"text": "Assumir a culpa e " + _amends(), "act": "assumir"})
	list.append({"text": "Anotar tudo e deixar com a perícia", "act": "registrar"})
	list.append({"text": person.format("Dizer que a culpa foi {dele}"), "act": "empurrar"})
	for c: Dictionary in list:
		c["next"] = "resposta"
	_lines["hub"] = {"speaker": "", "text": _line("batida/gesto"), "choices": list}


## Como se conserta o estrago: de serviço, pela corporação; de folga, com o dinheiro de Ventura (_cost), até onde houver.
func _amends() -> String:
	_cost = 0
	if director.on_duty():
		return "registrar o conserto"
	var bill := int(snappedf(strength * REPAIR, NOTES))
	_cost = mini(GameState.money, bill)
	if _cost == 0:
		return "deixar o telefone"
	return ("pagar o conserto (%s)" if _cost == bill else "pagar com o que tem na carteira (%s)") % Util.money(_cost)


func _amended() -> String:
	if director.on_duty():
		return "batida_assumiu"
	return "batida_pagou" if _cost > 0 else "batida_telefone"


func _on_choice(id: String, c: Dictionary) -> void:
	if id != DIALOGUE or phase != Phase.TALKING:
		return
	var act := String(c.get("act", ""))
	var last := "end"
	match act:
		"perguntar":
			_asked = true
			last = "hub"
		"assumir", "registrar", "empurrar":
			_outcome = {"assumir": _amended(), "registrar": "batida_registrou", "empurrar": "batida_empurrou"}[act]
	var path := act + ("_sirene" if act == "empurrar" and with_siren else "")
	_lines["resposta"] = {"speaker": "ventura", "text": _line("ventura/batida_" + path), "next": "r2"}
	_lines["r2"] = {"speaker": "pessoa", "text": _line("batida/" + ("tonto_responde" if act == "perguntar" and strength >= DAZED else path)), "next": last}
	if act == "assumir":
		_lines["r2"]["moods"] = {"pessoa": "alivio"}
	_build_hub()


func _on_talk_over(id: String) -> void:
	if id != DIALOGUE or phase != Phase.TALKING:
		return
	if _outcome == "":
		phase = Phase.WAITING                 # a conversa foi interrompida: continua esperando
		_t = 0.0
		return
	_end(_outcome)


# ------------------------------------------------------------------ fim

## Desfecho decidido: o motorista volta para o carro e vai embora (ou espera o guincho, se não anda mais).
func _end(outcome: String) -> void:
	_outcome = outcome
	if outcome == "batida_pagou" and GameState.spend(_cost):
		EventBus.notify("Conserto %s: %s" % [_file.either("do carro", "da moto"), Util.money(-_cost)], "money")
	director.apply_outcome("direcao/" + outcome, person, "", _file.words().veiculo)
	WorldRegistry.clear_marker(MARKER)
	director.witnesses.release()
	if npc == null:
		_drive_off()
		return
	phase = Phase.BACK
	npc.held = false
	npc.rig.look_target = null
	npc.rig.mood = ""
	if _wreck.condition <= Traffic.WRECK:
		npc.comment(_line("batida/guincho"))
		_drive_off()
		return
	_back = BackToCar.new(npc, _wreck, 1.3)


func _drive_off() -> void:
	if npc != null:
		if _wreck.condition <= Traffic.WRECK:
			if npc.seating != null:
				npc.stand_free()
			director.crowd.reattach(npc)
		else:
			_wreck.manned = true
			director.crowd.dismiss(npc, false)
		npc = null
	_finish(_outcome)


func _finish(outcome: String) -> void:
	set_physics_process(false)
	other.tended = false
	other.calm_t = 0.0
	WorldRegistry.clear_marker(MARKER)
	resolved.emit(outcome)


## A moto foi ao chão com quem ia nela: não há mais conversa, há alguém para socorrer (Accident). Devolve essa pessoa; nulo,
## se ela ainda era o boneco da malha.
func give_up() -> NPC:
	var n := npc
	npc = null
	director.witnesses.release()
	_finish("")
	return n


## Desfaz na hora, sem consequências.
func cancel() -> void:
	director.witnesses.release()
	if npc != null and is_instance_valid(npc):
		director.crowd.dismiss(npc, false)
		npc = null
	_finish("")
