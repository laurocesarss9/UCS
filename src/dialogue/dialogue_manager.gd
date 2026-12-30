extends Node
## Executa grafos de diálogo definidos em data/dialogues/*.json.
## Cada fala tem orador, texto, chave de dublagem (vo), próxima fala ou escolhas.
## Escolhas e falas podem aplicar efeitos: flags, reputação, XP, itens e evidências.
##
## Encenação (opcional em cada fala): "poses" {orador: pose}, "moods" {orador: expressão do rosto, que
## fica até mudar ou a conversa acabar}, "sfx", "shot": "wide" (plano aberto) ou "close" (fechado no rosto) e "hold": segundos em
## cena sem texto, que avançam sozinhos (revista, algemas, entrega de um objeto).
##
## Diálogos ao vivo: start_inline() roda um grafo montado em código (abordagens, chamados). Quem o
## criou ouve choice_made e line_started e pode trocar falas e escolhas enquanto ele roda; "speakers"
## no grafo dá nome e cor a quem não está em characters.json.

signal started(dialogue_id: String)
signal line_started(line: Dictionary)
signal choices_presented(choices: Array)
signal choice_made(dialogue_id: String, choice: Dictionary)
signal line_finished()
signal finished(dialogue_id: String)
signal stopped(dialogue_id: String)      # interrompido no meio (teletransporte, chamado cancelado): não conclui nada

const DIR := "res://data/dialogues"
const CHARACTERS_PATH := "res://data/narrative/characters.json"

var dialogues: Dictionary = {}
var characters: Dictionary = {}
var active_id := ""
var participants: Dictionary = {}   # chave do orador -> Node3D (para a câmera de conversa)
var current_line: Dictionary = {}
var history: Array[Dictionary] = []

var _line_id := ""
var _timer := 0.0
var _duration := 3.0
var _awaiting_choice := false
var _inline: Dictionary = {}        # ids de diálogos ao vivo (apagados ao terminar)
var _voice: Node3D                  # quem está falando agora (o corpo dele)
var _moody: Array[HumanoidRig] = [] # quem está com uma expressão pedida pela conversa
var _bark_left := 0.0               # segundos até a fala solta de agora acabar


func _ready() -> void:
	reload_data()
	EventBus.subtitle_bark.connect(func(_who: String, text: String, seconds: float) -> void: _bark_left = seconds if text != "" else 0.0)


func reload_data() -> void:
	dialogues.clear()
	for path in Util.list_json_files(DIR):
		var d: Variant = Util.load_json(path)
		if d is Dictionary:
			var group: Dictionary = d.get("dialogues", {})
			for id: String in group.keys():
				dialogues[id] = group[id]
	var c: Variant = Util.load_json(CHARACTERS_PATH)
	if c is Dictionary:
		characters = c.get("characters", {})


func has_dialogue(id: String) -> bool:
	return dialogues.has(id)


func is_active() -> bool:
	return active_id != ""


func is_awaiting_choice() -> bool:
	return _awaiting_choice


func speaker_name(key: String) -> String:
	return str(characters.get(key, {}).get("name", key))


func start(id: String, parts: Dictionary = {}) -> bool:
	if not dialogues.has(id):
		push_error("[Dialogue] Diálogo inexistente: %s" % id)
		return false
	if is_active():
		stop()
	active_id = id
	participants = parts
	started.emit(id)
	_goto(str(dialogues[id].get("start", "start")))
	return true


## Diálogo montado em código. O grafo é usado por referência: pode mudar enquanto roda.
func start_inline(id: String, def: Dictionary, parts: Dictionary = {}) -> bool:
	dialogues[id] = def
	_inline[id] = true
	return start(id, parts)


## Avança para a próxima fala (botão do jogador). Ignorado durante escolhas e cenas ("hold").
func advance() -> void:
	if not is_active() or _awaiting_choice or _timer < 0.2 or current_line.get("hold", 0.0) > 0.0:
		return
	_next()


## A cena sem fala ("hold") acabou antes do tempo previsto: segue para a próxima.
func end_hold() -> void:
	if is_active() and float(current_line.get("hold", 0.0)) > 0.0:
		_next()


func choose(index: int) -> void:
	if not is_active() or not _awaiting_choice:
		return
	var choices: Array = current_line.get("choices", [])
	if index < 0 or index >= choices.size():
		return
	var c: Dictionary = choices[index]
	_apply_effects(c)
	history.append({"dialogue": active_id, "line": _line_id, "choice": str(c.get("text", ""))})
	_awaiting_choice = false
	AudioManager.play_ui("confirm")
	line_finished.emit()
	var id := active_id
	choice_made.emit(id, c)
	if active_id == id:
		_goto(str(c.get("next", "end")))


## Interrompe a conversa no meio, sem concluir (quem espera `finished` não avança).
func stop() -> void:
	var id := active_id
	_forget_inline(id)
	active_id = ""
	participants = {}
	current_line = {}
	_awaiting_choice = false
	AudioManager.stop_voice()
	hush()
	_clear_moods()
	if id != "":
		stopped.emit(id)


## Fala curta fora de diálogo (comentários de NPCs).
func bark(speaker_key: String, text: String) -> void:
	bark_as(speaker_name(speaker_key), text, body_of(speaker_key))


## A boca de quem fala (`body`: NPC ou Player; null = voz fora de cena) acompanha o texto por até
## `seconds`. `vo`: a dublagem, se houver, dá a duração exata. Só uma pessoa fala de cada vez.
func voice(body: Node3D, text: String, seconds: float, vo: AudioStream = null) -> void:
	hush()
	var rig := HumanoidRig.of(body)
	if rig == null or text == "":
		return
	_voice = rig
	if vo != null:
		rig.say(text, vo.get_length(), true)
	else:
		rig.say(text, seconds)


## Quem estava falando se cala.
func hush() -> void:
	if is_instance_valid(_voice):
		(_voice as HumanoidRig).hush()
	_voice = null


## Quem é, em cena, o dono desta chave: o participante da conversa, Ventura ou alguém da história.
func body_of(speaker_key: String) -> Node3D:
	var n: Variant = participants.get(speaker_key)
	if n is Node3D and is_instance_valid(n):
		return n
	if speaker_key == "ventura":
		return WorldRegistry.player
	for id: String in WorldRegistry.entities:
		var e: Variant = WorldRegistry.entities[id]
		if is_instance_valid(e) and e is NPC and (e as NPC).character_key == speaker_key and (e as NPC).is_visible_in_tree():
			return e
	return null


## Fala curta de alguém fora do elenco, com o nome dado. `body`: quem mexe a boca.
func bark_as(who: String, text: String, body: Node3D = null) -> void:
	EventBus.subtitle_bark.emit(who, text, reading_time(text))
	voice(body, text, reading_time(text) - 0.4)


## Alguém está dizendo alguma coisa na rua agora? (quem não tem pressa espera a vez)
func is_barking() -> bool:
	return _bark_left > 0.0


func _process(delta: float) -> void:
	_bark_left = maxf(0.0, _bark_left - delta)
	if not is_active() or _awaiting_choice:
		return
	_timer += delta
	var hold := float(current_line.get("hold", 0.0))
	if hold > 0.0:
		if _timer >= hold:
			_next()
	elif bool(Settings.get_value("game/auto_advance")) and _timer >= _duration:
		_next()


func _next() -> void:
	var lines: Dictionary = dialogues[active_id].get("lines", {})
	var line: Dictionary = lines.get(_line_id, {})
	AudioManager.stop_voice()
	hush()
	line_finished.emit()
	_goto(str(line.get("next", "end")))


func _goto(line_id: String) -> void:
	if not is_active():
		return
	var lines: Dictionary = dialogues[active_id].get("lines", {})
	var guard := 0
	while lines.has(line_id) and lines[line_id].has("branch") and guard < 16:
		line_id = _resolve_branch(lines[line_id]["branch"])
		guard += 1
	if line_id == "" or line_id == "end" or not lines.has(line_id):
		_finish()
		return
	_line_id = line_id
	var line: Dictionary = lines[line_id]
	_apply_effects(line.get("effects", {}))
	var key := str(line.get("speaker", ""))
	var info: Dictionary = (dialogues[active_id].get("speakers", {}) as Dictionary).get(key, characters.get(key, {}))
	current_line = {
		"id": line_id,
		"speaker": key,
		"speaker_name": str(info.get("name", key)),
		"color": str(info.get("color", "#f1f3f5")),
		"text": str(line.get("text", "")),
		"vo": str(line.get("vo", "")),
		"choices": _visible_choices(line.get("choices", [])),
		"hold": float(line.get("hold", 0.0)),
		"shot": str(line.get("shot", "")),
		"stage": str(line.get("stage", "")),
		"note": str(line.get("note", "")),
	}
	_timer = 0.0
	var vo := AudioManager.voice_stream(current_line["vo"])
	if vo != null:
		AudioManager.play_voice(vo)
		_duration = vo.get_length() + 0.35
	else:
		_duration = reading_time(current_line["text"])
	_awaiting_choice = not (current_line["choices"] as Array).is_empty()
	_set_poses(line.get("poses", {}))
	_set_moods(line.get("moods", {}))
	voice(body_of(key), current_line["text"], _duration - 0.5, vo)
	if str(line.get("sfx", "")) != "":
		AudioManager.play_sfx(str(line["sfx"]), float(line.get("sfx_db", 0.0)))
	line_started.emit(current_line)
	if _awaiting_choice:
		choices_presented.emit(current_line["choices"])


func _finish() -> void:
	var id := active_id
	active_id = ""
	current_line = {}
	_awaiting_choice = false
	hush()
	_clear_moods()
	finished.emit(id)
	if active_id != id:
		_forget_inline(id)
	if not is_active():
		participants = {}


func _forget_inline(id: String) -> void:
	if _inline.erase(id):
		dialogues.erase(id)


## Poses dos participantes nesta fala.
func _set_poses(poses: Dictionary) -> void:
	for key: String in poses:
		var n: Variant = participants.get(key)
		if n is NPC:
			(n as NPC).set_pose(str(poses[key]))
		elif n is Player:
			(n as Player).rig.pose = str(poses[key])


## Expressão de cada participante, desta fala em diante ("" volta à que a pose sugere).
func _set_moods(moods: Dictionary) -> void:
	for key: String in moods:
		var rig := HumanoidRig.of(body_of(key))
		if rig != null:
			rig.mood = str(moods[key])
			if not rig in _moody:
				_moody.append(rig)


func _clear_moods() -> void:
	for rig in _moody:
		if is_instance_valid(rig):
			rig.mood = ""
	_moody.clear()


func _resolve_branch(branch: Array) -> String:
	for b: Dictionary in branch:
		if Util.check_condition(b.get("if", null), GameState.flags):
			return str(b.get("next", "end"))
	return "end"


func _visible_choices(choices: Array) -> Array:
	var out: Array = []
	for c: Dictionary in choices:
		if Util.check_condition(c.get("if", null), GameState.flags):
			out.append(c)
	return out


func _apply_effects(e: Dictionary) -> void:
	if e.has("set"):
		for k: String in e["set"].keys():
			GameState.set_flag(k, e["set"][k])
	if e.has("rep"):
		for f: String in e["rep"].keys():
			GameState.add_reputation(f, int(e["rep"][f]))
	if e.has("xp"):
		GameState.add_xp(int(e["xp"]))
	if e.has("item"):
		var items: Variant = e["item"]
		for it: Variant in (items if items is Array else [items]):
			GameState.add_item(str(it))
	if e.has("evidence"):
		GameState.add_evidence(str(e["evidence"]))
	if e.has("notify"):
		EventBus.notify(str(e["notify"]), "info")


## Segundos para ler uma fala (duração das legendas e do avanço automático).
func reading_time(text: String) -> float:
	return clampf(1.1 + text.length() * 0.055, 2.2, 9.5)
