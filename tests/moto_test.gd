extends "res://tests/game_test.gd"
## Teste das motos (src/vehicles/motorcycle.gd, moto_visual.gd, body/moto_body.gd): a malha em cada nível de detalhe, o
## descanso, andar, deitar na curva, frear, cair e ser levantada.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/moto_test.tscn [-- _modelos _passeio ... vezes=N]

const CASES := ["_modelos", "_descanso", "_passeio", "_queda", "_derrubada"]

const KINDS := ["moto_policia", "moto"]
const AVENUE := Vector3(-60.0, 0.0, -141.0)
const STREET := Vector3(-200.0, 0.0, 26.0)       # mão única, larga, para leste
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
		# a calçada, em ângulo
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
			_check(low > -0.12 and low < 0.2, "%s: deitada, o ponto mais baixo fica a %.2f m do chão" % [id, low - m._ground_under(m.global_position).y])
			await _seconds(1.0)
			_check(m.fallen, "%s: levantou sozinha" % id)
			m.lift()
			_check(m.is_lifting(), "%s: ninguém a levanta" % id)
			await _until(func() -> bool: return not m.is_lifting() and m.is_parked(), 6.0)
			_check(not m.fallen and m.stand == 1.0 and absf(m.bank - Motorcycle.REST) < 0.02 and m.global_basis.y.y > 0.98,
				"%s: levantada, descanso %.2f, inclinada %.1f°, em pé %.2f" % [id, m.stand, rad_to_deg(m.bank), m.global_basis.y.y])
			_check(absf(m.global_position.y - m._ground_under(m.global_position).y) < 0.06, "%s: levantada a %.2f m do chão" % [id, m.global_position.y])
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
