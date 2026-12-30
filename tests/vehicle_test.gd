extends "res://tests/game_test.gd"
## Teste de quem dirige (src/vehicles, src/player/drive_camera.gd, src/world/layout/road_network.gd): a malha das
## ruas, entrar e descer da viatura, as mãos no volante, gente de todo tamanho debaixo do teto de cada modelo, um
## passeio pela cidade com um robô ao volante, batidas, carros estacionados que acordam com o choque, e o salvamento.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/vehicle_test.tscn [-- _malha _passeio ... vezes=N]
## Com `moto`, a viatura é uma das motos da base: vale para o que não depende de portas (_desvio, _contorno, _socorro, _fuga).

const CASES := ["_malha", "_entrar", "_descer", "_tamanhos", "_passeio", "_batida", "_estacionados", "_empurrao", "_interrompido", "_salvar",
	"_desvio", "_contorno", "_socorro", "_fuga", "_assalto", "_rota", "_tunel"]

var driving: Driving
var car: Vehicle


func _ready() -> void:
	tag = "veiculos"
	var only: Array = []
	var times := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("vezes="):
			times = a.trim_prefix("vezes=").to_int()
		elif a.begins_with("_"):
			only.append(a)
	if not await _start_shift(15.0):
		return
	driving = session.driving
	car = session.entities.vehicle("moto_base_1" if "moto" in OS.get_cmdline_user_args() else GameSession.SHIFT_CAR)
	session.traffic.enabled = false            # o trânsito tem teste próprio (traffic_test); aqui a rua é só da viatura
	session.traffic.restart()
	for k in times:
		for test: String in CASES:
			if not only.is_empty() and not only.has(test):
				continue
			var t0 := Time.get_ticks_msec()
			var f0 := Engine.get_physics_frames()
			await call(test)
			await _clean()
			print("· %s: %.1f s (%.0f s de jogo)" % [test, (Time.get_ticks_msec() - t0) / 1000.0, (Engine.get_physics_frames() - f0) / 60.0])
	_finish()


## Tudo de volta: a pé, viatura no meio-fio.
func _clean() -> void:
	driving.autopilot = {}
	police.reset()
	session.crowd.enabled = true
	driving.abandon()
	car.reset()
	car.set_present(true)
	world.fleet.reset()
	player.teleport(GameSession.SHIFT_START, PI)
	player.revive()
	await _seconds(0.6)


## Da pessoa mais baixa à mais alta, com qualquer cabelo ou de boné, em qualquer banco: a cabeça fica debaixo do forro,
## e quem dirige enxerga por cima da porta.
func _tamanhos() -> void:
	for id: String in ["hatch", "sedan", "taxi", "suv", "picape", "viatura", "van", "ambulancia", "descaracterizada", "picape_policia"]:
		var v := Vehicle.new()
		v.setup({"id": "tamanhos_" + id, "kind": id, "pos": Vector3.ZERO})
		world.add_child(v)
		v.global_position = player.global_position + Vector3(0, 40.0, 0)
		v.freeze = true
		var sat: Array[Dictionary] = []
		for i: int in ([0, 1, Vehicle.REAR_RIGHT, Vehicle.REAR_LEFT] if v.has_rear() else [0, 1]):
			for size: float in [0.9, 1.0, 1.06]:
				for look: Array in [["curly", []], ["bun", []], ["short", ["cap"]]]:
					var body := Node3D.new()
					world.add_child(body)
					var rig := HumanoidRig.new()
					body.add_child(rig)
					var a := Appearance.from_dict({"height": size, "hair": look[0], "extras": look[1]})
					rig.setup(a)
					var seating := Seating.new(v, i, body, true)
					seating.pose = "ride_cuffed" if i >= Vehicle.REAR_RIGHT else ""
					sat.append({"seating": seating, "body": body, "rig": rig, "what": "%s, banco %d, %.2f, %s %s" % [id, i, size, look[0], look[1]]})
		for k in 45:
			for s in sat:
				(s.seating as Seating).step(s.body, s.rig, 1.0 / 60.0)
			await get_tree().process_frame
		for s in sat:
			var gap := _under_roof(s.rig, v)
			_check(gap > 0.015, "%s: a cabeça fica a %.1f cm do teto" % [s.what, gap * 100.0])
			var eyes := (v.global_transform.affine_inverse() * (s.rig as HumanoidRig).head_position()).y
			_check(eyes > v.visual.sill_of(CarShell.Part.DOOR_FL).y + 0.12, "%s: os olhos ficam abaixo da janela" % s.what)
			(s.body as Node3D).queue_free()
		v.queue_free()
		await get_tree().physics_frame


## Menor folga entre os pontos da cabeça e a chapa do teto (m; negativo: passou do teto).
func _under_roof(rig: HumanoidRig, v: Vehicle) -> float:
	var rest := rig.skeleton.get_bone_global_rest(HumanoidMesh.HEAD)
	var into := v.global_transform.affine_inverse() * rig.skeleton.global_transform * rig.skeleton.get_bone_global_pose(HumanoidMesh.HEAD) * rest.affine_inverse()
	var least := INF
	for s in rig.mesh_instance.mesh.get_surface_count():
		for p: Vector3 in rig.mesh_instance.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			if p.y > rest.origin.y + 0.08:
				var q := into * p
				least = minf(least, VehicleCatalog.roof_over(v.kind, q.x, q.z) - q.y)
	return least


func _board() -> bool:
	player.teleport(car.door_point(0) + Vector3(0, 0.05, -0.6), PI)
	await _seconds(0.5)
	driving.enter(car)
	await _until(func() -> bool: return driving.phase == Driving.Phase.DRIVING, 5.0)
	return _check(driving.phase == Driving.Phase.DRIVING, "não assumiu o volante (fase %d)" % driving.phase)


# ------------------------------------------------------------------ malha das ruas

func _malha() -> void:
	var net := world.layout.streets
	_check(net.open_length() > 15000.0, "só %.0f m de rua abertos" % net.open_length())
	var closed := 0
	for l in net.lanes:
		if not l.open:
			closed += 1
			continue
		_check(l.junction == null or l.next.size() == 1 and l.prev.size() == 1, "conversão %d mal ligada" % l.id)
		if l.junction == null and l.edge != 1:
			_check(l.next.any(func(o: RoadNetwork.Lane) -> bool: return o.open) or l.right != null and l.right.open or l.left != null and l.left.open,
				"faixa %d (%s) sem saída" % [l.id, l.road.name])
		# o carro inteiro cabe no asfalto, longe dos estacionados
		var s := 0.0
		while s <= l.length:
			var p := l.at(s)
			var side := Vector3.UP.cross(l.heading(s)) * -0.95
			for q: Vector3 in [p, p + side, p - side]:
				if world.layout.bounds.has_point(Vector2(q.x, q.z)):
					_check(world.layout.is_road(q), "faixa %d (%s) sobe na calçada em %s" % [l.id, l.road.get("name", "conversão"), str(q)])
			for c in world.fleet.near(p, 2.6):
				var to := c.at.affine_inverse() * p
				_check(absf(to.x) > c.half.x + 0.9 or absf(to.z) > c.half.z + 0.3, "carro estacionado na faixa %d em %s" % [l.id, str(p)])
			s += 2.0
	_check(closed < 24, "%d faixas fechadas" % closed)
	# ida e volta entre lugares da cidade
	var places := [Vector3(-178, 0, 26), Vector3(100, 0, -40), Vector3(-405, 0, 106), Vector3(-245, 0, -150), Vector3(-516, 0, -480), Vector3(400, 0, 215), Vector3(150, 0, -540)]
	for a: Vector3 in places:
		for b: Vector3 in places:
			if a != b:
				var from := net.nearest(a)
				var to := net.nearest(b)
				_check(not from.is_empty() and not to.is_empty() and not net.route(from.lane, to.lane).is_empty(), "sem caminho de %s a %s" % [str(a), str(b)])
	for j in net.junctions:
		if j.lights:
			_check(j.into.is_empty() or world.layout.props.any(func(p: Dictionary) -> bool: return p.type == "traffic_light" and int(p.junction) == j.id),
				"cruzamento %d sem semáforo" % j.id)


# ------------------------------------------------------------------ entrar e descer

func _entrar() -> void:
	_check(car != null and car.visible and car.is_parked(), "a viatura do plantão não está no meio-fio")
	player.teleport(car.door_point(0) + Vector3(0, 0.05, -0.5), PI)
	await _seconds(0.6)
	_check(player.interactor.current != null and player.interactor.current.get_parent() == car, "sem o convite para dirigir: %s" % str(player.interactor.current))
	player.interactor.try_interact()
	_check(driving.phase == Driving.Phase.WALKING, "não foi até a porta")
	await _until(func() -> bool: return driving.phase == Driving.Phase.DRIVING, 5.0)
	if not _check(driving.phase == Driving.Phase.DRIVING, "não assumiu o volante"):
		return
	_check(player.ride == car and car.driver == player and car.engine_on, "sentado, mas sem o carro")
	await _seconds(0.8)
	# sentado no banco, com as mãos no volante
	_check(player.rig.global_position.distance_to(car.global_transform * car.seat(0)) < 0.1, "fora do banco")
	for steer: float in [0.0, 1.0, -1.0]:
		_drive(0.0, steer, true)
		await _seconds(0.7)
		var sk := player.rig.skeleton
		for hand: String in ["mao_e", "mao_d"]:
			var want: Vector3 = car.global_transform * (car.visual.grips()[hand] as Vector3)
			var got := sk.global_transform * sk.get_bone_global_pose(int(LimbReach.LIMBS[hand][2])).origin
			_check(got.distance_to(want) < 0.03, "%s a %.3f m do volante (giro %.0f)" % [hand, got.distance_to(want), steer])
	_check(not police.can_act() and police.can_talk(), "ao volante: só o rádio")


func _descer() -> void:
	if not await _board():
		return
	_drive(0.8, 0.0)
	await _seconds(2.0)
	_check(car.speed > 6.0, "não andou (%.1f m/s)" % car.speed)
	driving.autopilot = {}
	player.interactor.try_interact()
	_check(driving.phase == Driving.Phase.STOPPING, "não começou a parar")
	await _until(func() -> bool: return driving.phase == Driving.Phase.ON_FOOT, 9.0)
	if not _check(driving.phase == Driving.Phase.ON_FOOT, "não desceu"):
		return
	await _seconds(0.5)
	_check(player.ride == null and car.driver == null and not car.engine_on, "o carro continua com dono")
	_check(player.is_on_floor() and player.global_position.distance_to(car.global_position) < 4.0, "desceu em %s, carro em %s" % [str(player.global_position), str(car.global_position)])
	_check(not _inside(car, player.global_position), "ficou dentro do carro")
	_check(session.camera_rig.drive.vehicle == null and police.can_act(), "a câmera não voltou")


# ------------------------------------------------------------------ dirigir

func _passeio() -> void:
	if not await _board():
		return
	car.set_siren_mode(Vehicle.Siren.SOUND)
	var bot := DriveBot.new(driving)
	for to: Vector3 in [Vector3(-245, 0, -152), Vector3(-400, 0, -404), Vector3(-60, 0, 215)]:
		if not _check(bot.go(world.layout.streets, to), "sem caminho até %s" % str(to)):
			return
		var t := 0.0
		var km := 0.0
		var top := 0.0
		var last := car.global_position
		var off := 0
		while not bot.done and t < 150.0 and bot.stuck < 6.0:
			bot.tick(get_physics_process_delta_time())
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			km += car.global_position.distance_to(last)
			last = car.global_position
			top = maxf(top, car.speed)
			if not world.layout.is_road(last):
				off += 1
			if car.global_transform.basis.y.y < 0.7:
				_fail("o carro tombou em %s" % str(last))
				return
		print("  %s: %.0f m em %.0f s, até %.0f km/h, %d quadros fora da rua, lataria %.0f%%" % [str(to), km, t, top * 3.6, off, car.condition])
		_check(bot.done, "parou no caminho de %s: em %s, a %.1f m/s (preso há %.0f s)" % [str(to), str(car.global_position), car.speed, bot.stuck])
		_check(off < 30, "%d quadros fora da rua" % off)
	bot.stop()


## Pelo Túnel da Pedra e pelo elevado, ida e volta, com chuva: ninguém sai da pista nem raspa nada, o farol acende sozinho e
## apaga na saída, e lá dentro o asfalto está seco e o som tem eco.
func _tunel() -> void:
	var way := world.layout.ways[0]
	world.weather.set_weather("chuva", 0.0)
	world.weather.wetness = 1.0
	var echo := AudioServer.get_bus_index("SFX")
	for leg: Array in [[Vector3(430, 0, -60), Vector3(905, 0, -440)], [Vector3(905, 0, -440), Vector3(540, 0, -90)]]:
		if not await _board():
			return
		var from := world.layout.streets.nearest(leg[0])
		var l: RoadNetwork.Lane = from.lane
		car.place(l.at(from.s) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.dir))
		car.release()
		await _seconds(1.0)
		var bot := DriveBot.new(driving)
		if not _check(bot.go(world.layout.streets, leg[1]), "sem caminho até %s" % leg[1]):
			return
		var t := 0.0
		var off := 0
		var inside := 0.0
		var wrong_light := 0.0
		var wrong_echo := 0.0
		var low := 0.0
		var low_at := Vector3.ZERO
		var whole := car.condition
		while not bot.done and t < 150.0 and bot.stuck < 6.0:
			bot.tick(get_physics_process_delta_time())
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			var p := car.global_position
			off += int(not world.layout.is_road(p))
			if way.holds(p) and absf(p.y - way.height_at(p.x, p.z)) > low:
				low = absf(p.y - way.height_at(p.x, p.z))
				low_at = p
			var cover := world.layout.cover_at(p)
			if cover > 0.9:
				inside += get_physics_process_delta_time()
				_check(Weather.wet_at(p) < 0.12, "chão molhado dentro do túnel")
				wrong_echo += get_physics_process_delta_time() * float(not AudioServer.is_bus_effect_enabled(echo, 0))
			wrong_light += get_physics_process_delta_time() * float(car.headlights != (cover > 0.0))
		print("  até %s: %.0f s, %.0f s dentro do túnel, lataria %.0f%%" % [leg[1], t, inside, car.condition])
		_check(bot.done, "parou no caminho: em %s, a %.1f m/s (%s)" % [car.global_position, car.speed, bot.report()])
		_check(off < 10, "%d quadros fora da rua" % off)
		_check(inside > 8.0, "não passou pelo túnel (%.0f s dentro dele)" % inside)
		_check(low < 0.35, "o carro ficou a %.2f m do piso da via, em %s" % [low, low_at])
		_check(wrong_light < 0.2, "farol errado por %.1f s" % wrong_light)
		_check(wrong_echo < 1.5, "sem eco dentro do túnel por %.1f s" % wrong_echo)
		_check(car.condition > whole - 1.0, "a viatura raspou em alguma coisa (%.0f%%)" % car.condition)
		bot.stop()
		await _clean()
	world.weather.set_weather("limpo", 0.0)
	world.weather.wetness = 0.0


## O guia do minimapa: traça pela mão das ruas, avisa as conversões antes de cada uma, encolhe conforme se anda,
## refaz quando se sai do caminho, e a pé vai pela calçada.
func _rota() -> void:
	var guide := session.guide
	var net := world.layout.streets
	_check(guide.target().is_empty() and guide.line.is_empty(), "plantão sem destino já com rota")
	# a pé, pela calçada
	guide.mark(-96.0, -38.0)
	guide.update()
	if not _check(guide.line.size() > 2 and not guide.driving_route, "sem caminho a pé"):
		return
	var on_road := 0.0
	for i in range(1, guide.line.size() - 1):
		var a := guide.line[i]
		var b := guide.line[i + 1]
		var n := maxi(int(a.distance_to(b)), 1)
		for k in n:
			var q := a.lerp(b, float(k) / n)
			on_road += a.distance_to(b) / n if world.layout.is_road(q) else 0.0
	_check(on_road < guide.left * 0.35, "a pé, %.0f de %.0f m no meio da rua" % [on_road, guide.left])
	_check(guide.next_turn().is_empty(), "a pé, sem aviso de conversão")
	# o chamado e o ponto marcado: vale o que a pessoa marcou
	WorldRegistry.set_marker("chamado", Vector3(-400, 0, -300))
	_check(guide.target().position.distance_to(guide.marked()) < 0.1, "o chamado passou na frente do ponto marcado")
	guide.unmark()
	_check(guide.target().position.distance_to(Vector3(-400, 0, -300)) < 0.1, "sem marca, o destino é o chamado")
	WorldRegistry.clear_marker("chamado")
	guide.update()
	_check(guide.line.is_empty(), "sem destino, a linha some")
	# por toda a cidade: o caminho segue a mão e não atravessa quadra
	for c: Array in [[Vector3(-178, 0, 26), Vector3(100, 0, -40)], [Vector3(-245, 0, -150), Vector3(-405, 0, 106)], [Vector3(400, 0, 215), Vector3(-516, 0, -480)]]:
		var at := net.nearest(c[0])
		var way := RouteGuide.by_street(net, c[0], (at.lane as RoadNetwork.Lane).heading(at.s), c[1])
		if not _check(not way.is_empty(), "sem rota de %s a %s" % [str(c[0]), str(c[1])]):
			continue
		var pts: PackedVector3Array = way.points
		_check(pts[pts.size() - 1].distance_to(c[1]) < 45.0, "a rota acaba a %.0f m do destino" % pts[pts.size() - 1].distance_to(c[1]))
		for i in pts.size() - 1:
			var n := maxi(int(pts[i].distance_to(pts[i + 1]) / 2.0), 1)
			for k in n:
				var q := pts[i].lerp(pts[i + 1], float(k) / n)
				_check(world.layout.is_road(q), "a rota passa por fora da rua em %s" % str(q))
		print("  %s → %s: %.0f m, %d conversões" % [str(c[0]), str(c[1]), way.length, way.turns.size()])
	# dirigindo
	if not await _board():
		return
	var goal := Vector3(-60, 0, 215)
	guide.mark(goal.x, goal.z)
	guide.update()
	if not _check(guide.driving_route and guide.line.size() > 2, "ao volante, sem rota pelas ruas"):
		return
	var bot := DriveBot.new(driving)
	bot.follow(guide.line)
	var warned := {}
	var last := guide.left
	var start := guide.left
	var t := 0.0
	var told := [false]
	var on := func(text: String, _k: String) -> void: told[0] = told[0] or text.contains("destino")
	EventBus.notification_requested.connect(on)
	var turns := guide._turns.size()
	while not bot.done and t < 200.0 and bot.stuck < 6.0 and guide.marked().is_finite():
		bot.tick(get_physics_process_delta_time())
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		_check(guide.left < last + 3.0, "faltavam %.0f m e passaram a faltar %.0f" % [last, guide.left])
		last = guide.left
		var next := guide.next_turn()
		if not next.is_empty() and next.dist < 60.0 and next.side != RoadNetwork.Turn.STRAIGHT:
			for i in guide._turns.size():
				if absf(guide._turns[i].at - guide._at - next.dist) < 0.5:
					warned[i] = next.street
	EventBus.notification_requested.disconnect(on)
	bot.stop()
	print("  %.0f m em %.0f s, %d conversões, avisadas: %s" % [start, t, turns, str(warned)])
	_check(warned.size() == turns, "%d conversões, %d avisos" % [turns, warned.size()])
	_check(told[0] and not guide.marked().is_finite(), "chegou (a %.0f m) e a marca continua no mapa" % car.global_position.distance_to(goal))
	guide.update()
	_check(guide.line.is_empty(), "chegou e a linha continua")
	# destino logo atrás, na mesma faixa: dá a volta na quadra em vez de mandar de ré
	var here := net.nearest(car.global_position, -car.global_transform.basis.z)
	var lane: RoadNetwork.Lane = here.lane
	if here.s > 24.0 and lane.road.kind == "segment":
		var behind := lane.at(here.s - 18.0)
		var back := RouteGuide.by_street(net, car.global_position, -car.global_transform.basis.z, behind)
		_check(not back.is_empty() and back.length > 60.0, "18 m para trás: rota de %.0f m" % back.get("length", 0.0))
	# saiu do caminho: refaz
	guide.mark(-400.0, -404.0)
	guide.update()
	var goal_line := guide.line.size()
	var other := net.nearest(Vector3(-245, 0, -152), Vector3.RIGHT)
	car.place((other.lane as RoadNetwork.Lane).at(other.s) + Vector3(0, 0.2, 0), CityLayout.yaw_from_dir((other.lane as RoadNetwork.Lane).heading(other.s)))
	car.release()
	await _seconds(2.4)
	_check(guide.line.size() > 1 and guide._path[0].distance_to(car.global_position) < 20.0, "saiu do caminho e a rota não mudou (%d pontos antes)" % goal_line)
	guide.unmark()


func _batida() -> void:
	if not await _board():
		return
	# contra o muro da frente: amassa, machuca pouco e o motor segue
	var wall := Vector3(-245.0, 0.0, -232.0)
	car.place(Vector3(-258, 0.2, -185), 0.0)
	car.release()
	await _seconds(0.5)
	var hits: Array[float] = []
	var on := func(strength: float, _p: Vector3, _o: Node) -> void: hits.append(strength)
	car.crashed.connect(on)
	var health := player.health
	_drive(1.0, 0.0)
	await _until(func() -> bool: return not hits.is_empty(), 8.0)
	car.crashed.disconnect(on)
	_check(not hits.is_empty(), "não bateu em nada (carro em %s, muro em %s)" % [str(car.global_position), str(wall)])
	await _seconds(0.5)
	_check(car.condition < Vehicle.MAX_CONDITION, "a batida não deixou marca")
	_check(player.health <= health and player.health > 40.0, "vida depois da batida: %.0f" % player.health)
	_check(car.global_transform.basis.y.y > 0.8, "tombou")


## Um estacionado no caminho acorda, leva o choque e, longe da vista, volta a dormir na vaga dele; se ela está ocupada, espera
## acordado onde ficou, à vista do trânsito.
func _estacionados() -> void:
	var c := world.fleet.park({"kind": "sedan", "pos": Vector3(-196.0, 0, 26.0), "yaw": 0.0, "color": Color.WHITE})
	if not await _board():
		return
	car.place(Vector3(-176.0, 0.1, 26.0), PI * 0.5)
	car.release()
	await _seconds(0.3)
	var before := c.at.origin
	_drive(1.0, 0.0)
	await _until(func() -> bool: return c.awake != null, 6.0)
	if not _check(c.awake != null, "o estacionado não acordou"):
		return
	await _seconds(1.5)
	_drive(0.0, 0.0, true)
	_check(c.awake.global_position.distance_to(before) > 0.15, "o choque não o empurrou")
	await _seconds(2.0)
	driving.autopilot = {}
	driving.abandon()
	car.place(Vector3(-196.0, 0.1, 26.0), PI * 0.5)
	var pushed := c.awake.global_position
	player.teleport(Vector3(-20, 0.2, 110), 0.0)
	await _until(func() -> bool: return c.awake == null, 9.0)
	_check(c.awake != null and c.awake.global_position.distance_to(pushed) < 0.1 and RoadMover.all.has(c.awake.mover), "com a vaga ocupada, não esperou onde estava")
	car.place(Vector3(-170.0, 0.1, 26.0), PI * 0.5)
	await _until(func() -> bool: return c.awake == null, 5.0)
	_check(c.awake == null, "não voltou a dormir")
	await _seconds(0.6)
	_check(c.at.origin.distance_to(before) < 0.01 and world.fleet.parked_near(before, 0.5).has(c), "a vaga é em %s, dorme em %s" % [str(before), str(c.at.origin)])
	world.fleet.remove(c)


## Fila de carros junto ao meio-fio, levando empurrão e pancada por trás, em cheio, de quina e de lado: ninguém
## sobe em ninguém.
func _empurrao() -> void:
	if not await _board():
		return
	var kinds := ["hatch", "sedan", "picape"]
	for hit: Dictionary in [{"side": 0.0, "v": 3.0}, {"side": 0.0, "v": 9.0}, {"side": 0.7, "v": 5.0}, {"side": -0.7, "v": 12.0}, {"side": -2.2, "v": 7.0, "yaw": 0.35}, {"side": 0.0, "v": 16.0}]:
		var row: Array[FleetCar] = []
		var x := -192.0
		for i in kinds.size():
			row.append(world.fleet.park({"kind": kinds[i], "pos": Vector3(x, 0, 26.0), "yaw": PI * 0.5, "color": Color.WHITE}))
			x -= VehicleCatalog.half_size(kinds[i]).z + VehicleCatalog.half_size(kinds[mini(i + 1, 2)]).z + 0.7
		car.repair()
		car.place(Vector3(-186.0 + float(hit.v) * 0.5, 0.1, 26.0 + float(hit.side)), PI * 0.5 + float(hit.get("yaw", 0.0)))
		car.release()
		await _seconds(0.3)
		car.start_moving(-car.global_transform.basis.z * float(hit.v))
		_drive(0.55, 0.0)
		var worst := 0.0
		var up := 0.0
		var who := ""
		for k in 150:
			await get_tree().physics_frame
			for c in row + [null]:
				var v: Vehicle = car if c == null else c.awake
				if v == null:
					continue
				var tilt := rad_to_deg(acos(clampf(v.global_transform.basis.y.y, -1.0, 1.0)))
				if tilt > worst:
					worst = tilt
					who = v.kind if c != null else "viatura"
				up = maxf(up, v.global_position.y)
		_drive(0.0, 0.0, true)
		_check(worst < 9.0 and up < 0.4, "%s: %s inclinou %.0f graus, subiu %.2f m" % [str(hit), who, worst, up])
		print("  %s: até %.1f graus (%s), %.2f m do chão, %d acordados" % [str(hit), worst, who, up, row.filter(func(c: FleetCar) -> bool: return c.awake != null).size()])
		for c in row:
			world.fleet.remove(c)
		await _seconds(0.3)


## Teletransporte e cinemática tiram Ventura do carro na hora.
func _interrompido() -> void:
	if not await _board():
		return
	_drive(1.0, 0.2)
	await _seconds(1.5)
	player.teleport(Vector3(-20, 0.2, 110), 0.0)
	await _seconds(0.3)
	_check(driving.phase == Driving.Phase.ON_FOOT and player.ride == null, "continua ao volante")
	_check(player.global_position.distance_to(Vector3(-20, 0.2, 110)) < 2.0, "o teletransporte levou para %s" % str(player.global_position))
	_check(session.camera_rig.drive.vehicle == null, "a câmera ficou no carro")


func _salvar() -> void:
	if not await _board():
		return
	_drive(0.7, 0.05)
	await _seconds(2.0)
	car.harm(30.0)
	var d: Dictionary = JSON.parse_string(JSON.stringify(session.entities.to_dict()))
	var pd: Dictionary = JSON.parse_string(JSON.stringify(player.to_dict()))
	var at := car.global_position
	var cond := car.condition
	driving.abandon()
	car.reset()
	session.entities.from_dict(d)
	player.from_dict(pd)
	await _seconds(0.5)
	_check(car.global_position.distance_to(at) < 1.0, "a viatura voltou em %s, estava em %s" % [str(car.global_position), str(at)])
	_check(absf(car.condition - cond) < 0.5, "lataria %.0f, era %.0f" % [car.condition, cond])
	_check(player.ride == null and player.global_position.distance_to(at) < 5.0 and not _inside(car, player.global_position), "Ventura voltou em %s" % str(player.global_position))


# ------------------------------------------------------------------ gente na rua

## Rua comprida e vazia: a viatura no começo dela, de frente para leste.
const LANE := Vector3(-200.0, 0.0, 26.0)


## Assume o volante numa rua sem mais ninguém e já embalado a `v` m/s.
func _on_the_road(v: float) -> bool:
	session.crowd.enabled = false
	session.crowd.clear()
	if not await _board():
		return false
	car.place(LANE + Vector3(0, 0.1, 0), -PI * 0.5)
	car.release()
	await _seconds(0.4)
	car.start_moving(Vector3(v, 0, 0))
	return true


func _someone(at: Vector3) -> NPC:
	var n := session.crowd.borrow(session.crowd.appearance_of_row(20 + randi() % 8), "princesa")
	n.place(at, PI * 0.5)
	n.set_pose("idle")
	return n


## A cada velocidade, quem está no caminho sai da frente e ninguém se machuca.
func _desvio() -> void:
	for v: float in [2.0, 6.0, 11.0, 15.0]:
		if not await _on_the_road(v):
			return
		var people: Array[NPC] = []
		for k in 5:
			people.append(_someone(LANE + Vector3(v * 2.2 + 8.0 + k * 5.0, 0, [-0.6, 0.0, 0.5, -0.9, 0.9][k])))
		var closest := INF
		var t := 0.0
		while t < 34.0 / v + 3.0 and car.global_position.x < LANE.x + v * 2.2 + 36.0:
			_drive(clampf((v - car.speed) * 0.5, 0.0, 1.0), 0.0)
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			for n in people:
				closest = minf(closest, car.mover.gap(n.global_position))
		_check(police.road.accident == null, "a %.0f m/s alguém não saiu da frente" % v)
		_check(closest > 0.1, "a %.0f m/s a lataria passou a %.2f m de alguém" % [v, closest])
		_check(car.global_position.x > LANE.x + v * 2.2 + 30.0, "a viatura não passou (%.0f m/s, em %s)" % [v, str(car.global_position)])
		for n in people:
			_check(not n.is_dodging() and n.global_position.y > -0.2 and n.global_position.y < 0.4, "ficou em %s" % str(n.global_position))
			session.crowd.dismiss(n, false)
		await _clean()


## Viatura largada na calçada: quem passa dá a volta, sem atravessar a lataria.
func _contorno() -> void:
	session.crowd.enabled = false
	session.crowd.clear()
	for yaw: float in [0.0, 0.7, PI * 0.5]:
		car.place(LANE + Vector3(20, 0.05, 0), yaw)
		car.park()
		await _seconds(0.4)
		var walkers: Array[Array] = []
		for z: float in [-0.7, 0.0, 0.6]:
			for way: float in [1.0, -1.0]:
				var n := _someone(LANE + Vector3(20.0 - 7.0 * way, 0, z))
				var goal := LANE + Vector3(20.0 + 7.0 * way, 0, -z)
				n.walk_to(goal, 1.5)
				walkers.append([n, goal, INF, z])
		# todos de uma vez: ninguém colide com ninguém
		var t := 0.0
		while t < 18.0 and walkers.any(func(w: Array) -> bool: return (w[0] as NPC).is_walking()):
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			for w in walkers:
				w[2] = minf(w[2], car.mover.gap((w[0] as NPC).global_position))
		for w in walkers:
			var n: NPC = w[0]
			_check(not n.is_walking() and n.global_position.distance_to(w[1]) < 0.6, "não chegou: parou em %s (carro a %.1f rad, z %.1f)" % [str(n.global_position), yaw, w[3]])
			_check(float(w[2]) > 0.1, "passou a %.2f m da lataria (carro a %.1f rad, z %.1f)" % [w[2], yaw, w[3]])
			session.crowd.dismiss(n, false)


## Atropela alguém que não tinha como sair. Devolve a pessoa, ou nulo.
func _run_over(v: float) -> NPC:
	if not await _on_the_road(v):
		return null
	var n := _someone(LANE + Vector3(3.4 + v * 0.06, 0, 0.0))
	_drive(1.0, 0.0)
	await _until(func() -> bool: return police.road.accident != null, 2.0)
	return n if _check(police.road.accident != null, "a %.0f m/s não houve atropelamento (gente em %s, carro em %s)" % [v, str(n.global_position), str(car.global_position)]) else null


func _socorro() -> void:
	var rep: int = GameState.reputation.comunidade
	var n: NPC = await _run_over(9.0)
	if n == null:
		return
	_drive(0.0, 0.0, true)
	await _seconds(1.6)
	_check(n.visible and n.rig.pose == "wounded" and n.global_position.y < 0.3, "a pessoa não está no chão: %s em %s" % [n.rig.pose, str(n.global_position)])
	_check(car.mover.gap(n.global_position) > 0.05, "ficou debaixo do carro")
	_check(WorldRegistry.markers.has("acidente"), "sem marcador de quem precisa de ajuda")
	driving.autopilot = {}
	driving.leave()
	await _until(func() -> bool: return driving.phase == Driving.Phase.ON_FOOT, 9.0)
	player.global_position = n.global_position + Vector3(0, 0.05, 1.3)      # sem teletransporte, que encerra tudo
	player.reset_physics_interpolation()
	await _seconds(0.4)
	_check(police.road.accident != null and police.road.accident.npc_prompt(n) == "Socorrer", "sem o convite para socorrer")
	police.road.accident.npc_interacted(n, player)
	await _until(func() -> bool: return police.road.accident == null, 9.0)
	_check(police.road.accident == null, "o socorro não acabou")
	_check(player.control_enabled and player.rig.pose == "idle", "Ventura ficou preso na cena")
	_check(GameState.reputation.comunidade < rep, "atropelar não pesou")
	_check(car.locked == "", "a viatura foi bloqueada mesmo com socorro")
	var a := get_tree().get_first_node_in_group(Aftermath.GROUP)
	_check(a != null, "ninguém chamou a ambulância")
	var who := n.person_seed
	await _until(func() -> bool: return _is_gone(n, who), 120.0)
	_check(_is_gone(n, who), "a ambulância não levou a pessoa")
	police.reset()


func _fuga() -> void:
	var n: NPC = await _run_over(13.0)
	if n == null:
		return
	var t := 0.0
	while police.road.accident != null and t < 30.0:
		_drive(clampf((14.0 - car.speed) * 0.4, 0.0, 1.0), 0.0)
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	_check(police.road.accident == null and car.locked != "", "foi embora e nada aconteceu")
	await _until(func() -> bool: return driving.phase == Driving.Phase.ON_FOOT, 12.0)
	_check(driving.phase == Driving.Phase.ON_FOOT, "a viatura bloqueada continua andando")
	_check(driving.why_not(car) != "", "dá para voltar a dirigir a viatura bloqueada")
	police.reset()
	car.reset()
	_check(car.locked == "", "plantão novo, viatura ainda bloqueada")


## Chegar de viatura na porta do assalto espanta quem está lá; parar longe, não.
func _assalto() -> void:
	if not await _board():
		return
	if not _check(police.calls.offer("assalto"), "sem lugar para o assalto"):
		return
	police.calls.accept()
	var s := police.calls.scene as CallRobbery
	var rd := world.layout.streets.nearest(s.place)
	var stop := _street_at(s.place, 34.0)
	car.place(stop.pos + Vector3(0, 0.1, 0), stop.yaw)
	car.release()
	_drive(0.0, 0.0, true)
	await _until(func() -> bool: return s.entered, 6.0)
	await _seconds(1.0)
	_check(s.entered and s.fight == null and s.how == "", "de longe e sem descer, nada devia ter começado (%s)" % s.how)
	var near: Vector3 = (rd.lane as RoadNetwork.Lane).at(float(rd.s))
	car.place(near + Vector3(0, 0.1, 0), car.rotation.y)
	await _until(func() -> bool: return s.how != "", 4.0)
	_check(s.how == "fugiram", "a viatura na porta não espantou ninguém (%s, a %.0f m)" % [s.how, car.global_position.distance_to(s.place)])
	police.calls.cancel()


# ------------------------------------------------------------------ apoio

## Ponto de uma faixa a uns `r` metros de `p`: {pos, yaw}.
func _street_at(p: Vector3, r: float) -> Dictionary:
	var best := {}
	var score := INF
	for l in world.layout.streets.lanes_near(p, r + 20.0):
		for k in int(l.length / 2.0):
			var q := l.at(1.0 + k * 2.0)
			var miss := absf(q.distance_to(p) - r)
			if miss < score:
				score = miss
				best = {"pos": q, "yaw": CityLayout.yaw_from_dir(l.heading(1.0 + k * 2.0))}
	return best


func _drive(accel: float, steer: float, brake: bool = false) -> void:
	driving.autopilot = {"accel": accel, "steer": steer, "handbrake": brake}


func _inside(v: Vehicle, p: Vector3) -> bool:
	var l := v.global_transform.affine_inverse() * p
	var h := VehicleCatalog.half_size(v.kind)
	return absf(l.x) < h.x and absf(l.z) < h.z
