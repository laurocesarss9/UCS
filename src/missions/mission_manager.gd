extends Node
## Máquina de objetivos das missões (data/missions/*.json).
##
## Tipos de objetivo: goto, talk, interact, collect, cinematic, wait, confront, watch, chase.
## Cada objetivo pode ter: "requires" (condição por flags), "on_start"/"on_complete"
## (listas de ações), "npc_dialogues" (conversas opcionais: {dialogue, evidence, if, then: [ações]}),
## "checkpoint" (autosave).
## Ações de estado são resolvidas aqui; ações de mundo vão para EventBus.mission_action. Com "ao_continuar", a ação só
## vale ao abrir um jogo salvo: refaz o que a cinemática pulada teria feito (onde Ventura está, quem está com ele).
##
## "confront" entrega o objetivo a uma operação (StoryFight, data/police/operacoes.json): ela diz o que
## a HUD pede a cada momento (set_hint) e avisa o fim. Se Ventura cair, a missão roda "on_retry", leva o
## jogador a "retry_at" e volta ao objetivo "retry"; um jogo salvo no meio da operação também recomeça dali.
##
## "watch" o entrega a uma vigia (StoryWatch, data/police/vigias.json), que também diz o que a HUD pede e avisa o fim;
## salva no meio, recomeça do início. "chase" faz o mesmo com uma perseguição de carro (StoryChase, data/police/fugas.json):
## ela sempre termina, com ou sem quem fugia, e as flags dela dizem como.
##
## "goto" com "car" (id da viatura): longe do destino e a pé, a HUD aponta para ela ("car_text"), se der para dirigi-la.
## Com "on_foot", só vale chegar a pé: quem para na porta recebe "park_text". Dá para ir de qualquer jeito, inclusive
## andando.
##
## "setup" liga objetivos a um cenário de "setups" ({enter, leave}: portões, quem está em cena,
## operação no bairro). Vale para o trecho todo, é refeito ao continuar um jogo salvo e desfeito na saída.

signal mission_started(mission_id: String)
signal objective_started(objective: Dictionary)
signal objective_updated(objective: Dictionary)
signal objective_completed(objective: Dictionary)
signal mission_completed(mission_id: String, summary: Dictionary)

const DIR := "res://data/missions"
const STATE_ACTIONS := ["set_flag", "rep", "xp", "item", "evidence", "notify", "set_chapter"]
const GUIDED := ["confront", "watch", "chase"]      # objetivos conduzidos por um módulo, que diz o que pedir (set_hint)
const CAR_FROM := 70.0              # destino mais longe que isto: vale a pena ir de viatura (m)

var missions: Dictionary = {}
var active_id := ""
var objective_index := -1
var collected: Array[String] = []
var completed_missions: Array[String] = []
var elapsed := 0.0

var _setup := ""                    # cenário em vigor
var _hint := {}                     # {text, target}: o que a operação em andamento pede agora
var _leg := ""                      # num "goto" com viatura: "entrar" nela, "descer" dela ou "" (a caminho)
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
	EventBus.operation_finished.connect(_on_operation_finished)
	EventBus.watch_finished.connect(_on_watch_finished)
	EventBus.chase_finished.connect(_on_chase_finished)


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
	_setup = ""
	_hint = {}
	_leg = ""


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
			if not Util.check_condition(entry.get("if"), GameState.flags):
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
		"confront", "watch", "chase":
			return target_id != "" and str(_hint.get("target", "")) == target_id
	return false


## Texto do objetivo com progresso ({count}/{total}).
func objective_text(obj: Dictionary = {}) -> String:
	if obj.is_empty():
		obj = current_objective()
	var text := str(obj.get("text", ""))
	if obj.get("type") in GUIDED and str(_hint.get("text", "")) != "" and obj.get("id") == current_objective().get("id"):
		return str(_hint["text"])
	if _leg != "" and obj.get("type") == "goto" and obj.get("id") == current_objective().get("id"):
		return str(obj.get("car_text", "Entre na viatura")) if _leg == "entrar" else str(obj.get("park_text", "Pare a viatura e desça"))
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
			var to := str(obj.get("waypoint", obj.get("target", "")))
			var p: Variant = WorldRegistry.get_target_position(to if _leg != "entrar" else str(obj.car))
			if p != null:
				out.append({"position": p, "kind": "point", "radius": float(obj.get("radius", 3.0))})
		"collect":
			var area: Variant = WorldRegistry.get_target_position(str(obj.get("area", "")))
			if area != null:
				out.append({"position": area, "kind": "area", "radius": float(obj.get("area_radius", 25.0))})
		"confront", "watch", "chase":
			var target := str(_hint.get("target", ""))
			var at: Variant = WorldRegistry.get_target_position(target) if target != "" else null
			if at != null:
				out.append({"position": at, "kind": "point", "radius": 3.0})
	return out


## O que a operação em andamento pede agora (texto da HUD e, se houver, para onde ir).
func set_hint(text: String, target: String = "") -> void:
	if str(_hint.get("text", "")) == text and str(_hint.get("target", "")) == target:
		return
	_hint = {"text": text, "target": target}
	objective_updated.emit(current_objective())


# ---------------------------------------------------------------- operação que deu errado
## A operação em andamento tem um ponto de onde recomeçar?
func can_regroup() -> bool:
	var obj := current_objective()
	return obj.get("type") == "confront" and _index_of(str(obj.get("retry", ""))) >= 0


## Volta ao ponto de reagrupar. `lost`: porque Ventura caiu (a história pode lembrar: "lost_flag").
func regroup(lost: bool = false) -> void:
	var obj := current_objective()
	var to := _index_of(str(obj.get("retry", "")))
	if to < 0:
		return
	if lost and str(obj.get("lost_flag", "")) != "":
		GameState.set_flag(str(obj["lost_flag"]))
	_run_actions(obj.get("on_retry", []))
	if lost or _loading:
		_run_actions([obj.get("retry_at", {})])
	_enter_objective(to)


func _index_of(objective_id: String) -> int:
	var objs: Array = active_mission().get("objectives", [])
	for i in objs.size():
		if str(objs[i].get("id", "")) == objective_id:
			return i
	return -1


# ---------------------------------------------------------------- cenário
## Partida continuada sendo remontada: o que ela já trouxe (a viatura onde ficou) não volta ao começo do trecho.
func is_resuming() -> bool:
	return _loading


func _apply_setup(setup_id: String) -> void:
	if setup_id == _setup and not _loading:
		return
	var all: Dictionary = active_mission().get("setups", {})
	if _setup != "" and setup_id != _setup:
		_run_actions((all.get(_setup, {}) as Dictionary).get("leave", []))
	_setup = setup_id
	if setup_id != "":
		_run_actions((all.get(setup_id, {}) as Dictionary).get("enter", []))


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
				_check_leg(obj)
				_check_goto(obj)
		"wait":
			_wait_timer -= delta
			if _wait_timer <= 0.0:
				_complete_objective()


## Mudou o que falta fazer para chegar? A HUD acompanha.
func _check_leg(obj: Dictionary) -> void:
	var now := _leg_of(obj)
	if now != _leg:
		_leg = now
		objective_updated.emit(obj)


func _leg_of(obj: Dictionary) -> String:
	var player := WorldRegistry.player as Player
	var at: Variant = WorldRegistry.get_target_position(str(obj.get("target", "")))
	if obj.get("type") != "goto" or player == null or at == null:
		return ""
	var left := _flat(player.global_position, at)
	if player.ride != null:
		return "descer" if obj.get("on_foot", false) and left <= float(obj.get("radius", 4.0)) else ""
	var car := WorldRegistry.get_entity(str(obj.get("car", ""))) as Vehicle
	if car == null or not car.visible or car.condition <= 0.0 or car.locked != "" or left < CAR_FROM:
		return ""
	return "entrar" if _flat(player.global_position, car.global_position) < left else ""


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _check_goto(obj: Dictionary) -> void:
	var player := WorldRegistry.player as Player
	if player == null or obj.get("on_foot", false) and player.ride != null:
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
	_hint = {}
	_apply_setup(str(obj.get("setup", "")))
	_run_actions(obj.get("on_start", []))
	_leg = _leg_of(obj)
	objective_started.emit(obj)
	if obj.get("announce", true) and not _loading and obj.get("type") != "cinematic":
		EventBus.notify(objective_text(obj), "objective")
	if obj.get("type") == "cinematic":
		EventBus.mission_action.emit({"action": "play_cinematic", "id": str(obj.get("cinematic", "")), "blocking": true})
	elif obj.get("type") == "confront":
		EventBus.mission_action.emit({"action": "confront", "id": str(obj.get("operation", ""))})
	elif obj.get("type") == "watch":
		EventBus.mission_action.emit({"action": "watch", "id": str(obj.get("watch", ""))})
	elif obj.get("type") == "chase":
		EventBus.mission_action.emit({"action": "chase", "id": str(obj.get("chase", ""))})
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
	_apply_setup("")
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
		"case": CaseFiles.tally(id),
		"decisions": decisions,
		"reputation": rep_delta,
		"xp": GameState.xp - _start_xp,
		"rank": GameState.rank_name(),
		"next": str(m.get("next_text", "")),
		"next_mission": str(m.get("next_mission", "")),
	}
	GameState.keep_milestone(id)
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
	for npc_id: String in obj.get("npc_dialogues", {}):
		var entry: Variant = obj.npc_dialogues[npc_id]
		if entry is Dictionary and str(entry.get("dialogue", "")) == dialogue_id:
			_run_actions(entry.get("then", []))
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


func _on_operation_finished(operation_id: String, how: String) -> void:
	var obj := current_objective()
	if how != "" and obj.get("type") == "confront" and str(obj.get("operation", "")) == operation_id:
		_complete_objective()


func _on_watch_finished(watch_id: String) -> void:
	var obj := current_objective()
	if obj.get("type") == "watch" and str(obj.get("watch", "")) == watch_id:
		_complete_objective()


func _on_chase_finished(chase_id: String, _outcome: String) -> void:
	var obj := current_objective()
	if obj.get("type") == "chase" and str(obj.get("chase", "")) == chase_id:
		_complete_objective()


# ---------------------------------------------------------------- ações
func _run_actions(actions: Array) -> void:
	for a: Dictionary in actions:
		if a.has("if") and not Util.check_condition(a["if"], GameState.flags):
			continue
		if a.get("ao_continuar", false) and not _loading:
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
		"objective": str(current_objective().get("id", "")),
		"collected": Array(collected),
		"completed": Array(completed_missions),
		"elapsed": elapsed,
		"start_reputation": _start_reputation.duplicate(),
		"start_xp": _start_xp,
	}


## Missões concluídas que constam num salvamento (lista de capítulos).
func load_completed(d: Dictionary) -> void:
	completed_missions.clear()
	for c: Variant in d.get("completed", []):
		completed_missions.append(str(c))


func from_dict(d: Dictionary) -> void:
	reset()
	load_completed(d)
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
	var objs: Array = active_mission().get("objectives", [])
	var idx := int(d.get("objective_index", 0))
	# pelo nome, que continua certo se uma versão nova puser outro objetivo no meio; antes da 0.3.0, só o número
	var saved := str(d.get("objective", ""))
	for i in objs.size():
		if saved != "" and str(objs[i].get("id", "")) == saved:
			idx = i
	# Ao continuar, um objetivo de cinemática é pulado.
	while idx < objs.size() and str(objs[idx].get("type", "")) == "cinematic":
		idx += 1
	# No meio de uma operação, recomeça do ponto de reagrupar.
	objective_index = idx
	if can_regroup():
		regroup()
	else:
		_enter_objective(idx)
	_loading = false
