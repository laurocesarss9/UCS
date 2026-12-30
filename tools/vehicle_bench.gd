extends Node3D
## Pista de provas (ferramenta): mede cada modelo de veículo num terreno plano, sem o resto do jogo.
##   godot --headless --fixed-fps 60 --path . res://tools/vehicle_bench.tscn -- [conferir] [modelo...]
## Mostra arrancada, velocidade máxima, frenagem, raio de curva, freio de mão, meio-fio, ladeira e batida (no muro e num
## sedã parado). Com `conferir`, só arranca e freia, e reprova o modelo que saiu do que a ficha dele promete ("tested", em
## modelos.json: o que a tela da garagem mostra e o alvo das outras engines).

const SLACK := 0.1               # quanto a medida pode sair da ficha

var car: Vehicle
var driver := Node3D.new()
var got: Dictionary = {}         # o que foi medido, com os nomes da ficha
var checks := 0
var failures := 0


func _ready() -> void:
	add_child(driver)
	_ground()
	var ids := OS.get_cmdline_user_args()
	var only_card := "conferir" in ids
	if only_card:
		ids.remove_at(ids.find("conferir"))
	for id: String in (ids if not ids.is_empty() else PackedStringArray(VehicleCatalog.models().keys())):
		if only_card:
			await _check_card(id)
		else:
			await _measure(id)
	VehicleCatalog.clear_cache()
	if only_card:
		print("[pista] %d verificações, %d falhas" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)


func _check_card(id: String) -> void:
	await _bring(id)
	await _sprint()
	await _brakes()
	var card: Dictionary = car.model.get("tested", {})
	for what: String in ["to_50", "to_100", "top", "stop_50"]:
		checks += 1
		if not got.has(what) and not card.has(what):
			continue                       # o ônibus não chega a 100
		if absf(float(got.get(what, INF)) - float(card.get(what, 0.0))) > SLACK * float(card.get(what, 0.0)):
			failures += 1
			print("  FALHA: %s: '%s' na ficha é %s; na pista deu %s" % [id, what, card.get(what, "—"), got.get(what, "—")])
	await _take_away()


func _slab(at: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	b.add_child(cs)
	b.transform = Transform3D(basis, at)
	add_child(b)
	return b


func _ground() -> void:
	_slab(Vector3(0, -0.5, 0), Vector3(8000, 1, 8000))
	_slab(Vector3(500, 0.08, 0), Vector3(20, 0.16, 400))                                # calçada
	_slab(Vector3(700, 1.0, -60), Vector3(30, 4, 1))                                     # muro
	_slab(Vector3(900, 0, 0), Vector3(20, 1, 120), Basis(Vector3.RIGHT, deg_to_rad(12)))  # ladeira de 12°


func _bring(id: String) -> void:
	got = {}
	car = Vehicle.create(id)
	car.setup({"kind": id, "pos": Vector3.ZERO, "yaw": 0.0})
	add_child(car)


func _take_away() -> void:
	car.queue_free()
	await get_tree().physics_frame


func _measure(id: String) -> void:
	await _bring(id)
	print("\n== %s (%s) — %.0f kg, %.2f × %.2f × %.2f m" % [id, car.model.name, car.mass, car.dims.x, car.dims.y, car.dims.z])
	await _settle()
	await _sprint()
	await _brakes()
	for v: float in [6.0, 11.0, 17.0, 25.0]:
		await _circle(v)
	await _swerve(22.0)
	await _handbrake()
	await _curb(8.0, 25.0)
	await _curb(11.0, 90.0)
	await _slope()
	await _drop()
	await _crash(8.0)
	await _crash(16.0)
	await _ram(14.0)
	await _take_away()


func _start(at: Vector3, yaw: float, speed: float) -> void:
	car.accel = 0.0
	car.steer_input = 0.0
	car.handbrake = false
	car.repair()
	car.release()
	car.driver = driver
	car.hands = true
	car.place(at, yaw)
	car.set_engine(true)
	await _wait(0.2)
	var f := -car.global_transform.basis.z
	car.start_moving(f * speed)
	car._before = car.linear_velocity
	for w in car.wheels:
		w.turning = speed


func _wait(s: float) -> void:
	for i in int(s * 60.0):
		await get_tree().physics_frame


func _settle() -> void:
	await _start(Vector3.ZERO, 0.0, 0.0)
	await _wait(2.0)
	print("repouso: y %.3f m, molas %s, inclinação %.2f°, deriva %.4f m/s" % [car.global_position.y,
		car.wheels.map(func(w: WheelSim) -> String: return "%.3f" % w.compression), rad_to_deg(acos(car.global_basis.y.y)), car.linear_velocity.length()])


func _sprint() -> void:
	await _start(Vector3.ZERO, 0.0, 0.0)
	car.accel = 1.0
	var t := 0.0
	var marks := {}
	var gears := ""
	var last := 1
	while t < 45.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		for k: float in [50.0, 100.0]:
			if car.speed * 3.6 >= k and not marks.has(k):
				marks[k] = t
		if car.engine.gear != last:
			last = car.engine.gear
			gears += " %d@%.0f" % [last, car.speed * 3.6]
	print("0–50 em %.1f s, 0–100 em %.1f s, máxima %.0f km/h, desvio %.2f m, marchas%s" % [marks.get(50.0, INF), marks.get(100.0, INF),
		car.speed * 3.6, car.global_position.x, gears])
	got.top = car.speed * 3.6
	for k: float in marks:
		got["to_%d" % int(k)] = marks[k]


func _brakes() -> void:
	for v: float in [14.0, 27.8]:
		await _start(Vector3.ZERO, 0.0, v)
		await _wait(0.3)
		var from := car.global_position
		car.accel = -1.0
		var t := 0.0
		while car.speed > 0.4 and t < 12.0:
			await get_tree().physics_frame
			t += 1.0 / 60.0
		print("freia de %.0f km/h em %.1f m (%.1f s), torto %.2f m" % [v * 3.6, from.distance_to(car.global_position), t, absf(car.global_position.x - from.x)])
		got["stop_%d" % roundi(v * 3.6)] = from.distance_to(car.global_position)


func _circle(v: float) -> void:
	await _start(Vector3.ZERO, 0.0, v)
	car.steer_input = 1.0
	var pts: Array[Vector3] = []
	var speeds := 0.0
	var tilt := 0.0
	for i in 300:
		car.accel = clampf((v - car.speed) * 0.5, -0.3, 1.0)
		await get_tree().physics_frame
		if i >= 120:
			pts.append(car.global_position)
			speeds += car.speed
			tilt = maxf(tilt, absf(asin(clampf((car.global_basis * car.tilt().basis).x.y, -1, 1))))
	var turn := 0.0
	var way := 0.0
	for i in range(1, pts.size() - 1):
		var a := pts[i] - pts[i - 1]
		var b := pts[i + 1] - pts[i]
		turn += absf(a.signed_angle_to(b, Vector3.UP))
		way += b.length()
	print("curva a %.0f km/h: raio %.1f m, mantém %.0f km/h, inclina %.1f°, desliza %.2f" % [v * 3.6, way / maxf(turn, 0.001), speeds / pts.size() * 3.6,
		rad_to_deg(tilt), car.slip])


func _swerve(v: float) -> void:
	await _start(Vector3.ZERO, 0.0, v)
	car.accel = 0.4
	var widest := 0.0
	var yaw_most := 0.0
	for k: float in [1.0, -1.0, 1.0, -1.0]:
		car.steer_input = k
		for i in 42:
			await get_tree().physics_frame
			yaw_most = maxf(yaw_most, absf(car.angular_velocity.y))
			var local := car.global_basis.inverse() * car.linear_velocity
			widest = maxf(widest, absf(atan2(local.x, -local.z)))
	car.steer_input = 0.0
	await _wait(1.5)
	print("desvio a %.0f km/h: escorrega %.0f°, giro %.1f rad/s, sai a %.0f km/h, em pé %s" % [v * 3.6, rad_to_deg(widest), yaw_most, car.speed * 3.6,
		car.global_basis.y.y > 0.9])


func _handbrake() -> void:
	await _start(Vector3.ZERO, 0.0, 15.0)
	car.steer_input = 1.0
	car.handbrake = true
	var before := car.rotation.y
	var turned := 0.0
	var most := 0.0
	for i in 110:
		await get_tree().physics_frame
		turned += angle_difference(before, car.rotation.y)
		before = car.rotation.y
		most = maxf(most, car.slip)
	print("freio de mão a 54 km/h: girou %.0f°, sobra %.0f km/h, desliza %.2f" % [rad_to_deg(turned), car.linear_velocity.length() * 3.6, most])


func _curb(v: float, angle: float) -> void:
	var dir := Vector3(sin(deg_to_rad(angle)), 0, -cos(deg_to_rad(angle)))
	await _start(Vector3(490, 0, 0) - dir * 14.0, CityLayout.yaw_from_dir(dir), v)
	car.accel = 0.4
	var crash := [0.0]
	var note := func(s: float, _p: Vector3, _o: Node) -> void: crash[0] = maxf(crash[0], s)
	car.crashed.connect(note)
	var high := 0.0
	var slow := v
	for i in 150:
		await get_tree().physics_frame
		high = maxf(high, car.global_position.y)
		slow = minf(slow, car.speed)
	car.crashed.disconnect(note)
	print("meio-fio a %.0f km/h e %.0f°: subiu a %.2f m, mínimo %.0f km/h, batida %.1f, em pé %s" % [v * 3.6, angle, high, slow * 3.6, crash[0], car.global_basis.y.y > 0.9])


func _slope() -> void:
	# parado na ladeira, sem ninguém pisar: não escorrega
	var up := Basis(Vector3.RIGHT, deg_to_rad(12))
	await _start(Vector3(900, 0.55, 0), 0.0, 0.0)
	car.global_transform = Transform3D(up, Vector3(900, 0, 0) + up.y * 0.56)
	car.reset_physics_interpolation()
	await _wait(1.0)
	var at := car.global_position
	await _wait(4.0)
	var crept := car.global_position.distance_to(at)
	car.accel = 1.0
	await _wait(3.0)
	print("ladeira de 12°: escorregou %.3f m em 4 s; acelerando sobe a %.0f km/h" % [crept, car.speed * 3.6])


func _drop() -> void:
	await _start(Vector3(0, 0, 0), 0.0, 0.0)
	car.global_position.y = 1.2
	car.reset_physics_interpolation()
	var low := 9.0
	for i in 150:
		await get_tree().physics_frame
		low = minf(low, car.global_position.y)
	print("queda de 1,2 m: afunda até %.3f, para em %.3f, inteiro %.0f%%" % [low, car.global_position.y, car.condition])


## Na traseira de um sedã parado: o mais pesado perde menos e empurra o outro para mais longe.
func _ram(v: float) -> void:
	var at := Vector3(700, 0, 60)
	var other := Vehicle.create("sedan")
	other.setup({"kind": "sedan", "pos": at, "yaw": 0.0})
	add_child(other)
	await _start(at + Vector3(0, 0, 20), 0.0, v)
	await _wait(0.8)
	other.release()               # na rua, é a frota que solta o carro parado que vai levar a batida
	await _wait(5.0)
	print("sedã parado, a %.0f km/h: estado %.0f%%; o outro, %.0f%%, vai a %.1f m" % [v * 3.6, car.condition, other.condition, other.global_position.distance_to(at)])
	other.queue_free()
	await get_tree().physics_frame


func _crash(v: float) -> void:
	await _start(Vector3(700, 0, -30), 0.0, v)
	car.accel = 0.0
	var crash := [0.0]
	var note := func(s: float, _p: Vector3, _o: Node) -> void: crash[0] = maxf(crash[0], s)
	car.crashed.connect(note)
	await _wait(5.0)
	car.crashed.disconnect(note)
	print("muro a %.0f km/h: batida %.1f, estado %.0f%%, amassados %d, recuou até %.1f m, em pé %s" % [v * 3.6, crash[0], car.condition, car.visual.dent_count(),
		car.global_position.z + 60.0 - 0.5 - car.dims.z * 0.5, car.global_basis.y.y > 0.9])
