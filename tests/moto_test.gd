extends "res://tests/game_test.gd"
## Teste das motos (src/vehicles/motorcycle.gd, moto_visual.gd, saddle.gd, body/moto_body.gd): a malha em cada nível de
## detalhe, o descanso, andar, deitar na curva, frear, cair e ser levantada; e Ventura nelas: montar, descer, cair junto,
## levantar a moto, ser interrompido, rodar pela cidade e salvar.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/moto_test.tscn [-- _modelos _passeio ... vezes=N]

const CASES := ["_modelos", "_descanso", "_passeio", "_queda", "_derrubada", "_grupo", "_montar", "_andando", "_tombo", "_interrompida", "_rota",
	"_guardada"]

const KINDS := ["moto_policia", "moto"]
const AVENUE := Vector3(-60.0, 0.0, -141.0)
const STREET := Vector3(-200.0, 0.0, 26.0)       # mão única, larga, para leste
const YARD := Vector3(-262.0, 0.18, -188.0)      # pátio da base, sem nada em volta
const BUDGET := [30000, 13000, 3200, 1400]       # triângulos por nível de detalhe

var driving: Driving
var car: Vehicle                                 # a viatura do plantão


func _ready() -> void:
	tag = "motos"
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
	car = session.entities.vehicle(GameSession.SHIFT_CAR)
	session.traffic.enabled = false            # aqui a rua é só das motos
	session.traffic.restart()
	for k in times:
		for test: String in CASES:
			if not only.is_empty() and not only.has(test):
				continue
			var t0 := Time.get_ticks_msec()
			await call(test)
			await _clean()
			print("· %s: %.1f s" % [test, (Time.get_ticks_msec() - t0) / 1000.0])
	_finish()


func _clean() -> void:
	driving.autopilot = {}
	for id: String in ["moto_base_1", "moto_base_2"]:
		session.entities.vehicle(id).reset()
	police.reset()
	driving.abandon()
	for v: Node in get_tree().get_nodes_in_group("moto_teste"):
		v.queue_free()
	car.reset()
	car.set_present(true)
	world.fleet.reset()
	player.teleport(GameSession.SHIFT_START, PI)
	player.revive()
	await _seconds(0.4)


# ------------------------------------------------------------------ gestos

## Uma moto só deste teste, parada em `at`.
func _bike(id: String, at: Vector3, yaw: float) -> Motorcycle:
	var m := Vehicle.create(id) as Motorcycle
	m.setup({"id": "moto_teste", "kind": id, "pos": at, "yaw": yaw, "drive": true})
	m.add_to_group("moto_teste")
	world.add_child(m)
	return m


## Na rua mais perto de `where`, com alguém a segurá-la e já a `v` m/s. Ventura fica por perto, na calçada.
func _rolling(id: String, where: Vector3, v: float) -> Motorcycle:
	var l: RoadNetwork.Lane = session.traffic.net.nearest(where).lane
	var s := RoadNetwork.project(l, where)
	var m := _bike(id, l.at(s) + Vector3(0, 0.05, 0), CityLayout.yaw_from_dir(l.heading(s)))
	player.teleport(where + Vector3(-10.0, 0.3, -12.0), 0.0)
	m.hands = true
	m.set_engine(true)
	m.release()
	await _seconds(0.2)
	m.start_moving(l.heading(s) * v)
	m._before = m.linear_velocity
	return m


## O ponto mais baixo do que se vê, no mundo.
func _lowest(id: String, m: Motorcycle, part: int = -1) -> float:
	var kit := VehicleCatalog.kit(id, VehicleCatalog.Detail.HERO)
	var low := INF
	var xf := m.global_transform * m.tilt()
	for p: int in kit.solid:
		if part >= 0 and p != part:
			continue
		var at: Vector3 = kit.joints[p][0] if kit.joints.has(p) else Vector3.ZERO
		for v: Vector3 in (kit.solid[p] as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			low = minf(low, (xf * (v + at)).y)
	return low


static func _triangles(mesh: ArrayMesh) -> int:
	var n := 0
	for k in mesh.get_surface_count():
		n += (mesh.surface_get_arrays(k)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n


# ------------------------------------------------------------------ malhas

func _modelos() -> void:
	for id: String in KINDS:
		_check(VehicleCatalog.is_moto(id), "%s não é moto" % id)
		var kit := VehicleCatalog.kit(id, VehicleCatalog.Detail.HERO)
		_check((kit.hubs as PackedVector3Array).size() == 2 and kit.hubs[0].z < -0.4 and kit.hubs[1].z > 0.4, "%s: eixos em %s" % [id, str(kit.hubs)])
		for part: int in [CarShell.Part.FORK, CarShell.Part.LEGS, CarShell.Part.SWING, CarShell.Part.STAND]:
			_check(kit.solid.has(part) and kit.joints.has(part), "%s: falta a peça %s" % [id, CarShell.PART_NAMES[part]])
		_check((kit.hulls as Array).size() >= 2, "%s: sem volumes de colisão" % id)
		# de cada lado do quadril, um braço alcança a manopla
		for k in 2:
			var hand: Vector3 = kit.grips[k]
			_check(hand.x * (k * 2 - 1) > 0.25, "%s: manopla %d em %s" % [id, k, str(hand)])
			_check(hand.distance_to(Util.vec3(VehicleCatalog.model(id).form.moto.hip) + Vector3(0.19 * (k * 2 - 1), 0.47, -0.05)) < 0.6, "%s: manopla %d longe demais" % [id, k])
		var tris := _triangles(kit.wheel) * 2
		for part: int in kit.solid:
			tris += _triangles(kit.solid[part])
		_check(tris < BUDGET[0], "%s: %d triângulos de perto" % [id, tris])
		var note := "%d" % tris
		for level: int in [1, 2, 3]:
			var body: ArrayMesh = VehicleCatalog.kit(id, level).body
			var n := _triangles(body)
			note += " / %d" % n
			_check(n < BUDGET[level], "%s: %d triângulos no nível %d" % [id, n, level])
			# rodas no chão, garfo e quem pilota no canal de movimento
			var arr := body.surface_get_arrays(0)
			var low := INF
			var moves := {}
			for i in (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
				low = minf(low, arr[Mesh.ARRAY_VERTEX][i].y)
				moves[int(roundf(arr[Mesh.ARRAY_TEX_UV2][i].y)) % 10] = true
			_check(absf(low) < 0.02, "%s, nível %d: o ponto mais baixo fica a %.3f m" % [id, level, low])
			for k: int in [CarShell.Moves.WHEEL_FRONT, CarShell.Moves.WHEEL_REAR, CarShell.Moves.PERSON, CarShell.Moves.FORK]:
				_check(moves.has(k), "%s, nível %d: nada se mexe como %d" % [id, level, k])
		print("  %s: %s triângulos" % [id, note])


# ------------------------------------------------------------------ parada e andando

## Sozinha, fica no descanso, com o pé dele e as rodas no chão. Com alguém, endireita; largada, volta a se apoiar.
func _descanso() -> void:
	for id: String in KINDS:
		var m := _bike(id, STREET + Vector3(0, 0.0, 0), -PI * 0.5)
		player.teleport(STREET + Vector3(6, 0.2, 6), 0.0)
		await _seconds(1.0)
		_check(m.is_parked() and m.stand == 1.0 and absf(m.bank - Motorcycle.REST) < 0.01, "%s: descanso %.2f, inclinada %.1f°" % [id, m.stand, rad_to_deg(m.bank)])
		var foot := _lowest(id, m, CarShell.Part.STAND)
		_check(absf(foot) < 0.025, "%s: o pé do descanso fica a %.3f m do chão" % [id, foot])
		m.hands = true
		m.release()
		await _seconds(1.2)
		_check(m.stand == 0.0 and absf(m.bank - Motorcycle.FOOT) < 0.01, "%s: com alguém, descanso %.2f e inclinada %.1f°" % [id, m.stand, rad_to_deg(m.bank)])
		_check(m.linear_velocity.length() < 0.05 and m.global_basis.y.y > 0.999, "%s: não fica quieta" % id)
		m.hands = false
		await _until(m.is_parked, 4.0)
		await _seconds(1.0)
		_check(m.is_parked() and m.stand == 1.0 and absf(m.bank - Motorcycle.REST) < 0.01, "%s: largada, não voltou ao descanso" % id)
		m.queue_free()
		await get_tree().physics_frame


## Acelera, deita para o lado da curva e vira por causa disso, freia sem empinar nem tombar, sobe no meio-fio e quase não
## anda de ré.
func _passeio() -> void:
	for id: String in KINDS:
		var m := await _rolling(id, STREET, 0.0)
		m.accel = 1.0
		var t := 0.0
		while m.speed < 13.9 and t < 8.0:
			await get_tree().physics_frame
			t += 1.0 / 60.0
		_check(t < 4.5, "%s: 50 km/h em %.1f s" % [id, t])
		var note := "  %s: 50 km/h em %.1f s" % [id, t]
		m.accel = 0.2
		var up := 1.0
		for way: float in [-1.0, 1.0, 1.0, -1.0]:               # para a esquerda, volta e endireita
			m.steer_input = way * 0.5
			var yaw := m.global_rotation.y
			var most := 0.0
			for k in 45:
				await get_tree().physics_frame
				up = minf(up, m.global_basis.y.y)
				most = maxf(most, -way * m.bank)
			var turned := angle_difference(yaw, m.global_rotation.y)
			_check(most > deg_to_rad(9.0), "%s: com o comando em %.0f, deitou %.1f°" % [id, way, rad_to_deg(most)])
			_check(-way * turned > 0.02, "%s: deitou para um lado e virou para o outro (%.2f rad)" % [id, turned])
		_check(up > 0.97, "%s: o corpo tombou na curva (%.2f)" % [id, up])
		m.steer_input = 0.0
		await _seconds(0.5)
		var from := m.global_position
		var v := m.speed
		m.accel = -1.0
		await _until(func() -> bool: return m.speed < 0.3, 6.0)
		var need := v * v / (2.0 * 6.5) + 1.0
		_check(from.distance_to(m.global_position) < need and not m.fallen, "%s: de %.0f km/h, parou em %.1f m" % [id, v * 3.6, from.distance_to(m.global_position)])
		note += ", para de %.0f em %.1f m" % [v * 3.6, from.distance_to(m.global_position)]
		await _seconds(1.5)
		_check(m.speed > -Motorcycle.WALK_BACK - 0.3 and m.speed < -0.3, "%s: de ré a %.1f m/s" % [id, m.speed])
		m.accel = 0.0
		m.queue_free()
		await get_tree().physics_frame
		# a calçada, em ângulo, num trecho sem ninguém estacionado
		for c in world.fleet.parked_near(STREET + Vector3(-5.0, 0, -3.0), 5.0):
			world.fleet.remove(c)
		m = await _rolling(id, STREET, 0.0)
		m.place(m.global_position, m.global_rotation.y - 0.6)
		m.accel = 0.5
		var high := 0.0
		up = 1.0
		for k in 150:
			await get_tree().physics_frame
			high = maxf(high, m.global_position.y)
			up = minf(up, m.global_basis.y.y)
			if m.global_position.y > 0.14 and k > 60:
				m.accel = -1.0 if m.speed > 0.5 else 0.0
		_check(high > 0.12 and not m.fallen and up > 0.9, "%s: no meio-fio subiu %.2f m, em pé %.2f, caída %s" % [id, high, up, m.fallen])
		print(note)
		m.queue_free()
		await get_tree().physics_frame


# ------------------------------------------------------------------ no chão

## Contra o muro e contra um carro estacionado: vai ao chão, escorrega, para deitada e fica lá até alguém a levantar.
func _queda() -> void:
	for id: String in KINDS:
		for against: String in ["muro", "carro"]:
			var m: Motorcycle
			var parked: FleetCar = null
			if against == "muro":
				m = _bike(id, Vector3(-258, 0.2, -214), 0.0)
				player.teleport(Vector3(-250, 0.2, -190), 0.0)
			else:
				parked = world.fleet.park({"kind": "sedan", "pos": Vector3(-180.0, 0, 26.0), "yaw": 0.0, "color": Color.WHITE})
				m = _bike(id, STREET, -PI * 0.5)
				player.teleport(STREET + Vector3(10, 0.2, 6), 0.0)
			var threw: Array[Vector3] = []
			m.fell.connect(func(push: Vector3) -> void: threw.append(push))
			m.hands = true
			m.set_engine(true)
			m.release()
			await _seconds(0.2)
			m.start_moving(-m.global_basis.z * 9.0)
			m._before = m.linear_velocity
			m.accel = 0.4
			await _until(func() -> bool: return m.fallen, 5.0)
			m.hands = false
			if not _check(m.fallen and threw.size() == 1, "%s: não caiu contra o %s" % [id, against]):
				m.queue_free()
				continue
			_check(threw[0].length() > 6.0, "%s: lançou a %.1f m/s" % [id, threw[0].length()])
			_check(not m.engine_on, "%s: caída com o motor ligado" % id)
			await _until(m.is_parked, 9.0)
			_check(m.is_parked() and m.fallen, "%s: não sossegou no chão" % id)
			_check(m.global_basis.y.y < 0.6 and m.global_basis.y.y > -0.3, "%s: parou em pé demais (%.2f)" % [id, m.global_basis.y.y])
			var low := _lowest(id, m, CarShell.Part.BODY)
			_check(low > -0.12 and low < 0.2, "%s: deitada, o ponto mais baixo fica a %.2f m do chão" % [id, low - m.ground_under(m.global_position).y])
			await _seconds(1.0)
			_check(m.fallen, "%s: levantou sozinha" % id)
			m.lift()
			_check(m.is_lifting(), "%s: ninguém a levanta" % id)
			await _until(func() -> bool: return not m.is_lifting() and m.is_parked(), 6.0)
			_check(not m.fallen and m.stand == 1.0 and absf(m.bank - Motorcycle.REST) < 0.02 and m.global_basis.y.y > 0.98,
				"%s: levantada, descanso %.2f, inclinada %.1f°, em pé %.2f" % [id, m.stand, rad_to_deg(m.bank), m.global_basis.y.y])
			_check(absf(m.global_position.y - m.ground_under(m.global_position).y) < 0.06, "%s: levantada a %.2f m do chão" % [id, m.global_position.y])
			m.queue_free()
			if parked != null:
				world.fleet.remove(parked)
			await _seconds(0.2)


## A viatura encosta de lado e de frente numa moto parada: ela cai para o outro lado, sem voar.
func _derrubada() -> void:
	for id: String in KINDS:
		for v: float in [2.0, 7.0]:
			var m := _bike(id, Vector3(-180.0, 0.0, 26.0), 0.0)
			player.teleport(Vector3(-184.0, 0.2, 33.0), 0.0)
			car.repair()
			car.place(Vector3(-188.0, 0.1, 26.0), -PI * 0.5)
			car.hands = true
			car.set_engine(true)
			car.release()
			await _seconds(0.2)
			car.start_moving(Vector3(v, 0, 0))
			car.accel = 0.25
			var high := 0.0
			var t := 0.0
			while t < 6.0 and not m.fallen:
				await get_tree().physics_frame
				t += 1.0 / 60.0
			_check(m.fallen, "%s: não caiu com a viatura a %.0f m/s" % [id, v])
			for k in 150:
				await get_tree().physics_frame
				high = maxf(high, m.global_position.y)
				car.accel = -1.0 if car.speed > 0.4 else 0.0
			_check(high < 1.0, "%s: subiu %.2f m" % [id, high])
			_check(m.global_basis.y.y < 0.75, "%s: ainda em pé (%.2f)" % [id, m.global_basis.y.y])
			_check(car.global_basis.y.y > 0.95, "a viatura subiu na moto (%.2f)" % car.global_basis.y.y)
			car.hands = false
			m.queue_free()
			await _seconds(0.2)


## A viatura entra num grupo de motos estacionadas: as que ela empurra caem, ninguém some da rua com Ventura ali, o trânsito
## as contorna; e, quando ele vai embora, voltam todas para o descanso, cada uma na vaga dela.
func _grupo() -> void:
	var net := session.traffic.net
	var row: Array[FleetCar] = []
	var at := {}
	for c in world.fleet.parked:
		if c.tread == 0.0 or c.home.origin.distance_to(STREET) > 260.0:
			continue
		at = net.nearest(c.home.origin)
		var l: RoadNetwork.Lane = at.get("lane")
		row = world.fleet.parked_near(c.home.origin, 6.0).filter(func(o: FleetCar) -> bool: return o.tread > 0.0)
		if row.size() >= 4 and l != null and l.count == 1 and l.edge == 0 and at.s > 40.0 and l.length - at.s > 18.0:
			break
	if not _check(row.size() >= 4, "nenhum grupo de motos no caminho"):
		return
	var l: RoadNetwork.Lane = at.lane
	var dir := l.heading(at.s)
	var right := Vector3(-dir.z, 0.0, dir.x)
	var side := (row[0].home.origin - l.at(at.s)).dot(right)
	player.teleport(l.at(at.s - 6.0) - right * signf(side) * 5.0 + Vector3(0, 0.3, 0), CityLayout.yaw_from_dir(dir))
	session.camera_rig.snap_behind(player.rotation.y)
	car.repair()
	car.place(l.at(at.s - 24.0) + right * (side - signf(side) * 0.5) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(dir))
	car.hands = true
	car.release()
	await _seconds(0.2)
	car.start_moving(dir * 11.0)
	var high := 0.0
	for k in 300:
		await get_tree().physics_frame
		car.accel = 0.4 if k < 60 else (-1.0 if car.speed > 0.4 else 0.0)
		for c in row:
			high = maxf(high, c.awake.global_position.y if c.awake != null else 0.0)
	car.hands = false
	var moved := row.filter(func(c: FleetCar) -> bool: return c.awake != null and c.awake.global_position.distance_to(c.home.origin) > 0.5)
	print("  %d de %d motos empurradas, até %.1f m; %.2f m do chão" % [moved.size(), row.size(),
		moved.reduce(func(m: float, c: FleetCar) -> float: return maxf(m, c.awake.global_position.distance_to(c.home.origin)), 0.0), high])
	_check(moved.size() >= 2 and moved.all(func(c: FleetCar) -> bool: return (c.awake as Motorcycle).fallen), "motos empurradas e em pé")
	_check(high < 1.2, "uma moto subiu %.2f m" % high)
	# o trânsito dá a volta
	car.reset()
	var traffic := session.traffic
	var o := traffic.spawn("sedan", l, maxf(at.s - 38.0, 4.0))
	if _check(o != null, "o carro do trânsito não nasceu"):
		o.v = 6.0
		var inside := [0]
		await _until(func() -> bool:
			for c: FleetCar in moved:
				inside[0] += int(c.awake == null or Fleet.touching(o.transform(), o.body.half, c.awake.footprint(), c.awake.footprint_half(), -0.1))
			return o.lane != l or o.s > l.length - 5.0, 50.0)
		_check(o.lane != l or o.s > l.length - 5.0, "o trânsito não passou pelas motos caídas (%s, a %.1f m da linha)" % [o.why, o.to_line()])
		_check(inside[0] == 0, "um carro passou por dentro de uma moto caída (%d quadros)" % inside[0])
	# longe dos olhos, tudo no lugar
	player.teleport(GameSession.SHIFT_START, PI)
	var is_home := func(c: FleetCar) -> bool:
		return c.awake == null and c.at.is_equal_approx(c.home) and is_equal_approx(c.bank, Motorcycle.REST) and world.fleet.parked_near(c.home.origin, 0.1).has(c)
	await _until(func() -> bool: return row.all(is_home), 14.0)
	_check(row.all(is_home), "nem todas as motos voltaram para a vaga")


# ------------------------------------------------------------------ Ventura na moto

## Uma moto para Ventura usar, parada em `at`, virada para o sul.
func _his(id: String, at: Vector3 = YARD) -> Motorcycle:
	var m := _bike(id, at, PI)
	m.add_handles(driving.can_enter, driving.enter)
	return m


func _bone(limb: String) -> Vector3:
	var sk := player.rig.skeleton
	return sk.global_transform * sk.get_bone_global_pose(int(LimbReach.LIMBS[limb][2])).origin


func _in_phase(p: Driving.Phase, limit: float = 5.0) -> bool:
	await _until(func() -> bool: return driving.phase == p, limit)
	return _check(driving.phase == p, "esperava %s, está em %s" % [Driving.Phase.keys()[p], Driving.Phase.keys()[driving.phase]])


## Quem está com o capacete: o banco, as mãos ou a cabeça. É sempre um só.
func _helmets(m: Motorcycle) -> int:
	return int(m._helmet.visible) + int(player.rig.has_helmet()) + int(player.rig.is_holding_helmet())


## A pé, sem nada da moto: solto, em pé, de mãos livres e sem capacete.
func _is_free(m: Motorcycle, what: String) -> void:
	var rig := player.rig
	_check(driving.phase == Driving.Phase.ON_FOOT and player.ride == null and driving.car == null, "%s: ainda na moto" % what)
	_check(m.driver == null and not m.is_held() and not m.engine_on, "%s: a moto continua com dono" % what)
	_check(rig.pose == "idle" and rig.reach.is_empty() and rig.bends.is_empty(), "%s: ficou na pose %s, segurando %s" % [what, rig.pose, str(rig.reach.keys())])
	_check(player.global_basis.y.y > 0.999 and rig.position.length() < 0.05, "%s: não está em pé" % what)
	_check(session.camera_rig.drive.vehicle == null, "%s: a câmera ficou na moto" % what)
	_check(not rig.is_holding_helmet(), "%s: ficou com o capacete na mão" % what)


## A pé até ela, dos dois lados: o capacete vai do banco à cabeça, a perna passa por cima, as mãos vão ao guidão. Descer é o
## contrário, e nada pula de lugar no caminho.
func _montar() -> void:
	for id: String in KINDS:
		for side: float in [-1.0, 1.0]:
			var where := "%s, pela %s" % [id, "esquerda" if side < 0.0 else "direita"]
			var m := _his(id)
			GameState.off_duty = not m.has_siren()       # moto que não é da polícia, só na folga
			player.teleport(m.global_transform * Vector3(side * 1.25, 0.1, 0.5), PI + side * PI * 0.5)
			await _seconds(0.8)
			_check(m._helmet.visible and m.is_parked(), "%s: sem o capacete no banco" % where)
			var it := player.interactor.current
			if not _check(it != null and it.get_parent() == m and it.get_prompt().begins_with("Pilotar"), "%s: sem o convite (%s)" % [where, str(it)]):
				continue
			player.interactor.try_interact()
			_check(driving.phase == Driving.Phase.WALKING, "%s: não foi até ela" % where)
			var r := await _watch_body(m, func() -> bool: return driving.phase == Driving.Phase.DRIVING, 5.0)
			if not _check(driving.phase == Driving.Phase.DRIVING, "%s: não montou" % where):
				continue
			_check(r.lost == 0 and r.jump < 0.09, "%s: montando, %d quadros sem um capacete só, salto de %.2f m" % [where, r.lost, r.jump])
			_check(r.t > 1.2 and r.t < 3.2, "%s: levou %.1f s para montar" % [where, r.t])
			var note := "monta em %.1f s" % r.t
			_check(player.ride == m and m.driver == player and m.engine_on and player.rig.has_helmet(), "%s: montado, mas sem a moto ou sem o capacete" % where)
			await _seconds(0.9)
			_check(m.stand == 0.0 and absf(m.bank - Motorcycle.FOOT) < 0.01, "%s: o descanso ficou aberto (%.2f)" % [where, m.stand])
			var ankle := _bone("pe_e").y - m.global_position.y
			_check(absf(ankle - Saddle.SOLE) < 0.035, "%s: parada, o tornozelo esquerdo fica a %.3f m do chão" % [where, ankle])
			for hand: String in ["mao_e", "mao_d"]:
				var far := _bone(hand).distance_to(m.global_transform * m.tilt() * (m.visual.grips()[hand] as Vector3))
				_check(far < 0.03, "%s: %s a %.3f m do guidão" % [where, hand, far])
			_check(not police.can_act() and police.can_talk(), "%s: montado, só o rádio" % where)
			player.interactor.try_interact()
			await _in_phase(Driving.Phase.LEAVING)
			r = await _watch_body(m, func() -> bool: return driving.phase == Driving.Phase.ON_FOOT, 5.0)
			_check(r.lost == 0 and r.jump < 0.09, "%s: descendo, %d quadros sem um capacete só, salto de %.2f m" % [where, r.lost, r.jump])
			await _seconds(0.7)
			_is_free(m, "%s, desceu" % where)
			_check(not player.rig.has_helmet() and m._helmet.visible and m.stand == 1.0, "%s: desceu, descanso %.1f, capacete no banco: %s" % [where, m.stand, m._helmet.visible])
			var beside := (m.global_transform.affine_inverse() * player.global_position)
			_check(player.is_on_floor() and absf(beside.x) > 0.3 and beside.length() < 1.8 and player.control_enabled and police.can_act(), "%s: desceu em %s" % [where, str(beside)])
			print("  %s: %s, desce em %.1f s" % [where, note, r.t])
			m.queue_free()
			await get_tree().physics_frame
	GameState.off_duty = false


## Acompanha Ventura, quadro a quadro, até `done`: quanto levou, o maior salto do corpo e em quantos quadros o capacete
## sumiu ou apareceu em dois lugares.
func _watch_body(m: Motorcycle, done: Callable, limit: float) -> Dictionary:
	var out := {"t": 0.0, "jump": 0.0, "lost": 0}
	var last := player.global_position
	while float(out.t) < limit and not done.call():
		await get_tree().physics_frame        # aqui, tudo como foi desenhado no quadro anterior
		out.t += 1.0 / 60.0
		out.jump = maxf(out.jump, player.global_position.distance_to(last))
		last = player.global_position
		out.lost += int(_helmets(m) != 1)
	return out


## Andando: o pé sobe para a pedaleira, o corpo deita junto com a moto, e cada visão fica onde deve.
func _andando() -> void:
	for id: String in KINDS:
		var m := _his(id, STREET)
		m.place(STREET, -PI * 0.5)
		driving.start_at_wheel(m, 0.0)
		await _seconds(0.4)
		driving.autopilot = {"accel": 0.7, "steer": 0.0}
		await _seconds(2.0)
		_check(m.speed > 6.0, "%s: a %.1f m/s" % [id, m.speed])
		var peg := Util.vec3(m.model.form.moto.pegs[0])
		for side: float in [-1.0, 1.0]:
			var foot := (m.global_transform * m.tilt()).affine_inverse() * _bone("pe_e" if side < 0.0 else "pe_d")
			_check(foot.distance_to(Vector3(peg.x * side, peg.y + Saddle.SOLE, peg.z)) < 0.12, "%s: andando, pé em %s, pedaleira em %s" % [id, str(foot), str(peg)])
		var most := 0.0
		for way: float in [-1.0, 1.0]:
			driving.autopilot = {"accel": 0.2, "steer": way * 0.35}
			await _seconds(0.7)
			var up := player.rig.global_basis.y.normalized()
			var hers := (m.global_basis * m.tilt().basis).y
			_check(up.angle_to(hers) < 0.03, "%s: na curva, o corpo não acompanha a moto (%.2f rad)" % [id, up.angle_to(hers)])
			_check(-way * m.bank > 0.1, "%s: não deitou para o lado da curva (%.2f)" % [id, m.bank])
			most = maxf(most, absf(m.bank))
		driving.autopilot = {"accel": 0.0, "steer": 0.0}
		var cam := session.camera_rig.camera
		for k in 3:
			await _seconds(0.5)
			var eye := cam.global_position.distance_to(player.rig.head_position())
			var inside := session.camera_rig.drive.is_cabin()
			_check(eye < 0.35 if inside else eye > 2.0, "%s: visão %d a %.2f m da cabeça" % [id, session.camera_rig.drive.view, eye])
			_check(player.rig.skeleton.get_bone_pose_scale(HumanoidMesh.HEAD).x < 0.5 if inside else player.rig.skeleton.get_bone_pose_scale(HumanoidMesh.HEAD).x > 0.5,
				"%s: visão %d, cabeça à mostra: %s" % [id, session.camera_rig.drive.view, not inside])
			session.camera_rig.drive.next_view()
		_check(not m.fallen and driving.phase == Driving.Phase.DRIVING, "%s: caiu passeando" % id)
		print("  %s: deitou até %.0f°" % [id, rad_to_deg(most)])
		# desce sem parar antes: ela freia, vai para o descanso ainda rolando um pouco e fica de pé
		driving.autopilot = {"accel": 0.7, "steer": 0.0}
		await _seconds(0.6)
		var fast := m.speed
		driving.autopilot = {}
		driving.leave()
		await _until(func() -> bool: return driving.phase == Driving.Phase.ON_FOOT, 8.0)
		_check(driving.phase == Driving.Phase.ON_FOOT, "%s: não desceu, a %.1f m/s" % [id, m.speed])
		await _seconds(0.6)
		_check(fast > 4.0 and not m.fallen and m.stand > 0.99 and absf(m.bank - Motorcycle.REST) < 0.03,
			"%s: desceu a %.1f m/s e ela ficou caída (%s), descanso %.2f, inclinação %.2f" % [id, fast, m.fallen, m.stand, m.bank])
		_check(not player.rig.has_helmet() and player.control_enabled, "%s: a pé, de capacete (%s) ou sem comando" % [id, player.rig.has_helmet()])
		driving.abandon()
		m.queue_free()
		await get_tree().physics_frame


## Cai com ele em cima: escorrega, se levanta, continua de capacete, põe a moto de pé e monta de novo. Dói conforme a
## velocidade, e ninguém morre disso.
func _tombo() -> void:
	for v: float in [2.5, 12.0, 27.0]:
		var m := _his("moto_policia", STREET)
		m.place(STREET, -PI * 0.5)
		player.revive()
		driving.start_at_wheel(m, v)
		await _seconds(0.2)
		m.fall(1.0 if v < 20.0 else -1.0)
		await get_tree().physics_frame
		_check(driving.phase == Driving.Phase.THROWN and player.is_tumbling() and player.ride == null and m.driver == null, "a %.0f m/s: ficou na moto" % v)
		var hurt := 100.0 - player.health
		_check(hurt == 0.0 if v < 3.0 else hurt > 8.0 and hurt <= Driving.HURT.z + 0.1, "a %.0f m/s: perdeu %.0f de saúde" % [v, hurt])
		var from := player.global_position
		var r := {"low": INF, "high": -INF, "t": 0.0}
		while driving.phase == Driving.Phase.THROWN and float(r.t) < 8.0:
			await get_tree().physics_frame
			r.t += 1.0 / 60.0
			r.low = minf(r.low, player.global_position.y)
			r.high = maxf(r.high, player.global_position.y)
		_check(float(r.t) > 1.5 and float(r.t) < 6.0, "a %.0f m/s: %.1f s no chão" % [v, r.t])
		_check(float(r.low) > -0.15 and float(r.high) < 1.2, "a %.0f m/s: escorregou entre %.2f e %.2f m" % [v, r.low, r.high])
		await _seconds(0.9)
		_is_free(m, "caiu a %.0f m/s" % v)
		_check(player.rig.has_helmet() or player.global_position.distance_to(m.global_position) > Driving.BY_THE_BIKE - 1.0, "a %.0f m/s: ficou sem capacete" % v)
		_check(player.control_enabled and player.health > 0.0 and player.is_on_floor(), "a %.0f m/s: não se levantou" % v)
		await _until(m.is_parked, 9.0)
		var gap := player.global_position.distance_to(m.global_position)
		_check(gap > 0.8, "a %.0f m/s: ficou debaixo dela (%.1f m)" % [v, gap])
		print("  a %.0f m/s: %.0f de dano, foi parar a %.1f m, de pé em %.1f s, a %.1f m da moto" % [v, hurt, from.distance_to(player.global_position), r.t, gap])
		# levanta a moto e monta: o capacete já está na cabeça
		player.global_position = m.lift_spot() + Vector3(0, 0.05, 0) - m.global_basis.y.slide(Vector3.UP).normalized() * -0.5
		player.face_towards(m.global_position)
		await _seconds(0.5)
		player.rotation.y = CityLayout.yaw_from_dir(m.global_position - player.global_position)
		session.camera_rig.snap_behind(player.rotation.y)
		await _seconds(0.4)
		var worn := player.rig.has_helmet()
		var it := player.interactor.current
		if not _check(it != null and it.get_parent() == m and it.get_prompt() == "Levantar a moto", "caída, o convite é %s" % (it.get_prompt() if it != null else "nenhum")):
			m.queue_free()
			continue
		player.interactor.try_interact()
		_check(driving.phase == Driving.Phase.LIFTING, "não foi levantar a moto")
		await _until(func() -> bool: return driving._hoist != null, 4.0)
		await _seconds(0.7)
		_check(player.rig.pose == "heave" and player.rig.reach.size() == 2, "não pegou na moto (%s)" % player.rig.pose)
		await _in_phase(Driving.Phase.ON_FOOT)
		await _seconds(0.5)
		_check(not m.fallen and m.stand == 1.0 and m.is_parked(), "levantada: caída %s, descanso %.1f" % [m.fallen, m.stand])
		_is_free(m, "depois de levantar")
		driving.enter(m)
		var t := 0.0
		while driving.phase != Driving.Phase.DRIVING and t < 5.0:
			await get_tree().physics_frame
			t += 1.0 / 60.0
		_check(driving.phase == Driving.Phase.DRIVING and (not worn or t < 2.4), "de capacete, levou %.1f s para montar" % t)
		driving.abandon()
		m.queue_free()
		await get_tree().physics_frame
	# caminhando para longe da moto caída, tira o capacete
	var left := _his("moto_policia")
	driving.start_at_wheel(left, 0.0)
	await _seconds(0.3)
	left.fall(1.0)
	await _in_phase(Driving.Phase.ON_FOOT, 8.0)
	_check(player.rig.has_helmet(), "ao lado da moto, tirou o capacete")
	player.global_position += Vector3(0, 0, Driving.BY_THE_BIKE + 2.0)
	await _seconds(1.2)
	_is_free(left, "foi embora")
	_check(not player.rig.has_helmet(), "longe da moto, continua de capacete")


## Um corte (cinemática, socorro, outro lugar) no meio de qualquer passo: ele aparece solto onde o puseram, e a moto fica
## de pé, no descanso, ou no chão, se já estava.
func _interrompida() -> void:
	var there := YARD + Vector3(9.0, 0.1, 6.0)
	for stop: Array in [[Driving.Phase.WALKING, 0.05], [Driving.Phase.BOARDING, 0.25], [Driving.Phase.BOARDING, 0.75], [Driving.Phase.DRIVING, 0.5],
			[Driving.Phase.LEAVING, 0.2], [Driving.Phase.LEAVING, 0.75], [Driving.Phase.LIFTING, 0.1], [Driving.Phase.LIFTING, 1.1],
			[Driving.Phase.THROWN, 0.4], [Driving.Phase.THROWN, 1.6]]:
		var what := "%s, %.2f s" % [Driving.Phase.keys()[stop[0]], stop[1]]
		var m := _his("moto_policia")
		player.teleport(m.global_transform * Vector3(-2.2, 0.1, 0.2), PI * 0.5)
		if stop[0] == Driving.Phase.LIFTING:
			m.fall(1.0)
			await _until(m.is_parked, 9.0)
			await _seconds(0.4)
		else:
			await _seconds(0.5)
		driving.enter(m)
		if stop[0] in [Driving.Phase.LEAVING, Driving.Phase.THROWN]:
			await _in_phase(Driving.Phase.DRIVING)
			if stop[0] == Driving.Phase.THROWN:
				m.fall(1.0)
			else:
				driving.leave()
		await _in_phase(stop[0])
		await _seconds(stop[1])
		_check(driving.phase == stop[0], "%s: já em %s" % [what, Driving.Phase.keys()[driving.phase]])
		var down: bool = m.fallen and not m.is_lifting()
		player.teleport(there, 0.0)
		player.set_control(true)
		await _seconds(0.7)
		_is_free(m, what)
		_check(player.global_position.distance_to(there) < 0.8 and not player.is_tumbling(), "%s: foi parar em %s" % [what, str(player.global_position)])
		_check(not player.rig.has_helmet(), "%s: ficou de capacete" % what)
		await _until(func() -> bool: return m.is_parked() and not m.is_lifting(), 9.0)
		_check(m.fallen == down and (down or m.stand == 1.0 and m.global_basis.y.y > 0.99), "%s: a moto ficou caída %s, descanso %.1f" % [what, m.fallen, m.stand])
		_check(m._helmet.visible == not down, "%s: capacete no banco: %s" % [what, m._helmet.visible])
		m.queue_free()
		await get_tree().physics_frame


## Da base para a rua, por conta do robô: sai pelo portão, roda pela cidade e não cai nem sobe em nada.
func _rota() -> void:
	session.crowd.enabled = false
	session.crowd.clear()
	var m := session.entities.vehicle("moto_base_1") as Motorcycle
	if not _check(m != null and m.visible and m.drivable and m.is_parked(), "sem moto no pátio da base"):
		return
	player.teleport(m.door_point(0) + Vector3(0, 0.05, 0), PI)
	await _seconds(0.5)
	driving.enter(m)
	if not await _in_phase(Driving.Phase.DRIVING):
		return
	m.set_siren_mode(Vehicle.Siren.SOUND)
	_check(m.siren == Vehicle.Siren.SOUND, "sem sirene")
	var bot := DriveBot.new(driving)
	bot.follow(PackedVector3Array([m.global_position, Vector3(-258, 0, -196), Vector3(-247, 0, -178), Vector3(-245, 0, -164), Vector3(-243, 0, -152)]))
	if not await _ride(bot, m, "o portão"):
		return
	for to: Vector3 in [Vector3(-400, 0, -404), Vector3(-60, 0, 26)]:
		if not _check(bot.go(world.layout.streets, to), "sem caminho até %s" % str(to)):
			return
		if not await _ride(bot, m, str(to)):
			return
	session.crowd.enabled = true


func _ride(bot: DriveBot, m: Motorcycle, where: String) -> bool:
	var t := 0.0
	var top := 0.0
	var km := 0.0
	var most := 0.0
	var last := m.global_position
	while not bot.done and t < 150.0 and bot.stuck < 6.0 and not m.fallen:
		bot.tick(get_physics_process_delta_time())
		await get_tree().physics_frame
		t += 1.0 / 60.0
		top = maxf(top, m.speed)
		most = maxf(most, absf(m.bank))
		km += m.global_position.distance_to(last)
		last = m.global_position
	print("  até %s: %.0f m em %.0f s, máxima %.0f km/h, deitou até %.0f°" % [where, km, t, top * 3.6, rad_to_deg(most)])
	return _check(bot.done and not m.fallen, "até %s: caída %s em %s, %s" % [where, m.fallen, str(m.global_position), bot.report()])


## O salvamento guarda onde ela ficou, de pé; um antigo, sem as motos, as deixa na base.
func _guardada() -> void:
	var m := session.entities.vehicle("moto_base_1") as Motorcycle
	var home := m.global_position
	var old: Dictionary = JSON.parse_string(JSON.stringify(session.entities.to_dict()))
	for id: String in (old.vehicles as Dictionary).keys():
		if id.begins_with("moto_"):
			old.vehicles.erase(id)
	m.place(YARD, 0.6)
	driving.start_at_wheel(m, 6.0)
	await _seconds(0.3)
	m.harm(30.0)
	m.fall(-1.0)
	await _in_phase(Driving.Phase.ON_FOOT, 8.0)
	await _until(m.is_parked, 9.0)
	var at := m.global_position
	var cond := m.condition
	var d: Dictionary = JSON.parse_string(JSON.stringify(session.entities.to_dict()))
	var pd: Dictionary = JSON.parse_string(JSON.stringify(player.to_dict()))
	m.reset()
	_check(m.global_position.distance_to(home) < 0.1 and not m.fallen, "novo jogo: a moto não voltou para a base")
	session.entities.from_dict(d)
	player.from_dict(pd)
	await _seconds(1.0)
	_check(m.global_position.distance_to(at) < 1.0 and absf(m.condition - cond) < 0.5, "voltou a %.1f m, lataria %.0f (era %.0f)" % [m.global_position.distance_to(at), m.condition, cond])
	_check(not m.fallen and m.stand == 1.0 and m.is_parked() and m._helmet.visible, "salva caída, volta caída %s, descanso %.1f" % [m.fallen, m.stand])
	_is_free(m, "depois de abrir o salvamento")
	_check(not player.rig.has_helmet(), "abriu o salvamento de capacete")
	m.reset()
	session.entities.from_dict(old)
	await _seconds(0.5)
	_check(m.visible and m.global_position.distance_to(home) < 0.1, "salvamento antigo: a moto está a %.1f m da base" % m.global_position.distance_to(home))
