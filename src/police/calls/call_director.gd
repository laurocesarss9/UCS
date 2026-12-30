class_name CallDirector
extends Node
## A Central do rádio. De patrulha (fora de missão, sem abordagem em andamento), de tempos em tempos
## chega um chamado: um tipo que faça sentido na hora, a alguns quarteirões. O jogador atende ou
## deixa passar; atendendo, o CallScene do tipo cuida do que acontece no lugar. Um por vez.
##
## Ação "radio": atende o chamado oferecido; sem oferta, pergunta à Central se há algo por perto;
## segurada durante um chamado, desiste dele.

signal offered(scene: CallScene)
signal closed(kind: String, outcome: String)

enum State { QUIET, OFFER, ACTIVE }

const FIRST := 20.0                    # começo do plantão livre
const GAP := [40.0, 85.0]              # segundos entre um chamado e outro
const OFFER_TIME := 22.0
const HOLD_TIME := 1.0                 # segurar o rádio para desistir
const ASK_COOLDOWN := 45.0
const ARRIVE_LIMIT := 210.0            # sem ninguém no local, o chamado passa para outra equipe
const WHEELS := 40.0                   # com a viatura a esta distância, os chamados vêm de mais longe (m)

var police: PoliceDirector
var enabled := true                    # sorteio automático (testes e capturas desligam)
var state := State.QUIET
var scene: CallScene
var time_left := 0.0                   # da oferta
var hold := 0.0                        # 0..1: segurando o rádio para desistir (−1 = ainda não soltou)
var last_kind := ""
var last_outcome := ""

var _next := 45.0
var _ask_cd := 0.0
var _recent: Array[String] = []
var _closing: Array[CallScene] = []
var _was_mission := false


func setup(p: PoliceDirector) -> void:
	name = "Central"
	police = p


## Primeiro chamado do plantão livre: logo no começo.
func begin_shift() -> void:
	_recent.clear()
	_next = FIRST


func _physics_process(delta: float) -> void:
	for i in range(_closing.size() - 1, -1, -1):
		if _closing[i].step_closing(delta):
			_closing[i].queue_free()
			_closing.remove_at(i)
	if not police.active:
		return
	_ask_cd = maxf(0.0, _ask_cd - delta)
	if MissionManager.is_active():
		_was_mission = true
		if state != State.QUIET:
			cancel()
		return
	if _was_mission:
		_was_mission = false
		_next = maxf(_next, float(GAP[0]))
	match state:
		State.QUIET:
			if enabled and police.on_duty() and police.is_idle() and police.can_talk():
				_next -= delta
				if _next <= 0.0:
					offer()
		State.OFFER:
			if not DialogueManager.is_active():
				time_left -= delta
			if time_left <= 0.0:
				_ignored()
		State.ACTIVE:
			scene.step(delta)
			if state == State.ACTIVE:
				_step_active(delta)


## O que fazer agora no chamado em andamento (HUD).
func status_text() -> String:
	if scene.entered and police.player.ride != null and scene.radio_text() == "":
		return scene.on_wheels()
	return scene.status_text()


func _step_active(delta: float) -> void:
	if not scene.entered and scene.elapsed > float(scene.def.get("limite", ARRIVE_LIMIT)):
		police.radio("expirou", [["central", CallBook.fill(String(scene.def.expirou), scene.words) if scene.def.has("expirou")
			else CallBook.radio("expirou", scene.words)]])
		GameState.service_count("chamados_perdidos")
		scene.finish("")
		return
	if police.can_talk() and scene.radio_text() == "" and police.confrontation == null and Input.is_action_pressed("radio"):
		if hold >= 0.0:
			hold = minf(1.0, hold + delta / HOLD_TIME)
		if hold >= 1.0:
			hold = 0.0
			give_up()
	else:
		hold = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("radio") or event.is_echo() or not police.can_talk():
		return
	if police.refuses_work():
		get_viewport().set_input_as_handled()
		return
	match state:
		State.QUIET:
			ask()
		State.OFFER:
			accept()
		State.ACTIVE:
			if scene.radio_text() != "":
				scene.radio_pressed()
	get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ oferta

## Escolhe e anuncia um chamado (ou o tipo dado). Falso se não houver lugar para nenhum por perto.
func offer(kind: String = "") -> bool:
	if state != State.QUIET or not police.active or not police.on_duty():
		return false
	var banned: Array[String] = []
	for attempt in (1 if kind != "" else 4):
		var k := kind if kind != "" else _draw(banned)
		if k == "":
			break
		var s := make(k)
		police.world_root.add_child(s)
		if s.prepare(self, k, police.player.global_position):
			_announce(s)
			return true
		s.queue_free()
		banned.append(k)
	_next = 15.0
	return false


func _announce(s: CallScene) -> void:
	scene = s
	state = State.OFFER
	time_left = OFFER_TIME
	_recent.append(s.kind)
	if _recent.size() > 2:
		_recent.pop_front()
	AudioManager.play_sfx("radio_chamado", -4.0)
	scene.finished.connect(_on_scene_finished)
	police.radio("chamado", [["central", CallBook.fill(String(CallBook.pick(s.def.central, "central/" + s.kind)), s.words)]])
	offered.emit(s)


func _draw(banned: Array[String]) -> String:
	var h := police.hour()
	var total := 0.0
	var weights := {}
	var wheels := on_wheels()
	for k: String in CallBook.types():
		if banned.has(k) or _recent.has(k) or not CallBook.open_at(k, h) or bool(CallBook.type(k).get("viatura", false)) and not wheels:
			continue
		if GameState.service_total("chamados") < int(CallBook.type(k).get("depois_de", 0)):
			continue
		weights[k] = float(CallBook.type(k).get("peso", 1.0))
		total += weights[k]
	var x := randf() * total
	for k: String in weights:
		x -= float(weights[k])
		if x <= 0.0:
			return k
	return ""


static func make(kind: String) -> CallScene:
	match kind:
		"som_alto":
			return CallNoise.new()
		"discussao":
			return CallDispute.new()
		"furto":
			return CallTheft.new()
		"perdida":
			return CallLost.new()
		"mal_subito":
			return CallMedical.new()
		"ronda":
			return CallPatrol.new()
		"denuncia":
			return CallReport.new()
		"assalto":
			return CallRobbery.new()
		"carro_furtado":
			return CallStolenCar.new()
		"batida":
			return CallCrash.new()
	push_error("[CallDirector] tipo de chamado sem cena: %s" % kind)
	return CallScene.new()


func accept() -> void:
	if state != State.OFFER:
		return
	state = State.ACTIVE
	hold = -1.0          # o mesmo toque que atende não pode já ir desistindo
	police.witnesses.begin()
	police.radio_net.clear()
	police.radio("aceite", [["ventura", CallBook.radio("aceite" if police.player.ride != null else "aceite_a_pe")]])
	scene.accept()


func _ignored() -> void:
	GameState.service_count("chamados_perdidos")
	police.radio("sem_resposta", [["central", CallBook.radio("sem_resposta")]])
	scene.abort()
	_quiet()


## Pergunta à Central se há algo por perto.
func ask() -> void:
	if _ask_cd > 0.0:
		return
	_ask_cd = ASK_COOLDOWN
	police.radio("pedir", [["ventura", CallBook.radio("pedir")]])
	if police.is_idle():
		_next = minf(_next, 5.0)
	else:
		police.radio("nada", [["central", CallBook.radio("nada")]])


# ------------------------------------------------------------------ fim

func give_up() -> void:
	if state != State.ACTIVE:
		return
	police.radio("desistir", [["ventura", CallBook.radio("desistir")], ["central", CallBook.radio("resposta_recusa")]])
	GameState.service_count("chamados_perdidos")
	GameState.add_reputation("corporacao", -1)
	scene.finish("")


func _on_scene_finished(outcome: String) -> void:
	var s := scene
	last_kind = s.kind
	last_outcome = outcome
	_closing.append(s)
	_quiet()
	if outcome != "":
		GameState.service_count("chamados")
		police.apply(s.def.desfechos[outcome])
		police.radio("encerrar", s.goodbye(outcome))
	if police.is_idle():
		police.witnesses.release()
	closed.emit(s.kind, outcome)


func _quiet() -> void:
	scene = null
	state = State.QUIET
	hold = 0.0
	_next = randf_range(GAP[0], GAP[1])


## Desfaz tudo na hora, sem consequências (teletransporte, missão, fim da partida).
func cancel() -> void:
	if scene != null:
		scene.abort()
	for s in _closing:
		s.abort()
	_closing.clear()
	_quiet()


# ------------------------------------------------------------------ consultas

## Ventura está na viatura, ou com ela por perto?
func on_wheels() -> bool:
	return police.player.ride != null or PoliceDirector.patrol_car(police.player.global_position, WHEELS) != null


## É por este carro que a Central procura?
func wants_car(c: TrafficCar) -> bool:
	return state == State.ACTIVE and scene.entered and scene.wants_car(c)


func on_stop_ended(stop: TrafficStop, outcome: String) -> void:
	if state == State.ACTIVE and scene.entered:
		scene.on_stop_ended(stop, outcome)


## A viatura bateu num carro parado por causa de um chamado, em andamento ou recém-encerrado.
func on_car_struck(c: TrafficCar) -> void:
	for s in _closing + ([scene] if state == State.ACTIVE else []):
		s.on_car_struck(c)


## Motivo que o chamado em andamento dá para parar alguém.
func reason_for(n: NPC, p: PersonFile) -> Dictionary:
	return scene.reason_for(n, p) if state == State.ACTIVE and scene.entered else {}


func on_encounter_ended(e: Encounter, outcome: String) -> void:
	if state == State.ACTIVE and scene.entered:
		scene.on_encounter_ended(e, outcome)


## Quem foi algemado já está na viatura: o que o chamado ainda pede pode ser feito antes de ir à delegacia.
func on_custody_secured(p: PersonFile) -> void:
	if state == State.ACTIVE and scene.entered:
		scene.on_custody_secured(p)


func on_custody_ended(p: PersonFile, outcome: String) -> void:
	if state == State.ACTIVE and scene.entered:
		scene.on_custody_ended(p, outcome)


## Alguém escapou numa perseguição a pé. Verdadeiro se era assunto do chamado (ele decide o que fica).
func on_escaped(p: PersonFile) -> bool:
	return state == State.ACTIVE and scene.entered and scene.on_escaped(p)


## Quanto a cena chama a atenção de quem passa (−1 = nada).
func audience() -> int:
	return scene.audience if state == State.ACTIVE and scene.entered else -1
