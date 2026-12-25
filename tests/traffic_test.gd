extends "res://tests/game_test.gd"
## Teste do trânsito (src/traffic): sinais, motoristas que não batem nem furam o vermelho, pedestres que
## esperam a vez.
##
## O fluxo é simulado sem esperar os quadros (Traffic.advance direto): minutos de cidade em segundos.
## Uso: godot --headless --fixed-fps 60 --path . res://tests/traffic_test.tscn [-- _fluxo minutos=3 carros=54 vezes=5 semente=100 ...]

const CASES := ["_sinais", "_fluxo", "_porto", "_andares", "_madrugada", "_travessia", "_na_frente", "_quase", "_batida", "_fuga", "_a_caminho",
	"_imprudente", "_sirene", "_estreita", "_cruzamento", "_vez_do_onibus", "_fila", "_apertado", "_ziper", "_tiro", "_atropelado",
	"_motos", "_corredor", "_corredor_anda", "_corredor_sirene", "_corredor_encosta", "_corredor_juntas"]
const STEP := 1.0 / 60.0

var traffic: Traffic
var minutes := 3.0


## Um ônibus de linha: o caminho dele é aquele, por mais que demore.
class Itinerary extends RoadTrip:
	var turn: RoadNetwork.Lane

	func _init(t: RoadNetwork.Lane) -> void:
		turn = t

	func turn_at(l: RoadNetwork.Lane) -> RoadNetwork.Lane:
		return turn if l == turn.prev[0] else null

	func may_use(_l: RoadNetwork.Lane) -> bool:
		return true


## O que se vê de fora durante a simulação.
class Watch:
	var traffic: Traffic
	var layout: CityLayout
	var lane_of: Dictionary = {}          # número do carro → faixa na última olhada
	var hits: Array[String] = []          # carros um dentro do outro
	var ran: Array[String] = []           # passaram no vermelho
	var sneaked := 0                      # ... por costume (Motorist.RED_LIGHT): só quando não vinha ninguém
	var off: Array[String] = []           # fora da pista
	var stuck: Dictionary = {}            # número → maior espera
	var turned := {}
	var crossed := 0
	var changes := 0
	var km := 0.0
	var speeds := [0.0, 0.0]              # soma das velocidades em avenida e em rua
	var seen := [0, 0]
	var frames := 0

	func look(step_n: int) -> void:
		frames += 1
		var plan := traffic.plan
		for c in traffic.cars:
			if c.body.awake != null:
				continue
			var was: RoadNetwork.Lane = lane_of.get(c.number)
			if was != c.lane:
				lane_of[c.number] = c.lane
				if was != null and c.lane.junction != null:
					crossed += 1
					turned[c.lane.turn] = int(turned.get(c.lane.turn, 0)) + 1
					if c.lane.junction.lights and not plan.asleep and plan.aspect(c.lane.junction, c.lane.group) == SignalPlan.Aspect.RED \
							and plan.since(c.lane.junction, c.lane.group) > SignalPlan.GREEN[c.lane.group] + SignalPlan.YELLOW + 1.2:
						if c.habit == Motorist.Habit.RED_LIGHT and traffic.now - c.ran_light < 4.0:
							sneaked += 1
						else:
							ran.append("carro %d no cruzamento %d" % [c.number, c.lane.junction.id])
				elif was != null and c.lane == was.left or was != null and c.lane == was.right:
					changes += 1
			stuck[c.number] = maxf(float(stuck.get(c.number, 0.0)), c.waiting)
			km += c.v * STEP / 1000.0
			if c.lane.junction == null:
				var g := 0 if c.lane.count > 1 else 1
				speeds[g] += c.v
				seen[g] += 1
		if step_n % 12 != 0:
			return
		for i in traffic.cars.size():
			var a := traffic.cars[i]
			var p := a.position()
			if a.lane.edge == 0 and not layout.is_road(p) and off.size() < 20:
				off.append("carro %d em %s" % [a.number, p])
			for k in range(i + 1, traffic.cars.size()):
				var b := traffic.cars[k]
				if a.position().distance_squared_to(b.position()) < 200.0 and a.body.awake == null and b.body.awake == null \
						and Fleet.touching(a.transform(), a.body.half, b.transform(), b.body.half, -0.12) and hits.size() < 40:
					hits.append("%d e %d em %s (%s s=%.1f v=%.1f lado %.1f | %s s=%.1f v=%.1f lado %.1f)" % [a.number, b.number, p,
						_lane(a), a.s, a.v, a.side, _lane(b), b.s, b.v, b.side])

	func _lane(c: TrafficCar) -> String:
		return "faixa %d" % c.lane.id if c.lane.junction == null else "conversão %d do cruzamento %d" % [c.lane.id, c.lane.junction.id]


func _ready() -> void:
	tag = "transito"
	var only: Array = []
	var times := 1
	var from := -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("vezes="):
			times = a.trim_prefix("vezes=").to_int()
		elif a.begins_with("semente="):
			from = a.trim_prefix("semente=").to_int()
		elif a.begins_with("minutos="):
			minutes = a.trim_prefix("minutos=").to_float()
		elif a.begins_with("carros="):
			Settings.profile.cars = a.trim_prefix("carros=").to_int()
		elif a.begins_with("_"):
			only.append(a)
	if not await _start_shift(17.5):
		return
	traffic = session.traffic
	for test: String in CASES:
		if not only.is_empty() and not only.has(test):
			continue
		for k in times:
			var t0 := Time.get_ticks_msec()
			if from >= 0:
				traffic.rng.seed = from + k
			await call(test)
			await _clean()
			print("· %s: %.1f s" % [test, (Time.get_ticks_msec() - t0) / 1000.0])
	_finish()


func _clean() -> void:
	police.reset()
	world.time_of_day.set_hour(17.5)
	player.teleport(GameSession.SHIFT_START, PI)
	player.revive()
	await _seconds(0.3)


# ------------------------------------------------------------------ casos

## Nunca há verde (nem amarelo) para os dois lados; todos têm a sua vez; dá tempo de atravessar a pé.
func _sinais() -> void:
	var plan := SignalPlan.new()
	var lit := 0
	for j in world.layout.streets.junctions:
		if not j.lights:
			continue
		lit += 1
		var greens := [0.0, 0.0]
		var t := 0.0
		while t < SignalPlan.CYCLE:
			plan.time = t
			var a := plan.aspect(j, 0)
			var b := plan.aspect(j, 1)
			_check(a == SignalPlan.Aspect.RED or b == SignalPlan.Aspect.RED, "cruzamento %d aberto para os dois lados aos %.1f s" % [j.id, t])
			greens[0] += 0.25 * float(a == SignalPlan.Aspect.GREEN)
			greens[1] += 0.25 * float(b == SignalPlan.Aspect.GREEN)
			t += 0.25
		_check(greens[0] > 15.0 and greens[1] > 10.0, "cruzamento %d com pouco verde: %s" % [j.id, str(greens)])
	_check(lit >= 20, "só %d cruzamentos com sinal" % lit)
	for l in world.layout.streets.lanes:
		if l.junction == null and l.open and l.to != null and l.to.lights and not l.next.is_empty():
			_check(traffic.lights.heads_of(l.to, l.group) > 0, "quem vem pela faixa %d não tem semáforo para olhar" % l.id)
	for w in traffic.crosswalks.walks:
		if w.junction == null or not w.junction.lights:
			continue
		var over := _light_over(w)
		_check(over < 0 or over == w.group, "quem atravessa a faixa de pedestres %d olha o sinal da outra rua" % w.id)
		_check(is_equal_approx(w.length, maxf(w.rect.size.x, w.rect.size.y)), "a faixa de pedestres %d está medida pelo lado curto (%.1f m)" % [w.id, w.length])
		var most: float = SignalPlan.CYCLE - SignalPlan.GREEN[w.group] - SignalPlan.YELLOW
		_check(most > w.length / 1.35 * 0.92 + 1.0, "faixa de pedestres %d: %.0f m não cabem em %.0f s" % [w.id, w.length, most])
	plan.tick(0.0, 2.0)
	_check(plan.aspect(world.layout.streets.junctions[0], 0) == SignalPlan.Aspect.FLASH, "de madrugada o sinal devia piscar")


## Grupo do sinal de quem segue reto por cima de `w`, ou −1 se ninguém segue.
func _light_over(w: Crosswalks.Walk) -> int:
	for o in w.lanes:
		if o.junction == w.junction and o.turn == RoadNetwork.Turn.STRAIGHT:
			return o.group
	return -1


## Minutos de hora do rush em três lugares: ninguém bate, ninguém fura o sinal, ninguém fica preso.
func _fluxo() -> void:
	for at: Vector3 in [Vector3(-178, 0.2, 20), Vector3(-240, 0.2, -140), Vector3(-200, 0.2, 226)]:
		await _simulate(at, 17.5, minutes)


## No Porto Novo: na boca do túnel, no meio das ruas de mão única e na avenida do cais, onde o elevado chega.
func _porto() -> void:
	for at: Vector3 in [Vector3(475.4, 0.3, -172), Vector3(609, 0.2, -471), Vector3(905, 0.2, -530)]:
		await _simulate(at, 17.5, minutes)


## Rua embaixo do elevado e pista em cima dele: gente parada numa não segura os carros da outra.
func _andares() -> void:
	var way := world.layout.ways[0]
	# de mureta a mureta, do começo ao fim, há piso: também nas emendas da curva
	var gaps: Array[Vector3] = []
	var along := 0.0
	while along < way.length:
		for i in 33:
			var p := way.at(along, lerpf(-0.495, 0.495, i / 32.0) * way.width)
			if absf(world.layout.floor_at(p) - p.y) > 0.1:
				gaps.append(p)
		along += 0.5
	_check(gaps.is_empty(), "%d lugares da via sem piso, como %s" % [gaps.size(), gaps[0] if not gaps.is_empty() else Vector3.ZERO])
	var on_deck := way.at(way.project(Vector3(600, 7.6, -510)), 2.05)
	for up: bool in [true, false]:
		player.teleport(Vector3(on_deck.x - 22.0, 0.2, on_deck.z - 14.0), 0.0)
		await _seconds(0.4)
		for c in traffic.cars.duplicate():
			traffic.drop(c)
		traffic.enabled = false
		player.global_position = on_deck + Vector3(0, 0.05, 0) if up else Vector3(on_deck.x, 0.05, on_deck.z)
		player.reset_physics_interpolation()
		await _seconds(0.3)
		var gone := {}
		for where: Vector3 in [on_deck, Vector3(on_deck.x, 0.0, on_deck.z)]:
			var hit := traffic.net.nearest(where)
			var l: RoadNetwork.Lane = hit.lane
			_check(absf(l.at(hit.s).y - where.y) < 0.5, "a faixa mais perto de %s é a do outro andar" % where)
			var c := traffic.spawn("sedan", l, float(hit.s) - 32.0)
			if not _check(c != null, "não surgiu carro em %s" % where):
				continue
			c.v = 6.0
			gone[c] = where
		await _seconds(9.0)
		for c: TrafficCar in gone:
			var same := absf((gone[c] as Vector3).y - player.global_position.y) < 2.0
			var gap := c.mover.gap(player.global_position)
			var past := c.mover.local(player.global_position).y < 0.0 or c.lane.junction != null
			_check(same != past, "Ventura %s, carro %s: %s (a %.1f m)" % ["em cima" if up else "embaixo", "de cima" if (gone[c] as Vector3).y > 3.0 else "de baixo",
				"passou" if past else "parou", gap])
			_check(not same or gap > 0.4, "encostou em Ventura")
		traffic.enabled = true


func _madrugada() -> void:
	await _simulate(Vector3(-240, 0.2, -140), 2.0, minutes)


## Gente atravessando com e sem sinal, no meio do trânsito: espera a vez, chega do outro lado antes de o sinal abrir para
## os carros e ninguém encosta nela; os motoristas param.
func _travessia() -> void:
	for spot: Array in [[Vector3(-240, 0.2, -140), true], [Vector3(-178, 0.2, 40), false]]:
		player.teleport(spot[0], 0.0)
		world.time_of_day.set_hour(17.5)
		await _seconds(0.3)
		var walks := traffic.crosswalks.walks.filter(func(w: Crosswalks.Walk) -> bool:
			return traffic.obeys_signal(w) == spot[1] and w.junction != null and w.lanes.size() > 0 and w.length > 6.0 \
				and Vector3(w.rect.get_center().x, 0, w.rect.get_center().y).distance_to(player.global_position) < 75.0)
		walks.sort_custom(func(a: Crosswalks.Walk, b: Crosswalks.Walk) -> bool: return a.length > b.length)
		var people: Array[Dictionary] = []
		for w: Crosswalks.Walk in walks.slice(0, 5) + walks.slice(-4):
			var c := Vector3(w.rect.get_center().x, 0.16, w.rect.get_center().y)
			var out := (Vector3(0, 0, 1) if w.along_z else Vector3(1, 0, 0)) * (w.length * 0.5 + 1.2)
			var n := session.crowd.borrow(session.crowd.appearance_of_row(people.size()), "princesa")
			n.place(c - out, 0.0, false)
			var y0 := Vector3(0, -0.16, 0)
			n.walk_path(PackedVector3Array([c - out * (1.0 - 1.2 / out.length()) + y0, c + out * (1.0 - 1.2 / out.length()) + y0, c + out]), false, 1.3)
			people.append({"n": n, "w": w, "on": false, "goal": c + out, "gap": INF, "who": "", "start": -1.0, "end": -1.0, "late": 0.0})
		var t := 0.0
		var waited := 0
		while t < 70.0 and people.any(func(p: Dictionary) -> bool: return p.end < 0.0):
			await get_tree().physics_frame
			t += STEP
			for p in people:
				var n: NPC = p.n
				var w: Crosswalks.Walk = p.w
				if not p.on and n.global_position.y < 0.1:
					p.on = true
					p.start = t
					waited += int(t > 2.0)
				if spot[1] and p.end < 0.0 and n.global_position.y < 0.1 and _light_over(w) >= 0:
					p.late += STEP * float(traffic.plan.aspect(w.junction, _light_over(w)) != SignalPlan.Aspect.RED)
				if p.on and p.end < 0.0:
					for c in traffic.cars:
						var gap := c.mover.gap(n.global_position)
						if c.mover.local(n.global_position).y < -c.half.y:
							gap += 0.15              # atrás de um carro que já vai embora dá para passar mais rente
						if gap < p.gap:
							p.gap = gap
							p.who = "%s %d a %.1f m/s, costume %d, %s" % [c.kind, c.number, c.v, c.habit, "conversão %d" % c.lane.turn if c.lane.junction != null else "faixa"]
				if p.end < 0.0 and not n.is_walking() and n.global_position.distance_to(p.goal) < 0.6:
					p.end = t
		for p in people:
			_check(p.end > 0.0, "faixa %d: não chegou ao outro lado (%s, esperando %s)" % [p.w.id, p.n.global_position, p.n.is_waiting_to_cross()])
			_check(p.late < 1.5, "faixa %d: %.1f s na pista com o sinal aberto para os carros" % [p.w.id, p.late])
			_check(p.gap > 0.35, "faixa %d: um carro passou a %.2f m (%s)" % [p.w.id, p.gap, p.who])
			session.crowd.dismiss(p.n, false)
		print("  %s: %d pessoas, %d esperaram, a última chegou aos %.0f s" % ["com sinal" if spot[1] else "sem sinal", people.size(), waited, t])


## Ventura parado no meio da pista: os carros param antes, buzinam, e seguem quando ele sai.
func _na_frente() -> void:
	player.teleport(Vector3(-300, 0.1, 26), 0.0)
	await _seconds(0.3)
	var l: RoadNetwork.Lane = traffic.net.nearest(Vector3(-300, 0, 26)).lane
	for c in traffic.cars.duplicate():
		traffic.drop(c)
	traffic.enabled = false
	player.global_position = l.at(l.length * 0.6) + Vector3(0, 0.05, 0)
	player.reset_physics_interpolation()
	await _seconds(0.2)
	for speed: float in [6.0, 9.5]:
		var c := traffic.spawn("sedan", l, l.length * 0.6 - 32.0)
		if not _check(c != null, "não surgiu carro para o teste"):
			return
		c.v = speed
		var gap := INF
		var t := 0.0
		while t < 9.0:
			await get_tree().physics_frame
			t += STEP
			gap = minf(gap, c.mover.gap(player.global_position))
		_check(c.v < 0.1 and gap > 0.5 and gap < 5.0, "a %.0f km/h parou a %.1f m (v %.1f)" % [speed * 3.6, gap, c.v])
		var from := c.position()
		player.global_position += Vector3(0, 0.16, 4.6)
		player.reset_physics_interpolation()
		await _seconds(4.0)
		_check(c.position().distance_to(from) > 5.0, "não seguiu quando a rua ficou livre (%s)" % c.why)
		player.global_position -= Vector3(0, 0.16, 4.6)
		player.reset_physics_interpolation()
		traffic.drop(c)
	traffic.enabled = true


# ------------------------------------------------------------------ reações

const AVENUE := Vector3(-60, 0, -152)      # quarteirões compridos, longe de cruzamento
const STREET := Vector3(-175, 0, 26)        # uma faixa, 9 m: encostando, sobra lugar para a viatura
const NARROW := Vector3(-290, 0, -200)      # uma faixa, 8 m: encostando, não sobra

## Rua vazia, com a viatura já dirigida por Ventura, `gap` metros atrás de onde vai surgir um carro.
func _stage_drive(gap: float, speed: float, where: Vector3 = AVENUE) -> Dictionary:
	traffic.enabled = false
	traffic.restart()
	world.fleet.reset()
	var car := session.entities.vehicle(GameSession.SHIFT_CAR)
	car.repair()
	car.set_present(true)
	player.teleport(car.door_point(0) + Vector3(0, 0.05, -0.6), PI)
	await _seconds(0.4)
	session.driving.enter(car)
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 5.0)
	var l: RoadNetwork.Lane = traffic.net.nearest(where).lane
	car.place(l.at(4.0) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.dir))
	car.release()
	if speed > 0.0:
		car.start_moving(l.dir * speed)
	var other := traffic.spawn("sedan", l, 4.0 + gap)
	return {"car": car, "lane": l, "other": other}


func _end_drive() -> void:
	session.driving.autopilot = {}
	session.driving.abandon()
	police.reset()
	session.entities.vehicle(GameSession.SHIFT_CAR).reset()
	traffic.enabled = true
	traffic.restart()
	world.fleet.reset()


## Fechada que quase pega: o carro acorda, freia, buzina e volta sozinho para a faixa.
func _quase() -> void:
	var st := await _stage_drive(16.0, 0.0)
	var car: Vehicle = st.car
	var o: TrafficCar = st.other
	if not _check(o != null, "não surgiu carro"):
		return
	var l: RoadNetwork.Lane = st.lane
	o.v = 8.0
	# a viatura aparece atravessada logo à frente dele, encostando
	var at := l.at(o.s + o.half.y + car.dims.z * 0.5 + 1.3)
	car.place(at + Vector3(0, 0.05, 0), CityLayout.yaw_from_dir(l.dir))
	car.start_moving(l.dir * 3.0)
	session.driving.autopilot = {"accel": 0.5, "steer": 0.0, "handbrake": false}
	var woke := false
	var t := 0.0
	while t < 7.0:
		await get_tree().physics_frame
		t += STEP
		woke = woke or o.loose
		if t > 1.0:
			session.driving.autopilot = {"accel": 0.8, "steer": 0.0, "handbrake": false}
	_check(not o.loose and o.body.awake == null, "não voltou para a faixa (solto %s, batida %.1f)" % [o.loose, o.hit])
	_check(o.hit <= 0.0 and police.road.crash == null, "contou batida onde não houve (%.1f)" % o.hit)
	_check(o.v > 2.0, "não seguiu viagem (%s, %.1f m/s)" % [o.why, o.v])
	print("  acordou: %s" % woke)
	_end_drive()


## Batida de traseira num carro parado: ele amassa, o motorista desce, a conversa decide, e ele vai embora amassado.
func _batida() -> void:
	for act: String in ["assumir", "empurrar"]:
		var st := await _stage_drive(24.0, 12.0)
		var car: Vehicle = st.car
		var o: TrafficCar = st.other
		if not _check(o != null, "não surgiu carro"):
			return
		o.v = 0.0
		o.alarm = 30.0
		o.alarm_at = o.position() + o.forward() * 5.0
		session.driving.autopilot = {"accel": 0.6, "steer": 0.0, "handbrake": false}
		await _until(func() -> bool: return o.hit > 0.0, 6.0)
		session.driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": true}
		_check(o.hit > 2.0 and o.body.awake != null and o.body.awake.visual.dent_count() > 0, "não amassou (%.1f)" % o.hit)
		if not _check(police.road.crash != null and police.road.crash.was_still, "a cena da batida não começou"):
			return
		await _until(func() -> bool: return police.road.crash.phase == CarCrash.Phase.WAITING, 15.0)
		_check(police.road.crash.npc != null and police.road.crash.npc.global_position.distance_to(o.position()) < 4.5, "o motorista não desceu para ver")
		_check(police.road.crash.status_text() != "", "a HUD não diz o que fazer")
		session.driving.autopilot = {}
		session.driving.leave()
		await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 8.0)
		var crash := police.road.crash
		var before := int(GameState.reputation.comunidade)
		player.global_position = crash.npc.global_position + Vector3(0, 0.05, 1.6)
		player.velocity = Vector3.ZERO
		await _seconds(0.3)
		_check(crash.npc_prompt(crash.npc) != "", "não dá para falar com o motorista")
		crash.npc._on_interacted(player)
		await _advance_to_choice()
		if act == "assumir":
			await _choose("perguntar")
			await _advance_to_choice()
			_check(not _acts().has("perguntar"), "a pergunta continuou na lista")
		await _choose(act)
		await _advance_to_end()
		await _until(func() -> bool: return police.road.crash == null, 12.0)
		_check(police.road.crash == null, "a cena da batida não acabou")
		await _seconds(1.2)
		_check(police.witnesses.watchers().is_empty(), "%d pessoas continuam olhando a batida" % police.witnesses.count)
		var gain := int(GameState.reputation.comunidade) - before
		_check(gain > 0 if act == "assumir" else gain < 0, "%s mudou a comunidade em %d" % [act, gain])
		o.alarm = 0.0
		player.global_position = Vector3(o.position().x + 20.0, 0.25, -159.5)
		car.place(car.global_position + Vector3(0, 0, 30.0), 0.0)
		car.set_present(false)
		await _until(func() -> bool: return o.limping and o.v > 3.0, 22.0)
		_check(o.limping and o.v > 3.0, "o carro amassado não seguiu viagem (%s, solto %s, estado %.0f)" % [o.why, o.loose,
			o.body.awake.condition if o.body.awake != null else -1.0])
		car.set_present(true)
		_end_drive()
		await _seconds(0.4)


## Bate e vai embora: a Central liga.
func _fuga() -> void:
	var st := await _stage_drive(24.0, 12.0)
	var o: TrafficCar = st.other
	if not _check(o != null, "não surgiu carro"):
		return
	o.v = 0.0
	o.alarm = 30.0
	o.alarm_at = o.position() + o.forward() * 5.0
	session.driving.autopilot = {"accel": 0.7, "steer": 0.0, "handbrake": false}
	await _until(func() -> bool: return o.hit > 0.0, 6.0)
	_check(police.road.crash != null, "a cena da batida não começou")
	await _seconds(2.5)
	var before := int(GameState.reputation.comunidade)
	var car: Vehicle = st.car
	session.driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": false}
	car.place(Vector3(-100, 0.1, 25.5), PI * 0.5)
	await _until(func() -> bool: return police.road.crash == null, 12.0)
	_check(police.last_outcome == "batida_fugiu" and int(GameState.reputation.comunidade) < before, "ir embora não teve consequência (%s)" % police.last_outcome)
	_end_drive()


## Bateu a caminho de um chamado, com a sirene: seguir viagem é aviso à Central, não fuga.
func _a_caminho() -> void:
	var st := await _stage_drive(24.0, 12.0)
	var car: Vehicle = st.car
	var o: TrafficCar = st.other
	if not _check(o != null, "não surgiu carro"):
		return
	if not _check(police.calls.offer("ronda"), "a Central não achou chamado para o teste"):
		_end_drive()
		return
	police.calls.accept()
	car.set_siren_mode(Vehicle.Siren.SOUND)
	o.v = 0.0
	o.alarm = 30.0
	o.alarm_at = o.position() + o.forward() * 5.0
	session.driving.autopilot = {"accel": 0.7, "steer": 0.0, "handbrake": false}
	await _until(func() -> bool: return o.hit > 0.0, 6.0)
	_check(police.road.crash != null and police.calls.state == CallDirector.State.ACTIVE, "a batida não começou, ou derrubou o chamado")
	await _seconds(1.0)
	var before := int(GameState.reputation.comunidade)
	session.driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": false}
	car.place(Vector3(-100, 0.1, 25.5), PI * 0.5)
	await _until(func() -> bool: return police.road.crash == null, 12.0)
	_check(police.last_outcome == "batida_chamado", "seguiu para o chamado e virou '%s'" % police.last_outcome)
	_check(int(GameState.reputation.comunidade) >= before, "avisar a Central custou %d com a comunidade" % (int(GameState.reputation.comunidade) - before))
	_check(police.calls.state == CallDirector.State.ACTIVE, "o chamado se perdeu no caminho")
	_end_drive()


## Três batidas em pouco tempo: a corregedoria anota.
func _imprudente() -> void:
	var st := await _stage_drive(24.0, 0.0)
	var car: Vehicle = st.car
	var before := int(GameState.reputation.corporacao)
	var logged := GameState.service_total("batidas")
	var l: RoadNetwork.Lane = st.lane
	for i in 3:
		var o: TrafficCar = st.other if i == 0 else traffic.spawn("hatch", l, 28.0 + i * 24.0)
		if _check(o != null, "não surgiu o carro %d" % i):
			o.v = 0.0
			police.road.on_car_struck(o, car, 3.0)
			_check((int(GameState.reputation.corporacao) < before) == (i == 2), "com %d batidas, a corporação foi de %d a %d" % [i + 1, before, int(GameState.reputation.corporacao)])
	_check(GameState.service_total("batidas") == logged + 3, "a folha de serviço não contou as batidas")
	_end_drive()


## Sirene chegando por trás: o carro encosta, deixa passar e volta para o meio da faixa. Entre carros estacionados, onde
## parar prenderia a viatura, ele se apressa e segue na frente dela.
func _sirene() -> void:
	for where: Vector3 in [AVENUE, STREET, NARROW]:
		var st := await _stage_drive(22.0, 0.0, where)
		var car: Vehicle = st.car
		var o: TrafficCar = st.other
		if not _check(o != null, "não surgiu carro em %s" % where):
			_end_drive()
			continue
		car.set_siren_mode(Vehicle.Siren.SOUND)
		var most := 0.0
		var top := 0.0
		var slow := INF
		var street: RoadNetwork.Lane = st.lane
		var rushed := false
		var t := 0.0
		while t < (4.0 if where == NARROW else 8.0):
			await get_tree().physics_frame
			t += STEP
			_follow(car, o, 9.0)
			if o.also == null:
				most = maxf(most, absf(o.side))
			top = maxf(top, o.v)
			rushed = rushed or o.hurry
			if t > 1.5:
				slow = minf(slow, o.v)
		if where == NARROW:
			_check(rushed and top > street.speed and slow > 2.5, "prendeu a viatura na rua estreita (de %.1f a %.1f m/s, %s)" % [slow, top, o.why])
		else:
			_check(most > 0.45 and o.v < 0.5, "não abriu caminho para a sirene em %s (%.2f m, %.1f m/s, %s)" % [where, most, o.v, o.why])
			var past := await _get_past(car, o)
			_check(past < 9.0 and o.hit <= 0.0 and car.condition > 99.5, "a viatura não passou por quem encostou em %s (%.1f s, batida %.1f)" % [where, past, o.hit])
		car.set_siren_mode(Vehicle.Siren.OFF)
		car.place(o.position() - o.forward() * 45.0 + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(o.forward()))      # e sai do caminho dele
		var back := func() -> bool: return not o.hurry and absf(o.side) < 0.3 and o.v > 3.0
		await _until(back, 12.0)
		_check(back.call(), "não voltou ao normal depois da sirene (%.2f m, %.1f m/s, %s)" % [o.side, o.v, o.why])
		_end_drive()
		await _seconds(0.3)


## Em quanto tempo a viatura, dirigida, deixa `o` para trás (s); INF se não consegue.
func _get_past(car: Vehicle, o: TrafficCar) -> float:
	var bot := DriveBot.new(session.driving)
	bot.careful = true
	bot.go(world.layout.streets, o.position() + o.forward() * 24.0)
	var t := 0.0
	while t < 9.0:
		await get_tree().physics_frame
		t += STEP
		bot.tick(STEP)
		if o.mover.local(car.global_position).y > o.half.y + car.dims.z * 0.5:
			bot.stop()
			return t
	bot.stop()
	return INF


## Rua estreita com o sinal fechado: sem sirene, a fila espera; com ela atrás, sem lugar para encostar, cada um olha e
## avança, e quem vem pela avenida, no verde, o deixa sair.
func _estreita() -> void:
	var l: RoadNetwork.Lane = null
	for o: RoadNetwork.Lane in traffic.net.lanes:
		if o.open and o.junction == null and o.count == 1 and o.length > 60.0 and o.edge == 0 and o.next.size() > 1 and o.to != null and o.to.lights \
				and traffic.room_of(o).x < 2.0 and (l == null or o.pts[0].distance_to(NARROW) < l.pts[0].distance_to(NARROW)):
			l = o
	if not _check(l != null, "nenhuma rua estreita acaba num sinal"):
		return
	var st := await _stage_drive(0.0, 0.0, l.at(l.length * 0.5))
	var car: Vehicle = st.car
	if st.other != null:
		traffic.drop(st.other)
	var red_at := _red_for(l, 24.0)
	if not _check(red_at >= 0.0, "a faixa %d não fecha por 24 s" % l.id):
		_end_drive()
		return
	traffic.plan.time = red_at
	var row: Array[TrafficCar] = []
	for k in 2:
		var c := traffic.spawn("sedan", l, l.length - 3.0 - k * 24.0)
		if c != null:
			c.v = 0.0
			c.s = l.length - 2.8 - k * 6.6
			c.settle()
			row.append(c)
	if not _check(row.size() == 2, "só %d carros na fila" % row.size()):
		_end_drive()
		return
	await _seconds(0.1)
	car.place(l.at(l.length - 27.0) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.dir))
	car.release()
	var watch := Watch.new()
	watch.traffic = traffic
	watch.layout = world.layout
	var steps := 0
	for i in int(4.0 / STEP):
		await get_tree().physics_frame
		steps += 1
		watch.look(steps)
	_check(row[0].lane == l and row[1].lane == l, "sem sirene, alguém furou o vermelho")
	for o in l.to.into:
		if o.group != l.group and o.length > 52.0:
			var c := traffic.spawn("hatch", o, o.length - 46.0)
			if c != null:
				c.v = 9.0
	car.set_siren_mode(Vehicle.Siren.SOUND)
	var out := [INF, INF]
	var t := 0.0
	while t < 18.0 and (out[0] == INF or out[1] == INF):
		await get_tree().physics_frame
		t += STEP
		steps += 1
		watch.look(steps)
		_follow(car, row[0] if out[0] == INF else row[1], 8.0 if out[0] < INF else 14.0)
		for k in 2:
			if out[k] == INF and row[k].lane != l:
				out[k] = t
				_check(traffic.plan.aspect(l.to, l.group) == SignalPlan.Aspect.RED or k == 1, "o sinal abriu antes de o teste valer")
	print("  no vermelho, com a sirene atrás: saíram aos %.1f s e %.1f s" % [out[0], out[1]])
	_check(out[0] < 9.0 and out[1] < 15.0, "a fila prendeu a viatura (%.1f s, %.1f s; %s, %s)" % [out[0], out[1], row[0].why, row[1].why])
	_check(watch.hits.is_empty(), "bateram: %s" % str(watch.hits))
	_check(not row[0].loose and not row[1].loose, "alguém da fila levou uma batida")
	car.set_siren_mode(Vehicle.Siren.OFF)
	_end_drive()


## Sirene furando o vermelho num cruzamento: quem vem pela outra rua, no verde, espera ela passar.
func _cruzamento() -> void:
	# avenida e rua compridas o bastante para os dois chegarem embalados
	var l: RoadNetwork.Lane = null
	var side: RoadNetwork.Lane = null
	for j in traffic.net.junctions:
		var from := j.into.filter(func(o: RoadNetwork.Lane) -> bool: return o.open and not o.next.is_empty() and o.edge == 0)
		var big := from.filter(func(o: RoadNetwork.Lane) -> bool: return o.group == 0 and o.length > 66.0 and o.next.any(func(t: RoadNetwork.Lane) -> bool: return t.turn == RoadNetwork.Turn.STRAIGHT))
		var small := from.filter(func(o: RoadNetwork.Lane) -> bool: return o.group == 1 and o.length > 45.0)
		if j.lights and not big.is_empty() and not small.is_empty() and (l == null or j.center.distance_to(AVENUE) < l.to.center.distance_to(AVENUE)):
			l = big[0]
			side = small[0]
	if not _check(l != null, "nenhum cruzamento serve para o teste"):
		return
	var st := await _stage_drive(0.0, 0.0, l.at(l.length * 0.5))
	var car: Vehicle = st.car
	if st.other != null:
		traffic.drop(st.other)
	for siren: bool in [false, true]:
		# verde para a outra rua durante a passagem inteira
		var t := 0.0
		while traffic.plan.aspect(l.to, side.group) != SignalPlan.Aspect.GREEN or _aspect_in(12.0, l.to, side.group) != SignalPlan.Aspect.GREEN:
			traffic.plan.time = fposmod(traffic.plan.time + 0.5, SignalPlan.CYCLE)
			t += 0.5
			if not _check(t < SignalPlan.CYCLE * 2.0, "sem verde de 12 s para a rua"):
				_end_drive()
				return
		var o := traffic.spawn("sedan", side, side.length - 40.0)
		if not _check(o != null, "não surgiu carro na rua"):
			break
		o.v = 8.0
		car.set_siren_mode(Vehicle.Siren.SOUND if siren else Vehicle.Siren.OFF)
		car.place(l.at(l.length - 62.0) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.dir))
		car.release()
		car.start_moving(l.dir * 12.0)
		var near := INF
		var into := INF                       # quando o carro da rua entrou no cruzamento
		var passed := INF                     # e quando a viatura chegou ao meio dele
		var gone := -1.0
		t = 0.0
		while t < 15.0 and gone < 0.0:
			await get_tree().physics_frame
			t += STEP
			# sem a sirene, a viatura para no vermelho como todo mundo
			var line := l.length - RoadNetwork.project(l, car.global_position) - car.dims.z * 0.5
			var want := 12.0 if siren else (minf(12.0, sqrt(maxf(line - 1.0, 0.0) * 5.0)))
			session.driving.autopilot = {"accel": clampf((want - car.speed) * 0.5, -1.0, 1.0), "steer": 0.0, "handbrake": want < 0.3 and car.speed < 0.5}
			near = minf(near, o.position().distance_to(car.global_position))
			if o.lane.junction == l.to:
				into = minf(into, t)
			if (car.global_position - l.to.center).dot(l.dir) > 0.0:
				passed = minf(passed, t)
			if gone < 0.0 and o.lane != side and o.lane.junction != l.to:
				gone = t
		_check(not o.loose and near > 3.0, "a viatura e o carro se encostaram (%.1f m)" % near)
		_check((into > passed) == siren, "%s sirene, o carro da rua entrou aos %.1f s e a viatura aos %.1f s" % ["com" if siren else "sem", into, passed])
		_check(gone > 0.0, "o carro da rua não seguiu depois (%s)" % o.why)
		print("  %s sirene: passou aos %.1f s, a %.1f m da viatura" % ["com" if siren else "sem", gone, near])
		traffic.drop(o)
	_end_drive()


func _aspect_in(seconds: float, j: RoadNetwork.Junction, group: int) -> SignalPlan.Aspect:
	var now := traffic.plan.time
	traffic.plan.time = now + seconds
	var a := traffic.plan.aspect(j, group)
	traffic.plan.time = now
	return a


## A viatura vem atrás de `o` sem encostar.
func _follow(car: Vehicle, o: TrafficCar, gap: float) -> void:
	var d := car.global_position.distance_to(o.position())
	var want := clampf((d - gap) * 0.8, 0.0, 9.0)
	session.driving.autopilot = {"accel": clampf((want - car.speed) * 0.6, -1.0, 0.7) if want > 0.3 or car.speed > 0.4 else 0.0,
		"steer": 0.0, "handbrake": want < 0.3 and car.speed < 0.5}


## Um ônibus no sinal e, na faixa ao lado, carros pequenos que entram na mesma rua, onde a fila anda aos poucos: eles cabem
## antes dele, mas a vez é de quem chegou primeiro. Sem isso o ônibus nunca sai do lugar, nem quem está atrás.
func _vez_do_onibus() -> void:
	var a: RoadNetwork.Lane = null            # a conversão do ônibus...
	var b: RoadNetwork.Lane = null            # ... e a dos outros, para a mesma faixa
	for j in traffic.net.junctions:
		for t in j.turns:
			for o in j.turns:
				if j.lights and t != o and t.next[0] == o.next[0] and t.group == o.group and o.prev[0] in [t.prev[0].left, t.prev[0].right] \
						and t.next[0].length > 40.0 and t.prev[0].length > 50.0 \
						and (a == null or j.center.distance_to(AVENUE) < a.junction.center.distance_to(AVENUE)):
					a = t
					b = o
	if not _check(a != null, "nenhum cruzamento serve para o teste"):
		return
	traffic.enabled = false
	traffic.restart()
	player.teleport(Curb.sidewalk(world.layout, b.prev[0], b.prev[0].length - 20.0, true) + Vector3(0, 0.1, 0), 0.0)
	await _seconds(0.3)
	traffic.restart()
	traffic.set_physics_process(false)
	var green := 0.0
	while traffic.plan.aspect(a.junction, a.group) != SignalPlan.Aspect.GREEN or traffic.plan.since(a.junction, a.group) < 4.0:
		green += 0.5
		traffic.plan.time = green
	var from: RoadNetwork.Lane = a.prev[0]
	var beside: RoadNetwork.Lane = b.prev[0]
	var out: RoadNetwork.Lane = a.next[0]
	var room := 8.0                           # do começo da rua até a fila: cabe um carro, não um ônibus
	var plug := traffic.spawn("hatch", out, room + 3.0)
	var bus := traffic.spawn("onibus", from, from.length - 8.0, Itinerary.new(a))
	if not _check(plug != null and bus != null, "não surgiram os carros"):
		_free_traffic()
		return
	traffic.shift(bus, from.length - bus.half.y - 0.6)
	bus.v = 0.0
	bus.settle()
	var row := _line_up(beside, b, beside.length - 0.6, 6)
	_line_up(from, a, bus.s - bus.half.y - TrafficCar.GAP, 5)
	_check(row.size() == 6, "só %d carros na faixa ao lado" % row.size())
	var t := 0.0
	while t < 60.0 and bus.lane == from:
		traffic.plan.time = green                 # sempre verde: quem segura é só a fila, que anda um carro a cada 9 s
		room += 0.7 * STEP
		plug.v = 0.7
		plug.a = 0.0
		traffic.shift(plug, room + plug.half.y)
		traffic.advance(STEP, 12.0)
		t += STEP
	var passed := row.filter(func(c: TrafficCar) -> bool: return c.lane != beside).size()
	print("  o ônibus esperou %.0f s; %d dos %d carros pequenos entraram antes" % [t, passed, row.size()])
	_check(bus.lane != from and t < 40.0, "o ônibus saiu do lugar só depois de %.0f s: %d carros pequenos passaram na frente" % [t, passed])
	_free_traffic()


## Uma fila de carros pequenos parados em `l`, o primeiro com a frente a `s` metros do começo dela, todos para a conversão `t`.
func _line_up(l: RoadNetwork.Lane, t: RoadNetwork.Lane, s: float, n: int) -> Array[TrafficCar]:
	var out: Array[TrafficCar] = []
	for i in n:
		var c := traffic.spawn("hatch", l, 6.0)          # nasce lá atrás e vem para o lugar
		if c == null:
			break
		c.habit = Motorist.Habit.NONE
		c.v = 0.0
		traffic.shift(c, s - c.half.y - i * (c.half.y * 2.0 + TrafficCar.GAP))
		c.route.assign([t, t.next[0]])
		traffic.extend(c)
		c.settle()
		out.append(c)
	return out


func _free_traffic() -> void:
	traffic.set_physics_process(true)
	traffic.enabled = true
	traffic.restart()


## Fila parada no vermelho com a sirene atrás: os da frente passam um pouco da linha e todos abrem o corredor,
## sem entrar no cruzamento.
func _fila() -> void:
	var st := await _stage_drive(0.0, 0.0)
	var car: Vehicle = st.car
	var l: RoadNetwork.Lane = st.lane
	if st.other != null:
		traffic.drop(st.other)
	var red_at := _red_for(l, 14.0)
	if not _check(red_at >= 0.0, "a faixa %d não tem sinal" % l.id):
		_end_drive()
		return
	traffic.plan.time = red_at
	car.place(l.at(l.length - 52.0) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.dir))
	await _seconds(0.1)
	var row: Array[TrafficCar] = []
	for lane: RoadNetwork.Lane in [l, l.right]:
		for k in 2:
			var c := traffic.spawn("hatch", lane, lane.length - 3.0 - k * 24.0)
			if c != null:
				c.v = 0.0
				c.s = lane.length - 3.0 - k * 6.4
				c.habit = Motorist.Habit.NONE        # quem costuma avançar o sinal vazio não serve aqui
				c.settle()
				row.append(c)
	_check(row.size() == 4, "só %d carros na fila" % row.size())
	await _seconds(0.1)                       # a física precisa ver a fila no lugar antes de a viatura chegar
	car.place(l.at(l.length - 28.0) + Vector3(0, 0.1, 0) + l.dir.cross(Vector3.UP) * 1.8, CityLayout.yaw_from_dir(l.dir))
	car.release()
	await _seconds(1.5)
	car.set_siren_mode(Vehicle.Siren.SOUND)
	await _seconds(6.0)
	var free := INF
	for c in row:
		_check(c.lane == l or c.lane == l.right, "carro %d furou o vermelho por causa da sirene" % c.number)
		_check(c.to_line() > -TrafficCar.CREEP - 0.4, "passou %.1f m da linha" % -c.to_line())
	var gaps := PackedFloat32Array()
	for c in row:
		gaps.append(snappedf(c.side, 0.01))
	var a: TrafficCar = row[0]
	var b: TrafficCar = row[row.size() - 1]
	free = absf((b.position() - a.position()).dot(l.dir.cross(Vector3.UP))) - a.half.x - b.half.x
	for c in row:
		_check(absf(c.side) > 0.3, "carro %d não abriu (%.2f m, %s)" % [c.number, c.side, c.why])
	_check(free > car.dims.x + 0.25, "corredor de só %.2f m (%s)" % [free, str(gaps)])
	print("  corredor de %.2f m; lados %s" % [free, str(gaps)])
	car.set_siren_mode(Vehicle.Siren.OFF)
	_end_drive()


## Um carro batido na faixa do meio-fio da avenida, com a rua vazia e Ventura na calçada: {stay, lane, wreck}.
func _stage_wreck() -> Dictionary:
	traffic.enabled = false
	traffic.restart()
	var l: RoadNetwork.Lane = traffic.net.nearest(AVENUE).lane
	var curb := l if l.right == null else l.right
	var at := curb.length - 42.0
	var aside := Curb.sidewalk(world.layout, curb, at, false)
	player.teleport(aside + Vector3(0, 0.1, 0), 0.0)
	await _seconds(0.3)
	traffic.restart()
	var wreck := traffic.spawn("hatch", curb, at, Stranded.new({"kind": "hatch", "paint": 1, "plate": 5}))
	if _check(wreck != null, "não surgiu o carro batido"):
		wreck.stand(at, -0.2, 0.0, 0.0)
	return {"curb": curb, "wreck": wreck, "aside": aside}


## Um carro parado `gap` metros atrás de `ahead`, na mesma faixa.
func _stop_behind(ahead: TrafficCar, gap: float, kind: String = "sedan") -> TrafficCar:
	var c := traffic.spawn(kind, ahead.lane, ahead.s - 42.0)
	if _check(c != null, "não surgiu o carro de trás"):
		c.habit = Motorist.Habit.NONE
		c.v = 0.0
		traffic.shift(c, ahead.s - ahead.half.y - c.half.y - gap)
		c.settle()
	return c


## Parou em cima de uma batida: vira tudo, dá ré se precisa e sai pela outra faixa, sem encostar em ninguém e sem dar ré
## em cima de quem está a pé.
func _apertado() -> void:
	for gap: float in [3.4, 1.2, 0.5]:
		for company: String in ["", "carro", "gente"]:
			var st := await _stage_wreck()
			var wreck: TrafficCar = st.wreck
			var c := _stop_behind(wreck, gap)
			var next: TrafficCar = _stop_behind(c, 2.0, "hatch") if company == "carro" else null
			if company == "gente":
				player.global_position = c.position() - c.forward() * (c.half.y + 1.4) + Vector3(0, 0.05, 0)
				player.reset_physics_interpolation()
			var from := c.s
			var least := c.s
			var reversed := false
			var touched := ""
			var passed := -1.0
			var t := 0.0
			while t < 30.0 and passed < 0.0:
				await get_tree().physics_frame
				t += STEP
				if company == "gente" and t < 5.0:
					_check(c.s > from - 0.05, "deu ré %.2f m com gente atrás" % (from - c.s))
				elif company == "gente" and player.global_position.distance_to(st.aside) > 1.0:
					player.global_position = st.aside + Vector3(0, 0.1, 0)
					player.reset_physics_interpolation()
				least = minf(least, c.s)
				reversed = reversed or c.body.lights & Vehicle.Light.REVERSE != 0
				for o: TrafficCar in [wreck, next]:
					if o != null and touched == "" and Fleet.touching(c.transform(), c.body.half, o.transform(), o.body.half, -0.05):
						touched = "encostou no %s aos %.1f s (s %.1f, lado %.1f)" % ["batido" if o == wreck else "de trás", t, c.s, c.side]
				if c.lane.junction != null or c.s > wreck.s + wreck.half.y + c.half.y:
					passed = t
			var what := "a %.1f m, atrás: %s" % [gap, company if company != "" else "ninguém"]
			print("  %s: passou em %.1f s, recuou %.1f m" % [what, passed, from - least])
			_check(passed > 0.0, "%s: ficou preso (%s, s %.1f, lado %.1f, faixa %d)" % [what, c.why, c.s, c.side, c.lane.index])
			_check(touched == "", "%s: %s" % [what, touched])
			_check(reversed == (from - least > 0.02), "%s: recuou %.2f m e luz de ré %s" % [what, from - least, reversed])
			_check(from - least < 6.0, "%s: recuou %.1f m" % [what, from - least])
	_end_drive()


## Preso atrás da batida, com fila andando devagar na outra faixa: ele pede, e alguém deixa entrar.
func _ziper() -> void:
	await _check_way_out()
	var st := await _stage_wreck()
	var wreck: TrafficCar = st.wreck
	var c := _stop_behind(wreck, TrafficCar.DETOUR)
	var line: Array[TrafficCar] = []
	for i in 7:
		var o := traffic.spawn("hatch", c.lane.left, c.lane.left.length - 3.0)
		if not _check(o != null, "não surgiu o carro %d da fila" % i):
			return
		o.habit = Motorist.Habit.NONE
		o.pace = 0.32
		o.headway = 0.8
		traffic.shift(o, c.s + 8.0 - i * 8.6)
		o.v = 3.6
		o.settle()
		line.append(o)
	var t := 0.0
	var kind := false
	var touched := ""
	var all := [wreck, c] + line
	while t < 40.0 and (c.lane == st.curb or not c.is_inside()):
		await get_tree().physics_frame
		t += STEP
		for o in line:
			kind = kind or o.why == "gentileza"
		for i in all.size():
			for k in range(i + 1, all.size()):
				var a: TrafficCar = all[i]
				var b: TrafficCar = all[k]
				if touched == "" and Fleet.touching(a.transform(), a.body.half, b.transform(), b.body.half, -0.05):
					touched = "%d e %d aos %.1f s" % [i, k, t]
	var after := line.filter(func(o: TrafficCar) -> bool: return traffic.cars.has(o) and o.lane == c.lane and o.s < c.s).size()
	print("  entrou em %.1f s, com %d da fila atrás" % [t, after])
	_check(kind, "ninguém abriu espaço")
	_check(after > 0, "só entrou quando a fila acabou (%.1f s)" % t)
	_check(touched == "", "encostaram: %s" % touched)
	_end_drive()


## Logo depois da esquina, quem quer mudar de faixa espera passar quem ainda sai do cruzamento para ela.
func _check_way_out() -> void:
	var l := _street_for(func(x: RoadNetwork.Lane) -> bool: return x.count == 2 and x.index == 0 and x.right.prev.any(func(t: RoadNetwork.Lane) -> bool:
		return t.turn == RoadNetwork.Turn.STRAIGHT and t.length > 12.0 and t.prev[0].length > 40.0))
	if not _check(l != null, "falta uma avenida que continue depois do cruzamento"):
		return
	var t: RoadNetwork.Lane = l.right.prev.filter(func(x: RoadNetwork.Lane) -> bool: return x.turn == RoadNetwork.Turn.STRAIGHT)[0]
	traffic.set_physics_process(false)
	traffic.enabled = false
	player.teleport(Curb.sidewalk(world.layout, LanePath.curbside(l), 16.0, false) + Vector3(0, 0.1, 0), 0.0)
	await _seconds(0.4)
	for back: float in [1.0, 5.0, 60.0]:
		traffic.restart()
		var c := traffic.spawn("hatch", l, l.length * 0.5)
		var o := traffic.spawn("hatch", t.prev[0], t.prev[0].length * 0.5)
		traffic.shift(c, 3.2)
		c.v = 4.0
		c.settle()
		o.route.assign([t, l.right])
		traffic.extend(o)
		if back < t.length:
			traffic.shift(o, o.lane.length)
			traffic.next_lane(o)
			traffic.shift(o, t.length - back)
		o.v = 8.0
		o.settle()
		c.think(0.1)
		_check(c._fits(l.right, true) == (back > 20.0), "com um carro a %.0f m, saindo do cruzamento: %s" % [back, "entrou na frente dele" if back < 20.0 else "não entrou"])
	_free_traffic()


## Tiro perto: quem ia na direção dele para; quem já passou acelera.
func _tiro() -> void:
	traffic.enabled = false
	traffic.restart()
	var l: RoadNetwork.Lane = traffic.net.nearest(STREET).lane
	var a := traffic.spawn("hatch", l, 8.0)
	var b := traffic.spawn("sedan", l, l.length - 12.0)
	if not _check(a != null and b != null, "não surgiram os carros"):
		return
	var at := l.at(l.length * 0.6)
	traffic.scare(at, 60.0)
	await _seconds(2.5)
	_check(a.v < 0.5, "quem ia para o tiro não parou (%.1f m/s)" % a.v)
	_check(a.alarm > 0.0 and b.alarm > 0.0, "o susto não chegou a todos")
	traffic.enabled = true
	traffic.restart()


## Ventura entra na frente de um carro que não tem como parar: leva a batida, não atravessa a lataria e sobrevive.
func _atropelado() -> void:
	traffic.enabled = false
	traffic.restart()
	var l: RoadNetwork.Lane = traffic.net.nearest(STREET).lane
	player.teleport(l.at(l.length * 0.5) + Vector3(0, 0.05, 5.0), 0.0)
	await _seconds(0.3)
	var c := traffic.spawn("sedan", l, l.length * 0.5 - 20.0)
	if not _check(c != null, "não surgiu carro"):
		return
	c.v = 10.0
	await _until(func() -> bool: return c.position().distance_to(l.at(l.length * 0.5)) < 6.0, 4.0)
	player.global_position = l.at(l.length * 0.5) + Vector3(0, 0.05, 0)
	player.reset_physics_interpolation()
	var before := player.health
	await _seconds(2.5)
	_check(player.health < before and player.health > 0.0, "vida %.0f → %.0f" % [before, player.health])
	_check(c.mover.gap(player.global_position) > 0.02, "Ventura ficou dentro do carro")
	_check(c.v < 4.0 or c.position().distance_to(player.global_position) > 4.0, "o carro não freou (%.1f m/s)" % c.v)
	traffic.enabled = true
	traffic.restart()


## Motos: mais delas quando se entrega comida, menos de madrugada; deitam para dentro da curva, põem o pé no chão quando
## param, andam de farol ligado de dia e com o som de um motor de moto.
func _motos() -> void:
	traffic.set_physics_process(false)
	traffic.enabled = false
	var share := {}
	for hour: float in [3.0, 10.0, 12.5, 20.5]:
		world.time_of_day.set_hour(hour)
		await _seconds(0.1)
		traffic.advance(STEP, hour)
		share[hour] = range(3000).filter(func(_i: int) -> bool: return traffic._pick_kind(null) == "moto").size() / 30.0
	print("  motos na rua: %s" % str(share))
	_check(share[3.0] > 3.0 and share[12.5] < 30.0, "motos demais ou de menos: %s" % str(share))
	_check(share[12.5] > share[10.0] * 1.2 and share[20.5] > share[10.0] and share[10.0] > share[3.0], "a hora não muda a parte das motos: %s" % str(share))
	world.time_of_day.set_hour(14.0)
	# o cruzamento com sinal mais perto da base onde se vira para os dois lados
	var both: Array[Array] = []
	for j in traffic.net.junctions:
		var turns := [RoadNetwork.Turn.LEFT, RoadNetwork.Turn.RIGHT].map(func(way: RoadNetwork.Turn) -> RoadNetwork.Lane: return _turn_of(j, way))
		if j.lights and not turns.has(null):
			both.append([j.center.distance_to(Vector3(-262, 0, -152)), j, turns])
	both.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	if not _check(not both.is_empty(), "nenhum cruzamento com sinal vira para os dois lados"):
		_free_traffic()
		return
	for t: RoadNetwork.Lane in both[0][2]:
		await _ride_through(both[0][1], t)
	var paints := {}
	var from: RoadNetwork.Lane = both[0][2][0].prev[0]
	for i in 40:
		var o := traffic.spawn("moto", from, 8.0)
		if o != null:
			paints[o.body.paint] = true
			traffic.drop(o)
	_check(paints.size() > 6, "motos de só %d cores" % paints.size())
	_free_traffic()


## Uma conversão de `j` para o lado `way`, vinda de uma faixa comprida e aberta; nulo se não houver.
func _turn_of(j: RoadNetwork.Junction, way: RoadNetwork.Turn) -> RoadNetwork.Lane:
	for t in j.turns:
		var from: RoadNetwork.Lane = t.prev[0]
		if t.turn == way and from.open and from.edge == 0 and from.length > 40.0:
			return t
	return null


## Uma moto espera o verde para a conversão `t`, faz a curva e segue. Ventura olha da calçada.
func _ride_through(j: RoadNetwork.Junction, t: RoadNetwork.Lane) -> void:
	var from: RoadNetwork.Lane = t.prev[0]
	player.teleport(Curb.sidewalk(world.layout, LanePath.curbside(from), from.length - 14.0, false) + Vector3(0, 0.1, 0), 0.0)
	await _seconds(0.4)
	traffic.restart()
	var red := _aspect_time(j, t.group, SignalPlan.Aspect.RED, 12.0)
	if not _check(red >= 0.0, "sem vermelho de 12 s no cruzamento %d" % j.id):
		return
	traffic.plan.time = red
	var c := traffic.spawn("moto", from, from.length - 26.0)
	if not _check(c != null, "a moto não surgiu"):
		return
	c.habit = Motorist.Habit.NONE
	c.route.assign([t, t.next[0]])
	traffic.extend(c)
	for i in int(11.0 / STEP):
		if c.waiting < 1.2:
			traffic.advance(STEP, 14.0)
	_check(c.waiting >= 1.2 and c.lane == from, "a moto não parou no sinal (%.1f m/s, %s)" % [c.v, c.why])
	_check(c.body.foot > 0.98, "parada, o pé não está no chão (%.2f)" % c.body.foot)
	_check(absf(c.body.bank - Motorcycle.FOOT) < 0.01, "parada, pende %.1f°" % rad_to_deg(c.body.bank))
	_check(c.body.lights & Vehicle.Light.HEAD != 0, "de dia, a moto anda de farol apagado")
	traffic.set_physics_process(true)
	await _seconds(0.5)
	traffic.set_physics_process(false)
	var voice: Array = traffic.sound.voices.filter(func(v: TrafficSound.Voice) -> bool: return v.car == c)
	if _check(voice.size() == 1, "a moto ao lado não faz barulho"):
		_check(voice[0].motor.stream == AudioManager.get_stream("motor_moto", true), "a moto tem som de carro")
	traffic.plan.time = _aspect_time(j, t.group, SignalPlan.Aspect.GREEN, 6.0)
	var want := 1.0 if t.turn == RoadNetwork.Turn.LEFT else -1.0
	var most := 0.0
	var wrong := 0.0
	var foot := 0.0
	var steps := 0
	while steps < int(14.0 / STEP) and (c.lane == from or c.lane == t):
		traffic.advance(STEP, 14.0)
		steps += 1
		if c.lane == t and c.v > 3.0:
			most = maxf(most, c.body.bank * want)
			foot = maxf(foot, c.body.foot)
			if c.s > t.length * 0.4 and c.s < t.length * 0.8:
				wrong = maxf(wrong, -c.body.bank * want)
	_check(c.lane != from and c.lane != t, "a moto não saiu do cruzamento (%s)" % c.why)
	_check(most > deg_to_rad(6.0) and most < Motorcycle.MOST and wrong == 0.0,
		"na curva para a %s, deitou %.0f° para dentro e %.0f° para fora" % ["esquerda" if want > 0.0 else "direita", rad_to_deg(most), rad_to_deg(wrong)])
	_check(foot == 0.0, "fez a curva com o pé no chão")
	print("  curva para a %s: deitou %.0f°, em %.1f s" % ["esquerda" if want > 0.0 else "direita", rad_to_deg(most), steps * STEP])
	traffic.drop(c)


## Um instante do plano dos sinais em que `group` está em `want` e assim continua por `seconds` (−1: não há).
func _aspect_time(j: RoadNetwork.Junction, group: int, want: SignalPlan.Aspect, seconds: float) -> float:
	var was := traffic.plan.time
	var out := -1.0
	var t := 0.0
	while t < SignalPlan.CYCLE and out < 0.0:
		traffic.plan.time = t
		if traffic.plan.aspect(j, group) == want and _aspect_in(seconds, j, group) == want:
			out = t
		t += 0.5
	traffic.plan.time = was
	return out


func _simulate(at: Vector3, hour: float, how_long: float) -> void:
	player.teleport(at, 0.0)
	world.time_of_day.set_hour(hour)
	await _seconds(0.4)
	traffic.set_physics_process(false)
	var w := Watch.new()
	w.traffic = traffic
	w.layout = world.layout
	var steps := int(how_long * 60.0 / STEP)
	var t0 := Time.get_ticks_usec()
	for i in steps:
		traffic.advance(STEP, hour)
		w.look(i)
		if i % 1200 == 1199:
			await get_tree().process_frame      # deixa o motor respirar
	var spent := (Time.get_ticks_usec() - t0) / 1000.0 / steps
	traffic.set_physics_process(true)
	var worst := 0.0
	for k: int in w.stuck:
		worst = maxf(worst, w.stuck[k])
	print("  %s %dh: %s | %.1f km rodados, avenida %.0f km/h, rua %.0f km/h, %d cruzamentos (%s), %d mudanças de faixa, maior espera %.0f s, %.2f ms por passo" % [
		str(at), int(hour), traffic.summary(), w.km, w.speeds[0] / maxf(w.seen[0], 1) * 3.6, w.speeds[1] / maxf(w.seen[1], 1) * 3.6, w.crossed,
		str(w.turned), w.changes, worst, spent])
	_check(w.hits.is_empty(), "%d batidas entre carros do trânsito: %s" % [w.hits.size(), "\n      ".join(w.hits.slice(0, 6))])
	_check(w.ran.is_empty(), "furaram o sinal: %s" % str(w.ran.slice(0, 5)))
	_check(w.off.is_empty(), "fora da pista: %s" % str(w.off.slice(0, 5)))
	# com a rua da frente cheia, perde-se um verde inteiro: não mais que isso
	_check(worst < SignalPlan.CYCLE * 2.0, "um carro ficou %.0f s parado" % worst)
	_check(w.crossed > 3 * how_long * maxf(traffic.target() / 10.0, 1.0), "pouco movimento: %d cruzamentos em %.0f min" % [w.crossed, how_long])


# ------------------------------------------------------------------ corredor

## A faixa de rua com sinal mais perto da base que serve a `fits`, com um jeito de seguir reto; nulo se não houver.
func _street_for(fits: Callable) -> RoadNetwork.Lane:
	var best: RoadNetwork.Lane = null
	var near := INF
	for l in traffic.net.lanes:
		if l.junction != null or not l.open or l.edge != 0 or l.to == null or not l.to.lights or l.length < 58.0 or _ahead(l) == null or not fits.call(l):
			continue
		var d := l.at(l.length).distance_to(Vector3(-262, 0, -152))
		if d < near:
			near = d
			best = l
	return best


func _ahead(l: RoadNetwork.Lane) -> RoadNetwork.Lane:
	for t in l.next:
		if t.turn == RoadNetwork.Turn.STRAIGHT and t.next[0].edge == 0 and t.next[0].length > 40.0:
			return t
	return null


## Instante do ciclo em que faltam `left` segundos para o verde desta faixa; −1 se o vermelho não dura tanto.
func _red_with(l: RoadNetwork.Lane, left: float) -> float:
	var at := _red_for(l, left)
	return at if at < 0.0 else at + _red_left(l, at) - left


func _red_left(l: RoadNetwork.Lane, at: float) -> float:
	var was := traffic.plan.time
	traffic.plan.time = at
	var out := traffic.plan.red_left(l.to, l.group)
	traffic.plan.time = was
	return out


## Filas de `n` carros paradas no vermelho em `lanes`, por mais `red` segundos, e uma moto que chega por trás na
## primeira: {bike, row}. Os da primeira vão por `way`, ou em frente como os outros. Ventura olha da calçada.
func _stage_queue(lanes: Array[RoadNetwork.Lane], n: int, red: float, way: RoadNetwork.Lane = null) -> Dictionary:
	var l := lanes[0]
	traffic.set_physics_process(false)
	traffic.enabled = false
	player.teleport(Curb.sidewalk(world.layout, LanePath.curbside(l), l.length - 14.0, false) + Vector3(0, 0.1, 0), 0.0)
	await _seconds(0.4)
	traffic.restart()
	var at := _red_with(l, red)
	if not _check(at >= 0.0, "a faixa %d não fica %.0f s no vermelho" % [l.id, red]):
		_free_traffic()
		return {}
	traffic.plan.time = at
	var row: Array[TrafficCar] = []
	for x in lanes:
		row.append_array(_line_up(x, way if way != null and x == l else _ahead(x), x.length - 0.5, n))
	var bike := traffic.spawn("moto", l, maxf(l.length - n * 6.4 - 30.0, 3.0))
	if not _check(bike != null and row.size() == n * lanes.size(), "a fila não se formou (%d carros)" % row.size()):
		_free_traffic()
		return {}
	bike.threads = true
	bike.habit = Motorist.Habit.NONE
	bike.v = 8.0
	var turn := way if way != null else _ahead(l)
	bike.route.assign([turn, turn.next[0]])
	traffic.extend(bike)
	return {"bike": bike, "row": row}


## Simula até `done` ou por `limit` segundos: {seconds, close, top}, com a menor distância da moto aos outros e o mais
## rápido que ela passou rente a alguém parado.
func _ride(st: Dictionary, limit: float, done: Callable) -> Dictionary:
	var c: TrafficCar = st.bike
	var out := {"seconds": 0.0, "close": 0.5, "top": 0.0}
	while out.seconds < limit and not done.call():
		traffic.advance(STEP, 14.0)
		out.seconds += STEP
		for o: TrafficCar in st.row:
			if not traffic.cars.has(o):
				continue                         # foi longe e já saiu da rua
			while out.close > -0.3 and Fleet.touching(c.transform(), c.body.half, o.transform(), o.body.half, out.close):
				out.close -= 0.02
			if o.v < 0.1 and o.position().distance_to(c.position()) < 2.6:
				out.top = maxf(out.top, c.v)
	return out


## A moto passa pela fila parada no vermelho e espera o verde na frente; quando abre, sai primeiro e volta para o meio da
## faixa. Entre as duas filas da avenida, venha de que faixa vier, ou ao lado da fila numa rua de uma faixa só; onde não
## cabe, espera atrás, e há quem prefira esperar.
func _corredor() -> void:
	var avenue := _street_for(func(l: RoadNetwork.Lane) -> bool: return l.count == 2 and l.index == 0 and _ahead(l.right) != null)
	var wide := _street_for(func(l: RoadNetwork.Lane) -> bool: return l.count == 1 and l.free_side > 2.2)
	var narrow := _street_for(func(l: RoadNetwork.Lane) -> bool: return l.count == 1 and l.free_side < 1.9)
	if not _check(avenue != null and wide != null and narrow != null, "faltam ruas para o corredor: %s" % str([avenue, wide, narrow])):
		return
	for x: Array in [["pela esquerda da avenida", [avenue, avenue.right], true], ["pela direita da avenida", [avenue.right, avenue], true],
			["numa rua de uma faixa", [wide], true], ["numa rua estreita", [narrow], false]]:
		var lanes: Array[RoadNetwork.Lane] = []
		lanes.assign(x[1])
		var st := await _stage_queue(lanes, 3, 18.0)
		if st.is_empty():
			return
		var bike: TrafficCar = st.bike
		var l := lanes[0]
		var up := _ride(st, 20.0, func() -> bool: return bike.waiting > 0.8)
		print("  %s: %s em %.1f s, a %.1f m da linha, %.2f m para o lado, até %.1f m/s; %.2f m de alguém" % [x[0],
			"parou na frente" if bike.to_line() < 1.5 else "ficou atrás", up.seconds, bike.to_line(), bike.side, up.top, up.close])
		_check(bike.lane == l and bike.waiting > 0.5, "%s, a moto não parou no vermelho" % x[0])
		_check(up.close > 0.1, "%s, a moto passou a %.2f m de um carro" % [x[0], up.close])
		_check(up.top < Corridor.PASS + 1.0, "%s, passou a %.1f m/s pelos carros parados" % [x[0], up.top])
		_check((bike.to_line() < 1.5) == x[2], "%s, a moto parou a %.1f m da linha" % [x[0], bike.to_line()])
		if not x[2]:
			_check(absf(bike.side) < 0.1 and bike.corridor == null, "%s, saiu do meio da faixa sem ter por onde passar" % x[0])
			continue
		_check(bike.body.foot > 0.98, "%s, parada na frente, o pé não está no chão" % x[0])
		_check(l.count == 1 or bike.also == lanes[1], "%s, ninguém da outra faixa conta com ela" % x[0])
		traffic.plan.time = _aspect_time(l.to, l.group, SignalPlan.Aspect.GREEN, 9.0)
		var turn := _ahead(l)
		var off := _ride(st, 6.0, func() -> bool: return bike.lane != l)
		_check(bike.lane == turn and not st.row.any(func(o: TrafficCar) -> bool: return o.lane == turn), "%s, a moto não saiu primeiro" % x[0])
		var back := _ride(st, 14.0, func() -> bool: return bike.corridor == null)
		_check(bike.corridor == null and absf(bike.side) < 0.35 and bike.also == null, "%s, não voltou para o meio da faixa (%.2f m)" % [x[0], bike.side])
		_check(minf(off.close, back.close) > 0.04, "%s, na saída a moto passou a %.2f m de um carro" % [x[0], minf(off.close, back.close)])
		var rest := _ride(st, 14.0, func() -> bool: return st.row.all(func(o: TrafficCar) -> bool: return not lanes.has(o.lane)))
		print("    saiu em %.1f s e voltou à faixa em mais %.1f s; a fila passou em %.1f s" % [off.seconds, back.seconds, rest.seconds])
		_check(st.row.all(func(o: TrafficCar) -> bool: return not lanes.has(o.lane)), "%s, a fila ficou presa atrás da moto" % x[0])
	# quem prefere esperar, espera
	var st := await _stage_queue([avenue, avenue.right], 3, 18.0)
	if not st.is_empty():
		st.bike.threads = false
		_ride(st, 14.0, func() -> bool: return st.bike.waiting > 0.8)
		_check(st.bike.to_line() > 12.0 and absf(st.bike.side) < 0.1, "a moto de quem espera foi para o corredor")
	_free_traffic()


## O sinal abre com a moto ainda no meio da fila: ela acompanha os carros, espera uma brecha e volta para a faixa sem
## encostar em ninguém, em qualquer altura da fila.
func _corredor_anda() -> void:
	var avenue := _street_for(func(l: RoadNetwork.Lane) -> bool: return l.count == 2 and l.index == 0 and _ahead(l.right) != null)
	var wide := _street_for(func(l: RoadNetwork.Lane) -> bool: return l.count == 1 and l.free_side > 2.2)
	for x: Array in [["na avenida", [avenue, avenue.right], 5], ["numa rua de uma faixa", [wide], 5]]:
		var lanes: Array[RoadNetwork.Lane] = []
		lanes.assign(x[1])
		for red: float in [2.0, 4.0, 6.0]:
			var st := await _stage_queue(lanes, x[2], red)
			if st.is_empty():
				return
			var bike: TrafficCar = st.bike
			var used := [false]
			var out := _ride(st, 32.0, func() -> bool:
				used[0] = used[0] or bike.corridor != null
				return bike.lane != lanes[0] and bike.lane.junction == null and bike.corridor == null)
			var behind: int = st.row.filter(func(o: TrafficCar) -> bool: return lanes.has(o.lane)).size()
			print("  %s, verde em %.0f s: em %.1f s já ia pela outra rua, com %d carros ainda atrás; %.2f m de alguém" % [x[0], red, out.seconds, behind, out.close])
			_check(used[0], "%s, com verde em %.0f s, a moto não usou o corredor" % [x[0], red])
			_check(bike.lane != lanes[0] and bike.corridor == null, "%s, com verde em %.0f s, a moto ficou no corredor (%s, %.1f m/s, lado %.2f)" % [x[0], red, bike.why, bike.v, bike.side])
			_check(out.close > 0.04, "%s, com verde em %.0f s, a moto passou a %.2f m de um carro" % [x[0], red, out.close])
	_free_traffic()


## Uma sirene chega por trás com a moto parada no corredor, na frente da fila: ela não fica no caminho; avança com
## cuidado e some na primeira esquina, e a viatura passa.
func _corredor_sirene() -> void:
	var l := _street_for(func(x: RoadNetwork.Lane) -> bool: return x.count == 2 and x.index == 0 and _ahead(x.right) != null)
	var st := await _stage_queue([l, l.right], 2, 18.0)
	if st.is_empty():
		return
	var bike: TrafficCar = st.bike
	_ride(st, 14.0, func() -> bool: return bike.waiting > 0.5)
	_check(bike.to_line() < 1.5, "a moto não chegou à frente")
	traffic.plan.time = _red_with(l, 18.0)
	var car := session.entities.vehicle(GameSession.SHIFT_CAR)
	car.repair()
	car.set_present(true)
	car.place(l.at(l.length - 34.0) + Vector3(0, 0.1, 0) + l.dir.cross(Vector3.UP) * 1.8, CityLayout.yaw_from_dir(l.dir))
	session.driving.start_at_wheel(car, 0.0)
	traffic.set_physics_process(true)
	await _seconds(0.3)
	car.set_siren_mode(Vehicle.Siren.SOUND)
	var t0 := traffic.now
	await _until(func() -> bool: return bike.lane != l, 9.0)
	print("  com a sirene atrás, saiu do corredor em %.1f s" % (traffic.now - t0))
	_check(bike.lane != l, "a moto ficou na frente da sirene (%s, %.1f m da linha)" % [bike.why, bike.to_line()])
	_check(st.row.all(func(o: TrafficCar) -> bool: return o.lane == l or o.lane == l.right), "um carro furou o vermelho atrás da moto")
	car.set_siren_mode(Vehicle.Siren.OFF)
	_end_drive()
	traffic.set_physics_process(true)


## Mandam encostar a moto que vai pelo corredor: ela não atravessa a fila; espera a brecha, volta para a faixa e encosta
## adiante.
func _corredor_encosta() -> void:
	var l := _street_for(func(x: RoadNetwork.Lane) -> bool: return x.count == 2 and x.index == 0 and _ahead(x.right) != null)
	var st := await _stage_queue([l, l.right], 4, 9.0)
	if st.is_empty():
		return
	var bike: TrafficCar = st.bike
	_ride(st, 8.0, func() -> bool: return absf(bike.side) > 1.4)
	_check(bike.corridor != null, "a moto não entrou no corredor")
	var trip := PullOver.new()
	traffic.assign(bike, trip)
	var out := _ride(st, 45.0, func() -> bool: return trip.phase == PullOver.Phase.DOCKED)
	print("  parou em %.1f s, na faixa %d (%.2f m para o lado); %.2f m de alguém" % [out.seconds, bike.lane.index, bike.side, out.close])
	_check(trip.phase == PullOver.Phase.DOCKED, "a moto não encostou (%s)" % bike.why)
	_check(bike.lane.right == null and bike.side > 0.5, "encostou longe do meio-fio (faixa %d, %.2f m)" % [bike.lane.index, bike.side])
	_check(out.close > 0.04, "ao encostar, a moto passou a %.2f m de um carro" % out.close)
	_free_traffic()


## Duas motos na frente da mesma fila, uma de cada lado ou lado a lado: abre o sinal e uma dá a vez à outra se vão as duas para
## o meio da mesma rua, ou se uma cruza a frente da outra. Indo cada uma para o seu lado, saem juntas.
func _corredor_juntas() -> void:
	const LEFT := RoadNetwork.Turn.LEFT
	const AHEAD := RoadNetwork.Turn.STRAIGHT
	const RIGHT := RoadNetwork.Turn.RIGHT
	# [conversão e lado (metros à direita do meio) de cada uma, saem juntas?]
	for x: Array in [[AHEAD, -1.7, AHEAD, 1.7, false], [AHEAD, 1.15, AHEAD, 2.2, false], [AHEAD, -1.7, LEFT, 1.7, false], [AHEAD, 1.7, LEFT, -1.7, true],
			[RIGHT, -1.7, LEFT, 1.7, false], [RIGHT, 1.7, LEFT, -1.7, true]]:
		var together: bool = x[1] * x[3] > 0.0      # as duas entre as filas da avenida, na frente dos primeiros carros
		var l := _corner_with([x[0], x[2]]) if not together else \
			_street_for(func(s: RoadNetwork.Lane) -> bool: return s.count == 2 and s.index == 0 and _ahead(s.right) != null)
		if not _check(l != null, "falta uma rua com as conversões %d e %d" % [x[0], x[2]]):
			continue
		var lanes: Array[RoadNetwork.Lane] = [l]
		if together:
			lanes.append(l.right)
		var st := await _stage_queue(lanes, 2, 3.0, _turn_to(l, x[0]))
		if st.is_empty():
			return
		for o: TrafficCar in st.row:
			traffic.shift(o, o.s - (2.6 if together else 0.0))
		var a: TrafficCar = st.bike
		_wait_at_front(a, _turn_to(l, x[0]), x[1])
		var b := traffic.spawn("moto", l, 6.0)
		if not _check(b != null, "a segunda moto não nasceu"):
			return
		_wait_at_front(b, _turn_to(l, x[2]), x[3])
		(st.row as Array).append(b)
		var apart := [0.0]                       # quanto uma saiu depois da outra
		var on_way := func(c: TrafficCar) -> bool: return not traffic.cars.has(c) or c.corridor == null and c.lane.junction == null and c.lane != l
		var out := _ride(st, 24.0, func() -> bool:
			apart[0] += STEP if (a.lane == l) != (b.lane == l) else 0.0
			return on_way.call(a) and on_way.call(b))
		var names := {LEFT: "à esquerda", AHEAD: "em frente", RIGHT: "à direita"}
		var what := "uma %s (a %.1f m do meio) e outra %s (a %.1f m)" % [names[x[0]], x[1], names[x[2]], x[3]]
		print("  %s: na outra rua em %.1f s, uma %.1f s depois da outra, a %.2f m de alguém" % [what, out.seconds, apart[0], out.close])
		_check(out.close > 0.04, "%s: a moto passou a %.2f m de alguém" % [what, out.close])
		_check(on_way.call(a) and on_way.call(b), "%s: uma ficou no caminho (%s, %s)" % [what, a.why, b.why])
		_check((apart[0] < 0.6) == x[4], "%s: uma saiu %.1f s depois da outra" % [what, apart[0]])
	_free_traffic()


## Rua de uma faixa, com lugar para o corredor dos dois lados e sinal na esquina, de onde se pode ir para todos estes lados.
func _corner_with(turns: Array) -> RoadNetwork.Lane:
	for l in traffic.net.lanes:
		if l.junction == null and l.open and l.edge == 0 and l.to != null and l.to.lights and l.count == 1 and l.length > 50.0 and l.free_side > 2.2 \
				and turns.all(func(t: int) -> bool: return _turn_to(l, t) != null):
			return l
	return null


func _turn_to(l: RoadNetwork.Lane, way: int) -> RoadNetwork.Lane:
	for t in l.next:
		if t.turn == way and t.next[0].edge == 0:
			return t
	return null


## Moto parada na linha, a `side` metros do meio da faixa dela, para sair pela conversão `t`.
func _wait_at_front(c: TrafficCar, t: RoadNetwork.Lane, side: float) -> void:
	traffic.shift(c, c.lane.length - TrafficCar.LINE - c.half.y - 0.05)
	c.v = 0.0
	c.side = side
	c.side_to = side
	c.tail = side
	c.threads = true
	c.habit = Motorist.Habit.NONE
	c.corridor = Corridor.new(c)
	c.settle()
	c.route.assign([t, t.next[0]])
	traffic.extend(c)
