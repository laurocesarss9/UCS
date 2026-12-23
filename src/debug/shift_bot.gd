class_name ShiftBot
extends RefCounted
## Joga um pedaço do plantão livre com os comandos do jogador: vai até a viatura, assume o volante, atravessa o trânsito
## de sirene ligada até o Centro Velho e desce. Serve ao robô que confere o jogo exportado.

signal moment(id: String)        # hora boa para uma foto

const GOAL := Vector3(-400, 0, -404)
const LIMIT := 150.0
const STUCK := 8.0

var session: GameSession
var failures: PackedStringArray = []
var notes: PackedStringArray = []


func _init(s: GameSession) -> void:
	session = s


func play() -> void:
	var car := session.entities.vehicle(GameSession.SHIFT_CAR)
	if car == null or not car.visible:
		failures.append("a viatura do plantão não está na rua")
		return
	session.police.calls.enabled = false         # um chamado por vez já tem teste próprio
	if not await _get_in(car):
		return
	await _press("drive_siren")
	await _press("drive_siren")
	if car.siren != Vehicle.Siren.SOUND:
		failures.append("a sirene não ligou")
	await _drive(car)
	await _get_out(car)


func _get_in(car: Vehicle) -> bool:
	var player := session.player
	var door := car.door_point(0)
	var out := (door - car.global_position).slide(Vector3.UP).normalized()
	player.global_position = door + out * 0.6 + Vector3(0, 0.05, 0)
	player.reset_physics_interpolation()
	player.rotation.y = CityLayout.yaw_from_dir(-out)
	player.camera_rig.snap_behind(player.rotation.y)
	await _seconds(0.5)
	player.interactor.refresh()
	if player.interactor.current == null or not player.interactor.try_interact():
		failures.append("ao lado da porta, nada para apertar")
		return false
	if not await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 8.0):
		failures.append("Ventura não chegou ao volante")
		return false
	moment.emit("plantao_volante")
	return true


func _drive(car: Vehicle) -> void:
	var bot := DriveBot.new(session.driving)
	bot.careful = true
	if not bot.go(session.world.layout.streets, GOAL):
		failures.append("sem caminho até o Centro")
		return
	var tree := session.get_tree()
	var t := 0.0
	var run := 0.0
	var top := 0.0
	var met := 0
	var last := car.global_position
	while not bot.done and t < LIMIT and bot.stuck < STUCK:
		var dt := session.get_physics_process_delta_time()
		bot.tick(dt)
		await tree.physics_frame
		t += dt
		run += car.global_position.distance_to(last)
		last = car.global_position
		top = maxf(top, car.speed)
		met = maxi(met, session.traffic.cars.size())
	bot.stop()
	notes.append("%.0f m em %.0f s, até %.0f km/h, com até %d carros na rua, lataria %.0f%%" % [run, t, top * 3.6, met, car.condition])
	if car.global_position.distance_to(GOAL) > 12.0:
		failures.append("a viatura parou no caminho, em %s" % str(car.global_position))
	if car.condition < 60.0:
		failures.append("a viatura chegou destruída (%.0f%%)" % car.condition)
	if met < 5:
		failures.append("rua vazia: %d carros" % met)
	moment.emit("plantao_centro")


func _get_out(car: Vehicle) -> void:
	session.driving.leave()
	if not await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 9.0):
		failures.append("Ventura não desceu")
		return
	await _seconds(0.5)
	var player := session.player
	if player.ride != null or not player.control_enabled or car.mover.covers(player.global_position, 0.0):
		failures.append("desceu, mas ficou em %s, com a viatura em %s" % [str(player.global_position), str(car.global_position)])


# ------------------------------------------------------------------ gestos

func _press(action: String) -> void:
	for down: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = down
		Input.parse_input_event(e)
		await _seconds(0.1)


func _seconds(s: float) -> void:
	await session.get_tree().create_timer(s, false, true).timeout


func _until(cond: Callable, limit: float) -> bool:
	var t := 0.0
	while not cond.call():
		await session.get_tree().physics_frame
		t += session.get_physics_process_delta_time()
		if t > limit:
			return false
	return true
