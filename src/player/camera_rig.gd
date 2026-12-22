class_name CameraRig
extends Node3D
## Câmera em terceira pessoa sobre o ombro. O "braço" é calculado a cada quadro com varreduras
## de esfera: primeiro da cabeça até o ombro, depois do ombro para trás — assim a câmera nunca
## atravessa paredes nem começa dentro delas (becos estreitos, escadarias). Encurta na hora ao
## encostar em algo e volta suavemente. Também tem FOV dinâmico na corrida, recentralização
## automática, o modo "observar" (aim: aproxima e fecha o campo de visão) e o modo "shot"
## (enquadramento fixo) usado por diálogos e cinemáticas. Ao volante, quem posiciona é a DriveCamera.

const PITCH_MIN := -1.15
const PITCH_MAX := 0.55
const FOLLOW_HEIGHT := 1.52
const SHOULDER := 0.45
const PROBE_RADIUS := 0.2
const MIN_ARM := 0.35
const HIDE_TARGET_BELOW := 0.6   # braço curto demais: esconde o personagem para não "entrar" nele
const AIM_ARM := 1.75
const AIM_SHOULDER := 0.6
const AIM_SENS := 0.55           # observando, a câmera gira mais devagar
const LOOK_FOV := 44.0           # observando de longe
const WEAPON_FOV := 54.0         # mirando

var target: Node3D
var yaw := 0.0
var pitch := -0.2
var distance := 3.2
var mode := "follow"        # follow | shot
var aim := false            # observar/mirar por cima do ombro
var aim_fov := LOOK_FOV
var shoulder_side := 1.0    # ombro por onde a câmera olha (−1 = esquerdo, para espiar por uma quina)
var chase := false          # perseguição: campo mais aberto, câmera na mão
var camera: Camera3D
var face_light := FaceLight.new()     # rosto de quem fala, nos planos de conversa
var drive := DriveCamera.new()
var _exclude: Array[RID] = []
var _probe := SphereShape3D.new()
var _follow_pos := Vector3.ZERO
var _arm_cur := 3.2
var _arm_want := 3.2
var _shoulder_cur := SHOULDER
var _idle_look := 0.0
var _shake := 0.0
var _shot_from := Vector3.ZERO
var _shot_look := Vector3.ZERO
var _shot_cur_pos := Vector3.ZERO
var _shot_cur_look := Vector3.ZERO
var _shot_rate := 3.0
var _shot_fov := 0.0
var _base_fov := 72.0
var _touch_look := Vector2.ZERO
var _target_hidden := false
var _aim_blend := 0.0
var _chase_blend := 0.0
var _time := 0.0
var _side_cur := 1.0
var _recoil := Vector2.ZERO        # coice do disparo: x inclinação, y giro (some sozinho)


func _ready() -> void:
	top_level = true
	face_light.top_level = true
	add_child(face_light)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_probe.radius = PROBE_RADIUS
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.far = 9000.0
	camera.near = 0.08
	add_child(camera)
	_base_fov = float(Settings.get_value("video/fov"))
	camera.fov = _base_fov
	EventBus.settings_changed.connect(func() -> void: _base_fov = float(Settings.get_value("video/fov")))


func attach(t: Node3D) -> void:
	target = t
	_exclude.clear()
	if t is CollisionObject3D:
		_exclude.append((t as CollisionObject3D).get_rid())
	snap_behind(t.rotation.y)


## Comprimento atual do braço (diagnóstico/testes).
func arm_length() -> float:
	return _arm_cur


func snap_behind(target_yaw: float) -> void:
	yaw = target_yaw
	pitch = -0.2
	if drive.vehicle != null:
		return
	if target != null:
		_follow_pos = target.global_position + Vector3(0, FOLLOW_HEIGHT, 0)
	_arm_cur = distance
	_update_follow_camera(0.0, true)


## Passa a acompanhar um veículo (null: volta à câmera a pé, atrás de `target`).
func follow_vehicle(car: Vehicle) -> void:
	if car != null:
		drive.begin(car, self)
		return
	if drive.vehicle == null:
		return
	drive.end()
	pitch = -0.2
	_follow_pos = target.global_position + Vector3(0, FOLLOW_HEIGHT, 0)
	_arm_cur = distance


func _unhandled_input(event: InputEvent) -> void:
	if mode != "follow" or not _input_allowed():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := 0.0024 * float(Settings.get_value("controls/mouse_sensitivity")) * _aim_sens()
		var inv := -1.0 if Settings.get_value("controls/invert_y") else 1.0
		_turn(-event.relative.x * sens, -event.relative.y * sens * inv)
	elif drive.vehicle != null:
		return
	elif event.is_action_pressed("zoom_in"):
		distance = clampf(distance - 0.35, 1.6, 5.5)
	elif event.is_action_pressed("zoom_out"):
		distance = clampf(distance + 0.35, 1.6, 5.5)
	elif event.is_action_pressed("zoom_cycle"):
		distance = 2.4 if distance > 4.0 else (3.2 if distance < 3.0 else 4.6)


func _turn(by_yaw: float, by_pitch: float) -> void:
	_idle_look = 0.0
	if drive.vehicle != null:
		drive.turn(by_yaw, by_pitch)
		return
	yaw += by_yaw
	pitch = clampf(pitch + by_pitch, PITCH_MIN, PITCH_MAX)


## Toque: arrastar no lado direito da tela gira a câmera.
func add_look_delta(d: Vector2) -> void:
	_touch_look += d


func _aim_sens() -> float:
	return lerpf(1.0, AIM_SENS, _aim_blend)


## Coice: sobe a mira de uma vez; parte volta sozinha, parte fica para o jogador corrigir. Em graus.
func kick(up: float, turn: float) -> void:
	_recoil += Vector2(deg_to_rad(up), deg_to_rad(turn))
	pitch = clampf(pitch + deg_to_rad(up) * 0.35, PITCH_MIN, PITCH_MAX)


## Para onde a câmera olha (ponto de partida e direção), para escolher quem está na mira do olhar.
func view_ray() -> Array:
	return [camera.global_position, -camera.global_transform.basis.z]


func _input_allowed() -> bool:
	return target != null and (not (target is Player) or (target as Player).control_enabled)


func _process(delta: float) -> void:
	if mode == "shot":
		_process_shot(delta)
		return
	if target == null:
		return
	# Controle (analógico direito / toque)
	if _input_allowed():
		var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
		if stick.length() > 0.05:
			var ss := 2.6 * float(Settings.get_value("controls/stick_sensitivity")) * _aim_sens()
			var inv := -1.0 if Settings.get_value("controls/invert_y") else 1.0
			_turn(-stick.x * ss * delta, -stick.y * ss * 0.65 * delta * inv)
		if _touch_look.length() > 0.0:
			_turn(-_touch_look.x * 0.006 * _aim_sens(), -_touch_look.y * 0.006 * _aim_sens())
			_touch_look = Vector2.ZERO
	if drive.vehicle != null:
		drive.update(self, delta)
		return
	# Recentralização suave atrás do personagem quando ele anda e o jogador não mexe na câmera
	_idle_look += delta
	var tv := Vector3.ZERO
	if target is CharacterBody3D:
		tv = (target as CharacterBody3D).velocity
	var moving := Vector2(tv.x, tv.z).length() > 1.0
	_aim_blend = move_toward(_aim_blend, 1.0 if aim else 0.0, delta * 5.0)
	_side_cur = move_toward(_side_cur, shoulder_side if aim else 1.0, delta * 6.0)
	_recoil = _recoil.lerp(Vector2.ZERO, 1.0 - exp(-9.0 * delta))
	if moving and _idle_look > 1.6 and not aim:
		var behind := atan2(-tv.x, -tv.z)
		yaw = Util.damp_angle(yaw, behind, 0.9, delta)
		pitch = lerpf(pitch, -0.2, 1.0 - exp(-0.8 * delta))
	# Posição interpolada (suave entre ticks de física); num teletransporte usa a posição nova.
	var tpos := target.global_position
	if target.is_inside_tree():
		var ip := target.get_global_transform_interpolated().origin
		if ip.distance_squared_to(tpos) < 4.0:
			tpos = ip
	var crouch := 0.0
	var sprint := 0.0
	if target is Player:
		crouch = 1.0 if (target as Player).is_low() else 0.0
		sprint = 1.0 if (target as Player).sprinting and moving else 0.0
	var want := tpos + Vector3(0, FOLLOW_HEIGHT - crouch * 0.45, 0)
	if _follow_pos.distance_squared_to(want) > 36.0:
		_follow_pos = want
	else:
		_follow_pos = Util.damp_v3(_follow_pos, want, 14.0, delta)
	_chase_blend = move_toward(_chase_blend, 1.0 if chase else 0.0, delta * 1.5)
	_arm_want = lerpf(distance - crouch * 0.5 + sprint * 0.5 + _chase_blend * 0.3, AIM_ARM, smoothstep(0.0, 1.0, _aim_blend))
	_update_follow_camera(delta, false)
	camera.fov = lerpf(camera.fov, lerpf(_base_fov + sprint * 7.0 + _chase_blend * 4.0, aim_fov, _aim_blend), 1.0 - exp(-(4.0 + 6.0 * _aim_blend) * delta))
	if _chase_blend > 0.01:
		_time += delta
		var sway := _chase_blend * (0.4 + 0.6 * sprint)
		camera.rotate_object_local(Vector3.FORWARD, sin(_time * 5.3) * 0.006 * sway)
		camera.rotate_object_local(Vector3.RIGHT, sin(_time * 10.6 + 0.8) * 0.004 * sway)
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 2.0)
		camera.h_offset = randf_range(-1.0, 1.0) * _shake * 0.05
		camera.v_offset = randf_range(-1.0, 1.0) * _shake * 0.05
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0


## Posiciona a câmera atrás do ombro com as varreduras de colisão.
func _update_follow_camera(delta: float, instant: bool) -> void:
	global_position = _follow_pos
	var basis := Basis.from_euler(Vector3(pitch + _recoil.x, yaw + _recoil.y, 0.0))
	var pivot := _follow_pos
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	# 1) cabeça → ombro
	var side := lerpf(SHOULDER, AIM_SHOULDER, _aim_blend) * _side_cur
	var shoulder_frac := 1.0
	if space != null:
		shoulder_frac = _sweep(space, pivot, basis.x * side)
	var want_shoulder := side * shoulder_frac
	_shoulder_cur = want_shoulder if instant or absf(want_shoulder) < absf(_shoulder_cur) or want_shoulder * _shoulder_cur < 0.0 else \
		Util.damp(_shoulder_cur, want_shoulder, 6.0, delta)
	var shoulder := pivot + basis.x * _shoulder_cur
	# 2) ombro → para trás
	var arm := _arm_want
	if space != null:
		arm = maxf(MIN_ARM, _arm_want * _sweep(space, shoulder, basis.z * _arm_want) - 0.05)
	_arm_cur = arm if instant or arm < _arm_cur else Util.damp(_arm_cur, arm, 5.0, delta)
	camera.global_transform = Transform3D(basis, shoulder + basis.z * _arm_cur)
	_set_target_hidden(_arm_cur < HIDE_TARGET_BELOW)


## Fração livre (0..1) de uma varredura de esfera ao longo de motion.
func _sweep(space: PhysicsDirectSpaceState3D, from: Vector3, motion: Vector3) -> float:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _probe
	q.transform = Transform3D(Basis.IDENTITY, from)
	q.motion = motion
	q.collision_mask = 1 | Vehicle.LAYER   # cenário e veículos (os do trânsito, só quando param)
	q.exclude = _exclude
	var r := space.cast_motion(q)
	return r[0] if r.size() > 0 else 1.0


func _set_target_hidden(hidden: bool) -> void:
	if hidden == _target_hidden or not (target is Player):
		return
	_target_hidden = hidden
	(target as Player).rig.set_visible_mesh(not hidden)


func _process_shot(delta: float) -> void:
	if _shot_rate <= 0.0:
		_shot_cur_pos = _shot_from
		_shot_cur_look = _shot_look
	else:
		_shot_cur_pos = Util.damp_v3(_shot_cur_pos, _shot_from, _shot_rate, delta)
		_shot_cur_look = Util.damp_v3(_shot_cur_look, _shot_look, _shot_rate, delta)
	global_position = _shot_cur_pos
	camera.global_position = _shot_cur_pos
	if _shot_cur_pos.distance_to(_shot_cur_look) > 0.01:
		camera.look_at(_shot_cur_look, Vector3.UP)
	var want_fov := _shot_fov if _shot_fov > 0.0 else _base_fov - 8.0
	camera.fov = want_fov if _shot_rate <= 0.0 else lerpf(camera.fov, want_fov, 1.0 - exp(-3.0 * delta))
	camera.h_offset = 0.0
	camera.v_offset = 0.0


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


## Enquadramento fixo (diálogos, cinemáticas). `focus`: distância a partir da qual o fundo desfoca
## (0 = tudo nítido; só nos perfis com "dof"). rate = velocidade da transição
## (0 = posição exata, usado pelas cinemáticas que animam o plano quadro a quadro).
func set_shot(from: Vector3, look: Vector3, rate: float = 3.0, cut: bool = false, fov: float = 0.0, focus: float = 0.0) -> void:
	_shot_fov = fov
	_blur_beyond(focus)
	if cut:
		camera.fov = fov if fov > 0.0 else _base_fov - 8.0
	if mode != "shot" or cut:
		_shot_cur_pos = camera.global_position if not cut else from
		_shot_cur_look = camera.global_position - camera.global_transform.basis.z * 5.0 if not cut else look
	mode = "shot"
	_shot_from = from
	_shot_look = look
	_shot_rate = rate
	_set_target_hidden(false)


## Profundidade de campo: desfoca o que está além de `dist` metros. 0 tira o efeito da câmera.
func _blur_beyond(dist: float) -> void:
	if dist <= 0.0 or not bool(Settings.profile.get("dof", false)):
		camera.attributes = null
		return
	if camera.attributes == null:
		var a := CameraAttributesPractical.new()
		a.dof_blur_far_enabled = true
		a.dof_blur_far_transition = 5.0
		a.dof_blur_amount = 0.07
		camera.attributes = a
	(camera.attributes as CameraAttributesPractical).dof_blur_far_distance = dist


## Luz de rosto do plano atual: `head` é o rosto de quem fala (null apaga) e `who`, o personagem.
func light_face(head: Variant, who: Node3D = null) -> void:
	if head is Vector3:
		var rig := HumanoidRig.of(who)
		face_light.on_face(head, _shot_from, Color(str(rig.appearance.skin)) if rig != null else FaceLight.MID_SKIN)
	else:
		face_light.visible = false


## Volta ao modo de seguir o personagem, mantendo a direção atual da câmera.
func release_shot() -> void:
	light_face(null)
	_blur_beyond(0.0)
	if mode != "shot":
		return
	mode = "follow"
	var fwd := -camera.global_transform.basis.z
	yaw = atan2(-fwd.x, -fwd.z)
	pitch = clampf(asin(clampf(fwd.y, -1.0, 1.0)), PITCH_MIN, PITCH_MAX)
	if drive.vehicle != null:
		return
	if target != null:
		_follow_pos = target.global_position + Vector3(0, FOLLOW_HEIGHT, 0)
	_arm_cur = distance
	_update_follow_camera(0.0, true)
