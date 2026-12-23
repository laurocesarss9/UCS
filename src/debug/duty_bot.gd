class_name DutyBot
extends RefCounted
## Uma ocorrência de viatura do começo ao fim, com os comandos de quem joga: alcança um carro com queixa de furto, manda
## encostar, fala com quem dirige pela janela e na calçada, detém, põe no banco de trás, atravessa a cidade e entrega no
## balcão da Delegacia Distrital.

signal moment(id: String)

const KINDS := ["sedan", "hatch", "suv"]
const AHEAD := Vector2(26.0, 110.0)      # o carro surge a esta distância, no caminho da delegacia (m)
const CHASE_LIMIT := 80.0                # até ele estar parado, com a viatura atrás (s)
const TRIP_LIMIT := 200.0

var hands: BotHands
var car: Vehicle                         # a viatura
var police: PoliceDirector
var notes: PackedStringArray = []


func _init(h: BotHands, patrol: Vehicle) -> void:
	hands = h
	car = patrol
	police = h.session.police


func play() -> void:
	Struggle.forced = 0                  # quem resiste à algema é por sorteio, e tem teste próprio
	var partner := police.partner
	if partner.npc != null and not await hands.until(partner.is_riding, 12.0):
		hands.fail("Pacheco não entrou na viatura")
	var c := _suspect()
	if c == null:
		hands.fail("não surgiu nenhum carro com queixa de furto")
		return
	if await _pull_over(c) and await _talk() and await _arrest() and await _load() and await _travel():
		await _report()


## Um carro furtado à frente da viatura, com alguém que não foge nem complica.
func _suspect() -> TrafficCar:
	var layout := hands.session.world.layout
	var id := CarFile.find(KINDS, func(f: CarFile) -> bool: return f.complaint == "furto" and f.flight == "" and f.driver.issue.is_empty() \
		and not f.slow and not f.late and f.licence == "em_dia", "centro", layout)
	var net := layout.streets
	var me := net.nearest(car.global_position, -car.global_transform.basis.z)
	var run: float = -me.s
	for l in net.route(me.lane, net.nearest(police.desk.at("entrada")).lane):
		var s := maxf(AHEAD.x - run, 4.0)
		while s < l.length - 4.0 and run + s < AHEAD.y:
			var c := hands.session.traffic.spawn(id.kind, l, s)
			if c != null:
				c.body.paint = id.paint
				c.body.plate = id.plate
				c.habit = Motorist.Habit.NONE
				return c
			s += 6.0
		run += l.length
	return null


## Vai atrás dele, dá a ordem quando ele está na mira e espera, parado atrás.
func _pull_over(c: TrafficCar) -> bool:
	hands.wheel.tail(c, 7.0)
	var road := police.road
	var t := 0.0
	var again := 0.0
	while t < CHASE_LIMIT:
		var dt := await hands.step()
		t += dt
		hands.wheel.tick(dt)
		if road.stop == null:
			if t > again and road.verb() != "" and road.watch.target == c:
				again = t + 1.0
				hands.tap("drive_order")
		elif road.stop.phase == TrafficStop.Phase.WAITING and absf(car.speed) < 0.3 and car.global_position.distance_to(c.position()) < 26.0:
			break
		elif t > again and road.stop.can_insist():
			again = t + 8.0
			hands.tap("drive_order")
	hands.wheel.stop()
	if road.stop == null or road.stop.phase != TrafficStop.Phase.WAITING:
		return hands.fail("o carro não encostou em %.0f s (%s, %s)" % [t, c.position(), c.why])
	notes.append("queixa de furto: %s encostou em %.0f s" % [road.stop.file.label().to_lower(), t])
	return await hands.step_out()


func _talk() -> bool:
	var stop := police.road.stop
	var window := stop.car.door_point(0)
	if not await hands.walk(window + stop.car.global_transform.basis.z * 1.0):
		return false
	await hands.stand(hands.player.global_position, stop.npc.global_position)
	if not await hands.use("Falar com"):
		return false
	if not await hands.until(func() -> bool: return stop.phase == TrafficStop.Phase.TALKING and DialogueManager.is_active(), 8.0):
		return hands.fail("a conversa pela janela não começou")
	await hands.listen()
	moment.emit("plantao_janela")
	if not await hands.choose("descer"):
		return false
	await hands.listen()
	if not await hands.until(func() -> bool: return stop.phase == TrafficStop.Phase.ON_FOOT and police.encounter != null, 25.0):
		return hands.fail("quem dirigia não desceu para conversar")
	return true


func _arrest() -> bool:
	var who := police.encounter.npc
	await hands.walk(who.global_position, 1.6)
	await hands.stand(hands.player.global_position, who.global_position)
	if not await hands.use("Falar com") or not await hands.choose("queixa") or not await hands.choose("conduzir"):
		return false
	await hands.listen()
	if not await hands.until(func() -> bool: return police.custody != null, 6.0):
		return hands.fail("ninguém ficou sob custódia (%s, %s)" % [police.last_outcome,
			"resistiu" if police.struggle != null else Encounter.Phase.keys()[police.encounter.phase] if police.encounter != null else "sem abordagem"])
	if police.custody.standing() != "justa":
		hands.fail("com a queixa confirmada, a condução é '%s'" % police.custody.standing())
	return true


func _load() -> bool:
	var npc := police.custody.npc
	await hands.walk(hands.beside(car, Vehicle.REAR_RIGHT), 1.0)
	await hands.at_door(car, Vehicle.REAR_RIGHT)
	if not await hands.use("Pôr ", 15.0):
		return hands.fail("a pessoa ficou a %.1f m da porta (%s)" % [npc.global_position.distance_to(car.door_point(Vehicle.REAR_RIGHT)), police.custody.status_text() if police.custody != null else police.last_outcome])
	await hands.until(func() -> bool: return police.custody == null or not police.custody.ride.is_busy(), 16.0)
	if police.custody == null or not police.custody.ride.is_aboard():
		return hands.fail("a pessoa não sentou no banco de trás")
	moment.emit("plantao_banco_de_tras")
	return true


func _travel() -> bool:
	if not await hands.take_wheel(car):
		return false
	if police.partner.npc != null:
		await hands.until(police.partner.is_riding, 12.0)
	var trip := await hands.drive_to(police.desk.at("entrada"), TRIP_LIMIT, 20.0)
	notes.append("até a delegacia: %.0f m em %.0f s, %d conversas no caminho" % [trip.m, trip.s, police.custody.talk.said.size() if police.custody != null else 0])
	if police.custody == null or car.global_position.distance_to(police.desk.at("entrada")) > Custody.STATION:
		return hands.fail("a viatura não chegou à delegacia (%s)" % car.global_position)
	return await hands.step_out()


## Tira a pessoa do carro, vai até o balcão e responde o que Telma pergunta.
func _report() -> void:
	var desk := police.desk
	await hands.at_door(car, Vehicle.REAR_RIGHT)
	if not await hands.use("Tirar ", 4.0):
		return
	await hands.until(func() -> bool: return not police.custody.ride.is_busy(), 14.0)
	if police.custody.ride.step != CustodyRide.Step.ON_FOOT:
		hands.fail("a pessoa não desceu da viatura")
		return
	var door := desk.at("entrada")
	var along := signf(door.x - hands.player.global_position.x)
	while absf(door.x - hands.player.global_position.x) > 12.0:      # pela calçada, até a porta ficar perto
		if not await hands.walk(Vector3(hands.player.global_position.x + along * 10.0, 0, door.z + 1.6), 1.0):
			return
	for p: Vector3 in [door + Vector3(0, 0, 1.6), door, desk.at("atendimento")]:
		if not await hands.walk(p, 0.6):
			return
	await hands.stand(hands.player.global_position, desk.clerk().global_position)
	if not await hands.use("Apresentar ", 10.0):
		return
	await hands.step()
	moment.emit("plantao_balcao")
	while await hands.listen():
		DialogueManager.choose(0)
		await hands.step()
	if not await hands.until(func() -> bool: return police.custody == null, 5.0) or police.last_outcome != "conducao_justa":
		hands.fail("no balcão, o desfecho foi '%s'" % police.last_outcome)
		return
	notes.append("entregue no balcão da delegacia")
