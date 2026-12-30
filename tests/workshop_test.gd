extends "res://tests/road_test.gd"
## O carro de Ventura e a oficina de rua: a vaga nas bases, quem pode dirigir o quê, o estado guardado com a carreira, a
## poeira, a batida paga do bolso e o conserto.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/workshop_test.tscn [-- _vaga _estado ...]

const CASES := ["_vaga", "_volante", "_perto", "_estado", "_poeira", "_salvo", "_batida", "_socorre", "_vai_embora"]
const CIVIL := "camiseta_jeans"
## Da vaga particular à rua, pelo portão de cada base.
const WAYS := {
	"carcara": [Vector3(-222, 0, -188), Vector3(-236, 0, -183), Vector3(-244, 0, -175), Vector3(-245, 0, -164), Vector3(-243, 0, -152)],
	"porto": [Vector3(867, 0, -341), Vector3(863.5, 0, -346), Vector3(863.6, 0, -353), Vector3(859, 0, -361), Vector3(846, 0, -363)],
}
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
		bot.follow(PackedVector3Array([own.car.global_position] + WAYS[base.id]))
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
	player.global_position = n.global_position + Vector3(0, 0.05, 1.3)
	await _seconds(0.4)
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


## O carro dele pegou alguém que estava na beira desta faixa.
func _hurt(l: RoadNetwork.Lane) -> NPC:
	var n := _visitor(l.at(RoadNetwork.project(l, own.car.global_position) + 4.0) + Vector3(-l.dir.z, 0, l.dir.x) * 1.2)
	police.road._on_struck(n, own.car, own.car.linear_velocity)
	return n
