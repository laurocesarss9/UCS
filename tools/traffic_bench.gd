extends "res://tools/shot_stage.gd"
## Mede quanto o trânsito custa por quadro na CPU (scripts e física; o desenho não entra): a avenida na hora do
## rush sem e com carros, a viatura no meio deles, à noite de farol aceso, e uma batida com carros soltos.
## Uso: PERFIL=alto godot --headless --fixed-fps 60 --path . res://tools/traffic_bench.tscn

const FRAMES := 300
const AVENUE := Vector3(-240, 0, -140)
const TOUR := [Vector3(-400, 0, -404), Vector3(-60, 0, 215)]


func _ready() -> void:
	await _start_shift(17.5)
	var traffic := session.traffic
	var car := session.entities.vehicle(GameSession.SHIFT_CAR)
	traffic.enabled = false
	traffic.restart()
	player.teleport(AVENUE + Vector3(0, 0.2, 0), 0.0)
	await _seconds(8.0)          # a multidão enche a rua aos poucos
	await _measure("avenida sem trânsito")
	traffic.enabled = true
	traffic.restart()
	await _seconds(6.0)
	await _measure("avenida no rush")
	for hour: float in [17.5, 21.0]:
		world.time_of_day.set_hour(hour)
		if not session.driving.is_driving():
			player.teleport(car.door_point(0) + Vector3(0, 0.05, -0.6), PI)
			await _seconds(0.4)
			session.driving.enter(car)
			await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 6.0)
		var bot := DriveBot.new(session.driving)
		bot.go(world.layout.streets, TOUR[0] if hour < 20.0 else TOUR[1])
		await _measure("viatura no trânsito, %s" % ("à tarde" if hour < 20.0 else "à noite"), func() -> void: bot.tick(get_physics_process_delta_time()))
		bot.stop()
	# carros que viram corpos soltos, como numa batida em cadeia
	var hit := 0
	var near := traffic.cars.duplicate()
	near.sort_custom(func(a: TrafficCar, b: TrafficCar) -> bool:
		return a.position().distance_squared_to(car.global_position) < b.position().distance_squared_to(car.global_position))
	for c: TrafficCar in near.slice(0, Fleet.MAX_AWAKE):
		world.fleet.wake(c.body).start_moving(c.forward() * 9.0)
		hit += 1
	await _measure("%d carros soltos na física" % hit)
	get_tree().quit(0)


func _measure(label: String, act: Callable = Callable()) -> void:
	var cost: Dictionary = await FrameCost.measure(get_tree(), FRAMES, act)
	print("[bench] %-32s quadro %.2f ms, pior %.1f ms · %d NPCs, %d figurantes, %d carros no trânsito" % [label, cost.medio, cost.pior,
		police.crowd.active.size() + police.crowd.routine_count(), police.crowd.far.count, session.traffic.cars.size()])
