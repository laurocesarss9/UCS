extends "res://tests/game_test.gd"
## Teste da viatura de apoio e da ambulância (SupportUnit, ServiceTrip, Weaver): surgem longe da vista, atravessam o
## trânsito sem raspar em ninguém, encostam, alguém desce, e depois vão embora como um carro qualquer.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/support_test.tscn [-- _chega _leva ...]

const CASES := ["_chega", "_leva", "_ambulancia", "_esquerda", "_sem_volta", "_vermelho", "_na_fila", "_bloqueada",
	"_abalroada", "_recomeca"]
const STEP := 1.0 / 60.0
const AVENUE := Vector3(-60.0, 0.0, -141.0)        # calçada da Avenida Central
const STREET := Vector3(-80.0, 0.0, 32.0)          # calçada da Rua das Amendoeiras, mão única
const LIMIT := 75.0                                # em quanto tempo tem de chegar (s)

var traffic: Traffic
var unit: SupportUnit
var touched: Array[String] = []        # em quem raspou
var off_road: Array[String] = []
var fastest := 0.0
var loud := 0.0                        # segundos com a sirene
var on_red := 0                        # cruzamentos que passou no vermelho


func _ready() -> void:
	tag = "apoio"
	var only: Array = Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a.begins_with("_"))
	if not await _start_shift(17.5):
		return
	traffic = session.traffic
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
	unit = null
	traffic.enabled = true
	traffic.restart()
	await _seconds(0.3)


# ------------------------------------------------------------------ gestos

## Ventura a pé em `at`, com a rua cheia, e a viatura pedida.
func _call(at: Vector3, kind: String = "viatura", busy: bool = true) -> bool:
	at.y = world.layout.surface_height(at.x, at.z)
	player.teleport(at, 0.0)
	traffic.enabled = busy
	await _seconds(2.0)
	unit = SupportUnit.new()
	world.entities_root.add_child(unit)
	unit.delay = 0.0
	return _check(unit.request(world.layout, session.crowd, at, kind), "não há rua para a %s em %s" % [kind, at])


func _car() -> TrafficCar:
	return unit.trip.car if unit != null and is_instance_valid(unit) and unit.trip != null else null


func _set_out() -> bool:
	await _until(func() -> bool: return unit.phase == SupportUnit.Phase.COMING, 12.0)
	touched.clear()
	off_road.clear()
	fastest = 0.0
	loud = 0.0
	on_red = 0
	return _check(unit.phase == SupportUnit.Phase.COMING and unit.vehicle != null, "a viatura não apareceu na rua")


## Acompanha a viagem até ela parar. Devolve quanto demorou.
func _ride(limit: float = LIMIT) -> float:
	var t := 0.0
	var steps := 0
	var was: RoadNetwork.Lane = null
	while t < limit and unit.phase == SupportUnit.Phase.COMING:
		await get_tree().physics_frame
		t += STEP
		steps += 1
		var c := _car()
		if c == null:
			break
		_look_at(c, steps)
		if c.lane != was:
			was = c.lane
			if was.junction != null and was.junction.lights and traffic.plan.aspect(was.junction, was.group) == SignalPlan.Aspect.RED:
				on_red += 1
	return t


func _look_at(c: TrafficCar, steps: int) -> void:
	fastest = maxf(fastest, c.v)
	if unit.vehicle.siren == Vehicle.Siren.SOUND:
		loud += STEP
	if steps % 6 != 0 or c.loose:
		return
	var at := c.position()
	if c.lane.edge == 0 and not world.layout.is_carriageway(at.x, at.z) and off_road.size() < 5:
		off_road.append("%s, na faixa %d" % [at.round(), c.lane.id])
	for o in traffic.cars:
		if o != c and o.position().distance_squared_to(at) < 200.0 and Fleet.touching(c.transform(), c.body.half, o.transform(), o.body.half, -0.08) \
				and touched.size() < 5:
			touched.append("carro %d (%s, %.1f m/s, %s) na faixa %d, em %s" % [o.number, o.kind, o.v, o.why, o.lane.id, at.round()])


func _clean_ride(what: String) -> void:
	_check(touched.is_empty(), "%s raspou em alguém: %s" % [what, str(touched)])
	_check(off_road.is_empty(), "%s saiu da pista: %s" % [what, str(off_road)])


func _standing() -> int:
	return int(GameState.reputation.get("corporacao", 0))


## Alguém para levar, ao lado de Ventura.
func _someone() -> NPC:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var n := session.crowd.borrow(Appearance.random(rng, "princesa"), "princesa")
	var p := unit.meeting_point() + unit._side * 0.4 + unit._dir * 2.0
	p.y = world.layout.surface_height(p.x, p.z)
	n.place(p, 0.0)
	n.busy_by = self
	return n


# ------------------------------------------------------------------ casos

## Surge longe da vista, vem de sirene, cala perto do lugar, encosta, e o policial desce e espera na calçada.
func _chega() -> void:
	for at: Vector3 in [AVENUE, STREET]:
		if not await _call(at):
			continue
		_check(is_inf(unit.distance_left()) and unit.vehicle == null, "a viatura já estava na rua antes da hora")
		if not await _set_out():
			continue
		var born := unit.vehicle.global_position.distance_to(player.global_position)
		var far := unit.distance_left()
		_check(born > Traffic.NEAR_SPAWN - 1.0 and not traffic.sees(_car()), "surgiu à vista, a %.0f m" % born)
		_check(far > ServiceTrip.RUN_MIN and far < ServiceTrip.RUN_MAX + 1.0, "a viagem tem %.0f m" % far)
		var t := await _ride()
		print("  %s: %.0f m em %.0f s, até %.0f km/h, sirene %.0f s, %d no vermelho" % [unit.street, far, t, fastest * 3.6, loud, on_red])
		if not _check(unit.phase == SupportUnit.Phase.ON_SCENE, "não chegou em %.0f s: faltam %.0f m (%s)" % [t, unit.distance_left(), _car().why if _car() != null else "sumiu"]):
			continue
		_clean_ride("a viatura")
		_check(loud > 1.0 and unit.vehicle.siren == Vehicle.Siren.LIGHTS, "não veio de sirene, ou não a calou ao chegar")
		_check(fastest > 9.0, "veio a passo: %.0f km/h" % (fastest * 3.6))
		var meet := unit.meeting_point()
		_check(not world.layout.is_carriageway(meet.x, meet.z), "o policial espera no meio da rua, em %s" % meet)
		_check(meet.distance_to(at) < 60.0, "parou a %.0f m de quem chamou" % meet.distance_to(at))
		_check(unit.vehicle.is_parked() and absf(_car().side - unit._pull) < ServiceTrip.ASKEW + 0.1, "não encostou direito (%.1f m, queria %.1f)" % [_car().side, unit._pull])
		_check(unit.officer != null and not unit.vehicle.manned, "ninguém desceu")
		var ready := [false]
		unit.ready_to_receive.connect(func() -> void: ready[0] = true)
		await _until(func() -> bool: return ready[0], 14.0)
		_check(ready[0] and unit.officer.global_position.distance_to(meet) < 1.0, "o policial não chegou à calçada (%.1f m)" % unit.officer.global_position.distance_to(meet))
		await _clean()


## Leva a pessoa, sai sem sirene e, longe dali, vira um carro como os outros.
func _leva() -> void:
	if not await _call(AVENUE) or not await _set_out():
		return
	await _ride()
	if not _check(unit.phase == SupportUnit.Phase.ON_SCENE, "a viatura não chegou"):
		return
	await _until(func() -> bool: return unit._walk_i >= unit._officer_path.size(), 14.0)
	var n := _someone()
	var gone := [null, false]
	unit.handed_over.connect(func(who: NPC) -> void: gone[0] = who)
	unit.left.connect(func() -> void: gone[1] = true)
	var car := _car()
	var at := car.position()
	unit.take(n)
	await _until(func() -> bool: return gone[0] != null, 14.0)
	_check(gone[0] == n and n.ride == unit.vehicle, "a pessoa não entrou na viatura")
	await _until(func() -> bool: return unit.phase == SupportUnit.Phase.LEAVING, 12.0)
	_check(n.visible and n.seating.is_settled() and unit.vehicle.to_local(n.global_position).length() < 1.6, "a pessoa não foi no banco de trás")
	var who := n.person_seed
	_check(unit.phase == SupportUnit.Phase.LEAVING and unit.vehicle.manned and unit.vehicle.siren == Vehicle.Siren.OFF, "não saiu, ou saiu de sirene")
	await _until(func() -> bool: return gone[1], SupportUnit.LINGER + 5.0)
	var way := car.position().distance_to(at)
	var held := way > SupportUnit.GONE_AT * 0.4 and car.why != ""       # no sinal ou na fila: basta ter saído dali (LINGER)
	_check(gone[1] and (way > SupportUnit.GONE_AT - 1.0 or held), "não foi embora (%.0f m, %.1f m/s, '%s')" % [way, car.v, car.why])
	_check(_is_gone(n, who) and n.seating == null, "a pessoa ficou no carro")
	_check(car.trip == null and traffic.cars.has(car) and not car.is_urgent(), "não virou um carro do trânsito")
	await _until(func() -> bool: return not traffic.cars.has(car) or car.v > 2.0 or car.why != "", 8.0)
	_check(not traffic.cars.has(car) or car.v > 1.0 or car.why != "", "ficou parada na rua sem motivo (%.1f m/s, %s, espera %.1f s, a %.1f m do fim)" \
		% [car.v, "arranca" if car.a > 0.1 else "parada", car.waiting, car.to_line()])


## Quem desce vai até o paciente; com ele dentro, ela sai de sirene.
func _ambulancia() -> void:
	if not await _call(STREET, "ambulancia") or not await _set_out():
		return
	var there := player.global_position
	unit.attend = there
	var t := await _ride()
	print("  ambulância: %.0f s, até %.0f km/h" % [t, fastest * 3.6])
	if not _check(unit.phase == SupportUnit.Phase.ON_SCENE and unit.vehicle.kind == "ambulancia", "a ambulância não chegou"):
		return
	_clean_ride("a ambulância")
	await _until(func() -> bool: return unit._walk_i >= unit._officer_path.size(), 40.0)
	_check(unit.officer.global_position.distance_to(there) < 1.6, "o socorrista parou a %.1f m do paciente" % unit.officer.global_position.distance_to(there))
	unit.take(_someone())
	await _until(func() -> bool: return unit.phase == SupportUnit.Phase.LEAVING, 45.0)
	_check(unit.phase == SupportUnit.Phase.LEAVING and unit.vehicle.siren == Vehicle.Siren.SOUND and _car().is_urgent(), "não saiu de sirene")


## Rua de mão única: encosta do lado em que a pessoa está.
func _esquerda() -> void:
	var l: RoadNetwork.Lane = traffic.net.nearest(STREET).lane
	var right := Vector3(-l.dir.z, 0.0, l.dir.x)
	for side: float in [-1.0, 1.0]:
		var at := l.at(l.length * 0.5) + right * side * (RoadNetwork.width_of(l.road) * 0.5 + 1.6)
		if not await _call(at) or not await _set_out():
			continue
		_check(signf(unit._pull) == side, "vai encostar do outro lado da rua (%.1f)" % unit._pull)
		var t := await _ride()
		if _check(unit.phase == SupportUnit.Phase.ON_SCENE, "não chegou ao lado %.0f" % side):
			# com o lugar tomado por quem encostou para a sirene, para ao lado dele
			var c := _car()
			var taken := traffic.cars.any(func(o: TrafficCar) -> bool: return o != c and o.position().distance_to(unit.stop_point) < o.half.y + c.half.y)
			_check(c.side * side > 0.3 or taken, "lado %.0f: parou no meio da rua (%.1f m para o lado, em %.0f s, a %.1f m do lugar)" % [side, c.side, t,
				c.position().distance_to(unit.stop_point)])
			_check((unit.meeting_point() - l.at(l.length * 0.5)).dot(right) * side > 3.0, "o policial espera do outro lado")
			_clean_ride("a viatura")
		await _clean()


## Rua sem saída, onde o trânsito não entra: ela entra, atende e some no fim da rua, sem ficar atravessada.
func _sem_volta() -> void:
	var blind: Array = traffic.net.lanes.filter(func(l: RoadNetwork.Lane) -> bool: return l.blind and l.junction == null)
	if not _check(blind.size() >= 2, "só %d ruas sem saída" % blind.size()):
		return
	var l: RoadNetwork.Lane = blind[0]
	var at := l.at(l.length * 0.55) + Vector3(-l.dir.z, 0.0, l.dir.x) * (RoadNetwork.width_of(l.road) * 0.5 + 1.6)
	if not await _call(at) or not await _set_out():
		return
	_check(unit._lane == l, "não escolheu a rua da porta (%s em vez de %s)" % [unit.street, l.road.name])
	await _ride()
	if not _check(unit.phase == SupportUnit.Phase.ON_SCENE, "não chegou à rua sem saída"):
		return
	_clean_ride("a viatura")
	_check(traffic.cars.all(func(o: TrafficCar) -> bool: return o == _car() or not o.lane.blind), "outro carro entrou na rua sem saída")
	var car := _car()
	unit.dismiss()
	await _until(func() -> bool: return not is_instance_valid(unit), 40.0)
	_check(not is_instance_valid(unit), "não foi embora")
	await _seconds(3.0)
	_check(not traffic.cars.has(car) or world.layout.is_carriageway(car.position().x, car.position().z), "saiu da rua no fim dela")
	player.teleport(GameSession.SHIFT_START, PI)
	await _seconds(2.0)
	_check(not traffic.cars.has(car), "ficou esquecida no fim da rua")


## Sinal fechado: diminui, olha e passa, sem esperar o verde; quem vem pela outra rua dá a vez.
func _vermelho() -> void:
	var l: RoadNetwork.Lane = null
	for o: RoadNetwork.Lane in traffic.net.lanes:
		if o.open and o.junction == null and o.count > 1 and o.right == null and o.edge == 0 and o.to != null and o.to.lights and o.length > 80.0 \
				and o.next.any(func(t: RoadNetwork.Lane) -> bool: return t.turn == RoadNetwork.Turn.STRAIGHT and t.next[0].length > 60.0) \
				and (l == null or o.pts[0].distance_to(AVENUE) < l.pts[0].distance_to(AVENUE)):
			l = o
	if not _check(l != null, "nenhuma avenida serve"):
		return
	var ahead: RoadNetwork.Lane = l.next.filter(func(t: RoadNetwork.Lane) -> bool: return t.turn == RoadNetwork.Turn.STRAIGHT)[0].next[0]
	traffic.enabled = false
	player.teleport(l.at(l.length - 20.0) + Vector3(-l.dir.z, 0.0, l.dir.x) * 5.5, 0.0)
	await _seconds(0.4)
	traffic.restart()
	var t0 := -1.0
	for k in int(SignalPlan.CYCLE * 2.0):
		traffic.plan.time = k * 0.5
		if t0 < 0.0 and traffic.plan.red_left(l.to, l.group) > 14.0:
			t0 = k * 0.5
	if not _check(t0 >= 0.0, "o sinal nunca fecha por 14 s"):
		return
	traffic.plan.time = t0
	var trip := ServiceTrip.new("viatura", ahead, 45.0, 1.0)
	if not _check(trip._start(traffic, l, l.length - 50.0), "a viatura não surgiu"):
		return
	var c := trip.car
	for o in l.to.into:
		if o.group != l.group and o.length > 40.0:
			var x := traffic.spawn("sedan", o, o.length - 26.0)
			if x != null:
				x.v = 8.0
	var t := 0.0
	var at_line := 0.0
	var red := false
	touched.clear()
	unit = null
	while t < 14.0 and c.lane != ahead:
		await get_tree().physics_frame
		t += STEP
		if c.lane.junction != null:
			red = red or at_line == 0.0 and traffic.plan.aspect(l.to, l.group) == SignalPlan.Aspect.RED
			at_line = maxf(at_line, c.v)
		for o in traffic.cars:
			if o != c and Fleet.touching(c.transform(), c.body.half, o.transform(), o.body.half, -0.08):
				touched.append("%d a %.1f m/s" % [o.number, o.v])
	print("  furou o vermelho em %.1f s, a até %.0f km/h no cruzamento" % [t, at_line * 3.6])
	_check(red and t < 12.0, "esperou o verde (%.1f s, %s)" % [t, c.why])
	_check(at_line < RoadTrip.RUSH_CROSS + 2.0, "atravessou no vermelho a %.0f km/h" % (at_line * 3.6))
	_check(touched.is_empty(), "bateu no cruzamento: %s" % str(touched))
	traffic.drop(c)


## Fila parada na avenida: os carros abrem, e ela passa entre eles.
func _na_fila() -> void:
	var l: RoadNetwork.Lane = null
	for o: RoadNetwork.Lane in traffic.net.lanes:
		if o.open and o.junction == null and o.count == 2 and o.right == null and o.edge == 0 and o.length > 85.0 and o.to != null and o.to.lights \
				and (l == null or o.pts[0].distance_to(AVENUE) < l.pts[0].distance_to(AVENUE)):
			l = o
	traffic.enabled = false
	player.teleport(l.at(l.length * 0.5) + Vector3(-l.dir.z, 0.0, l.dir.x) * 6.0, 0.0)
	await _seconds(0.4)
	traffic.restart()
	var t0 := 0.0
	for k in int(SignalPlan.CYCLE * 2.0):
		traffic.plan.time = k * 0.5
		if traffic.plan.red_left(l.to, l.group) > 18.0:
			t0 = k * 0.5
			break
	traffic.plan.time = t0
	var row: Array[TrafficCar] = []
	for lane: RoadNetwork.Lane in [l.left, l]:
		for k in 3:
			var o := traffic.spawn("sedan" if k != 1 else "suv", lane, lane.length - 3.0 - k * 24.0)
			if o != null:
				o.v = 0.0
				o.s = lane.length - 2.8 - k * 7.0
				o.settle()
				row.append(o)
	if not _check(row.size() == 6, "só %d carros na fila" % row.size()):
		return
	await _seconds(0.2)
	var goal: RoadNetwork.Lane = null
	for q in l.next:
		if q.turn == RoadNetwork.Turn.STRAIGHT:
			goal = q.next[0]
	if not _check(goal != null, "a avenida não continua"):
		return
	var trip := ServiceTrip.new("viatura", goal, minf(40.0, goal.length * 0.6), 1.0)
	if not _check(trip._start(traffic, l, l.length - 70.0), "a viatura não surgiu"):
		return
	var c := trip.car
	var t := 0.0
	touched.clear()
	while t < 25.0 and c.lane != goal:
		await get_tree().physics_frame
		t += STEP
		for o in traffic.cars:
			if o != c and Fleet.touching(c.transform(), c.body.half, o.transform(), o.body.half, -0.08) and touched.size() < 4:
				touched.append("%d a %.1f m/s, lado %.1f; ela %.1f" % [o.number, o.v, o.side, c.side])
	print("  passou pela fila em %.1f s" % t)
	_check(t < 20.0, "ficou presa na fila (%.1f s, %s)" % [t, c.why])
	_check(touched.is_empty(), "raspou na fila: %s" % str(touched))
	_check(row.all(func(o: TrafficCar) -> bool: return not o.loose), "alguém da fila levou uma batida")
	traffic.drop(c)


## A viatura de Ventura atravessada na rua: ela para antes, e o policial vai a pé.
func _bloqueada() -> void:
	var l: RoadNetwork.Lane = traffic.net.nearest(STREET).lane
	if not await _call(l.at(l.length * 0.5) + Vector3(-l.dir.z, 0.0, l.dir.x) * 6.0, "viatura", false):
		return
	var car := session.entities.vehicle(GameSession.SHIFT_CAR)
	car.set_present(true)
	car.place(unit._lane.at(unit._at - 17.0) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(unit._lane.dir) + PI * 0.5)
	car.park()
	if not await _set_out():
		return
	var t := await _ride(60.0)
	_check(unit.phase == SupportUnit.Phase.ON_SCENE, "ficou presa atrás da rua fechada (%.0f s, faltam %.0f m)" % [t, unit.distance_left()])
	_check(car.condition > 99.0, "bateu na viatura atravessada")
	if unit.phase == SupportUnit.Phase.ON_SCENE:
		var gap := unit.vehicle.global_position.distance_to(car.global_position)
		_check(gap > 3.5 and gap < ServiceTrip.WALKABLE, "parou a %.0f m do bloqueio" % gap)
		_check(not world.layout.is_carriageway(unit.meeting_point().x, unit.meeting_point().z), "o policial espera no meio da rua")
	car.reset()


## Ventura bate nela: quem está dentro reclama, a corporação cobra uma vez só, e ela segue viagem.
func _abalroada() -> void:
	for kind: String in ["viatura", "ambulancia"]:
		if not await _call(STREET, kind, false) or not await _set_out():
			continue
		await _until(func() -> bool: return unit.distance_left() < 45.0, 40.0)
		var c := _car()
		var car := session.entities.vehicle(GameSession.SHIFT_CAR)
		car.repair()
		car.set_present(true)
		player.global_position = car.door_point(0) + Vector3(0, 0.05, 0)       # sem teletransporte: ele recomeçaria o trânsito
		player.reset_physics_interpolation()
		await _seconds(0.3)
		session.driving.enter(car)
		await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 5.0)
		if not _check(session.driving.phase == Driving.Phase.DRIVING and unit.phase == SupportUnit.Phase.COMING, "a cena não montou (%s)" % kind):
			session.driving.abandon()
			continue
		var before := _standing()
		var noted := police.last_outcome
		car.place(c.position() - c.forward() * 9.0 + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(c.forward()))
		car.release()
		car.start_moving(c.forward() * (c.v + 6.0))
		await _until(func() -> bool: return police.last_outcome != noted, 4.0)
		_check(police.last_outcome == "bateu_" + kind, "a batida não contou (%s)" % police.last_outcome)
		_check(police.road.crash == null, "um motorista civil desceu da %s" % kind)
		var after := _standing()
		_check(after < before, "a corporação não cobrou")
		police.road.on_car_struck(c, car, 5.0)
		_check(_standing() == after, "cobrou duas vezes a mesma batida")
		session.driving.autopilot = {"brake": 1.0}
		await _until(func() -> bool: return unit.phase == SupportUnit.Phase.ON_SCENE, 60.0)
		_check(unit.phase == SupportUnit.Phase.ON_SCENE, "a %s não chegou depois da batida (faltam %.0f m, %s)" % [kind, unit.distance_left(), _car().why if _car() != null else "sumiu"])
		session.driving.autopilot = {}
		session.driving.abandon()
		car.reset()
		await _clean()


## O trânsito recomeça com ela a caminho: vem outra. Dispensada no caminho, segue como um carro qualquer.
func _recomeca() -> void:
	if not await _call(AVENUE) or not await _set_out():
		return
	await _seconds(2.0)
	traffic.restart()
	await _seconds(0.2)
	_check(unit.phase == SupportUnit.Phase.WAITING, "não percebeu que a viatura sumiu")
	if not await _set_out():
		return
	await _seconds(2.0)
	var car := _car()
	unit.dismiss()
	_check(unit.phase == SupportUnit.Phase.LEAVING and unit.vehicle.siren == Vehicle.Siren.OFF, "dispensada, continuou de sirene")
	await _until(func() -> bool: return not is_instance_valid(unit), 25.0)
	_check(not is_instance_valid(unit) and car.trip == null, "dispensada, não seguiu como um carro qualquer")
