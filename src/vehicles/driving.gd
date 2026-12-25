class_name Driving
extends Node
## O jogador ao volante: chegar à porta, sentar, dirigir (teclado, controle ou toque), sirene, buzina, câmera e
## descer num lugar livre. O carro (Vehicle) só recebe os comandos; o corpo de Ventura fica com o Player. Na moto, também
## levantá-la do chão e cair com ela.

signal entered(car: Vehicle)
signal left(car: Vehicle)
signal view_changed(label: String)

enum Phase { ON_FOOT, WALKING, BOARDING, DRIVING, STOPPING, LEAVING, LIFTING, THROWN }

const WALK_LIMIT := 2.6              # segundos para chegar à porta; depois disso, senta de onde está
const EXIT_SPEED := 1.2              # m/s: mais rápido que isso, primeiro freia
const STOP_LIMIT := 5.0
const HINT_TIME := 9.0
const HURT := Vector3(3.0, 1.9, 48.0)      # tombo de moto: sem dano até esta velocidade (m/s), dano por m/s, e o máximo
const SLIDES := 0.6                  # quem cai segue com esta parte da velocidade que levava...
const ASIDE := 4.2                   # ... e sai de lado, para não ficar debaixo dela (m/s)
const BY_THE_BIKE := 14.0            # a esta distância da moto que caiu com ele, Ventura continua de capacete (m)

var player: Player
var camera_rig: CameraRig
var police: PoliceDirector
var car: Vehicle                     # o veículo em uso (desde a caminhada até descer)
var phase := Phase.ON_FOOT
var hint_t := 0.0                    # segundos que a HUD ainda mostra os comandos
## Comandos de um robô de testes: {accel, steer, handbrake}; vazio = quem joga
var autopilot: Dictionary = {}

var _t := 0.0
var _steer := 0.0
var _hints_left := 3
var _heaving := false                # já está erguendo a moto do chão
var _downed: Vehicle                 # a moto que caiu com ele por último
var _view := DriveCamera.View.NEAR
var _in_tunnel := false
var _lit_by_tunnel := false


func setup(p: Player, cam: CameraRig, pd: PoliceDirector) -> void:
	name = "Direcao"
	player = p
	camera_rig = cam
	police = pd
	player.interactor.override = func() -> bool:
		if phase == Phase.ON_FOOT:
			return false
		leave()
		return true
	EventBus.player_teleported.connect(func(_p: Vector3) -> void: abandon())
	EventBus.cinematic_started.connect(func(_id: String) -> void:
		abandon()
		player.doff_helmet(true))
	player.died.connect(abandon)


func is_driving() -> bool:
	return phase == Phase.DRIVING or phase == Phase.STOPPING


# ------------------------------------------------------------------ entrar

## Por que não dá para assumir o volante agora ("" = pode).
func why_not(v: Vehicle) -> String:
	if v.locked != "":
		return v.locked
	if v.condition <= 0.0:
		return "O motor não responde."
	if police.encounter != null:
		return "Termine a ocorrência antes de sair daqui."
	if police.in_confrontation():
		return "Agora não."
	return police.custody.why_not_drive(v) if police.custody != null else ""


func can_enter(v: Vehicle) -> bool:
	return phase == Phase.ON_FOOT and v.drivable and v.visible and v.driver == null and police.can_act() \
		and v.linear_velocity.length() < 1.5


func enter(v: Vehicle) -> void:
	if not can_enter(v):
		return
	var no := why_not(v)
	if v.is_down():
		_go_lift(v)
		return
	if no != "":
		EventBus.notify(no, "info")
		return
	car = v
	_watch_fall(true)
	car.driver = player
	car.set_engine(false)
	phase = Phase.WALKING
	_t = 0.0
	player.set_control(false)
	police.gunplay.holster(true)
	player.glide_to(car.door_point(car.way_in(player.global_position)), 2.4)
	police.partner.board(car)


## Já ao volante, com o carro andando a `speed` (m/s): a cena começa daí, sem mostrar ninguém entrando.
func start_at_wheel(v: Vehicle, speed: float) -> void:
	abandon()
	car = v
	_watch_fall(true)
	car.driver = player
	police.gunplay.holster(true)
	player.sit_in(car, 0, true)
	camera_rig.drive.view = _view
	camera_rig.follow_vehicle(car)
	_take_wheel()
	car.start_moving(-car.global_transform.basis.z * speed)


func _sit() -> void:
	phase = Phase.BOARDING
	_t = 0.0
	player.glide_to(null)
	car.open_door(0)


func _take_wheel() -> void:
	phase = Phase.DRIVING
	_steer = 0.0
	car.shut_door(0)
	car.set_engine(true)
	car.headlights = TimeOfDay.night > 0.35
	_in_tunnel = false
	_lit_by_tunnel = false
	car.release()
	player.set_control(true)
	hint_t = HINT_TIME if _hints_left > 0 else 0.0
	_hints_left -= 1
	car.crashed.connect(_on_crashed)
	entered.emit(car)
	EventBus.vehicle_entered.emit(car.vehicle_id)


# ------------------------------------------------------------------ descer

func leave() -> void:
	if phase != Phase.DRIVING or not player.control_enabled:
		return
	phase = Phase.STOPPING
	_t = 0.0


func _get_out() -> void:
	phase = Phase.LEAVING
	_t = 0.0
	_let_go()
	car.open_door(0)
	player.set_control(false)
	camera_rig.follow_vehicle(null)
	police.partner.alight()


## Solta os comandos e o motor. As luzes da sirene ficam; o som, não.
func _let_go() -> void:
	car.accel = 0.0
	car.steer_input = 0.0
	car.handbrake = true
	car.audio.honk(false)
	car.set_engine(false)
	if car.siren == Vehicle.Siren.SOUND:
		car.set_siren_mode(Vehicle.Siren.LIGHTS)
	if car.crashed.is_connected(_on_crashed):
		car.crashed.disconnect(_on_crashed)


func _step_out() -> void:
	var spot := car.exit_spot()
	var v := car
	player.step_out(spot, v.rotation.y)
	_finish()
	player.set_control(true)
	get_tree().create_timer(0.35, false).timeout.connect(func() -> void:
		if is_instance_valid(v):
			v.shut_door(0))
	left.emit(v)
	EventBus.vehicle_left.emit(v.vehicle_id)


func _finish() -> void:
	phase = Phase.ON_FOOT
	_watch_fall(false)
	car.handbrake = false
	car.driver = null
	camera_rig.follow_vehicle(null)
	_show_driver(true, true)
	car = null


## Sai na hora, sem cena (teletransporte, cinemática, fim da partida). Quem chamou põe o jogador no lugar.
func abandon() -> void:
	if phase == Phase.ON_FOOT:
		return
	if phase == Phase.THROWN:
		phase = Phase.ON_FOOT
		return
	var v := car
	_let_go()
	player.glide_to(null)
	v.shut_door(0, true)
	if phase == Phase.LIFTING:
		_drop_hold()
	if player.ride != null:
		player.step_out(v.exit_spot(), v.rotation.y)
	_finish()
	v.linear_velocity = Vector3.ZERO
	police.partner.regroup()
	left.emit(v)


# ------------------------------------------------------------------ a moto no chão

func _watch_fall(on: bool) -> void:
	var moto := car as Motorcycle
	if moto == null or moto.fell.is_connected(_on_fell) == on:
		return
	if on:
		moto.fell.connect(_on_fell)
	else:
		moto.fell.disconnect(_on_fell)


## Ela foi ao chão: quem estava em cima sai escorregando, se machuca conforme a velocidade e leva um tempo para se levantar.
func _on_fell(push: Vector3) -> void:
	if player.ride == null:
		abandon()                        # ainda não tinha montado
		return
	var moto := car as Motorcycle
	var aside := moto.lift_spot() - moto.global_position
	_let_go()
	player.tumble(Vector3(push.x, 0.0, push.z) * SLIDES + Vector3(aside.x, 0.0, aside.z).normalized() * ASIDE)
	_finish()
	_downed = moto
	phase = Phase.THROWN
	player.set_control(false)
	Input.start_joy_vibration(0, 0.6, 1.0, 0.35)
	left.emit(moto)
	EventBus.vehicle_left.emit(moto.vehicle_id)
	var hurt := clampf((push.length() - HURT.x) * HURT.y, 0.0, HURT.z)
	if hurt > 0.0:
		player.damage(hurt, "queda de moto")


## Moto no chão: antes de montar, é preciso erguê-la.
func _go_lift(v: Vehicle) -> void:
	car = v
	phase = Phase.LIFTING
	_heaving = false
	_t = 0.0
	player.set_control(false)
	police.gunplay.holster(true)
	player.glide_to((car as Motorcycle).lift_spot(), 2.4)


func _lift() -> void:
	var moto := car as Motorcycle
	if not _heaving:
		if player.is_gliding() and _t < WALK_LIMIT:
			return
		_heaving = true
		_t = 0.0
		player.glide_to(moto.lift_spot(true), 0.5)
		moto.lift()
	player.face_towards(moto.global_position)
	var rig := player.rig
	rig.effort = smoothstep(0.0, 1.0, _t / Motorcycle.LIFT.y)
	rig.pose = "heave" if _t < Motorcycle.LIFT.y else "idle"
	rig.reach = {}
	if _t < Motorcycle.LIFT.y:
		var to := rig.global_transform.affine_inverse()
		var grips := moto.lift_grips()
		for k in 2:
			var p := to * grips[k]
			rig.reach["mao_e" if p.x < (to * grips[1 - k]).x else "mao_d"] = p
	if _t >= Motorcycle.LIFT.x and not moto.is_lifting():
		player.glide_to(null)
		_drop_hold()
		_finish()
		player.set_control(true)


func _drop_hold() -> void:
	player.rig.pose = "idle"
	player.rig.reach = {}


## Depois de um tombo ele segue de capacete, que logo volta a montar. Indo embora dali ou parando para conversar, tira.
func _mind_helmet() -> void:
	if not player.rig.has_helmet():
		return
	if DialogueManager.is_active():
		player.doff_helmet(true)
	elif not is_instance_valid(_downed) or not _downed.visible or player.global_position.distance_to(_downed.global_position) > BY_THE_BIKE:
		player.doff_helmet()


# ------------------------------------------------------------------ ciclo

func _physics_process(delta: float) -> void:
	if phase == Phase.ON_FOOT:
		_mind_helmet()
		return
	if phase == Phase.THROWN:
		if not player.is_tumbling():
			phase = Phase.ON_FOOT
			player.set_control(true)
		return
	if car == null or not is_instance_valid(car):
		phase = Phase.ON_FOOT
		return
	_t += delta
	match phase:
		Phase.WALKING:
			if not player.is_gliding() or _t > WALK_LIMIT:
				_sit()
		Phase.BOARDING:
			if _due(car.pace().x) and player.ride == null:
				player.sit_in(car, 0)
				camera_rig.drive.view = _view
				camera_rig.follow_vehicle(car)
			if _due(car.pace().y):
				_take_wheel()
		Phase.DRIVING:
			if car.locked != "":
				EventBus.notify(car.locked, "negative")
				phase = Phase.STOPPING       # bloqueada à distância: o motor corta e ela para
				_t = 0.0
			else:
				_drive(delta)
		Phase.STOPPING:
			car.steer_input = move_toward(car.steer_input, 0.0, delta * 3.0)
			car.accel = -signf(car.speed) * 0.9 if absf(car.speed) > 0.6 else 0.0
			if absf(car.speed) < EXIT_SPEED or _t > STOP_LIMIT:
				_get_out()
		Phase.LEAVING:
			if _due(car.pace().z) and player.ride != null and not player.is_getting_out():
				player.get_out(car.exit_spot())
			if _due(car.pace().w):
				_step_out()
		Phase.LIFTING:
			_lift()


## Passou o momento `at` desta fase? (Vehicle.pace vem em precisão simples: 0,8 chega como 0,80000001)
func _due(at: float) -> bool:
	return _t >= at - 0.0001


## O que aparece de quem dirige: tudo, visto de fora; de dentro, só o corpo (os braços no volante), e nada ao
## olhar para trás.
func _show_driver(head: bool, body: bool) -> void:
	player.rig.set_head_hidden(not head)
	if player.rig.mesh_instance.visible != body:
		player.rig.set_visible_mesh(body)


func _drive(delta: float) -> void:
	hint_t = maxf(0.0, hint_t - delta)
	_tunnel_lights()
	var inside := camera_rig.drive.is_cabin() and camera_rig.mode == "follow"
	_show_driver(not inside, not (inside and camera_rig.drive.is_facing_back()))
	if police.partner.is_sitting_down() and absf(car.speed) < 3.0:
		car.accel = 0.0                    # ele está com a porta aberta: não arranca agora
		car.handbrake = true
		return
	if not autopilot.is_empty():
		car.accel = float(autopilot.get("accel", 0.0))
		car.steer_input = float(autopilot.get("steer", 0.0))
		car.handbrake = bool(autopilot.get("handbrake", false))
		return
	if not player.control_enabled:
		# conversa ou cena: o carro encosta sozinho
		car.accel = -signf(car.speed) * 0.5 if absf(car.speed) > 0.5 else 0.0
		car.steer_input = move_toward(car.steer_input, 0.0, delta * 2.0)
		car.handbrake = false
		return
	car.accel = Input.get_action_strength("drive_accel") - Input.get_action_strength("drive_brake")
	car.handbrake = Input.is_action_pressed("drive_handbrake")
	# o volante acompanha a mão: rápido devagar, com calma em alta velocidade; soltar volta mais depressa
	var want := Input.get_axis("move_left", "move_right")
	var rate := lerpf(5.5, 2.6, clampf(absf(car.speed) / 30.0, 0.0, 1.0))
	if absf(want) < absf(_steer) or signf(want) != signf(_steer):
		rate *= 1.8
	_steer = move_toward(_steer, want, rate * delta)
	car.steer_input = _steer
	camera_rig.drive.look_back = Input.is_action_pressed("drive_look_back")
	if not car.audio.is_honking() == Input.is_action_pressed("drive_horn"):
		car.audio.honk(not car.audio.is_honking())


func _unhandled_input(event: InputEvent) -> void:
	if phase != Phase.DRIVING or not player.control_enabled or event.is_echo():
		return
	if event.is_action_pressed("drive_siren") and car.has_siren():
		car.set_siren_mode((car.siren + 1) % 3)
		AudioManager.play_ui("hover")
	elif event.is_action_pressed("drive_camera"):
		view_changed.emit(camera_rig.drive.next_view())
		_view = camera_rig.drive.view
	elif event.is_action_pressed("drive_lights"):
		car.headlights = not car.headlights
		_lit_by_tunnel = false
		AudioManager.play_ui("hover")


## No túnel o farol acende sozinho; na saída, se foi o túnel que acendeu, volta a ser como estava.
func _tunnel_lights() -> void:
	var inside: bool = WorldRegistry.layout != null and WorldRegistry.layout.cover_at(car.global_position) > 0.0
	if inside == _in_tunnel:
		return
	_in_tunnel = inside
	if inside and not car.headlights:
		car.headlights = true
		_lit_by_tunnel = true
	elif not inside and _lit_by_tunnel:
		car.headlights = TimeOfDay.night > 0.35
		_lit_by_tunnel = false


## Batida: quem dirige também sente.
func _on_crashed(strength: float, _point: Vector3, _other: Node) -> void:
	if not is_driving():
		return                             # caiu da moto com ela: o tombo já conta
	if strength > 8.0:
		player.damage((strength - 8.0) * 2.4, "batida")
	Input.start_joy_vibration(0, clampf(strength / 14.0, 0.1, 0.7), clampf(strength / 9.0, 0.2, 1.0), 0.22)
