extends "res://tools/shot_stage.gd"
## Fotos de quem dirige (validação visual): entrar na viatura, as três câmeras, sirene, batida e descer.
##   xvfb-run godot --fixed-fps 20 --path . res://tools/drive_shots.tscn -- <pasta> entrar cameras batida ...
## HORA e CLIMA (variáveis de ambiente) mudam a cena.

var driving: Driving
var car: Vehicle


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_open_dir(args)
	await _start_shift(float(OS.get_environment("HORA")) if OS.has_environment("HORA") else 16.2)
	if OS.has_environment("CLIMA"):
		world.weather.set_weather(OS.get_environment("CLIMA"), 0.0)
	driving = session.driving
	car = session.entities.vehicle(GameSession.SHIFT_CAR)
	for a in args.slice(1):
		await call("_" + a)
	get_tree().quit(0)


func _board() -> void:
	if driving.is_driving():
		return
	player.teleport(car.door_point(0) + Vector3(0, 0.05, -0.6), PI)
	await _seconds(0.4)
	driving.enter(car)
	await _until(func() -> bool: return driving.phase == Driving.Phase.DRIVING, 6.0)


func _drive(accel: float, steer: float, brake: bool = false) -> void:
	driving.autopilot = {"accel": accel, "steer": steer, "handbrake": brake}


func _view(v: DriveCamera.View) -> void:
	while session.camera_rig.drive.view != v:
		session.camera_rig.drive.next_view()


func _entrar() -> void:
	player.teleport(car.door_point(0) + Vector3(0.4, 0.05, -1.4), PI)
	await _seconds(1.0)
	await _shot("entrar_1_convite")
	driving.enter(car)
	await _until(func() -> bool: return driving.phase == Driving.Phase.BOARDING, 3.0)
	await _seconds(0.35)
	await _shot("entrar_2_porta")
	await _seconds(0.3)
	await _shot("entrar_3_sentando")
	await _until(func() -> bool: return driving.phase == Driving.Phase.DRIVING, 3.0)
	await _seconds(1.0)
	await _shot("entrar_4_volante")


func _cameras() -> void:
	await _board()
	_drive(0.75, 0.0)
	await _seconds(2.6)
	await _shot("camera_1_perto")
	_view(DriveCamera.View.FAR)
	await _seconds(0.7)
	await _shot("camera_2_longe")
	_drive(-0.6, 0.0)
	_view(DriveCamera.View.CABIN)
	await _seconds(0.8)
	await _shot("camera_3_cabine")
	_drive(0.4, 0.9)
	await _seconds(0.5)
	await _shot("camera_4_cabine_curva")
	_view(DriveCamera.View.NEAR)


## Uma volta pela cidade: orla, avenida e centro, com a sirene ligada.
func _passeio() -> void:
	await _board()
	var bot := DriveBot.new(driving)
	var k := 0
	for stop: Array in [[Vector3(-60, 0, 215), Vehicle.Siren.OFF], [Vector3(-245, 0, -152), Vehicle.Siren.LIGHTS], [Vector3(-400, 0, -404), Vehicle.Siren.SOUND]]:
		var net := world.layout.streets
		var spot := net.nearest(stop[0])
		var l: RoadNetwork.Lane = spot.lane
		world.streamer.ensure_loaded(stop[0])
		car.place(l.at(maxf(spot.s - 70.0, 0.0)) + Vector3(0, 0.15, 0), CityLayout.yaw_from_dir(l.dir))
		car.release()
		car.set_siren_mode(stop[1])
		await _seconds(0.4)
		bot.go(net, stop[0])
		var t := 0.0
		while t < 4.5 and not bot.done:
			bot.tick(get_physics_process_delta_time())
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
		k += 1
		await _shot("passeio_%d" % k)
	bot.stop()


## De fora: quem está no carro, visto pela janela e pela frente.
func _dentro() -> void:
	await _board()
	_drive(0.0, 0.35, true)
	await _seconds(0.8)
	var xf := car.global_transform
	var i := 0
	for v: Array in [[Vector3(-2.6, 1.55, -1.6), Vector3(-0.3, 1.1, 0.0), 34.0], [Vector3(-0.5, 1.75, -4.2), Vector3(-0.2, 1.05, 0.0), 26.0], [Vector3(-3.2, 1.6, 0.6), Vector3(0.0, 1.0, 0.0), 40.0]]:
		i += 1
		session.camera_rig.set_shot(xf * (v[0] as Vector3), xf * (v[1] as Vector3), 0.0, true, v[2])
		await _seconds(0.25)
		await _shot("dentro_%d" % i)
	session.camera_rig.release_shot()


func _descer() -> void:
	await _board()
	driving.autopilot = {}
	driving.leave()
	await _until(func() -> bool: return driving.phase == Driving.Phase.LEAVING, 5.0)
	await _seconds(0.5)
	await _shot("descer_1_porta")
	await _until(func() -> bool: return driving.phase == Driving.Phase.ON_FOOT, 5.0)
	await _seconds(0.5)
	await _shot("descer_2_a_pe")


## O guia da rota: a pé, ao volante (seguindo a linha) e no mapa da cidade, de longe e de perto.
func _rota() -> void:
	var guide := session.guide
	ui.show_hud(true)
	guide.mark(-60.0, 212.0)
	await _seconds(0.6)
	await _shot("rota_1_a_pe")
	await _board()
	await _seconds(0.5)
	var bot := DriveBot.new(driving)
	bot.follow(guide.line)
	var t := 0.0
	while t < 40.0 and not bot.done and not (guide.next_turn().get("dist", 0.0) < 35.0 and car.speed > 6.0):
		bot.tick(get_physics_process_delta_time())
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	await _shot("rota_2_volante")
	bot.stop()
	_drive(0.0, 0.0, true)
	ui.push(ui.map_screen)
	ui.map_screen._set_zoom(0.9)
	await _seconds(0.3)
	await _shot("rota_3_mapa")
	ui.map_screen._set_zoom(2.0)
	await _seconds(0.3)
	await _shot("rota_4_mapa_perto")
	ui.pop()


## A rua com os carros parados, de perto e de longe.
func _rua() -> void:
	var i := 0
	for v: Array in [[Vector3(-150, 0, 26), Vector3(-1, 0, 0)], [Vector3(-345, 0, 60), Vector3(0, 0, 1)], [Vector3(-420, 0, -400), Vector3(1, 0, 0)], [Vector3(-345, 0, 186), Vector3(0, 0, 1)], [Vector3(505, 0, 213), Vector3(1, 0, 0)]]:
		i += 1
		_stand(v[0], (v[0] as Vector3) + (v[1] as Vector3) * 10.0)
		await _seconds(0.8)
		await _shot("rua_%d" % i)
