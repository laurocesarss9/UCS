class_name StoryBot
extends RefCounted
## As partes da campanha que acontecem na rua, jogadas com os comandos do jogador: ir de viatura até onde a missão manda
## (assumir o volante com o parceiro ao lado, atravessar a cidade, parar, descer e terminar a pé), observar um portão na hora
## certa e não perder um carro de vista. Serve ao robô que joga a campanha (PlaythroughBot).

signal moment(id: String)              # hora boa para uma foto

const TRIP_LIMIT := 420.0              # até o destino, ao volante, com trânsito e sinal fechado (s)
const YARD_LIMIT := 40.0               # até o portão, saindo de uma quadra murada (s)...
const YARD_PACE := 6.0                 # ... e a que velocidade (m/s)
const WATCH_LIMIT := 260.0
const HUNT_LIMIT := 240.0
const LEG := 14.0                      # a pé, de tanto em tanto (m)
const BEHIND := 5.0                    # a que distância segue o carro que foge (m)
const FAST := 27.0                     # e até que velocidade (m/s)...
const LOOKING := 11.0                  # ... procurando por ele, bem menos...
const AROUND := 50.0                   # ... em volta de onde ele sumiu (m)

var session: GameSession
var player: Player
var hands: BotHands
var notes: PackedStringArray = []


func _init(s: GameSession) -> void:
	session = s
	player = s.player
	hands = BotHands.new(s)


# ------------------------------------------------------------------ ir de viatura

## Um "goto" com viatura: de longe, dirige; chegando perto, para, desce e termina a pé. Verdadeiro quando chega.
func travel(obj: Dictionary) -> bool:
	var goal: Vector3 = WorldRegistry.get_target_position(String(obj.target))
	var near := float(obj.radius)
	var car := session.entities.vehicle(String(obj.car))
	if _flat(player.global_position, goal) > MissionManager.CAR_FROM:
		if not await _drive(car, goal):
			return false
	var here := func() -> bool: return _flat(player.global_position, goal) < near - 1.0
	var tries := 0
	while not here.call() and _is_on(obj) and tries < 12:
		tries += 1
		var way := (goal - player.global_position).slide(Vector3.UP)
		var to := goal if way.length() < LEG else player.global_position + way.normalized() * LEG
		if not await hands.walk(to, 1.2):
			return false
	return here.call() or not _is_on(obj)


func _drive(car: Vehicle, goal: Vector3) -> bool:
	if player.ride != car and not await hands.take_wheel(car):
		return false
	var mate := session.police.partner
	if mate.npc != null and not await hands.until(mate.is_riding, 14.0):
		return hands.fail("%s não entrou na viatura" % mate.first_name)
	moment.emit("viatura")
	if not await _leave_yard(car):
		return false
	var trip := await hands.drive_to(goal, TRIP_LIMIT)
	notes.append("de viatura: %.0f m em %.0f s, até %.0f km/h, com até %d carros na rua, lataria %.0f%%" % [
		trip.m, trip.s, trip.top * 3.6, trip.met, car.condition])
	if not hands.failures.is_empty():
		return false
	moment.emit("chegada")
	return await hands.step_out()


## De dentro de uma quadra murada, sai primeiro pelo portão: a malha das ruas só começa do lado de fora.
func _leave_yard(car: Vehicle) -> bool:
	var layout := session.world.layout
	var at := car.global_position
	var block := layout.block_at(at.x, at.z)
	if block.is_empty() or not (block.inner as Rect2).has_point(Vector2(at.x, at.z)):
		return true
	var inner: Rect2 = block.inner
	for p: Dictionary in layout.props:
		var gate: Vector3 = p.pos
		if p.type != "gate" or not inner.grow(0.5).has_point(Vector2(gate.x, gate.z)):
			continue
		var out := Vector3.BACK if gate.z > inner.end.y - 0.5 else Vector3.FORWARD if gate.z < inner.position.y + 0.5 \
			else Vector3.RIGHT if gate.x > inner.end.x - 0.5 else Vector3.LEFT
		var way := PackedVector3Array([at])
		for to: Vector3 in [at - car.global_transform.basis.z * 5.0, gate - out * 10.0, gate + out * 3.0]:
			var from := way[-1]
			for i in range(1, ceili(from.distance_to(to))):
				way.append(from + (to - from).normalized() * i)
			way.append(to)
		var wheel := hands.wheel
		var pace := wheel.cruise
		wheel.cruise = YARD_PACE
		wheel.follow(way)
		var t := 0.0
		while not wheel.done and t < YARD_LIMIT and wheel.stuck < 6.0:
			wheel.tick(session.get_physics_process_delta_time())
			t += await hands.step()
		wheel.cruise = pace
		return wheel.done or hands.fail("a viatura não saiu pelo portão: parou em %s, %s" % [car.global_position, wheel.report()])
	return true


## A missão ainda está neste objetivo?
func _is_on(obj: Dictionary) -> bool:
	return MissionManager.is_active() and MissionManager.current_objective().get("id", "") == obj.id


# ------------------------------------------------------------------ observar

## Fica no lugar combinado e olha para o que há para ver, com o botão de observar apertado, até a cena acabar.
func keep_watch() -> bool:
	var mission := session.mission_director
	if not await hands.until(func() -> bool: return is_instance_valid(mission.watch) and mission.watch.is_running(), 15.0):
		return hands.fail("a vigia não começou")
	var watch := mission.watch
	var facts := watch.facts()
	if not watch.in_place() and not await hands.walk(watch._spot(), 2.0):
		return false
	Input.action_press("aim")
	var t := 0.0
	var seen := 0
	while is_instance_valid(watch) and watch.is_running() and t < WATCH_LIMIT:
		var open := watch.facts().filter(watch.is_open)
		if not open.is_empty():
			_look_at(watch.point_of(open[0]))
			if watch.progress(open[0]) > 0.5 and seen < watch._done.size() + 1:
				seen = watch._done.size() + 1
				moment.emit("vigia_%s" % open[0].id)
		t += await hands.step()
	Input.action_release("aim")
	var missed := facts.filter(func(f: Dictionary) -> bool: return str(GameState.get_flag(String(f.flag), "")) != "true")
	notes.append("vigia: %.0f s, %d de %d fatos observados" % [t, facts.size() - missed.size(), facts.size()])
	if not missed.is_empty():
		hands.fail("olhando o tempo todo, o robô perdeu %s" % [missed.map(func(f: Dictionary) -> String: return String(f.id))])
	return t < WATCH_LIMIT or hands.fail("a vigia não acabou em %.0f s" % t)


func _look_at(p: Vector3) -> void:
	var d := (p - (player.camera_rig.view_ray()[0] as Vector3)).normalized()
	player.camera_rig.yaw = atan2(-d.x, -d.z)
	player.camera_rig.pitch = asin(d.y)


# ------------------------------------------------------------------ perseguir

## Vai atrás do carro, de sirene; perdido de vista, procura devagar em volta de onde ele sumiu. Se derrubar alguém, para e
## socorre antes. Acaba como acabar: a missão segue de qualquer jeito.
func hunt() -> bool:
	var mission := session.mission_director
	if not await hands.until(func() -> bool: return is_instance_valid(mission.chase) and mission.chase.is_running(), 15.0):
		return hands.fail("a perseguição não começou")
	var story := mission.chase
	var flag := String(story.def.flag)
	var wheel := hands.wheel
	var calm := [wheel.cruise, wheel.grip]
	wheel.grip = 6.5
	var t := 0.0
	var center := Vector3.INF                  # onde procura
	var following: TrafficCar = null
	var shown := false
	while is_instance_valid(story) and story.is_running() and t < HUNT_LIMIT:
		if hands.owes_help():
			if not await hands.rescue():
				return false
			center = Vector3.INF
			following = null
			continue
		if player.ride == null:
			return hands.fail("ficou sem a viatura no meio da perseguição, em %s" % player.global_position)
		var chase := story.chase
		var searching := chase != null and is_instance_valid(chase) and chase.phase == CarChase.Phase.SEARCH
		if searching:
			following = null
			if player.ride.siren != Vehicle.Siren.OFF:
				center = Vector3.INF
				player.ride.set_siren_mode(Vehicle.Siren.OFF)
			if chase._center != center or wheel.done:
				var to: Vector3 = chase._center
				if to == center:
					to += Vector3(randf_range(-AROUND, AROUND), 0, randf_range(-AROUND, AROUND))
				center = chase._center
				wheel.cruise = LOOKING
				if not wheel.go(session.traffic.net, to):
					wheel.done = true
		elif story.other != null and following != story.other:
			following = story.other
			wheel.cruise = FAST
			wheel.tail(story.other, BEHIND)
		if t > 8.0 and not shown:
			shown = true
			moment.emit("fuga")
		wheel.tick(session.get_physics_process_delta_time())
		t += await hands.step()
	wheel.stop()
	wheel.cruise = calm[0]
	wheel.grip = calm[1]
	notes.append("fuga: %.0f s, fim '%s' (%s)" % [t, GameState.get_flag(flag, ""), GameState.get_flag(flag + "_como", "")])
	return t < HUNT_LIMIT or hands.fail("a perseguição não acabou em %.0f s" % t)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
