extends "res://tests/road_test.gd"
## Teste da perseguição de carro (CarChase, Getaway, Wheelman): quem foge e por quê, o cerco, o esconderijo, os trancos,
## a desistência e o que vem depois: a conversa ou a corrida a pé.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/chase_test.tscn [-- _foge _ruas ... detalhes vezes=N]

const CASES := ["_motivos", "_foge", "_a_pe", "_esconde", "_sirene", "_vazio", "_escapa", "_desiste", "_tranco", "_atropela", "_interrompe",
	"_avenidas", "_ruas"]
const PLACES := [Vector3(-60.0, 0.0, -141.0), Vector3(200.0, 0.0, -100.0), Vector3(-80.0, 0.0, 26.0), Vector3(-200.0, 0.0, 226.0),
	Vector3(380.0, 0.0, 60.0), Vector3(60.0, 0.0, 200.0)]


func _ready() -> void:
	tag = "fuga"
	await _run_cases(CASES)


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
		if player.ride == null or police.road.accident != null:
			ends.assign(["atropelou", ""])       # quem joga pararia para socorrer: esta fuga fica por aqui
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


## Leva a viatura para onde não vê o carro e espera ele se esconder. Falso se não acabar parado.
func _lose(c: TrafficCar) -> bool:
	var chase := police.road.chase()
	bot.stop()
	car.set_siren_mode(Vehicle.Siren.SOUND)
	_go_away(c)
	await _until(func() -> bool: return _phase() != CarChase.Phase.RUN, 15.0)
	if not _check(_phase() == CarChase.Phase.SEARCH, "não sumiu de vista"):
		return false
	car.set_siren_mode(Vehicle.Siren.OFF)
	var t := 0.0
	while t < 70.0 and is_instance_valid(chase) and not chase.is_parked():
		await _seconds(0.5)
		t += 0.5
		if car.global_position.distance_to(c.position()) < 110.0:
			_go_away(c)                      # ele veio na direção da viatura
	return _check(is_instance_valid(chase) and chase.is_parked() and chase.phase == CarChase.Phase.SEARCH, "não se escondeu em %.0f s" % t)


## Para uma rua do outro lado do bairro.
func _go_away(c: TrafficCar) -> void:
	var best: Vector3 = PLACES[0]
	for p: Vector3 in PLACES:
		if p.distance_to(c.position()) > best.distance_to(c.position()):
			best = p
	_put_patrol(best)


## Na faixa mais perto do ponto.
func _put_patrol(p: Vector3) -> void:
	var at := traffic.net.nearest(p)
	car.place(at.lane.at(at.s) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(at.lane.dir))


## Atrás do carro escondido, a `gap` metros, parada.
func _come_up(c: TrafficCar, gap: float) -> void:
	car.place(c.position() - c.forward() * gap + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(c.forward()))
	session.camera_rig.snap_behind(CityLayout.yaw_from_dir(c.forward()))


# ------------------------------------------------------------------ casos

## O motivo sai só da identidade do carro: nem do bairro, nem do modelo caro ou barato. Quase ninguém foge.
func _motivos() -> void:
	var seen := {"": 0, "furto": 0, "mandado": 0, "carteira": 0, "medo": 0, "propina": 0}
	var total := 0
	for plate in VehicleCatalog.PLATES:
		for paint in VehicleCatalog.PAINTS.size():
			var f := CarFile.make("hatch", paint, plate, "princesa", world.layout)
			var g := CarFile.make("hatch", paint, plate, "sabia", world.layout)
			_check([f.flight, f.bails, f.leaves] == [g.flight, g.bails, g.leaves], "o bairro mudou a fuga da placa %s" % f.plate)
			_check(f.flight != "furto" or f.complaint == "furto", "foge por furto sem queixa")
			_check(not f.leaves or f.flight == "furto", "só abandona o carro quem o furtou")
			seen[f.flight] += 1
			total += 1
	if verbose:
		print("    %d carros: %s" % [total, seen])
	var share := 1.0 - float(seen[""]) / total
	_check(share > 0.05 and share < 0.15, "%.1f%% fugiriam" % (share * 100.0))
	for why: String in seen:
		_check(seen[why] > 0, "ninguém com o motivo '%s'" % why)
	_check(seen.medo + seen.propina > seen.furto, "a maioria de quem foge só por medo não aparece: %s" % seen)


## Da ordem à multa: finge que obedece, acelera, o cerco aperta, para, e a conversa sabe da fuga. Raro é o carro pegar
## alguém no caminho: a fuga vira socorro (é o caso `_atropela`), e esta recomeça.
func _foge(tries: int = 3) -> void:
	var id := _find(func(f: CarFile) -> bool: return not f.bails and f.complaint == "" and not f.offers and f.driver.issue.is_empty(), ["sedan", "hatch"], "medo")
	var c := await _provoke(AVENUE, id)
	if c == null:
		return
	var stop := police.road.stop
	var chase := police.road.chase()
	_check(car.siren == Vehicle.Siren.SOUND, "a sirene não ligou")
	_check(not police.is_idle() and police.start_pursuit(null) == null, "a polícia está livre no meio da fuga")
	await _drive_on(2.5)
	_check(ui.hud.police._chase.visible and ui.hud.police._chase_title.text.begins_with("PERSEGUIÇÃO"), "a HUD não mostra a perseguição")
	_check(ui.hud.road.subject() == c, "o carro em fuga não está marcado")
	_check(police.road.verb() == "Mandar parar", "verbo: '%s'" % police.road.verb())
	var before := chase.pressure
	chase.order()
	_check(chase.pressure > before and not chase.can_shout(), "a ordem pelo alto-falante não pesou")
	_check(WorldRegistry.markers.has(CarChase.MARKER), "sem marca no mapa")
	var from := c.position()
	var rep := int(GameState.reputation.corporacao)
	chase.pressure = maxf(chase.pressure, 0.7)
	var r := await _hunt(c, 120.0)
	if r.fim == "atropelou" and tries > 1:
		print("  a fuga pegou alguém no caminho e parou no socorro: outra")
		await _clean()
		await _foge(tries - 1)
		return
	_check(r.fim == "parou" and r.como in ["rendeu", "cercado", "achado"], "terminou em '%s' (%s)" % [r.fim, r.como])
	_check(c.position().distance_to(from) > 40.0 or r.como == "cercado", "a fuga andou só %.0f m" % c.position().distance_to(from))
	_check(int(GameState.reputation.corporacao) > rep, "alcançar não contou")
	bot.tail(c, 7.0)
	var t := 0.0
	while t < 40.0 and stop.phase == TrafficStop.Phase.ORDERED:      # pode ter um sinal no caminho até a vaga
		await get_tree().physics_frame
		t += STEP
		bot.tick(STEP)
	if not _check(stop.phase == TrafficStop.Phase.WAITING, "não encostou depois da fuga (%s)" % c.why):
		return
	await _park_behind(c, 12.0)
	_check(not WorldRegistry.markers.has(CarChase.MARKER) and not session.camera_rig.chase, "sobrou alguma coisa da perseguição")
	await _seconds(1.0)
	if not await _to_window():
		return
	_check(stop.talk.faults().contains("fugiu"), "a fuga não está entre os motivos de multa: '%s'" % stop.talk.faults())
	_check(_acts().has("acolher") and not _acts().has("motivo"), "escolhas: %s" % str(_acts()))
	var kind := int(GameState.reputation.comunidade)
	await _say("acolher")
	_check(int(GameState.reputation.comunidade) > kind and not _acts().has("acolher"), "ouvir a pessoa não contou")
	await _end_with("multar")
	_check(police.last_outcome == "multou", "desfecho: %s" % police.last_outcome)
	await _check_gone(c)


## Larga o carro e corre: a perseguição continua a pé, e o carro fica.
func _a_pe() -> void:
	var id := _find(func(f: CarFile) -> bool: return f.bails and not f.leaves, ["sedan", "hatch", "suv", "van", "picape"], "furto")
	var c := await _provoke(AVENUE, id)
	if c == null:
		return
	var stop := police.road.stop
	_press_on(true)
	for i in 60:
		if stop.checked or police.road.chase() == null:
			break                                # a Central leva uns segundos para responder sobre a placa
		await _drive_on(0.5)
	if police.road.chase() == null:
		_check(stop.phase in [TrafficStop.Phase.BAILING, TrafficStop.Phase.RUNNING], "a fuga acabou cedo demais")
	else:
		police.road.chase().pressure = 0.9
	var r := {"fim": "desceu", "como": ""}
	if police.road.chase() != null:
		r = await _hunt(c, 120.0)
	_check(r.fim == "desceu", "terminou em '%s' (%s)" % [r.fim, r.como])
	await _until(func() -> bool: return police.pursuit != null, 8.0)
	if not _check(police.pursuit != null and stop.phase == TrafficStop.Phase.RUNNING, "não correu"):
		return
	var runner := police.pursuit.npc
	_check(runner.seating == null and runner.person.first_name == stop.person.first_name, "quem corre não é quem dirigia")
	_press_on(false)
	var top := [0.0]
	var log := PackedStringArray()
	for i in 12:
		await _until(func() -> bool:
			top[0] = maxf(top[0], runner.current_speed())
			return false, 0.15)
		log.append("%.1f" % runner.current_speed())
	_check(top[0] > 3.0, "não passou de %.1f m/s: %s; em %s, carro em %s, rumo %s, cansaço %.2f, pose %s, encurralado %s" % [top[0], " ".join(log), runner.global_position, c.position(),
		police.pursuit.runner.direction if police.pursuit != null else "?", police.pursuit.runner.breath if police.pursuit != null else -1.0, runner.rig.pose,
		police.pursuit.runner.cornered if police.pursuit != null else "?"])
	_check(c.v < 0.3 and not c.body.awake.manned, "o carro largado ainda tem alguém")
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 8.0)
	player.global_position = runner.global_position + runner.global_transform.basis.z * 1.2 + Vector3(0, 0.05, 0)
	police.pursuit._catch("segurada")
	await _until(func() -> bool: return police.encounter != null and DialogueManager.is_active(), 8.0)
	if not _check(police.encounter != null, "sem conversa depois da corrida"):
		return
	await _advance_to_choice(14.0)
	_check(_acts().has("queixa") and _acts().has("conduzir"), "escolhas: %s" % str(_acts()))
	_check(police.encounter.has_reason(), "sem motivo")
	await _say("queixa")
	await _choose("conduzir")
	await _advance_to_end(12.0)
	await _until(func() -> bool: return police.custody != null and police.road.stop == null, 6.0)
	_check(police.custody != null and police.road.stop == null, "não foi conduzido (parada %s)" % police.road.stop)
	_check(traffic.cars.has(c) and c.trip != null and not c.trip.needed and not c.tended, "o carro largado continua preso à parada")


## Sumiu de vista: esconde-se com tudo apagado, a Central recebe uma dica, e quem chega quieto encontra.
func _esconde() -> void:
	var id := _find(func(f: CarFile) -> bool: return not f.bails, ["sedan", "hatch"], "carteira")
	var c := await _provoke(AVENUE, id)
	if c == null or not await _lose(c):
		return
	var chase := police.road.chase()
	var stop := police.road.stop
	await _seconds(0.5)
	_check(not c.body.awake.engine_on and c.body.awake.visual.lights & (Vehicle.Light.LEFT | Vehicle.Light.RIGHT | Vehicle.Light.STOP | Vehicle.Light.HEAD) == 0,
		"o carro escondido está aceso (%d)" % c.body.awake.visual.lights)
	_check(c.lane.junction == null, "se escondeu no cruzamento")
	_check(ui.hud.police._chase_text.text.contains(stop.file.plate), "a HUD não diz que carro procurar")
	_check(police.road.verb() == "", "ordem sem ninguém à vista")
	await _until(func() -> bool: return _phase() != CarChase.Phase.SEARCH or police.road.chase()._tipped, 20.0)
	var m: Dictionary = WorldRegistry.markers.get(CarChase.MARKER, {})
	_check(chase._tipped and String(m.get("kind", "")) == "area", "a Central não ajudou")
	_check(not m.is_empty() and (m.position as Vector3).distance_to(c.position()) < float(m.radius) + 2.0, "o carro está fora da área marcada")
	_come_up(c, 15.0)
	await _until(func() -> bool: return police.road.chase() == null, 5.0)
	_check(police.road.chase() == null and stop.fled_how == "achado" and stop.phase == TrafficStop.Phase.WAITING, "parou ao lado e não achou")
	if not await _to_window():
		return
	await _end_with("orientar")
	_check(police.last_outcome == "orientou", "desfecho: %s" % police.last_outcome)
	await _check_gone(c)


## De sirene ligada, quem se escondeu ouve e arranca; mas só uma vez.
func _sirene() -> void:
	var id := _find(func(f: CarFile) -> bool: return not f.bails, ["sedan", "hatch"], "propina")
	var c := await _provoke(AVENUE, id)
	if c == null or not await _lose(c):
		return
	_come_up(c, 38.0)
	car.set_siren_mode(Vehicle.Siren.SOUND)
	await _until(func() -> bool: return _phase() == CarChase.Phase.RUN, 3.0)
	_check(_phase() == CarChase.Phase.RUN, "não ouviu a sirene")
	await _seconds(2.5)
	_check(c.v > 4.0 and c.body.awake.engine_on, "não arrancou (%.1f m/s, %s)" % [c.v, c.why])
	if not await _lose(c):
		return
	_come_up(c, 38.0)
	car.set_siren_mode(Vehicle.Siren.SOUND)
	await _seconds(2.0)
	_check(_phase() == CarChase.Phase.SEARCH, "fugiu pela terceira vez")
	_come_up(c, 14.0)
	await _until(func() -> bool: return police.road.chase() == null, 5.0)
	_check(police.road.stop != null and police.road.stop.fled_how == "achado", "não se entregou")


## Carro furtado, escondido e abandonado: não há com quem conversar, mas o carro volta para o dono.
func _vazio() -> void:
	var id := _find(func(f: CarFile) -> bool: return f.leaves, ["sedan", "hatch", "suv", "van", "picape"], "furto")
	var c := await _provoke(AVENUE, id)
	if c == null or not await _lose(c):
		return
	await _until(func() -> bool: return police.road.stop.checked, 20.0)
	_check(police.road.stop.checked, "a Central não respondeu sobre a placa")
	_check(not c.body.awake.manned, "há alguém no carro abandonado")
	_come_up(c, 14.0)
	await _until(func() -> bool: return police.road.stop == null, 5.0)
	_check(police.road.stop == null and police.last_outcome == "reteve_furto", "desfecho: %s" % police.last_outcome)
	_check(police.is_idle(), "a polícia continua ocupada")


## Ninguém o encontrou: volta a rodar como qualquer um.
func _escapa() -> void:
	var id := _find(func(_f: CarFile) -> bool: return true, ["sedan", "hatch"], "medo")
	var c := await _provoke(AVENUE, id)
	if c == null or not await _lose(c):
		return
	_put_patrol(c.position() + Vector3(0.0, 0.0, 120.0 if c.position().z < 0.0 else -120.0))     # do outro lado do quarteirão
	police.road.chase().search_time = CarChase.SEARCH_TIME - 1.0
	await _until(func() -> bool: return police.road.stop == null, 4.0)
	_check(police.last_outcome == "fuga_carro_escapou", "desfecho: %s" % police.last_outcome)
	await _check_gone(c)


## Sirene desligada é desistência; com gente em risco, é a decisão certa.
func _desiste() -> void:
	for risky: bool in [false, true]:
		var c := await _provoke(AVENUE, _find(func(_f: CarFile) -> bool: return true, ["sedan", "hatch"], "medo"))
		if c == null:
			continue
		var before := int(GameState.reputation.comunidade)
		var chase := police.road.chase()
		chase.scares = 3 if risky else 0
		if not risky:
			chase.hits = 0
		car.set_siren_mode(Vehicle.Siren.OFF)
		await _drive_on(1.0)
		_check(chase.quitting > 0.0 and ui.hud.police._chase_note.text.begins_with("Sirene desligada"), "a HUD não avisa que está desistindo")
		await _until(func() -> bool: return police.road.stop == null, 5.0)
		var wanted: Array = ["fuga_desistiu_risco"] if risky else ["fuga_desistiu", "fuga_desistiu_risco"]
		_check(police.last_outcome in wanted, "desfecho: %s" % police.last_outcome)
		_check(int(GameState.reputation.comunidade) > before or police.last_outcome == "fuga_desistiu", "poupar quem está na rua não contou")
		await _check_gone(c)
		await _clean()


## Trancos da viatura: apertam o cerco, não abrem ocorrência de batida, e quem foge briga para voltar à rua.
func _tranco() -> void:
	var c := await _provoke(AVENUE, _find(func(f: CarFile) -> bool: return not f.bails and f.driver.calm > 0.6, ["sedan"], "medo"))
	if c == null:
		return
	var chase := police.road.chase()
	var before := chase.pressure
	bot.stop()
	var back := 0.0
	for k in 3:
		if not is_instance_valid(chase) or chase.phase != CarChase.Phase.RUN:
			break
		await _until(func() -> bool: return _phase() != CarChase.Phase.RUN or not c.loose and c.lane.junction == null and c.v > 6.0, 14.0)
		if not is_instance_valid(chase) or c.loose:
			break
		car.place(c.position() - c.forward() * (c.half.y + car.dims.z * 0.5 + 1.2) + Vector3(0, 0.08, 0), CityLayout.yaw_from_dir(c.forward()))
		car.release()
		car.start_moving(c.forward() * (c.v + 7.0))
		var had := chase.hits
		await _until(func() -> bool: return _phase() != CarChase.Phase.RUN or police.road.chase().hits > had, 2.5)
		if is_instance_valid(chase):
			_check(chase.hits > had, "tranco %d não contou (%.1f m)" % [k, chase.gap()])
		var t := 0.0
		while t < 15.0 and is_instance_valid(chase) and (c.loose or t < 1.0):
			await _seconds(0.25)
			t += 0.25
		back = maxf(back, t)
		if verbose:
			print("    tranco %d: %.1f s fora da faixa, cerco %.2f, estado %.0f, %s" % [k, t, chase.pressure if is_instance_valid(chase) else -1.0,
				c.body.awake.condition if c.body.awake != null else -1.0, "de volta" if not c.loose else "solto"])
	_check(police.road.crash == null, "virou ocorrência de batida")
	if is_instance_valid(chase) and chase.phase == CarChase.Phase.RUN:
		_check(chase.pressure > before + 0.1, "os trancos não apertaram o cerco")
		_check(not c.loose, "não voltou para a rua")
	else:
		_check(police.road.stop != null and police.road.stop.fled_how in ["bateu", "cercado", "rendeu"], "a fuga acabou sem motivo")


## O carro em fuga atropela alguém: não é Ventura quem responde por isso, mas parar ou seguir é decisão dele.
func _atropela() -> void:
	for stays: bool in [true, false]:
		var c := await _provoke(AVENUE, _find(func(f: CarFile) -> bool: return not f.bails and f.complaint == "", ["sedan", "hatch"], "medo"))
		if c == null:
			continue
		var stop := police.road.stop
		var n := session.crowd.borrow(session.crowd.appearance_of_row(3), "centro")
		n.place(car.global_position + car.global_transform.basis.x * 3.0, 0.0, false)
		session.crowd.settle(n)
		n.busy_by = null
		police.road._on_struck(n, c.body.awake, c.forward() * 5.0)
		var a := police.road.accident
		if not _check(a != null and a.is_fugitive() and stop.hurt, "o atropelamento não ficou com quem foge"):
			continue
		var before := int(GameState.reputation.comunidade)
		var hits := GameState.service_total("atropelamentos")
		if stays:
			car.set_siren_mode(Vehicle.Siren.LIGHTS)
			car.release()
			car.start_moving(Vector3.ZERO)
			session.driving.leave()
			await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 8.0)
			_near(n)
			await _until(func() -> bool: return a.npc_prompt(n) == "Socorrer", 3.0)
			a.npc_interacted(n, player)
			await _until(func() -> bool: return police.road.accident == null, 9.0)
			_check(police.last_outcome == "socorreu_fuga" and int(GameState.reputation.comunidade) > before, "socorrer não contou: %s" % police.last_outcome)
			await _until(func() -> bool: return _phase() != CarChase.Phase.RUN, 15.0)
			_check(_phase() != CarChase.Phase.RUN, "a fuga não esfriou enquanto ele socorria")
			await _clean()
			continue
		_put_patrol(c.position() - c.forward() * 30.0 if c.position().distance_to(a.place) > 110.0 else Vector3(200.0, 0.0, -100.0))
		await _until(func() -> bool: return police.road.accident == null, 6.0)
		_check(int(GameState.reputation.comunidade) < before and GameState.service_total("atropelamentos") == hits and car.locked == "",
			"seguir em frente: %s, bloqueio '%s'" % [police.last_outcome, car.locked])
		_check(is_instance_valid(stop) and stop.talk == null, "a parada sumiu")
		var talk := StopTalk.new(stop)
		_check(talk.faults().begins_with("atropelou") and bool(talk.reason().guilty), "quem dirige não responde pelo atropelamento: %s" % talk.reason())
		await _clean()


## Interrupções em cada momento: nada fica preso, nem Ventura, nem o carro, nem a pessoa.
func _interrompe() -> void:
	var guests := session.crowd.guests.size()
	for moment in 4:
		var c := await _provoke(AVENUE, _find(func(f: CarFile) -> bool: return f.bails and not f.leaves, ["sedan", "hatch", "suv", "van", "picape"], "furto"))
		if c == null:
			continue
		if moment == 1:
			await _lose(c)
		elif moment >= 2:
			police.road.chase().pressure = 1.0
			await _until(func() -> bool: return police.road.stop.phase == TrafficStop.Phase.BAILING, 12.0)
			if moment == 3:
				await _until(func() -> bool: return police.pursuit != null, 8.0)
				await _seconds(1.0)
		if session.player.ride != null:          # no embalo, ela bateria no carro que parou: outra cena, e com razão
			car.place(car.global_position + car.global_transform.basis.z * 16.0 + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(-car.global_transform.basis.z))
		police.reset()
		await _seconds(0.5)
		_check(police.is_idle() and police.road.stop == null and police.pursuit == null, "momento %d: a perseguição continua" % moment)
		_check(session.crowd.guests.size() == guests, "momento %d: sobrou gente da cena" % moment)
		_check(not c.tended and (c.trip == null or not c.trip.needed), "momento %d: o carro ficou preso" % moment)
		_check(not session.camera_rig.chase and not WorldRegistry.markers.has(CarChase.MARKER), "momento %d: sobrou alguma coisa" % moment)
		await _clean()


func _avenidas() -> void:
	await _through_town([0, 1, 3])


func _ruas() -> void:
	await _through_town([2, 4, 5])


## Com o trânsito normal, em lugares diferentes: a fuga anda pela cidade, dá para acompanhar e tem fim.
func _through_town(places: Array) -> void:
	var sums := {}
	for i: int in places:
		var why: String = ["medo", "carteira", "propina"][i % 3]
		var id := _find(func(f: CarFile) -> bool: return not f.bails and (i % 2 == 0) == (f.driver.calm > 0.5), ["sedan", "hatch", "suv"], why)
		var c := await _provoke(PLACES[i], id, true)
		if c == null:
			continue
		var r := await _hunt(c, 240.0)
		print("  %s: %s (%s) em %.0f s, %.0f m, até %.0f km/h; perto %.0f%%, média %.0f m, máximo %.0f; %d buscas, %d trancos, %d sustos, toques %.1f s" % [
			str(PLACES[i]), r.fim, r.como, r.t, r.km, r.topo, 100.0 * r.perto / r.t, r.media, r.longe, r.buscas, r.trancos, r.sustos, r.toques])
		sums[r.fim] = int(sums.get(r.fim, 0)) + 1
		_check(r.fim != "", "a fuga não acabou")
		await _clean()
	print("  desfechos: %s" % sums)
