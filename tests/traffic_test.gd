extends "res://tests/game_test.gd"
## Teste do trânsito (src/traffic): sinais, motoristas que não batem nem furam o vermelho, pedestres que
## esperam a vez.
##
## O fluxo é simulado sem esperar os quadros (Traffic.advance direto): minutos de cidade em segundos.
## Uso: godot --headless --fixed-fps 60 --path . res://tests/traffic_test.tscn [-- _fluxo minutos=3 ...]

const CASES := ["_sinais", "_fluxo", "_madrugada", "_travessia", "_na_frente"]
const STEP := 1.0 / 60.0

var traffic: Traffic
var minutes := 3.0


## O que se vê de fora durante a simulação.
class Watch:
	var traffic: Traffic
	var layout: CityLayout
	var lane_of: Dictionary = {}          # número do carro → faixa na última olhada
	var hits: Array[String] = []          # carros um dentro do outro
	var ran: Array[String] = []           # passaram no vermelho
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
			if a.lane.edge == 0 and not layout.is_carriageway(p.x, p.z) and off.size() < 20:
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
	for a in OS.get_cmdline_user_args():
		if a.begins_with("minutos="):
			minutes = a.trim_prefix("minutos=").to_float()
		elif a.begins_with("_"):
			only.append(a)
	if not await _start_shift(17.5):
		return
	traffic = session.traffic
	for test: String in CASES:
		if not only.is_empty() and not only.has(test):
			continue
		var t0 := Time.get_ticks_msec()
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
		var most: float = SignalPlan.CYCLE - SignalPlan.GREEN[w.group] - SignalPlan.YELLOW
		_check(most > w.length / 1.35 * 0.92 + 1.0, "faixa de pedestres %d: %.0f m não cabem em %.0f s" % [w.id, w.length, most])
	plan.tick(0.0, 2.0)
	_check(plan.aspect(world.layout.streets.junctions[0], 0) == SignalPlan.Aspect.FLASH, "de madrugada o sinal devia piscar")


## Minutos de hora do rush em três lugares: ninguém bate, ninguém fura o sinal, ninguém fica preso.
func _fluxo() -> void:
	for at: Vector3 in [Vector3(-178, 0.2, 20), Vector3(-240, 0.2, -140), Vector3(-200, 0.2, 226)]:
		await _simulate(at, 17.5, minutes)


func _madrugada() -> void:
	await _simulate(Vector3(-240, 0.2, -140), 2.0, minutes)


## Gente atravessando com e sem sinal, no meio do trânsito: espera a vez, chega do outro lado e ninguém encosta
## nela; os motoristas param.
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
		for w: Crosswalks.Walk in walks.slice(0, 9):
			var c := Vector3(w.rect.get_center().x, 0.16, w.rect.get_center().y)
			var out := (Vector3(0, 0, 1) if w.along_z else Vector3(1, 0, 0)) * (w.length * 0.5 + 1.2)
			var n := session.crowd.borrow(session.crowd.appearance_of_row(people.size()), "princesa")
			n.place(c - out, 0.0, false)
			var y0 := Vector3(0, -0.16, 0)
			n.walk_path(PackedVector3Array([c - out * (1.0 - 1.2 / out.length()) + y0, c + out * (1.0 - 1.2 / out.length()) + y0, c + out]), false, 1.3)
			people.append({"n": n, "w": w, "on": false, "goal": c + out, "gap": INF, "start": -1.0, "end": -1.0})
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
					if spot[1]:
						_check(traffic.plan.aspect(w.junction, w.group) == SignalPlan.Aspect.RED,
							"atravessou a faixa %d com o sinal aberto para os carros" % w.id)
				if p.on and p.end < 0.0:
					for c in traffic.cars:
						p.gap = minf(p.gap, c.mover.gap(n.global_position))
				if p.end < 0.0 and not n.is_walking() and n.global_position.distance_to(p.goal) < 0.6:
					p.end = t
		for p in people:
			_check(p.end > 0.0, "faixa %d: não chegou ao outro lado (%s, esperando %s)" % [p.w.id, p.n.global_position, p.n.is_waiting_to_cross()])
			_check(p.gap > 0.35, "faixa %d: um carro passou a %.2f m" % [p.w.id, p.gap])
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
	_check(worst < 75.0, "um carro ficou %.0f s parado" % worst)
	_check(w.crossed > 3 * how_long * maxf(traffic.target() / 10.0, 1.0), "pouco movimento: %d cruzamentos em %.0f min" % [w.crossed, how_long])
