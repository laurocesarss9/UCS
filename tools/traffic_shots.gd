extends "res://tools/shot_stage.gd"
## Fotos do trânsito (validação visual): avenidas e ruas com carros, semáforos, gente atravessando, sirene e
## batida.
##   xvfb-run godot --fixed-fps 20 --path . res://tools/traffic_shots.tscn -- <pasta> ruas sinal travessia ponto batida apoio parada parada_moto fuga
##   furtado queda_moto batida_moto corredor suborno ...
## HORA e CLIMA (variáveis de ambiente) mudam a cena.

var traffic: Traffic
var bot: DriveBot                      # ao volante da viatura, em parada e fuga


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_open_dir(args)
	await _start_shift(float(OS.get_environment("HORA")) if OS.has_environment("HORA") else 17.0)
	if OS.has_environment("CLIMA"):
		world.weather.set_weather(OS.get_environment("CLIMA"), 0.0)
	traffic = session.traffic
	for a in args.slice(1):
		await call("_" + a)
	get_tree().quit(0)


## Leva o jogador e a câmera a um lugar e deixa o trânsito rodar `warm` segundos.
func _place(at: Vector3, from: Vector3, to: Vector3, fov: float = 55.0, warm: float = 8.0) -> void:
	world.streamer.ensure_loaded(at)
	player.teleport(at, CityLayout.yaw_from_dir(to - at))
	session.camera_rig.set_shot(from, to, 0.0, true, fov)
	await _seconds(0.3)
	_run(warm)
	await _seconds(0.6)


## Adianta o trânsito sem desenhar.
func _run(seconds: float) -> void:
	for i in int(seconds * 60.0):
		traffic.advance(1.0 / 60.0, world.time_of_day.hour)


func _ruas() -> void:
	var i := 0
	for v: Array in [
		[Vector3(-250, 0.2, -139.5), Vector3(-262, 4.6, -146), Vector3(-215, 0.6, -152), 58.0],
		[Vector3(-178, 0.2, 20.2), Vector3(-196, 3.6, 25.0), Vector3(-150, 0.8, 26.5), 60.0],
		[Vector3(-330, 0.2, -384), Vector3(-344, 4.8, -393), Vector3(-300, 0.6, -403), 60.0],
		[Vector3(-160, 0.2, 226), Vector3(-176, 4.5, 216), Vector3(-130, 0.6, 207), 60.0],
	]:
		i += 1
		await _place(v[0], v[1], v[2], v[3])
		await _shot("rua_%d" % i)


## O semáforo de perto, nas três fases, e o cruzamento visto por quem dirige.
func _sinal() -> void:
	var j: RoadNetwork.Junction = traffic.net.junctions.filter(func(x: RoadNetwork.Junction) -> bool: return x.lights)[0]
	for x: RoadNetwork.Junction in traffic.net.junctions:
		if x.lights and x.center.distance_to(Vector3(-245, 0, -150)) < j.center.distance_to(Vector3(-245, 0, -150)):
			j = x
	var c := j.center
	var into: RoadNetwork.Lane = j.into.filter(func(l: RoadNetwork.Lane) -> bool: return l.group == 0)[0]
	var d: Vector3 = into.dir
	var right := Vector3(-d.z, 0, d.x)
	await _place(c - d * 24.0 + right * 9.0 + Vector3(0, 0.2, 0), into.at(into.length) - d * 13.0 + Vector3(0, 1.5, 0), c + d * 14.0 + Vector3(0, 2.2, 0), 58.0, 4.0)
	for k: Array in [["vermelho", SignalPlan.Aspect.RED], ["amarelo", SignalPlan.Aspect.YELLOW], ["verde", SignalPlan.Aspect.GREEN]]:
		var guard := 0
		while traffic.plan.aspect(j, 0) != k[1] and guard < 4000:
			_run(1.0 / 60.0)
			guard += 1
		_run(1.2 if k[1] != SignalPlan.Aspect.RED else 9.0)
		await _seconds(0.3)
		await _shot("sinal_" + String(k[0]))


## Gente na faixa e carros parados esperando.
func _travessia() -> void:
	var best: Crosswalks.Walk = null
	for w in traffic.crosswalks.walks:
		if traffic.obeys_signal(w) and w.length > 12.0 and (best == null or Vector3(w.rect.get_center().x, 0, w.rect.get_center().y).distance_to(Vector3(-245, 0, -150)) \
				< Vector3(best.rect.get_center().x, 0, best.rect.get_center().y).distance_to(Vector3(-245, 0, -150))):
			best = w
	var c := Vector3(best.rect.get_center().x, 0.0, best.rect.get_center().y)
	var out := (Vector3(0, 0, 1) if best.along_z else Vector3(1, 0, 0)) * (best.length * 0.5 + 1.4)
	var side := (Vector3(1, 0, 0) if best.along_z else Vector3(0, 0, 1))
	await _place(c - out * 1.4 + side * 6.0 + Vector3(0, 0.2, 0), c - out * 0.72 + side * 8.0 + Vector3(0, 2.6, 0), c + out * 0.1 + Vector3(0, 0.8, 0), 66.0, 2.0)
	var people: Array[NPC] = []
	for i in 6:
		var n := session.crowd.borrow(session.crowd.appearance_of_row(i * 7), "centro")
		var s := -1.0 if i % 2 == 0 else 1.0
		var off := side * (i - 2.5) * 0.7
		n.place(c + out * s + off + Vector3(0, 0.16, 0), 0.0, false)
		var edge := (best.length * 0.5 + 0.2) / out.length()
		n.walk_path(PackedVector3Array([c + out * s * edge + off, c - out * s * edge + off, c - out * s * 1.4 + off + Vector3(0, 0.16, 0)]), false, 1.3)
		people.append(n)
	await _seconds(1.0)
	await _shot("travessia_1_espera")
	await _until(func() -> bool: return people.all(func(n: NPC) -> bool: return n.is_crossing()), 60.0)
	await _seconds(1.6)
	await _shot("travessia_2_vai")


## Mandar encostar: a mira na HUD, o carro parado, a conversa pela janela (dos dois lados) e na calçada.
## MODELO, PLACA e LADO (passageiro) mudam a cena.
func _parada() -> void:
	var o := await _behind({"kind": OS.get_environment("MODELO") if OS.has_environment("MODELO") else "sedan",
		"plate": int(OS.get_environment("PLACA"))}, Motorist.Habit.DEAD_LAMP)
	await _drive(3.0)
	await _shot("parada_1_mira")
	var stop := police.road.pull_over(o)
	await _drive(1.2)
	await _shot("parada_2_ordem")
	var t := 0.0
	while stop.phase == TrafficStop.Phase.ORDERED and t < 60.0:
		await _drive(0.2)
		t += 0.2
	await _drive(2.5)
	bot.stop()
	await _shot("parada_3_encostou")
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 8.0)
	var other := OS.get_environment("LADO") == "passageiro"
	var beside := Vector3((stop.car.dims.x * 0.5 + 0.6) * (1.0 if other else -1.0), 0.0, 1.6)
	player.global_position = stop.car.to_global(beside) + Vector3(0, 0.05, 0)
	player.velocity = Vector3.ZERO
	player.rotation.y = stop.car.rotation.y
	session.camera_rig.snap_behind(stop.car.rotation.y)
	await _seconds(0.6)
	await _shot("parada_4_chegando")
	stop.npc._on_interacted(player)
	await _until(func() -> bool: return stop.phase == TrafficStop.Phase.TALKING, 5.0)
	await _seconds(1.4)
	await _shot("parada_5_abertura")
	if police.partner.npc != null:
		var side := stop.curb_side()
		session.camera_rig.set_shot(stop.car.to_global(Vector3(side * 4.2, 1.9, 5.6)), stop.car.to_global(Vector3(-side * 0.4, 1.0, -0.4)), 0.0, true, 52.0)
		await _seconds(0.3)
		await _shot("parada_5b_parceiro")
	await _line_by("driver", "parada_6_motorista")
	await _until_choice()
	await _seconds(0.9)
	await _shot("parada_7_escolhas")
	await _pick("documentos")
	await _line_by("ventura", "parada_7b_ventura")
	await _line_by("driver", "parada_8_documentos")
	await _until_choice()
	await _pick("descer")
	await _until(func() -> bool: return not DialogueManager.is_active() or _skip(), 12.0)
	await _until(func() -> bool: return stop.phase == TrafficStop.Phase.ON_FOOT, 20.0)
	await _seconds(0.4)
	await _shot("parada_9_calcada")
	if police.partner.npc != null:
		await _seconds(2.5)
		session.camera_rig.set_shot(stop.npc.global_position + Vector3(3.6, 1.9, 4.4), stop.npc.global_position + Vector3(0.0, 1.1, 0.0), 0.0, true, 52.0)
		await _seconds(0.3)
		await _shot("parada_9b_parceiro")
		session.camera_rig.release_shot()


## Quem oferece dinheiro: a oferta com o valor, as escolhas, o que entra na carteira e, na segunda vez, Pacheco indo embora.
func _suborno() -> void:
	GameState.service_count(InternalAffairs.TIMES)
	var o := await _behind(CarFile.find(["sedan"], func(f: CarFile) -> bool: return f.offers and f.late and f.complaint == "" and not f.slow and f.flight == "",
		"porto", world.layout, 0, "suborno"), Motorist.Habit.DEAD_LAMP)
	await _drive(3.0)
	var stop := police.road.pull_over(o)
	while stop.phase == TrafficStop.Phase.ORDERED:
		await _drive(0.2)
	await _drive(2.5)
	bot.stop()
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 8.0)
	player.global_position = stop.car.to_global(Vector3(-stop.car.dims.x * 0.5 - 0.6, 0.0, 1.6)) + Vector3(0, 0.05, 0)
	player.velocity = Vector3.ZERO
	await _seconds(0.6)
	stop.npc._on_interacted(player)
	await _until(func() -> bool: return stop.phase == TrafficStop.Phase.TALKING, 5.0)
	for act: String in ["documentos", "encerrar", "multar"]:
		await _until_choice()
		await _pick(act)
	await _until(func() -> bool: return String(DialogueManager.current_line.get("id", "")) == "oferta" or _skip(), 12.0)
	await _seconds(0.8)
	await _shot("suborno_1_oferta")
	await _until_choice()
	await _seconds(0.9)
	await _shot("suborno_2_escolhas")
	await _pick("aceitar")
	await _until(func() -> bool: return not DialogueManager.is_active() or _skip(), 12.0)
	await _seconds(1.0)
	await _shot("suborno_3_carteira")
	await _until(func() -> bool: return police.partner.state == Partner.State.HOME, 25.0)
	await _seconds(1.5)
	var n := police.partner.npc
	session.camera_rig.set_shot(n.global_position + Vector3(3.2, 1.9, 4.6), n.global_position + Vector3(0.0, 1.0, 0.0), 0.0, true, 52.0)
	await _seconds(0.3)
	await _shot("suborno_4_pacheco")
	session.camera_rig.release_shot()


## A mesma parada com uma moto: a pessoa desce para a calçada, deixa o capacete no banco, conversa de pé e monta de
## novo. PLACA escolhe quem é.
func _parada_moto() -> void:
	var o := await _behind({"kind": "moto", "plate": int(OS.get_environment("PLACA"))}, Motorist.Habit.NO_LIGHTS)
	await _drive(3.0)
	await _shot("moto_1_mira")
	var stop := police.road.pull_over(o)
	while stop.phase == TrafficStop.Phase.ORDERED:
		await _drive(0.1)
	await _drive(2.5)
	bot.stop()
	await _shot("moto_2_encostou")
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 8.0)
	_move_to(stop.car.to_global(Vector3(-0.5, 0.05, 4.4)), stop.car.rotation.y)
	session.camera_rig.set_shot(stop.car.to_global(Vector3(-2.9, 1.5, -2.6)), stop.car.to_global(Vector3(0.5, 0.85, 0.2)), 0.0, true, 48.0)
	await _until(func() -> bool: return stop.npc.seating != null and stop.npc.seating.leaving, 4.0)
	for i in 5:
		await _seconds(0.35)
		await _shot("moto_3_desce_%d" % i)
	await _until(stop.rider.is_ready, 9.0)
	session.camera_rig.release_shot()
	var at := stop.npc.global_position
	var from := at + (stop.car.to_global(Vector3(0.6, 0.0, 3.2)) - at).normalized() * 2.5
	_move_to(Vector3(from.x, world.layout.floor_at(from) + 0.05, from.z), CityLayout.yaw_from_dir(at - from))
	session.camera_rig.snap_behind(player.rotation.y)
	await _seconds(0.7)
	await _shot("moto_4_espera")
	stop.npc._on_interacted(player)
	await _until(func() -> bool: return stop.phase == TrafficStop.Phase.TALKING, 8.0)
	await _seconds(1.4)
	await _shot("moto_5_abertura")
	await _line_by("driver", "moto_6_motociclista")
	await _until_choice()
	await _seconds(0.9)
	await _shot("moto_7_escolhas")
	await _pick("documentos")
	await _until(func() -> bool: return String(DialogueManager.current_line.get("stage", "")) == "papeis" or _skip(), 8.0)
	await _seconds(0.8)
	await _shot("moto_8_papeis")
	await _until_choice()
	await _pick("encerrar")
	await _until_choice()
	await _pick("orientar")
	await _until(func() -> bool: return stop.phase == TrafficStop.Phase.BACK or _skip(), 12.0)
	session.camera_rig.set_shot(stop.car.to_global(Vector3(-2.9, 1.5, -2.6)), stop.car.to_global(Vector3(0.5, 0.85, 0.2)), 0.0, true, 48.0)
	for i in 7:
		await _seconds(0.5)
		await _shot("moto_9_monta_%d" % i)


## Muda Ventura de lugar sem encerrar o que está acontecendo (teleport encerraria).
func _move_to(at: Vector3, yaw: float) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.rotation.y = yaw


## Quem não para: a arrancada, a viatura colada nele, um tranco, a busca e o carro escondido. MOTIVO (medo, furto,
## mandado, carteira, propina) escolhe quem foge; MODELO, em que carro.
func _fuga() -> void:
	var why := OS.get_environment("MOTIVO") if OS.has_environment("MOTIVO") else "medo"
	var id := CarFile.find([OS.get_environment("MODELO") if OS.has_environment("MODELO") else "sedan"],
		func(f: CarFile) -> bool: return f.flight == why and f.bails == (why == "furto") and not f.leaves, "princesa", world.layout)
	var o := await _behind(id, Motorist.Habit.NONE)
	var stop := police.road.pull_over(o)
	while stop.phase == TrafficStop.Phase.ORDERED:
		await _drive(0.1)
	var chase := police.road.chase()
	bot.careful = true
	bot.cruise = 27.0
	bot.grip = 6.5
	await _drive(1.0)
	await _shot("fuga_1_arrancou")
	for i in 5:
		await _drive(3.0)
		await _shot("fuga_2_atras_%d" % i)
	if why == "furto":
		chase.pressure = 1.0
		while stop.phase == TrafficStop.Phase.FLEEING:
			await _drive(0.1)
		bot.stop()
		for i in 5:
			await _seconds(0.45)
			await _shot("fuga_3_desce_%d" % i)
		return
	bot.stop()
	var car := player.ride
	await _until(func() -> bool: return not o.loose and o.lane.junction == null and o.v > 7.0, 10.0)
	car.place(o.position() - o.forward() * (o.half.y + car.dims.z * 0.5 + 1.0) + o.forward().cross(Vector3.UP) * 0.5 + Vector3(0, 0.08, 0), CityLayout.yaw_from_dir(o.forward()))
	car.release()
	car.start_moving(o.forward() * (o.v + 7.0))
	await _until(func() -> bool: return chase.hits > 0, 3.0)
	await _seconds(0.15)
	await _shot("fuga_4_tranco")
	await _seconds(0.6)
	await _shot("fuga_5_depois")
	# some de vista, esconde-se, e a viatura chega devagar
	await _until(func() -> bool: return not o.loose, 10.0)
	car.set_siren_mode(Vehicle.Siren.OFF)
	var at := traffic.net.nearest(Vector3(200.0, 0.0, -100.0))
	car.place(at.lane.at(at.s) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(at.lane.dir))
	car.set_siren_mode(Vehicle.Siren.SOUND)
	await _until(func() -> bool: return chase.phase == CarChase.Phase.SEARCH, 15.0)
	car.set_siren_mode(Vehicle.Siren.OFF)
	await _until(func() -> bool: return chase.is_parked(), 60.0)
	await _until(func() -> bool: return chase._tipped, 20.0)
	car.place(o.position() - o.forward() * 30.0 + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(o.forward()))
	session.camera_rig.snap_behind(CityLayout.yaw_from_dir(o.forward()))
	await _seconds(0.5)
	await _shot("fuga_6_busca")
	car.place(o.position() - o.forward() * 12.0 + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(o.forward()))
	session.camera_rig.snap_behind(CityLayout.yaw_from_dir(o.forward()))
	await _until(func() -> bool: return stop.phase == TrafficStop.Phase.WAITING, 4.0)
	await _seconds(0.8)
	await _shot("fuga_7_achado")



## O chamado do carro com queixa de furto: a área no mapa, um igual com outra placa, o carro achado, a ordem e a
## conversa. CASO (furto, comprou, parente, engano) escolhe a história.
func _furtado() -> void:
	await _take_wheel(Vector3(-60, 0, -141))
	var calls := police.calls
	CallBook.forced = {"casos": OS.get_environment("CASO") if OS.has_environment("CASO") else "parente"}
	for i in 20:
		if calls.offer("carro_furtado") and (calls.scene as CallStolenCar).file.flight == "":
			break
		calls.cancel()
		await _seconds(0.3)
	CallBook.forced = {}
	var s := calls.scene as CallStolenCar
	if s == null:
		print("[fotos] o chamado do carro não foi oferecido")
		return
	await _seconds(1.0)
	await _shot("furtado_1_oferta")
	calls.accept()
	await _until(func() -> bool: return s.car != null, 10.0)
	await _seconds(2.0)
	await _shot("furtado_2_procura")
	ui.push(ui.map_screen)
	await _seconds(0.8)
	await _shot("furtado_3_mapa")
	ui.pop()
	var c := s.car
	await _until(func() -> bool: return c.lane.junction == null and c.lane.length > 50.0 and c.s > 26.0 and c.s < c.lane.length - 16.0, 90.0)
	var car := session.entities.vehicle(GameSession.SHIFT_CAR)
	world.streamer.ensure_loaded(c.position())
	_clear_street(c.position(), c)
	car.place(c.lane.at(c.s - 19.0) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(c.lane.dir))
	car.release()
	car.start_moving(c.lane.dir * maxf(c.v, 3.0))
	session.camera_rig.snap_behind(CityLayout.yaw_from_dir(c.lane.dir))
	bot = DriveBot.new(session.driving)
	bot.tail(c, 7.0)
	var t := 0.0
	while t < 6.0 and not s.found:
		await _drive(0.1)
		t += 0.1
	await _drive(0.8)
	await _shot("furtado_4_achou")
	var stop := police.road.pull_over(c)
	if stop == null:
		print("[fotos] a ordem não foi dada")
		return
	await _drive(1.0)
	await _shot("furtado_5_ordem")
	t = 0.0
	while stop.phase == TrafficStop.Phase.ORDERED and t < 60.0:
		await _drive(0.2)
		t += 0.2
	await _drive(2.5)
	bot.stop()
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 8.0)
	player.global_position = stop.car.to_global(Vector3(-stop.car.dims.x * 0.5 - 0.6, 0.05, 1.6))
	player.velocity = Vector3.ZERO
	player.rotation.y = stop.car.rotation.y
	session.camera_rig.snap_behind(stop.car.rotation.y)
	await _seconds(0.6)
	stop.npc._on_interacted(player)
	await _until(func() -> bool: return stop.phase == TrafficStop.Phase.TALKING, 5.0)
	await _until_choice()
	await _seconds(0.8)
	await _shot("furtado_6_escolhas")
	await _pick("queixa")
	await _line_by("driver", "furtado_7_responde")
	await _until_choice()
	await _seconds(0.8)
	await _shot("furtado_8_depois")


## Abre espaço na rua para a viatura surgir: tira os carros em volta de `at`, menos `keep`.
func _clear_street(at: Vector3, keep: TrafficCar = null) -> void:
	for o: TrafficCar in traffic.cars.duplicate():
		if o != keep and o.position().distance_to(at) < 34.0:
			traffic.drop(o)


## Ventura ao volante da viatura, na rua mais perto de `at`, com o trânsito correndo.
func _take_wheel(at: Vector3) -> void:
	var car := session.entities.vehicle(GameSession.SHIFT_CAR)
	car.set_present(true)
	player.teleport(car.door_point(0) + Vector3(0, 0.05, -0.6), PI)
	await _seconds(0.4)
	session.driving.enter(car)
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 6.0)
	var l: RoadNetwork.Lane = LanePath.curbside(traffic.net.nearest(at).lane)
	_clear_street(l.at(l.length * 0.4))
	car.place(l.at(l.length * 0.4) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.dir))
	car.release()
	world.streamer.ensure_loaded(car.global_position)
	session.camera_rig.snap_behind(CityLayout.yaw_from_dir(l.dir))
	await _seconds(0.5)


## Ventura na viatura, com o carro `id` (kind, paint, plate) à frente.
func _behind(id: Dictionary, habit: Motorist.Habit) -> TrafficCar:
	traffic.enabled = false
	traffic.restart()
	var car := session.entities.vehicle(GameSession.SHIFT_CAR)
	car.set_present(true)
	player.teleport(car.door_point(0) + Vector3(0, 0.05, -0.6), PI)
	await _seconds(0.4)
	session.driving.enter(car)
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 6.0)
	if police.partner.npc != null:
		await _until(police.partner.is_riding, 8.0)       # senão a viatura muda de lugar sem ele
	var l: RoadNetwork.Lane = traffic.net.nearest(Vector3(-160, 0, 207)).lane
	car.place(l.at(6.0) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.dir))
	car.release()
	car.start_moving(l.dir * 6.0)
	var o := traffic.spawn(id.kind, l, 32.0)
	o.body.paint = id.get("paint", o.body.paint)
	o.body.plate = id.plate
	o.habit = Motorist.Habit.NONE
	o.take_habit(habit)
	o.v = 7.0
	traffic.enabled = true
	bot = DriveBot.new(session.driving)
	bot.tail(o, 7.0)
	return o


func _drive(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		bot.tick(1.0 / 60.0)


func _skip() -> bool:
	DialogueManager.advance()
	return false


## Passa as falas até a primeira de Ventura (ou de quem dirige), espera a boca abrir e fotografa.
func _line_by(who: String, file: String) -> void:
	for i in 40:
		if (String(DialogueManager.current_line.get("speaker", "ventura")) == "ventura") == (who == "ventura"):
			break
		DialogueManager.advance()
		await get_tree().create_timer(0.1).timeout
	await _seconds(0.8)
	await _shot(file)


func _until_choice() -> void:
	await _until(func() -> bool: return DialogueManager.is_awaiting_choice() or _skip(), 15.0)


func _pick(act: String) -> void:
	var list: Array = DialogueManager.current_line.get("choices", [])
	for i in list.size():
		if String((list[i] as Dictionary).get("act", "")) == act:
			DialogueManager.choose(i)
			break
	await get_tree().physics_frame


## Batida da viatura num carro do trânsito: o motorista desce, olha o estrago e espera Ventura.
func _batida() -> void:
	traffic.enabled = false
	traffic.restart()
	var car := session.entities.vehicle(GameSession.SHIFT_CAR)
	car.set_present(true)
	player.teleport(car.door_point(0) + Vector3(0, 0.05, -0.6), PI)
	await _seconds(0.4)
	session.driving.enter(car)
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 6.0)
	var l: RoadNetwork.Lane = traffic.net.nearest(Vector3(-60, 0, -152)).lane
	car.place(l.at(4.0) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.dir))
	car.release()
	car.start_moving(l.dir * 12.0)
	var o := traffic.spawn("sedan", l, 28.0)
	o.v = 0.0
	o.alarm = 60.0
	o.alarm_at = o.position() + o.forward() * 5.0
	session.driving.autopilot = {"accel": 0.6, "steer": 0.0, "handbrake": false}
	await _until(func() -> bool: return o.hit > 0.0, 6.0)
	session.driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": true}
	await _seconds(0.5)
	await _shot("batida_1_volante")
	await _until(func() -> bool: return police.road.crash != null and police.road.crash.phase == CarCrash.Phase.WAITING, 15.0)
	if police.road.crash == null:
		push_error("fotos] sem batida")
		return
	session.driving.autopilot = {}
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 8.0)
	var n := police.road.crash.npc
	var right := Vector3(-l.dir.z, 0, l.dir.x)
	session.camera_rig.set_shot(n.global_position + right * 5.0 - l.dir * 5.5 + Vector3(0, 1.9, 0), o.position() + Vector3(0, 0.6, 0), 0.0, true, 56.0)
	await _seconds(0.5)
	await _shot("batida_2_motorista")
	session.camera_rig.release_shot()
	player.global_position = n.global_position - l.dir * 1.7 + Vector3(0, 0.05, 0)
	player.velocity = Vector3.ZERO
	await _seconds(0.4)
	n._on_interacted(player)
	await _seconds(1.6)
	await _shot("batida_3_conversa")
	await _to_choice()
	await _shot("batida_4_escolha")


## Quem cai de uma moto: o tombo, a pessoa no chão, de capacete, Ventura com ela e o socorro. PLACA escolhe quem é.
func _queda_moto() -> void:
	var o := await _ram(8.0, "queda_1_tombo")
	var a := police.road.accident
	if a == null:
		push_error("fotos] sem queda")
		return
	await _seconds(2.2)
	var n: NPC = a.victims[0].npc
	session.driving.autopilot = {}
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 8.0)
	var to := (player.global_position - n.global_position).normalized()
	_move_to(n.global_position + to * 2.6 + Vector3(0, 0.05, 0), CityLayout.yaw_from_dir(-to))
	session.camera_rig.snap_behind(player.rotation.y)
	await _seconds(0.6)
	await _shot("queda_2_no_chao")
	a.npc_interacted(n, player)
	await _seconds(2.9)
	var side := Vector3(-to.z, 0, to.x)
	if not world.fleet.near(n.global_position + side * 2.3, 2.6).is_empty():
		side = -side                       # do outro lado, sem carro na frente da câmera
	session.camera_rig.set_shot(n.global_position + side * 2.3 + to * 0.6 + Vector3(0, 1.1, 0), n.global_position + to * 0.3 + Vector3(0, 0.55, 0), 0.0, true, 50.0)
	await _seconds(0.3)
	await _shot("queda_3_socorro")
	await _until(func() -> bool: return police.road.accident == null, 8.0)
	_move_to(n.global_position + to * 3.4 + side * 1.2 + Vector3(0, 0.05, 0), CityLayout.yaw_from_dir(-to))
	session.camera_rig.set_shot(n.global_position - side * 3.4 + to * 1.6 + Vector3(0, 1.7, 0), n.global_position + Vector3(0, 0.8, 0), 0.0, true, 54.0)
	await _until(func() -> bool: return not n.rig.has_helmet(), 90.0)
	await _seconds(0.9)
	await _shot("queda_4_socorrista")
	session.camera_rig.set_shot(o.position() + side * 3.4 + to * 2.0 + Vector3(0, 1.4, 0), o.position() + Vector3(0, 0.3, 0), 0.0, true, 50.0)
	await _seconds(0.3)
	await _shot("queda_5_moto")


## Um tranco que não derruba: a pessoa desce, deixa o capacete no banco e conversa.
func _batida_moto() -> void:
	await _ram(3.2, "")
	var crash := police.road.crash
	if crash == null:
		push_error("fotos] sem batida")
		return
	await _until(func() -> bool: return crash.phase == CarCrash.Phase.WAITING, 15.0)
	session.driving.autopilot = {}
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 8.0)
	var n := crash.npc
	var to := (player.global_position - n.global_position).normalized()
	_move_to(n.global_position + to * 2.2 + Vector3(0, 0.05, 0), CityLayout.yaw_from_dir(-to))
	session.camera_rig.snap_behind(player.rotation.y)
	await _seconds(0.6)
	await _shot("batida_moto_1_desceu")
	n._on_interacted(player)
	await _seconds(1.6)
	await _shot("batida_moto_2_conversa")
	await _until_choice()
	await _seconds(0.8)
	await _shot("batida_moto_3_escolha")


## Pega por trás uma moto que ia na frente, `over` m/s mais depressa que ela, e freia. Com `photos`, o tombo quadro a quadro.
func _ram(over: float, photos: String) -> TrafficCar:
	var o := await _behind({"kind": "moto", "plate": int(OS.get_environment("PLACA"))}, Motorist.Habit.NONE)
	await _drive(1.5)
	bot.stop()
	var car := player.ride
	var d := o.forward()
	var left := Vector3(d.z, 0, -d.x)
	car.place(o.position() - d * (o.half.y + car.dims.z * 0.5 + 1.0) + Vector3(0, 0.08, 0), CityLayout.yaw_from_dir(d))
	car.release()
	car.start_moving(d * (o.v + over))
	if photos != "":
		var at := o.position() + d * 6.0
		session.camera_rig.set_shot(at + left * 6.0 + d * 7.0 + Vector3(0, 1.7, 0), at + d * 1.0 + Vector3(0, 0.5, 0), 0.0, true, 62.0)
	await _until(func() -> bool: return police.road.accident != null or police.road.crash != null, 3.0)
	session.driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": true}
	for i in (8 if photos != "" else 0):
		await _shot("%s_%d" % [photos, i])
		await _seconds(0.15)
	return o


## A viatura de apoio: abrindo caminho na avenida, encostada com o policial na calçada, e indo embora. PEDIDO =
## ambulancia fotografa a ambulância.
func _apoio() -> void:
	var kind := OS.get_environment("PEDIDO") if OS.has_environment("PEDIDO") else "viatura"
	var at := Vector3(-60.0, 0.2, -140.6)
	world.streamer.ensure_loaded(at)
	player.teleport(at, 0.0)
	await _seconds(0.5)
	_run(12.0)
	var u := SupportUnit.new()
	world.entities_root.add_child(u)
	u.set_physics_process(false)
	u.delay = 0.0
	if not u.request(world.layout, session.crowd, at, kind):
		push_error("fotos] sem rua para o apoio")
		return
	for k in 40:
		if u.trip == null:
			u._send()
			_run(0.4)
	var car := u.trip.car
	# sem desenhar, até ela estar no meio dos outros
	var beside := func() -> int: return traffic.cars.filter(func(o: TrafficCar) -> bool: return o != car and o.position().distance_to(car.position() + car.forward() * 7.0) < 13.0).size()
	var guard := 0
	while guard < 60 * 40 and u.trip.phase == ServiceTrip.Phase.GOING and (beside.call() < 2 or car.position().distance_to(at) > 120.0):
		_run(1.0 / 60.0)
		guard += 1
	var d := car.forward()
	var right := Vector3(-d.z, 0, d.x)
	world.streamer.ensure_loaded(car.position())
	session.camera_rig.set_shot(car.position() + d * 17.0 + right * 1.0 + Vector3(0, 3.4, 0), car.position() + d * 1.0 + Vector3(0, 0.6, 0), 0.0, true, 52.0)
	await _seconds(0.25)
	await _shot("apoio_1_caminho")
	guard = 0
	while guard < 60 * 60 and u.trip.phase == ServiceTrip.Phase.GOING:
		_run(1.0 / 60.0)
		guard += 1
	u.set_physics_process(true)
	await _until(func() -> bool: return u._walk_i >= u._officer_path.size() and u.officer != null, 16.0)
	d = u._dir
	right = Vector3(-d.z, 0, d.x)
	session.camera_rig.set_shot(u.meeting_point() + d * 6.6 + right * 1.6 + Vector3(0, 1.75, 0), u.stop_point - d * 0.4 + right * 1.0 + Vector3(0, 0.8, 0), 0.0, true, 56.0)
	await _seconds(0.5)
	await _shot("apoio_2_calcada")
	u.dismiss()
	await _until(func() -> bool: return u.phase == SupportUnit.Phase.LEAVING, 14.0)
	await _until(func() -> bool: return car.position().distance_to(u.stop_point) > 6.0, 12.0)
	session.camera_rig.set_shot(u.stop_point - d * 7.0 - right * 3.0 + Vector3(0, 2.2, 0), car.position() + d * 8.0 + Vector3(0, 0.8, 0), 0.0, true, 56.0)
	await _seconds(0.3)
	await _shot("apoio_3_sai")


## Uma parada de ônibus: chegando, com as portas abertas e gente subindo e descendo, e saindo. PONTO escolhe qual.
func _ponto() -> void:
	var net := world.layout.bus
	var st := net.stops[int(OS.get_environment("PONTO")) if OS.has_environment("PONTO") else 9]
	var d := st.lane.dir
	var out := Vector3(d.z, 0, -d.x)                      # da calçada para a rua
	var at := st.pos - d * 9.0 - out * 0.4
	await _place(at, st.pos + d * 7.0 + out * 1.0 + Vector3(0, 1.75, 0), st.pos - d * 7.0 + out * 2.6 + Vector3(0, 0.9, 0), 62.0, 3.0)
	for c in traffic.cars.duplicate():
		if c.lane == st.lane:
			traffic.drop(c)
	for n in session.crowd.people_near(st.pos, 7.0):
		session.crowd.dismiss(n, false)
	var l := st.lines[0]
	for i: int in [0, 1, 2, 3, 4]:
		var spot: Dictionary = world.layout.ambient_spots[st.first_spot + i]
		var n := session.crowd.borrow(session.crowd.appearance_of_row(20 + i * 11), "centro")
		n.person_seed = st.lines.size() * (100 + i) + (i % st.lines.size() if i > 2 else 0)
		n.place(spot.pos, float(spot.yaw), false)
		n.set_pose(String(spot.pose))
		session.crowd.claim_spot(st.first_spot + i, n)
	await _seconds(0.5)
	await _shot("ponto_1_espera")
	var trip := BusTrip.new(traffic.buses, l, 0, 0.0)
	trip.at = fposmod(float(l.start[st.lane.id]) + st.door - net.front_door - 34.0, l.length)
	traffic.buses.trips.append(trip)
	var car := traffic.spawn(BusNetwork.MODEL, st.lane, st.door - net.front_door - 34.0, trip)
	if car == null:
		push_error("fotos] sem ônibus")
		return
	await _until(func() -> bool: return trip._boarding != null, 5.0)
	trip._boarding._coming = [{"row": 5}, {"row": 30}]
	await _until(func() -> bool: return trip.gap() < 9.0, 20.0)
	await _shot("ponto_2_chega")
	await _until(func() -> bool: return trip.phase == BusTrip.Phase.OPEN, 20.0)
	await _seconds(2.6)
	await _shot("ponto_3_embarque")
	var door := car.transform() * Vector3(net.half.x, 1.1, -net.front_door)
	session.camera_rig.set_shot(door - out * 3.4 + d * 1.5 + Vector3(0, 0.55, 0), door + Vector3(0, -0.05, 0), 0.0, true, 58.0)
	await _seconds(0.4)
	await _shot("ponto_4_porta")
	session.camera_rig.set_shot(st.pos + d * 13.0 + out * 13.0 + Vector3(0, 5.0, 0), st.pos + out * 2.0 + Vector3(0, 0.8, 0), 0.0, true, 52.0)
	await _seconds(0.4)
	await _shot("ponto_5_rua")
	await _until(func() -> bool: return trip.phase == BusTrip.Phase.ROAD, 30.0)
	await _seconds(2.4)
	await _shot("ponto_6_sai")


## O ônibus andando no meio do trânsito, visto da calçada e de quem vem atrás.
func _onibus() -> void:
	var net := world.layout.bus
	var lane: RoadNetwork.Lane = traffic.net.nearest(Vector3(-60, 0, -145), Vector3.RIGHT).lane
	while lane.right != null:
		lane = lane.right
	await _place(Vector3(-75, 0.2, -139.5), Vector3(-52, 1.9, -141.0), Vector3(-72, 1.3, -146.5), 60.0, 5.0)
	for c in traffic.cars.duplicate():
		if c.lane == lane or c.lane == lane.left:
			traffic.drop(c)
	for i in 2:
		var l := net.lines[[0, 0][i]]
		var trip := BusTrip.new(traffic.buses, l, i, fposmod(float(l.start[lane.id]) + 8.0 + i * 26.0, l.length))
		traffic.buses.trips.append(trip)
		var car := traffic.spawn(BusNetwork.MODEL, lane, 8.0 + i * 26.0, trip)
		if car != null:
			trip._asked = true
	await _seconds(1.2)
	await _shot("onibus_1_frente")
	session.camera_rig.set_shot(Vector3(-86, 2.4, -148.6), Vector3(-60, 1.2, -145.4), 0.0, true, 60.0)
	await _seconds(0.8)
	await _shot("onibus_2_atras")


## A moto pelo corredor, entre as filas paradas de uma avenida: passando, na frente à espera do verde e saindo primeiro.
func _corredor() -> void:
	ui.show_hud(false)
	police.partner.leave()
	var l: RoadNetwork.Lane = null
	for x in traffic.net.lanes:
		if x.junction == null and x.count == 2 and x.index == 0 and x.edge == 0 and x.to != null and x.to.lights and x.length > 66.0 \
				and (l == null or x.at(x.length).distance_to(Vector3(-262, 0, -152)) < l.at(l.length).distance_to(Vector3(-262, 0, -152))):
			l = x
	var d := l.heading(l.length)
	var right := Vector3(-d.z, 0, d.x)
	var line := l.at(l.length - 0.5)
	await _place(line - d * 14.0 + right * 9.5 + Vector3(0, 0.3, 0), line + d * 6.0 + Vector3(0, 1.6, 0), line - d * 12.0, 50.0, 1.0)
	traffic.set_physics_process(false)
	traffic.enabled = false
	traffic.restart()
	while traffic.plan.aspect(l.to, l.group) != SignalPlan.Aspect.RED or traffic.plan.red_left(l.to, l.group) > 18.0:
		traffic.plan.time += 0.1
	var ahead: Array = l.next.filter(func(t: RoadNetwork.Lane) -> bool: return t.turn == RoadNetwork.Turn.STRAIGHT)
	for row: Array in [[l, ["taxi", "hatch", "suv", "sedan"]], [l.right, ["sedan", "picape", "hatch", "van"]]]:
		var at: float = l.length - 0.5
		for kind: String in row[1]:
			var o := traffic.spawn(kind, row[0], 6.0)
			o.v = 0.0
			traffic.shift(o, at - o.half.y)
			at -= o.half.y * 2.0 + TrafficCar.GAP
			o.settle()
	var bikes: Array[TrafficCar] = []
	for back: float in [32.0, 40.0]:
		var c := traffic.spawn("moto", l, l.length - back - 22.0)
		if c == null:
			continue
		traffic.shift(c, l.length - back)
		c.threads = true
		c.habit = Motorist.Habit.NONE
		c.v = 7.0
		if not ahead.is_empty():
			c.route.assign([ahead[0], ahead[0].next[0]])
			traffic.extend(c)
		bikes.append(c)
	var bike := bikes[0]
	var guard := 0
	while bike.to_line() > 11.0 and guard < 1200:
		_run(1.0 / 60.0)
		guard += 1
	var p := bike.position()
	session.camera_rig.set_shot(p + d * 5.4 - right * 0.1 + Vector3(0, 1.25, 0), p + Vector3(0, 0.95, 0), 0.0, true, 52.0)
	await _seconds(0.3)
	await _shot("corredor_1")
	session.camera_rig.set_shot(p - d * 9.0 + Vector3(0, 5.2, 0), p + d * 7.0, 0.0, true, 55.0)
	await _seconds(0.3)
	await _shot("corredor_2")
	guard = 0
	while (bike.waiting < 1.0 or bikes[-1].waiting < 0.4) and guard < 900:
		_run(1.0 / 60.0)
		guard += 1
	session.camera_rig.set_shot(line + d * 6.4 - right * 1.5 + Vector3(0, 1.35, 0), line - d * 3.0 + right * 1.9 + Vector3(0, 0.8, 0), 0.0, true, 58.0)
	await _seconds(0.3)
	await _shot("corredor_3")
	guard = 0
	while (bike.lane == l or bike.s < 3.0) and guard < 3000:
		_run(1.0 / 60.0)
		guard += 1
	session.camera_rig.set_shot(line + d * 15.0 - right * 3.4 + Vector3(0, 1.8, 0), line + right * 1.4 + Vector3(0, 0.8, 0), 0.0, true, 52.0)
	await _seconds(0.3)
	await _shot("corredor_4")
	traffic.enabled = true
	traffic.set_physics_process(true)
