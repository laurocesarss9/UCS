extends "res://tests/game_test.gd"
## Teste da parada de um carro do trânsito (RoadWatch, PullOver, TrafficStop, StopTalk): quem Ventura vê errar, a ordem,
## onde o carro encosta, a conversa pela janela e na calçada, cada desfecho, e o carro de volta à rua.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/stop_test.tscn [-- _encosta _conversa ... detalhes]

const CASES := ["_ficha", "_olhar", "_costumes", "_encosta", "_conversa", "_desfechos", "_suborno", "_desce", "_queixa", "_retem",
	"_largado", "_interrompe"]
const STEP := 1.0 / 60.0
const AVENUE := Vector3(-60.0, 0.0, -141.0)
const STREET := Vector3(-80.0, 0.0, 26.0)          # mão única, larga
const NARROW := Vector3(-100.0, 0.0, 90.0)         # mão única, com carros estacionados

var traffic: Traffic
var car: Vehicle                       # a viatura
var bot: DriveBot
var verbose := false


func _ready() -> void:
	tag = "parada"
	var only: Array = Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a.begins_with("_"))
	verbose = "detalhes" in OS.get_cmdline_user_args()
	if not await _start_shift(17.5):
		return
	traffic = session.traffic
	car = session.entities.vehicle(GameSession.SHIFT_CAR)
	bot = DriveBot.new(session.driving)
	for test: String in CASES:
		if not only.is_empty() and not only.has(test):
			continue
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

## Uma identidade de carro (modelo, cor, placa) cuja ficha satisfaz `want`. Vazio se não houver.
func _find(want: Callable, kinds: Array = ["sedan", "hatch"]) -> Dictionary:
	for plate in VehicleCatalog.PLATES:
		for paint in VehicleCatalog.PAINTS.size():
			for kind: String in kinds:
				if want.call(CarFile.make(kind, paint, plate, "princesa", world.layout)):
					return {"kind": kind, "paint": paint, "plate": plate}
	return {}


## Ventura ao volante em `where`, com um carro `gap` metros à frente, do jeito que `id` disser.
func _stage(where: Vector3, id: Dictionary, habit: Motorist.Habit = Motorist.Habit.NONE, gap: float = 25.0, busy: bool = false) -> TrafficCar:
	traffic.enabled = false
	traffic.restart()
	world.fleet.reset()
	car.repair()
	car.set_present(true)
	player.teleport(car.door_point(0) + Vector3(0, 0.05, -0.6), PI)
	await _seconds(0.4)
	session.driving.enter(car)
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 5.0)
	var l: RoadNetwork.Lane = traffic.net.nearest(where).lane
	var at := clampf(RoadNetwork.project(l, where), 4.0, l.length - 60.0) if l.length > 64.0 else 4.0
	car.place(l.at(at) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.dir))
	car.release()
	car.start_moving(l.dir * 5.0)
	var c := traffic.spawn(id.get("kind", "sedan"), l, at + gap)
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
	while t < limit and (absf(car.speed) > 0.3 or car.global_position.distance_to(c.position()) > 26.0):
		await get_tree().physics_frame
		t += STEP
		bot.tick(STEP)
	bot.stop()
	return true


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
	_check(_is_free(), "Ventura ficou preso na pose da janela (%s)" % player.rig.pose)
	var from := c.position()
	await _until(func() -> bool: return c.trip == null and c.position().distance_to(from) > 4.0, 25.0)
	_check(c.trip == null and traffic.cars.has(c) and c.position().distance_to(from) > 4.0,
		"o carro não foi embora (%.0f m, %s, viagem %s)" % [c.position().distance_to(from), c.why, c.trip != null])
	_check(not c.tended and (c.body.awake == null or c.body.awake.manned), "foi embora sem ninguém ao volante")


## Ventura volta a obedecer a quem joga? (ao volante, as mãos estão nele)
func _is_free() -> bool:
	return player.ride != null or player.control_enabled and player.rig.pose == "idle" and player.rig.reach.is_empty()


# ------------------------------------------------------------------ casos

## Costume, papéis e queixa dependem só do carro: nem do bairro, nem de quem dirige.
func _ficha() -> void:
	var seen := {}
	var total := 0
	var by_habit := {}
	for plate in VehicleCatalog.PLATES:
		for paint in VehicleCatalog.PAINTS.size():
			var f := CarFile.make("hatch", paint, plate, "princesa", world.layout)
			var g := CarFile.make("hatch", paint, plate, "sabia", world.layout)
			total += 1
			_check([f.late, f.licence, f.complaint, f.owner, f.offers, f.slow] == [g.late, g.licence, g.complaint, g.owner, g.offers, g.slow]
				and f.driver.first_name == g.driver.first_name, "o bairro mudou a ficha da placa %s" % f.plate)
			for k: String in ["late", "offers", "slow"]:
				seen[k] = int(seen.get(k, 0)) + int(bool(f.get(k)))
			for k: String in ["licence", "complaint", "owner"]:
				var v := "%s=%s" % [k, f.get(k)]
				seen[v] = int(seen.get(v, 0)) + 1
			var h := Motorist.habit_of("hatch", paint, plate)
			by_habit[h] = int(by_habit.get(h, 0)) + 1
	if verbose:
		print("    %d carros: %s; costumes %s" % [total, seen, by_habit])
	for h: int in Motorist.PER_THOUSAND:
		var share := 1000.0 * float(by_habit.get(h, 0)) / total
		_check(absf(share - float(Motorist.PER_THOUSAND[h])) < 16.0, "costume %d: %.0f por mil" % [h, share])
	_check(float(seen["complaint="]) / total > 0.94 and int(seen.get("complaint=engano", 0)) > 0 and int(seen.get("complaint=furto", 0)) > 0, "queixas: %s" % str(seen))
	# a aparência de quem dirige não pesa: entre as peles, a parte com algum costume é parecida
	var tones := {}
	for plate in VehicleCatalog.PLATES:
		var skin := String(Motorist.look(plate).skin)
		for paint in VehicleCatalog.PAINTS.size():
			for kind: String in ["hatch", "sedan", "suv", "picape", "van", "taxi"]:
				var row: Array = tones.get(skin, [0, 0])
				row[0] += 1
				row[1] += int(Motorist.habit_of(kind, paint, plate) != Motorist.Habit.NONE)
				tones[skin] = row
	for skin: String in tones:
		var share := float(tones[skin][1]) / float(tones[skin][0])
		_check(share > 0.12 and share < 0.21, "tom %s: %.2f com algum costume" % [skin, share])


## Ao volante, o alvo é quem está à frente; quem erra é notado depois de um instante, e só à vista.
func _olhar() -> void:
	var c := await _stage(AVENUE, {}, Motorist.Habit.NO_LIGHTS)
	if c == null:
		return
	var watch := police.road.watch
	await _drive_on(1.5)
	_check(watch.target == c, "o carro à frente não é o alvo")
	_check(watch.fault_of(c) == Motorist.Habit.NONE, "farol apagado de dia não é infração")
	_check(police.road.verb() == "Mandar encostar", "verbo: '%s'" % police.road.verb())
	world.time_of_day.set_hour(22.0)
	await _drive_on(2.5)
	_check(watch.fault_of(c) == Motorist.Habit.NO_LIGHTS, "não notou o farol apagado à noite")
	_check(c.body.lights & Vehicle.Light.HEAD == 0, "o farol está aceso")
	session.driving.abandon()
	await _seconds(0.4)
	_check(watch.target == null and police.road.verb() == "", "a pé, ainda tem alvo")


func _drive_on(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().physics_frame
		t += STEP
		bot.tick(STEP)


## Cada costume aparece no jeito de dirigir, e some depois da conversa.
func _costumes() -> void:
	traffic.enabled = false
	traffic.restart()
	var l: RoadNetwork.Lane = null
	for o in traffic.net.lanes:
		if o.junction == null and o.open and o.edge == 0 and (l == null or o.length > l.length):
			l = o
	player.teleport(l.at(l.length * 0.5) + Vector3(0, 0.2, 8.0), 0.0)
	traffic.restart()
	await _seconds(0.2)
	for h: Motorist.Habit in [Motorist.Habit.NONE, Motorist.Habit.SPEEDING, Motorist.Habit.PHONE, Motorist.Habit.DEAD_LAMP]:
		var c := traffic.spawn("sedan", l, 8.0)
		if not _check(c != null, "não surgiu carro na faixa %d" % l.id):
			return
		c.habit = Motorist.Habit.NONE
		c.pace = 1.0
		c.take_habit(h)
		var top := 0.0
		var most := 0.0
		var shown := false
		var t := 0.0
		while t < 6.0 and c.lane == l:
			await get_tree().physics_frame
			t += STEP
			top = maxf(top, c.v / l.speed)
			if t > 1.5 and c.lane == l:
				most = maxf(most, absf(c.side))
			shown = shown or c.offence() == h and h != Motorist.Habit.NONE
		if verbose:
			print("    costume %d: até %.2f do limite, %.2f m para o lado, à vista %s" % [h, top, most, shown])
		_check((top > TrafficCar.FAST) == (h == Motorist.Habit.SPEEDING), "costume %d: foi a %.2f do limite" % [h, top])
		_check((most > 0.2) == (h == Motorist.Habit.PHONE), "costume %d: balançou %.2f m" % [h, most])
		_check(shown == (h in [Motorist.Habit.SPEEDING, Motorist.Habit.PHONE]), "costume %d: à vista %s" % [h, shown])
		_check(c.body.lights & FleetCar.DEAD_LAMP == 0 or h == Motorist.Habit.DEAD_LAMP, "lanterna queimada sem ser o caso")
		c.mend_ways()
		_check(c.habit == (Motorist.Habit.DEAD_LAMP if h == Motorist.Habit.DEAD_LAMP else Motorist.Habit.NONE), "o costume %d não mudou" % h)
		traffic.drop(c)


## Em cada tipo de rua, com o trânsito em volta: encosta perto do meio-fio, fora do cruzamento, e ninguém bate.
func _encosta() -> void:
	for where: Vector3 in [AVENUE, STREET, NARROW]:
		var before: int = traffic.stats.batidas
		var c := await _stage(where, {}, Motorist.Habit.NONE, 25.0, true)
		if c == null:
			continue
		if await _pull_over(c, 80.0):
			_check(c.lane.junction == null, "parou no cruzamento")
			_check(c.s > c.half.y and c.to_line() > 2.0, "parou em cima da esquina (%.1f m)" % c.to_line())
			var room := traffic.room_of(c.lane).y - c.half.x
			_check(c.side > minf(room, 0.5) - 0.35, "ficou no meio da rua (%.2f m, cabiam %.2f)" % [c.side, room])
			_check(c.body.awake != null and not c.body.awake.manned and police.road.stop.npc.ride == c.body.awake, "não há ninguém no carro para conversar")
			await _seconds(5.0)
			_check(police.road.stop != null and c.v == 0.0, "não esperou")
		_check(traffic.stats.batidas == before, "bateram %d vezes" % (traffic.stats.batidas - before))
		await _clean()


## A parada inteira: janela aberta, motivo, documentos, orientação, e o carro de volta à rua.
func _conversa() -> void:
	var id := _find(func(f: CarFile) -> bool: return f.complaint == "" and not f.late and f.licence == "em_dia" and not f.offers and not f.slow)
	var c := await _talk_to(id, Motorist.Habit.PHONE)
	if c == null:
		return
	police.road.stop.habit = Motorist.Habit.PHONE
	var stop := police.road.stop
	_check(stop.checked, "a Central ainda não respondeu")
	_check(stop.car.visual.is_window_down(CarShell.Part.DOOR_FL), "o vidro não desceu")
	_check(player.rig.pose == "window" and player.rig.reach.has("mao_d"), "Ventura não está na janela (%s)" % player.rig.pose)
	var gap := player.global_position.distance_to(stop.npc.global_position)
	_check(gap < 1.6, "está longe da janela (%.1f m)" % gap)
	_check(_acts().size() <= DialogueBox.MAX_CHOICES and _acts().has("motivo") and _acts().has("documentos"), "escolhas: %s" % str(_acts()))
	await _say("motivo")
	_check(not _acts().has("motivo"), "repete a pergunta")
	await _say("documentos")
	_check(stop.person.name_known, "viu os documentos e não sabe o nome")
	var xp := GameState.xp
	await _end_with("orientar")
	_check(police.last_outcome == "orientou" and GameState.xp > xp, "desfecho: %s" % police.last_outcome)
	await _check_gone(c)
	_check(police.road.memory.has(CarFile.of(c, "princesa", world.layout).seed), "não vai se lembrar deste carro")


## Cada fim possível mexe na reputação do jeito certo.
func _desfechos() -> void:
	var clean := _find(func(f: CarFile) -> bool: return f.complaint == "" and not f.late and f.licence == "em_dia" and not f.offers and not f.slow)
	for spec: Array in [[Motorist.Habit.SPEEDING, "orientar", "orientou", "comunidade", 1], [Motorist.Habit.SPEEDING, "multar", "multou", "corporacao", 1],
			[Motorist.Habit.NONE, "multar", "multou_sem_motivo", "comunidade", -1], [Motorist.Habit.SPEEDING, "liberar", "deixou_passar", "comunidade", 0]]:
		var c := await _stage(AVENUE, clean, spec[0])
		if c == null:
			continue
		police.road.watch.noted[c] = {"habit": spec[0], "until": INF} if spec[0] != Motorist.Habit.NONE else {"habit": Motorist.Habit.NONE, "until": INF}
		if await _pull_over(c) and await _to_window():
			var before := int(GameState.reputation[spec[3]])
			var fines := GameState.service_total("multas")
			await _end_with(spec[1])
			_check(police.last_outcome == spec[2], "%s: desfecho %s" % [spec[2], police.last_outcome])
			_check(signi(int(GameState.reputation[spec[3]]) - before) == int(spec[4]), "%s: %s mudou %d" % [spec[2], spec[3], int(GameState.reputation[spec[3]]) - before])
			_check(GameState.service_total("multas") - fines == int(String(spec[1]) == "multar"), "%s: multas na folha" % spec[2])
			await _check_gone(c)
		await _clean()


## Quem oferece dinheiro: recusar, registrar ou aceitar.
func _suborno() -> void:
	var id := _find(func(f: CarFile) -> bool: return f.offers and f.late and f.complaint == "" and not f.slow)
	for spec: Array in [["recusar", "suborno_recusou", 1], ["registrar", "suborno_registrou", 1], ["aceitar", "suborno_aceitou", -1]]:
		if await _talk_to(id) != null:
			var before := int(GameState.reputation.corporacao)
			await _say("documentos")
			await _end_with("multar")
			_check(_acts() == ["recusar", "registrar", "aceitar"], "sem oferta: %s" % str(_acts()))
			await _say(spec[0])
			_check(police.last_outcome == spec[1] and signi(int(GameState.reputation.corporacao) - before) == int(spec[2]),
				"%s: %s, corporação %d" % [spec[0], police.last_outcome, int(GameState.reputation.corporacao) - before])
		await _clean()


## Pede que desça: a pessoa contorna o carro, conversa na calçada como numa abordagem e volta para o volante.
func _desce() -> void:
	var id := _find(func(f: CarFile) -> bool: return f.complaint == "" and not f.late and f.driver.issue.is_empty() and not f.slow)
	for where: Vector3 in [AVENUE, STREET]:
		var c := await _talk_to(id, Motorist.Habit.NONE, where)
		if c == null:
			continue
		var stop := police.road.stop
		var npc := stop.npc
		await _say("descer")
		await _until(func() -> bool: return stop.phase == TrafficStop.Phase.ON_FOOT, 22.0)
		if not _check(stop.phase == TrafficStop.Phase.ON_FOOT and police.encounter != null, "a conversa não foi para a calçada (fase %d)" % stop.phase):
			await _clean()
			continue
		_check(npc.seating == null and not world.layout.is_carriageway(npc.global_position.x, npc.global_position.z), "ficou na pista (%s)" % npc.global_position)
		_check(npc.global_position.distance_to(stop.car.global_position) < 6.0, "foi longe demais do carro")
		_near(npc)
		await _seconds(0.4)
		police.encounter.talk()
		await _advance_to_choice()
		_check(_acts().has("liberar") and _acts().has("documento"), "escolhas na calçada: %s" % str(_acts()))
		await _say("liberar")
		await _say("liberar_gentil")
		await _until(func() -> bool: return police.road.stop == null, 22.0)
		_check(police.last_outcome.begins_with("conversa"), "desfecho da calçada: %s" % police.last_outcome)
		await _check_gone(c)
		await _clean()


## Queixa de furto: o dono de verdade segue com o carro; quem comprou enganado o perde; quem furtou vai detido.
func _queixa() -> void:
	for kind: String in ["engano", "comprou", "furto"]:
		var id := _find(func(f: CarFile) -> bool: return f.complaint == kind and f.driver.issue.is_empty() and not f.slow and not f.late and f.licence == "em_dia", ["sedan", "hatch", "suv"])
		if not _check(not id.is_empty(), "nenhum carro com queixa do tipo %s" % kind):
			continue
		var c := await _talk_to(id)
		if c == null:
			continue
		var stop := police.road.stop
		_check(stop.record_text() == "QUEIXA DE FURTO" and _acts()[0] == "queixa", "%s: %s, %s" % [kind, stop.record_text(), str(_acts())])
		if kind != "furto":
			await _say("queixa")
			_check(stop.talk.is_stolen() == (kind == "comprou"), "%s: furtado %s" % [kind, stop.talk.is_stolen()])
			await _say("encerrar")
			_check(_acts().has("reter") == (kind == "comprou"), "%s: %s" % [kind, str(_acts())])
			await _say("liberar" if kind == "engano" else "reter")
			if kind == "engano":
				_check(police.last_outcome == "liberou", "%s: %s" % [kind, police.last_outcome])
				await _check_gone(c)
			else:
				await _check_kept(c, "reteve_furto")
			await _clean()
			continue
		await _say("descer")
		await _until(func() -> bool: return stop.phase == TrafficStop.Phase.ON_FOOT, 22.0)
		if _check(police.encounter != null, "a conversa não foi para a calçada"):
			_near(police.encounter.npc)
			await _seconds(0.4)
			police.encounter.talk()
			await _advance_to_choice()
			await _say("queixa")
			_check(police.encounter.has_ground() and _acts().has("conduzir"), "a queixa confirmada não justifica a prisão: %s" % str(_acts()))
			await _choose("conduzir")
			await _advance_to_end(12.0)
			await _until(func() -> bool: return police.road.stop == null, 3.0)
			_check(police.custody != null and police.custody.justified, "não ficou sob custódia")
			_check(c.trip != null and not c.trip.needed and c.v == 0.0 and not c.body.awake.manned, "o carro furtado não ficou parado")
		await _clean()


## O carro ficou, sem ninguém, e a pessoa vai embora a pé.
func _check_kept(c: TrafficCar, outcome: String) -> void:
	var npc := police.road.stop.npc if police.road.stop != null else null
	await _until(func() -> bool: return police.road.stop == null, 25.0)
	_check(police.road.stop == null and police.last_outcome == outcome, "o carro retido: %s" % police.last_outcome)
	_check(traffic.cars.has(c) and c.v == 0.0 and not c.tended and not c.body.awake.manned, "o carro retido saiu andando")
	var from := npc.global_position if npc != null else Vector3.ZERO
	await _until(func() -> bool: return npc == null or npc.global_position.distance_to(from) > 2.0, 12.0)
	_check(npc != null and npc.visible and npc.seating == null and npc.global_position.distance_to(from) > 2.0,
		"a pessoa não foi embora a pé (%s)" % ("visível %s, no carro %s, andou %.1f m, andando %s, presa %s, por %s, morador %d, em %s" % [npc.visible, npc.seating != null,
		npc.global_position.distance_to(from), npc.is_walking(), npc.held, npc.busy_by, npc.citizen_id, npc.global_position] if npc != null else "ninguém"))
	# o guincho: some quando Ventura não está vendo
	player.global_position = c.position() + Vector3(0, 0.1, 90.0)
	session.camera_rig.snap_behind(PI)
	await _until(func() -> bool: return not traffic.cars.has(c), 60.0)
	_check(not traffic.cars.has(c), "o carro retido ficou na rua para sempre (à vista: %s, parado há %.0f s)" % [traffic.sees(c), c.waiting])


## Licenciamento vencido: dá para reter o carro.
func _retem() -> void:
	var id := _find(func(f: CarFile) -> bool: return f.complaint == "" and f.late and not f.offers and not f.slow)
	var c := await _talk_to(id)
	if c == null:
		return
	_check(police.road.stop.record_text() == "Licenciamento atrasado", "a Central disse '%s'" % police.road.stop.record_text())
	await _say("documentos")
	await _end_with("reter")
	await _check_kept(c, "reteve")


## Mandou parar e foi embora: o motorista espera um pouco e segue; Ventura responde por isso.
func _largado() -> void:
	var c := await _stage(AVENUE, _find(func(f: CarFile) -> bool: return not f.slow))
	if c == null or not await _pull_over(c):
		return
	var before := int(GameState.reputation.comunidade)
	car.place(car.global_position + c.forward() * 95.0, car.rotation.y)
	await _until(func() -> bool: return police.road.stop == null, 6.0)
	_check(police.last_outcome == "largou" and int(GameState.reputation.comunidade) < before, "largado: %s" % police.last_outcome)
	await _check_gone(c)


## Interrupções em cada momento: nada fica preso, nem Ventura, nem o carro, nem a pessoa.
func _interrompe() -> void:
	var guests := session.crowd.guests.size()
	for moment in 5:
		var c := await _stage(AVENUE, _find(func(f: CarFile) -> bool: return not f.slow and f.complaint == ""))
		if c == null:
			continue
		var ok := true
		if moment == 0:
			police.road.pull_over(c)
			await _drive_on(1.0)
		else:
			ok = await _pull_over(c)
		if ok and moment >= 2:
			ok = await _to_window()
		if ok and moment >= 3:
			await _say("descer")
			await _seconds(0.5 if moment == 3 else 4.0)
		police.reset()
		await _seconds(0.5)
		_check(police.is_idle() and police.road.stop == null and not DialogueManager.is_active(), "momento %d: a parada continua" % moment)
		_check(session.crowd.guests.size() == guests, "momento %d: sobrou gente da cena" % moment)
		_check(not c.tended and not c.trip.needed if c.trip != null else true, "momento %d: o carro ficou preso" % moment)
		_check(_is_free(), "momento %d: Ventura ficou preso" % moment)
		await _clean()
