class_name OperationBot
extends RefCounted
## Joga uma operação (objetivo "confront") inteira com os comandos do jogador: vai a pé até onde a HUD
## manda e, conforme o plano, se anuncia e conversa, entra escondido (SneakBot) ou espera a situação
## explodir; se houver tiros, enfrenta, algema e socorre (FightBot). Com uma máquina ligada (StoryDanger), vai ao botão:
## escondido, quando ninguém olha para lá, ou assim que todos se renderam. Serve ao robô que joga a campanha.

signal moment(id: String)        # hora boa para uma foto

const LIMIT := 420.0
const REACH := 1.1               # chegou ao ponto do caminho
const PRESS := 2.2               # daqui já tenta apertar um botão (m)
const LISTEN := 16.0             # à porta, espera até isto que quem está virado para ela dê as costas (s)

var session: GameSession
var fight: Confrontation
var story: StoryFight
var taken := 0                   # rendidos em silêncio
var spoke := 0                   # conversas do impasse
var clock := 0.0                 # segundos de jogo desde o começo...
var diary: PackedStringArray = []        # ... e o que aconteceu neles

var _sneak: SneakBot
var _gun: FightBot
var _seen_phase := -1
var _since := 0.0                # segundos na fase atual
var _wait := 0.0


func _init(s: GameSession) -> void:
	session = s


## Joga até o fim. Falso se a operação não começou ou não acabou a tempo.
func play() -> bool:
	var tree := session.get_tree()
	var t := 0.0
	while t < 15.0 and not _ready_to_go():
		await tree.physics_frame
		t += session.get_physics_process_delta_time()
	if not _ready_to_go():
		return false
	_gun = FightBot.new(fight, 5)
	_sneak = SneakBot.new(fight)
	var over := [false]
	fight.ended.connect(func(_r: Dictionary) -> void: over[0] = true)
	t = 0.0
	while not over[0] and t < LIMIT:
		var delta := session.get_physics_process_delta_time()
		_tick(delta)
		await tree.physics_frame
		t += delta
	_sneak.stop()
	_gun.stop()
	Input.action_release("sprint")
	taken = _sneak.taken
	return over[0]


func _ready_to_go() -> bool:
	story = session.mission_director.operation
	if story == null or not is_instance_valid(story) or story.fight == null:
		return false
	fight = story.fight
	return fight.grid.is_ready()


func _tick(delta: float) -> void:
	clock += delta
	_since += delta
	if fight.phase != _seen_phase:
		_seen_phase = fight.phase
		_since = 0.0
		_note({Confrontation.Phase.SNEAK: "à espreita", Confrontation.Phase.STANDOFF: "impasse", Confrontation.Phase.SHOOTOUT: "tiros",
			Confrontation.Phase.AFTERMATH: "todos rendidos"}.get(fight.phase, "fim"))
	if DialogueManager.is_active():
		fight.player.input_override = Vector2.ZERO
		_talk(delta)
		return
	if story.danger != null and story.danger.is_running() and not fight.is_staging():
		if _press_button():
			return
		if fight.phase == Confrontation.Phase.AFTERMATH:
			_go_to_button(delta)
			return
	match fight.phase:
		Confrontation.Phase.SNEAK:
			_enter(delta)
		Confrontation.Phase.STANDOFF:
			_hold(delta)
		_:
			if _since > 2.5 and _since - delta <= 2.5:
				moment.emit("tiros" if fight.phase == Confrontation.Phase.SHOOTOUT else "depois")
			_gun.tick(delta)


func _note(what: String) -> void:
	diary.append("%.0f s %s" % [clock, what])


# ------------------------------------------------------------------ entrada

func _enter(delta: float) -> void:
	var cue: Dictionary = story.plan.get("anuncio", {})
	if not cue.is_empty():
		_walk_to(story.at(cue.em), delta)
		return
	var door := _closed_door()
	if door == null:
		_sneak.errand = _button_spot() if story.danger != null and story.danger.is_running() else Vector3.INF
		_sneak.tick(delta)
		if _sneak.taken > taken:
			taken = _sneak.taken
			_note("rendeu um pelas costas")
			moment.emit("rendido_%d" % taken)
		return
	# a porta que a HUD aponta: para na frente, olha para ela e abre
	var out := door.interactable.get_interaction_point() + door.global_transform.basis.z * door._sign * 0.9
	if not _walk_to(out, delta):
		return
	var to := door.interactable.get_interaction_point() - fight.player.global_position
	fight.player.camera_rig.yaw = CityLayout.yaw_from_dir(to)
	fight.player.face_towards(door.interactable.get_interaction_point())
	_wait += delta
	if _wait > 0.8 and (_wait > LISTEN or not _is_facing(door.global_position)):
		_wait = 0.0
		var it := fight.player.interactor
		it.refresh()
		if it.current == door.interactable:
			it.try_interact()


## Alguém lá dentro está virado para este lugar?
func _is_facing(at: Vector3) -> bool:
	return fight.active_foes().any(func(w: Opponent) -> bool:
		var to := (at - w.position()).slide(Vector3.UP)
		return to.length() < Opponent.SIGHT * 1.5 and (-w.npc.global_transform.basis.z).angle_to(to) < deg_to_rad(75.0))


## Porta fechada junto do lugar que a HUD aponta (nula se já dá para entrar).
func _closed_door() -> Door:
	var at: Variant = WorldRegistry.get_target_position(String(story.plan.alvo))
	for id: String in story.def.get("portas", []):
		var d := session.entities.door(id)
		if at != null and d != null and not d.is_open and d.global_position.distance_to(at) < 3.0:
			return d
	return null


## Anda pela malha. Verdadeiro quando chega.
func _walk_to(to: Vector3, delta: float) -> bool:
	var d := to - fight.player.global_position
	d.y = 0.0
	if d.length() < REACH:
		fight.player.input_override = Vector2.ZERO
		return true
	if (_gun._i >= _gun._path.size() or _gun._goal != to) and not _gun._go(to):
		_gun._path = fight.way_in(fight.player.global_position, to)          # ainda fora da malha do lugar
	if _gun._i < _gun._path.size():
		fight.player.camera_rig.yaw = CityLayout.yaw_from_dir(_gun._path[_gun._i] - fight.player.global_position)
	fight.player.input_override = Vector2.ZERO
	_gun._walk(delta)
	return false


# ------------------------------------------------------------------ a máquina

## O lugar de onde se aperta o botão da máquina.
func _button_spot() -> Vector3:
	return fight.grid.point_of(fight.grid.nearest_free(story.danger.line.switch.get_interaction_point()))


## Ao alcance da mão, aperta. Verdadeiro se apertou.
func _press_button() -> bool:
	var button := story.danger.line.switch
	var at := button.get_interaction_point()
	if fight.phase == Confrontation.Phase.SHOOTOUT or fight.player.global_position.distance_to(at) > PRESS:
		return false
	fight.player.face_towards(at)
	var hand := fight.player.interactor
	hand.refresh()
	if hand.current != button:
		return false
	fight.player.input_override = Vector2.ZERO
	_note("chegou ao botão")
	moment.emit("botao")
	hand.try_interact()
	return true


func _go_to_button(delta: float) -> void:
	if _walk_to(_button_spot(), delta):
		var at := story.danger.line.switch.get_interaction_point()
		fight.player.camera_rig.yaw = CityLayout.yaw_from_dir(at - fight.player.global_position)


# ------------------------------------------------------------------ impasse

## Quem veio conversar conversa; quem entrou rápido segura a posição e espera o que vier.
func _hold(delta: float) -> void:
	fight.player.input_override = Vector2.ZERO
	if _since > 1.5 and _since - delta <= 1.5:
		moment.emit("impasse")
	if str(GameState.get_flag(String(story.def.variante), "")) == "frente" or _since < 3.2:
		return
	if fight.can_talk():
		spoke += 1
		fight.order()
	elif fight.leader() != null:
		_walk_to(fight.leader().position(), delta)


func _talk(delta: float) -> void:
	_wait += delta
	if _wait < (0.7 if DialogueManager.is_awaiting_choice() else 0.35):
		return
	_wait = 0.0
	if not DialogueManager.is_awaiting_choice():
		DialogueManager.advance()
		return
	var choices: Array = DialogueManager.current_line.get("choices", [])
	var best := 0
	if fight.parley != null:
		moment.emit("escolhas")
		for i in choices.size():
			var act := String(choices[i].get("act", ""))
			if act != "parar" and fight.parley._gain(act) > fight.parley._gain(String(choices[best].get("act", ""))):
				best = i
	session.ui.dialogue_box.call("_pick", best)
