class_name Labor
extends RefCounted
## O que faz quem está num posto de trabalho (CityLayout.work_posts): fica nele, volta para ele depois de uma conversa ou de
## um susto e, se o posto tem percurso ("beat"), leva a carga até o fim dele, larga e volta para buscar outra. Quem dá o
## tempo é a CityRoutine, a cada tique; quem é chamado para outra coisa larga tudo com stop().

enum Step { AT_POST, CARRYING, SETTING_DOWN, COMING_BACK }

const LOADED := 1.0                      # m/s com peso
const LIGHT := 1.25                      # e de mãos vazias
const PICK := Vector2(2.5, 6.0)          # s no posto entre uma carga e outra
const SET_DOWN := Vector2(1.4, 2.6)
const OFF := 0.35                        # mais longe do posto que isto, volta (m)

var step := Step.AT_POST
var loads := 0                           # quantas já levou

var _npc: NPC
var _post: Dictionary
var _at := Vector3.ZERO
var _left := 0.0
var _rng := RandomNumberGenerator.new()


func _init(npc: NPC, post: Dictionary) -> void:
	_npc = npc
	_post = post
	_at = post.pos
	_rng.seed = npc.person_seed
	_left = _rng.randf_range(0.5, PICK.y)
	_hold_tool(true)


func tick(dt: float) -> void:
	if _npc.is_walking() or _npc.is_dodging():
		return
	_left -= dt
	match step:
		Step.AT_POST:
			if _npc.global_position.distance_to(_at) > OFF:
				_npc.walk_to(_at, LIGHT, String(_post.pose), float(_post.yaw))
				return
			_npc.turn_back(float(_post.yaw))
			if _left <= 0.0 and not (_post.beat as PackedVector3Array).is_empty() and not _npc.is_noticing():
				_set_out()
		Step.CARRYING:
			_carry(false)
			loads += 1
			_wait(Step.SETTING_DOWN, SET_DOWN)
		Step.SETTING_DOWN:
			if _left <= 0.0:
				var back: PackedVector3Array = (_post.beat as PackedVector3Array).duplicate()
				back.reverse()
				back.remove_at(0)
				back.append(_at)
				_npc.walk_path(back, false, LIGHT, String(_post.pose), float(_post.yaw))
				step = Step.COMING_BACK
		Step.COMING_BACK:
			_wait(Step.AT_POST, PICK)


## Larga o que estiver carregando: foi chamado, ou acabou o turno.
func stop() -> void:
	if step == Step.CARRYING:
		_carry(false)
		if _npc.rig.pose == "carry":
			_npc.rig.pose = "idle"
	_hold_tool(false)
	step = Step.AT_POST


func _wait(next: Step, between: Vector2) -> void:
	step = next
	_left = _rng.randf_range(between.x, between.y)


func _set_out() -> void:
	var path: PackedVector3Array = _post.beat
	var from := path[path.size() - 2] if path.size() > 1 else _at
	_npc.walk_path(path, false, LOADED, "work", CityLayout.yaw_from_dir(path[path.size() - 1] - from))
	_npc.set_umbrella(false)
	_npc.rig.pose = "carry"
	_carry(true)
	step = Step.CARRYING


func _carry(on: bool) -> void:
	if String(_post.load) != "":
		_npc.rig.set_prop(String(_post.load), on)


func _hold_tool(on: bool) -> void:
	if String(_post.tool) != "":
		_npc.rig.set_prop(String(_post.tool), on, true)
