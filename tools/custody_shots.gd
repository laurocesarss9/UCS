extends "res://tools/shot_stage.gd"
## Fotos de levar alguém até a delegacia (validação visual): a porta de trás, o banco, a viagem, o balcão e a porta da
## custódia.
##   xvfb-run godot --fixed-fps 20 --path . res://tools/custody_shots.tscn -- <pasta> embarque viagem balcao porto
## HORA e CLIMA (variáveis de ambiente) mudam a cena.

const CORNER := Vector3(-60.0, 0.0, 110.0)

var car: Vehicle
var desk: StationDesk
var _seed := 3


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_open_dir(args)
	await _start_shift(float(OS.get_environment("HORA")) if OS.has_environment("HORA") else 16.0)
	if OS.has_environment("CLIMA"):
		world.weather.set_weather(OS.get_environment("CLIMA"), 0.0)
	car = session.entities.vehicle(GameSession.SHIFT_CAR)
	desk = police.desk
	for a in args.slice(1):
		await call("_" + a)
	get_tree().quit(0)


## A viatura junto do meio-fio, na mão da rua, e Ventura na calçada ao lado dela.
func _park(at: Vector3) -> void:
	world.streamer.ensure_loaded(at)
	var near := session.traffic.net.nearest(at)
	var l: RoadNetwork.Lane = near.lane
	var p := l.at(near.s)
	var out := Vector3(-l.dir.z, 0.0, l.dir.x)
	while world.layout.is_carriageway(p.x + out.x * 1.2, p.z + out.z * 1.2):
		p += out * 0.1
	car.place(p + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.dir))
	car.release()
	player.teleport(_ground(car.to_global(Vector3(2.3, 0, 2.6))), car.rotation.y + 0.5)
	await _seconds(0.8)


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, world.layout.surface_height(p.x, p.z) + 0.02, p.z)


## Alguém com um mandado em aberto, já algemado, em `at`.
func _cuffed(at: Vector3) -> NPC:
	_seed += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_seed, "fotos"])
	var n := session.crowd.borrow(Appearance.random(rng, "princesa"), "princesa")
	n.place(_ground(at), CityLayout.yaw_from_dir(player.global_position - at))
	for k in 6000:
		n.person_seed = hash([_seed, k, "mandado"])
		n.person = null
		if String(police.person_for(n).issue.get("tipo", "")) == "mandado":
			break
	var c := Custody.new()
	police.custody = c
	c.ended.connect(police._on_custody_ended)
	police.add_child(c)
	n.take_over(c)
	c.begin(police, n, police.person_for(n), true, "Mandado de prisão em aberto")
	await _seconds(0.4)
	return n


## De um ponto a outro, no espaço da viatura.
func _from_car(from: Vector3, to: Vector3, fov: float) -> void:
	session.camera_rig.set_shot(car.to_global(from), car.to_global(to), 0.0, true, fov)


func _board() -> void:
	player.global_position = _ground(car.door_point(0))
	await _seconds(0.1)
	session.driving.enter(car)
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 6.0)
	await _until(police.partner.is_riding, 8.0)


## Da calçada ao banco de trás.
func _embarque() -> void:
	await _park(CORNER)
	await _cuffed(car.to_global(Vector3(2.9, 0, 3.4)))
	await _seconds(1.8)
	player.global_position = _ground(car.to_global(Vector3(2.0, 0, 1.0)))
	player.rotation.y = CityLayout.yaw_from_dir(-car.global_transform.basis.x)
	session.camera_rig.snap_behind(player.rotation.y)
	await _seconds(1.2)
	await _shot("embarque_1_convite")
	var ride := police.custody.ride
	police.use_rear_door(car, Vehicle.REAR_RIGHT)
	_from_car(Vector3(3.6, 1.75, 3.0), Vector3(0.9, 1.0, 0.7), 46.0)
	await _until(func() -> bool: return ride.step == CustodyRide.Step.SITTING, 8.0)
	await _seconds(0.14)
	await _shot("embarque_2_mao")
	await _seconds(0.25)
	await _shot("embarque_3_senta")
	await _until(ride.is_aboard, 4.0)
	await _seconds(0.8)
	_from_car(Vector3(2.7, 1.5, 0.3), Vector3(0.2, 1.05, 0.75), 44.0)
	await _seconds(0.3)
	await _shot("embarque_4_banco")
	session.camera_rig.release_shot()


## O movimento de entrar e de sair, quadro a quadro, visto por trás da porta.
func _movimento() -> void:
	await _park(CORNER)
	police.partner.leave()                   # ninguém na frente da câmera
	await _cuffed(car.to_global(Vector3(2.4, 0, 2.6)))
	var ride := police.custody.ride
	for way: String in ["entra", "sai"]:
		player.global_position = _ground(car.to_global(Vector3(2.0, 0, 1.4)))
		police.use_rear_door(car, Vehicle.REAR_RIGHT)
		_from_car(Vector3(2.9, 2.5, 3.9), Vector3(0.95, 0.85, 0.75), 44.0)
		if way == "entra":
			await _until(func() -> bool: return ride.step == CustodyRide.Step.SITTING, 8.0)
		for i in 9:
			await _shot("movimento_%s_%d" % [way, i])
			for k in 3:
				await get_tree().process_frame
		await _until(func() -> bool: return not ride.is_busy(), 5.0)
		await _seconds(0.5)
	session.camera_rig.release_shot()


## No trânsito, com a rota até a delegacia e a conversa no banco de trás.
func _viagem() -> void:
	if police.custody == null or not police.custody.ride.is_aboard():
		await _park(CORNER)
		await _cuffed(car.to_global(Vector3(2.0, 0, 1.6)))
		police.use_rear_door(car, Vehicle.REAR_RIGHT)
		await _until(police.custody.ride.is_aboard, 10.0)
	await _board()
	var bot := DriveBot.new(session.driving)
	bot.careful = true
	bot.go(session.traffic.net, desk.at("entrada"))
	var t := 0.0
	var step := 0
	while t < 40.0 and step < 3:
		var dt := get_physics_process_delta_time()
		bot.tick(dt)
		await get_tree().physics_frame
		t += dt
		if step == 0 and DialogueManager.is_barking() and police.custody.talk.said.size() == 1 and t > 6.0:
			step = 1
			await _shot("viagem_1_conversa")
			var c := car.global_transform
			session.camera_rig.set_shot(c * Vector3(0.25, 1.55, -3.4), c * Vector3(0.0, 1.0, 0.4), 0.0, true, 38.0)
			await get_tree().process_frame
			await _shot("viagem_2_de_frente")
			session.camera_rig.release_shot()
			while session.camera_rig.drive.view != DriveCamera.View.CABIN:
				session.camera_rig.drive.next_view()
			t = 20.0
		elif step == 1 and t > 21.0:
			step = 3
			await _shot("viagem_3_cabine")
	bot.stop()
	while session.camera_rig.drive.view != DriveCamera.View.NEAR:
		session.camera_rig.drive.next_view()


## Na porta da delegacia: descer, o balcão e a porta da custódia.
func _balcao() -> void:
	if police.custody != null:
		police.reset()
		await _seconds(0.5)
	await _park(Vector3(-449.0, 0, -156))
	var n := await _cuffed(car.to_global(Vector3(2.0, 0, 1.6)))
	var c := police.custody
	police.use_rear_door(car, Vehicle.REAR_RIGHT)
	await _until(c.ride.is_aboard, 10.0)
	await _seconds(1.0)
	player.global_position = _ground(car.to_global(Vector3(1.9, 0, 1.0)))
	police.use_rear_door(car, Vehicle.REAR_RIGHT)
	_from_car(Vector3(4.4, 1.9, 5.2), Vector3(0.6, 1.0, 0.2), 52.0)
	await _seconds(0.45)
	await _shot("balcao_1_desce")
	await _until(func() -> bool: return c.ride.step == CustodyRide.Step.ON_FOOT, 5.0)
	session.camera_rig.release_shot()
	player.global_position = _ground(desk.at("atendimento")) + Vector3(0.2, 0.05, 0.1)
	n.place(_ground(desk.at("atendimento") + Vector3(0.95, 0, 0.45)), 0.0)
	c.follower.reset()
	player.rotation.y = 0.0
	session.camera_rig.snap_behind(0.35)
	await _seconds(1.0)
	await _shot("balcao_2_aviso")
	desk.open(c)
	await _seconds(1.6)
	await _shot("balcao_3_chegada")
	await _to_choice()
	await _seconds(0.4)
	await _shot("balcao_4_escolha")
	_choose("familia")
	await _until(func() -> bool: return desk.step == StationDesk.Step.LEADING, 20.0, true)
	session.camera_rig.set_shot(Vector3(-459.6, 1.75, -166.2), Vector3(-458.75, 1.1, -171.4), 0.0, true, 56.0)
	await _seconds(0.5)
	await _shot("balcao_5_porta")
	await _until(func() -> bool: return desk.step == StationDesk.Step.INSIDE, 8.0)
	await _shot("balcao_6_dentro")
	await _until(func() -> bool: return desk.step == StationDesk.Step.BACK, 8.0)
	await _seconds(1.0)
	await _shot("balcao_7_volta")
	session.camera_rig.release_shot()


## No Porto Novo: Rute na porta da emergência, com alguém que se machucou na viatura; e a entrega a Prates, na base.
func _porto() -> void:
	var place: Dictionary = session.care.places.filter(func(p: Dictionary) -> bool: return p.id == "hospital_porto")[0]
	var rute := WorldRegistry.get_entity(place.npc) as NPC
	player.teleport(place.at + Vector3(-2.4, 0.05, -1.6), PI)
	await _cuffed(place.at + Vector3(-1.0, 0, -1.8))
	police.custody.hurt = true
	await _seconds(0.8)
	session.camera_rig.set_shot(place.at + Vector3(-7.4, 1.8, -2.6), place.at + Vector3(-1.4, 1.25, 1.6), 0.0, true, 50.0)
	await _seconds(0.4)
	await _shot("porto_1_emergencia")
	session.camera_rig.release_shot()
	player.interactor.refresh()
	rute.interactable.interact(player)
	await _seconds(1.6)
	await _shot("porto_2_pergunta")
	police.reset()
	await _seconds(0.5)
	var post := police.desks[1] as HandoverPost
	player.teleport(post.counter() + Vector3(1.2, 0.05, -1.9), PI)
	await _cuffed(post.counter() + Vector3(2.2, 0, -1.2))
	await _seconds(0.8)
	session.camera_rig.set_shot(post.counter() + Vector3(4.6, 1.8, -4.4), post.counter() + Vector3(-0.6, 1.25, 0.6), 0.0, true, 50.0)
	await _seconds(0.4)
	await _shot("porto_3_base")
	session.camera_rig.release_shot()
	post.officer().interactable.interact(player)
	await _seconds(1.6)
	await _shot("porto_4_entrega")
	while DialogueManager.is_active():
		DialogueManager.advance()
		await _seconds(0.3)
	session.camera_rig.set_shot(post.counter() + Vector3(2.6, 1.8, -5.2), post.entrance() + Vector3(0, 1.2, 0), 0.0, true, 50.0)
	await _seconds(1.5)
	await _shot("porto_5_entra")
	session.camera_rig.release_shot()
