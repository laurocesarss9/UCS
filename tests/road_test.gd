extends "res://tests/game_test.gd"
## O que os testes do trabalho de viatura têm em comum: Ventura ao volante atrás de um carro escolhido, a ordem de
## encostar, a conversa pela janela e a arrumação entre um caso e outro.

const STEP := 1.0 / 60.0
const AVENUE := Vector3(-60.0, 0.0, -141.0)
const STREET := Vector3(-80.0, 0.0, 26.0)          # mão única, larga
const NARROW := Vector3(-100.0, 0.0, 90.0)         # mão única, com carros estacionados

var traffic: Traffic
var car: Vehicle                       # a viatura
var bot: DriveBot
var verbose := false


## Abre o plantão e roda os casos pedidos na linha de comando (todos, se nenhum). `vezes=N` repete cada um.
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
	car = session.entities.vehicle(GameSession.SHIFT_CAR)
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


## Desce, vai até a janela e abre a conversa, até as escolhas.
func _to_window() -> bool:
	var stop := police.road.stop
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 8.0)
	var at := stop.car.door_point(0)
	player.global_position = at + stop.car.global_transform.basis.z * 1.0 + Vector3(0, 0.05, 0)
	player.velocity = Vector3.ZERO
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


## O carro ficou, sem ninguém, e a pessoa vai embora a pé.
func _check_kept(c: TrafficCar, outcome: String) -> void:
	var npc := police.road.stop.npc if police.road.stop != null else null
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
