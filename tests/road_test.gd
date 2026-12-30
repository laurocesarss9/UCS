extends "res://tests/game_test.gd"
## O que os testes do trabalho de viatura têm em comum: Ventura ao volante atrás de um carro escolhido, a ordem de
## encostar, a conversa pela janela e a arrumação entre um caso e outro.

const STEP := 1.0 / 60.0
const AVENUE := Vector3(-60.0, 0.0, -141.0)
const STREET := Vector3(-80.0, 0.0, 26.0)          # mão única, larga
const NARROW := Vector3(-100.0, 0.0, 90.0)         # mão única, com carros estacionados

var traffic: Traffic
var car: Vehicle                       # a viatura ("moto" na linha de comando: uma das motos da base)
var bot: DriveBot
var verbose := false


## Abre o plantão e roda os casos pedidos na linha de comando (todos, se nenhum). `vezes=N` repete cada um; `moto` faz
## Ventura trabalhar de moto, e `picape` ou `descaracterizada`, com esse veículo do quadro de chaves.
func _run_cases(cases: Array) -> void:
	var args := Array(OS.get_cmdline_user_args())
	var only: Array = args.filter(func(a: String) -> bool: return a.begins_with("_"))
	verbose = "detalhes" in args
	var times := 1
	var from := -1                      # semente=N: outro sorteio, sempre o mesmo para o mesmo número
	for a: String in args:
		if a.begins_with("vezes="):
			times = int(a.get_slice("=", 1))
		elif a.begins_with("semente="):
			from = int(a.get_slice("=", 1)) * 7919
	if not await _start_shift(17.5):
		return
	traffic = session.traffic
	if from >= 0:
		seed(from)
		traffic.rng.seed = from
	car = session.entities.vehicle("moto_base_1" if "moto" in args else GameSession.SHIFT_CAR)
	for it: Dictionary in Garage.fleet():
		if it.id in args and it.id != "moto":
			car.set_present(false)               # os do quadro começam no mesmo meio-fio: fica fora um por vez
			car = session.garage.vehicle(it)
	bot = DriveBot.new(session.driving)
	for test: String in cases:
		if not only.is_empty() and not only.has(test):
			continue
		for i in times:
			var t0 := Time.get_ticks_msec()
			await call(test)
			await _clean()
			print("· %s: %.1f s" % [test, (Time.get_ticks_msec() - t0) / 1000.0])
	_finish()


func _clean() -> void:
	bot.stop()
	police.reset()
	police.road.memory.clear()
	session.driving.abandon()
	car.reset()
	world.time_of_day.set_hour(17.5)
	player.teleport(GameSession.SHIFT_START, PI)
	player.revive()
	traffic.enabled = true
	traffic.restart()
	world.fleet.reset()
	await _seconds(0.3)


# ------------------------------------------------------------------ gestos

## Uma identidade de carro (modelo, cor, placa) cuja ficha satisfaz `want`. Vazio se não houver. Só encosta quem não
## fugiria; `flight` pede quem foge, por aquele motivo.
func _find(want: Callable, kinds: Array = ["sedan", "hatch"], flight: String = "") -> Dictionary:
	return CarFile.find(kinds, func(f: CarFile) -> bool: return f.flight == flight and want.call(f), "princesa", world.layout)


## Ventura ao volante da viatura, na rua mais perto de `where` e já andando. Devolve a faixa e onde está nela.
func _at_wheel(where: Vector3) -> Dictionary:
	car.repair()
	car.set_present(true)
	player.teleport(car.door_point(0) + Vector3(0, 0.05, -0.6), PI)
	await _seconds(0.4)
	session.driving.enter(car)
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 5.0)
	if police.partner.npc != null:
		await _until(police.partner.is_riding, 8.0)
	var l: RoadNetwork.Lane = traffic.net.nearest(where).lane
	var at := clampf(RoadNetwork.project(l, where), 4.0, l.length - 60.0) if l.length > 64.0 else 4.0
	var dir := l.heading(at)             # e não l.dir: na via do elevado, a faixa faz curva
	car.place(l.at(at) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(dir))
	car.release()
	car.start_moving(dir * 5.0)
	return {"lane": l, "at": at}


## Ventura ao volante em `where`, com um carro `gap` metros à frente, do jeito que `id` disser.
func _stage(where: Vector3, id: Dictionary, habit: Motorist.Habit = Motorist.Habit.NONE, gap: float = 25.0, busy: bool = false) -> TrafficCar:
	traffic.enabled = false
	traffic.restart()
	world.fleet.reset()
	var me := await _at_wheel(where)
	var c := traffic.spawn(id.get("kind", "sedan"), me.lane, float(me.at) + gap)
	if not _check(c != null, "não surgiu carro em %s" % where):
		return null
	c.body.paint = id.get("paint", 0)
	c.body.plate = id.get("plate", 0)
	c.habit = Motorist.Habit.NONE
	c.take_habit(habit)
	c.v = 6.0
	traffic.enabled = busy
	bot.tail(c, 7.0)
	await _drive_on(1.0)
	return c


## Da ordem à arrancada. Nulo se o carro não fugir. Com o trânsito normal (`busy`), quem está preso numa fila desiste de
## fugir, e com razão: tenta de novo, até três vezes.
func _provoke(where: Vector3, id: Dictionary, busy: bool = false) -> TrafficCar:
	for turn in (3 if busy else 1):
		var c := await _stage(where, id, Motorist.Habit.NONE, 25.0, busy)
		if c == null or not _check(police.road.pull_over(c) != null, "a ordem não foi dada"):
			return null
		var t := 0.0
		var queued := 0.0
		while t < (9.0 if queued == 0.0 else 9.0 + TrafficStop.NO_WAY) and police.road.chase() == null and police.road.stop != null:
			await get_tree().physics_frame
			t += STEP
			queued += STEP if c.why == "carro" else 0.0
			bot.tick(STEP)
		if police.road.chase() != null:
			return c
		if not busy or queued == 0.0 or turn == 2:
			_fail("não fugiu em %.0f s (motivo '%s', %.0f s atrás de alguém, %s)" % [t, CarFile.of(c, "princesa", world.layout).flight, queued, c.why])
			return null
		print("  preso numa fila por %.0f s: desistiu de fugir" % queued)
		await _clean()
	return null


## Segue o carro parado até ele encostar e estaciona atrás. Falso se demorar demais.
func _pull_over(c: TrafficCar, limit: float = 60.0) -> bool:
	var stop := police.road.pull_over(c)
	if not _check(stop != null, "a ordem não foi dada"):
		return false
	var t := 0.0
	while t < limit and stop.phase == TrafficStop.Phase.ORDERED and police.road.stop == stop:
		await get_tree().physics_frame
		t += STEP
		bot.tick(STEP)
		if stop.can_insist() and stop.trip.skip > 0:
			stop.order()
	if verbose:
		print("    %s encostou em %.0f s: faixa %d, a %.1f m do começo de %.0f, %.2f m para o lado, viatura a %.1f m" % [stop.file.label() if is_instance_valid(stop) else "?",
			t, c.lane.id, c.s, c.lane.length, c.side, car.global_position.distance_to(c.position())])
	if not _check(police.road.stop == stop and stop.phase == TrafficStop.Phase.WAITING, "não encostou em %.0f s (faixa %d, %s)" % [t, c.lane.id, c.why]):
		return false
	await _park_behind(c, limit - t)
	return true


## A viatura chega e para atrás de `c`, que já encostou.
func _park_behind(c: TrafficCar, limit: float) -> void:
	var t := 0.0
	while t < limit and (absf(car.speed) > 0.3 or car.global_position.distance_to(c.position()) > 26.0):
		await get_tree().physics_frame
		t += STEP
		bot.tick(STEP)
	bot.stop()


## Desce, vai até a janela e abre a conversa, até as escolhas. Quem está de moto desce e espera de pé na calçada.
func _to_window() -> bool:
	var stop := police.road.stop
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 8.0)
	var at := stop.car.door_point(0)
	player.global_position = at + stop.car.global_transform.basis.z * 1.0 + Vector3(0, 0.05, 0)
	player.velocity = Vector3.ZERO
	if stop.rider != null:
		await _until(stop.rider.is_ready, 9.0)
		_near(stop.npc)
	await _seconds(0.3)
	if not _check(stop.npc != null and stop.npc_prompt(stop.npc) != "" and player.interactor.current == stop.npc.interactable,
			"não dá para falar com quem dirige (%s)" % str(player.interactor.current)):
		return false
	stop.npc._on_interacted(player)
	await _until(func() -> bool: return stop.phase == TrafficStop.Phase.TALKING, 5.0)
	if not _check(stop.phase == TrafficStop.Phase.TALKING and DialogueManager.active_id == StopTalk.ID, "a conversa não começou"):
		return false
	await _advance_to_choice()
	return true


## Do carro à frente até a conversa pela janela.
func _talk_to(id: Dictionary, habit: Motorist.Habit = Motorist.Habit.NONE, where: Vector3 = AVENUE) -> TrafficCar:
	var c := await _stage(where, id, habit)
	if c == null or not await _pull_over(c) or not await _to_window():
		return null
	return c


## O robô dirige como quem persegue, ou volta ao passo de sempre.
func _press_on(yes: bool) -> void:
	bot.careful = yes
	bot.cruise = 27.0 if yes else 13.0
	bot.grip = 6.5 if yes else 3.6


## Persegue como quem joga: atrás do carro, por onde ele passar; na busca, sem sirene, até a área marcada.
func _hunt(c: TrafficCar, limit: float) -> Dictionary:
	var r := {"t": 0.0, "perto": 0.0, "longe": 0.0, "media": 0.0, "buscas": 0, "trancos": 0, "toques": 0.0, "sustos": 0, "km": 0.0, "topo": 0.0, "fim": "", "como": ""}
	var stop := police.road.stop
	var chase := police.road.chase()
	var ends := [""]
	chase.ended.connect(func(outcome: String, how: String) -> void: ends.assign([outcome, how]))
	_press_on(true)
	bot.tail(c, 5.0)
	var searching := false
	var center := Vector3.INF
	var before := c.position()
	while r.t < limit and ends[0] == "":
		await get_tree().physics_frame
		if ends[0] != "" or not is_instance_valid(chase):
			break
		r.t += STEP
		bot.tick(STEP)
		r.media += chase.gap() * STEP
		r.longe = maxf(r.longe, chase.gap())
		r.perto += STEP if chase.gap() < CarChase.FAR else 0.0
		r.km += c.position().distance_to(before)
		r.topo = maxf(r.topo, c.v * 3.6)
		for o in traffic.cars:
			if o != c and not o.loose and not c.loose and o.position().distance_to(c.position()) < 9.0 \
					and Fleet.touching(c.transform(), Vector3(c.half.x, 0.7, c.half.y), o.transform(), Vector3(o.half.x, 0.7, o.half.y), 0.0):
				r.toques += STEP
		r.trancos = chase.hits
		r.sustos = chase.scares
		before = c.position()
		if verbose and int(r.t / 5.0) != int((r.t - STEP) / 5.0):
			print("      %3.0f s: %s a %.0f m, cerco %.2f, ele a %.0f km/h (%s), viatura a %.0f, visto %s" % [r.t, ["fuga", "busca", "parando", "fim"][chase.phase],
				chase.gap(), chase.pressure, c.v * 3.6, c.why, car.speed * 3.6, chase.is_seen()])
		if police.road.accident != null or player.ride == null:
			# quem joga pararia para socorrer, ou caiu da moto: esta fuga fica por aqui
			ends.assign(["atropelou" if police.road.accident != null else "caiu", ""])
			break
		var now := chase.phase == CarChase.Phase.SEARCH
		if now and not searching:
			r.buscas += 1
			car.set_siren_mode(Vehicle.Siren.OFF)
			center = Vector3.INF
		elif searching and not now:
			bot.tail(c, 5.0)
			bot.cruise = 27.0
		searching = now
		if searching and (chase._center != center or bot.done):
			bot.cruise = 11.0
			var to: Vector3 = chase._center + (Vector3.ZERO if chase._center != center else Vector3(randf_range(-50, 50), 0, randf_range(-50, 50)))
			center = chase._center
			if not bot.go(traffic.net, to):
				bot.done = true
	_press_on(false)
	r.media /= maxf(r.t, 0.1)
	r.fim = ends[0]
	r.como = ends[1] if ends.size() > 1 else ""
	return r


## Em que pé está a perseguição (-1: acabou).
func _phase() -> int:
	var chase := police.road.chase()
	return chase.phase if chase != null else -1


## Na faixa mais perto do ponto.
func _put_patrol(p: Vector3) -> void:
	var at := traffic.net.nearest(p)
	car.place(at.lane.at(at.s) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(at.lane.dir))


## Escolhe, ouve a resposta e volta às escolhas (ou ao fim).
func _say(act: String) -> void:
	await _choose(act)
	await _advance(12.0, func() -> bool: return DialogueManager.is_awaiting_choice() or not DialogueManager.is_active())


func _end_with(act: String) -> void:
	await _say("encerrar")
	await _say(act)


## O carro voltou para a rua com alguém ao volante, e Ventura está livre?
func _check_gone(c: TrafficCar) -> void:
	_check(police.road.stop == null and police.is_idle(), "a parada não acabou")
	_check(police.witnesses.count == 0 and police.witnesses.watchers().is_empty(), "%d pessoas continuam olhando" % police.witnesses.count)
	_check(_is_free(), "Ventura ficou preso na pose da janela (%s)" % player.rig.pose)
	var from := c.position()
	await _until(func() -> bool: return c.trip == null and c.position().distance_to(from) > 4.0, 50.0)      # pode pegar o sinal fechado
	_check(c.trip == null and traffic.cars.has(c) and c.position().distance_to(from) > 4.0,
		"o carro não foi embora (%.0f m, %s, viagem %s)" % [c.position().distance_to(from), c.why, c.trip != null])
	_check(not c.tended and (c.body.awake == null or c.body.awake.manned), "foi embora sem ninguém ao volante")


## Ventura volta a obedecer a quem joga? (ao volante, as mãos estão nele)
func _is_free() -> bool:
	return player.ride != null or player.control_enabled and player.rig.pose == "idle" and player.rig.reach.is_empty()


func _drive_on(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().physics_frame
		t += STEP
		bot.tick(STEP)


## O carro ficou, sem ninguém, e a pessoa (`npc`, quando a parada já acabou) vai embora a pé.
func _check_kept(c: TrafficCar, outcome: String, npc: NPC = null) -> void:
	if npc == null and police.road.stop != null:
		npc = police.road.stop.npc
	await _until(func() -> bool: return police.road.stop == null, 25.0)
	_check(police.road.stop == null and police.last_outcome == outcome, "o carro retido: %s" % police.last_outcome)
	await _seconds(1.2)
	_check(police.witnesses.watchers().is_empty(), "%d pessoas continuam olhando" % police.witnesses.count)
	_check(traffic.cars.has(c) and c.v == 0.0 and not c.tended and not c.body.awake.manned, "o carro retido saiu andando")
	var from := npc.global_position if npc != null else Vector3.ZERO
	await _until(func() -> bool: return npc == null or npc.global_position.distance_to(from) > 2.0, 12.0)
	_check(npc != null and npc.visible and npc.seating == null and npc.global_position.distance_to(from) > 2.0,
		"a pessoa não foi embora a pé (%s)" % ("visível %s, no carro %s, andou %.1f m, andando %s, presa %s, por %s, morador %d, em %s" % [npc.visible, npc.seating != null,
		npc.global_position.distance_to(from), npc.is_walking(), npc.held, npc.busy_by, npc.citizen_id, npc.global_position] if npc != null else "ninguém"))
	# o guincho: some quando Ventura não está vendo
	var ped := world.layout.ped
	var away := ped.position(ped.nearest(c.position() + Vector3(0, 0, 90.0), 80.0))
	world.streamer.ensure_loaded(away)
	player.global_position = away + Vector3(0, 0.1, 0)
	player.reset_physics_interpolation()
	session.camera_rig.snap_behind(CityLayout.yaw_from_dir(away - c.position()))
	await _until(func() -> bool: return not traffic.cars.has(c), 60.0)
	_check(not traffic.cars.has(c), "o carro retido ficou na rua para sempre (à vista: %s, parado há %.0f s)" % [traffic.sees(c), c.waiting])
