class_name CinematicPlayer
extends Node
## Reproduz cinemáticas definidas em data/cinematics/*.json.
##
## Uma cinemática é uma lista de planos: {duration, from, to, look, look_to, fov, cut,
## fade_in, fade_out, subtitle {speaker, text}, title {title, subtitle}, actions [...], if (condição)}.
## Na legenda, Ventura narra (a boca não mexe) e os outros falam em cena; "narration" troca isso.
## Posições: [x, y, z] no mundo ou {"entity": id, "offset": [x, y, z], "head": bool}
## (offset no referencial da entidade). Segurar "skip" pula, aplicando as ações restantes.

signal started(cinematic_id: String)
signal finished(cinematic_id: String)

const DIR := "res://data/cinematics"
const SKIP_HOLD := 0.8

var cinematics: Dictionary = {}
var camera_rig: CameraRig
## Callable(action: Dictionary) que executa ações de mundo (MissionDirector.run_action).
var action_runner: Callable
var playing_id := ""

var _shots: Array = []
var _index := -1
var _t := 0.0
var _skip_t := 0.0
var _def: Dictionary = {}
var _faded_out := false


func _ready() -> void:
	reload_data()


func reload_data() -> void:
	cinematics.clear()
	for path in Util.list_json_files(DIR):
		var d: Variant = Util.load_json(path)
		if d is Dictionary:
			var group: Dictionary = d.get("cinematics", {})
			for id: String in group.keys():
				cinematics[id] = group[id]


func has_cinematic(id: String) -> bool:
	return cinematics.has(id)


func is_playing() -> bool:
	return playing_id != ""


## Plano em cena: {i, de, k (0 a 1 dentro do plano)}. Para fotos e testes.
func progress() -> Dictionary:
	if playing_id == "" or _index < 0 or _index >= _shots.size():
		return {}
	return {"i": _index, "de": _shots.size(), "k": _t / maxf(0.01, float((_shots[_index] as Dictionary).get("duration", 1.0)))}


func play(id: String) -> bool:
	if not cinematics.has(id):
		push_warning("[Cinematic] Inexistente: %s — pulando." % id)
		EventBus.cinematic_finished.emit(id)
		return false
	if is_playing():
		_finish()
	playing_id = id
	_def = cinematics[id]
	_shots = _def.get("shots", [])
	_index = -1
	_skip_t = 0.0
	_faded_out = false
	_run_actions(_def.get("on_start", []))
	if bool(_def.get("letterbox", true)):
		EventBus.letterbox_requested.emit(true)
	started.emit(id)
	EventBus.cinematic_started.emit(id)
	_next_shot()
	return true


func skip() -> void:
	if not is_playing():
		return
	# aplica as ações de todos os planos restantes para não perder estado
	for i in range(_index + 1, _shots.size()):
		if _applies(_shots[i]):
			_run_actions((_shots[i] as Dictionary).get("actions", []))
	EventBus.fade_requested.emit(false, 0.4)
	EventBus.title_card_requested.emit("", "", 0.0)
	EventBus.subtitle_bark.emit("", "", 0.0)
	DialogueManager.hush()
	_finish()


## O plano vale para as escolhas feitas até aqui?
static func _applies(shot: Dictionary) -> bool:
	return Util.check_condition(shot.get("if"), GameState.flags)


func _next_shot() -> void:
	_index += 1
	while _index < _shots.size() and not _applies(_shots[_index]):
		_index += 1
	_t = 0.0
	if _index >= _shots.size():
		_finish()
		return
	var s: Dictionary = _shots[_index]
	_run_actions(s.get("actions", []))
	if s.has("fade_in"):
		EventBus.fade_requested.emit(false, float(s["fade_in"]))
		_faded_out = false
	if s.has("subtitle"):
		var sub: Dictionary = s["subtitle"]
		var dur := float(sub.get("duration", float(s.get("duration", 3.0)) - 0.2))
		var who := str(sub.get("speaker", ""))
		var text := str(sub.get("text", ""))
		EventBus.subtitle_bark.emit(DialogueManager.speaker_name(who) if who != "" else "", text, dur)
		if who != "" and not bool(sub.get("narration", who == "ventura")):
			DialogueManager.voice(DialogueManager.body_of(who), text, dur)
	if s.has("title"):
		var tt: Dictionary = s["title"]
		EventBus.title_card_requested.emit(str(tt.get("title", "")), str(tt.get("subtitle", "")),
			float(tt.get("duration", float(s.get("duration", 4.0)))))
	_apply_camera(s, 0.0, true)


func _process(delta: float) -> void:
	if not is_playing():
		return
	if Input.is_action_pressed("skip") and bool(_def.get("skippable", true)):
		_skip_t += delta
		EventBus.skip_progress.emit(clampf(_skip_t / SKIP_HOLD, 0.0, 1.0))
		if _skip_t >= SKIP_HOLD:
			EventBus.skip_progress.emit(0.0)
			skip()
			return
	elif _skip_t > 0.0:
		_skip_t = 0.0
		EventBus.skip_progress.emit(0.0)
	var s: Dictionary = _shots[_index]
	var dur := maxf(0.05, float(s.get("duration", 3.0)))
	_t += delta
	var k := clampf(_t / dur, 0.0, 1.0)
	_apply_camera(s, k, false)
	if s.has("fade_out") and not _faded_out and _t >= dur - float(s["fade_out"]):
		_faded_out = true
		EventBus.fade_requested.emit(true, float(s["fade_out"]))
	if _t >= dur:
		_next_shot()


func _apply_camera(s: Dictionary, k: float, first: bool) -> void:
	if camera_rig == null or not s.has("from"):
		return
	var e := k * k * (3.0 - 2.0 * k) if bool(s.get("ease", true)) else k
	var a := _resolve(s["from"])
	var b := _resolve(s.get("to", s["from"]))
	var la := _resolve(s.get("look", s.get("from")))
	var lb := _resolve(s.get("look_to", s.get("look", s.get("from"))))
	var fov := float(s.get("fov", 0.0))
	if s.has("fov_to"):
		fov = lerpf(fov, float(s["fov_to"]), e)
	camera_rig.set_shot(a.lerp(b, e), la.lerp(lb, e), 0.0, first, fov)
	if first:
		var at: Dictionary = s["look"] if s.get("look") is Dictionary else {}
		var id := str(at.get("entity", ""))
		camera_rig.light_face(la if bool(at.get("head", false)) else null, WorldRegistry.player if id == "player" else WorldRegistry.get_entity(id))


func _resolve(v: Variant) -> Vector3:
	if v is Array:
		return Util.vec3(v)
	if v is Dictionary:
		var id := str(v.get("entity", ""))
		var off := Util.vec3(v.get("offset", [0, 0, 0]))
		var e := WorldRegistry.get_entity(id)
		if id == "player":
			e = WorldRegistry.player
		if e != null:
			var base := e.global_position
			if bool(v.get("head", false)):
				if e.has_method("head_position"):
					base = e.call("head_position")
				else:
					base += Vector3(0, 1.6, 0)
			var yaw_basis := Basis(Vector3.UP, e.global_rotation.y)
			return base + yaw_basis * off
		var p: Variant = WorldRegistry.get_target_position(id)
		if p != null:
			return (p as Vector3) + off
	return Vector3.ZERO


func _run_actions(actions: Array) -> void:
	if not action_runner.is_valid():
		return
	for a: Variant in actions:
		if a is Dictionary:
			action_runner.call(a)


func _finish() -> void:
	var id := playing_id
	var end_actions: Array = _def.get("on_end", [])
	playing_id = ""
	_shots = []
	_index = -1
	EventBus.letterbox_requested.emit(false)
	if _faded_out or bool(_def.get("fade_in_end", false)):
		EventBus.fade_requested.emit(false, 0.8)
	if camera_rig != null:
		camera_rig.release_shot()
		if WorldRegistry.player != null:
			camera_rig.snap_behind(WorldRegistry.player.global_rotation.y)
	# As ações finais podem abrir um diálogo, que assume a câmera a partir daqui.
	_run_actions(end_actions)
	finished.emit(id)
	EventBus.cinematic_finished.emit(id)
