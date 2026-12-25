extends "res://tests/game_test.gd"
## Teste das linhas de ônibus (BusNetwork, BusService, BusTrip, BusBoarding): o mapa delas, a volta inteira de cada uma
## sem encostar em nada, a parada com gente subindo e descendo, a saída do ponto com a viatura passando, e os moradores
## que vão e voltam de ônibus.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/bus_test.tscn [-- _volta linha=112 _parada ...]

const CASES := ["_mapa", "_volta", "_contorno", "_parada", "_saida", "_agenda", "_regresso", "_escala", "_acidente"]
const STEP := 1.0 / 60.0
const ARCOS := Vector3(-245, 0.2, -415)          # abrigos: na Rua dos Arcos, no calçadão e no Terminal do Porto
const SEAFRONT := Vector3(-285, 0.2, 222)
const TERMINAL := Vector3(606, 0.2, -512)
## Raio do que pode estar no caminho de um ônibus que sobe na calçada: o tronco, o poste (m).
const TRUNK := {"tree": 0.22, "lamp": 0.1, "traffic_light": 0.1, "bin": 0.25, "street_sign": 0.05, "orelhao": 0.4, "bench": 0.6, "bar_table": 0.6, "banca": 1.4}

var traffic: Traffic
var net: BusNetwork
var only_line := ""
var verbose := false


func _ready() -> void:
	tag = "onibus"
	var only: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("linha="):
			only_line = a.trim_prefix("linha=")
		elif a == "detalhes":
			verbose = true
		elif a.begins_with("_"):
			only.append(a)
	if not await _start_shift(17.5):
		return
	traffic = session.traffic
	net = world.layout.bus
	for test: String in CASES:
		if not only.is_empty() and not only.has(test):
			continue
		var t0 := Time.get_ticks_msec()
		await call(test)
		await _clean()
		print("· %s: %.1f s" % [test, (Time.get_ticks_msec() - t0) / 1000.0])
	_finish()


func _clean() -> void:
	police.reset()
	traffic.enabled = true
	session.crowd.enabled = true
	world.time_of_day.set_hour(17.5)
	player.set_physics_process(true)
	player.teleport(GameSession.SHIFT_START, PI)
	await _seconds(0.3)


# ------------------------------------------------------------------ o mapa das linhas

func _mapa() -> void:
	_check(net.lines.size() >= 4, "só %d linhas" % net.lines.size())
	for l in net.lines:
		_check(l.stops.size() >= 2, "a linha %s só tem %d pontos" % [l.id, l.stops.size()])
		_check(l.length > 800.0, "a linha %s tem só %.0f m" % [l.id, l.length])
		for i in l.path.size():
			var a := l.path[i]
			_check(a.open, "a linha %s passa pela faixa fechada %d" % [l.id, a.id])
			if i + 1 < l.path.size() or l.loop:
				var b := l.path[(i + 1) % l.path.size()]
				_check(a.next.has(b) or LanePath.abreast(b).any(func(x: RoadNetwork.Lane) -> bool: return a.next.has(x)),
					"na linha %s não se vai da faixa %d para a %d" % [l.id, a.id, b.id])
		for i in l.marks.size() if l.loop else l.marks.size() - 1:
			var gap := l.ahead(l.marks[i], l.marks[(i + 1) % l.marks.size()])
			_check(gap > 40.0, "linha %s: do ponto %d ao seguinte são %.0f m" % [l.id, i, gap])
	var shapes := net.half
	for st in net.stops:
		_check(not st.lines.is_empty(), "nenhuma linha para no ponto %d" % st.id)
		var c := st.lane.at(st.door - net.front_door) + st.lane.dir.cross(Vector3.UP) * st.pull
		var xf := Transform3D(Basis(Vector3.UP, CityLayout.yaw_from_dir(st.lane.dir)), c)
		for car in world.fleet.parked_near(c, 16.0):
			_check(not Fleet.touching(xf, shapes, car.at, car.half, 0.4), "ponto %d: carro parado na baia, em %s" % [st.id, car.at.origin])
		var gap := (st.pos - c).dot(st.lane.dir.cross(Vector3.UP)) - net.half.x - BusNetwork.SET_BACK
		_check(absf(gap - BusNetwork.CURB_GAP) < 0.05, "ponto %d: o ônibus para a %.2f m do meio-fio" % [st.id, gap])
		_check(world.layout.surface_height(st.pos.x, st.pos.z) > 0.1, "ponto %d fora da calçada" % st.id)
		_check(st.door - net.front_door - net.half.z > 0.3 and st.door - net.front_door + net.half.z < st.lane.length - 0.5,
			"no ponto %d o ônibus para dentro do cruzamento (%.1f de %.1f m)" % [st.id, st.door, st.lane.length])
		for i in BusNetwork.SEATS.size():
			var s: Dictionary = world.layout.ambient_spots[st.first_spot + i]
			_check(int(s.stop) == st.id and (s.pos as Vector3).distance_to(st.pos) < BusBoarding.REACH - 0.5, "lugar %d do ponto %d" % [i, st.id])
			var at_door := ShopLayout.doorway_at(world.layout, s.pos, 1.2)
			_check(at_door.is_empty(), "ponto %d: espera na porta de uma loja" % st.id)


# ------------------------------------------------------------------ a volta inteira

## Cada linha, do começo ao fim, sem outros carros: segue o caminho, para em todos os pontos certo e não encosta em nada.
func _volta() -> void:
	var things := _things()
	for l in net.lines:
		if only_line == "" or l.id == only_line:
			await _drive_line(l, things)


## Tudo o que tem lugar fixo perto da pista: Vector2i → [[ponto, raio, nome], ...].
func _things() -> Dictionary:
	var out := {}
	var add := func(p: Vector3, kind: String) -> void:
		var k := Vector2i(floori(p.x / 16.0), floori(p.z / 16.0))
		if not out.has(k):
			out[k] = []
		(out[k] as Array).append([p, float(TRUNK[kind]), kind])
	for t: Dictionary in world.layout.trees:
		add.call(t.pos, "tree")
	for t: Dictionary in world.layout.lamps:
		add.call(t.pos, "lamp")
	for t: Dictionary in world.layout.props:
		if TRUNK.has(t.type):
			add.call(t.pos, t.type)
	return out


## A linha inteira, parando em todos os pontos: sem ninguém para subir ou descer, o motorista decidiria na sorte.
func _drive_line(l: BusNetwork.Line, things: Dictionary) -> void:
	session.crowd.enabled = false
	session.crowd.clear()
	traffic.enabled = false
	traffic.restart()
	traffic.set_physics_process(false)
	player.set_physics_process(false)
	var trip := BusTrip.new(traffic.buses, l, 0, 0.0)
	traffic.buses.trips.append(trip)
	var first := l.path[0]
	player.global_position = first.at(0.0) + Vector3(0, 40, 0)
	var car := traffic.spawn(BusNetwork.MODEL, first, net.half.z, trip)
	if not _check(car != null, "linha %s: o ônibus não surgiu" % l.id):
		return
	var t := 0.0
	var i := 0
	var touched := {}
	var over := {}
	var docks := 0
	var served := {}
	var worst_dock := 0.0
	var side_gap := Vector2(INF, 0.0)
	var was := BusTrip.Phase.ROAD
	var decided := false
	var gone := 0.0
	var before := car.position()
	while t < 1500.0:
		player.global_position = car.position() + Vector3(0, 40, 0)
		traffic.advance(STEP, 17.5)
		t += STEP
		i += 1
		if trip.car == null:
			break
		if trip._asked and not decided:
			trip._stops = true
		decided = trip._asked
		gone += car.position().distance_to(before)
		before = car.position()
		if trip.phase == BusTrip.Phase.OPENING and was == BusTrip.Phase.ROAD:
			docks += 1
			served[trip._next] = true
			var st := trip.stop()
			var door := car.transform() * Vector3(net.half.x, 0.0, -net.front_door)
			var off := absf(door.x * st.lane.dir.x + door.z * st.lane.dir.z - (st.lane.at(st.door) * st.lane.dir).dot(Vector3.ONE))
			worst_dock = maxf(worst_dock, off)
			var curb := (st.pos - car.position()).dot(st.lane.dir.cross(Vector3.UP)) - net.half.x - BusNetwork.SET_BACK
			side_gap = Vector2(minf(side_gap.x, curb), maxf(side_gap.y, curb))
		was = trip.phase
		if i % 6 == 0 and car.v > 0.2:
			_look_around(l, car, things, touched, over)
		if i % 1800 == 0:
			await get_tree().process_frame
		if l.loop and gone > l.length + 20.0:
			break
	_check(car.why != "" or trip.car == null or l.loop, "linha %s parou no caminho" % l.id)
	_check(gone > l.length * 0.97, "linha %s: andou %.0f de %.0f m em %.0f s (faixa %d, %s)" % [l.id, gone, l.length, t, car.lane.id, car.why])
	_check(served.size() == l.stops.size(), "linha %s: parou em %d de %d pontos" % [l.id, served.size(), l.stops.size()])
	_check(docks <= l.stops.size() + int(l.loop), "linha %s: %d paradas para %d pontos" % [l.id, docks, l.stops.size()])
	_check(worst_dock < 0.7, "linha %s: a porta ficou a %.2f m do lugar" % [l.id, worst_dock])
	_check(side_gap.x > 0.1 and side_gap.y < 0.75, "linha %s: encostou entre %.2f e %.2f m do meio-fio" % [l.id, side_gap.x, side_gap.y])
	_check(touched.is_empty(), "linha %s encostou em %d coisas:\n      %s" % [l.id, touched.size(), "\n      ".join(touched.values().slice(0, 14 if verbose else 6))])
	var deep := 0.0
	for k: int in over:
		deep = maxf(deep, over[k][0])
	_check(deep < 0.9, "linha %s: subiu %.2f m na calçada" % [l.id, deep])
	print("  linha %s: %.0f m em %.0f s (%.0f km/h), %d paradas, porta a até %.2f m do lugar, a %.2f–%.2f m do meio-fio, até %.2f m por cima da calçada" % [
		l.id, gone, t, gone / t * 3.6, docks, worst_dock, side_gap.x, side_gap.y, deep])
	if verbose:
		for k: int in over:
			print("      faixa %d: %.2f m em %s" % [k, over[k][0], over[k][1]])
	if trip.car != null:
		traffic.drop(car)
	traffic.buses.trips.erase(trip)
	traffic.set_physics_process(true)
	player.set_physics_process(true)


## Quem saiu da linha para contornar uma rua fechada e voltou adiante segue para o ponto que vem, não para o que perdeu.
func _contorno() -> void:
	traffic.enabled = false
	traffic.restart()
	for l in net.lines:
		var trip := BusTrip.new(traffic.buses, l, 0, 0.0)
		var car := traffic.spawn(BusNetwork.MODEL, l.path[0], net.half.z, trip)
		if not _check(car != null, "linha %s: o ônibus não surgiu" % l.id):
			continue
		var home := [car.lane, car.s]
		var away: RoadNetwork.Lane = null
		for k in traffic.net.lanes:
			if k.junction == null and not l.start.has(k.id):
				away = k
				break
		for back in [0.3, 0.55, 0.8]:
			car.lane = away
			_check(trip.think() == INF, "linha %s: fora dela, quer parar" % l.id)
			var spot := l.spot(l.length * float(back))
			car.lane = spot[0]
			car.s = float(spot[1])
			trip.think()
			var door := trip.at + net.front_door
			var want := -1
			for i in range(l.marks.size() - 1, -1, -1):
				if l.marks[i] - door > 9.0:
					want = i
			if want < 0 and l.loop:
				want = 0
			_check(trip._next == want, "linha %s: de volta a %.0f m do começo, segue para o ponto %d, e não o %d" % [l.id, trip.at, trip._next, want])
		car.lane = home[0]
		car.s = home[1]
		traffic.drop(car)


## Encosta em algum carro parado, poste ou árvore? E quanto as pontas passam por cima da calçada?
func _look_around(l: BusNetwork.Line, car: TrafficCar, things: Dictionary, touched: Dictionary, over: Dictionary) -> void:
	var xf := car.transform()
	var p := xf.origin
	for o in world.fleet.parked_near(p, 14.0):
		if Fleet.touching(xf, net.half, o.at, o.half, -0.06) and not touched.has(o):
			touched[o] = "carro parado em %s (faixa %d, s %.1f, lado %.2f/%.2f)" % [o.at.origin, car.lane.id, car.s, car.side, car.tail]
	var inv := xf.affine_inverse()
	for x in range(floori(p.x / 16.0) - 1, floori(p.x / 16.0) + 2):
		for z in range(floori(p.z / 16.0) - 1, floori(p.z / 16.0) + 2):
			for th: Array in things.get(Vector2i(x, z), []):
				var q: Vector3 = inv * (th[0] as Vector3)
				if absf(q.y) > 2.0:
					continue                     # embaixo do elevado, ou em cima do túnel
				if absf(q.x) < net.half.x + float(th[1]) and absf(q.z) < net.half.z + float(th[1]) and not touched.has(th[0]):
					touched[th[0]] = "%s em %s (faixa %d, s %.1f)" % [th[2], th[0], car.lane.id, car.s]
	for cx: float in [-1.0, 1.0]:
		for cz: float in [-1.0, 1.0]:
			var out := 0.0
			while out < 2.0:
				var q := xf * Vector3(cx * (net.half.x - out), 0.0, cz * net.half.z)
				if world.layout.is_road(q) or not world.layout.bounds.grow(-2.0).has_point(Vector2(q.x, q.z)):
					break
				out += 0.05
			if out > float(over.get(car.lane.id, [0.0])[0]):
				over[car.lane.id] = [out, xf * Vector3(cx * net.half.x, 0.0, cz * net.half.z)]


# ------------------------------------------------------------------ uma parada

## Rua sem outros carros nem gente de passagem, com Ventura na calçada do ponto.
func _stage(st: BusNetwork.Stop, from: float = 9.0) -> void:
	traffic.enabled = false
	traffic.restart()
	session.crowd.clear()
	session.crowd.enabled = false
	var along := st.lane.dir
	var p := st.pos + along * from
	player.teleport(Vector3(p.x, world.layout.surface_height(p.x, p.z) + 0.05, p.z), CityLayout.yaw_from_dir(-along))
	await _seconds(0.4)


## Um ônibus da linha chegando ao ponto, a `before` metros dele.
func _bring(l: BusNetwork.Line, st: BusNetwork.Stop, before: float) -> TrafficCar:
	var at := st.door - net.front_door - before
	var trip := BusTrip.new(traffic.buses, l, 0, fposmod(float(l.start[st.lane.id]) + at, l.length))
	traffic.buses.trips.append(trip)
	return traffic.spawn(BusNetwork.MODEL, st.lane, at, trip)


## Alguém esperando no lugar `i` do ponto, para a linha `l`.
func _wait_there(st: BusNetwork.Stop, i: int, l: BusNetwork.Line) -> NPC:
	var spot: Dictionary = world.layout.ambient_spots[st.first_spot + i]
	var n := session.crowd.borrow(session.crowd.appearance_of_row(i * 7), String(spot.district))
	n.person_seed = st.lines.size() * (100 + i) + st.lines.find(l)
	n.place(spot.pos, float(spot.yaw), false)
	n.set_pose(String(spot.pose))
	session.crowd.claim_spot(st.first_spot + i, n)
	return n


## Quem espera aquela linha sobe, um de cada vez, sem sumir antes de entrar; quem chegou desce e segue pela calçada; quem
## espera outra linha fica; o ônibus só anda de portas fechadas e volta para a faixa.
func _parada() -> void:
	for shelter: Vector3 in [ARCOS, SEAFRONT, TERMINAL]:
		var st := net.stop_near(shelter, 15.0)
		var id := st.id
		await _stage(st)
		var l := st.lines[0]
		var who: Array[NPC] = []
		for i in [0, 1, 3]:
			who.append(_wait_there(st, i, l))
		var other: NPC = _wait_there(st, 4, st.lines[1]) if st.lines.size() > 1 else null
		var car := _bring(l, st, 34.0)
		if not _check(car != null, "ponto %d: não surgiu o ônibus" % id):
			continue
		var trip := car.trip
		var seen := {}                          # NPC → último lugar em que apareceu
		var gone: Array[Vector3] = []           # onde cada um sumiu, no ônibus
		var out: Array[NPC] = []
		var boarding: BusBoarding = null
		var opened := false
		var t := 0.0
		var t_open := -1.0
		var t_shut := -1.0
		var close := INF
		var near := ""
		while t < 75.0 and (t_shut < 0.0 or t < t_shut + 9.0):
			await get_tree().physics_frame
			t += STEP
			if trip._boarding != null and boarding == null:
				boarding = trip._boarding
				boarding._coming = [{"row": 5}, {"row": 30}]
			if trip.phase == BusTrip.Phase.OPEN and t_open < 0.0:
				t_open = t
				opened = true
				var door := car.transform() * Vector3(net.half.x, 0.0, -net.front_door)
				_check(door.distance_to(Vector3(st.lane.at(st.door).x, 0.0, st.lane.at(st.door).z)) < st.pull + net.half.x + 0.7, "a porta não ficou no ponto")
			if opened and trip.phase == BusTrip.Phase.ROAD and t_shut < 0.0:
				t_shut = t
			if car.v > 0.05 and car.body.open > 0.0:
				_fail("andou de porta aberta (%.2f)" % car.body.open)
			var inv := car.transform().affine_inverse()
			for n: NPC in session.crowd.guests + session.crowd.active + who:
				if not n.visible:
					if seen.has(n):
						gone.append(inv * (seen[n] as Vector3))
						seen.erase(n)
					continue
				if seen.has(n):
					var jump: float = (seen[n] as Vector3).distance_to(n.global_position)
					if jump > 0.12:
						_fail("%s pulou %.2f m em %s" % [n, jump, n.global_position])
				elif not who.has(n) and n != other:
					out.append(n)
					var at := inv * n.global_position
					_check(absf(at.x) < 0.6 and absf(at.z + net.mid_door) < 0.8, "surgiu fora do ônibus: %s" % at)
				seen[n] = n.global_position
			for a: NPC in (seen if t_shut < 0.0 else {}):
				for b: NPC in seen:
					if a != b and a.global_position.y < 0.3 and b.global_position.y < 0.3 and a.global_position.distance_to(b.global_position) < close:
						close = a.global_position.distance_to(b.global_position)
						near = "%s e %s aos %.1f s" % [inv * a.global_position, inv * b.global_position, t]
		_check(opened, "ponto %d: não abriu as portas (%s, falta %.1f m)" % [id, car.why, trip.gap()])
		_check(gone.size() == 3, "ponto %d: subiram %d de 3" % [id, gone.size()])
		for p in gone:
			_check(absf(p.x) < 0.6 and p.y > 0.8 and p.z < -net.front_door + 2.4 and p.z > -net.front_door - 0.5, "sumiu fora do corredor: %s" % p)
		_check(out.size() == 2, "ponto %d: desceram %d de 2" % [id, out.size()])
		for n in out:
			_check(n.visible and n.busy_by == null and absf(n.global_position.y - 0.16) < 0.12, "quem desceu não seguiu pela calçada (%s, %s)" % [n.global_position, n.busy_by])
			_check(n.is_walking(), "quem desceu ficou parado")
		if other != null:
			_check(other.visible and other.busy_by == null and trip.line == l, "quem esperava outra linha não ficou no ponto")
		_check(t_shut > 0.0 and absf(car.side) < 0.35 and car.v > 2.0, "não voltou para a faixa (lado %.2f, %.1f m/s, %s)" % [car.side, car.v, car.why])
		_check(close > 0.3, "ponto %d: duas pessoas a %.2f m uma da outra (%s)" % [id, close, near])
		print("  ponto %d, linha %s: portas abertas dos %.0f aos %.0f s; %d subiram e %d desceram, a mais de %.2f m uns dos outros" % [id, l.id, t_open, t_shut, gone.size(),
			out.size(), close])


## Ele fecha as portas com a viatura chegando pela faixa, ou já ao lado: espera ela passar, sem encostar nela, e sai logo
## depois. Com ela parada atrás, ou ainda longe, não espera.
func _saida() -> void:
	var patrol := session.entities.vehicle(GameSession.SHIFT_CAR)
	var bot := DriveBot.new(session.driving)
	bot.cruise = 8.0
	for shelter: Vector3 in [TERMINAL, SEAFRONT]:
		var st := net.stop_near(shelter, 15.0)
		var l := st.lane
		await _stage(st)
		for back: float in [-9.0, 0.0, 6.0, 14.0, 40.0, INF]:          # do para-choque dela à traseira dele, ao fechar (m)
			var parked := is_inf(back)
			var from := st.door - net.front_door - net.half.z - patrol.dims.z * 0.5 - (3.0 if parked else back)
			if from < 4.0:
				continue                         # a rua não é tão comprida
			traffic.restart()
			var c := _bring(st.lines[0], st, 12.0)
			if not _check(c != null, "ponto %d: não surgiu o ônibus" % st.id):
				continue
			var trip := c.trip as BusTrip
			trip._asked = true
			trip._stops = true
			trip._boarding = BusBoarding.new(traffic.buses, trip, st)
			c.stand(st.door - net.front_door, st.pull, 0.0, 0.0)
			await _until(func() -> bool: return trip.phase == BusTrip.Phase.OPEN, 5.0)
			# a viatura vem por onde cabe: a 90 cm dele
			var beside := l.dir.cross(Vector3.UP) * (st.pull - c.half.x - patrol.mover.half.x - 0.9)
			var path := PackedVector3Array()
			var s := from if parked else maxf(from - 16.0, 3.0)
			while s < l.length + 50.0:                # e segue em frente, para além do cruzamento
				path.append(l.at(minf(s, l.length)) + l.end_dir * maxf(s - l.length, 0.0) + beside)
				s += 1.5
			patrol.repair()
			patrol.set_present(true)
			patrol.place(path[0] + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.heading(from)))
			session.driving.start_at_wheel(patrol, 0.0)
			bot.follow(path)
			var t := 0.0
			while t < 8.0 and (patrol.global_position - l.at(from)).dot(l.dir) < 0.0 and not parked:
				trip._t = 1.0
				await get_tree().physics_frame
				t += STEP
				bot.tick(STEP)
			trip._t = BusTrip.LONGEST + 1.0
			var what := "ponto %d, viatura %s" % [st.id, "parada atrás" if parked else "a %.0f m" % back]
			var out := -1.0                          # quando ele saiu, e quando ela acabou de passar
			var gone := 0.0
			var close := INF
			var loose := false
			t = 0.0
			while t < 14.0 and (out < 0.0 or t < out + 4.0):
				await get_tree().physics_frame
				t += STEP
				if not parked:
					bot.tick(STEP)
				loose = loose or c.loose
				var at := c.mover.local(patrol.global_position)
				if absf(at.y) < c.half.y + patrol.mover.half.y:
					close = minf(close, absf(at.x) - c.half.x - patrol.mover.half.x)
					gone = t
				if trip.phase == BusTrip.Phase.ROAD and out < 0.0:
					out = t
			_check(not loose and patrol.condition == 100.0 and close > 0.7, "%s: passou a %.2f m do ônibus%s" % [what, close, ", que ela empurrou" if loose else ""])
			_check(out > 0.0 and out < (1.2 if parked or back > 30.0 else maxf(gone, 1.2)), "%s: ele saiu em %.1f s, ela passou em %.1f s" % [what, out, gone])
			_check(c.v > 1.0 and (c.lane != l or absf(c.side) < maxf(st.pull * 0.8, 0.5)),
				"%s: ele não foi embora (%.1f m/s, lado %.2f, %s)" % [what, c.v, c.side, c.why])
			session.driving.abandon()


# ------------------------------------------------------------------ moradores da agenda

## [morador, hora em que embarca, hora em que volta] de quem usa um ponto de que Ventura está perto.
func _traveler(skip: int = 0) -> Array:
	var c := world.layout.citizens
	for p: Dictionary in c.people:
		for i in range(1, (p.plan as Array).size()):
			var seg: Array = p.plan[i]
			if c.is_away(seg) and float(seg[0]) > 6.5 and float(seg[0]) < 13.0 and float(seg[1]) < 21.0:
				var before: Array = p.plan[i - 1]
				if int(before[2]) == Citizens.EM and float(before[1]) - float(before[0]) > 0.5:
					skip -= 1
					if skip < 0:
						return [p, float(seg[0]), float(seg[1]), net.stops[int(c.places[int(seg[3])].stop)]]
	return []


func _watch_from(st: BusNetwork.Stop, away: bool = false) -> void:
	var to := st.pos + Vector3(0, 1.2, 0)
	var from := st.pos + st.lane.dir * 11.0 + Vector3(0, 2.2, 0)
	session.camera_rig.set_shot(from, to if not away else from * 2.0 - to, 0.0, true, 60.0)


## O morador que vai trabalhar fora espera no ponto, não some à vista quando o ônibus atrasa, sobe no que chega e não
## reaparece.
func _agenda() -> void:
	for k in 2:
		var tr := _traveler(k * 9)
		if not _check(not tr.is_empty(), "nenhum morador vai de ônibus"):
			return
		var p: Dictionary = tr[0]
		var cid := int(p.id)
		var st: BusNetwork.Stop = tr[3]
		var routine := session.crowd.routine
		world.time_of_day.set_hour(float(tr[1]) - 0.2)
		await _stage(st, 20.0)
		_watch_from(st, true)
		session.crowd.enabled = true
		await _until(func() -> bool: return routine.agents.has(cid), 6.0)
		_watch_from(st)
		if not _check(routine.agents.has(cid) and routine.stop_of(cid) == st.id, "morador %d não estava no ponto %d às %.1f h" % [cid, st.id, float(tr[1]) - 0.2]):
			continue
		var n := routine.agent_npc(cid)
		world.time_of_day.set_hour(float(tr[1]) + 0.6)
		await _seconds(6.0)
		_check(routine.agent_npc(cid) == n and n.visible and n.global_position.distance_to(st.pos) < 4.0, "o morador %d sumiu do ponto à vista de todos" % cid)
		var l := st.lines[absi(n.person_seed) % st.lines.size()]
		var car := _bring(l, st, 34.0)
		await _until(func() -> bool: return not routine.agents.has(cid) or car == null, 40.0)
		_check(not routine.agents.has(cid) and routine.goal_of(cid) < 0, "o morador %d não subiu no %s (%s)" % [cid, l.id, car.why if car != null else "sem ônibus"])
		world.time_of_day.set_hour(float(tr[1]) - 0.1)
		await _seconds(4.0)
		_check(not routine.agents.has(cid), "o morador %d reapareceu no ponto depois de embarcar" % cid)


## Na volta do trabalho, desce do ônibus à vista de Ventura e vai para casa a pé.
func _regresso() -> void:
	var tr := _traveler(3)
	var p: Dictionary = tr[0]
	var cid := int(p.id)
	var st: BusNetwork.Stop = tr[3]
	var routine := session.crowd.routine
	world.time_of_day.set_hour(float(tr[2]) - 0.3)
	await _stage(st)
	_watch_from(st)
	session.crowd.enabled = true
	await _seconds(2.5)
	_check(not routine.agents.has(cid), "o morador %d já estava na rua antes da hora" % cid)
	world.time_of_day.set_hour(float(tr[2]) + 0.05)
	await _seconds(1.2)
	_check(not routine.agents.has(cid), "o morador %d surgiu no ponto à vista de Ventura" % cid)
	var car := _bring(st.lines[0], st, 34.0)
	await _until(func() -> bool: return car == null or car.trip.phase == BusTrip.Phase.OPEN, 25.0)
	await _until(func() -> bool: return routine.agents.has(cid) and routine.agent_npc(cid).busy_by == null, 25.0)
	if not _check(routine.agents.has(cid), "o morador %d não desceu do ônibus" % cid):
		return
	var n := routine.agent_npc(cid)
	await _seconds(2.0)
	_check(n.is_walking() and absf(n.global_position.y - 0.16) < 0.15, "quem voltou não seguiu a pé (%s)" % n.global_position)
	var place: Dictionary = world.layout.citizens.places[routine.goal_of(cid)]
	_check(place.hidden and int(place.stop) < 0, "quem voltou não vai para casa (%s)" % place.kind)


# ------------------------------------------------------------------ quantos rodam

func _escala() -> void:
	var buses := traffic.buses
	traffic.set_physics_process(false)
	for hour: float in [12.0, 23.5, 7.0]:
		traffic.enabled = false
		traffic.restart()
		for i in 240:
			buses.tick(0.5, hour)
		var night := hour > 22.0
		for l in net.lines:
			var on := buses.trips.filter(func(t: BusTrip) -> bool: return t.line == l)
			var want := l.count.y if night else l.count.x
			_check(on.size() == want, "às %.0f h rodam %d ônibus na linha %s, e não %d" % [hour, on.size(), l.id, want])
			var ats := on.map(func(t: BusTrip) -> float: return t.at)
			ats.sort()
			for i in ats.size():
				var gap := fposmod(float(ats[(i + 1) % ats.size()]) - float(ats[i]), l.length) if ats.size() > 1 else l.length
				_check(gap > l.length / want * 0.2, "linha %s às %.0f h: dois ônibus a %.0f m um do outro" % [l.id, hour, gap])
			var plates := {}
			for t: BusTrip in on:
				plates[t.plate()] = true
				_check(t.plate() % BusService.SIGN_ROWS % net.lines.size() == l.index, "o letreiro do ônibus %d da linha %s é de outra linha" % [t.number, l.id])
			_check(plates.size() == on.size(), "linha %s com número de carro repetido" % l.id)
	traffic.set_physics_process(true)


## Batem no ônibus com gente nos degraus: as portas fecham e todos continuam na calçada, livres.
func _acidente() -> void:
	var st := net.stop_near(ARCOS, 15.0)
	await _stage(st)
	var l := st.lines[0]
	var who: Array[NPC] = [_wait_there(st, 0, l), _wait_there(st, 3, l), _wait_there(st, 4, l)]
	var car := _bring(l, st, 30.0)
	if not _check(car != null, "não surgiu o ônibus"):
		return
	await _until(func() -> bool: return car.trip._boarding != null and car.trip._boarding._up.any(func(r: BusBoarding.Rider) -> bool: return r.i > BusBoarding.DOOR), 30.0)
	_check(car.trip.phase == BusTrip.Phase.OPEN, "ninguém chegou aos degraus")
	world.fleet.wake(car.body)
	for i in 4:
		await get_tree().physics_frame
	_check(car.loose and car.body.open == 0.0 and car.trip.phase == BusTrip.Phase.ROAD, "as portas ficaram abertas depois da batida")
	var left := who.filter(func(n: NPC) -> bool: return n.visible)
	_check(left.size() >= 2, "sobraram só %d pessoas" % left.size())
	for n: NPC in left:
		_check(n.busy_by == null and n.global_position.y < 0.3 and n.global_position.y > 0.05, "alguém ficou preso no ônibus (%s)" % n.global_position)
