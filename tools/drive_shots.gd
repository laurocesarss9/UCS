extends "res://tools/shot_stage.gd"
## Fotos de quem dirige (validação visual): entrar na viatura, as três câmeras, sirene, rota, gente que sai da
## frente, atropelamento e descer.
##   xvfb-run godot --fixed-fps 20 --path . res://tools/drive_shots.tscn -- <pasta> entrar cameras desvio fumaca socorro tunel moto ...
## HORA e CLIMA (variáveis de ambiente) mudam a cena.

const LANE := Vector3(-200.0, 0.0, 26.0)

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


## O parceiro: ao lado de Ventura, embarcando, no banco do carona (olhando a rua, falando e com o rádio) e descendo.
## Na calçada do carona, alguns metros atrás do carro.
func _curb_beside(c: Vehicle) -> Vector3:
	var b := c.global_transform.basis
	var at := c.door_point(1) + b.z * 9.0
	for i in 30:
		if not session.world.layout.is_carriageway(at.x, at.z):
			break
		at += b.x * 0.2
	return at + b.x * 2.0 + Vector3(0, 0.2, 0)


func _parceiro() -> void:
	var partner := police.partner
	player.teleport(_curb_beside(car), car.rotation.y)
	await _seconds(0.6)
	player.use_input_override = true
	player.input_override = Vector2(0, -1)
	player.walking = true
	await _seconds(1.8)
	await _shot("parceiro_1_a_pe")
	player.walking = false
	await _seconds(1.6)
	await _shot("parceiro_1_correndo")
	player.input_override = Vector2.ZERO
	await _seconds(1.6)
	await _shot("parceiro_1_parado")
	player.use_input_override = false
	await _seconds(1.0)
	driving.enter(car)
	await _until(func() -> bool: return partner.is_sitting_down(), 6.0)
	await _seconds(0.12)
	await _shot("parceiro_2_porta")
	await _until(func() -> bool: return partner.is_riding() and driving.is_driving(), 6.0)
	_drive(0.0, 0.0, true)
	await _seconds(1.6)
	var i := 0
	var xf := car.global_transform
	for v: Array in [[Vector3(0.2, 1.7, -4.0), Vector3(0.05, 1.05, 0.0), 30.0], [Vector3(2.6, 1.5, -1.8), Vector3(0.3, 1.1, 0.0), 34.0], [Vector3(-0.05, 1.42, 1.25), Vector3(0.3, 1.1, -0.9), 66.0]]:
		i += 1
		session.camera_rig.set_shot(xf * (v[0] as Vector3), xf * (v[1] as Vector3), 0.0, true, v[2])
		await _seconds(0.25)
		await _shot("parceiro_3_dentro_%d" % i)
	partner.hold_radio(6.0)
	await _seconds(0.8)
	await _shot("parceiro_4_radio_1")
	session.camera_rig.set_shot(xf * Vector3(0.2, 1.7, -4.0), xf * Vector3(0.05, 1.05, 0.0), 0.0, true, 30.0)
	await _seconds(0.25)
	await _shot("parceiro_4_radio_2")
	session.camera_rig.release_shot()
	_view(DriveCamera.View.CABIN)
	await _seconds(0.6)
	await _shot("parceiro_5_cabine")
	_view(DriveCamera.View.NEAR)
	driving.autopilot = {}
	driving.leave()
	await _until(func() -> bool: return partner.state == Partner.State.ALIGHT, 5.0)
	await _seconds(0.45)
	await _shot("parceiro_6_descendo")
	await _until(func() -> bool: return partner.state == Partner.State.WALK, 6.0)
	await _seconds(2.2)
	await _shot("parceiro_7_ao_lado")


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


## Pelo Túnel da Pedra até o Porto Novo: a rota na tela na subida, dentro do túnel e na curva do elevado, e o mapa.
## A cidade inteira no mapa, com a rota da Princesa ao hospital do porto, e o Porto Novo de perto.
func _mapa() -> void:
	await _to_the_port()
	ui.push(ui.map_screen)
	for at: Array in [[Vector2(277.0, -85.0), 0.9], [Vector2(700.0, -430.0), 1.6]]:
		ui.map_screen._center = at[0]
		ui.map_screen._set_zoom(at[1])
		await _seconds(0.3)
		await _shot("mapa_%.1f" % at[1])
	ui.pop()
	await _seconds(0.3)


## Na rua que leva ao Túnel da Pedra, com o hospital do porto marcado como destino.
func _to_the_port() -> void:
	ui.show_hud(true)
	await _board()
	var from := world.layout.streets.nearest(Vector3(430, 0, -60))
	world.streamer.ensure_loaded(from.lane.at(from.s))
	car.place(from.lane.at(from.s) + Vector3(0, 0.15, 0), CityLayout.yaw_from_dir(from.lane.dir))
	car.release()
	session.guide.mark(700.0, -352.0)
	await _seconds(0.8)


## Da Princesa ao Porto Novo: a boca do túnel, dentro, a curva, o elevado e a descida.
func _tunel() -> void:
	await _to_the_port()
	var net := world.layout.streets
	var bot := DriveBot.new(driving)
	bot.careful = true
	bot.go(net, Vector3(700.0, 0.0, -360.0))
	var way := world.layout.ways[0]
	var marks := [[12.0, "1_boca"], [130.0, "2_dentro"], [330.0, "3_curva"], [560.0, "4_elevado"]]
	var t := 0.0
	while t < 170.0 and not bot.done:
		bot.tick(get_physics_process_delta_time())
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if not marks.is_empty() and way.holds(car.global_position) and way.locate(car.global_position.x, car.global_position.z).x > marks[0][0]:
			await _shot("tunel_" + str(marks.pop_front()[1]))
	await _shot("tunel_5_chegada")
	bot.stop()


## A moto da polícia: Ventura põe o capacete, a avenida com movimento, a vista de quem pilota, a moto deitada na curva, e
## ela sendo erguida do chão.
func _moto() -> void:
	ui.show_hud(false)
	police.partner.leave()
	var m := session.entities.vehicle("moto_base_1") as Motorcycle
	m.place(Vector3(-200, 0.05, -144.5), -PI * 0.5)
	player.teleport(m.global_position + Vector3(-0.3, 0.1, -1.3), PI)
	await _seconds(0.5)
	driving.enter(m)
	await _until(player.rig.has_helmet, 6.0)
	session.camera_rig.set_shot(m.global_position + Vector3(3.1, 1.5, -2.3), m.global_position + Vector3(0, 1.05, -0.3), 0.0, true, 42.0)
	await _seconds(0.15)
	await _shot("moto_1_capacete")
	session.camera_rig.release_shot()
	ui.show_hud(true)
	await _until(func() -> bool: return driving.phase == Driving.Phase.DRIVING, 6.0)
	var bot := DriveBot.new(driving)
	bot.careful = true
	bot.go(world.layout.streets, Vector3(-60, 0, 26))
	await _ride(bot, 6.0)
	await _shot("moto_2_rua")
	_view(DriveCamera.View.CABIN)
	await _ride(bot, 1.5)
	await _shot("moto_3_olhos")
	_view(DriveCamera.View.NEAR)
	await _ride(bot, 25.0, func() -> bool: return absf(m.bank) > 0.3)
	await _shot("moto_4_curva")
	await _ride(bot, 3.0)
	bot.stop()
	m.fall(1.0)
	await _until(func() -> bool: return driving.phase == Driving.Phase.ON_FOOT and m.is_parked(), 12.0)
	await _seconds(0.6)
	await _shot("moto_5_caida")
	driving.enter(m)
	await _until(m.is_lifting, 6.0)
	await _seconds(0.7)
	await _shot("moto_6_ergue")


## O robô leva o veículo por `seconds`, ou até `enough`.
func _ride(bot: DriveBot, seconds: float, enough := Callable()) -> void:
	var t := 0.0
	while t < seconds and not (enough.is_valid() and enough.call()):
		bot.tick(get_physics_process_delta_time())
		await get_tree().physics_frame
		t += get_physics_process_delta_time()


func _on_the_road(v: float) -> void:
	session.crowd.enabled = false
	session.crowd.clear()
	session.traffic.enabled = false
	session.traffic.restart()
	await _board()
	car.place(LANE + Vector3(0, 0.1, 0), -PI * 0.5)
	car.release()
	await _seconds(0.4)
	car.start_moving(Vector3(v, 0, 0))


func _someone(row: int, at: Vector3) -> NPC:
	var n := session.crowd.borrow(session.crowd.appearance_of_row(row), "princesa")
	n.place(at, PI * 0.5)
	n.set_pose("idle")
	return n


## A pé no meio da rua quando vem um carro: cada um sai para o lado que der.
func _desvio() -> void:
	await _on_the_road(9.0)
	for k in 5:
		_someone(3 + k * 13, LANE + Vector3(26.0 + k * 3.2, 0, [-0.6, 0.1, 0.5, -0.9, 0.9][k]))
	session.camera_rig.set_shot(LANE + Vector3(39, 1.9, 3.4), LANE + Vector3(24, 0.7, -0.4), 0.0, true, 60.0)
	_drive(0.25, 0.0)
	await _until(func() -> bool: return car.global_position.x > LANE.x + 16.0, 6.0)
	await _shot("desvio_1")
	await _until(func() -> bool: return car.global_position.x > LANE.x + 23.0, 6.0)
	await _shot("desvio_2")
	_drive(0.0, 0.0, true)
	await _seconds(2.0)


## Fumaça de pneu numa freada de mão, e o motor fervendo depois de muita batida.
func _fumaca() -> void:
	await _on_the_road(15.0)
	_drive(0.0, 0.7, true)
	await _seconds(0.45)
	await _shot("fumaca_1_atras")
	session.camera_rig.set_shot(car.global_position + Vector3(3.5, 1.3, 5.0), car.global_position + Vector3(1.0, 0.5, 0), 0.0, true, 60.0)
	await _seconds(0.25)
	await _shot("fumaca_2_lado")
	await _seconds(1.2)
	car.place(LANE + Vector3(0, 0.1, 0), -PI * 0.5)
	car.release()
	car.visual.set_condition(0.2)
	_drive(0.0, 0.0, true)
	session.camera_rig.set_shot(car.global_position + Vector3(6.5, 1.6, 2.6), car.global_position + Vector3(0, 0.8, 0), 0.0, true, 50.0)
	await _seconds(2.4)
	await _shot("fumaca_3_motor")
	car.visual.set_condition(0.03)
	await _seconds(2.4)
	await _shot("fumaca_4_motor_no_fim")


## Atropelamento: a pessoa no chão, consciente, Ventura ao lado dela, e a ambulância que chega.
func _socorro() -> void:
	await _on_the_road(8.0)
	var n := _someone(16, LANE + Vector3(3.9, 0, 0))
	_drive(1.0, 0.0)
	await _until(func() -> bool: return police.road.accident != null, 2.0)
	_drive(0.0, 0.0, true)
	await _seconds(2.0)
	await _shot("socorro_1_volante")
	driving.autopilot = {}
	driving.leave()
	await _until(func() -> bool: return driving.phase == Driving.Phase.ON_FOOT, 9.0)
	player.global_position = n.global_position + Vector3(-0.9, 0.05, 1.3)
	player.reset_physics_interpolation()
	session.camera_rig.snap_behind(CityLayout.yaw_from_dir(n.global_position - player.global_position))
	await _seconds(0.6)
	await _shot("socorro_2_convite")
	police.road.accident.npc_interacted(n, player)
	await _seconds(2.5)
	await _shot("socorro_3_ajuda")
	await _until(func() -> bool: return police.road.accident == null, 12.0)
	var van := func() -> bool: return get_tree().get_nodes_in_group("apoio").any(func(u: SupportUnit) -> bool: return u.officer != null and u.officer.global_position.distance_to(n.global_position) < 6.0)
	await _until(van, 60.0)
	await _shot("socorro_4_ambulancia")


## A rua com os carros parados, de perto e de longe.
func _rua() -> void:
	var i := 0
	for v: Array in [[Vector3(-150, 0, 26), Vector3(-1, 0, 0)], [Vector3(-345, 0, 60), Vector3(0, 0, 1)], [Vector3(-420, 0, -400), Vector3(1, 0, 0)], [Vector3(-345, 0, 186), Vector3(0, 0, 1)], [Vector3(505, 0, 213), Vector3(1, 0, 0)]]:
		i += 1
		_stand(v[0], (v[0] as Vector3) + (v[1] as Vector3) * 10.0)
		await _seconds(0.8)
		await _shot("rua_%d" % i)
