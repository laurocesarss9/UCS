extends "res://tests/road_test.gd"
## Teste de quem cai de uma moto do trânsito (Traffic.toppled, Accident.add_rider, BikeLift): derrubado pela viatura,
## parado no meio-fio, na fuga ou sozinho; o socorro, com o capacete na cabeça até a ambulância; a batida leve, que é só
## conversa; e a moto caída sem ninguém, que a pessoa levanta.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/fall_test.tscn [-- _derrubada _de_leve ... detalhes]

const CASES := ["_derrubada", "_vai_embora", "_de_leve", "_encostada", "_no_chao", "_montando", "_na_fuga", "_por_quem_foge", "_escorrega", "_de_moto", "_interrompe"]
const CAR_WORDS := ["volante", "janela", "porta", " carro", "cinto", "motorista"]

var said: Array[String] = []           # o que se disse, em voz alta ou por aviso


func _ready() -> void:
	tag = "queda"
	EventBus.subtitle_bark.connect(func(_who: String, text: String, _s: float) -> void: said.append(text))
	EventBus.notification_requested.connect(func(text: String, _kind: String) -> void: said.append(text))
	await _run_cases(CASES)


# ------------------------------------------------------------------ gestos

## Quem está em dia e não foge.
func _rider() -> Dictionary:
	return _find(func(f: CarFile) -> bool: return f.complaint == "" and not f.offers and not f.slow and f.driver.issue.is_empty(), ["moto"])


## A viatura pega a moto `c` por trás, `over` m/s mais depressa do que ela vai, a `aside` metros do eixo dela, e freia.
func _ram(c: TrafficCar, over: float, aside: float = 0.0, brake: bool = true) -> void:
	bot.stop()
	var ahead := c.forward()
	var from := c.position() - ahead * (c.half.y + car.dims.z * 0.5 + 1.0) + Vector3(-ahead.z, 0.0, ahead.x) * aside
	car.place(from + Vector3(0, 0.08, 0), CityLayout.yaw_from_dir(ahead))
	car.release()
	car.start_moving(ahead * (c.v + over))
	await _until(func() -> bool: return police.road.accident != null or police.road.crash != null, 3.0)
	if brake:
		session.driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": true}


## A pessoa caiu mesmo: sentada no chão, de capacete, fora do caminho e de cima da moto, que ficou deitada e vazia.
func _check_down(c: TrafficCar) -> NPC:
	var a := police.road.accident
	if not _check(a != null and a.victims.size() == 1, "ninguém para socorrer"):
		return null
	var n: NPC = a.victims[0].npc
	_check(n.visible and n.seating == null and n.rig.has_helmet(), "quem caiu: à vista %s, montado %s, de capacete %s" % [n.visible, n.seating != null, n.rig.has_helmet()])
	var jump := 0.0
	var at := n.global_position
	for k in 150:
		await get_tree().physics_frame
		jump = maxf(jump, n.global_position.distance_to(at))
		at = n.global_position
	var moto := c.body.awake as Motorcycle
	var on_bike := Fleet.touching(moto.footprint(), moto.footprint_half(), Transform3D(Basis(), at + Vector3(0, 0.3, 0)), Vector3(0.2, 0.3, 0.2), 0.0)
	if verbose:
		print("    caiu a %.1f m/s: foi parar a %.1f m da moto, a %.1f da viatura, passo de até %.2f m, %s; a moto parada %s" % [moto.threw.length(),
			at.distance_to(moto.global_position), car.mover.gap(at), jump, "grave" if a.grave else "leve", moto.is_parked()])
	_check(n.rig.pose == "wounded" and n.rig.has_helmet() and at.y < 0.35, "não está sentado no chão: %s em %s" % [n.rig.pose, at])
	_check(jump < 0.45, "pulou %.2f m de um quadro para o outro" % jump)
	_check(car.mover.gap(at) > 0.05 and not on_bike, "ficou debaixo da viatura ou da moto (%.2f m, %s)" % [car.mover.gap(at), on_bike])
	_check(moto.is_down() and c.down and not moto.manned and moto.visual.lights & FleetCar.DRIVER == 0 and not moto.engine_on, "a moto caída ainda tem alguém ou o motor ligado")
	_check(moto.visual.lights & (Vehicle.Light.LEFT | Vehicle.Light.RIGHT) == 0, "a moto caída liga o alerta")
	return n


## Ventura desce, chega perto e fica com a pessoa até a ambulância estar a caminho.
func _help_out(n: NPC, outcome: String) -> void:
	bot.stop()
	session.driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": true}
	await _until(func() -> bool: return absf(car.speed) < 0.4, 6.0)
	session.driving.autopilot = {}
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 9.0)
	_near(n)
	await _seconds(0.4)
	var a := police.road.accident
	if not _check(a != null and a.npc_prompt(n) == "Socorrer", "sem o convite para socorrer"):
		return
	a.npc_interacted(n, player)
	await _until(func() -> bool: return police.road.accident == null, 9.0)
	_check(police.road.accident == null and police.last_outcome.begins_with(outcome), "desfecho: %s" % police.last_outcome)
	_check(_is_free(), "Ventura ficou preso na cena (%s)" % player.rig.pose)


func _last_note() -> String:
	return String(GameState.service.registros[0].texto) if not (GameState.service.registros as Array).is_empty() else ""


## Nada do que se disse fala de carro com quem está de moto.
func _check_words(texts: Array[String] = said) -> void:
	for t in texts:
		for w: String in CAR_WORDS:
			_check(not (" " + t.to_lower()).contains(w), "falou em '%s' de quem está de moto: '%s'" % [w.strip_edges(), t])


# ------------------------------------------------------------------ casos

## Em cheio, por trás e de quina, devagar e depressa. Socorrido, o capacete só sai com o socorrista; e a moto some quando
## ninguém está vendo.
func _derrubada() -> void:
	for hit: Dictionary in [{"over": 7.0}, {"over": 12.0, "aside": 0.7}, {"over": 11.0, "aside": -0.5}]:
		var c := await _stage(AVENUE, _rider())
		if c == null:
			continue
		said.clear()
		var runs := GameState.service_total("atropelamentos")
		var crashes := GameState.service_total("batidas")
		var rep := int(GameState.reputation.comunidade)
		await _ram(c, hit.over, hit.get("aside", 0.0))
		var n := await _check_down(c)
		if n == null:
			await _clean()
			continue
		_check(police.road.accident.cause == Accident.Cause.PATROL and police.road.accident.patrol == car, "não é Ventura quem responde")
		_check(GameState.service_total("batidas") == crashes + 1 and GameState.service_total("atropelamentos") == runs, "a folha contou errado")
		_check(said.any(func(t: String) -> bool: return t.contains("derrubou uma pessoa da moto")), "o aviso não diz o que houve: %s" % str(said))
		_check(ui.hud.police._status.visible and ui.hud.police._status_title.text == "QUEDA DE MOTO", "a ocorrência na tela: '%s'" % ui.hud.police._status_title.text)
		await _help_out(n, "socorreu")
		_check(int(GameState.reputation.comunidade) < rep and car.locked == "", "derrubar não pesou, ou bloqueou a viatura")
		_check(_last_note().begins_with("Moto derrubada"), "anotou: '%s'" % _last_note())
		_check_words()
		_check(n.rig.has_helmet(), "Ventura tirou o capacete")
		var who := n.person_seed
		if hit.over == 7.0:
			_check(get_tree().get_first_node_in_group(Aftermath.GROUP) != null, "ninguém chamou a ambulância")
			await _until(func() -> bool: return _is_gone(n, who) or not n.rig.has_helmet(), 120.0)
			_check(_is_gone(n, who) or not n.rig.has_helmet(), "o socorrista não tirou o capacete")
			await _until(func() -> bool: return _is_gone(n, who), 40.0)
			_check(_is_gone(n, who), "a ambulância não levou a pessoa")
			_put_far()
			await _until(func() -> bool: return not traffic.cars.has(c), 40.0)
			_check(not traffic.cars.has(c), "a moto caída ficou na rua para sempre (cuidada %s, à vista %s)" % [c.tended, traffic.sees(c)])
		await _clean()


## Ventura a pé, do outro lado do bairro.
func _put_far() -> void:
	player.global_position = Vector3(200.0, 0.3, 226.0)
	player.reset_physics_interpolation()


## Seguir em frente é fugir do local: a Corregedoria bloqueia a viatura.
func _vai_embora() -> void:
	var c := await _stage(AVENUE, _rider())
	if c == null:
		return
	await _ram(c, 8.0, 0.0, false)
	if await _check_down(c) == null:
		return
	said.clear()
	_put_patrol(Vector3(200.0, 0.0, 26.0))
	await _until(func() -> bool: return police.road.accident == null, 6.0)
	_check(police.last_outcome == "fugiu" and car.locked != "", "foi embora e nada aconteceu (%s)" % police.last_outcome)
	_check(_last_note().begins_with("Moto derrubada"), "anotou: '%s'" % _last_note())
	await _seconds(6.0)
	_check_words()
	_check(not c.tended, "a moto continua presa à cena")


## Um tranco que não derruba é uma batida comum: a pessoa desce, deixa o capacete no banco e conversa. Depois monta e vai.
func _de_leve() -> void:
	for act: String in ["assumir", "empurrar"]:
		var c := await _stage(AVENUE, _rider())
		if c == null:
			continue
		said.clear()
		await _ram(c, 3.2)
		var crash := police.road.crash
		if not _check(crash != null and police.road.accident == null, "um tranco leve não virou conversa (%s)" % ("queda" if police.road.accident != null else "nada")):
			await _clean()
			continue
		_help_words(crash)
		bot.stop()
		session.driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": true}
		await _until(func() -> bool: return absf(car.speed) < 0.4, 6.0)
		session.driving.autopilot = {}
		session.driving.leave()
		await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 9.0)
		await _until(func() -> bool: return crash.phase == CarCrash.Phase.WAITING, 12.0)
		var moto := c.body.awake as Motorcycle
		var n := crash.npc
		if not _check(crash.phase == CarCrash.Phase.WAITING and n != null, "não desceu para conversar (fase %d)" % crash.phase):
			await _clean()
			continue
		_check(n.seating == null and not n.rig.has_helmet() and moto.stand > 0.99 and moto._helmet.visible and not moto.manned, "não deixou a moto no descanso e o capacete no banco")
		_near(n)
		await _seconds(0.4)
		said.append(crash.npc_prompt(n))
		said.append(crash.status_text())
		_check(crash.npc_prompt(n).begins_with("Falar com"), "sem convite para conversar")
		crash.npc_interacted(n, player)
		await _advance_to_choice()
		await _say("perguntar")
		for l: Dictionary in crash._lines.values():
			said.append(String(l.text))
			for o: Dictionary in l.get("choices", []):
				said.append(String(o.text))
		await _choose(act)
		await _advance_to_end(12.0)
		_check(police.last_outcome == "" or police.road.crash != null or police.last_outcome.begins_with("batida"), "desfecho: %s" % police.last_outcome)
		await _until(func() -> bool: return police.road.crash == null, 16.0)
		_check(police.road.crash == null and moto.manned and not moto._helmet.visible, "não montou de novo")
		if act == "empurrar":
			_check(_last_note().contains("pilotava a moto"), "anotou: '%s'" % _last_note())
		_check_words()
		var from := c.position()
		await _until(func() -> bool: return c.position().distance_to(from) > 4.0, 50.0)
		_check(c.position().distance_to(from) > 4.0 and not c.tended, "não foi embora (%s)" % c.why)
		await _clean()


func _help_words(crash: CarCrash) -> void:
	said.append(crash.status_text())
	said.append(crash._line("batida/guincho"))


## Mandada encostar e atropelada por quem mandou: a parada acaba, e a pessoa que esperava é a que está no chão.
func _encostada() -> void:
	var c := await _stage(AVENUE, _rider())
	if c == null or not await _pull_over(c):
		return
	var waits := police.road.stop.npc
	_check(waits.seating != null, "não esperou montado")
	# encostar de leve no para-choque não derruba quem está com o pé no chão
	car.place(c.position() - c.forward() * (c.half.y + car.dims.z * 0.5 + 0.5) + Vector3(0, 0.08, 0), CityLayout.yaw_from_dir(c.forward()))
	car.release()
	car.start_moving(c.forward() * 1.3)
	await _seconds(2.0)
	_check(police.road.accident == null and police.road.stop != null and not c.down, "um toque de 5 km/h derrubou a moto")
	await _ram(c, 8.0)
	var n := await _check_down(c)
	_check(n == waits, "quem caiu não é quem esperava")
	_check(police.road.stop == null, "a parada continua")
	if n != null:
		await _help_out(n, "socorreu")
	_check(police.is_idle(), "a polícia continua ocupada")


## A moto cai enquanto a pessoa conversa na calçada: ninguém se machucou. No fim ela a levanta, monta e vai embora.
func _no_chao() -> void:
	for where: Vector3 in [AVENUE, NARROW]:
		var c := await _talk_to(_rider(), Motorist.Habit.NONE, where)
		if c == null:
			await _clean()
			continue
		var stop := police.road.stop
		var npc := stop.npc
		var moto := stop.car as Motorcycle
		moto.fall(1.0 if where == AVENUE else -1.0, Vector3.ZERO)
		await _seconds(1.0)
		_check(moto.is_down() and police.road.accident == null and police.road.stop == stop, "a moto vazia que caiu virou acidente")
		await _say("encerrar")
		await _say("orientar" if _acts().has("orientar") else "liberar")
		await _until(func() -> bool: return npc.rig.pose == "heave", 14.0)
		_check(npc.rig.pose == "heave" and npc.rig.reach.size() == 2, "não a ergueu (pose %s, a %.1f m, %s)" % [npc.rig.pose, npc.global_position.distance_to(moto.global_position), npc.is_walking()])
		await _until(func() -> bool: return not c.down, 4.0)
		_check(not moto.is_down() and not c.down, "a moto continua no chão")
		await _until(func() -> bool: return police.road.stop == null, 16.0)
		_check(moto.manned and moto.engine_on, "não saiu montado")
		await _check_gone(c)
		await _clean()


## Derrubada enquanto a pessoa monta: com o capacete ainda na mão, ela a levanta e começa outra vez; já montada, cai junto.
func _montando() -> void:
	for late: bool in [false, true]:
		var c := await _talk_to(_rider(), Motorist.Habit.NONE, AVENUE)
		if c == null:
			await _clean()
			continue
		var stop := police.road.stop
		var npc := stop.npc
		var moto := stop.car as Motorcycle
		await _say("encerrar")
		await _say("orientar" if _acts().has("orientar") else "liberar")
		await _until(func() -> bool: return npc.seating != null and (moto._mounted if late else (npc.seating as Saddle)._dress > 0.4), 14.0)
		_check(npc.seating != null and moto._mounted == late, "não chegou a montar")
		moto.fall(-1.0, Vector3.ZERO)
		await _seconds(0.3)
		if late:
			var n := await _check_down(c)
			_check(n == npc and police.road.stop == null, "caiu junto e ninguém percebeu")
			await _clean()
			continue
		_check(police.road.accident == null and police.road.stop == stop and npc.seating == null, "caiu antes de montar e virou acidente")
		await _until(func() -> bool: return police.road.stop == null, 24.0)
		_check(police.road.stop == null and not moto.is_down() and moto.manned, "não levantou a moto e montou (pose %s, caída %s)" % [npc.rig.pose, moto.is_down()])
		await _check_gone(c)
		await _clean()


## Derrubar quem foge acaba com a fuga do pior jeito: a conta é de Ventura.
func _na_fuga() -> void:
	var c := await _provoke(AVENUE, _find(func(f: CarFile) -> bool: return not f.bails, ["moto"], "medo"))
	if c == null:
		return
	await _drive_on(2.0)
	if police.road.chase() == null:
		print("  a fuga acabou antes da hora: sem o que derrubar")
		return
	said.clear()
	await _ram(c, 8.0)
	var n := await _check_down(c)
	if n == null:
		return
	_check(police.road.accident.cause == Accident.Cause.PATROL, "a conta não ficou com Ventura (%d)" % police.road.accident.cause)
	_check(police.road.stop == null and police.road.chase() == null and not session.camera_rig.chase and not WorldRegistry.markers.has(CarChase.MARKER), "a fuga continua")
	await _help_out(n, "socorreu")


## Derrubada por quem foge: Ventura pode parar e socorrer, e o outro ganha distância; ou seguir atrás dele, e isso pesa.
func _por_quem_foge() -> void:
	for stays: bool in [true, false]:
		var c := await _provoke(AVENUE, _find(func(f: CarFile) -> bool: return not f.bails and f.complaint == "", ["sedan", "hatch"], "medo"))
		if c == null:
			await _clean()
			continue
		var stop := police.road.stop
		var o: TrafficCar = null
		for gap: float in [40.0, 55.0, 70.0, 90.0, -45.0, -70.0]:
			var near := traffic.net.nearest(c.position() + c.forward() * gap, c.forward(), 9.0)
			if o == null and not near.is_empty() and near.lane.junction == null:
				o = traffic.spawn("moto", near.lane, near.s)
		if not _check(o != null, "não surgiu moto na frente de quem foge"):
			await _clean()
			continue
		said.clear()
		await _seconds(0.1)
		var moto := world.fleet.wake(o.body) as Motorcycle
		moto.fall(-1.0, o.forward() * o.v)
		traffic._check_down(o, c.body.awake)
		var a := police.road.accident
		if not _check(a != null and a.is_fugitive() and stop.hurt and police.road.stop == stop, "não ficou com quem foge (causa %s)" % (a.cause if a != null else -1)):
			await _clean()
			continue
		_check(said.any(func(t: String) -> bool: return t.contains("em fuga derrubou uma pessoa da moto")), "aviso: %s" % str(said))
		var before := int(GameState.reputation.comunidade)
		var n: NPC = a.victims[0].npc
		if stays:
			await _help_out(n, "socorreu_fuga")
			_check(int(GameState.reputation.comunidade) > before, "socorrer não contou")
		else:
			_put_patrol(c.position() - c.forward() * 30.0 if c.position().distance_to(a.place) > 110.0 else Vector3(200.0, 0.0, -100.0))
			await _until(func() -> bool: return police.road.accident == null, 6.0)
			_check(police.last_outcome == "seguiu_fuga" and int(GameState.reputation.comunidade) < before and car.locked == "", "seguir em frente: %s" % police.last_outcome)
			_check(is_instance_valid(stop) and stop.talk == null and StopTalk.new(stop).faults().begins_with("atropelou"), "quem foge não responde pelo que fez")
		await _clean()


## Caiu sozinho, fugindo: não é culpa de ninguém, mas ficar ou ir embora ainda é escolha de Ventura. E, socorrida, a
## pessoa conta por que fugia.
func _escorrega() -> void:
	for stays: bool in [true, false]:
		var flight := "carteira" if stays else "propina"
		var c := await _provoke(AVENUE, _find(func(f: CarFile) -> bool: return not f.bails, ["moto"], flight))
		if c == null:
			await _clean()
			continue
		await _drive_on(1.5)
		if police.road.chase() == null:
			await _clean()
			continue
		said.clear()
		var rep := int(GameState.reputation.comunidade)
		var moto := c.body.awake as Motorcycle
		var v := c.forward() * c.v
		moto.release()
		moto.start_moving(v)
		await get_tree().physics_frame
		moto.fall(1.0)
		await _until(func() -> bool: return police.road.accident != null, 1.0)
		var n := await _check_down(c)
		if n == null:
			await _clean()
			continue
		_check(moto.threw.length() > 3.0, "caiu parado (%.1f m/s)" % moto.threw.length())
		_check(police.road.accident.cause == Accident.Cause.SLIP and police.road.stop == null, "causa %d, parada %s" % [police.road.accident.cause, police.road.stop])
		_check(said.any(func(t: String) -> bool: return t.begins_with("Quem fugia caiu da moto")), "aviso: %s" % str(said))
		if stays:
			await _help_out(n, "socorreu_caiu")
			_check(int(GameState.reputation.comunidade) > rep, "socorrer não contou")
			var reasons: Array = PoliceText.node("transito/fuga/motivos/" + flight)
			_check(PoliceText.fitting(reasons, PoliceText.MOTO).any(func(t: String) -> bool: return said.any(func(o: String) -> bool: return o.left(12) == n.person.format(t).left(12))),
				"não contou por que fugia: %s" % str(said))
		else:
			_put_patrol(Vector3(200.0, 0.0, 226.0) if c.position().z < 60.0 else Vector3(200.0, 0.0, -100.0))
			await _until(func() -> bool: return police.road.accident == null, 6.0)
			_check(police.last_outcome == "deixou_caiu" and int(GameState.reputation.comunidade) < rep and car.locked == "", "deixar no chão: %s" % police.last_outcome)
		_check_words()
		await _clean()


## Ventura também está de moto: num tranco médio a dele aguenta; mais forte, caem os dois. Quem responde é ele.
func _de_moto() -> void:
	var patrol := car
	car = session.entities.vehicle("moto_base_1")
	bot = DriveBot.new(session.driving)
	for over: float in [9.0, 17.0]:
		var c := await _stage(AVENUE, _rider())
		if c == null:
			continue
		await _ram(c, over)
		var a := police.road.accident
		if not _check(a != null and a.cause == Accident.Cause.PATROL, "a %.0f m/s: derrubou outra moto e a conta não é dele (%s)" % [over, a.cause if a != null else -1]):
			await _clean()
			continue
		var n: NPC = a.victims[0].npc
		if over < 10.0:
			_check(not (car as Motorcycle).is_down(), "um tranco médio derrubou Ventura")
			await _help_out(n, "socorreu")
		else:
			await _until(func() -> bool: return player.ride == null and session.driving.phase == Driving.Phase.ON_FOOT, 12.0)
			_check(session.driving.phase == Driving.Phase.ON_FOOT and (car as Motorcycle).is_down(), "Ventura não caiu com ela (fase %d)" % session.driving.phase)
			_near(n)
			await _seconds(0.4)
			_check(a.npc_prompt(n) == "Socorrer", "sem o convite para socorrer")
			a.npc_interacted(n, player)
			await _until(func() -> bool: return police.road.accident == null, 9.0)
			_check(police.last_outcome.begins_with("socorreu") and _is_free(), "desfecho: %s (%s)" % [police.last_outcome, player.rig.pose])
		await _clean()
	car = patrol
	bot = DriveBot.new(session.driving)


## Interrompido em cada momento: não sobra gente, nem moto presa, nem Ventura de joelhos.
func _interrompe() -> void:
	var guests := session.crowd.guests.size()
	for moment in 5:
		var c := await _stage(AVENUE, _rider())
		if c == null:
			continue
		await _ram(c, 8.0 if moment < 2 else 3.2)
		if not _check((police.road.accident if moment < 2 else police.road.crash) != null, "momento %d: não aconteceu nada" % moment):
			await _clean()
			continue
		match moment:
			0:
				await _seconds(0.25)                 # ainda escorregando
			1:
				await _seconds(2.5)
				var n: NPC = police.road.accident.victims[0].npc
				session.driving.leave()
				await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 9.0)
				_near(n)
				police.road.accident.npc_interacted(n, player)
				await _seconds(1.6)
			2:
				await _until(func() -> bool: return police.road.crash.phase == CarCrash.Phase.GETTING_OFF, 8.0)
				await _seconds(0.4)
			3:
				await _until(func() -> bool: return police.road.crash.phase == CarCrash.Phase.WAITING, 12.0)
			4:
				await _until(func() -> bool: return police.road.crash.phase == CarCrash.Phase.WAITING, 12.0)
				police.road.crash._end("batida_registrou")
				await _until(func() -> bool: return police.road.crash == null or police.road.crash.npc.seating != null, 12.0)
				await _seconds(0.5)
		police.reset()
		await _seconds(0.5)
		_check(police.is_idle() and police.road.accident == null and police.road.crash == null, "momento %d: a cena continua" % moment)
		_check(session.crowd.guests.size() == guests, "momento %d: sobrou gente da cena (%d, eram %d)" % [moment, session.crowd.guests.size(), guests])
		_check(not c.tended and not WorldRegistry.markers.has(Accident.MARKER) and not WorldRegistry.markers.has(CarCrash.MARKER), "momento %d: sobrou alguma coisa" % moment)
		_check(player.rig.pose in ["idle", "drive"] and (player.control_enabled or player.ride != null), "momento %d: Ventura ficou preso (%s)" % [moment, player.rig.pose])
		await _clean()
