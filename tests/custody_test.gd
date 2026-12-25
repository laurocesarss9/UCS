extends "res://tests/road_test.gd"
## Teste de levar alguém no banco de trás (src/police/custody.gd, custody_ride.gd, custody_talk.gd, station_desk.gd): a pessoa
## dá a volta no carro e senta sem atravessar a lataria, viaja, desce e chega ao balcão; cada relato tem o seu desfecho; o
## parceiro fica com ela enquanto Ventura busca a viatura; batida, abandono e pane contam. No Porto Novo, a base recebe a
## pessoa (handover_post.gd) e o hospital cuida de quem se machucou no caminho (health_care.gd). E, interrompida em
## qualquer ponto, a cena não deixa ninguém preso.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/custody_test.tscn [-- _viagem _portas ... vezes=N detalhes]

const CASES := ["_viagem", "_portas", "_mesa", "_busca", "_sozinho", "_batida", "_quebrada", "_apoio", "_volta_atras", "_interrompe", "_noticia", "_base", "_hospital", "_de_moto"]
const Step := CustodyRide.Step
const CORNER := Vector3(-60.0, 0.0, 110.0)          # calçada na Princesa

var desk: StationDesk:
	get:
		return police.desk
var custody: Custody:
	get:
		return police.custody

var _seed := 0


func _ready() -> void:
	tag = "custodia"
	partnered = true
	await _run_cases(CASES)


func _clean() -> void:
	var n := custody.npc if custody != null else null
	await super()
	GameState.set_flag(StationDesk.FLAG, [])
	GameState.set_flag(PartnerTalk.FLAG, [])
	_join(true)
	police.partner.regroup()
	await _seconds(0.3)
	_check(police.is_idle() and desk.step == StationDesk.Step.IDLE and player.speed_cap == INF and player.control_enabled and player.rig.reach.is_empty(),
		"depois do caso, sobrou coisa (%s, balcão %s, controle %s)" % [police.is_idle(), StationDesk.Step.keys()[desk.step], player.control_enabled])
	_check(n == null or n.seating == null, "a pessoa ficou sentada no carro")
	for m: String in ["custodia", "apoio"]:
		_check(not WorldRegistry.markers.has(m), "o marcador '%s' ficou no mapa" % m)
	for part in 4:
		_check(car.visual.is_door_shut(car.visual.door_of(part)), "a porta %d da viatura ficou aberta" % part)


func _join(on: bool) -> void:
	if on == (police.partner.npc != null):
		return
	if on:
		police.partner.join(session.entities.npc("npc_pacheco"))
	else:
		police.partner.leave()


# ------------------------------------------------------------------ gestos

## Viatura encostada em `at`, na mão da rua; Ventura na calçada, ao lado dela.
func _park(at: Vector3) -> void:
	traffic.enabled = false
	traffic.restart()
	var near := traffic.net.nearest(at)
	var l: RoadNetwork.Lane = near.lane
	var p := l.at(near.s)
	var out := Vector3(-l.dir.z, 0.0, l.dir.x)
	while world.layout.is_carriageway(p.x + out.x * 1.2, p.z + out.z * 1.2):
		p += out * 0.1
	car.repair()
	car.set_present(true)
	car.place(p + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.dir))
	car.release()
	player.teleport(_ground(car.to_global(Vector3(3.0, 0, 1.0))), CityLayout.yaw_from_dir(-out))
	await _seconds(0.6)


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, world.layout.surface_height(p.x, p.z) + 0.02, p.z)


## Alguém com esta pendência ("mandado", "objeto" ou "nada") em `at`.
func _someone(at: Vector3, issue: String = "mandado") -> NPC:
	_seed += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_seed, "custodia"])
	var n := session.crowd.borrow(Appearance.random(rng, "princesa"), "princesa")
	n.place(_ground(at), 0.0)
	for k in 6000:
		n.person_seed = hash([_seed, k, issue])
		n.person = null
		if String(police.person_for(n).issue.get("tipo", "nada")) == issue:
			break
	await _seconds(0.2)
	return n


## Já algemado, em `at`, sem passar pela abordagem.
func _cuffed(at: Vector3, justified: bool = true, weak: bool = false) -> NPC:
	var n := await _someone(at)
	var c := Custody.new()
	c.weak = weak
	police.custody = c
	c.ended.connect(police._on_custody_ended)
	police.add_child(c)
	n.take_over(c)
	c.begin(police, n, police.person_for(n), justified, "Mandado de prisão em aberto")
	return n


## Ventura diante da porta de trás `door`, olhando para ela.
func _at_door(door: int) -> void:
	var p := car.door_point(door)
	var out := (p - car.global_position).slide(Vector3.UP).normalized()
	player.global_position = _ground(p + out * 0.75)
	player.velocity = Vector3.ZERO
	player.rotation.y = CityLayout.yaw_from_dir(-out)
	player.reset_physics_interpolation()
	await _seconds(0.25)


func _prompt() -> String:
	player.interactor.refresh()
	return player.interactor.current.get_prompt() if player.interactor.current != null else ""


## Usa a porta e espera acabar. Devolve quanto tempo a pessoa passou dentro da lataria antes de sentar (s).
func _use_door(door: int, verb: String) -> Dictionary:
	await _at_door(door)
	var text := _prompt()
	if not _check(text.begins_with(verb), "na porta %d, o aviso é '%s'" % [door, text]):
		return {"ok": false, "inside": 0.0, "t": 0.0}
	player.interactor.try_interact()
	var n := custody.npc
	var r := {"ok": true, "inside": 0.0, "t": 0.0}
	_check(custody.ride.is_busy() and not player.control_enabled, "a porta não fez nada (%s)" % Step.keys()[custody.ride.step])
	while custody != null and custody.ride.is_busy() and r.t < 14.0:
		if custody.ride.step == Step.TO_DOOR:
			var l := car.to_local(n.global_position)
			if absf(l.x) < car.dims.x * 0.5 - 0.05 and absf(l.z) < car.dims.z * 0.5 - 0.05:
				r.inside += STEP
		await get_tree().physics_frame
		r.t += STEP
	_check(player.control_enabled and player.rig.reach.is_empty() and not player.is_gliding(), "Ventura ficou preso à porta")
	await _seconds(0.5)
	_check(car.visual.is_door_shut(car.visual.door_of(door)), "a porta %d ficou aberta" % door)
	return r


func _load(door: int = Vehicle.REAR_RIGHT) -> bool:
	var r := await _use_door(door, "Pôr ")
	return _check(custody != null and custody.ride.is_aboard() and custody.npc.ride == car and custody.npc.rig.pose == "ride_cuffed" and player.speed_cap == INF,
		"não sentou no banco de trás (%s)" % str(r))


func _drive() -> void:
	player.global_position = _ground(car.door_point(0) + Vector3(0, 0.05, 0))
	await _seconds(0.1)
	session.driving.enter(car)
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 5.0)
	_check(session.driving.phase == Driving.Phase.DRIVING, "não assumiu o volante (%s)" % session.driving.why_not(car))
	if police.partner.npc != null:
		await _until(police.partner.is_riding, 9.0)


func _get_out() -> void:
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 9.0)
	await _seconds(0.3)


## Ventura anda até `to` pelos comandos de quem joga: sobe meio-fio, esbarra em parede e desvia de quem está na frente.
func _go(to: Vector3, limit: float = 20.0) -> void:
	var stick := BotStick.new(player)
	var t := 0.0
	while t < limit:
		var d := (to - player.global_position) * Vector3(1, 0, 1)
		if d.length() < 0.35 or d.length() < 1.2 and not session.crowd.people_near(to, 0.7).is_empty():
			break                            # chegou, ou tem alguém parado bem no ponto
		player.camera_rig.yaw = CityLayout.yaw_from_dir(d.normalized())
		stick.push(d, STEP)
		await get_tree().physics_frame
		t += STEP
	stick.drop()
	_check(t < limit, "Ventura não chegou a %s (parou em %s)" % [to, player.global_position])


## Vai a pé até o balcão, com a pessoa atrás.
func _to_counter() -> void:
	for p: Vector3 in [Vector3(player.global_position.x, 0, -159.6), Vector3(-453.0, 0, -159.6), desk.at("entrada"), desk.at("atendimento")]:
		await _go(p)
	player.face_towards(desk.clerk().global_position)
	await _until(func() -> bool: return custody == null or desk.can_receive(custody), 6.0)
	await _seconds(0.5)


## Ventura e alguém algemado, já diante do balcão.
func _at_counter(justified: bool = true, weak: bool = false) -> NPC:
	player.teleport(desk.at("atendimento") + Vector3(0, 0.05, 0), 0.0)
	await _seconds(0.5)
	var n := await _cuffed(desk.at("atendimento") + Vector3(1.0, 0, 0.7), justified, weak)
	await _seconds(0.4)
	return n


## Fala com Telma e responde com `acts`, na ordem. A conversa vai até o fim.
func _report(acts: Array) -> void:
	var text := _prompt()
	if not _check(text.begins_with("Apresentar ") and player.interactor.current == desk.clerk().interactable, "no balcão, o aviso é '%s'" % text):
		return
	player.interactor.try_interact()
	_check(DialogueManager.active_id == StationDesk.TALK, "a conversa do balcão não começou")
	for act: String in acts:
		await _advance_to_choice(9.0)
		await _choose(act)
	await _advance_to_end(12.0)
	await _seconds(0.2)


## A pessoa passou pela porta da custódia, e Cássio voltou ao lugar dele com a porta trancada.
func _check_taken(n: NPC) -> void:
	var t := {"": 0.0}
	var who := n.person_seed
	await _until(func() -> bool:
		t[""] += STEP
		return _is_gone(n, who), 25.0)
	_check(_is_gone(n, who), "a pessoa não foi levada (%s, em %s)" % [StationDesk.Step.keys()[desk.step], n.global_position])
	await _until(func() -> bool: return desk.step == StationDesk.Step.IDLE, 15.0)
	await _seconds(0.8)
	var d := desk.door()
	_check(desk.step == StationDesk.Step.IDLE and not d.is_open and d.locked, "a porta da custódia ficou %s" % ("aberta" if d.is_open else "destrancada"))
	_check(desk.guard().busy_by == null and desk.guard().global_position.distance_to(desk.at("inspetor")) < 0.4, "Cássio não voltou ao lugar dele")
	if verbose:
		print("    levada em %.1f s" % t[""])


# ------------------------------------------------------------------ casos

## Da ordem de parada ao registro: algema, banco de trás, a cidade inteira pelo trânsito, balcão.
func _viagem() -> void:
	await _park(CORNER)
	var n := await _someone(player.global_position + car.global_transform.basis.z * 3.0)
	if await _stop(n) == null:
		return
	await _choose("documento")
	await _advance_to_choice()
	await _choose("conduzir")
	await _advance_to_end(12.0)
	await _seconds(2.0)
	if not _check(custody != null and custody.standing() == "justa", "a custódia não começou"):
		return
	_check(custody.support == null and WorldRegistry.markers.has("custodia"), "com a viatura ao lado, pediu apoio (%s)" % custody.status_text())
	if not await _load():
		return
	await _drive()
	_check(session.guide.target().position.distance_to(desk.at("entrada")) < 1.0, "a rota não vai para a delegacia")
	traffic.enabled = true
	bot.careful = true
	if not _check(bot.go(traffic.net, desk.at("entrada")), "sem caminho até a delegacia"):
		return
	var t := 0.0
	while not bot.done and t < 170.0 and bot.stuck < 20.0:
		await get_tree().physics_frame
		t += STEP
		bot.tick(STEP)
	bot.stop()
	print("  %.0f s de viagem, conversas: %s, batidas: %s" % [t, custody.talk.said if custody != null else [], custody.hurt if custody != null else "?"])
	if not _check(custody != null and car.global_position.distance_to(desk.at("entrada")) < Custody.STATION, "não chegou (%s, parado há %.0f s)" % [car.global_position, bot.stuck]):
		return
	_check(custody.talk.said.size() >= 2, "ninguém conversou no caminho")
	await _get_out()
	_check(police.partner.npc.seating == null, "o parceiro não desceu")
	if not (await _use_door(Vehicle.REAR_RIGHT, "Tirar ")).ok:
		return
	_check(custody.ride.step == Step.ON_FOOT and n.seating == null and n.rig.pose == "cuffed" and player.speed_cap < 3.0, "não desceu algemado e a pé")
	await _to_counter()
	var rep := int(GameState.reputation.comunidade)
	await _report((["ferida_assumiu"] if custody.hurt else []) + ["familia"])
	_check(police.custody == null and police.last_outcome == "conducao_justa", "o registro: '%s'" % police.last_outcome)
	_check(int(GameState.reputation.comunidade) > rep, "avisar a família não contou")
	await _check_taken(n)


## As duas portas de trás, com a pessoa em volta do carro, e com um lado colado no muro.
func _portas() -> void:
	await _park(CORNER)
	for door: int in [Vehicle.REAR_RIGHT, Vehicle.REAR_LEFT]:
		for spot: Vector3 in [Vector3(1.9, 0, 2.0), Vector3(-1.8, 0, -1.4), Vector3(1.6, 0, -2.9), Vector3(0.2, 0, 3.4)]:
			var n := await _cuffed(car.to_global(spot))
			var r := await _use_door(door, "Pôr ")
			_check(custody.ride.is_aboard() and n.ride == car, "de %s pela porta %d: não sentou" % [spot, door])
			_check(r.inside < 0.05, "de %s pela porta %d: atravessou a lataria por %.2f s" % [spot, door, r.inside])
			_check(r.t < 8.0, "de %s pela porta %d: levou %.1f s" % [spot, door, r.t])
			if verbose:
				print("    de %s pela porta %d: %.1f s" % [spot, door, r.t])
			# desce pela outra
			var other := Vehicle.REAR_LEFT if door == Vehicle.REAR_RIGHT else Vehicle.REAR_RIGHT
			await _use_door(other, "Tirar ")
			_check(custody.ride.step == Step.ON_FOOT and n.fits_at(n.global_position) and absf(car.to_local(n.global_position).x) > car.dims.x * 0.5,
				"desceu dentro de alguma coisa (%s)" % car.to_local(n.global_position))
			custody.cancel()
			await _seconds(0.3)


## Cada jeito de contar o que aconteceu, no balcão.
func _mesa() -> void:
	for c: Array in [[true, false, false, [""], "conducao_justa", []], [true, true, false, ["conducao_achado_honesto"], "conducao_achado_honesto", []],
			[true, true, false, [""], "conducao_achado_fraco", []], [false, false, false, ["soltura"], "soltura", []], [false, false, false, [""], "conducao_abusiva", []],
			[true, false, true, ["ferida_assumiu", "familia"], "conducao_justa", ["ferida_assumiu", "familia"]], [true, false, true, ["ferida_escondeu", ""], "conducao_justa", ["ferida_escondeu"]]]:
		var n := await _at_counter(c[0], c[1])
		custody.hurt = c[2]
		var extras := custody.extras
		await _report(c[3])
		_check(police.last_outcome == c[4] and Array(extras) == c[5], "%s: desfecho '%s' %s" % [str(c), police.last_outcome, extras])
		_check(police.is_idle(), "%s: a custódia continua" % c[4])
		if c[4] == "soltura":
			await _until(func() -> bool: return n.global_position.z > -160.5, 14.0)
			_check(n.visible and n.global_position.z > -160.5 and n.rig.pose != "cuffed", "solto, não foi embora (%s)" % n.global_position)
			await _seconds(1.0)
			_check(n.busy_by == null, "solto, não voltou para a rua (%s)" % n.busy_by)
		else:
			await _check_taken(n)


## A viatura ficou longe: a pessoa espera com o parceiro, e Ventura vai buscar.
func _busca() -> void:
	var graph := world.layout.ped
	var way := graph.route(graph.position(graph.nearest(CORNER, 60.0)), graph.position(graph.nearest(Vector3(66, 0, 40), 60.0)))
	while PedGraph.length_of(way) > 52.0:
		way.remove_at(way.size() - 1)
	await _park(way[way.size() - 1])
	var far := way[0]
	player.teleport(far, 0.0)
	await _seconds(0.5)
	var n := await _cuffed(far + Vector3(1.0, 0, 0.6))
	await _seconds(2.0)
	_check(custody.support == null, "com a viatura a %.0f m, pediu apoio" % car.global_position.distance_to(far))
	_near(n)
	await _seconds(0.2)
	n._on_interacted(player)
	await _advance_to_choice()
	await _choose("espera")
	await _advance_to_end()
	_check(custody.status_text().begins_with("Traga a viatura"), "o que fazer: '%s'" % custody.status_text())
	for p in way:
		await _go(p)
	_check(n.global_position.distance_to(far) < 3.0, "pediu para esperar, e a pessoa veio atrás")
	_check(police.partner.state == Partner.State.POST and police.partner.covers(n), "o parceiro não ficou com a pessoa (%s, a %.0f m dela)" % [
		Partner.State.keys()[police.partner.state], police.partner.npc.global_position.distance_to(n.global_position)])
	_check(player.speed_cap == INF, "indo buscar a viatura, continua no passo da escolta")
	_check(session.driving.why_not(car) == "", "não deixa buscar a viatura: %s" % session.driving.why_not(car))
	player.global_position = _ground(car.door_point(0))
	await _seconds(0.1)
	session.driving.enter(car)
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 5.0)
	await _seconds(1.0)
	_check(session.driving.is_driving() and police.partner.npc.seating == null and police.partner.covers(n), "o parceiro largou a pessoa para entrar no carro (%s)" % Partner.State.keys()[police.partner.state])
	_check(custody != null and n.global_position.distance_to(far) < 3.0, "a pessoa saiu do lugar com Ventura no carro")
	# traz o carro até perto deles
	var lane := traffic.net.nearest(n.global_position)
	car.place(lane.lane.at(lane.s) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(lane.lane.dir))
	car.release()
	await _seconds(0.5)
	await _get_out()
	await _go(n.global_position + Vector3(1.2, 0, 0.4))
	await _seconds(1.0)
	_check(custody != null and not custody.needs_guard() and police.partner.state != Partner.State.LOST, "voltou, e %s" % Partner.State.keys()[police.partner.state])
	await _load()


## Ventura sai de perto: com o parceiro na porta, tudo bem; sem ninguém, a pessoa reclama, isso conta e outra equipe vem.
func _sozinho() -> void:
	await _park(CORNER)
	await _cuffed(player.global_position + Vector3(0.8, 0, 0.8))
	if not await _load():
		return
	player.global_position = _ground(car.global_position + car.global_transform.basis.z * 30.0 + car.global_transform.basis.x * 3.0)
	await _until(func() -> bool: return police.partner.state == Partner.State.POST, 10.0)
	await _seconds(4.0)
	_check(police.partner.keeps(car.global_position) and custody._alone < 6.0, "o parceiro não ficou na porta (%s, %.0f s só)" % [Partner.State.keys()[police.partner.state], custody._alone])
	_join(false)
	await _until(func() -> bool: return custody.extras.has("largou_no_carro"), Custody.NEGLECT + 10.0)
	_check(custody != null and custody.extras.has("largou_no_carro"), "deixar alguém trancado não contou")
	custody._alone = Custody.RESCUE - 1.0
	var n := custody.npc
	var who := n.person_seed
	await _until(func() -> bool: return custody == null, 4.0)
	_check(custody == null and police.last_outcome == "esqueceu_no_carro" and _is_gone(n, who), "ninguém veio buscar (%s)" % police.last_outcome)


## Batida com alguém algemado atrás: o susto, o machucado, e o que se diz disso no balcão.
func _batida() -> void:
	await _park(CORNER)
	var n := await _cuffed(player.global_position + Vector3(0.8, 0, 0.8))
	if not await _load():
		return
	await _drive()
	car.crashed.emit(4.5, car.global_position, null)
	_check(not custody.hurt, "um esbarrão machucou")
	car.crashed.emit(11.0, car.global_position, null)
	_check(custody.hurt, "uma batida forte não machucou quem está algemado")
	await _seconds(1.0)
	_check(custody != null and n.seating != null, "a batida desfez a custódia")
	await _get_out()


## A viatura não anda mais: tira a pessoa, espera o apoio e entrega.
func _quebrada() -> void:
	await _park(CORNER)
	var n := await _cuffed(player.global_position + Vector3(0.8, 0, 0.8))
	if not await _load():
		return
	car.condition = 0.0
	await _until(func() -> bool: return custody.support != null, 5.0)
	_check(custody.support != null, "com a viatura quebrada, não veio apoio")
	await _use_door(Vehicle.REAR_RIGHT, "Tirar ")
	_check(custody.door_text(car, Vehicle.REAR_RIGHT) == "", "põe a pessoa de volta num carro quebrado")
	await _hand_to_support(n)
	_check(police.last_outcome == "conducao_justa" and custody == null, "a entrega ao apoio: %s" % police.last_outcome)


func _hand_to_support(n: NPC) -> void:
	var c := custody
	if not await _support_here(c):
		return
	player.global_position = _ground(c.support.meeting_point() + Vector3(1.2, 0, 0.6))
	n.global_position = _ground(player.global_position + Vector3(0.7, 0, 0.7))
	c.follower.reset()
	await _until(func() -> bool: return c.support.npc_prompt(c.support.officer) != "", 12.0)
	c.support.npc_interacted(c.support.officer, player)
	await _advance_to_end(8.0)
	await _seconds(0.3)


## Sem viatura por perto, o rádio pede apoio sozinho. Com ela, só se Ventura pedir; e pôr a pessoa no carro dispensa.
func _apoio() -> void:
	await _park(CORNER)
	car.set_present(false)
	await _cuffed(player.global_position + Vector3(0.8, 0, 0.8))
	await _until(func() -> bool: return custody.support != null, 5.0)
	_check(custody.support != null, "sem viatura, não pediu apoio")
	custody.cancel()
	car.set_present(true)
	await _seconds(0.5)
	var n := await _cuffed(player.global_position + Vector3(0.8, 0, 0.8))
	await _seconds(2.5)
	_check(custody.support == null, "com a viatura ao lado, pediu apoio sozinho")
	_near(n)
	await _seconds(0.2)
	n._on_interacted(player)
	await _advance_to_choice()
	await _choose("apoio")
	await _advance_to_end()
	_check(custody.support != null, "pedir apoio pelo rádio não fez nada")
	await _load()
	_check(custody.support == null and not WorldRegistry.markers.has("apoio"), "com a pessoa no carro, o apoio continua vindo")


## Dentro do carro, sem falar em soltar; do lado de fora, volta atrás.
func _volta_atras() -> void:
	await _park(CORNER)
	var n := await _cuffed(player.global_position + Vector3(0.8, 0, 0.8), false)
	if not await _load():
		return
	_check(n.interactable == null or custody.npc_prompt(n) == "", "conversa com quem está dentro do carro")
	await _use_door(Vehicle.REAR_LEFT, "Tirar ")
	_near(n)
	await _seconds(0.2)
	n._on_interacted(player)
	await _advance_to_choice()
	await _choose("soltar")
	await _advance_to_end()
	await _seconds(0.3)
	_check(custody == null and police.last_outcome == "soltura" and n.visible and n.rig.pose != "cuffed", "soltar no caminho: %s" % police.last_outcome)


## Teletransporte no meio de cada etapa.
func _interrompe() -> void:
	for s: Step in [Step.TO_DOOR, Step.SITTING, Step.ABOARD, Step.GETTING_OUT]:
		await _park(CORNER)
		await _cuffed(player.global_position + Vector3(-0.4, 0, 2.6))
		await _at_door(Vehicle.REAR_RIGHT)
		player.interactor.try_interact()
		if s == Step.GETTING_OUT:
			await _until(func() -> bool: return custody.ride.is_aboard(), 9.0)
			await _at_door(Vehicle.REAR_RIGHT)
			player.interactor.try_interact()
		await _until(func() -> bool: return custody.ride.step == s, 9.0)
		_check(custody.ride.step == s, "não chegou a %s" % Step.keys()[s])
		await _stop_here(Step.keys()[s])
	for acts: int in 3:
		await _at_counter()
		await _until(func() -> bool: return _prompt().begins_with("Apresentar"), 3.0)
		player.interactor.try_interact()
		if acts == 0:
			await _seconds(0.5)
			_check(DialogueManager.active_id == StationDesk.TALK, "a conversa não começou")
		else:
			await _advance_to_choice(9.0)
			await _choose("familia")
			await _advance_to_end(9.0)
			await _until(func() -> bool: return desk.step == [StationDesk.Step.OPENING, StationDesk.Step.LEADING, StationDesk.Step.BACK][acts], 14.0)
		await _stop_here("no balcão, %d" % acts)


func _stop_here(when: String) -> void:
	var n := custody.npc if custody != null else null
	player.teleport(GameSession.SHIFT_START, PI)
	await _seconds(0.4)
	_check(police.is_idle() and player.control_enabled and player.rig.reach.is_empty() and player.speed_cap == INF, "%s: interrompido, sobrou alguma coisa" % when)
	_check(desk.step == StationDesk.Step.IDLE and not DialogueManager.is_active(), "%s: o balcão continuou" % when)
	_check(n == null or not n.visible or n.busy_by == null, "%s: a pessoa ficou presa" % when)
	_check(desk.guard().global_position.distance_to(desk.at("inspetor")) < 0.4 and desk.guard().busy_by == null, "%s: Cássio ficou fora do lugar" % when)
	for i in 4:
		_check(car.visual.is_door_shut(car.visual.door_of(i)), "%s: a porta %d ficou aberta" % [when, i])


## Tempos depois, Telma conta no que deu, uma vez só.
func _noticia() -> void:
	var n := await _at_counter(true, true)
	await _report([""])
	await _check_taken(n)
	_check(desk._cases().size() == 1, "o caso não ficou guardado")
	player.teleport(desk.at("atendimento") + Vector3(0, 0.05, 0), 0.0)
	await _seconds(0.6)
	_check(not _prompt().begins_with("Perguntar"), "notícia antes da hora")
	GameState.play_time += StationDesk.LATER
	await _until(func() -> bool: return _prompt().begins_with("Perguntar"), 3.0)
	_check(_prompt() == "Perguntar a Telma sobre um caso", "sem notícia do caso: '%s'" % _prompt())
	player.interactor.try_interact()
	_check(DialogueManager.active_id == StationDesk.NEWS, "Telma não contou nada")
	await _advance_to_end()
	await _seconds(0.5)
	_check(desk._cases().is_empty() and not _prompt().begins_with("Perguntar"), "a mesma notícia de novo")


# ------------------------------------------------------------------ Porto Novo

func _post() -> HandoverPost:
	return police.desks[1] as HandoverPost


## Da rua até Prates: a rota aponta para a base, a viatura entra pelo portão, a pessoa desce, é entregue e some pela porta;
## Prates volta ao posto. Depois, com a pessoa machucada e sem motivo nenhum.
func _base() -> void:
	var post := _post()
	await _park(Vector3(838, 0, -363))
	var n := await _cuffed(player.global_position + car.global_transform.basis.z * 2.0)
	_check(custody.desk == post, "perto da base, a condução vai para '%s'" % custody.desk.title)
	if not await _load():
		return
	await _drive()
	_check(session.guide.target().position.distance_to(post.arrival()) < 1.0 and WorldRegistry.markers.custodia.label == "Base do Porto", "a rota não vai para a base")
	bot.follow(PackedVector3Array([car.global_position, Vector3(852, 0, -363), Vector3(859, 0, -361.6), Vector3(863, 0, -357), Vector3(864, 0, -350), Vector3(864, 0, -341)]))
	var t := 0.0
	while not bot.done and t < 40.0 and bot.stuck < 8.0:
		await get_tree().physics_frame
		t += STEP
		bot.tick(STEP)
	bot.stop()
	await _seconds(1.0)
	_check(car.global_position.z > -352.0 and car.condition > 95.0, "a viatura não entrou no pátio: %s, com %.0f" % [car.global_position, car.condition])
	_check(custody.status_text() == "Pare no pátio da base e desça", "ao chegar, o aviso é '%s'" % custody.status_text())
	await _get_out()
	var r := await _use_door(Vehicle.REAR_RIGHT, "Tirar ")
	if not r.ok:
		return
	_check(custody.status_text().ends_with("até Prates"), "no pátio, o aviso é '%s'" % custody.status_text())
	await _go(post.counter() + Vector3(0.5, 0, -1.7), 25.0)
	await _deliver(post, n, [], "conducao_justa")
	# a pessoa se machucou na viatura, e não havia motivo para trazê-la
	player.teleport(post.counter() + Vector3(0.5, 0.05, -1.7), PI)
	await _seconds(0.4)
	n = await _cuffed(post.counter() + Vector3(1.8, 0, -1.4), false)
	custody.hurt = true
	await _seconds(0.3)
	await _deliver(post, n, ["Pessoa machucada em batida da viatura"], "conducao_abusiva")


## Fala com Prates e confere a entrega: desfecho, folha de serviço, a pessoa para dentro e Prates no lugar dela.
func _deliver(post: HandoverPost, n: NPC, notes: Array, outcome: String) -> void:
	player.face_towards(post.officer().global_position)
	await _until(func() -> bool: return custody == null or post.can_receive(custody), 8.0)
	await _seconds(0.4)
	var text := _prompt()
	if not _check(text.begins_with("Entregar ") and text.ends_with(" a Prates"), "diante de Prates, o aviso é '%s'" % text):
		return
	player.interactor.try_interact()
	_check(DialogueManager.active_id == HandoverPost.TALK, "a conversa com Prates não começou")
	await _advance_to_end(12.0)
	await _seconds(0.3)
	_check(custody == null and police.last_outcome == outcome, "entregue, o desfecho foi '%s'" % police.last_outcome)
	for note: String in notes:
		_check(GameState.service.registros.any(func(e: Dictionary) -> bool: return String(e.texto).begins_with(note)), "na folha de serviço não há '%s'" % note)
	var last := {"at": n.global_position}      # recolhida, a pessoa vai para longe: vale o último lugar em que foi vista
	var who := n.person_seed
	await _until(func() -> bool:
		last.at = last.at if _is_gone(n, who) else n.global_position
		return _is_gone(n, who), 14.0)
	_check(_is_gone(n, who) and last.at.distance_to(post.entrance()) < 0.6, "a pessoa não entrou na base: sumiu em %s" % last.at)
	await _until(func() -> bool: return post.step == HandoverPost.Step.IDLE, 16.0)
	_check(post.officer().visible and post.officer().busy_by == null and post.officer().global_position.distance_to(post.counter()) < 0.4, "Prates não voltou ao posto")
	await _seconds(0.3)


## Alguém se machucou na viatura: a emergência atende antes da delegacia. Contar ou esconder pesa no fim, e o balcão já não
## pergunta do machucado. Interrompido no meio, ninguém fica preso.
func _hospital() -> void:
	var place: Dictionary = session.care.places.filter(func(p: Dictionary) -> bool: return p.id == "hospital_porto")[0]
	var rute := WorldRegistry.get_entity(place.npc) as NPC
	for act: String in ["ferida_assumiu", "ferida_escondeu", ""]:
		player.teleport(place.at + Vector3(-2.2, 0.05, -1.0), place.yaw)
		await _seconds(0.5)
		var n := await _cuffed(place.at + Vector3(-0.6, 0, -1.4))
		await _seconds(0.5)
		player.face_towards(rute.global_position)
		await _seconds(0.3)
		_check(_prompt() == "Conversar com Rute" or _prompt() == "Falar com %s (sob custódia)" % n.person.first_name, "sem machucado, o aviso é '%s'" % _prompt())
		custody.hurt = true
		await _seconds(0.5)
		var text := _prompt()
		if not _check(text.begins_with("Pedir atendimento para "), "com alguém machucado, o aviso é '%s'" % text):
			return
		var before := session.care.served
		var hour := world.time_of_day.hour
		player.interactor.try_interact()
		_check(DialogueManager.active_id == HealthCare.TALK, "a conversa da emergência não começou")
		await _advance_to_choice(9.0)
		if act == "":
			police.reset()
			await _seconds(0.5)
			_check(custody == null and not session.care.is_busy() and rute.scene == null and player.control_enabled, "interrompido, o atendimento continuou")
			continue
		await _choose(act)
		await _advance_to_end(12.0)
		await _seconds(0.1)
		_check(session.care.is_busy() and not player.control_enabled, "acabou a conversa e ninguém foi atendido")
		await _until(func() -> bool: return not session.care.is_busy(), 5.0)
		await _seconds(0.3)
		_check(session.care.served == before + 1 and wrapf(world.time_of_day.hour - hour, 0.0, 24.0) > HealthCare.HOURS - 0.01, "o atendimento não levou tempo nenhum")
		_check(custody != null and not custody.hurt and custody.extras == ([act, HealthCare.NOTE] as Array[String]) and player.control_enabled,
			"depois do hospital: ferida %s, notas %s" % [custody.hurt, custody.extras])
		_check(custody.needs_guard() == false and custody.status_text() != "", "a custódia não seguiu adiante")
		custody._end("conducao_justa")
		await _seconds(0.3)
		for note: String in ["Pessoa levada à emergência antes da delegacia", "Pessoa machucada em batida da viatura" if act == "ferida_assumiu" else "Pessoa machucada na viatura"]:
			_check(GameState.service.registros.any(func(e: Dictionary) -> bool: return String(e.texto).begins_with(note)), "na folha de serviço não há '%s'" % note)
		session.crowd.dismiss(n, true)
	# o papel do hospital chega ao balcão da delegacia
	var last := await _at_counter()
	custody.note(HealthCare.NOTE)
	await _seconds(0.3)
	await _report([""])
	_check(police.last_outcome == "conducao_justa", "com o papel do hospital, o registro deu '%s'" % police.last_outcome)
	await _check_taken(last)


## Numa moto não cabe quem está sob custódia: Ventura só sai nela se o parceiro ficar com a pessoa. A viatura continua
## sendo o caminho.
func _de_moto() -> void:
	await _park(CORNER)
	_join(false)
	var n := await _cuffed(player.global_position + Vector3(0.8, 0, 0.8))
	var bike := Vehicle.create("moto_policia") as Motorcycle
	bike.setup({"id": "moto_teste", "kind": "moto_policia", "pos": _ground(car.to_global(Vector3(0.6, 0, 6.0))), "yaw": car.rotation.y, "drive": true})
	world.add_child(bike)
	await _seconds(0.3)
	var told := {"text": ""}
	var on := func(text: String, _k: String) -> void: told.text = text
	EventBus.notification_requested.connect(on)
	session.driving.enter(bike)
	await _seconds(0.3)
	EventBus.notification_requested.disconnect(on)
	_check(session.driving.phase == Driving.Phase.ON_FOOT and String(told.text).contains("moto"), "com alguém algemado, saiu de moto (%s)" % told.text)
	_check(PoliceDirector.patrol_car(bike.global_position, 30.0) == car, "a pessoa iria na moto")
	_check(bike.find_children("*", "Interactable", true, false).size() == 0 and not bike.has_rear(), "a moto tem porta de trás")
	_check(await _load() and n.ride == car, "não embarcou na viatura")
	bike.queue_free()
