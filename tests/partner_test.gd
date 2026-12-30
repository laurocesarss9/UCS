extends "res://tests/road_test.gd"
## Teste do parceiro de patrulha (src/police/partner.gd, partner_post.gd, partner_talk.gd, ride_watch.gd): anda com Ventura,
## entra e sai da viatura, espera, vai para a base e volta, é esquecido e pega carona, toma posição em cada ocorrência,
## corta o caminho de quem foge, entra no confronto, conversa e repara em como Ventura dirige. E, aconteça o que acontecer,
## não fica preso em lugar nenhum.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/partner_test.tscn [-- _anda _embarca ... vezes=N detalhes]

const CASES := ["_anda", "_morro", "_embarca", "_encostado", "_esquecido", "_carona", "_pedidos", "_parada", "_larga", "_abordagem", "_resiste",
	"_custodia", "_corrida", "_cercou", "_feridos", "_confronto", "_conversas", "_repara", "_opina", "_sumico", "_tunel", "_de_moto", "_folga", "_visual"]

var partner: Partner:
	get:
		return police.partner


func _ready() -> void:
	tag = "parceiro"
	partnered = true
	await _run_cases(CASES)


func _clean() -> void:
	player.use_input_override = false
	player.input_override = Vector2.ZERO
	Struggle.forced = 0
	GameState.set_flag(PartnerTalk.FLAG, [])
	await super()
	if partner.npc != null:
		partner.regroup()
		await _seconds(0.2)
	await _check_free("depois do caso")


## Solto: ao lado de Ventura, visível, sem banco, sem marcador, na pose de quem está à toa.
func _check_free(when: String) -> void:
	await _until(func() -> bool: return partner.state == Partner.State.WALK, 6.0)
	var n := partner.npc
	_check(partner.state == Partner.State.WALK and n.visible and n.seating == null and n.busy_by == partner and not n.held and partner.distance() < 8.0,
		"%s, ficou preso (%s)" % [when, _describe()])


func _describe() -> String:
	var n := partner.npc
	return "%s, visível %s, no carro %s, por %s, pose %s, a %.1f m" % [Partner.State.keys()[partner.state], n.visible, n.seating != null, n.busy_by, n.rig.pose,
		partner.distance()]


func _is_state(s: Partner.State) -> Callable:
	return func() -> bool: return partner.state == s


# ------------------------------------------------------------------ a pé

func _anda() -> void:
	await _walk_with(Vector3(-60, 0, 110), Vector3(66, 0, 40), "na calçada")


## Becos e escadarias: sem lugar ao lado, vai atrás.
func _morro() -> void:
	await _walk_with(Vector3(205, 0, 20), Vector3(262, 0, -60), "no morro")


func _walk_with(from: Vector3, to: Vector3, title: String) -> void:
	traffic.enabled = false
	traffic.restart()
	var graph := world.layout.ped
	from.y = world.layout.surface_height(from.x, from.z)
	to.y = world.layout.surface_height(to.x, to.z)
	var path := graph.route(graph.position(graph.nearest(from, 60.0)), graph.position(graph.nearest(to, 60.0)))
	player.teleport(path[0] + Vector3(0, 0.05, 0), CityLayout.yaw_from_dir(((path[1] - path[0]) * Vector3(1, 0, 1)).normalized()))
	await _seconds(0.6)
	_check(partner.state == Partner.State.WALK and partner.distance() < 3.2, "%s: não começou ao lado (%s)" % [title, _describe()])
	var r := {"n": 0, "far": 0, "wall": 0, "air": 0, "most": 0.0, "states": {}, "at": ""}
	var space := player.get_world_3d().direct_space_state
	var each := func() -> void:
		var n := partner.npc
		r.n += 1
		r.states[Partner.State.keys()[partner.state]] = true
		r.most = maxf(r.most, partner.distance())
		if partner.distance() > 9.0:
			r.far += 1
		if not n.fits_at(n.global_position) and not n.is_dodging():
			r.wall += 1
			r.at += " %s" % str(n.global_position.snapped(Vector3.ONE * 0.1)) if r.wall % 40 == 1 else ""
		var y: Variant = WalkProbe.ground_y(space, n.global_position)
		if y == null or absf(float(y) - n.global_position.y) > 0.35:
			r.air += 1
	var done := await _go(path, 120.0, each)
	var n := float(maxi(r.n, 1))
	print("  %s: %.0f m em %.0f s; longe %.1f%% (até %.1f m), dentro de algo %.1f%%%s, fora do chão %.1f%%, %s" % [title, PedGraph.length_of(path), n * STEP, r.far / n * 100.0, r.most,
		r.wall / n * 100.0, r.at, r.air / n * 100.0, ", ".join(r.states.keys())])
	_check(done, "%s: Ventura não chegou ao fim" % title)
	_check(r.far / n < 0.08, "%s: ficou longe %.1f%% do tempo" % [title, r.far / n * 100.0])
	_check(r.wall / n < 0.05, "%s: atravessou coisas %.1f%% do tempo" % [title, r.wall / n * 100.0])
	_check(r.air / n < 0.03, "%s: fora do chão %.1f%% do tempo" % [title, r.air / n * 100.0])
	await _seconds(3.0)
	_check(partner.distance() < 5.5 and partner.npc.current_speed() < 0.1, "%s: parado, não sossegou (a %.1f m/s, desviando %s, %s)" % [title, partner.npc.current_speed(),
		partner.npc.is_dodging(), _describe()])


## Ventura vai pelos pontos com os comandos do jogo, correndo. `each`: a cada tique.
func _go(points: PackedVector3Array, limit: float, each: Callable = Callable()) -> bool:
	player.use_input_override = true
	var i := 0
	var t := 0.0
	var stuck := 0.0
	while i < points.size() and t < limit:
		var to := (points[i] - player.global_position) * Vector3(1, 0, 1)
		if to.length() < 0.6:
			i += 1
			continue
		player.camera_rig.yaw = CityLayout.yaw_from_dir(to.normalized())
		stuck = stuck + STEP if player.velocity.length() < 0.8 else maxf(0.0, stuck - STEP)
		player.input_override = Vector2(0, -1) if stuck < 0.5 else Vector2(1, -0.3)      # preso num poste: contorna
		if stuck > 1.0:
			stuck = 0.0
		await get_tree().physics_frame
		t += STEP
		if each.is_valid():
			each.call()
	player.input_override = Vector2.ZERO
	player.use_input_override = false
	return i >= points.size()


# ------------------------------------------------------------------ viatura

## A viatura parada na rua, e Ventura à porta, com o parceiro em `spot` (no espaço dela). `ahead`: com a pista livre à
## frente, numa avenida.
func _by_the_car(spot: Vector3, ahead: bool = false) -> void:
	traffic.enabled = false
	traffic.restart()
	car.reset()
	car.set_present(true)
	if ahead:
		var l: RoadNetwork.Lane = traffic.net.nearest(AVENUE).lane
		car.place(l.at(12.0) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.dir))
	player.teleport(car.door_point(0) + Vector3(0, 0.05, 0) - car.global_transform.basis.x * 0.5, PI)
	await _seconds(0.4)
	var at := car.to_global(spot)
	at.y = world.layout.surface_height(at.x, at.z)
	partner.npc.place(at, 0.0, false)
	partner.follower.reset()
	await get_tree().physics_frame


## Senta no volante e espera por ele. Devolve quantos segundos ele levou e quanto tempo passou por dentro da lataria.
func _both_in(limit: float = 8.0) -> Dictionary:
	session.driving.enter(car)
	var t := 0.0
	var inside := 0
	var half := car.dims * 0.5
	while t < limit and partner.state != Partner.State.RIDE:
		await get_tree().physics_frame
		t += STEP
		var l := car.to_local(partner.npc.global_position)
		if partner.npc.seating == null and absf(l.x) < half.x - 0.12 and absf(l.z) < half.z - 0.12:
			inside += 1
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 5.0)
	return {"t": t, "inside": inside * STEP}


func _embarca() -> void:
	for spot: Vector3 in [Vector3(1.9, 0, 1.5), Vector3(-2.0, 0, 1.2), Vector3(-1.9, 0, -2.6), Vector3(0.4, 0, 3.6), Vector3(0.2, 0, -4.0), Vector3(3.0, 0, 9.0)]:
		await _by_the_car(spot)
		var r := await _both_in()
		_check(partner.is_riding() and partner.npc.seating.seat == 1, "de %s: não embarcou (%s)" % [spot, _describe()])
		_check(r.inside < 0.05, "de %s: atravessou a lataria por %.2f s" % [spot, r.inside])
		if verbose:
			print("    de %s: no banco em %.1f s" % [spot, r.t])
		_check(r.t < 6.5, "de %s: levou %.1f s para embarcar" % [spot, r.t])
	await _drive_a_bit(3.0)
	_check(partner.is_riding() and car.visual.is_door_shut(car.visual.door_of(1)), "não seguiu viagem de porta fechada")
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 8.0)
	await _until(func() -> bool: return partner.state in [Partner.State.WALK, Partner.State.JOIN], 6.0)
	_check(partner.state in [Partner.State.WALK, Partner.State.JOIN] and partner.npc.seating == null and partner.distance() < 7.0, "não desceu junto (%s)" % _describe())
	await _seconds(1.0)
	_check(not world.layout.is_carriageway(partner.npc.global_position.x, partner.npc.global_position.z), "ficou à toa no meio da rua")
	_check(car.visual.is_door_shut(car.visual.door_of(1)), "deixou a porta aberta")
	_check(partner.npc.fits_at(partner.npc.global_position), "desceu dentro de alguma coisa")


func _drive_a_bit(seconds: float) -> void:
	session.driving.autopilot = {"accel": 0.6, "steer": 0.0}
	await _seconds(seconds)
	session.driving.autopilot = {"accel": -1.0, "steer": 0.0}
	await _until(func() -> bool: return absf(car.speed) < 0.6, 6.0)
	session.driving.autopilot = {}


## Com a porta dele colada num muro: entra do mesmo jeito, sem ficar rodando em volta do carro.
func _encostado() -> void:
	await _by_the_car(Vector3(0.4, 0, 3.6))
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, 2.6, 5.4)
	shape.shape = box
	wall.add_child(shape)
	world.add_child(wall)
	wall.global_transform = car.global_transform * Transform3D(Basis.IDENTITY, Vector3(car.dims.x * 0.5 + 0.45, 1.3, 0.0))
	await get_tree().physics_frame
	var r := await _both_in(10.0)
	_check(partner.is_riding(), "com um muro na porta, não embarcou (%s)" % _describe())
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 8.0)
	await _until(_is_state(Partner.State.WALK), 8.0)
	_check(partner.state == Partner.State.WALK and partner.npc.fits_at(partner.npc.global_position), "com um muro na porta, não desceu direito (%s)" % _describe())
	if verbose:
		print("    com o muro: no banco em %.1f s" % r.t)
	wall.queue_free()


## Ventura arranca sem ele: corre atrás, desiste, chama no rádio e embarca quando a viatura volta.
func _esquecido() -> void:
	await _by_the_car(Vector3(3.0, 0, 14.5), true)
	session.driving.enter(car)
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 5.0)
	session.driving.autopilot = {"accel": 1.0, "steer": 0.0}
	await _until(_is_state(Partner.State.LOST), 9.0)
	_check(partner.state == Partner.State.LOST and partner.npc.seating == null, "não percebeu que ficou (%s)" % _describe())
	_check(WorldRegistry.markers.has(Partner.MARKER), "sem marcador de onde ele ficou")
	await _seconds(1.5)
	session.driving.autopilot = {"accel": -1.0, "steer": 0.0}
	await _until(func() -> bool: return absf(car.speed) < 0.6, 6.0)
	await _seconds(4.0)
	session.driving.autopilot = {}
	_check(partner.talk.said.has("carro/esqueceu") and partner.talk.said.has("carro/esquecido"), "não reclamou (%s)" % str(partner.talk.said))
	car.linear_velocity = Vector3.ZERO
	car.global_position = partner.npc.global_position + Vector3(6.0, 0.3, 5.0)
	car.reset_physics_interpolation()
	await _until(func() -> bool: return partner.is_riding(), 9.0)
	_check(partner.is_riding(), "não embarcou quando a viatura voltou (%s)" % _describe())
	_check(not WorldRegistry.markers.has(Partner.MARKER), "o marcador ficou")


## Ninguém volta por ele: some de lá e aparece andando, sem que Ventura o veja surgir.
func _carona() -> void:
	partner._enter(Partner.State.LOST)
	player.global_position = _ground(Vector3(20, 0, 150))
	player.reset_physics_interpolation()
	await _until(_is_state(Partner.State.LIFT), 40.0)
	_check(partner.state == Partner.State.LIFT, "não pegou carona (%s)" % _describe())
	await get_tree().physics_frame
	_check(not partner.npc.visible, "continuou na calçada, de carona")
	var seen := {"bad": false}
	await _until(func() -> bool:
		if partner.state == Partner.State.JOIN:
			seen.bad = partner._is_seen(partner.npc.global_position)
			return true
		return false, 60.0)
	_check(partner.state == Partner.State.JOIN and partner.npc.visible, "não reapareceu (%s)" % _describe())
	_check(not seen.bad, "surgiu na frente de Ventura")
	if verbose:
		print("    reapareceu a %.0f m" % partner.distance())
	await _until(_is_state(Partner.State.WALK), 30.0)
	_check(partner.state == Partner.State.WALK, "de volta, não chegou até Ventura (%s)" % _describe())
	await _seconds(4.0)
	_check(partner.talk.said.has("carro/carona"), "não contou da carona (%s)" % str(partner.talk.said))


func _ground(p: Vector3) -> Vector3:
	var graph := world.layout.ped
	return graph.position(graph.nearest(p, 60.0)) + Vector3(0, 0.05, 0)


# ------------------------------------------------------------------ pedidos

## Conversa com ele e escolhe: esperar, vir, ir para a base; e, na base, chamar de novo.
func _pedidos() -> void:
	await _ask("espera")
	_check(partner.state == Partner.State.WAIT, "não ficou esperando (%s)" % _describe())
	var there := partner.npc.global_position
	player.global_position = _ground(player.global_position + Vector3(24, 0, 0))
	await _seconds(2.0)
	_check(partner.npc.global_position.distance_to(there) < 0.5, "não esperou no lugar")
	player.global_position = there + Vector3(1.5, 0.05, 0)
	await _seconds(0.3)
	await _ask("vem")
	await _check_free("depois de 'vem comigo'")
	await _ask("")
	_check(partner.state == Partner.State.WALK, "um conselho mudou o que ele fazia (%s)" % _describe())
	await _ask("base")
	_check(partner.state == Partner.State.HOME, "não foi para a base (%s)" % _describe())
	await _seconds(1.5)
	player.global_position = _ground(Vector3(40, 0, 150))
	await _until(_is_state(Partner.State.BASE), 10.0)
	_check(partner.state == Partner.State.BASE and partner.npc.global_position.distance_to(partner._home.pos) < 1.0, "não chegou à base (%s)" % _describe())
	player.teleport(partner.npc.global_position + Vector3(0, 0.05, 1.6), 0.0)
	await _seconds(0.5)
	_check(partner.state == Partner.State.BASE, "saiu da base sem ser chamado (%s)" % _describe())
	_check(partner.npc_prompt(partner.npc) == "Chamar Pacheco para a patrulha", "na base: '%s'" % partner.npc_prompt(partner.npc))
	partner.npc._on_interacted(player)
	await _advance_to_end()
	await _check_free("chamado na base")


## Ventura tira a farda: quem andava com ele vai para o lugar dele na base, conversa e não se oferece para a patrulha; de
## farda outra vez, volta para o lado. Quem tinha ficado na base, dispensado ou de mal com ele, continua lá.
func _folga() -> void:
	var closet := session.wardrobe
	for before: String in ["junto", "dispensado", "largou"]:
		GameState.reset()
		partner.join(partner.npc)
		await _seconds(0.3)
		await _check_free("antes da folga, " + before)
		if before == "dispensado":
			partner._enter(Partner.State.HOME)
			partner._take_home()
			partner._enter(Partner.State.BASE)
		elif before == "largou":
			partner.walk_out()                       # disse que ia embora, e ainda não foi
		await closet.change("camiseta_jeans")
		await _seconds(0.5)
		_check(GameState.off_duty and partner.state == Partner.State.BASE and partner.npc.global_position.distance_to(partner._home.pos) < 0.5,
			"%s, de folga: %s" % [before, _describe()])
		await _until(func() -> bool: return not police.radio_net.is_busy(), 20.0)
		player.teleport(partner.npc.global_position + Vector3(0, 0.05, 1.6), 0.0)
		await _seconds(0.5)
		_check(partner.npc_prompt(partner.npc) == "Falar com Pacheco", "%s, de folga: '%s'" % [before, partner.npc_prompt(partner.npc)])
		partner.npc._on_interacted(player)
		var said := "recusa" if before == "largou" else "folga"
		_check((PoliceText.node("parceiro/menu/" + said) as Array).has(DialogueManager.current_line.text), "%s, de folga, disse '%s'" % [before, DialogueManager.current_line.text])
		await _advance_to_end()
		await _seconds(1.0)
		_check(partner.state == Partner.State.BASE, "%s, de folga: saiu da base (%s)" % [before, _describe()])
		police.apply_outcome("direcao/batida_empurrou", null)
		_check(not partner.talk.is_about_to("desfecho/batida_empurrou"), "%s, de folga: opina sobre uma batida que não viu" % before)
		await closet.change(Wardrobe.UNIFORM)
		await _seconds(0.5)
		if before == "junto":
			await _check_free("de farda outra vez")
		else:
			_check(partner.state == Partner.State.BASE, "%s, de farda outra vez: %s" % [before, _describe()])
			_check(partner.npc_prompt(partner.npc) == "Chamar Pacheco para a patrulha", "%s, de farda: '%s'" % [before, partner.npc_prompt(partner.npc)])
	GameState.service_count("turnos")
	partner.npc._on_interacted(player)
	await _advance_to_end()
	await _check_free("fechado o turno")
	await _seconds(3.0)
	_check(partner.state == Partner.State.WALK, "chamado de volta, foi embora de novo (%s)" % _describe())


## Corte ou barba nova: ele repara na primeira calmaria dos dois juntos, uma vez só, e no que está valendo. De folga, guarda
## para quando Ventura voltar.
func _visual() -> void:
	var closet := session.wardrobe
	GameState.reset()
	partner.join(partner.npc)                        # partida nova: nem lembra que já largou a patrulha
	var said := partner.talk.said
	GameState.money = 500
	said.clear()
	await closet.buy(Wardrobe.BEARD, "cheia")
	await closet.buy(Wardrobe.BEARD, "bigode")       # mudou de ideia antes de ele dizer
	await _until(func() -> bool: return said.has("visual/bigode"), 25.0)
	await _seconds(8.0)
	_check(said.count("visual/bigode") == 1 and not said.has("visual/cheia"), "da barba, disse %s (%s)" % [said, _describe()])
	said.clear()
	await closet.change("camiseta_jeans")
	await closet.buy(Wardrobe.HAIR, "navalha")
	await _seconds(8.0)
	_check(GameState.off_duty and not said.has("visual/navalha"), "falou do corte sem estar com ele (%s)" % _describe())
	await closet.change(Wardrobe.UNIFORM)
	await _until(func() -> bool: return said.has("visual/navalha"), 40.0)
	_check(said.has("visual/navalha"), "de volta ao serviço, não reparou no corte: %s (%s)" % [said, _describe()])


## Fala com ele e escolhe `act` ("" = pede um conselho).
func _ask(act: String) -> void:
	if not _check(partner.npc_prompt(partner.npc) == "Falar com Pacheco", "sem conversa: '%s' (%s)" % [partner.npc_prompt(partner.npc), _describe()]):
		return
	partner.npc._on_interacted(player)
	await _advance_to_choice()
	await _choose(act)
	await _advance_to_end()
	await get_tree().physics_frame


# ------------------------------------------------------------------ ocorrências

## Numa parada de carro: na calçada, fora da pista, enquanto Ventura fala pela janela; depois, no banco.
func _parada() -> void:
	var c := await _stage(AVENUE, _find(func(f: CarFile) -> bool: return f.complaint == "" and not f.late))
	if c == null or not await _pull_over(c):
		return
	_check(partner.is_riding(), "não estava no carro (%s)" % _describe())
	if not await _to_window():
		return
	await _until(func() -> bool: return partner.state == Partner.State.POST and partner._still > 0.5, 9.0)
	var at := partner.npc.global_position
	var l := car_of(c).to_local(at)
	_check(partner.state == Partner.State.POST and partner._still > 0.0, "não tomou posição (%s)" % _describe())
	_check(l.x > car_of(c).dims.x * 0.5 and absf(l.z) < car_of(c).dims.z, "não ficou do lado da calçada (%s)" % l)
	_check(partner.talk.advice() != "", "sem conselho para a parada")
	await _end_with("liberar")
	await _until(func() -> bool: return police.road.stop == null, 12.0)
	player.global_position = car.door_point(0) + Vector3(0, 0.05, 0)
	await _until(_is_state(Partner.State.WALK), 6.0)
	await _both_in()
	_check(partner.is_riding(), "depois da parada, não voltou para o carro (%s)" % _describe())


func car_of(c: TrafficCar) -> Vehicle:
	return c.body.awake


## Ao volante, em linha reta e devagar, até `ready` ou o prazo.
func _crawl(ready: Callable, limit: float) -> void:
	for i in ceili(limit / 0.25):
		if ready.call():
			break
		session.driving.autopilot = {"accel": 0.3 if car.linear_velocity.length() < 2.0 else 0.0, "steer": 0.0}
		await _seconds(0.25)


## Vê Ventura aceitar dinheiro. Da primeira vez, diz o que viu e fica. Da segunda, diz que vai embora e, acabada a parada,
## vai, a pé; na base, não atende enquanto o turno não fechar. De carona, espera o carro parar. Numa missão, não larga.
func _larga() -> void:
	var id := _find(func(f: CarFile) -> bool: return f.offers and f.late and f.complaint == "" and not f.slow)
	for again: bool in [false, true]:
		GameState.reset()
		if again:
			GameState.service_count(InternalAffairs.TIMES)
		partner.talk.said.clear()
		var c := await _stage(AVENUE, id)
		if c == null or not await _pull_over(c) or not await _to_window():
			return
		await _say("documentos")
		await _end_with("multar")
		await _say("aceitar")
		var line := "desfecho/" + (Partner.WALKS_OUT if again else "suborno_aceitou")
		await _until(func() -> bool: return partner.talk.said.has(line), 16.0)
		_check(partner.talk.said.has(line) and not (again and partner.talk.said.has("desfecho/suborno_aceitou")), "%dª vez: disse %s" % [int(again) + 1, partner.talk.said])
		await _until(func() -> bool: return police.road.stop == null, 12.0)
		await _until(_is_state(Partner.State.HOME), 10.0 if again else 3.0)
		_check((partner.state == Partner.State.HOME) == again and partner.has_walked_out() == again, "%dª vez: %s" % [int(again) + 1, _describe()])
		if not again:
			await _clean()
	player.teleport(_ground(Vector3(40, 0, 150)), 0.0)
	await _until(_is_state(Partner.State.BASE), 10.0)
	player.teleport(partner.npc.global_position + Vector3(0, 0.05, 1.6), 0.0)
	await _seconds(0.5)
	partner.npc._on_interacted(player)
	_check((PoliceText.node("parceiro/menu/recusa") as Array).has(DialogueManager.current_line.text), "chamado de volta no mesmo turno, disse '%s'" % DialogueManager.current_line.text)
	await _advance_to_end()
	await _seconds(1.0)
	_check(partner.state == Partner.State.BASE, "recusou, e veio (%s)" % _describe())
	GameState.service_count("turnos")
	partner.npc._on_interacted(player)
	await _advance_to_end()
	await _check_free("fechado o turno")

	GameState.reset()
	await _at_wheel(AVENUE)
	var bye := "desfecho/" + Partner.WALKS_OUT
	partner.talk.said.clear()
	partner.talk._until.clear()                 # entre uma despedida e outra passa um turno inteiro
	police.radio("teste", [["central", "Recado comprido da Central, para a despedida ter de esperar a sua vez."], ["central", "E a segunda metade dele, porque a Central não economiza palavra."],
		["central", "E a terceira, com o endereço, o ponto de referência e a cor do portão."]])
	session.affairs.take(150)
	session.affairs.take(150)
	await _crawl(func() -> bool: return partner.talk.said.has(bye), 26.0)
	_check(partner.is_riding() and partner.talk.said.has(bye), "com o carro andando, disse %s (%s)" % [partner.talk.said, _describe()])
	partner.talk._next_topic = 0.0              # ele estava para puxar assunto
	await _crawl(func() -> bool: return partner.talk.topic() != "", PartnerTalk.CALM.x + 5.0)
	_check(partner.is_riding() and partner.talk.topic() == "", "de saída, puxou o assunto '%s'" % partner.talk.topic())
	session.driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": true}
	await _until(_is_state(Partner.State.HOME), 12.0)
	session.driving.autopilot = {}
	_check(partner.state == Partner.State.HOME and partner.npc.seating == null and player.ride == car, "com o carro parado, não desceu (%s)" % _describe())

	MissionManager.missions["teste_larga"] = {"id": "teste_larga", "title": "Teste", "chapter": 1, "objectives": [{"id": "fim", "type": "wait", "seconds": 9999.0, "text": "Espere"}]}
	partner.join(partner.npc)
	GameState.reset()
	MissionManager.start_mission("teste_larga")
	await _until(partner.is_around, 8.0)
	_check(partner.is_around(), "não acompanhou a missão (%s)" % _describe())
	session.affairs.take(150)
	session.affairs.take(150)
	await _seconds(5.0)
	_check(partner.is_around() and not partner.has_walked_out(), "largou a missão pela metade (%s)" % _describe())
	MissionManager.reset()
	MissionManager.missions.erase("teste_larga")


## Numa abordagem: atrás e de lado, nunca entre os dois, e menos gente resiste à algema.
func _abordagem() -> void:
	var n := await _someone()
	if n == null:
		return
	_near(n)
	partner.regroup()
	await _seconds(0.2)
	var e := await _stop(n)
	if e == null:
		return
	await _until(func() -> bool: return partner.state == Partner.State.POST and partner._still > 0.5, 8.0)
	_check(partner.state == Partner.State.POST and partner.covers(n), "não cobriu (%s)" % _describe())
	var a := player.global_position
	var line := Geometry3D.get_closest_point_to_segment(partner.npc.global_position, a, n.global_position)
	_check(line.distance_to(partner.npc.global_position) > 1.0, "ficou no meio da conversa (%.1f m da linha entre os dois)" % line.distance_to(partner.npc.global_position))
	var p := police.person_for(n)
	_check(Struggle.chance(p, false, "", true) < Struggle.chance(p, false, "") * 0.7, "com ele, a chance de resistir não cai")
	await _choose("liberar")
	if DialogueManager.is_awaiting_choice() or not DialogueManager.is_active():
		pass
	await _advance(8.0, func() -> bool: return DialogueManager.is_awaiting_choice() or not DialogueManager.is_active())
	if DialogueManager.is_awaiting_choice():
		await _choose(_acts()[0])
		await _advance_to_end(8.0)
	await _until(func() -> bool: return police.encounter == null, 6.0)


func _someone() -> NPC:
	player.teleport(_ground(Vector3(-60, 0, 110)), 0.0)
	await _seconds(2.0)
	for k in 20:
		for n in police.crowd.people_near(player.global_position, 40.0):
			if n.busy_by == null and n.mode == NPC.Mode.AMBIENT and not n.is_seated() and world.layout.surface_height(n.global_position.x, n.global_position.z) > 0.1:
				return n
		await _seconds(1.0)
	_fail("ninguém na rua para abordar")
	return null


## Quem resiste encontra os dois: ele segura do outro lado, e a faixa é mais larga.
func _resiste() -> void:
	var n := await _someone()
	if n == null:
		return
	_near(n)
	await _seconds(0.3)
	partner.npc.place(n.global_position + Vector3(1.4, 0, 0), 0.0, false)
	n.hold()
	n.busy_by = self
	var s := police.start_struggle(n, police.person_for(n))
	_check(s.width > Struggle.WIDTH * 1.2 and s.speed < Struggle.SPEED * 0.9, "segurar não ficou mais fácil (%.2f, %.2f)" % [s.width, s.speed])
	await _until(func() -> bool: return partner.npc.rig.pose == "cuffing", 4.0)
	_check(partner.npc.rig.pose == "cuffing" and partner.npc.global_position.distance_to(n.global_position) < 1.3, "não ajudou a segurar (%s)" % _describe())
	police.end_struggle()
	n.hand_back()


## Quem ficou sob custódia não fica sozinho: ele espera junto enquanto Ventura se afasta.
func _custodia() -> void:
	var n := await _someone()
	if n == null:
		return
	_near(n)
	police.custody = Custody.new()
	police.custody.ended.connect(police._on_custody_ended)
	police.add_child(police.custody)
	n.take_over(police.custody)
	police.custody.begin(police, n, police.person_for(n), true, "")
	await _seconds(1.0)
	_check(partner.follower.side > 0.0, "com alguém sob custódia, não trocou de lado")
	var from := n.global_position
	player.global_position = _ground(from + Vector3(20, 0, 0))         # de uma vez, para longe: a pessoa para e espera
	await _until(func() -> bool: return partner.npc.global_position.distance_to(n.global_position) < 1.6, 11.0)
	if police.custody != null and n.global_position.distance_to(player.global_position) > Custody.WAIT_RANGE:
		_check(partner.state == Partner.State.POST and partner.npc.global_position.distance_to(n.global_position) < 2.5,
			"deixou sozinha a pessoa sob custódia (%s; ela andou %.1f m)" % [_describe(), n.global_position.distance_to(from)])
	else:
		_fail("a pessoa não ficou para trás")


## Fuga a pé: ele corre, e no fim está solto de novo, tenha ajudado ou não.
func _corrida() -> void:
	var n := await _someone()
	if n == null:
		return
	_near(n)
	await _seconds(0.3)
	var from := partner.npc.global_position
	var p := police.start_pursuit(n)
	if not _check(p != null, "a perseguição não começou"):
		return
	p.forced_answer = 0
	var most := 0.0
	var near := INF
	var t := 0.0
	var how := {"": ""}
	p.ended.connect(func(_a: Variant = null, _b: Variant = null) -> void: how[""] = p.how)
	player.use_input_override = true
	while t < 45.0 and police.pursuit == p:
		var to := (n.global_position - player.global_position) * Vector3(1, 0, 1)
		player.camera_rig.yaw = CityLayout.yaw_from_dir(to.normalized())
		player.input_override = Vector2(0, -1)
		await get_tree().physics_frame
		t += STEP
		if is_instance_valid(p) and police.pursuit == p and p.phase == Pursuit.Phase.RUN:
			most = maxf(most, partner.npc.global_position.distance_to(from))
			near = minf(near, partner.npc.global_position.distance_to(n.global_position))
	player.input_override = Vector2.ZERO
	player.use_input_override = false
	print("  corrida de %.0f s: foi a %.0f m, chegou a %.1f m de quem fugia, terminou em '%s' %s" % [t, most, near, police.last_outcome, how[""]])
	_check(t < 1.5 or most > 3.0, "não correu (%.1f m em %.0f s)" % [most, t])
	_check(partner.state != Partner.State.CHASE or police.pursuit != null, "continua correndo sem ninguém fugindo")


## Ele fecha a passagem longe de Ventura: a pessoa para, e ele fica com ela até Ventura chegar.
func _cercou() -> void:
	var n := await _someone()
	if n == null:
		return
	_near(n)
	partner.regroup()
	await _seconds(0.3)
	partner.npc.global_position = _ground(player.global_position + (player.global_position - n.global_position).normalized() * 12.0)
	var p := police.start_pursuit(n)
	if not _check(p != null, "a perseguição não começou"):
		return
	p.forced_answer = 0
	await _seconds(4.0)                             # Ventura fica parado; quem foge ganha distância
	if not _check(is_instance_valid(p) and police.pursuit == p and p.phase == Pursuit.Phase.RUN, "a corrida acabou antes da hora"):
		return
	partner.npc.global_position = n.global_position + p.runner.direction * 1.6
	await _until(func() -> bool: return police.encounter != null, 4.0)
	if not _check(police.encounter != null and police.encounter.npc == n, "fechar a passagem não parou quem fugia"):
		return
	var far := player.global_position.distance_to(n.global_position)
	await _seconds(12.0)
	_check(police.encounter != null and partner.covers(n), "a %.0f m de Ventura, não segurou a pessoa (%s, %s)" % [far, police.last_outcome, _describe()])
	_near(n)
	await _seconds(0.5)
	_check(police.encounter != null and police.encounter.phase == Encounter.Phase.HELD, "a pessoa não esperou por Ventura")
	_check(partner.talk.said.has("perseguicao/a_pe"), "saiu correndo calado (%s)" % str(partner.talk.said))


## Duas pessoas no chão: ele cuida de uma enquanto Ventura cuida da outra.
func _feridos() -> void:
	var n := await _someone()
	if n == null:
		return
	var two: Array[NPC] = [n]
	for o in police.crowd.people_near(player.global_position, 60.0):
		if two.size() < 2 and o != n and o.busy_by == null and o.mode == NPC.Mode.AMBIENT:
			two.append(o)
	if not _check(two.size() == 2, "faltou gente na rua"):
		return
	two[1].global_position = n.global_position + Vector3(2.6, 0, 0)
	var a := Accident.new()
	police.road.add_child(a)
	police.road.accident = a
	a.begin(police, Accident.Cause.PUSHED, car, false)
	a.resolved.connect(police.road._on_accident_resolved)
	for v in two:
		a.add(v, car, Vector3(3.0, 0, 0))
	await _seconds(1.0)
	_near(two[0])
	await _seconds(0.4)
	two[0]._on_interacted(player)
	await _until(func() -> bool: return police.road.accident == null, 14.0)
	_check(police.road.accident == null and police.last_outcome.begins_with("socorreu"), "com os dois, o socorro não acabou (%s, %s)" % [police.last_outcome, _describe()])


## No assalto, entra como aliado e volta a ser só o parceiro quando acaba.
func _confronto() -> void:
	player.teleport(_ground(Vector3(-60, 0, 110)), 0.0)
	await _seconds(1.0)
	var foe := await _someone()
	if foe == null:
		return
	var c := police.start_confrontation({"center": player.global_position, "half": Vector2(20, 20),
		"foes": [{"role": "nervoso", "npc": foe, "person": police.person_for(foe), "posto": foe.global_position, "yaw": 0.0}]})
	if not _check(c != null, "o confronto não começou"):
		return
	await _until(func() -> bool: return partner.state == Partner.State.FIGHT, 6.0)
	_check(partner.state == Partner.State.FIGHT and c.allies.size() == 1 and c.allies[0].npc == partner.npc, "não entrou no confronto (%s)" % _describe())
	await _seconds(1.0)
	c.cancel()
	await _seconds(0.3)
	await _check_free("depois do confronto")


# ------------------------------------------------------------------ o que ele diz

## No carro, com tudo calmo, puxa conversa; um chamado corta, e depois ela continua de onde parou.
func _conversas() -> void:
	await _by_the_car(Vector3(1.9, 0, 1.5))
	await _both_in()
	var talk := partner.talk
	var spoken: Array[String] = []
	var listen := func(_who: String, text: String, _d: float) -> void: spoken.append(text)
	EventBus.subtitle_bark.connect(listen)
	talk._next_topic = 0.0
	await _until(func() -> bool: return talk.topic() != "" and talk._line >= 2, 40.0)
	var id := talk.topic()
	if not _check(id != "", "não puxou conversa"):
		EventBus.subtitle_bark.disconnect(listen)
		return
	var lines: Array = talk._topic.falas
	police.radio("teste", [["central", "Carcará 14, só conferindo a escuta."]])
	await _seconds(1.0)
	_check(talk._cut >= 0.0, "o rádio não cortou a conversa")
	await _until(func() -> bool: return talk.heard().has(id), 90.0)
	EventBus.subtitle_bark.disconnect(listen)
	_check(talk.heard().has(id), "a conversa '%s' não foi até o fim (linha %d de %d)" % [id, talk._line, lines.size()])
	var order: Array[int] = []
	for l: Array in lines:
		order.append(spoken.rfind(l[1]))
	_check(not order.has(-1), "faltaram falas da conversa '%s': %s" % [id, order])
	for k in range(1, order.size()):
		_check(order[k] > order[k - 1], "a conversa '%s' saiu fora de ordem" % id)
	_check(PoliceText.node("parceiro/retoma").any(func(t: String) -> bool: return spoken.has(t)), "voltou ao assunto sem avisar")
	talk._next_topic = 0.0
	await _until(func() -> bool: return talk.topic() != "", 40.0)
	_check(talk.topic() != "" and talk.topic() != id, "repetiu a conversa '%s'" % id)


## O que ele repara na direção: sinal vermelho, calçada, contramão, pressa, batida.
func _repara() -> void:
	await _by_the_car(Vector3(1.9, 0, 1.5))
	await _both_in()
	var seen: Array[String] = []
	partner.talk.watch.noticed.connect(func(what: String) -> void: seen.append(what))
	var net := traffic.net
	# sinal fechado
	var red: RoadNetwork.Lane = null
	for l in net.lanes:
		if l.junction == null and l.to != null and l.to.lights and l.length > 60.0 and l.open and traffic.plan.aspect(l.to, l.group) == SignalPlan.Aspect.RED \
				and traffic.plan.red_left(l.to, l.group) > 9.0 and l.dir.is_equal_approx(l.dir.snapped(Vector3.ONE)):
			red = l
			break
	if _check(red != null, "nenhum sinal fechado para testar"):
		await _roll(red.at(red.length - 24.0), red.dir, 10.0, 4.5)
		_check(seen.has("sinal"), "não reparou no sinal vermelho (%s)" % str(seen))
	seen.clear()
	# sinal aberto, dentro do limite: nada a dizer
	var avenue: RoadNetwork.Lane = net.nearest(AVENUE).lane
	await _roll(avenue.at(6.0), avenue.dir, 10.0, 2.5)
	_check(seen.is_empty(), "reclamou de quem dirigia direito (%s)" % str(seen))
	await _roll(avenue.at(avenue.length * 0.5), -avenue.dir, 10.0, 2.6)
	_check(seen.has("contramao"), "não reparou na contramão (%s)" % str(seen))
	seen.clear()
	await _roll(avenue.at(4.0), avenue.dir, 29.0, 3.8, true)
	_check(seen.has("rapido"), "não reparou na pressa (%s)" % str(seen))
	seen.clear()
	car.set_siren_mode(Vehicle.Siren.LIGHTS)
	await _roll(avenue.at(avenue.length * 0.5), -avenue.dir, 10.0, 2.6)
	_check(not seen.has("contramao"), "com as luzes ligadas, reclamou da contramão")
	car.set_siren_mode(Vehicle.Siren.OFF)
	seen.clear()
	car.crashed.emit(5.0, car.global_position, null)
	await _seconds(1.6)
	car.crashed.emit(11.0, car.global_position, null)
	_check(seen.has("batida") and seen.has("batida_forte"), "não sentiu as batidas (%s)" % str(seen))


## Empurra a viatura por `seconds` a `speed`, partindo de `at`.
func _roll(at: Vector3, dir: Vector3, speed: float, seconds: float, hold: bool = false) -> void:
	car.place(at + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(dir))
	car.release()
	car.start_moving(dir * speed)
	session.driving.autopilot = {"accel": 1.0 if hold else 0.25, "steer": 0.0}
	await _seconds(seconds)
	session.driving.autopilot = {"accel": -1.0, "steer": 0.0}
	await _until(func() -> bool: return absf(car.speed) < 0.8, 6.0)
	session.driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": true}
	await _seconds(0.3)


## Depois de um desfecho, a opinião; se vier outro em seguida, só a última.
func _opina() -> void:
	partner.talk.said.clear()
	police.apply_outcome("conversa_seca", null)
	police.apply_outcome("transito/orientou", null)
	await _seconds(6.0)
	_check(partner.talk.said.has("desfecho/orientou") and not partner.talk.said.has("desfecho/conversa_seca"), "opinião: %s" % str(partner.talk.said))
	partner.talk.said.clear()
	partner._enter(Partner.State.WAIT)
	player.global_position = _ground(player.global_position + Vector3(60, 0, 0))
	police.apply_outcome("conversa_gentil", null)
	await _seconds(6.0)
	_check(partner.talk.said.is_empty(), "opinou de longe: %s" % str(partner.talk.said))
	player.global_position = partner.npc.global_position + Vector3(1.5, 0.05, 0)
	partner._enter(Partner.State.JOIN)


# ------------------------------------------------------------------ interrupções

## Teletransporte, cena e fim de partida em qualquer estado: nada fica preso.
func _sumico() -> void:
	for s: String in ["andando", "embarcando", "no carro", "descendo", "esperando", "de carona", "indo para a base"]:
		await _by_the_car(Vector3(-2.0, 0, 1.2))
		match s:
			"embarcando", "no carro", "descendo":
				session.driving.enter(car)
				if s == "embarcando":
					await _until(func() -> bool: return partner._seat_t >= 0.0, 6.0)
				else:
					await _until(func() -> bool: return partner.is_riding() and session.driving.phase == Driving.Phase.DRIVING, 8.0)
				if s == "descendo":
					session.driving.leave()
					await _until(_is_state(Partner.State.ALIGHT), 4.0)
					await _seconds(0.2)
			"esperando":
				partner._enter(Partner.State.WAIT)
			"de carona":
				partner._enter(Partner.State.LIFT)
			"indo para a base":
				partner._enter(Partner.State.HOME)
		await get_tree().physics_frame
		if s == "indo para a base":
			partner._enter(Partner.State.JOIN)
		player.teleport(_ground(Vector3(-60, 0, 110)), 0.0)
		await _seconds(0.4)
		await _check_free("teletransporte com ele " + s)
	# partida nova com ele no carro
	await _by_the_car(Vector3(1.9, 0, 1.5))
	await _both_in()
	var home: Vector3 = partner._home.pos
	session.new_shift()
	await _seconds(1.0)
	await _check_free("num plantão novo")
	_check(partner._home.pos.distance_to(home) < 0.1, "a base dele mudou de lugar (%s)" % str(partner._home.pos))
	# e o fim da partida
	var n := partner.npc
	session.end_session()
	await _seconds(0.3)
	_check(partner.npc == null and n.busy_by == null and n.global_position.distance_to(home) < 1.0 and n.seating == null and n.visible,
		"no fim da partida, não voltou a ser quem era (por %s, a %.1f m da base)" % [n.busy_by, n.global_position.distance_to(home)])
	session.new_shift()
	police.calls.enabled = false
	await _seconds(1.0)


## No meio do túnel e em cima do elevado: desce junto, anda ao lado e volta para o carro, sempre no piso da via.
func _tunel() -> void:
	for where: Vector3 in [Vector3(487, 4.4, -300), Vector3(620, 7.6, -513)]:
		traffic.enabled = false
		traffic.restart()
		world.streamer.ensure_loaded(where)
		var me := await _at_wheel(where)
		session.driving.autopilot = {"accel": -1.0, "steer": 0.0}
		await _until(func() -> bool: return absf(car.speed) < 0.4, 6.0)
		session.driving.autopilot = {}
		session.driving.leave()
		await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 8.0)
		await _until(_is_state(Partner.State.WALK), 8.0)
		_check(partner.npc.seating == null and partner.distance() < 7.0, "em %s, não desceu junto (%s)" % [where, _describe()])
		session.camera_rig.snap_behind(CityLayout.yaw_from_dir(me.lane.heading(me.at)))
		var from := player.global_position
		var far := 0.0
		var off := 0.0
		player.use_input_override = true
		player.input_override = Vector2(0, -1)
		for i in 300:
			await get_tree().physics_frame
			far = maxf(far, partner.distance())
			for p: Vector3 in [player.global_position, partner.npc.global_position]:
				off = maxf(off, absf(p.y - world.layout.floor_at(p)))
		player.input_override = Vector2.ZERO
		player.use_input_override = false
		_check(from.distance_to(player.global_position) > 12.0, "em %s, Ventura andou só %.1f m" % [where, from.distance_to(player.global_position)])
		_check(far < 7.0 and off < 0.35, "em %s, ficou a %.1f m, ou a %.2f m do piso" % [where, far, off])
		player.global_position = car.door_point(0) - car.global_transform.basis.x * 0.4 + Vector3(0, 0.05, 0)
		player.reset_physics_interpolation()
		await _seconds(0.4)
		var r := await _both_in(14.0)
		_check(partner.is_riding(), "em %s, não voltou para o carro (%s)" % [where, _describe()])
		if verbose:
			print("    em %s: a no máximo %.1f m, de volta ao banco em %.1f s" % [where, far, r.t])
		await _clean()


# ------------------------------------------------------------------ Ventura de moto

## Na moto ele não sobe: fica, avisa e chega de carona quando Ventura desce. Se Ventura volta logo, seguem a pé; e na
## viatura, embarca como sempre.
func _de_moto() -> void:
	await _by_the_car(Vector3(-2.0, 0, 1.2))
	var bike := Vehicle.create("moto_policia") as Motorcycle
	bike.setup({"id": "moto_teste", "kind": "moto_policia", "pos": _ground(car.to_global(Vector3(-0.4, 0, 6.5))), "yaw": car.rotation.y, "drive": true})
	world.add_child(bike)
	await _mount(bike)
	_check(partner.state == Partner.State.LOST and partner.npc.seating == null and partner.distance() < 12.0, "Ventura na moto, e ele %s" % _describe())
	_check(partner.talk.said.has("carro/moto"), "não disse que fica (%s)" % str(partner.talk.said))
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 6.0)
	player.global_position = _ground(partner.npc.global_position + Vector3(1.6, 0, 0))
	await _until(_is_state(Partner.State.WALK), 6.0)
	_check(partner.state == Partner.State.WALK and partner.talk.said.has("carro/moto_voltou"), "Ventura desceu ao lado dele, e ele %s, %s" % [_describe(), str(partner.talk.said)])
	# agora vai embora de vez
	await _mount(bike)
	var l: RoadNetwork.Lane = traffic.net.nearest(Vector3(-200, 0, -141)).lane
	bike.place(l.at(20.0) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.dir))
	bike.release()
	await _seconds(0.1)
	_check(partner.distance() > 110.0, "a moto só foi a %.0f m" % partner.distance())
	await _until(_is_state(Partner.State.LIFT), 40.0)
	_check(partner.state == Partner.State.LIFT, "não pediu carona (%s)" % _describe())
	await _seconds(Partner.LIFT_TIME + 4.0)
	_check(partner.state == Partner.State.LIFT and not partner.npc.visible, "apareceu com Ventura ainda na moto (%s)" % _describe())
	session.driving.leave()
	await _until(_is_state(Partner.State.JOIN), 30.0)
	_check(partner.npc.visible, "Ventura desceu e ele não chegou (%s)" % _describe())
	# com Ventura de pé na pista, ele espera na calçada em vez de andar ao lado
	var here := func() -> bool: return partner.state == Partner.State.WALK or partner.state == Partner.State.JOIN and partner._waits_on_curb()
	await _until(here, 40.0)
	await _seconds(2.0)
	_check(here.call() and partner.talk.said.has("carro/moto_carona"), "chegou calado, ou não chegou (%s, %s)" % [_describe(), str(partner.talk.said)])
	bike.queue_free()
	# e na viatura, como sempre
	await _by_the_car(Vector3(-2.0, 0, 1.2))
	await _both_in()
	_check(partner.is_riding(), "depois da moto, não embarcou na viatura (%s)" % _describe())


func _mount(bike: Motorcycle) -> void:
	player.global_position = bike.door_point(0) + Vector3(0, 0.05, 0)
	await _seconds(0.2)
	session.driving.enter(bike)
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 5.0)
	_check(session.driving.phase == Driving.Phase.DRIVING, "não montou")
