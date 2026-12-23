class_name Custody
extends Node
## Alguém algemado sob a guarda de Ventura: anda junto (TrailFollower), o rádio pede uma viatura
## (SupportUnit) e a entrega ao policial de apoio encerra a condução. No caminho dá para voltar
## atrás e soltar a pessoa. Deixar a pessoa sozinha tem consequência.

signal ended(outcome: String)

const ESCORT_SPEED := 2.7
const WAIT_RANGE := 9.0            # além disso a pessoa para e espera
const LOST_RANGE := 38.0           # sozinha, some...
const GUARD_RANGE := 160.0         # ... e com o parceiro junto dela, espera até esta distância
const DIALOGUE := "custodia"
const HANDOVER := "entrega"
const RADIO := "apoio"

var director: PoliceDirector
var npc: NPC
var person: PersonFile
var player: Player
var justified := false
var ground := ""                   # motivo da condução, em uma frase
var weak := false                  # achado em revista sem motivo: vale menos
var follower: TrailFollower
var support: SupportUnit

var _over := false
var _talk := 14.0
var _radio_timer := 1.4
var _warned := false
var _handing := false
var _releasing := false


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
	player.speed_cap = ESCORT_SPEED
	DialogueManager.finished.connect(_on_dialogue_finished)
	DialogueManager.choice_made.connect(_on_choice)


func npc_prompt(_n: NPC) -> String:
	return "" if _over or _handing or DialogueManager.is_active() else "Falar com %s (sob custódia)" % person.first_name


func npc_interacted(_n: NPC, _by: Node) -> void:
	if _over or _handing:
		return
	npc.face_point(player.global_position)
	DialogueManager.start_inline(DIALOGUE, {
		"speakers": {"pessoa": {"name": person.first_name, "color": "#C9CED6"}},
		"start": "a",
		"lines": {
			"a": {"speaker": "pessoa", "text": PoliceText.line("conducao", person), "choices": [
				{"text": "“A viatura já tá vindo. Vamos devagar.”", "next": "end"},
				{"text": "Tirar as algemas e soltar", "act": "soltar", "next": "b"},
			]},
			"b": {"speaker": "ventura", "text": PoliceText.line("ventura/soltar", person), "next": "c", "sfx": "algema"},
			"c": {"speaker": "pessoa", "text": PoliceText.line("resposta/soltura", person), "next": "end"},
		},
	}, {"pessoa": npc, "ventura": player})


func _on_choice(id: String, c: Dictionary) -> void:
	if id == DIALOGUE and String(c.get("act", "")) == "soltar":
		_releasing = true


func _physics_process(delta: float) -> void:
	if _over:
		return
	var d := npc.global_position.distance_to(player.global_position)
	if _radio_timer > 0.0:
		_radio_timer -= delta
		if _radio_timer <= 0.0:
			if DialogueManager.is_active():
				_radio_timer = 0.5
			else:
				_call_support()
	follower.stopped = d > WAIT_RANGE and not _behind_player_moving(d) or DialogueManager.is_active() and DialogueManager.active_id != RADIO
	follower.tick(delta)
	if d > WAIT_RANGE and not _warned:
		_warned = true
		if director.partner.is_around():
			EventBus.notify("%s fica com %s até você voltar." % [director.partner.first_name, person.first_name], "info")
		else:
			EventBus.notify("%s ficou para trás. Volte para buscar." % person.first_name, "info")
	elif d < WAIT_RANGE - 2.0:
		_warned = false
	if d > (GUARD_RANGE if director.partner.covers(npc) else LOST_RANGE):
		_end("fuga_custodia")
		return
	_talk -= delta
	if _talk <= 0.0 and d < 6.0 and not DialogueManager.is_active():
		_talk = randf_range(16.0, 28.0)
		npc.comment(PoliceText.line("conducao", person), person.first_name)
	if support != null:
		WorldRegistry.set_marker("apoio", support.meeting_point(), {"label": "Viatura", "kind": "point"})


## Um pouco de folga para quem corre ou sobe escada: só para de vez se Ventura se afasta.
func _behind_player_moving(d: float) -> bool:
	return d < WAIT_RANGE + 3.0 and not follower.stopped


# ------------------------------------------------------------------ rádio e viatura

func _call_support() -> void:
	support = SupportUnit.new()
	director.world_root.add_child(support)
	if not support.request(director.layout, director.crowd, npc.global_position):
		support.queue_free()
		support = null
		_end("conducao_justa" if justified else "conducao_abusiva")
		return
	support.delivery = func() -> Dictionary:
		if _over or _handing or npc.global_position.distance_to(support.meeting_point()) > SupportUnit.RECEIVE_RANGE:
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
		_end(_handover_outcome())
	elif id == DIALOGUE and _releasing:
		npc.rig.pose = "idle"
		director.crowd.reattach(npc)
		if support != null:
			support.dismiss()
			support = null
		_end("soltura" if not justified else "pendencia_ignorada")


func _handover_outcome() -> String:
	if not justified:
		return "conducao_abusiva"
	return "conducao_achado_fraco" if weak else "conducao_justa"


func _end(outcome: String) -> void:
	if _over:
		return
	_over = true
	player.speed_cap = INF
	WorldRegistry.clear_marker("apoio")
	if outcome == "fuga_custodia":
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
	_over = true
	if DialogueManager.active_id in [DIALOGUE, HANDOVER]:
		DialogueManager.stop()
	player.speed_cap = INF
	WorldRegistry.clear_marker("apoio")
	if support != null:
		support.remove_now()
		support = null
	director.crowd.dismiss(npc, false)
	ended.emit("")


func _exit_tree() -> void:
	if DialogueManager.finished.is_connected(_on_dialogue_finished):
		DialogueManager.finished.disconnect(_on_dialogue_finished)
	if DialogueManager.choice_made.is_connected(_on_choice):
		DialogueManager.choice_made.disconnect(_on_choice)
