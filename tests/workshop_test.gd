extends "res://tests/road_test.gd"
## O carro de Ventura e a oficina de rua: a vaga nas bases, quem pode dirigir o quê, o estado guardado com a carreira, a
## poeira, a batida paga do bolso e o conserto.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/workshop_test.tscn [-- _vaga _estado ...]

const CASES := ["_vaga", "_volante", "_perto", "_estado", "_poeira", "_salvo", "_batida", "_socorre", "_vai_embora",
	"_oficina", "_orcamento", "_conserto", "_lavagem", "_recusa", "_lembrete"]
const CIVIL := "camiseta_jeans"
const SHOP := "oficina"
const PORTAL := LeaveBot.SHOP          # o pátio dela, entre a calçada e o vão do meio
## O que ninguém diz de Ventura no carro dele: isto é da viatura.
const ON_DUTY_WORDS := "(?i)viatura|farda|corporação|prefixo|carcará 14|sirene|plantão"

var own: OwnCar
var notices: Array[String] = []
var said: Array[String] = []            # o que se ouviu e se leu numa conversa ou no celular


func _ready() -> void:
	tag = "oficina"
	EventBus.notification_requested.connect(func(text: String, _kind: String) -> void: notices.append(text))
	EventBus.subtitle_bark.connect(func(_who: String, text: String, _t: float) -> void: said.append(text))
	DialogueManager.line_started.connect(func(line: Dictionary) -> void:
		said.append(str(line.get("text", "")))
		for c: Dictionary in line.get("choices", []):
			said.append(str(c.text)))
	await _run_cases(CASES)


## Carreira nova, de farda, com o carro na vaga dele.
func _fresh() -> void:
	own = session.own_car
	police.reset()
	GameState.reset()
	session.wardrobe.dress()
	own.car.reset()
	own.restore()
	own.mark()
	session.driving.abandon()
	notices.clear()


func _slot(base: Dictionary) -> Transform3D:
	return world.layout.anchors[base.particular]


## Ventura à paisana, diante da porta do vestiário desta base.
func _off_duty(base: Dictionary) -> void:
	await _face_wall(base.vestiario)
	await session.wardrobe.change(CIVIL)


## Anda até `to` como quem joga, dando a volta no que estiver na frente.
func _walk_to(to: Vector3, limit: float = 30.0) -> bool:
	var stick := BotStick.new(player)
	var t := 0.0
	while t < limit and player.global_position.distance_to(Vector3(to.x, player.global_position.y, to.z)) > 0.8:
		var d := (to - player.global_position) * Vector3(1, 0, 1)
		player.camera_rig.yaw = CityLayout.yaw_from_dir(d.normalized())
		stick.push(d, STEP)
		await get_tree().physics_frame
		t += STEP
	stick.drop()
	await _seconds(0.2)
	return t < limit


func _get_in(v: Vehicle) -> bool:
	player.teleport(v.door_point(0) + Vector3(0, 0.05, 0), v.rotation.y)
	await _seconds(0.3)
	session.driving.enter(v)
	await _until(func() -> bool: return session.driving.is_driving(), 8.0)
	return player.ride == v


# ------------------------------------------------------------------ a vaga e o volante

## Nas duas bases, a folga começa com o carro na vaga pintada, sem encostar em nada. Dá para ir a pé do vestiário até a porta
## dele e sair dirigindo pelo portão.
func _vaga() -> void:
	for base: Dictionary in Garage.bases():
		_fresh()
		_check(not WorldRegistry.markers.has(OwnCar.MARKER), "%s: de farda, o carro está marcado no mapa" % base.id)
		await _off_duty(base)
		var slot := _slot(base)
		_check(GameState.off_duty and own.car.global_position.distance_to(slot.origin) < 0.3 and (-own.car.global_basis.z).dot(-slot.basis.z) > 0.99,
			"%s: de folga, o carro está em %s, e não na vaga" % [base.id, own.car.global_position])
		_check(_marked_here(), "%s: o mapa não diz onde está o carro" % base.id)
		_check(notices.any(func(n: String) -> bool: return n.contains("carro de Ventura")), "%s: ninguém avisou do carro: %s" % [base.id, notices])
		var hits: Array = []
		var note := func(strength: float, _p: Vector3, what: Node) -> void: hits.append("%s (%.1f m/s)" % [what, strength])
		own.car.crashed.connect(note)
		_check(await _walk_to(own.car.door_point(0)), "%s: não chegou a pé ao carro, parou em %s" % [base.id, player.global_position])
		_check(player.interactor.current == null or not player.interactor.current.get_prompt().contains("viatura"), "%s: ao lado do carro, o aviso é de outro veículo" % base.id)
		session.driving.enter(own.car)
		await _until(func() -> bool: return session.driving.is_driving(), 8.0)
		_check(player.ride == own.car, "%s: não entrou no carro (%s)" % [base.id, session.driving.why_not(own.car)])
		_check(not WorldRegistry.markers.has(OwnCar.MARKER), "%s: a marca do carro ficou no mapa com Ventura nele" % base.id)
		bot.follow(PackedVector3Array([own.car.global_position] + LeaveBot.GATES[base.id]))
		var t := 0.0
		while not bot.done and t < 40.0 and bot.stuck < 8.0:
			await get_tree().physics_frame
			t += STEP
			bot.tick(STEP)
		bot.stop()
		_check(bot.done and hits.is_empty(), "%s: não saiu para a rua sem bater: %s, %s" % [base.id, own.car.global_position, hits])
		own.car.crashed.disconnect(note)
		session.driving.leave()
		await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 6.0)
		_check(_marked_here(), "%s: deixado na rua, o carro não está marcado onde ficou" % base.id)


func _marked_here() -> bool:
	return WorldRegistry.markers.has(OwnCar.MARKER) and WorldRegistry.markers[OwnCar.MARKER].position.distance_to(own.car.global_position) < 1.0


## De serviço, só viatura; de folga, só o carro dele. A polícia não o usa como viatura.
func _volante() -> void:
	_fresh()
	_check(session.driving.why_not(car) == "" and session.driving.why_not(own.car).contains("viatura"), "de serviço: '%s'" % session.driving.why_not(own.car))
	_check(not await _get_in(own.car) and player.ride == null, "de serviço, saiu no carro particular")
	_check(PoliceDirector.patrol_car(own.car.global_position, 3.0) == null, "o carro particular passou por viatura")
	await _off_duty(Garage.bases()[0])
	_check(session.driving.why_not(own.car) == "" and session.driving.why_not(car).contains("folga"), "de folga: '%s' e '%s'" % [session.driving.why_not(own.car), session.driving.why_not(car)])
	_check(await _get_in(own.car), "de folga, não entrou no próprio carro")
	own.car.set_siren(true)
	_check(not own.car.siren_on, "o carro particular tem sirene")
	_check(session.driving.autopilot.is_empty(), "o carro está em piloto automático")


## Trocou de roupa com o carro por perto: ele não sai de onde ficou. Longe, espera na vaga; ocupada, ao lado dela.
func _perto() -> void:
	var base: Dictionary = Garage.bases()[0]
	_fresh()
	var near := _slot(base).translated_local(Vector3(-4.0, 0, -9.0)).origin
	own.car.place(near, 0.4)
	await _off_duty(base)
	_check(own.car.global_position.distance_to(near) < 0.5, "o carro estava a %.0f m e mudou de lugar" % near.distance_to(player.global_position))
	_fresh()
	var other := session.entities.vehicle("viatura_base_3")
	own.car.place(Vector3(-60, 0.1, 108), 0.0)
	other.place(_slot(base).origin, 0.0)
	await _seconds(0.2)
	await _off_duty(base)
	var half := VehicleCatalog.half_size(own.car.kind)
	_check(Garage.occupants(own.car.global_transform, half) == [own.car] and own.car.global_position.distance_to(_slot(base).origin) < 7.0,
		"com a vaga ocupada, o carro ficou em %s" % own.car.global_position)
	other.reset()


# ------------------------------------------------------------------ o estado dele

## A batida fica: na lataria, na força do motor e na carreira. A base não conserta, a vaga não conserta, e pior que o limite não
## fica. O quadro de chaves, que o manda embora da vaga de saída, também não.
func _estado() -> void:
	var base: Dictionary = Garage.bases()[0]
	_fresh()
	await _off_duty(base)
	_check(await _get_in(own.car), "não entrou no carro")
	own.car.visual.dent(Vector3(0.4, 0.6, -1.8), Vector3(0, 0, 0.12), 0.6)
	own.car.harm(40.0)
	_check(is_equal_approx(GameState.own_car.condition, 60.0) and GameState.own_car.dents.size() == 1, "a batida não ficou na carreira: %s" % GameState.own_car)
	own.car.harm(500.0)
	_check(is_equal_approx(own.car.condition, OwnCar.LIMP) and own.car.engine_on, "o carro morreu na rua (%.0f)" % own.car.condition)
	session.driving.abandon()
	await session.wardrobe.change(Wardrobe.UNIFORM)
	var patrol := session.entities.vehicle("viatura_base_3")
	patrol.harm(30.0)
	player.teleport(police.yards[0] + Vector3(0, 0.1, 0), 0.0)
	await _until(func() -> bool: return patrol.condition == Vehicle.MAX_CONDITION, 4.0)
	_check(patrol.condition == Vehicle.MAX_CONDITION and is_equal_approx(own.car.condition, OwnCar.LIMP),
		"no pátio, a base deixou a viatura com %.0f e o carro dele com %.0f" % [patrol.condition, own.car.condition])
	own.car.place(world.layout.anchors[base.saida].origin, 0.0)
	await _seconds(0.2)
	GameState.xp = 1000
	_check(session.garage.take("moto", base), "o quadro não entregou a moto com o carro na vaga: %s" % session.garage.why_not(Garage.item("moto"), base))
	_check(own.car.global_position.distance_to(own.car.home()) < 0.3 and is_equal_approx(own.car.condition, OwnCar.LIMP) and own.car.visual.dents_to_array().size() == 1,
		"tirado da vaga de saída, voltou consertado (%.0f, %s)" % [own.car.condition, own.car.visual.dents_to_array()])


## Suja andando, mais no molhado e na terra; parado, não. O máximo é coberto de poeira.
func _poeira() -> void:
	_fresh()
	var grew: Array[float] = []
	for weather: String in ["limpo", "tempestade"]:
		world.weather.set_weather(weather, 0.0)
		world.weather.wetness = 1.0 if weather == "tempestade" else 0.0
		await _off_duty(Garage.bases()[0])
		_check(await _get_in(own.car), "não entrou no carro")
		var l: RoadNetwork.Lane = traffic.net.nearest(AVENUE).lane
		own.car.place(l.at(8.0) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.dir))
		own.car.start_moving(l.dir * 12.0)
		await _seconds(0.3)
		GameState.own_car.dirt = 0.2
		var from := own.car.global_position
		session.driving.autopilot = {"accel": 0.4, "steer": 0.0, "handbrake": false}
		await _seconds(3.0)
		grew.append((GameState.own_car.dirt - 0.2) / own.car.global_position.distance_to(from) * 1000.0)
		session.driving.autopilot = {}
		session.driving.abandon()
		var still: float = GameState.own_car.dirt
		await _seconds(1.0)
		_check(GameState.own_car.dirt == still, "parado, sujou mais")
		await session.wardrobe.change(Wardrobe.UNIFORM)
	world.weather.set_weather("limpo", 0.0)
	world.weather.wetness = 0.0
	_check(absf(grew[0] - OwnCar.PER_KM) < 0.03, "sujou %.2f em 1 km de asfalto seco" % grew[0])
	_check(absf(grew[1] - OwnCar.PER_KM * OwnCar.MUD) < 0.06, "sujou %.2f em 1 km de asfalto molhado" % grew[1])


## Vai e volta da partida salva; a de antes do carro abre com ele inteiro; número estragado não quebra nada.
func _salvo() -> void:
	_fresh()
	GameState.own_car.dirt = 0.8
	own.restore()
	own.car.visual.dent(Vector3(0.4, 0.6, -1.8), Vector3(0, 0, 0.12), 0.6)
	own.car.harm(30.0)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	_fresh()
	_check(own.car.condition == Vehicle.MAX_CONDITION and own.car.visual.dents_to_array().is_empty(), "carreira nova, carro velho")
	GameState.from_dict(saved)
	own.restore()
	_check(is_equal_approx(own.car.condition, 70.0) and own.car.visual.dents_to_array().size() == 1 and is_equal_approx(own.car.dirt, 0.8),
		"aberta a partida, o carro está com %.0f, %s e sujeira %.2f" % [own.car.condition, own.car.visual.dents_to_array(), own.car.dirt])
	saved.erase("own_car")
	GameState.from_dict(saved)
	_check(GameState.own_car.condition == 100.0 and GameState.own_car.dents.is_empty(), "a partida de antes do carro abriu com %s" % GameState.own_car)
	for bad: Variant in ["quebrado", {}, {"condition": -5, "dirt": 9, "dents": "x"}]:
		saved.own_car = bad
		GameState.from_dict(saved)
		own.restore()
		_check(own.car.condition >= OwnCar.LIMP and own.car.dirt <= 1.0, "partida estragada: %s" % str(bad))


# ------------------------------------------------------------------ na rua, sem farda

## Ventura de folga ao volante, numa avenida vazia, a `speed` m/s.
func _on_the_road(speed: float) -> RoadNetwork.Lane:
	_fresh()
	await _off_duty(Garage.bases()[0])
	traffic.enabled = false
	traffic.restart()
	world.fleet.reset()
	police.radio_net.clear()
	var l: RoadNetwork.Lane = traffic.net.nearest(AVENUE).lane
	own.car.place(l.at(4.0) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.dir))
	session.driving.start_at_wheel(own.car, speed)
	said.clear()
	notices.clear()
	return l


## Bate num carro parado, espera quem dirige descer e vai falar com ele. Nulo se não houver batida.
func _crash(speed: float) -> CarCrash:
	var l := await _on_the_road(speed)
	var o := traffic.spawn("sedan", l, 22.0)
	o.v = 0.0
	o.alarm = 60.0
	o.alarm_at = o.position() + o.forward() * 5.0
	session.driving.autopilot = {"accel": 0.5, "steer": 0.0, "handbrake": false}
	await _until(func() -> bool: return police.road.crash != null, 6.0)
	session.driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": true}
	var c := police.road.crash
	if not _check(c != null, "a cena da batida não começou"):
		return null
	_check(not police.witnesses.lines.is_empty(), "quem assiste não tem o que dizer")
	said.append_array(police.witnesses.lines)
	await _until(func() -> bool: return c.phase == CarCrash.Phase.WAITING, 15.0)
	session.driving.autopilot = {}
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 8.0)
	player.global_position = c.npc.global_position + Vector3(0, 0.05, 1.6)
	player.velocity = Vector3.ZERO
	await _seconds(0.3)
	c.npc._on_interacted(player)
	await _advance_to_choice()
	return c


## A última linha da folha de serviço é de folga, e nada do que se disse fala do que é de serviço.
func _check_words(where: String) -> void:
	var rx := RegEx.create_from_string(ON_DUTY_WORDS)
	var note := String(GameState.service.registros[0].texto)
	_check(note.contains("folga") and rx.search(note) == null, "%s: a folha de serviço diz '%s'" % [where, note])
	for t in said:
		_check(rx.search(t) == null, "%s: de folga, ouviu-se '%s'" % [where, t])


## Assumir a culpa custa o conserto do outro: inteiro, o que houver na carteira, ou um telefone. A corporação não paga nem
## perde nada, e a batida não entra na conta das viaturas. Jogar a culpa no outro sai de graça e pesa.
func _batida() -> void:
	for spec: Array in [[500, "assumir", "batida_pagou"], [25, "assumir", "batida_pagou"], [0, "assumir", "batida_telefone"], [500, "empurrar", "batida_empurrou"]]:
		var where := "com R$ %d, %s" % [spec[0], spec[1]]
		var c := await _crash(7.0)
		if c == null:
			return
		GameState.money = spec[0]
		c._build_hub()                          # a carteira do teste mudou com a conversa aberta
		var bill := int(snappedf(c.strength * CarCrash.REPAIR, CarCrash.NOTES))
		var cost := mini(bill, spec[0])
		var offer: String = c._lines.hub.choices.filter(func(o: Dictionary) -> bool: return o.act == "assumir")[0].text
		_check(bill >= 40 and bill <= 300, "%s: o conserto de uma batida de %.1f m/s custa %d" % [where, c.strength, bill])
		_check(offer.contains(Util.money(cost)) if cost > 0 else offer.contains("telefone"), "%s: a escolha diz '%s'" % [where, offer])
		var rep: Dictionary = GameState.reputation.duplicate()
		await _choose(spec[1])
		await _advance_to_end()
		await _until(func() -> bool: return police.road.crash == null, 12.0)
		var paid: int = cost if spec[1] == "assumir" else 0
		_check(police.last_outcome == spec[2] and GameState.money == int(spec[0]) - paid, "%s: terminou em %s, com %d" % [where, police.last_outcome, GameState.money])
		_check(notices.any(func(n: String) -> bool: return n.contains(Util.money(-paid))) == (paid > 0), "%s: na tela, %s" % [where, notices])
		_check((int(GameState.reputation.comunidade) > int(rep.comunidade)) == (spec[1] == "assumir"), "%s: a comunidade foi de %s a %s" % [where, rep, GameState.reputation])
		_check(GameState.reputation.corporacao == rep.corporacao, "%s: a corporação foi de %s a %s" % [where, rep.corporacao, GameState.reputation.corporacao])
		_check(int(GameState.service.contadores.get("batidas", 0)) == 0, "%s: contou como batida de viatura" % where)
		_check_words(where)
	_fresh()
	traffic.enabled = true


## Alguém ferido na rua: Ventura desce, socorre e liga do celular, que some da mão dele depois.
func _socorre() -> void:
	var l := await _on_the_road(9.0)
	var n := _hurt(l)
	session.driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": true}
	_check(police.road.accident.status_text().contains("o carro"), "ao volante, a tela diz '%s'" % police.road.accident.status_text())
	await _seconds(1.6)
	session.driving.autopilot = {}
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 9.0)
	# caída junto da porta por onde ele desceu: quem se feriu vem antes de voltar ao volante
	var out := -own.car.global_basis.x
	n.global_position = own.car.door_point(0) + out * 1.1
	player.global_position = own.car.door_point(0) + Vector3(0, 0.05, 0)
	player.rotation.y = CityLayout.yaw_from_dir(out)
	await _seconds(0.4)
	player.interactor.refresh()
	var offer := player.interactor.current
	_check(offer == n.interactable, "entre a porta do carro e quem se feriu, o botão diz '%s'" % (offer.get_prompt() if offer != null else ""))
	police.road.accident.npc_interacted(n, player)
	var phoned := false
	var t := 0.0
	while (police.road.accident != null or police.radio_net.is_busy()) and t < 25.0:
		await get_tree().physics_frame
		t += STEP
		phoned = phoned or player.rig.has_prop(PoliceRadio.PHONE)
	_check(police.last_outcome == "socorreu" and own.car.locked == "", "terminou em %s, com o carro '%s'" % [police.last_outcome, own.car.locked])
	_check(phoned and not player.rig.has_prop(PoliceRadio.PHONE), "não ligou, ou ficou com o celular na mão")
	_check(said.any(func(s: String) -> bool: return s.contains("Ventura")), "a Central não foi avisada: %s" % [said])
	_check_words("socorro")


## Foi embora de quem se feriu: ninguém corta o motor de um carro particular à distância, mas onde ele parar, o carro fica.
## Volta na folga seguinte.
func _vai_embora() -> void:
	var l := await _on_the_road(12.0)
	_hurt(l)
	session.driving.autopilot = {"accel": 0.5, "steer": 0.0, "handbrake": false}
	await _until(func() -> bool: return police.road.accident == null, 20.0)
	_check(police.last_outcome == "fugiu" and own.car.locked != "", "foi embora, e nada aconteceu (%s)" % police.last_outcome)
	await _seconds(1.0)
	_check(session.driving.phase == Driving.Phase.DRIVING, "o motor de um carro particular foi cortado à distância")
	session.driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": true}
	await _until(func() -> bool: return absf(own.car.speed) < 1.0, 8.0)
	session.driving.autopilot = {}
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 9.0)
	_check(session.driving.why_not(own.car).contains("retido") and String(WorldRegistry.markers[OwnCar.MARKER].label).contains("retido"),
		"o carro não ficou retido: '%s', '%s'" % [session.driving.why_not(own.car), WorldRegistry.markers[OwnCar.MARKER].label])
	await _until(func() -> bool: return not police.radio_net.is_busy(), 20.0)
	_check_words("fuga")
	var base: Dictionary = Garage.bases()[0]
	await _face_wall(base.vestiario)
	await session.wardrobe.change(Wardrobe.UNIFORM)
	await session.wardrobe.change(CIVIL)
	_check(session.driving.why_not(own.car) == "", "na folga seguinte: '%s'" % session.driving.why_not(own.car))
	_fresh()
	traffic.enabled = true


# ------------------------------------------------------------------ a oficina

## Ventura de folga diante do mecânico, com o carro no pátio, com este estado, tantos amassados e esta sujeira.
func _at_shop(condition: float, dents: int, dirt: float, hour: float = 10.0) -> NPC:
	_fresh()
	await _off_duty(Garage.bases()[1])
	_wear(condition, dents, dirt)
	own.car.place(PORTAL, PI * 0.5)
	var stall: Dictionary = StallFinder.all(session).filter(func(s: Dictionary) -> bool: return s.key == SHOP)[0]
	stall.hour = hour
	var n: NPC = await StallFinder.visit(session, stall)
	notices.clear()
	said.clear()
	return n


func _wear(condition: float, dents: int, dirt: float) -> void:
	GameState.own_car = {"condition": condition, "dirt": dirt, "dents": []}
	for i in dents:
		GameState.own_car.dents.append([0.4 * i, 0.6, -1.8, 0.0, 0.0, 0.12, 0.6])
	own.restore()


## O que o mecânico oferece agora: {serviço: escolha}.
func _quotes() -> Dictionary:
	var out := {}
	for c: Dictionary in session.shopping.menu(SHOP):
		if c.has("offer"):
			out[c.act] = c
	return out


## Está no mapa, com ícone próprio. Abre para a rua do norte e fecha dos outros lados; entra-se de carro, até o vão do meio, sem
## encostar em nada. Há quem atenda de dia; de noite, não.
func _oficina() -> void:
	_fresh()
	await _off_duty(Garage.bases()[1])
	traffic.enabled = false
	traffic.restart()
	var poi: Dictionary = WorldRegistry.pois.oficina_pilha
	_check(poi.name == "Oficina do Pilha" and MapIcons.LEGEND.any(func(r: Array) -> bool: return r[0] == poi.icon and r[1] == "Oficina"), "no mapa: %s" % poi)
	_check(poi.position.distance_to(PORTAL) < 3.0, "a marca do mapa está em %s" % poi.position)
	var hits: Array = []
	var note := func(strength: float, _p: Vector3, what: Node) -> void: hits.append("%s (%.1f m/s)" % [what, strength])
	own.car.place(PORTAL + LeaveBot.STREET + Vector3(0, 0.1, 0), PI * 0.5)          # a rua é de mão única, para oeste
	session.driving.start_at_wheel(own.car, 0.0)
	own.car.crashed.connect(note)
	bot.cruise = 4.0
	bot.follow(PackedVector3Array([own.car.global_position]) + LeaveBot.way_in())
	var t := 0.0
	while not bot.done and t < 30.0 and bot.stuck < 6.0:
		await get_tree().physics_frame
		t += STEP
		bot.tick(STEP)
	bot.stop()
	bot.cruise = 13.0
	_check(bot.done and hits.is_empty(), "não entrou na oficina sem bater: %s, %s" % [own.car.global_position, hits])
	own.car.crashed.disconnect(note)
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 6.0)
	_check(session.driving.phase == Driving.Phase.ON_FOOT, "não conseguiu descer dentro da oficina")
	var space := world.get_world_3d().direct_space_state
	var inside := PORTAL + Vector3(-6.0, 1.0, 4.4)
	for side: Array in [[Vector3(0, 0, -9), 2.1], [Vector3(0, 0, 9), 4.3], [Vector3(-9, 0, 0), 0.9]]:       # de onde se vem, e a que distância está a parede
		var way: Vector3 = side[0]
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(inside + way, inside, 1))
		_check(hit.is_empty() == (way.z < 0.0), "vindo de %s, a parede da oficina %s" % [way, "não existe" if hit.is_empty() else "está em %s" % hit.position])
		var wall := Vector2(inside.x, inside.z) + Vector2(way.x, way.z).normalized() * float(side[1])
		_check(world.layout.yards.any(func(y: YardLayout) -> bool: return y.barriers.any(func(b: Rect2) -> bool: return b.grow(0.1).has_point(wall))) == (way.z >= 0.0),
			"para quem anda a pé, a parede do lado %s está trocada" % way)
	for hour: float in [10.0, 21.0]:
		player.teleport(Vector3(-30, 0.1, 228), 0.0)
		world.time_of_day.set_hour(hour)
		await _seconds(1.0)
		_check(session.entities.npc("npc_pilha").visible == (hour < 19.0), "às %d h, o mecânico %s" % [hour, "está lá" if hour > 19.0 else "não apareceu"])
	traffic.enabled = true


## O preço e o tempo seguem o estrago, e só se oferece o que o carro precisa. A recepção diz se há o que fazer.
func _orcamento() -> void:
	var n: NPC = await _at_shop(100.0, 0, 0.0)
	if not _check(n != null, "ninguém atendendo na oficina"):
		return
	for spec: Array in [
			[100.0, 0, 0.1, {}],
			[100.0, 0, 0.5, {"lavagem": "R$\u00a035 · leva 30 min"}],
			[100.0, 1, 0.1, {"conserto": "R$\u00a040 · leva 30 min"}],
			[93.0, 1, 0.1, {"conserto": "R$\u00a040 · leva 30 min"}],
			[75.0, 2, 0.1, {"conserto": "R$\u00a0100 · leva 1 h"}],
			[60.0, 2, 1.0, {"conserto": "R$\u00a0160 · leva 1h30", "lavagem": "R$\u00a035 · leva 30 min"}],
			[OwnCar.LIMP, 3, 1.0, {"conserto": "R$\u00a0350 · leva 3 h", "lavagem": "R$\u00a035 · leva 30 min"}]]:
		var where := "carro com %d, %d amassado(s) e sujeira %.1f" % [spec[0], spec[1], spec[2]]
		_wear(spec[0], spec[1], spec[2])
		var got := _quotes()
		_check(got.keys() == (spec[3] as Dictionary).keys(), "%s: oferece %s" % [where, got.keys()])
		for job: String in spec[3]:
			_check(got.has(job) and String(got[job].text).ends_with(spec[3][job]), "%s: diz '%s'" % [where, got.get(job, {}).get("text", "nada")])
			_check(got.has(job) and String(got[job].text).contains(Util.money(int(got[job].offer.preco))), "%s: %s cobra um preço e escreve outro" % [where, job])
		var hello := session.shopping._welcome(SHOP, null)
		var list := "chega_novo" if spec[3].is_empty() else "chega"
		_check(PoliceText.fitting(PoliceText.node("comercio/balcoes/oficina/" + list), PoliceText.CAR).any(func(l: String) -> bool:
			return l.format(PoliceText.clock_words(), "{_}") == hello), "%s: recebe com '%s'" % [where, hello])


## Como quem joga: o botão, a conversa com a carteira, o preço escolhido. A tela escurece, o relógio anda, o carro volta inteiro e
## com a força toda, a partida guarda, e o mecânico avisa.
func _conserto() -> void:
	var n: NPC = await _at_shop(40.0, 2, 0.6)
	if not _check(n != null, "ninguém atendendo na oficina"):
		return
	GameState.money = 500
	_check(player.interactor.current == n.interactable and n._prompt() == PoliceText.node("comercio/balcoes/oficina/pedir"), "o botão diz '%s'" % n._prompt())
	_check(player.interactor.try_interact() and DialogueManager.active_id == Shopping.TALK, "o botão não abriu a conversa")
	await _advance_to_choice()
	_check(String(DialogueManager.current_line.note).contains(Util.money(500)), "a conversa não mostra a carteira")
	var hour := world.time_of_day.hour
	await _choose("conserto")
	_check(GameState.money == 500 - 240, "saíram %d da carteira" % (500 - GameState.money))
	await _advance_to_end()
	await _until(func() -> bool: return not player.control_enabled, 2.0)
	_check(not player.control_enabled and own.car.condition == 40.0, "consertou à vista de quem joga (%d)" % own.car.condition)
	await _until(func() -> bool: return player.control_enabled, 5.0)
	_check(absf(world.time_of_day.hour - hour - 2.0) < 0.01, "o relógio andou %.2f h" % (world.time_of_day.hour - hour))
	_check(own.car.condition == 100.0 and own.car.visual.dents_to_array().is_empty() and own.car.global_position.distance_to(PORTAL) < 0.6,
		"o carro voltou com %d e %s, em %s" % [own.car.condition, own.car.visual.dents_to_array(), own.car.global_position])
	_check(is_equal_approx(own.car.dirt, 0.6), "consertado, voltou lavado (%.2f)" % own.car.dirt)
	_check(notices == ["Conserto do carro: " + Util.money(-240)], "na tela: %s" % [notices])
	await _seconds(0.3)
	_check(said.any(func(s: String) -> bool: return PoliceText.node("comercio/balcoes/oficina/pronto").has(s)), "o mecânico não avisou que está pronto: %s" % [said])
	var saved: Dictionary = SaveSystem.read_save(SaveSystem.SHIFT).get("game_state", {})
	_check(saved.get("own_car", {}).get("condition") == 100.0 and (saved.own_car.dents as Array).is_empty() and int(saved.money) == 260, "a partida guardou %s" % [saved.get("own_car")])
	_check(await _get_in(own.car) and session.driving.why_not(own.car) == "", "não saiu dirigindo")


## A lavagem tira a sujeira e só ela.
func _lavagem() -> void:
	var n: NPC = await _at_shop(70.0, 1, 0.9)
	if not _check(n != null, "ninguém atendendo na oficina"):
		return
	GameState.money = 35
	session.shopping.npc_interacted(n, player)
	await _advance_to_choice()
	await _choose("lavagem")
	await _advance_to_end()
	await _until(func() -> bool: return not player.control_enabled, 2.0)
	await _until(func() -> bool: return player.control_enabled, 5.0)
	_check(GameState.money == 0 and own.car.dirt == 0.0 and GameState.own_car.dirt == 0.0, "sobraram %d, e a sujeira é %.2f" % [GameState.money, own.car.dirt])
	_check(own.car.condition == 70.0 and own.car.visual.dents_to_array().size() == 1, "a lavagem consertou o carro (%d)" % own.car.condition)


## Sem dinheiro, nada muda. De farda, com o carro longe ou retido, ou no meio de um chamado, não há serviço, e a recepção diz por
## quê. Conversa cortada depois de paga: o serviço vale.
func _recusa() -> void:
	var n: NPC = await _at_shop(30.0, 1, 0.9)
	if not _check(n != null, "ninguém atendendo na oficina"):
		return
	GameState.money = 34
	session.shopping.npc_interacted(n, player)
	await _advance_to_choice()
	_check(DialogueManager.current_line.choices.filter(func(c: Dictionary) -> bool: return c.has("offer")).all(func(c: Dictionary) -> bool: return c.next == "caro"), "vendeu fiado")
	await _choose("conserto")
	await _advance_to_end()
	await _seconds(0.5)
	_check(GameState.money == 34 and own.car.condition == 30.0 and player.control_enabled and notices.is_empty(), "sem dinheiro: %d na carteira, carro com %d, %s" % [GameState.money, own.car.condition, notices])
	for spec: Array in [["chega_farda", func() -> void: GameState.off_duty = false], ["chega_sem", func() -> void: own.car.place(PORTAL + Vector3(0, 0, -40), 0.0)],
			["chega_sem", func() -> void: own.car.locked = "retido"]]:
		own.car.place(PORTAL, PI * 0.5)
		own.car.locked = ""
		GameState.off_duty = true
		_check(_quotes().size() == 2, "de volta ao pátio, oferece %s" % [_quotes().keys()])
		(spec[1] as Callable).call()
		await get_tree().physics_frame
		_check(_quotes().is_empty() and session.shopping._about_the_car(SHOP) == spec[0], "%s: oferece %s e recebe com '%s'" % [spec[0], _quotes().keys(), session.shopping._about_the_car(SHOP)])
	own.car.locked = ""
	GameState.money = 500
	session.shopping.npc_interacted(n, player)
	await _advance_to_choice()
	await _choose("conserto")
	DialogueManager.stop()
	await _seconds(0.2)
	_check(GameState.money == 500 - 280 and own.car.condition == 100.0 and notices.size() == 1, "conversa cortada: %d na carteira, carro com %d, %s" % [GameState.money, own.car.condition, notices])


## Com o carro mancando, o jogo diz, uma vez por folga, onde se conserta. Com ele inteiro, ou fora dele, não.
func _lembrete() -> void:
	_fresh()
	await _off_duty(Garage.bases()[0])
	var told := func() -> int: return notices.filter(func(s: String) -> bool: return s.contains("oficina do Pilha")).size()
	_check(await _get_in(own.car), "não entrou no carro")
	own.car.harm(20.0)
	_check(told.call() == 0, "com o carro bom, já mandou para a oficina")
	own.car.harm(30.0)
	_check(told.call() == 1, "a batida que deixou o carro mancando lembrou %d vez(es)" % told.call())
	own.car.harm(10.0)
	_check(told.call() == 1, "lembrou de novo na mesma folga")
	session.driving.abandon()
	await session.wardrobe.change(Wardrobe.UNIFORM)
	own.car.harm(5.0)
	await session.wardrobe.change(CIVIL)
	own.car.harm(5.0)
	_check(told.call() == 1, "longe do carro, lembrou da oficina")
	_check(await _get_in(own.car) and told.call() == 2, "na folga seguinte, ao entrar no carro, lembrou %d vez(es)" % (told.call() - 1))


## O carro dele pegou alguém que estava na beira desta faixa.
func _hurt(l: RoadNetwork.Lane) -> NPC:
	var n := _visitor(l.at(RoadNetwork.project(l, own.car.global_position) + 4.0) + Vector3(-l.dir.z, 0, l.dir.x) * 1.2)
	police.road._on_struck(n, own.car, own.car.linear_velocity)
	return n
