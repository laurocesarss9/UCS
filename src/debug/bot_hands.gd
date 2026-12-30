class_name BotHands
extends RefCounted
## Os gestos dos robôs que jogam o plantão, com os comandos de quem joga: apertar um botão, andar até um lugar, usar o que
## está ao alcance, ouvir uma conversa, escolher, dirigir, socorrer. O que dá errado vai para `failures`, e o gesto
## devolve falso.

const CLOSE := 0.4                     # chegou, andando (m)

var session: GameSession
var player: Player
var wheel: DriveBot
var failures: Array[String] = []
var notes: PackedStringArray = []      # o que se passou na rua sem ninguém pedir, para o registro


func _init(s: GameSession) -> void:
	session = s
	player = s.player
	wheel = DriveBot.new(s.driving)
	wheel.careful = true


func fail(what: String) -> bool:
	failures.append(what)
	return false


# ------------------------------------------------------------------ tempo

func step() -> float:
	await session.get_tree().physics_frame
	return session.get_physics_process_delta_time()


func seconds(s: float) -> void:
	await session.get_tree().create_timer(s, false, true).timeout


func until(cond: Callable, limit: float) -> bool:
	var t := 0.0
	while not cond.call():
		t += await step()
		if t > limit:
			return false
	return true


# ------------------------------------------------------------------ botões

## O botão pode abrir uma tela, e a tela para o jogo: a espera entre apertar e soltar corre mesmo com ele parado.
func press(action: String) -> void:
	for down: bool in [true, false]:
		_send(action, down)
		await session.get_tree().create_timer(0.1, true, true).timeout


## Aperta e solta de uma vez, sem esperar: para quem está com as mãos no volante.
func tap(action: String) -> void:
	_send(action, true)
	_send(action, false)


func _send(action: String, down: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = down
	Input.parse_input_event(e)


## Usa o que está ao alcance, se o aviso na tela começa com `verb`. Espera um pouco por ele.
func use(verb: String, wait: float = 2.0) -> bool:
	var hand := player.interactor
	var said := {"": ""}
	var ready := func() -> bool:
		hand.refresh()
		said[""] = hand.current.get_prompt() if hand.current != null else ""
		return said[""] != "" and String(said[""]).begins_with(verb)
	if not await until(ready, wait):
		return fail("queria '%s', e o aviso na tela é '%s'" % [verb, said[""]])
	await press("interact")
	return true


## Numa tela em que se escolhe vendo, com os botões do menu: desce até a linha `id`, confirma, e confirma de novo no botão.
func pick(screen: ShowroomMenu, id: String) -> bool:
	if not await until(screen.is_visible_in_tree, 2.0):
		return fail("a tela em que se escolhe '%s' não abriu" % id)
	for i in screen.row_count():
		if screen.shown != id:
			await press("ui_down")
	await press("ui_accept")
	await press("ui_accept")
	return await until(func() -> bool: return not session.ui.has_menu(), 2.0) or fail("'%s' não foi escolhido (na tela, '%s')" % [id, screen.shown])


# ------------------------------------------------------------------ a pé

## Vai andando até `near` metros de `to`, aqui perto, contornando o que estiver no meio.
func walk(to: Vector3, near: float = CLOSE, limit: float = 30.0) -> bool:
	var stick := BotStick.new(player)
	var way := BotPath.find(player, to, near)
	var i := 0
	var t := 0.0
	while t < limit and (to - player.global_position).slide(Vector3.UP).length() > near:
		if i >= way.size() or stick.swerved():
			way = BotPath.find(player, to, near)      # alguém parou no caminho, ou ele acabou antes
			i = 0
		var next := way[i] if i < way.size() else to
		var d := (next - player.global_position).slide(Vector3.UP)
		if d.length() < 0.3:
			i += 1
			continue
		player.camera_rig.yaw = CityLayout.yaw_from_dir(d.normalized())
		stick.push(d, session.get_physics_process_delta_time())
		t += await step()
	stick.drop()
	return t < limit or fail("a pé, Ventura não chegou a %s (parou em %s)" % [to, player.global_position])


## Fica em `at`, de frente para `what`.
func stand(at: Vector3, what: Vector3) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	player.rotation.y = CityLayout.yaw_from_dir((what - at).slide(Vector3.UP).normalized())
	player.face_towards(what)            # senão ele volta a olhar para onde a última cena o deixou olhando
	player.camera_rig.snap_behind(player.rotation.y)
	await seconds(0.4)


# ------------------------------------------------------------------ conversas

func acts() -> Array:
	return (DialogueManager.current_line.get("choices", []) as Array).map(func(c: Dictionary) -> String: return String(c.get("act", "")))


## Ouve até a próxima escolha (verdadeiro) ou até a conversa acabar.
func listen(limit: float = 25.0) -> bool:
	var t := 0.0
	while DialogueManager.is_active() and not DialogueManager.is_awaiting_choice():
		DialogueManager.advance()
		t += await step()
		if t > limit:
			return fail("a conversa '%s' não avança" % DialogueManager.active_id)
	return DialogueManager.is_active()


func choose(act: String) -> bool:
	if not await listen():
		return fail("a conversa acabou antes de '%s'" % act)
	var i := acts().find(act)
	if i < 0:
		return fail("'%s' não está entre as escolhas %s" % [act, acts()])
	DialogueManager.choose(i)
	await step()
	return true


# ------------------------------------------------------------------ na viatura

## Onde se fica para usar a porta `part`.
func beside(car: Vehicle, part: int) -> Vector3:
	var door := car.door_point(part)
	var at := door + _outward(car, part) * 0.65
	at.y = session.world.layout.surface_height(at.x, at.z) + 0.05
	return at


## Ventura ao lado dela, de frente para o carro.
func at_door(car: Vehicle, part: int) -> void:
	var at := beside(car, part)
	await stand(at, at - _outward(car, part))


func _outward(car: Vehicle, part: int) -> Vector3:
	return (car.door_point(part) - car.global_position).project(car.global_transform.basis.x).slide(Vector3.UP).normalized()


func take_wheel(car: Vehicle) -> bool:
	await at_door(car, 0)
	if not await use("", 4.0):
		return fail("ao lado da porta, nada para apertar (%s)" % session.driving.why_not(car))
	if not await until(session.driving.is_driving, 8.0):
		return fail("Ventura não chegou ao volante")
	return true


func step_out() -> bool:
	var car := player.ride
	if car == null:
		return fail("Ventura não estava na viatura")
	session.driving.leave()
	if not await until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 9.0):
		return fail("Ventura não desceu")
	await seconds(0.5)
	if session.cinematics.is_playing():
		return true                      # a história seguiu assim que ele pôs o pé no chão
	if player.ride != null or not player.control_enabled or car.mover.covers(player.global_position, 0.0):
		return fail("desceu, mas ficou em %s, com a viatura em %s" % [player.global_position, car.global_position])
	return true


## Atravessa a cidade até a rua mais perto de `to`; se derrubar alguém, para, socorre e segue. Devolve o que se viu no
## caminho: metros, segundos, pico (m/s), carros na rua.
func drive_to(to: Vector3, limit: float, patience: float = 8.0) -> Dictionary:
	var trip := _trip()
	while true:
		if not wheel.go(session.world.layout.streets, to):
			fail("sem caminho até %s" % to)
			return trip
		await _drive(trip, limit, patience)
		if not owes_help() or not await rescue():
			return trip
	return trip


## Passa pelos pontos, um a um: para sair de um pátio, onde não há faixa a seguir. Também socorre quem derrubar.
func drive_along(points: PackedVector3Array, limit: float) -> Dictionary:
	var way := PackedVector3Array()
	var from := player.ride.global_position
	for to in points:                    # de passo em passo, para ver quem atravessa o caminho (DriveBot._first)
		var n := maxi(int(from.distance_to(to) / 1.5), 1)
		for i in n:
			way.append(from.lerp(to, float(i) / n))
		from = to
	way.append(from)
	var trip := _trip()
	while true:
		wheel.follow(way)
		await _drive(trip, limit, 20.0)
		if not owes_help() or not await rescue():
			return trip
	return trip


func _trip() -> Dictionary:
	return {"m": 0.0, "s": 0.0, "top": 0.0, "met": 0}


## Segue o caminho já traçado até o fim, até o limite ou até alguém cair, e soma em `trip` o que se viu.
func _drive(trip: Dictionary, limit: float, patience: float) -> void:
	var car := player.ride
	var last := car.global_position
	var diary: PackedStringArray = []                # o que aconteceu no caminho, para quem lê o registro de uma viagem que não chegou
	var hurt := func(amount: float, health: float) -> void: diary.append("%.1f s: Ventura perdeu %.0f (ficou com %.0f)" % [trip.s, amount, health])
	var hit := func(strength: float, at: Vector3, other: Node) -> void:
		diary.append("%.1f s: bateu a %.1f m/s em %s, em %s" % [trip.s, strength, other.name if is_instance_valid(other) else "nada", at])
	var told := func(text: String, _kind: String) -> void: diary.append("%.1f s: %s" % [trip.s, text])
	var out := func(_car: Vehicle) -> void: diary.append("%.1f s: saiu do volante" % trip.s)
	EventBus.player_damaged.connect(hurt)
	EventBus.notification_requested.connect(told)
	car.crashed.connect(hit)
	session.driving.left.connect(out)
	while not wheel.done and trip.s < limit and wheel.stuck < patience and player.ride == car and not owes_help():
		var dt := session.get_physics_process_delta_time()
		wheel.tick(dt)
		await step()
		trip.s += dt
		trip.m += car.global_position.distance_to(last)
		last = car.global_position
		trip.top = maxf(trip.top, car.speed)
		trip.met = maxi(trip.met, session.traffic.cars.size())
	EventBus.player_damaged.disconnect(hurt)
	EventBus.notification_requested.disconnect(told)
	car.crashed.disconnect(hit)
	session.driving.left.disconnect(out)
	if not wheel.done and not owes_help():
		fail("a viatura parou no caminho, em %s: %s\n    %s" % [car.global_position, wheel.report(), "\n    ".join(diary)])
	wheel.stop()


# ------------------------------------------------------------------ socorro

## Há alguém no chão por causa de Ventura?
func owes_help() -> bool:
	var scene := session.police.road.accident
	return scene != null and scene.is_open() and not scene.is_fugitive()


## Para, desce, fica com cada pessoa até a ambulância estar a caminho, e volta ao volante. Ir embora teria a viatura
## bloqueada.
func rescue() -> bool:
	var scene := session.police.road.accident
	var car := player.ride
	var people := scene.victims.duplicate()
	notes.append("%s em %s, com a viatura a %.0f km/h: parou e socorreu" % [scene.title().to_lower(), scene.place, car.speed * 3.6])
	wheel.stop()
	session.driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": true}
	await until(func() -> bool: return absf(car.speed) < 0.4, 6.0)
	session.driving.autopilot = {}
	if not await step_out():
		return false
	for who: Dictionary in people:
		if who.helped:
			continue                       # o parceiro chegou antes
		if not await walk((who.npc as NPC).global_position, 1.3) or not who.helped and not await use("Socorrer", 3.0):
			return false
		if not await until(func() -> bool: return who.helped, 9.0):
			return fail("ficou com a pessoa, e o socorro não acabou")
	await until(func() -> bool: return player.control_enabled, 3.0)
	return await walk(beside(car, 0), 1.5) and await take_wheel(car)
