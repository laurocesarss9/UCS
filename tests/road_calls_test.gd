extends "res://tests/road_test.gd"
## Teste dos chamados que se atendem de viatura: o alcance da Central quando Ventura está de carro, o carro com queixa de
## furto rodando pela cidade (CallStolenCar) e a batida entre dois carros (CallCrash).
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/road_calls_test.tscn [-- _furtado_volta _batida_... detalhes vezes=N semente=N]

const CASES := ["_alcance", "_furtado_volta", "_furtado_comprado", "_furtado_engano", "_furtado_familia", "_furtado_calado", "_furtado_solto",
	"_furtado_busca", "_furtado_foge", "_furtado_sirene", "_furtado_iguais", "_furtado_de_novo", "_furtado_tranco", "_furtado_some", "_furtado_desiste",
	"_batida_celular", "_batida_re", "_batida_vaga", "_batida_farol", "_batida_taxi", "_batida_pericia", "_batida_ferida", "_batida_descaso", "_batida_sozinhos",
	"_batida_de_novo", "_batida_transito", "_batida_de_carro", "_batida_desiste"]

var calls: CallDirector


func _ready() -> void:
	tag = "chamados de viatura"
	await _run_cases(CASES)


func _run_cases(cases: Array) -> void:
	police_ready.call_deferred()
	await super(cases)


## A Central deste plantão, assim que ele abrir.
func police_ready() -> void:
	while police == null:
		await get_tree().process_frame
	calls = police.calls


func _ended(outcome: String) -> void:
	_check(calls.state == CallDirector.State.QUIET and calls.last_outcome == outcome, "terminou em '%s', esperado '%s'" % [calls.last_outcome, outcome])


# ------------------------------------------------------------------ alcance

## A pé, a Central só chama para perto; com a viatura à mão, para mais longe, e aí o lugar fica junto da rua.
func _alcance() -> void:
	car.reset()
	car.set_present(true)
	var center := car.global_position
	player.global_position = car.door_point(0)
	_check(calls.on_wheels(), "a viatura está ao lado e não conta")
	var far := 0
	var total := 0
	for wheels: bool in [true, false]:
		car.set_present(wheels)
		_check(calls.on_wheels() == wheels, "com viatura: %s" % calls.on_wheels())
		for kind: String in ["discussao", "mal_subito", "denuncia", "furto", "ronda", "perdida"]:
			for i in 3:
				var s := CallDirector.make(kind)
				police.world_root.add_child(s)
				if s.prepare(calls, kind, center):
					var d := s.place.distance_to(center)
					var off := s.to_road(s.place).length()
					var most := (CallScene.BY_CAR.y if wheels else CallScene.ON_FOOT.y) + (130.0 if kind == "ronda" else 5.0)      # a ronda tem três pontos
					_check(d < most, "%s a %.0f m (viatura: %s)" % [kind, d, wheels])
					_check(d < CallScene.ON_FOOT.y or off < CallScene.OFF_ROAD or kind == "furto", "%s a %.0f m, a %.0f da rua" % [kind, d, off])
					total += int(wheels)
					far += int(wheels and d > CallScene.ON_FOOT.y)
				s.abort()
		for i in 40:
			_check(wheels or calls._draw([]) != "carro_furtado", "chamou para procurar um carro quem está a pé")
	_check(total > 10 and far > total / 4, "de carro, só %d de %d chamados ficam longe" % [far, total])


# ------------------------------------------------------------------ carro furtado

## A Central passa a queixa, Ventura atende e o carro entra na rua, longe dos olhos dele.
func _queixa(case_id: String) -> CallStolenCar:
	await _at_wheel(AVENUE)
	traffic.enabled = true
	await _seconds(0.3)
	CallBook.forced = {"casos": case_id}
	for i in 12:
		if calls.offer("carro_furtado") and ((calls.scene as CallStolenCar).file.flight != "") == (case_id == "furto_foge"):
			break
		calls.cancel()                           # há quem fuja só de medo: aqui, só quando se pede
		await _drive_on(0.3)
	CallBook.forced = {}
	if not _check(calls.state == CallDirector.State.OFFER, "o chamado do carro não foi oferecido"):
		return null
	var s := calls.scene as CallStolenCar
	_check(not s.words.aviso.is_empty() and not CallBook.fill(s.words.aviso, s.words).contains("{"), "aviso: '%s'" % s.words.aviso)
	calls.accept()
	await _until(func() -> bool: return s.car != null, 8.0)
	if not _check(s.car != null, "o carro não entrou na rua"):
		return null
	var c := s.car
	var d := c.position().distance_to(player.global_position)
	_check(d > 120.0 and d < 330.0, "surgiu a %.0f m" % d)
	_check(VehicleCatalog.plate_text(c.body.plate) == s.file.plate and CarFile.of(c, "princesa", world.layout).complaint == s.file.complaint,
		"não é o carro da queixa: %s, %s" % [VehicleCatalog.plate_text(c.body.plate), s.file.plate])
	_check(CarFile.of(c, "centro", world.layout).seed == s.file.seed, "a ficha não é a do carro")
	await _seconds(0.3)
	_check(s.status_text().contains(s.file.plate) and calls.status_text() == s.status_text(), "HUD: '%s'" % calls.status_text())
	var m: Dictionary = WorldRegistry.markers.get("chamado", {})
	_check(str(m.get("kind", "")) == "area" and Vector3(m.position).distance_to(c.position()) < CallStolenCar.AREA.x + 15.0, "a área não mostra onde ele está")
	return s


## Põe a viatura atrás do carro da queixa, numa rua só dos dois, e espera Ventura reconhecê-lo.
func _alcanca(s: CallStolenCar, gap: float = 20.0) -> bool:
	var c := s.car
	traffic.enabled = false
	for o in traffic.cars.duplicate():
		if o != c:
			traffic.drop(o)
	bot.stop()
	await _until(func() -> bool: return c.lane.junction == null and c.lane.length > 50.0 and c.s > gap + 6.0 and c.s < c.lane.length - 14.0, 120.0)
	if not _check(c.lane.junction == null and c.s > gap + 6.0, "o carro não passou por uma rua boa (faixa %d, a %.0f de %.0f m, %s)" % [c.lane.id, c.s, c.lane.length, c.why]):
		return false
	world.streamer.ensure_loaded(c.position())
	car.place(c.lane.at(c.s - gap) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(c.lane.dir))
	car.release()
	car.start_moving(c.lane.dir * maxf(c.v, 3.0))
	session.camera_rig.snap_behind(CityLayout.yaw_from_dir(c.lane.dir))
	bot.tail(c, 7.0)
	var t := 0.0
	while t < 6.0 and not s.found:
		await get_tree().physics_frame
		t += STEP
		bot.tick(STEP)
	return _check(s.found, "Ventura não reconheceu o carro, a %.0f m dele" % car.global_position.distance_to(c.position()))


## Da queixa no rádio até a conversa pela janela.
func _ate_a_janela(case_id: String) -> CallStolenCar:
	var s := await _queixa(case_id)
	if s == null or not await _alcanca(s):
		return null
	_check(not WorldRegistry.markers.has("chamado") and WorldRegistry.markers.has(CallStolenCar.MARKER), "achado o carro, o mapa não o mostra")
	if not await _pull_over(s.car):
		return null
	_check(police.road.stop.checked and police.road.stop.record_text() == "QUEIXA DE FURTO", "a queixa não veio com a ordem: '%s'" % police.road.stop.record_text())
	_check(not WorldRegistry.markers.has(CallStolenCar.MARKER), "sobrou a marca do carro durante a parada")
	await _seconds(0.5)
	if not await _to_window():
		return null
	_check(_acts()[0] == "queixa", "escolhas: %s" % str(_acts()))
	return s


## Depois do desfecho não sobra marca, e o que a Central diz não tem marcador à mostra.
func _fechou(outcome: String, expects: String = "") -> void:
	await _until(func() -> bool: return calls.state == CallDirector.State.QUIET, 20.0)
	_ended(outcome)
	for id: String in ["chamado", CallStolenCar.MARKER]:
		_check(not WorldRegistry.markers.has(id), "sobrou a marca '%s'" % id)
	if expects != "":
		_check(expects in _said, "a Central não disse '%s': %s" % [expects, _said])


var _said := ""                        # o que passou pelo rádio desde o último _escuta()


func _escuta() -> void:
	_said = ""
	if not EventBus.subtitle_bark.is_connected(_ouviu):
		EventBus.subtitle_bark.connect(_ouviu)


func _ouviu(_who: String, text: String, _seconds_on: float) -> void:
	_said += text + "\n"
	_check(not text.contains("{"), "marcador à mostra: %s" % text)


## Furtado de verdade: perguntou, a Central confirmou, o carro fica.
func _furtado_volta() -> void:
	_escuta()
	var s := await _ate_a_janela("furto")
	if s == null:
		return
	var c := s.car
	await _say("queixa")
	await _end_with("reter")
	await _check_kept(c, "reteve_furto")
	await _fechou("recuperado")


## Quem dirige comprou sem saber: são duas pessoas enganadas.
func _furtado_comprado() -> void:
	_escuta()
	var s := await _ate_a_janela("comprou")
	if s == null:
		return
	await _say("queixa")
	await _end_with("reter")
	await _fechou("recuperado")
	await _seconds(9.0)
	_check("duas pessoas" in _said, "a Central não falou da segunda vítima: %s" % _said)


## A queixa é dele mesmo, e ninguém deu baixa.
func _furtado_engano() -> void:
	await _esclarece("engano")


## Pegou emprestado na família, e o bilhete caiu da geladeira.
func _furtado_familia() -> void:
	await _esclarece("parente")


func _esclarece(case_id: String) -> void:
	_escuta()
	var s := await _ate_a_janela(case_id)
	if s == null:
		return
	var c := s.car
	var rep := int(GameState.reputation.comunidade)
	await _say("queixa")
	_check(not police.road.stop.talk.is_stolen() and not _acts().has("queixa"), "depois de conferir, ainda é furtado: %s" % str(_acts()))
	await _say("encerrar")
	await _say("orientar" if _acts().has("orientar") else "liberar")
	await _fechou("esclarecido")
	_check(int(GameState.reputation.comunidade) > rep, "perguntar antes não contou")
	player.global_position = Curb.sidewalk(world.layout, LanePath.curbside(c.lane), c.s, false) + Vector3(0, 0.05, 0)      # sai da frente
	await _until(_is_free, 14.0)                 # ainda fala no rádio
	await _check_gone(c)


## Parou o carro certo e não perguntou nada: a queixa continua valendo.
func _furtado_calado() -> void:
	var s := await _ate_a_janela("engano")
	if s == null:
		return
	await _say("encerrar")
	await _say("orientar" if _acts().has("orientar") else "liberar")
	await _fechou("sem_perguntar")


## Era furtado, e Ventura deixou ir.
func _furtado_solto() -> void:
	var s := await _ate_a_janela("furto")
	if s == null:
		return
	await _say("queixa")
	await _say("encerrar")
	await _say("orientar" if _acts().has("orientar") else "liberar")
	await _fechou("deixou_ir")


## Manda encostar e ele acelera; alcançado, o carro volta para quem é dono, com ou sem alguém correndo a pé.
func _furtado_foge() -> void:
	var s := await _queixa("furto_foge")
	if s == null or not await _alcanca(s):
		return
	_check(s.file.flight != "", "este não foge")
	_check(police.road.pull_over(s.car) != null, "a ordem não foi dada")
	var t := 0.0
	while t < 12.0 and police.road.chase() == null and police.road.stop != null:
		await get_tree().physics_frame
		t += STEP
		bot.tick(STEP)
	if not _check(police.road.chase() != null, "não fugiu"):
		return
	_check(calls.state == CallDirector.State.ACTIVE and not WorldRegistry.markers.has("chamado"), "o chamado não acompanha a fuga")
	await _drive_on(2.0)
	var chase := police.road.chase()
	chase.how = "rendeu"
	police.road.stop.file.bails = true
	chase._close_in("rendeu")
	await _until(func() -> bool: return police.pursuit != null or police.road.stop == null, 12.0)
	if _check(police.pursuit != null, "não saiu correndo"):
		police.pursuit._end("escapou")
	await _fechou("recuperado")


## Chegou com a sirene tocando: quem tem o que temer nem espera a ordem.
func _furtado_sirene() -> void:
	var s := await _queixa("furto_foge")
	if s == null or not await _alcanca(s, 24.0):
		return
	car.set_siren_mode(Vehicle.Siren.SOUND)
	var t := 0.0
	while t < 12.0 and police.road.chase() == null:
		await get_tree().physics_frame
		t += STEP
		bot.tick(STEP)
	if not _check(police.road.chase() != null, "a sirene não espantou o motorista (%s)" % ("parada" if police.road.stop != null else "sem parada")):
		return
	_check(t < 6.0, "levou %.1f s para fugir" % t)
	await _drive_on(1.0)
	car.set_siren_mode(Vehicle.Siren.OFF)
	await _drive_on(CarChase.QUIT + 1.0)
	await _fechou("escapou")


## Há outros iguais na rua, com outra placa e sem queixa.
func _furtado_iguais() -> void:
	var s := await _queixa("furto")
	if s == null:
		return
	var twins := func() -> Array: return traffic.cars.filter(func(c: TrafficCar) -> bool: return s._is_twin(c))
	await _until(func() -> bool: return (twins.call() as Array).size() >= 1, 40.0)
	var list: Array = twins.call()
	if not _check(not list.is_empty(), "nenhum carro igual na rua"):
		return
	var c: TrafficCar = list[0]
	_check(c.body.plate != s.car.body.plate and CarFile.of(c, "princesa", world.layout).complaint == "", "o igual tem a mesma placa, ou também tem queixa")
	_check(not calls.wants_car(c) and calls.wants_car(s.car), "a Central não distingue os dois")
	_escuta()
	await _until(func() -> bool: return c.lane.junction == null and c.s > 16.0 and c.s < c.lane.length - 6.0 and c.body.awake == null, 40.0)
	car.place(c.lane.at(c.s - 14.0) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(c.lane.dir))
	session.camera_rig.snap_behind(CityLayout.yaw_from_dir(c.lane.dir))
	await _until(func() -> bool: return VehicleCatalog.plate_text(c.body.plate) in _said, 3.0)
	_check(VehicleCatalog.plate_text(c.body.plate) in _said and not s.found, "Ventura não reparou na placa do igual: '%s'" % _said)


## Como quem joga: dirige até a área marcada, no trânsito de verdade, até reconhecer a placa. Aqui conta a busca, e não o
## volante do robô: se ele esbarra em alguém ou fica preso na fila, segue adiante como quem dirige melhor.
func _furtado_busca() -> void:
	var s := await _queixa("furto")
	if s == null:
		return
	var goal := Vector3.INF
	var t := 0.0
	var still := 0.0
	bot.cruise = 15.0
	bot.careful = true
	while t < CallStolenCar.LIMIT and calls.scene == s and not s.found:
		await get_tree().physics_frame
		t += STEP
		bot.tick(STEP)
		_forgive()
		still = still + STEP if absf(car.speed) < 0.6 else 0.0
		if still > STUCK:
			still = 0.0
			_skip_ahead()
		var m: Dictionary = WorldRegistry.markers.get("chamado", {})
		if not m.is_empty() and (m.position != goal or bot.done):
			var to: Vector3 = m.position if m.position != goal else s.place + Vector3(randf_range(-60, 60), 0, randf_range(-60, 60))
			goal = m.position
			bot.go(traffic.net, to)
		if verbose and int(t / 20.0) != int((t - STEP) / 20.0):
			print("      %3.0f s: a %.0f m do carro (ele a %.0f km/h, %s), viatura a %.0f km/h em %s, área em %s" % [t, s.car.position().distance_to(car.global_position),
				s.car.v * 3.6, s.car.why, car.speed * 3.6, car.global_position.round(), goal.round()])
	bot.cruise = 13.0
	bot.careful = false
	if verbose:
		print("    achou: %s, em %.0f s" % [calls.scene == s and s.found, t])
	_check(calls.scene == s and s.found, "rodando pela área, não achou o carro em %.0f s" % t)


const STUCK := 7.0


## Batida ou susto no caminho não viram cena neste teste.
func _forgive() -> void:
	if police.road.crash != null:
		var hit := police.road.crash.other
		police.road.crash.cancel()
		if hit != (calls.scene as CallStolenCar).car:
			traffic.drop(hit)
		car.repair()
	if police.road.accident != null:
		police.road.accident.cancel()


## Uns metros adiante no caminho do robô, onde couber a viatura.
func _skip_ahead() -> void:
	var run := 0.0
	for k in range(bot._i, bot.path.size() - 1):
		var d := bot.path[k + 1] - bot.path[k]
		run += d.length()
		if run < 14.0 or d.length() < 0.2 or not bot._hits(car, bot.path[k], d.normalized()).is_empty():
			continue
		if RoadMover.near(bot.path[k], 7.0).any(func(m: RoadMover) -> bool: return m != car.mover):
			continue
		car.place(bot.path[k] + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(d.normalized()))
		car.release()
		return


## Mandou encostar e foi embora: ele segue rodando, e a busca continua.
func _furtado_de_novo() -> void:
	var s := await _queixa("furto")
	if s == null or not await _alcanca(s) or not await _pull_over(s.car):
		return
	var c := s.car
	car.place(traffic.net.nearest(NARROW).lane.at(20.0) + Vector3(0, 0.1, 0), 0.0)
	if c.position().distance_to(car.global_position) < 90.0:
		car.place(traffic.net.nearest(Vector3(200, 0, -100)).lane.at(20.0) + Vector3(0, 0.1, 0), 0.0)
	await _until(func() -> bool: return police.road.stop == null, 90.0)
	_check(police.last_outcome == "largou" and calls.state == CallDirector.State.ACTIVE, "largou o carro: %s, chamado %d" % [police.last_outcome, calls.state])
	await _until(func() -> bool: return calls.scene != s or c.trip is Roam and WorldRegistry.markers.has("chamado"), 40.0)
	if not _check(calls.scene == s, "o chamado acabou em '%s'" % calls.last_outcome):
		return
	_check(traffic.cars.has(c) and c.trip is Roam and not s.found and WorldRegistry.markers.has("chamado"), "a busca não continuou (viagem %s, na rua %s, achado %s, marca %s, %s a %.1f m/s, a %.0f m de Ventura)" % [
		c.trip.get_script().get_global_name() if c.trip != null else "nenhuma", traffic.cars.has(c), s.found, WorldRegistry.markers.has("chamado"), c.why, c.v,
		c.position().distance_to(player.global_position)])


## Bateu nele: vira parada, não acidente.
func _furtado_tranco() -> void:
	var s := await _queixa("furto")
	if s == null or not await _alcanca(s, 14.0):
		return
	bot.stop()
	car.start_moving(-car.global_transform.basis.z * (s.car.v + 9.0))
	session.driving.autopilot = {"accel": 1.0}
	await _until(func() -> bool: return police.road.stop != null or police.road.crash != null, 8.0)
	session.driving.autopilot = {}
	_check(police.road.crash == null and police.road.stop != null and police.road.stop.other == s.car, "a batida não virou parada")


## Ninguém achou: outra equipe encontra o carro.
func _furtado_some() -> void:
	_escuta()
	var s := await _queixa("furto")
	if s == null:
		return
	var c := s.car
	bot.stop()
	await _until(func() -> bool: return not traffic.sees(c), 20.0)
	s._hunt = CallStolenCar.LIMIT + 1.0
	await _fechou("sumiu")
	_check(not traffic.cars.has(c), "o carro largado continua rodando")


## Desistiu pelo rádio: o carro vira mais um na rua, e a queixa continua no sistema.
func _furtado_desiste() -> void:
	var s := await _queixa("furto")
	if s == null:
		return
	var c := s.car
	calls.give_up()
	_check(calls.state == CallDirector.State.QUIET and c.trip == null and traffic.cars.has(c), "o carro não voltou a ser um qualquer")
	_check(RoadWatch.can_stop(c) and CarFile.of(c, "princesa", world.layout).complaint == "furto", "a queixa sumiu com o chamado")


# ------------------------------------------------------------------ batida entre dois carros

## A Central chama para a batida, Ventura atende e os dois carros surgem, já batidos, longe dos olhos dele. Quem quer
## chegar de outro jeito que não a pé, de um salto, passa `walk` falso.
func _batida(case_id: String, hurt: String = "", walk: bool = true) -> CallCrash:
	car.reset()
	car.set_present(true)
	player.global_position = car.door_point(0) + Vector3(0, 0.05, 0)
	await _seconds(0.3)
	CallBook.forced = {"casos": case_id, "machucado": hurt}
	for i in 12:
		if calls.offer("batida"):
			break
		await _seconds(0.3)
	CallBook.forced = {}
	if not _check(calls.state == CallDirector.State.OFFER, "a batida não foi oferecida"):
		return null
	var s := calls.scene as CallCrash
	_check(String(s._case.id) == case_id and s.hurt == hurt, "caso '%s', ferido '%s'" % [s._case.id, s.hurt])
	_check(not s.status_text().contains("{"), "HUD: '%s'" % s.status_text())
	calls.accept()
	await _until(func() -> bool: return not s.cars.is_empty(), 12.0)
	if not _check(s.cars.size() == 2, "os carros não entraram na rua"):
		return null
	_confere_carros(s)
	if walk and not await _chega(s):
		return null
	return s


func _confere_carros(s: CallCrash) -> void:
	var a: TrafficCar = s.cars.a
	var b: TrafficCar = s.cars.b
	var va := s.vehicle("a")
	var vb := s.vehicle("b")
	_check(a.lane == b.lane and a.lane.count > 1 and a.lane.right == null, "fora da faixa do meio-fio de uma avenida")
	_check(Fleet.touching(va.global_transform, va.dims * 0.5, vb.global_transform, vb.dims * 0.5, 0.02), "os carros não se encostam")
	_check(not Fleet.touching(va.global_transform, va.dims * 0.5, vb.global_transform, vb.dims * 0.5, -0.3), "um carro entrou no outro")
	for k: String in ["a", "b"]:
		var c: TrafficCar = s.cars[k]
		var v := s.vehicle(k)
		_check(v.visual.dent_count() == 1 and v.condition > Traffic.WRECK and v.condition < 70.0 and not v.manned, "o carro %s não parece batido" % k)
		_check(CarFile.of(c, "centro", world.layout).driver.first_name == (s.files[k] as PersonFile).first_name, "quem dirige o carro %s não é quem a placa diz" % k)
		_check(c.position().distance_to(player.global_position) > 70.0, "surgiu a %.0f m" % c.position().distance_to(player.global_position))
		for w in c.lane.walks:
			_check(c.s + c.half.y < w.x or c.s - c.half.y > w.y, "carro %s em cima da faixa de pedestres" % k)


## Põe Ventura na calçada, perto dos carros, e confere quem está em cena.
func _chega(s: CallCrash) -> bool:
	var p := Curb.sidewalk(world.layout, s._lane, s._at - 9.0, false)
	world.streamer.ensure_loaded(p)
	player.global_position = p + Vector3(0, 0.1, 0)
	player.velocity = Vector3.ZERO
	await _until(func() -> bool: return s.entered, 6.0)
	if not _check(s.entered, "a cena não começou"):
		return false
	await _seconds(0.5)
	for k: String in s.people:
		var n := (s.people[k] as NPC).global_position
		_check(absf(n.y - s.ground(n).y) < 0.35 and not world.layout.is_inside_building(n.x, n.z), "%s fora do chão ou dentro de um prédio" % k)
		_check(not world.layout.is_carriageway(n.x, n.z), "%s está no meio da rua" % k)
	_check(s._clues.size() == 3, "%d pistas" % s._clues.size())
	for t: String in [s.status_text()] + s.audience_lines():
		_check(t != "" and not t.contains("{"), "texto: '%s'" % t)
	return true


## Abre a conversa com alguém da cena e vai até as escolhas (ou até o fim, se não houver).
func _ouve(s: CallCrash, key: String) -> bool:
	await _until(func() -> bool: return s.prompt_for(key) != "" and not DialogueManager.is_active(), 6.0)
	var n: NPC = s.people[key]
	_near(n)
	await _seconds(0.15)
	if not _check(n._prompt() != "" and not n._prompt().contains("{"), "sem aviso para falar com %s: '%s'" % [key, n._prompt()]):
		return false
	n._on_interacted(player)
	await _advance(20.0, func() -> bool: return DialogueManager.is_awaiting_choice() or not DialogueManager.is_active())
	return _check(DialogueManager.is_active() or key == "testemunha", "a conversa com %s não abriu" % key)


## Escolhe pela fala a que leva.
func _segue(next: String) -> void:
	var list: Array = DialogueManager.current_line.get("choices", [])
	var i := list.find_custom(func(c: Dictionary) -> bool: return String(c.get("next", "")) == next)
	if not _check(i >= 0, "nenhuma escolha leva a '%s': %s" % [next, list.map(func(c: Dictionary) -> String: return c.text)]):
		DialogueManager.stop()
		return
	_check(list.size() <= DialogueBox.MAX_CHOICES and not String(list[i].text).contains("{"), "escolhas: %s" % str(list.map(func(c: Dictionary) -> String: return c.text)))
	DialogueManager.choose(i)
	await _advance(20.0, func() -> bool: return DialogueManager.is_awaiting_choice() or not DialogueManager.is_active())


## Vai até a pista, confere que de algum lado é ela o alvo (outra pode estar mais perto) e olha.
func _olha(s: CallCrash, id: String) -> void:
	var it: Interactable = s._clues.get(id)
	if not _check(it != null, "não há a pista '%s'" % id):
		return
	var from := s.place
	for k: String in s.cars:
		if it.ignore_body == s.vehicle(k):
			from = s.vehicle(k).global_position
	var out := it.global_position - from
	out.y = 0.0
	var side := s.vehicle("a").global_transform.basis.x if it.ignore_body != null else -out.normalized()
	for turn: float in [0.0, 0.8, -0.8, PI]:
		var at := it.global_position + side.rotated(Vector3.UP, turn) * 0.8
		player.global_position = Vector3(at.x, world.layout.surface_height(at.x, at.z) + 0.05, at.z)
		player.velocity = Vector3.ZERO
		player.rotation.y = CityLayout.yaw_from_dir(it.global_position - player.global_position)
		await _seconds(0.4)
		if player.interactor.current == it:
			break
	var on := player.interactor.current
	_check(on == it, "%s: o alvo é %s, a %.1f m%s" % [id, "nada" if on == null else "'%s' (%s, %s)" % [on.get_prompt(), on.interact_id, on.get_parent().name],
		0.0 if on == null else on.global_position.distance_to(player.global_position), "" if on == it else " (%s)" % _por_que(it)])
	_check(not it.get_prompt().contains("{"), "aviso: %s" % it.get_prompt())
	var before := s._seen.size()
	it.interact(player)
	await _seconds(0.3)
	_check(s._seen.size() == before + 1 and not s._clues.has(id), "a pista '%s' não ficou anotada" % id)


## Por que a pista não é o alvo, para quem lê o registro.
func _por_que(it: Interactable) -> String:
	var i := player.interactor
	var q := PhysicsRayQueryParameters3D.create(i.global_position, it.get_interaction_point(), 1)
	q.exclude = [player.get_rid()] if it.ignore_body == null else [player.get_rid(), it.ignore_body.get_rid()]
	var hit := i.get_world_3d().direct_space_state.intersect_ray(q)
	return "pode agir: %s, conversa: %s, no alcance: %s, disponível: %s, a %.2f m, Ventura em %s, na frente: %s" % [i.can_act(), DialogueManager.is_active(),
		i._candidates.has(it), it.is_available(), it.get_interaction_point().distance_to(i.global_position), player.global_position,
		"nada" if hit.is_empty() else String((hit.collider as Node).name)]


## Os motoristas voltaram para os carros e foram embora, amassados mas inteiros.
func _seguiram(s: CallCrash, keys: Array) -> void:
	var from := s.place
	player.global_position = Curb.sidewalk(world.layout, s._lane, s._at - 12.0, false) + Vector3(0, 0.05, 0)       # fora da pista
	for k: String in keys:
		var c: TrafficCar = s.cars[k]
		await _until(func() -> bool: return c.trip == null and c.position().distance_to(from) > 18.0 or not traffic.cars.has(c), 60.0)
		_check(traffic.cars.has(c) and c.trip == null and c.position().distance_to(from) > 18.0, "o carro %s não foi embora (%s, a %.0f m, viagem %s)" % [k, c.why, c.position().distance_to(from), c.trip != null])
		_check(c.body.awake == null or c.body.awake.manned and c.body.awake.engine_on, "o carro %s foi embora sem ninguém" % k)


## Longe dali a cena se desfaz, e ninguém fica esperando.
func _some(s: CallCrash) -> void:
	var left: Array = s.cars.values().filter(func(c: TrafficCar) -> bool: return traffic.cars.has(c) and c.trip is Stranded)
	var place := s.place
	player.global_position = place + (Vector3(0, 0.2, 150.0) if place.z < 0.0 else Vector3(0, 0.2, -150.0))
	await _until(func() -> bool: return calls._closing.is_empty(), 40.0)
	_check(calls._closing.is_empty(), "a cena não se desfez")
	for c: TrafficCar in left:
		_check(not traffic.cars.has(c), "sobrou um carro batido na rua")
	_check(police.witnesses.watchers().is_empty(), "%d pessoas continuam olhando" % police.witnesses.count)


func _rep() -> Dictionary:
	return {"comunidade": GameState.reputation.comunidade, "corporacao": GameState.reputation.corporacao}


func _mudou(before: Dictionary, community: int, force: int) -> void:
	_check(GameState.reputation.comunidade - before.comunidade == community and GameState.reputation.corporacao - before.corporacao == force,
		"reputação: %+d e %+d, esperado %+d e %+d" % [GameState.reputation.comunidade - before.comunidade, GameState.reputation.corporacao - before.corporacao, community, force])


## Ouve os dois, olha tudo e aponta quem errou, com base no que viu.
func _batida_celular() -> void:
	_escuta()
	var s := await _batida("celular")
	if s == null:
		return
	var before := _rep()
	_check(s.status_text().contains("dois lados"), "HUD: %s" % s.status_text())
	await _ouve(s, "a")
	await _segue("corpo")
	await _segue("detalhe")
	_check(not DialogueManager.current_line.choices.any(func(c: Dictionary) -> bool: return c.next in ["corpo", "detalhe", "chama", "decide"]), "sobrou pergunta, ou já dá para decidir")
	await _segue("end")
	_check(s.status_text().contains("também"), "HUD: %s" % s.status_text())
	await _ouve(s, "b")
	await _segue("end")
	_check(s.status_text().contains("0 de 3"), "HUD: %s" % s.status_text())
	for id: String in ["asfalto", "banco", "freio"]:
		await _olha(s, id)
	_check(s.status_text() == "Diga aos dois o que você viu", "HUD: %s" % s.status_text())
	await _ouve(s, "testemunha")
	_check(s.prompt_for("testemunha") == "", "a testemunha já contou")
	await _ouve(s, "b")
	await _segue("decide")
	await _choose("culpa:b")
	_check(String(s.words.fundamento).contains("marca de freada") and String(s.words.fundamento).contains("celular"), "fundamento: %s" % s.words.fundamento)
	await _advance_to_end(20.0)
	await _fechou("justa")
	_mudou(before, 3, 1)
	await _seguiram(s, ["a", "b"])
	await _some(s)


## Acertou sem olhar nada: vale menos.
func _batida_re() -> void:
	await _decide("re", "a", "chute", 1, 0)


## Apontou quem não tinha culpa.
func _batida_vaga() -> void:
	await _decide("vaga", "b", "errada", -3, 0)


## De noite, um carro aceso e o outro apagado, com marca de pneu no asfalto.
func _batida_farol() -> void:
	world.time_of_day.set_hour(22.0)
	await _seconds(0.5)
	var s := await _batida("farol")
	if s == null:
		return
	_check(s.vehicle("a").visual.lights & Vehicle.Light.HEAD != 0 and s.vehicle("b").visual.lights & Vehicle.Light.HEAD == 0, "os faróis não contam a mesma história")
	_check(s.get_children().any(func(n: Node) -> bool: return n is SkidMarks), "sem marca de freada")
	for id: String in ["botao", "seta", "asfalto"]:
		await _olha(s, id)
	await _ouve(s, "a")
	await _segue("end")
	await _ouve(s, "b")
	await _segue("decide")
	await _choose("culpa:b")
	await _advance_to_end(20.0)
	await _fechou("justa")
	await _seguiram(s, ["a", "b"])


## O táxi parou mal e o outro vinha colado: os dois têm parte.
func _batida_taxi() -> void:
	var s := await _batida("taxi")
	if s == null:
		return
	_check(s.label("a") == "Taxista" and s.label("testemunha").begins_with("Passageir"), "papéis: %s, %s" % [s.label("a"), s.label("testemunha")])
	await _ouve(s, "testemunha")
	await _olha(s, "meio_fio")
	await _ouve(s, "a")
	await _segue("end")
	await _ouve(s, "b")
	await _segue("decide")
	await _choose("culpa:ambos")
	await _advance_to_end(20.0)
	await _fechou("justa")
	await _seguiram(s, ["a", "b"])


func _decide(case_id: String, who: String, outcome: String, community: int, force: int) -> CallCrash:
	var s := await _batida(case_id)
	if s == null:
		return null
	var before := _rep()
	await _ouve(s, "b")
	await _segue("end")
	await _ouve(s, "a")
	await _segue("decide")
	await _choose("culpa:" + who)
	await _advance_to_end(20.0)
	await _fechou(outcome)
	_mudou(before, community, force)
	if outcome != "pericia":
		await _seguiram(s, ["a", "b"])
	return s


## Deixou para a perícia: todos esperam ali, e somem quando ninguém está olhando.
func _batida_pericia() -> void:
	var s := await _decide("celular", "pericia", "pericia", 0, 1)
	if s == null:
		return
	await _seconds(8.0)
	for k: String in ["a", "b"]:
		_check((s.cars[k] as TrafficCar).trip is Stranded and s.has(k) and (s.people[k] as NPC).global_position.distance_to(s.place) < 4.0, "%s não esperou" % k)
	await _some(s)


## Alguém se machucou e diz, se perguntarem: a ambulância leva, e quem ficou ouve a decisão.
func _batida_ferida() -> void:
	var s := await _batida("celular", "a")
	if s == null:
		return
	var before := _rep()
	await _ouve(s, "b")
	await _segue("corpo")
	await _segue("chama")
	_check(not DialogueManager.current_line.choices.any(func(c: Dictionary) -> bool: return c.next == "chama"), "ainda dá para chamar outra ambulância")
	await _segue("end")
	_check((s.people.a as NPC).is_seated(), "quem se machucou não sentou")
	for id: String in ["asfalto", "banco"]:
		await _olha(s, id)
	player.global_position = s.place + s.along * 5.0 + Vector3(0, 0.1, 0)
	await _until(func() -> bool: return not s.has("a"), 110.0)
	if not _check(not s.has("a"), "a ambulância não levou quem se machucou"):
		return
	_check(s.status_text() == "Olhe os carros antes de decidir · pistas: 2 de 3", "HUD: %s" % s.status_text())
	await _ouve(s, "b")
	await _segue("decide")
	await _choose("culpa:a")
	_check(String(s.words.quem_reage) == "b", "quem responde é %s, que não está aqui" % s.words.quem_reage)
	await _advance_to_end(20.0)
	await _fechou("errada")
	_mudou(before, -1, 0)                        # −3 pela decisão, +2 pela ambulância
	await _seconds(6.0)
	_check((s.cars.b as TrafficCar).trip is Stranded, "o carro de trás saiu por cima do da frente")
	await _some(s)


## Ninguém perguntou: a pessoa vai embora machucada, e isso conta.
func _batida_descaso() -> void:
	_escuta()
	var s := await _batida("re", "b")
	if s == null:
		return
	var before := _rep()
	await _ouve(s, "a")
	await _segue("end")
	await _ouve(s, "b")
	await _segue("decide")
	await _choose("culpa:a")
	await _advance_to_end(20.0)
	await _fechou("chute")
	_mudou(before, -1, 0)                        # +1 pela decisão, −2 pelo descaso
	await _until(func() -> bool: return "pescoço" in _said or "doendo" in _said, 8.0)
	_check("pescoço" in _said or "doendo" in _said, "ninguém falou do machucado")


## Ventura só olha: no terceiro empurrão cada um vai embora por conta própria.
func _batida_sozinhos() -> void:
	var s := await _batida("vaga")
	if s == null:
		return
	for i in Quarrel.SHOVES:
		_check(calls.state == CallDirector.State.ACTIVE, "acabou antes da hora")
		s.quarrel.tension = 0.98
		await _until(func() -> bool: return calls.scene == null or s.quarrel.shoves > i, 6.0)
		await _seconds(2.0)
	await _fechou("sozinhos")
	await _seguiram(s, ["b", "a"])


## A viatura acerta um dos carros batidos: ninguém desce para conversar de novo, mas todo mundo viu.
func _batida_de_novo() -> void:
	_escuta()
	var s := await _batida("celular", "", false)
	if s == null:
		return
	var before := _rep()
	var c: TrafficCar = s.cars.b
	world.streamer.ensure_loaded(s.place)
	var dir := c.lane.heading(c.s)                 # atrás dele, e não do meio da faixa: a batida pode tê-lo deixado de lado
	car.place(c.position() - dir * 16.0 + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(dir))
	player.global_position = car.door_point(0) + Vector3(0, 0.05, 0)
	await _seconds(0.5)
	session.driving.enter(car)
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 6.0)
	await _until(func() -> bool: return s.entered, 6.0)
	session.driving.autopilot = {"accel": 1.0}
	car.start_moving(dir * 9.0)
	await _until(func() -> bool: return s._bumped, 6.0)
	session.driving.autopilot = {"accel": -1.0}
	_check(s._bumped and police.road.crash == null, "o tranco não foi notado, ou virou outra batida")
	await _seconds(1.5)
	_mudou(before, -2, -1)
	_check("polícia" in _said or "viatura" in _said, "ninguém reclamou: %s" % _said)
	session.driving.autopilot = {}
	calls.give_up()


## Quem vem pela avenida dá a volta: ninguém fica preso atrás dos dois.
func _batida_transito() -> void:
	var s := await _batida("celular", "", false)
	if s == null:
		return
	var c: TrafficCar = s.cars.b
	var lane := c.lane
	var p := Curb.sidewalk(world.layout, lane, s._at + 30.0, false)
	world.streamer.ensure_loaded(p)
	player.global_position = p + Vector3(0, 0.1, 0)
	var passed := {}
	var longest := 0.0
	var worst := ""
	var clash := ""
	var t := 0.0
	while t < 100.0 or passed.size() < 5 and t < 240.0:      # há avenida em que passa pouca gente
		await get_tree().physics_frame
		t += STEP
		for o: TrafficCar in traffic.on_lane(lane) + traffic.on_lane(lane.left):
			if o.trip is Stranded:
				continue
			if o.s > c.s + 14.0:
				passed[o] = true
			elif o.s < c.s and o.s > c.s - 40.0 and o.waiting > longest and o.why not in ["sinal", "ponto"]:
				longest = o.waiting
				worst = "%s a %.1f m, faixa %d, por '%s'" % [o.kind, c.s - o.s, o.lane.index, o.why]
			for k: String in s.cars:
				var hit: TrafficCar = s.cars[k]
				if Fleet.touching(o.transform(), Vector3(o.half.x, 0.7, o.half.y), hit.transform(), Vector3(hit.half.x, 0.7, hit.half.y), -0.05):
					clash = "%s passou por dentro do carro %s" % [o.kind, k]
	if verbose:
		print("    passaram %d em %.0f s; a maior espera foi de %.0f s (%s)" % [passed.size(), t, longest, worst])
	_check(clash == "", clash)
	_check(passed.size() >= 5, "só %d carros passaram pela batida em %.0f s" % [passed.size(), t])
	# com a outra faixa parada no sinal, não há por onde passar: vale um ciclo inteiro
	_check(longest < 45.0, "alguém esperou %.0f s atrás da batida: %s" % [longest, worst])


## Do volante até a cena, como quem joga: chega pela rua, para atrás, desce e resolve.
func _batida_de_carro() -> void:
	var s := await _batida("taxi", "", false)
	if s == null:
		return
	session.driving.enter(car)
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING and police.partner.is_riding(), 12.0)
	var c: TrafficCar = s.cars.b
	bot.careful = true
	_check(bot.go(traffic.net, c.lane.at(maxf(c.s - 13.0, 2.0))), "sem caminho até a batida")
	var way := PedGraph.length_of(bot.path)
	var t := 0.0
	while t < 60.0 + way / 4.0 and not bot.done and bot.stuck < 20.0 and car.global_position.distance_to(c.position()) > 16.0:
		await get_tree().physics_frame
		t += STEP
		bot.tick(STEP)
	_check(car.global_position.distance_to(c.position()) < 26.0, "não chegou: a %.0f m, em %.0f s, num caminho de %.0f m (%s)" % [car.global_position.distance_to(c.position()), t, way, bot.stuck])
	bot.stop()
	session.driving.autopilot = {"accel": -1.0}
	await _until(func() -> bool: return absf(car.speed) < 0.2, 6.0)
	session.driving.autopilot = {}
	_check(s.entered and calls.status_text() == s.on_wheels(), "HUD ao volante: '%s'" % calls.status_text())
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 8.0)
	await _olha(s, "compras")
	await _ouve(s, "a")
	await _segue("end")
	await _ouve(s, "b")
	await _segue("decide")
	await _choose("culpa:ambos")
	await _advance_to_end(20.0)
	await _fechou("chute")
	await _seguiram(s, ["a", "b"])


## Desistiu pelo rádio: os dois continuam lá até ele se afastar.
func _batida_desiste() -> void:
	var s := await _batida("re")
	if s == null:
		return
	calls.give_up()
	_check(calls.state == CallDirector.State.QUIET and s._clues.is_empty(), "as pistas ficaram")
	await _seconds(3.0)
	_check(s.has("a") and s.has("b"), "quem bateu foi embora sem o carro")
	await _some(s)
