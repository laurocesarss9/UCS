class_name Player
extends CharacterBody3D
## Soldado Ventura: controle em terceira pessoa relativo à câmera. Andar, correr, disparar
## (com fôlego), agachar, pular, subir meios-fios e degraus, dano por queda e interação. No
## confronto, encosta em cobertura (PlayerCover) e anda de lado e de costas enquanto mira.

signal health_changed(health: float, max_health: float)
signal stamina_changed(stamina: float)
signal died()

const WALK := 1.9
const RUN := 4.3
const SPRINT := 6.9
const CROUCH := 1.7
const JUMP_VELOCITY := 4.6
const GRAVITY := 15.0
const ACCEL := 13.0
const DECEL := 16.0
const AIR_ACCEL := 2.5
const TURN_RATE := 11.0
const STEP_HEIGHT := 0.42
const MAX_HEALTH := 100.0
const MAX_STAMINA := 100.0
const FALL_DAMAGE_SPEED := 11.0
const VOID_Y := -12.0             # mais baixo que isto só atravessando o mapa: volta ao último chão firme
const BODY_MASK := 4 | Vehicle.MASK    # pessoas, cenário, veículos e objetos

var rig: HumanoidRig
var interactor: Interactor
var camera_rig: CameraRig
var health := MAX_HEALTH
var stamina := MAX_STAMINA
var crouching := false
var sprinting := false
var walking := false
var control_enabled := true
var input_override := Vector2.ZERO   # usado por cinemáticas/bot de testes
var use_input_override := false
var district_id := ""
var speed_cap := INF                 # escoltando alguém: não dá para correr
var effort := 1.0                    # quanto o disparo cansa (menor na adrenalina de uma perseguição)
var aiming := false                  # observando ou mirando: anda devagar, corpo virado para a câmera
var alert := false                   # confronto ou arma na mão: "agachar" encosta na cobertura
var urgent := false                  # perseguição, confronto ou arma na mão: não é hora de cumprimentar ninguém
var slowed := false                  # usando o kit: só anda
var downed := false                  # caído, esperando ajuda (Confrontation)
var cover := PlayerCover.new()
var catch_fall: Callable             # () -> bool: alguém segura Ventura quando a vida acaba? (Confrontation)
var ride: Vehicle                    # veículo em que está sentado (quem cuida disso é o Driving)
var _stamina_delay := 0.0
var _stagger := 0.0                  # segundos ainda sem equilíbrio (stagger): só anda
var _was_on_floor := true
var _max_fall_speed := 0.0
var _firm := Vector3.INF           # último lugar em que pisou firme (guardado a cada meio segundo)
var _firm_t := 0.0
var _visual_offset := 0.0
var _shape: CollisionShape3D
var _capsule: CapsuleShape3D
var _regen_delay := 0.0
var _face_yaw := NAN
var _gesture_timer := 0.0
var _glide: Variant = null           # ponto para onde a cena leva o jogador (abordagem, socorro)
var _glide_speed := 1.4
var _seat := 0
var _seat_from := Transform3D.IDENTITY    # de onde veio (ou para onde vai) o corpo, no espaço do carro
var _seat_k := 1.0                        # 0 fora do carro, 1 sentado
var _getting_out := false


func _ready() -> void:
	collision_layer = 2
	collision_mask = BODY_MASK
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.45
	floor_constant_speed = true
	floor_block_on_wall = true
	safe_margin = 0.02
	_capsule = CapsuleShape3D.new()
	_capsule.radius = 0.3
	_capsule.height = 1.76
	_shape = CollisionShape3D.new()
	_shape.shape = _capsule
	_shape.position = Vector3(0, 0.88, 0)
	add_child(_shape)
	rig = HumanoidRig.new()
	rig.name = "Visual"
	add_child(rig)
	rig.setup(Appearance.for_character("ventura"))
	rig.footstep.connect(_on_footstep)
	interactor = Interactor.new()
	interactor.name = "Interator"
	add_child(interactor)
	interactor.player = self
	add_to_group("player")


func set_camera_rig(cr: CameraRig) -> void:
	camera_rig = cr


func teleport(pos: Vector3, yaw: float) -> void:
	EventBus.player_teleported.emit(pos)
	global_position = pos + Vector3(0, 0.05, 0)
	_firm = global_position
	rotation = Vector3(0, yaw, 0)
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	glide_to(null)
	speed_cap = INF
	effort = 1.0
	aiming = false
	slowed = false
	_stagger = 0.0
	cover.leave()
	if camera_rig != null:
		camera_rig.snap_behind(yaw)


func set_control(enabled: bool) -> void:
	control_enabled = enabled
	if not enabled:
		sprinting = false


func get_interaction_point() -> Vector3:
	return global_position + Vector3(0, 1.0, 0)


## Vira o corpo suavemente para um ponto (diálogos, cinemáticas). NAN cancela.
func face_towards(p: Vector3) -> void:
	var d := p - global_position
	d.y = 0.0
	if d.length() > 0.05:
		_face_yaw = CityLayout.yaw_from_dir(d)


## Perde o equilíbrio (alguém se soltou com um tranco): por uns instantes só dá para andar.
func stagger(seconds: float) -> void:
	_stagger = maxf(_stagger, seconds)


## Pose curta com os braços (ordem de parada, rádio), que volta sozinha para o repouso.
func gesture(pose: String, seconds: float) -> void:
	rig.pose = pose
	_gesture_timer = seconds


## Leva o jogador andando até um ponto próximo, com o controle travado (cenas). null cancela.
func glide_to(point: Variant, speed: float = 1.4) -> void:
	_glide = point
	_glide_speed = speed
	# na cena, só o cenário segura: um poste ou alguém no meio não pode deixar Ventura longe do lugar
	collision_mask = 1 if point != null else BODY_MASK


func is_gliding() -> bool:
	return _glide != null


## Abaixado agora, por agachar ou por estar atrás de uma cobertura baixa.
func is_low() -> bool:
	return cover.is_low() if cover.active else crouching


## Encosta na cobertura mais próxima. Falso se não houver nenhuma ao alcance.
func take_cover() -> bool:
	var found := cover_near()
	if found.is_empty():
		return false
	cover.enter(found)
	crouching = false
	sprinting = false
	return true


## Obstáculo em que daria para encostar agora (HUD), ou vazio.
func cover_near() -> Dictionary:
	var look := Basis(Vector3.UP, camera_rig.yaw if camera_rig != null else rotation.y) * Vector3.FORWARD
	return PlayerCover.find(get_world_3d().direct_space_state, global_position, look)


# ------------------------------------------------------------------ no carro

## Senta no banco `seat` do veículo: daqui em diante o corpo acompanha o carro.
func sit_in(car: Vehicle, seat: int) -> void:
	ride = car
	_seat = seat
	_seat_from = car.global_transform.affine_inverse() * global_transform
	_seat_k = 0.0
	_getting_out = false
	cover.leave()
	crouching = false
	sprinting = false
	aiming = false
	rig.disarm()
	collision_layer = 0
	_shape.disabled = true


## Começa a descer para `spot` (chão, no mundo); step_out() termina.
func get_out(spot: Vector3) -> void:
	_getting_out = true
	_seat_from = ride.global_transform.affine_inverse() * Transform3D(Basis(Vector3.UP, ride.rotation.y), spot)


func is_getting_out() -> bool:
	return _getting_out


## De pé, fora do carro.
func step_out(spot: Vector3, yaw: float) -> void:
	ride = null
	_getting_out = false
	_shape.disabled = false
	collision_layer = 2
	rig.position = Vector3.ZERO
	rig.pose = "idle"
	rig.reach = {}
	velocity = Vector3.ZERO
	global_transform = Transform3D(Basis(Vector3.UP, yaw), spot + Vector3(0, 0.03, 0))
	reset_physics_interpolation()
	_firm = spot
	_max_fall_speed = 0.0


func _ride_along(delta: float) -> void:
	_seat_k = move_toward(_seat_k, 0.0 if _getting_out else 1.0, delta / 0.48)
	var k := smoothstep(0.0, 1.0, _seat_k)
	var s := ride.seat(_seat)
	var place := Transform3D(Basis.IDENTITY, Vector3(s.x, 0.0, s.z))
	if k < 1.0:
		place = Transform3D(Basis(_seat_from.basis.get_rotation_quaternion().slerp(Quaternion.IDENTITY, k)), _seat_from.origin.lerp(place.origin, k))
	global_transform = ride.global_transform * place
	rig.position = Vector3(0, s.y * k, 0)
	velocity = ride.linear_velocity
	rig.speed = 0.0
	rig.crouch = 0.0
	rig.airborne = false
	rig.strafe = Vector2(0, 1)
	rig.pose = "idle" if _getting_out else ("drive" if _seat == 0 else "ride")
	rig.reach = {} if _getting_out or _seat_k < 0.5 else ride.limbs_of(_seat, rig.scale.y)
	_update_stamina(delta)


func head_position() -> Vector3:
	return rig.head_position() if rig != null else global_position + Vector3(0, 1.62, 0)


func _physics_process(delta: float) -> void:
	if ride != null:
		_ride_along(delta)
		return
	var input := Vector2.ZERO
	if use_input_override:
		input = input_override
	elif control_enabled:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if Input.is_action_just_pressed("crouch"):
			if cover.active:
				crouching = not cover.high
				cover.leave()
			elif not alert or not take_cover():
				crouching = not crouching
				if not crouching and not _can_stand():
					crouching = true
		if Input.is_action_just_pressed("walk"):
			walking = not walking
	var cam_yaw := camera_rig.yaw if camera_rig != null else rotation.y
	var wish := Basis(Vector3.UP, cam_yaw) * Vector3(input.x, 0.0, input.y)
	var amount := clampf(wish.length(), 0.0, 1.0)
	if amount > 0.001:
		wish = wish / maxf(wish.length(), 1.0)
	_stagger = maxf(0.0, _stagger - delta)
	var held_back := slowed or _stagger > 0.0
	var want_sprint := control_enabled and Input.is_action_pressed("sprint") and amount > 0.5 and not crouching \
		and not aiming and not held_back and speed_cap > SPRINT
	if cover.active and (want_sprint or _glide != null or not is_on_floor()):
		cover.leave()
	if want_sprint and stamina > 1.0:
		sprinting = true
	elif not want_sprint or stamina <= 0.0:
		sprinting = false
	var top_speed := RUN
	if crouching:
		top_speed = CROUCH
	elif sprinting:
		top_speed = SPRINT
	elif walking or aiming or held_back:
		top_speed = WALK
	top_speed = minf(top_speed, speed_cap)
	var target := wish.normalized() * top_speed * amount if amount > 0.001 else Vector3.ZERO
	if _glide != null:
		target = _glide_velocity(delta)
	elif cover.active:
		var look := Basis(Vector3.UP, cam_yaw) * Vector3.FORWARD
		target = cover.velocity(get_world_3d().direct_space_state, global_position, wish * amount, look, aiming, delta)
		if camera_rig != null:
			# espiando, a câmera passa para o ombro do lado da quina
			camera_rig.shoulder_side = signf((cover.tangent() * cover.side).dot(look.cross(Vector3.UP))) if cover.high and cover.peeking else 1.0
	elif camera_rig != null:
		camera_rig.shoulder_side = 1.0
	var on_floor := is_on_floor()
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	var rate := (ACCEL if target.length() > hv.length() else DECEL) if on_floor else AIR_ACCEL
	hv = target if cover.active and _glide == null else hv.move_toward(target, rate * delta * maxf(top_speed, 1.0) * 0.6)
	velocity.x = hv.x
	velocity.z = hv.z
	# Gravidade e pulo
	if not on_floor:
		velocity.y -= GRAVITY * delta
		_max_fall_speed = maxf(_max_fall_speed, -velocity.y)
	elif control_enabled and not use_input_override and Input.is_action_just_pressed("jump") and not crouching:
		velocity.y = JUMP_VELOCITY
		on_floor = false
	# Subir meios-fios/degraus antes de deslizar
	if on_floor and hv.length() > 0.2:
		_try_step_up(hv * delta)
	move_and_slide()
	_land_check(delta)
	# Orientação do corpo segue o movimento (ou um alvo pedido por diálogo/cinemática)
	if aiming and control_enabled:
		rotation.y = Util.damp_angle(rotation.y, cam_yaw, TURN_RATE * 1.4, delta)
		_face_yaw = NAN
	elif cover.active:
		rotation.y = Util.damp_angle(rotation.y, cover.facing_yaw(), TURN_RATE, delta)
		_face_yaw = NAN
	elif hv.length() > 0.25 and _glide == null:
		var want_yaw := atan2(-hv.x, -hv.z)
		rotation.y = Util.damp_angle(rotation.y, want_yaw, TURN_RATE, delta)
		_face_yaw = NAN
	elif not is_nan(_face_yaw):
		rotation.y = Util.damp_angle(rotation.y, _face_yaw, TURN_RATE * 0.6, delta)
		if absf(angle_difference(rotation.y, _face_yaw)) < 0.01:
			_face_yaw = NAN
	if _gesture_timer > 0.0:
		_gesture_timer -= delta
		if _gesture_timer <= 0.0:
			rig.pose = "idle"
	_update_stamina(delta)
	_update_capsule(delta)
	# Animação
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	rig.speed = flat.length()
	rig.crouch = 1.0 if is_low() else 0.0
	if (aiming or cover.active) and flat.length() > 0.2:
		var local := global_transform.basis.inverse() * flat.normalized()
		rig.strafe = Vector2(local.x, -local.z)
	else:
		rig.strafe = Vector2(0, 1)
	rig.lean = signf(cover.tangent().dot(global_transform.basis.x)) * cover.side if cover.active and cover.high and cover.peeking else 0.0
	rig.airborne = not is_on_floor() and _max_fall_speed > 1.5
	_visual_offset = move_toward(_visual_offset, 0.0, delta * 2.2)
	rig.position.y = -_visual_offset


func _glide_velocity(delta: float) -> Vector3:
	var d: Vector3 = (_glide as Vector3) - global_position
	d.y = 0.0
	if d.length() < 0.04:
		glide_to(null)
		return Vector3.ZERO
	return d.normalized() * minf(_glide_speed, d.length() / maxf(delta, 0.001))


## Sobe meios-fios e degraus. Com um carro ou uma parede ao lado do degrau, sobe deslizando por ele, em
## vez de ficar preso no canto entre os dois.
func _try_step_up(motion: Vector3) -> void:
	var xf := global_transform
	var probe := motion.normalized() * maxf(motion.length(), 0.12)
	if not test_move(xf, probe):
		return
	var up := Vector3(0, STEP_HEIGHT, 0)
	if test_move(xf, up):
		return
	var raised := xf.translated(up)
	var col := KinematicCollision3D.new()
	if test_move(raised, probe, col):
		var wall := Vector3(col.get_normal().x, 0.0, col.get_normal().z)
		var along := probe.slide(wall.normalized()) if wall.length() > 0.1 else Vector3.ZERO
		if along.length() < probe.length() * 0.05:
			return
		probe = along.normalized() * probe.length() + wall.normalized() * 0.01
		if test_move(raised, probe):
			return
	if test_move(raised.translated(probe), Vector3(0, -STEP_HEIGHT - 0.05, 0), col):
		if col.get_normal().y > 0.75:
			var new_pos := raised.origin + probe + col.get_travel()
			var dy := new_pos.y - global_position.y
			if dy > 0.03 and dy <= STEP_HEIGHT:
				global_position = new_pos
				_visual_offset = minf(_visual_offset + dy, 0.4)


func _land_check(delta: float) -> void:
	var on_floor := is_on_floor()
	_firm_t -= delta
	if on_floor and _firm_t <= 0.0:
		_firm_t = 0.5
		_firm = global_position
	elif global_position.y < VOID_Y and _firm.is_finite():
		push_warning("[Player] caiu do mapa em %s; volta para %s" % [global_position, _firm])
		global_position = _firm
		velocity = Vector3.ZERO
		_max_fall_speed = 0.0
		reset_physics_interpolation()
	if on_floor and not _was_on_floor:
		if _max_fall_speed > FALL_DAMAGE_SPEED:
			damage((_max_fall_speed - FALL_DAMAGE_SPEED) * 9.0, "queda")
		if _max_fall_speed > 3.0:
			AudioManager.play_sfx_3d("passo_concreto", global_position, -2.0, 0.8)
		_max_fall_speed = 0.0
	elif on_floor:
		_max_fall_speed = 0.0
	_was_on_floor = on_floor


func _update_stamina(delta: float) -> void:
	var before := stamina
	if sprinting and Vector3(velocity.x, 0, velocity.z).length() > 4.0:
		stamina = maxf(0.0, stamina - 17.0 * effort * delta)
		_stamina_delay = 1.1
	else:
		_stamina_delay -= delta
		if _stamina_delay <= 0.0:
			stamina = minf(MAX_STAMINA, stamina + 14.0 * delta)
	if absf(stamina - before) > 0.001:
		stamina_changed.emit(stamina)
	# Regeneração lenta de vida fora de perigo
	_regen_delay -= delta
	if _regen_delay <= 0.0 and health < MAX_HEALTH and health > 0.0:
		health = minf(MAX_HEALTH, health + 2.0 * delta)
		health_changed.emit(health, MAX_HEALTH)


func _update_capsule(delta: float) -> void:
	var want := 1.15 if is_low() else 1.76
	_capsule.height = move_toward(_capsule.height, want, delta * 3.0)
	_shape.position.y = _capsule.height * 0.5


func _can_stand() -> bool:
	var params := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.7
	params.shape = cap
	params.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0, 0.9, 0))
	params.collision_mask = 1
	params.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(params, 1).is_empty()


func damage(amount: float, _source: String = "") -> void:
	if health <= 0.0 or downed:
		return
	health = maxf(0.0, health - amount)
	_regen_delay = 6.0
	health_changed.emit(health, MAX_HEALTH)
	EventBus.player_damaged.emit(amount, health)
	if health <= 0.0 and catch_fall.is_valid() and catch_fall.call():
		health = 1.0         # caiu, mas alguém vem levantar
		return
	if health <= 0.0:
		set_control(false)
		died.emit()
		EventBus.player_died.emit()


func revive() -> void:
	health = MAX_HEALTH
	stamina = MAX_STAMINA
	downed = false
	health_changed.emit(health, MAX_HEALTH)
	set_control(true)


func _on_footstep(_left: bool) -> void:
	var surface := "concreto"
	var layout: CityLayout = WorldRegistry.layout
	if layout != null:
		var p := global_position
		if layout.is_carriageway(p.x, p.z):
			surface = "asfalto"
		elif p.z > float(layout.coast.get("calcadao_z", [220, 230])[1]) + 0.5 and p.y < 0.5:
			surface = "areia"
	var vol := -10.0 if crouching else (-4.0 if sprinting else -7.0)
	AudioManager.play_sfx_3d("passo_" + surface, global_position, vol, randf_range(0.9, 1.1))


func to_dict() -> Dictionary:
	var p := ride.exit_spot() if ride != null else global_position
	return {"pos": [p.x, p.y, p.z], "yaw": rotation.y, "health": health}


func from_dict(d: Dictionary) -> void:
	var p: Array = d.get("pos", [])
	if p.size() == 3:
		teleport(Vector3(p[0], p[1], p[2]), float(d.get("yaw", 0.0)))
	health = float(d.get("health", MAX_HEALTH))
