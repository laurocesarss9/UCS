extends Node
## Executa grafos de diálogo definidos em data/dialogues/*.json.
## Cada fala tem orador, texto, chave de dublagem (vo), próxima fala ou escolhas.
## Escolhas e falas podem aplicar efeitos: flags, reputação, XP, itens e evidências.

signal started(dialogue_id: String)
signal line_started(line: Dictionary)
signal choices_presented(choices: Array)
signal line_finished()
signal finished(dialogue_id: String)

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


func _ready() -> void:
	reload_data()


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


## Avança para a próxima fala (botão do jogador). Ignorado durante escolhas.
func advance() -> void:
	if not is_active() or _awaiting_choice or _timer < 0.2:
		return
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
	_goto(str(c.get("next", "end")))


func stop() -> void:
	active_id = ""
	participants = {}
	current_line = {}
	_awaiting_choice = false
	AudioManager.stop_voice()


## Fala curta fora de diálogo (comentários de NPCs).
func bark(speaker_key: String, text: String) -> void:
	EventBus.subtitle_bark.emit(speaker_name(speaker_key), text, _text_duration(text))


func _process(delta: float) -> void:
	if not is_active() or _awaiting_choice:
		return
	_timer += delta
	if bool(Settings.get_value("game/auto_advance")) and _timer >= _duration:
		_next()


func _next() -> void:
	var lines: Dictionary = dialogues[active_id].get("lines", {})
	var line: Dictionary = lines.get(_line_id, {})
	AudioManager.stop_voice()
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
	var info: Dictionary = characters.get(key, {})
	current_line = {
		"id": line_id,
		"speaker": key,
		"speaker_name": str(info.get("name", key)),
		"color": str(info.get("color", "#f1f3f5")),
		"text": str(line.get("text", "")),
		"vo": str(line.get("vo", "")),
		"choices": _visible_choices(line.get("choices", [])),
	}
	_timer = 0.0
	var vo := AudioManager.voice_stream(current_line["vo"])
	if vo != null:
		AudioManager.play_voice(vo)
		_duration = vo.get_length() + 0.35
	else:
		_duration = _text_duration(current_line["text"])
	_awaiting_choice = not (current_line["choices"] as Array).is_empty()
	line_started.emit(current_line)
	if _awaiting_choice:
		choices_presented.emit(current_line["choices"])


func _finish() -> void:
	var id := active_id
	active_id = ""
	current_line = {}
	_awaiting_choice = false
	finished.emit(id)
	if not is_active():
		participants = {}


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


func _text_duration(text: String) -> float:
	return clampf(1.1 + text.length() * 0.055, 2.2, 9.5)
