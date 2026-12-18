extends Node
## Máquina de objetivos das missões (data/missions/*.json).
##
## Tipos de objetivo: goto, talk, interact, collect, cinematic, wait.
## Cada objetivo pode ter: "requires" (condição por flags), "on_start"/"on_complete"
## (listas de ações), "npc_dialogues" (falas extras liberadas), "checkpoint" (autosave).
## Ações de estado são resolvidas aqui; ações de mundo vão para EventBus.mission_action.

signal mission_started(mission_id: String)
signal objective_started(objective: Dictionary)
signal objective_updated(objective: Dictionary)
signal objective_completed(objective: Dictionary)
signal mission_completed(mission_id: String, summary: Dictionary)

const DIR := "res://data/missions"
const STATE_ACTIONS := ["set_flag", "rep", "xp", "item", "evidence", "notify", "set_chapter"]

var missions: Dictionary = {}
var active_id := ""
var objective_index := -1
var collected: Array[String] = []
var completed_missions: Array[String] = []
var elapsed := 0.0

var _wait_timer := 0.0
var _poll_accum := 0.0
var _start_reputation: Dictionary = {}
var _start_xp := 0
var _loading := false


func _ready() -> void:
	reload_data()
	DialogueManager.finished.connect(_on_dialogue_finished)
	EventBus.interacted.connect(_on_interacted)
	EventBus.evidence_collected.connect(_on_evidence_collected)
	EventBus.cinematic_finished.connect(_on_cinematic_finished)


func reload_data() -> void:
	missions.clear()
	for path in Util.list_json_files(DIR):
		var m: Variant = Util.load_json(path)
		if m is Dictionary and m.has("id"):
			missions[m["id"]] = m


func reset() -> void:
	active_id = ""
	objective_index = -1
	collected.clear()
	elapsed = 0.0
	_wait_timer = 0.0


func is_active() -> bool:
	return active_id != ""


func active_mission() -> Dictionary:
	return missions.get(active_id, {})


func current_objective() -> Dictionary:
	var objs: Array = active_mission().get("objectives", [])
	if objective_index < 0 or objective_index >= objs.size():
		return {}
	return objs[objective_index]


func start_mission(id: String, from_index: int = 0) -> bool:
	if not missions.has(id):
		push_error("[Mission] Missão inexistente: %s" % id)
		return false
	active_id = id
	collected.clear()
	elapsed = 0.0
	_start_reputation = GameState.reputation.duplicate()
	_start_xp = GameState.xp
	GameState.chapter = int(missions[id].get("chapter", 0))
	mission_started.emit(id)
	_enter_objective(from_index)
	return true


# ---------------------------------------------------------------- consultas
## Diálogo que um NPC deve iniciar agora (vazio = conversa genérica).
func get_dialogue_for(npc_id: String) -> String:
	var obj := current_objective()
	if obj.is_empty():
		return ""
	if obj.get("type") == "talk" and obj.get("target") == npc_id:
		return str(obj.get("dialogue", ""))
	var extra: Dictionary = obj.get("npc_dialogues", {})
	if extra.has(npc_id):
		var entry: Variant = extra[npc_id]
		if entry is Dictionary:
			if entry.has("evidence") and GameState.has_evidence(str(entry["evidence"])):
				return ""
			return str(entry.get("dialogue", ""))
		return str(entry)
	return ""


func is_target_active(target_id: String) -> bool:
	var obj := current_objective()
	if obj.is_empty():
		return false
	match str(obj.get("type", "")):
		"talk", "interact", "goto":
			return obj.get("target") == target_id
		"collect":
			return (obj.get("targets", []) as Array).has(target_id) and not collected.has(target_id)
	return false


## Texto do objetivo com progresso ({count}/{total}).
func objective_text(obj: Dictionary = {}) -> String:
	if obj.is_empty():
		obj = current_objective()
	var text := str(obj.get("text", ""))
	if obj.get("type") == "collect":
		var total := (obj.get("targets", []) as Array).size()
		text = text.replace("{count}", str(_collected_count(obj))).replace("{total}", str(total))
	return text


## Marcadores para HUD/minimapa: [{position, kind ("point"|"area"), radius}].
func get_waypoints() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var obj := current_objective()
	if obj.is_empty() or obj.get("hide_waypoint", false):
		return out
	match str(obj.get("type", "")):
		"goto", "talk", "interact":
			var p: Variant = WorldRegistry.get_target_position(str(obj.get("waypoint", obj.get("target", ""))))
			if p != null:
				out.append({"position": p, "kind": "point", "radius": float(obj.get("radius", 3.0))})
		"collect":
			var area: Variant = WorldRegistry.get_target_position(str(obj.get("area", "")))
			if area != null:
				out.append({"position": area, "kind": "area", "radius": float(obj.get("area_radius", 25.0))})
	return out


# ---------------------------------------------------------------- ciclo
func _physics_process(delta: float) -> void:
	if not is_active():
		return
	elapsed += delta
	var obj := current_objective()
	if obj.is_empty():
		return
	match str(obj.get("type", "")):
		"goto":
			_poll_accum += delta
			if _poll_accum >= 0.15:
				_poll_accum = 0.0
				_check_goto(obj)
		"wait":
			_wait_timer -= delta
			if _wait_timer <= 0.0:
				_complete_objective()


func _check_goto(obj: Dictionary) -> void:
	var player := WorldRegistry.player
	if player == null:
		return
	var target: Variant = WorldRegistry.get_target_position(str(obj.get("target", "")))
	if target == null:
		return
	var radius := float(obj.get("radius", 4.0))
	var d: Vector3 = (target as Vector3) - player.global_position
	if Vector2(d.x, d.z).length() <= radius and absf(d.y) < maxf(6.0, radius):
		_complete_objective()


func _enter_objective(index: int) -> void:
	var objs: Array = active_mission().get("objectives", [])
	objective_index = index
	# Pula objetivos cuja condição não se aplica (ramificação narrativa).
	while objective_index < objs.size() and not Util.check_condition(objs[objective_index].get("requires", null), GameState.flags):
		objective_index += 1
	if objective_index >= objs.size():
		_complete_mission()
		return
	var obj: Dictionary = objs[objective_index]
	_wait_timer = float(obj.get("seconds", 0.0))
	_poll_accum = 0.0
	_run_actions(obj.get("on_start", []))
	objective_started.emit(obj)
	if obj.get("announce", true) and not _loading and obj.get("type") != "cinematic":
		EventBus.notify(objective_text(obj), "objective")
	if obj.get("type") == "cinematic":
		EventBus.mission_action.emit({"action": "play_cinematic", "id": str(obj.get("cinematic", "")), "blocking": true})
	elif obj.get("type") == "collect" and _collected_count(obj) >= (obj.get("targets", []) as Array).size():
		_complete_objective.call_deferred()


func _complete_objective() -> void:
	var obj := current_objective()
	if obj.is_empty():
		return
	_run_actions(obj.get("on_complete", []))
	objective_completed.emit(obj)
	var idx := objective_index
	_enter_objective(idx + 1)
	if is_active() and obj.get("checkpoint", true):
		SaveSystem.save_game.call_deferred()


func _complete_mission() -> void:
	var m := active_mission()
	var id := active_id
	if not completed_missions.has(id):
		completed_missions.append(id)
	var rep_delta := {}
	for f: String in GameState.reputation.keys():
		rep_delta[f] = int(GameState.reputation[f]) - int(_start_reputation.get(f, 0))
	var decisions: Array[String] = []
	for entry: Dictionary in m.get("summary_flags", []):
		var v: Variant = GameState.get_flag(str(entry.get("flag", "")))
		if v != null:
			var labels: Dictionary = entry.get("labels", {})
			decisions.append(str(labels.get(str(v), str(v))))
	var summary := {
		"title": str(m.get("title", id)),
		"time": elapsed,
		"evidence": GameState.evidence.size(),
		"decisions": decisions,
		"reputation": rep_delta,
		"xp": GameState.xp - _start_xp,
		"rank": GameState.rank_name(),
		"next": str(m.get("next_text", "")),
	}
	active_id = ""
	objective_index = -1
	mission_completed.emit(id, summary)
	SaveSystem.save_game.call_deferred()


func _collected_count(obj: Dictionary) -> int:
	var n := 0
	for t: Variant in obj.get("targets", []):
		if collected.has(str(t)) or GameState.has_evidence(str(t)):
			n += 1
	return n


# ---------------------------------------------------------------- eventos
func _on_dialogue_finished(dialogue_id: String) -> void:
	var obj := current_objective()
	if obj.get("type") == "talk" and str(obj.get("dialogue", "")) == dialogue_id:
		_complete_objective()


func _on_interacted(target_id: String) -> void:
	var obj := current_objective()
	if obj.get("type") == "interact" and obj.get("target") == target_id:
		_complete_objective()


func _on_evidence_collected(item_id: String) -> void:
	if not collected.has(item_id):
		collected.append(item_id)
	var obj := current_objective()
	if obj.get("type") != "collect":
		return
	if not (obj.get("targets", []) as Array).has(item_id):
		return
	objective_updated.emit(obj)
	var total := (obj.get("targets", []) as Array).size()
	var count := _collected_count(obj)
	if count >= total:
		_complete_objective()
	# o progresso parcial aparece na caixa de objetivo e no cartão de evidência (sem aviso extra)


func _on_cinematic_finished(cinematic_id: String) -> void:
	var obj := current_objective()
	if obj.get("type") == "cinematic" and str(obj.get("cinematic", "")) == cinematic_id:
		_complete_objective()


# ---------------------------------------------------------------- ações
func _run_actions(actions: Array) -> void:
	for a: Dictionary in actions:
		if a.has("if") and not Util.check_condition(a["if"], GameState.flags):
			continue
		var kind := str(a.get("action", ""))
		match kind:
			"set_flag":
				GameState.set_flag(str(a.get("flag", "")), a.get("value", true))
			"rep":
				GameState.add_reputation(str(a.get("faction", "")), int(a.get("delta", 0)))
			"xp":
				GameState.add_xp(int(a.get("amount", 0)))
			"item":
				GameState.add_item(str(a.get("id", "")))
			"evidence":
				GameState.add_evidence(str(a.get("id", "")))
			"notify":
				if not _loading:
					EventBus.notify(str(a.get("text", "")), str(a.get("kind", "info")))
			"set_chapter":
				GameState.chapter = int(a.get("chapter", 0))
			_:
				EventBus.mission_action.emit(a)


# ---------------------------------------------------------------- persistência
func to_dict() -> Dictionary:
	return {
		"active_id": active_id,
		"title": str(active_mission().get("title", "")),
		"objective_index": objective_index,
		"collected": Array(collected),
		"completed": Array(completed_missions),
		"elapsed": elapsed,
		"start_reputation": _start_reputation.duplicate(),
		"start_xp": _start_xp,
	}


func from_dict(d: Dictionary) -> void:
	reset()
	completed_missions.clear()
	for c: Variant in d.get("completed", []):
		completed_missions.append(str(c))
	var id := str(d.get("active_id", ""))
	if id == "" or not missions.has(id):
		return
	active_id = id
	elapsed = float(d.get("elapsed", 0.0))
	for c: Variant in d.get("collected", []):
		collected.append(str(c))
	_start_reputation = d.get("start_reputation", GameState.reputation.duplicate())
	_start_xp = int(d.get("start_xp", GameState.xp))
	_loading = true
	mission_started.emit(id)
	var idx := int(d.get("objective_index", 0))
	# Ao continuar, um objetivo de cinemática é pulado.
	var objs: Array = active_mission().get("objectives", [])
	while idx < objs.size() and str(objs[idx].get("type", "")) == "cinematic":
		idx += 1
	_enter_objective(idx)
	_loading = false
