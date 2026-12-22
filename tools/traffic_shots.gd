extends "res://tools/shot_stage.gd"
## Fotos do trânsito (validação visual): avenidas e ruas com carros, semáforos, gente atravessando, sirene e
## batida.
##   xvfb-run godot --fixed-fps 20 --path . res://tools/traffic_shots.tscn -- <pasta> ruas sinal travessia ...
## HORA e CLIMA (variáveis de ambiente) mudam a cena.

var traffic: Traffic


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_open_dir(args)
	await _start_shift(float(OS.get_environment("HORA")) if OS.has_environment("HORA") else 17.0)
	if OS.has_environment("CLIMA"):
		world.weather.set_weather(OS.get_environment("CLIMA"), 0.0)
	traffic = session.traffic
	for a in args.slice(1):
		await call("_" + a)
	get_tree().quit(0)


## Leva o jogador e a câmera a um lugar e deixa o trânsito rodar `warm` segundos.
func _place(at: Vector3, from: Vector3, to: Vector3, fov: float = 55.0, warm: float = 8.0) -> void:
	world.streamer.ensure_loaded(at)
	player.teleport(at, CityLayout.yaw_from_dir(to - at))
	session.camera_rig.set_shot(from, to, 0.0, true, fov)
	await _seconds(0.3)
	_run(warm)
	await _seconds(0.6)


## Adianta o trânsito sem desenhar.
func _run(seconds: float) -> void:
	for i in int(seconds * 60.0):
		traffic.advance(1.0 / 60.0, world.time_of_day.hour)


func _ruas() -> void:
	var i := 0
	for v: Array in [
		[Vector3(-250, 0.2, -139.5), Vector3(-262, 4.6, -146), Vector3(-215, 0.6, -152), 58.0],
		[Vector3(-178, 0.2, 20.2), Vector3(-196, 3.6, 25.0), Vector3(-150, 0.8, 26.5), 60.0],
		[Vector3(-330, 0.2, -384), Vector3(-344, 4.8, -393), Vector3(-300, 0.6, -403), 60.0],
		[Vector3(-160, 0.2, 226), Vector3(-176, 4.5, 216), Vector3(-130, 0.6, 207), 60.0],
	]:
		i += 1
		await _place(v[0], v[1], v[2], v[3])
		await _shot("rua_%d" % i)


## O semáforo de perto, nas três fases, e o cruzamento visto por quem dirige.
func _sinal() -> void:
	var j: RoadNetwork.Junction = traffic.net.junctions.filter(func(x: RoadNetwork.Junction) -> bool: return x.lights)[0]
	for x: RoadNetwork.Junction in traffic.net.junctions:
		if x.lights and x.center.distance_to(Vector3(-245, 0, -150)) < j.center.distance_to(Vector3(-245, 0, -150)):
			j = x
	var c := j.center
	var into: RoadNetwork.Lane = j.into.filter(func(l: RoadNetwork.Lane) -> bool: return l.group == 0)[0]
	var d: Vector3 = into.dir
	var right := Vector3(-d.z, 0, d.x)
	await _place(c - d * 24.0 + right * 9.0 + Vector3(0, 0.2, 0), into.at(into.length) - d * 13.0 + Vector3(0, 1.5, 0), c + d * 14.0 + Vector3(0, 2.2, 0), 58.0, 4.0)
	for k: Array in [["vermelho", SignalPlan.Aspect.RED], ["amarelo", SignalPlan.Aspect.YELLOW], ["verde", SignalPlan.Aspect.GREEN]]:
		var guard := 0
		while traffic.plan.aspect(j, 0) != k[1] and guard < 4000:
			_run(1.0 / 60.0)
			guard += 1
		_run(1.2 if k[1] != SignalPlan.Aspect.RED else 9.0)
		await _seconds(0.3)
		await _shot("sinal_" + String(k[0]))


## Gente na faixa e carros parados esperando.
func _travessia() -> void:
	var best: Crosswalks.Walk = null
	for w in traffic.crosswalks.walks:
		if traffic.obeys_signal(w) and w.length > 12.0 and (best == null or Vector3(w.rect.get_center().x, 0, w.rect.get_center().y).distance_to(Vector3(-245, 0, -150)) \
				< Vector3(best.rect.get_center().x, 0, best.rect.get_center().y).distance_to(Vector3(-245, 0, -150))):
			best = w
	var c := Vector3(best.rect.get_center().x, 0.0, best.rect.get_center().y)
	var out := (Vector3(0, 0, 1) if best.along_z else Vector3(1, 0, 0)) * (best.length * 0.5 + 1.4)
	var side := (Vector3(1, 0, 0) if best.along_z else Vector3(0, 0, 1))
	await _place(c - out * 1.4 + side * 6.0 + Vector3(0, 0.2, 0), c - out * 0.72 + side * 8.0 + Vector3(0, 2.6, 0), c + out * 0.1 + Vector3(0, 0.8, 0), 66.0, 2.0)
	var people: Array[NPC] = []
	for i in 6:
		var n := session.crowd.borrow(session.crowd.appearance_of_row(i * 7), "centro")
		var s := -1.0 if i % 2 == 0 else 1.0
		var off := side * (i - 2.5) * 0.7
		n.place(c + out * s + off + Vector3(0, 0.16, 0), 0.0, false)
		var edge := (best.length * 0.5 + 0.2) / out.length()
		n.walk_path(PackedVector3Array([c + out * s * edge + off, c - out * s * edge + off, c - out * s * 1.4 + off + Vector3(0, 0.16, 0)]), false, 1.3)
		people.append(n)
	await _seconds(1.0)
	await _shot("travessia_1_espera")
	await _until(func() -> bool: return people.all(func(n: NPC) -> bool: return n.is_crossing()), 60.0)
	await _seconds(1.6)
	await _shot("travessia_2_vai")
