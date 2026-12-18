class_name NPC
extends CharacterBody3D
## Personagem não jogável. Dois modos:
##  STORY   — personagem da campanha: inicia o diálogo que a missão liberar (ou comenta algo).
##  AMBIENT — morador/pedestre: caminha por rotas ou fica num ponto com uma pose; comenta o dia.
## Movimento cinemático (posição direta + encaixe no chão): barato para dezenas de pessoas.

signal arrived()

enum Mode { STORY, AMBIENT }

const TURN_RATE := 6.0
const STANDING_POSES := ["idle", "arms_crossed", "phone", "talk", "radio", "point", "umbrella", "hands_up", "cuffed"]

var npc_id := ""
var character_key := "pedestre"
var display_name := ""
var mode := Mode.STORY
var barks: Array[String] = []
var district := ""
var rig: HumanoidRig
var interactable: Interactable
var home_pose := "idle"
var walk_speed := 1.3
var spot_index := -1            # ponto de ambiente ocupado (Crowd)
var talk_enabled := true
var appearance_row := -1        # aparência numerada da multidão (Crowd): vira figurante e volta igual
var route_loop := -1            # rota de calçada (layout.walk_loops) que está seguindo
var umbrella_color: Color:      # cor do guarda-chuva (o figurante usa a mesma)
	get:
		return _umbrella.color if _umbrella != null else Color(0.1, 0.1, 0.12)

var _path := PackedVector3Array()
var _path_i := 0
var _path_closed := false
var _path_dir := 1
var _route_mode := false        # rota de ambiente sem fim (follow_route): não "chega"
var _notice_timer := 0.0
var _notice_point := Vector3.ZERO
var _arrive_pose := ""
var _arrive_yaw := NAN
var _moving := false
var _wait := 0.0
var _talk_timer := 0.0
var _bark_cooldown := 0.0
var _face_yaw := NAN
var _pending_place: Dictionary = {}
var _snap_pending := true
var _marker: ObjectiveMarker
var _umbrella: Umbrella
var _lod_timer := 0.0
var _speed := 0.0
var _base_y_offset := 0.0
var _casting := true


# ------------------------------------------------------------------ criação
func setup_story(def: Dictionary) -> void:
	mode = Mode.STORY
	npc_id = str(def.get("id", ""))
	name = npc_id
	character_key = str(def.get("character", "pedestre"))
	display_name = DialogueManager.speaker_name(character_key)
	for b: Variant in def.get("barks", []):
		barks.append(str(b))
	home_pose = str(def.get("pose", "idle"))
	_init_body(Appearance.for_character(character_key))
	rig.pose = home_pose
	_marker = ObjectiveMarker.new()
	_marker.base_height = 2.15
	add_child(_marker)


func setup_ambient(a: Dictionary, bark_lines: Array[String], district_id: String) -> void:
	mode = Mode.AMBIENT
	character_key = "pedestre" if district_id != "sabia" else "morador"
	display_name = DialogueManager.speaker_name(character_key)
	barks = bark_lines
	district = district_id
	if rig == null:
		_init_body(a)
	else:
		rig.set_appearance(a)


func _init_body(a: Dictionary) -> void:
	collision_layer = 4
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.7
	cs.shape = cap
	cs.position = Vector3(0, 0.85, 0)
	add_child(cs)
	rig = HumanoidRig.new()
	rig.name = "Visual"
	add_child(rig)
	rig.setup(a)
	interactable = Interactable.create(npc_id, "", 0.85)
	interactable.position = Vector3(0, 1.15, 0)
	interactable.prompt_provider = _prompt
	interactable.available_provider = func() -> bool: return talk_enabled and visible
	interactable.interacted.connect(_on_interacted)
	add_child(interactable)


# ------------------------------------------------------------------ comandos
func place(pos: Vector3, yaw: float, snap: bool = true) -> void:
	if is_inside_tree():
		global_position = pos
	else:
		position = pos
	rotation = Vector3(0, yaw, 0)
	_face_yaw = NAN
	_snap_pending = snap
	if is_inside_tree():
		reset_physics_interpolation()


## Reposiciona quando o jogador não estiver vendo (evita "teleporte" na frente dele).
func place_when_hidden(pos: Vector3, yaw: float, pose: String = "") -> void:
	_pending_place = {"pos": pos, "yaw": yaw, "pose": pose}


func set_pose(p: String) -> void:
	home_pose = p
	rig.pose = p


## Caminha pelos pontos; ao chegar adota a pose/direção dadas.
func walk_path(points: PackedVector3Array, closed: bool = false, speed: float = 1.3,
		arrive_pose: String = "", arrive_yaw: float = NAN) -> void:
	_path = points
	_path_closed = closed
	_path_i = 0
	_path_dir = 1
	_route_mode = false
	walk_speed = speed
	_arrive_pose = arrive_pose
	_arrive_yaw = arrive_yaw
	_moving = points.size() > 0
	if _moving:
		rig.pose = "umbrella" if _umbrella != null and _umbrella.visible else "idle"


func walk_to(target: Vector3, speed: float = 1.3, arrive_pose: String = "", arrive_yaw: float = NAN) -> void:
	walk_path(PackedVector3Array([target]), false, speed, arrive_pose, arrive_yaw)


## Segue uma rota de ambiente a partir do ponto mais próximo (pedestres).
func follow_route(points: PackedVector3Array, closed: bool, start_index: int, direction: int, speed: float) -> void:
	_path = points
	_path_closed = closed
	_path_i = clampi(start_index, 0, points.size() - 1)
	_path_dir = 1 if direction >= 0 else -1
	_route_mode = true
	walk_speed = speed
	_arrive_pose = ""
	_arrive_yaw = NAN
	_moving = points.size() > 1


func stop_walking() -> void:
	_moving = false
	_wait = 0.0
	_path = PackedVector3Array()


func is_walking() -> bool:
	return _moving


## Rota de calçada em andamento: [índice do ponto-alvo, direção, velocidade]; vazio se não estiver
## numa (parado num banco, indo a um lugar da agenda).
func route_state() -> Array:
	if not (_route_mode and _moving) or route_loop < 0 or _path.is_empty():
		return []
	return [_path_i, _path_dir, walk_speed]


## Já sai andando nessa velocidade (quem vem da figuração de fundo não para para "arrancar").
func set_current_speed(v: float) -> void:
	_speed = v


## Entra no meio da passada, na fase dada (0..1), sem a transição de "começar a andar".
func sync_walk(phase: float) -> void:
	rig.speed = _speed
	rig.snap_walk(phase)


func walk_phase() -> float:
	return rig.walk_phase()


## Para e olha para um ponto por alguns segundos (sirene, confusão na rua). Sentado, só vira a
## cabeça.
func notice(point: Vector3, seconds: float) -> void:
	_notice_timer = seconds
	_notice_point = point
	if _moving:
		_wait = maxf(_wait, seconds)
	if rig.pose in STANDING_POSES or rig.pose == "stand":
		face_point(point)


func is_noticing() -> bool:
	return _notice_timer > 0.0


func face_point(p: Vector3) -> void:
	var d := p - global_position
	d.y = 0.0
	if d.length() > 0.05:
		_face_yaw = CityLayout.yaw_from_dir(d)


func set_mission_marker(on: bool) -> void:
	if _marker != null and _marker.active != on:
		_marker.active = on


func set_umbrella(on: bool, col: Color = Color(0.1, 0.1, 0.12)) -> void:
	if on and _umbrella == null:
		_umbrella = Umbrella.create(col)
		_umbrella.set_shadow(_casting)
		rig.add_child(_umbrella)
	elif on and not _umbrella.color.is_equal_approx(col):
		_umbrella.set_color(col)
	if _umbrella != null:
		_umbrella.visible = on
	if on and rig.pose in ["idle", "phone"]:
		rig.pose = "umbrella"
	elif not on and rig.pose == "umbrella":
		rig.pose = home_pose if home_pose != "umbrella" else "idle"


# ------------------------------------------------------------------ conversa
func _prompt() -> String:
	if mode == Mode.STORY:
		return "Conversar com %s" % display_name
	return "Cumprimentar"


func _on_interacted(by: Node) -> void:
	if mode == Mode.STORY:
		var dlg := MissionManager.get_dialogue_for(npc_id)
		if dlg != "" and DialogueManager.has_dialogue(dlg):
			var parts := {character_key: self}
			if by is Node3D:
				parts["ventura"] = by
			DialogueManager.start(dlg, parts)
			return
	say_bark(by as Node3D)


func say_bark(listener: Node3D = null) -> void:
	if barks.is_empty() or _bark_cooldown > 0.0:
		return
	_bark_cooldown = 2.5
	DialogueManager.bark(character_key, barks[randi() % barks.size()])
	_talk_timer = 2.6
	_wait = maxf(_wait, 3.0)
	if listener != null:
		face_point(listener.global_position)
		rig.look_target = listener.global_position + Vector3(0, 1.6, 0)


func head_position() -> Vector3:
	return rig.head_position()


func is_in_dialogue() -> bool:
	return DialogueManager.is_active() and DialogueManager.participants.values().has(self)


# ------------------------------------------------------------------ ciclo
func _physics_process(delta: float) -> void:
	if _snap_pending:
		_snap_pending = false
		_snap_to_floor()
	if not _pending_place.is_empty() and _is_hidden():
		var pp := _pending_place
		_pending_place = {}
		stop_walking()
		place(pp["pos"], pp["yaw"])
		if str(pp.get("pose", "")) != "":
			set_pose(str(pp["pose"]))
	_bark_cooldown = maxf(0.0, _bark_cooldown - delta)
	var in_dialogue := is_in_dialogue()
	var player := WorldRegistry.player
	if in_dialogue:
		rig.talking = str(DialogueManager.current_line.get("speaker", "")) == character_key
		if player != null:
			rig.look_target = player.global_position + Vector3(0, 1.62, 0)
			if rig.pose in STANDING_POSES:
				face_point(player.global_position)
		_speed = 0.0
	else:
		_talk_timer = maxf(0.0, _talk_timer - delta)
		_notice_timer = maxf(0.0, _notice_timer - delta)
		rig.talking = _talk_timer > 0.0
		if _talk_timer <= 0.0:
			rig.look_target = _notice_point + Vector3(0, 1.0, 0) if _notice_timer > 0.0 else _ambient_look(player)
		_wait = maxf(0.0, _wait - delta)
		if _moving and _wait <= 0.0:
			_step_path(delta, player)
		else:
			_speed = move_toward(_speed, 0.0, delta * 4.0)
	if not is_nan(_face_yaw):
		rotation.y = Util.damp_angle(rotation.y, _face_yaw, TURN_RATE, delta)
		if absf(angle_difference(rotation.y, _face_yaw)) < 0.01:
			_face_yaw = NAN
	rig.speed = _speed
	_update_lod(delta)


func _step_path(delta: float, player: Node3D) -> void:
	if _path.is_empty():
		_moving = false
		return
	var target := _path[_path_i]
	var pos := global_position
	var to := target - pos
	var flat := Vector3(to.x, 0.0, to.z)
	var dist := flat.length()
	# Cede passagem ao jogador
	if player != null:
		var pd := player.global_position - pos
		pd.y = 0.0
		if pd.length() < 1.15 and flat.length() > 0.01 and pd.normalized().dot(flat.normalized()) > 0.45:
			_speed = move_toward(_speed, 0.0, delta * 6.0)
			_wait = 0.5
			return
	if dist < 0.25:
		_advance_point()
		return
	_speed = move_toward(_speed, walk_speed, delta * 2.5)
	var step := minf(_speed * delta, dist)
	var dir := flat / dist
	var next := pos + dir * step
	# altura: interpola entre o ponto anterior e o alvo
	var prev := _prev_point()
	var seg := Vector2(target.x - prev.x, target.z - prev.z)
	var t := 1.0
	if seg.length() > 0.01:
		t = clampf(Vector2(next.x - prev.x, next.z - prev.z).dot(seg) / seg.length_squared(), 0.0, 1.0)
	next.y = lerpf(prev.y, target.y, t)
	global_position = next
	_face_yaw = CityLayout.yaw_from_dir(dir)


func _prev_point() -> Vector3:
	if _path.size() < 2:
		return global_position
	var i := _path_i - _path_dir
	if _path_closed:
		i = posmod(i, _path.size())
	else:
		i = clampi(i, 0, _path.size() - 1)
	return _path[i]


func _advance_point() -> void:
	var n := _path.size()
	if mode == Mode.AMBIENT and _route_mode:
		if _path_closed:
			_path_i = posmod(_path_i + _path_dir, n)
		else:
			var ni := _path_i + _path_dir
			if ni < 0 or ni >= n:
				_path_dir = -_path_dir
				ni = _path_i + _path_dir
			_path_i = clampi(ni, 0, n - 1)
		# pausas ocasionais (vitrine, celular)
		if randf() < 0.12:
			_wait = randf_range(1.5, 4.0)
		return
	_path_i += 1
	if _path_i >= n:
		_moving = false
		_path = PackedVector3Array()
		_speed = 0.0
		if _arrive_pose != "":
			set_pose(_arrive_pose)
		if not is_nan(_arrive_yaw):
			_face_yaw = _arrive_yaw
		arrived.emit()


func _ambient_look(player: Node3D) -> Variant:
	if player == null:
		return null
	var d := player.global_position - global_position
	if d.length() < 4.0 and mode == Mode.STORY:
		return player.global_position + Vector3(0, 1.6, 0)
	if d.length() < 2.6:
		return player.global_position + Vector3(0, 1.6, 0)
	return null


func _snap_to_floor() -> void:
	if not is_inside_tree():
		return
	var p := global_position
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.2, 0), p + Vector3(0, -2.5, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		global_position = Vector3(p.x, (hit["position"] as Vector3).y, p.z)
		reset_physics_interpolation()


func _is_hidden() -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return true
	var d := cam.global_position.distance_to(global_position)
	if d > 45.0:
		return true
	return d > 12.0 and not cam.is_position_in_frustum(global_position + Vector3(0, 1.0, 0))


func has_umbrella() -> bool:
	return _umbrella != null and _umbrella.visible


## Nível de detalhe conforme a distância da câmera: animação mais espaçada e, nos perfis mais
## leves, sem sombra de longe (npc_shadow_distance; 0 = sempre).
func _update_lod(delta: float) -> void:
	_lod_timer -= delta
	if _lod_timer > 0.0:
		return
	_lod_timer = 0.3
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var d := cam.global_position.distance_to(global_position)
	var far_rate := int(Settings.profile.get("anim_far_rate", 2))
	if d < 14.0:
		rig.update_interval = 1
	elif d < 32.0:
		rig.update_interval = 2
	else:
		rig.update_interval = maxi(far_rate, 3)
	rig.visible = d < 140.0
	var sd := float(Settings.profile.get("npc_shadow_distance", 0.0))
	var cast := sd <= 0.0 or d < sd
	if cast != _casting:
		_casting = cast
		rig.mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if _umbrella != null:
			_umbrella.set_shadow(cast)


func to_dict() -> Dictionary:
	var p := global_position
	return {"pos": [p.x, p.y, p.z], "yaw": rotation.y, "pose": home_pose, "visible": visible,
		"talk": talk_enabled}


func from_dict(d: Dictionary) -> void:
	var p: Array = d.get("pos", [])
	if p.size() == 3:
		stop_walking()
		place(Vector3(p[0], p[1], p[2]), float(d.get("yaw", rotation.y)), false)
	set_pose(str(d.get("pose", home_pose)))
	visible = bool(d.get("visible", true))
	talk_enabled = bool(d.get("talk", true))
	_pending_place = {}
