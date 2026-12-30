class_name Vehicle
extends RigidBody3D
## Veículo do jogo: corpo físico com quatro rodas próprias (WheelSim), motor e câmbio (Drivetrain), visual
## (VehicleVisual), sirene e avarias. Quem dirige só mexe em `accel`, `steer_input` e `handbrake`: o jogador
## (Driving), o robô de testes ou a IA.
##
## Estacionado ele fica congelado (não custa física) e continua sendo obstáculo. `release()` solta.

signal dunked()                       # caiu na água funda
signal crashed(strength: float, point: Vector3, other: Node)
signal condition_changed(condition: float)
signal siren_changed(mode: int)

enum Siren { OFF, LIGHTS, SOUND }
## Luzes acesas (os mesmos bits do sombreador, vehicle.gdshaderinc).
enum Light { HEAD = 1, STOP = 2, LEFT = 4, RIGHT = 8, REVERSE = 16, SIREN = 32, ON = 64 }

const LAYER := 8
const TRAFFIC := 64                   # carros do trânsito andando: colidem, mas não empurram a câmera
const MASK := 1 | 8 | 32 | TRAFFIC    # cenário, veículos e objetos. Gente não: quem desvia é a multidão
const REAR_RIGHT := 2                 # assentos do banco de trás
const REAR_LEFT := 3
const LINING := 0.045                 # da chapa do teto até onde a cabeça pode chegar (m)
const MAX_STEER := deg_to_rad(35.0)
const UNDER_WATER := 0.55             # rodas a esta profundidade na água funda: caiu nela (m)...
const SINK := 1.3                     # ... e volta para terra depois deste tempo (s)
const DUNKED := 34.0                  # o que o mergulho estraga
const HUNG := 5.0                     # parado com um eixo no ar (a frente para fora do cais): não sai dali sozinho (s)
const VOID_Y := -12.0
const MAX_CONDITION := 100.0
const CRASH_MIN := 2.4                # variação de velocidade num instante que já conta como batida (m/s)
const LEAN := 0.1                     # 0 deita como um carro de verdade; 1 não deita
const SWAY := 0.0056                  # levado pela faixa: quanto a carroceria deita por m/s² (rad)
const TIPPING := 10.0                 # e a força que mais sente (m/s²)
const SQUEAL := Vector2(6.0, 9.5)     # a partir de quanto o pneu canta, e quando já canta tudo
const SURFACES := {
	"asfalto": {"grip": 1.0, "drag": 0.0}, "calcada": {"grip": 0.95, "drag": 0.0},
	"terra": {"grip": 0.68, "drag": 0.35}, "areia": {"grip": 0.55, "drag": 1.6},
}

var vehicle_id := ""
var kind := "sedan"
var model: Dictionary = {}
var dims := Vector3(1.8, 1.4, 4.5)
var color := Color.WHITE
var plate := 0
var locked := ""                      # motivo para não deixar dirigir agora (vazio = liberado)
var drivable := false                 # pode ser dirigido pelo jogador

var accel := 0.0                      # −1 a 1: para trás ou para a frente (contrário ao movimento, freia)
var steer_input := 0.0                # −1 (esquerda) a 1 (direita)
var handbrake := false
var driver: Node3D                    # quem está ao volante
var hands := false                    # ou um motorista da malha, que não largou o volante (Wheelman)
var engine_on := false
var siren := Siren.OFF
var headlights := false
var indicator := 0                    # −1 esquerda, 1 direita, 2 alerta
var condition := MAX_CONDITION        # 0 = não anda mais
var least := 0.0                      # menos que isto não fica (viatura em serviço: amassa, mas não quebra)
var brake_light := false              # quem leva o carro por roteiro acende o freio
var dead_lamp := false                # a lanterna esquerda queimou
var dirt := 0.35:                     # poeira na lataria (0 = acabou de ser lavado, 1 = coberta)
	set(v):
		dirt = v
		visual.set_dirt(v)
var manned := false:                  # há gente dentro sem personagem próprio (motorista do trânsito, passageiros)
	set(v):
		manned = v
		refresh_lights()

var mover: RoadMover                  # como a rua vê este carro (pedestres, motoristas)
var led := false:                     # anda pela faixa: quem se anuncia à rua é o motorista (TrafficCar)
	set(v):
		led = v
		_announce()
var visual: VehicleVisual
var audio: VehicleAudio
var engine: Drivetrain
var wheels: Array[WheelSim] = []
var speed := 0.0                      # m/s para a frente (negativo = de ré)
var surface := "asfalto"
var slip := 0.0                       # maior derrapagem entre as rodas (som, marcas)
var airborne := 0.0                   # segundos sem nenhuma roda no chão
var firm := Transform3D.IDENTITY      # último lugar bom (volta para cá se cair do mapa ou capotar)
var sunk := 0.0                       # segundos afundando na água

static var loose: Array[Vehicle] = []  # os que estão soltos na física (a frota se prepara para eles)
static var lit: Array[Vehicle] = []    # os que estão de farol aceso (FleetLights desenha o facho no chão)

var _car: Dictionary = {}
var _query := PhysicsShapeQueryParameters3D.new()
var _steer := 0.0
var _wheelbase := 2.6
var _rolling := 6.0                   # resistência de cada roda ao rolar (N por m/s)
var _before := Vector3.ZERO           # velocidade esperada no próximo passo, para medir batidas
var _wet := 0.0                       # quanto o chão está molhado onde ele está
var _surface_t := 0.0
var _firm_t := 0.0
var _firm_before := Transform3D.IDENTITY      # o lugar bom de antes desse: mais longe da borda de onde caiu
var _flipped := 0.0
var _hung := 0.0
var _still := 0.0
var _pull := Vector2.ZERO             # o que a curva e o pedal fazem na carroceria (follow_road)


# ------------------------------------------------------------------ montagem

## O veículo deste modelo, carro ou moto. Falta chamar setup().
static func create(p_kind: String) -> Vehicle:
	return Motorcycle.new() if VehicleCatalog.is_moto(p_kind) else Vehicle.new()


## `car`: {id, kind, pos, yaw, color, seed, hidden, drive}, como em CityLayout.cars.
func setup(car: Dictionary) -> void:
	_car = car
	vehicle_id = String(car.get("id", ""))
	name = vehicle_id if vehicle_id != "" else "Veiculo"
	kind = String(car.get("kind", "sedan"))
	model = VehicleCatalog.model(kind)
	drivable = bool(car.get("drive", false))
	color = car.get("color", Color.WHITE)
	plate = int(car.get("plate", hash(vehicle_id if vehicle_id != "" else str(car.get("pos", Vector3.ZERO))) % VehicleCatalog.PLATES))
	var mech: Dictionary = model.mechanics
	mass = float(mech.mass)
	collision_layer = LAYER
	collision_mask = MASK
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.12
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.25
	physics_material_override.bounce = 0.05
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	var kit := VehicleCatalog.kit(kind, VehicleCatalog.Detail.HERO)
	dims = kit.dims
	for shape: Shape3D in VehicleCatalog.hull_shapes(kind):
		var cs := CollisionShape3D.new()
		cs.shape = shape
		add_child(cs)
	_setup_wheels(kit, mech)
	engine = Drivetrain.new(mech, float(kit.wheel_r))
	visual = _new_visual()
	add_child(visual)
	visual.setup(self, kit)
	audio = VehicleAudio.new()
	add_child(audio)
	audio.setup(self)
	mover = RoadMover.new(self, Vector2(dims.x, dims.z) * 0.5)
	position = car.get("pos", Vector3.ZERO)
	rotation = Vector3(0, float(car.get("yaw", 0.0)), 0)
	park()


func _new_visual() -> VehicleVisual:
	return VehicleVisual.new()


## Onde ficam as quatro rodas da simulação: as da frente (esquerda, direita) e as de trás.
func _hubs(kit: Dictionary) -> PackedVector3Array:
	return kit.hubs


## Rodas que deixam marca no chão, da frente para trás.
func tracks() -> PackedInt32Array:
	return PackedInt32Array([0, 1, 2, 3])


## Metal arrastando no chão: a que velocidade (m/s).
func scraping() -> float:
	return 0.0


## De onde sai o vapor de um motor ferido.
func engine_spot() -> Vector3:
	return Vector3(0, 0.95, -dims.z * 0.5 + 0.5)


func _setup_wheels(kit: Dictionary, mech: Dictionary) -> void:
	var hubs := _hubs(kit)
	_wheelbase = absf(hubs[2].z - hubs[0].z)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.46 + dims.y * 0.06, (hubs[0].z + hubs[2].z) * 0.5 - _wheelbase * 0.03)
	inertia = Vector3(mass * (dims.z * dims.z + 1.0) / 12.0, mass * (dims.z * dims.z + dims.x * dims.x) / 12.0,
		mass * (dims.x * dims.x + 1.2) / 12.0)
	var g := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	var drive := String(mech.drive)
	for i in hubs.size():
		var w := WheelSim.new()
		w.at = hubs[i]
		w.radius = float(kit.wheel_r)
		w.front = i < 2
		w.driven = drive == "4x4" or (drive == "front") == w.front
		# cada eixo segura a sua parte do peso: em repouso o carro fica na altura da malha
		var other := hubs[2].z if w.front else hubs[0].z
		w.rest_load = mass * g * absf(other - center_of_mass.z) / _wheelbase * 0.5
		w.stiffness = w.rest_load * 12.8
		w.damping = 2.0 * 0.42 * sqrt(w.stiffness * mass * 0.25)
		wheels.append(w)
	var tread := CylinderShape3D.new()
	tread.radius = float(kit.wheel_r)
	tread.height = float(model.form.wheel[1]) * 0.7
	_query.shape = tread
	_query.collision_mask = 1 | 32
	_query.margin = 0.0
	_query.exclude = [get_rid()]


# ------------------------------------------------------------------ estados

## Em cena ou fora dela (uma viatura que só existe durante a missão).
func set_present(on: bool) -> void:
	visible = on
	collision_layer = LAYER if on else 0
	_announce()
	if not on:
		set_siren_mode(Siren.OFF)
		park()


## Parado e congelado: vira obstáculo, sem custo de física.
func park() -> void:
	accel = 0.0
	steer_input = 0.0
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	freeze = true
	speed = 0.0
	slip = 0.0
	_pull = Vector2.ZERO
	loose.erase(self)
	set_physics_process(false)
	visual.settle()
	_announce()


## Solta para a física. `rolling`: com alguém ao volante (senão, para sozinho e volta a congelar).
func release() -> void:
	if not freeze:
		return
	freeze = false
	brake_light = false
	_before = Vector3.ZERO
	_still = 0.0
	firm = global_transform
	_firm_before = firm
	if not loose.has(self):
		loose.append(self)
	set_physics_process(true)


## Quanto o que se vê está deitado em relação ao corpo físico (só a moto deita). Vale para quem vai nele e para a câmera.
func tilt() -> Transform3D:
	return Transform3D.IDENTITY


## Já solto e andando (um carro do trânsito que virou Vehicle).
func start_moving(v: Vector3) -> void:
	linear_velocity = v
	_before = v
	for w in wheels:
		w.turning = v.dot(-global_transform.basis.z)


func is_parked() -> bool:
	return freeze


## Alguém comanda este carro agora?
func is_driven() -> bool:
	return driver != null or hands


## Quem responde pelo que este veículo atingir agora (nulo: ninguém).
func blame() -> Node3D:
	return driver


func _enter_tree() -> void:
	_announce.call_deferred()


func _exit_tree() -> void:
	loose.erase(self)
	lit.erase(self)
	mover.hide()


## Diz à rua onde está (ou que não está mais).
func _announce() -> void:
	if visible and is_inside_tree() and not led:
		_mark()
		mover.show()
	else:
		mover.hide()


func _mark() -> void:
	var half := footprint_half()
	mover.half = Vector2(half.x, half.z)
	mover.put(footprint(), speed, curvature())


## O chão que ocupa, visto de cima: onde fica o meio dele e para onde aponta...
func footprint() -> Transform3D:
	return global_transform


## ... e as meias medidas.
func footprint_half() -> Vector3:
	return dims * 0.5


## Curvatura do caminho, 1/m (positiva: para a direita).
func curvature() -> float:
	if absf(speed) > 2.5 and not freeze:
		return -angular_velocity.y / speed
	return -tan(_steer) / _wheelbase


func set_engine(on: bool) -> void:
	if on and condition <= 0.0:
		return
	if on == engine_on:
		return
	engine_on = on
	if on:
		engine.rpm = Drivetrain.IDLE
	else:
		engine.stop()
	audio.on_engine(on)
	refresh_lights()


## Coloca o carro num lugar, em pé e parado.
func place(at: Vector3, yaw: float) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_before = Vector3.ZERO
	firm = global_transform
	_firm_before = firm
	reset_physics_interpolation()
	_announce()


## Levado pela faixa (viatura em serviço, carro do trânsito que já bateu, quem foge): sem física própria, as rodas giram
## pelo deslocamento e esterçam conforme a curva; a carroceria deita, e o pneu canta se a curva for forte demais.
func follow_road(xf: Transform3D, distance: float, steer: float) -> void:
	var dt := maxf(get_physics_process_delta_time(), 0.001)
	var yaw := angle_difference(atan2(global_transform.basis.z.x, global_transform.basis.z.z), atan2(xf.basis.z.x, xf.basis.z.z))
	global_transform = xf
	var was := speed
	speed = distance / dt
	engine.coast(speed)
	var pull := Vector2(speed * yaw / dt, (speed - was) / dt).limit_length(TIPPING)      # para a esquerda e para a frente (m/s²)
	_pull = _pull.lerp(pull, 1.0 - exp(-7.0 * dt))
	slip = smoothstep(SQUEAL.x, SQUEAL.y, _pull.length())
	for w in wheels:
		w.grounded = true
		w.slip = slip
		w.contact = xf * (w.at - Vector3(0, w.radius, 0))
		w.normal = Vector3.UP
	visual.roll(distance, steer, _pull * SWAY)


## Abre e fecha a porta de um assento (quem entra ou sai sem cena própria). `left`: lado, no banco de trás.
func swing_door(i: int, left: bool = false, seconds: float = 0.9) -> void:
	if is_tall():
		visual.open_leaves(true)
		AudioManager.play_sfx_3d("onibus_ar", door_point(0), -4.0)
		get_tree().create_timer(2.6, false).timeout.connect(func() -> void:
			if is_instance_valid(visual):
				visual.open_leaves(false))
		return
	var part := visual.door_of(i, left)
	visual.set_door(part, true)
	AudioManager.play_sfx_3d("carro_porta_abre", global_position, -6.0)
	get_tree().create_timer(seconds, false).timeout.connect(func() -> void:
		if is_instance_valid(visual):
			visual.set_door(part, false)
			AudioManager.play_sfx_3d("carro_porta", global_position, -3.0))


# ------------------------------------------------------------------ luzes e sirene

var siren_on: bool:
	get:
		return siren != Siren.OFF


func set_siren(on: bool) -> void:
	set_siren_mode(Siren.LIGHTS if on else Siren.OFF)


func set_siren_mode(mode: int) -> void:
	if mode == siren or not has_siren():
		return
	siren = mode as Siren
	# a multidão e o trânsito procuram viaturas de sirene ligada por este grupo (param, olham, abrem caminho)
	if siren != Siren.OFF:
		add_to_group("sirene")
	elif is_in_group("sirene"):
		remove_from_group("sirene")
	audio.on_siren(siren)
	refresh_lights()
	siren_changed.emit(siren)


func has_siren() -> bool:
	return String((model.get("trim", {}) as Dictionary).get("beacon", "")) in ["viatura", "ambulancia", "moto", "oculta"]


## Quem o vê sabe que é da polícia? Com a sirene escondida, só depois que as luzes acendem. Quem reage à viatura (quem
## erra, quem foge) pergunta aqui.
func is_recognized() -> bool:
	return has_siren() and (siren != Siren.OFF or String(model.trim.beacon) != "oculta")


func refresh_lights() -> void:
	var on := 0
	if engine_on:
		on |= Light.ON
		if headlights:
			on |= Light.HEAD
	if engine_on and speed < 1.0 and engine.gear < 0:
		on |= Light.REVERSE
	if engine_on and _braking():
		on |= Light.STOP
	if indicator in [-1, 2]:
		on |= Light.LEFT
	if indicator in [1, 2]:
		on |= Light.RIGHT
	if siren != Siren.OFF:
		on |= Light.SIREN
	if manned and driver == null:
		on |= FleetCar.DRIVER
	if dead_lamp:
		on |= FleetCar.DEAD_LAMP
	visual.lights = on


func _braking() -> bool:
	return brake_light or is_driven() and (handbrake or (accel < -0.05 and speed > 0.8) or (accel > 0.05 and speed < -0.8))


# ------------------------------------------------------------------ física

func _physics_process(delta: float) -> void:
	if freeze:
		return
	var xf := global_transform
	var up := xf.basis.y
	var fwd := -xf.basis.z
	var v := linear_velocity
	speed = v.dot(fwd)
	_mark()
	mover.loud = siren == Siren.SOUND or audio.is_honking()
	_check_crash(v, delta)
	_update_surface(delta)
	if _rescue(delta):
		return
	# comando: contrário ao movimento é freio
	var throttle := 0.0
	var brake := 0.0
	var back := engine.gear < 0
	if is_driven() and engine_on:
		if accel > 0.02:
			if speed < -1.0:
				brake = accel
			else:
				throttle = accel
				back = false
		elif accel < -0.02:
			if speed > 1.0:
				brake = -accel
			else:
				throttle = -accel
				back = true
	elif not is_driven():
		brake = 0.6
	if condition < 30.0:
		throttle *= lerpf(0.45, 1.0, condition / 30.0)
	_turn_wheels(delta)
	# chão embaixo de cada roda
	var space := get_world_3d().direct_space_state
	var ground := 0
	for w in wheels:
		w.probe(space, _query, xf)
		ground += int(w.grounded)
	airborne = 0.0 if ground > 0 else airborne + delta
	# barra estabilizadora: uma roda ajuda a outra do mesmo eixo
	for i: int in [0, 2]:
		var d := clampf(wheels[i].compression - wheels[i + 1].compression, -0.2, 0.2) * wheels[i].stiffness * 0.1
		wheels[i].load = d
		wheels[i + 1].load = -d
	var driven := 0
	var road_speed := 0.0
	for w in wheels:
		if w.driven:
			driven += 1
			road_speed += w.turning if w.grounded else speed
	var push := engine.step(delta, throttle, road_speed / maxi(driven, 1), back) if engine_on else 0.0
	push /= maxi(driven, 1)
	slip = 0.0
	_wet = Weather.wet_at(global_position)
	for w in wheels:
		_wheel_forces(w, xf, push if w.driven else 0.0, brake, throttle <= 0.0, delta)
		slip = maxf(slip, w.slip)
	_body_forces(xf, v, ground, delta)
	_before = v
	visual.follow(delta)
	refresh_lights()
	_rest(brake, delta)


## Esterço: fecha com a velocidade até o que o pneu aguenta, e ajuda a apontar para onde o carro vai.
func _turn_wheels(delta: float) -> void:
	var fast := absf(speed)
	var bite := atan(_wheelbase * 9.0 / maxf(fast * fast, 6.0)) + deg_to_rad(4.5)
	var limit := minf(MAX_STEER, bite)
	var want := -steer_input * limit
	if fast > 6.0 and speed > 0.0:
		# contraesterço: parte do ângulo entre o rumo e o nariz entra sozinha
		var local := global_transform.basis.inverse() * linear_velocity
		var drift := atan2(-local.x, -local.z)
		want += clampf(drift, -0.5, 0.5) * (0.75 if steer_input == 0.0 or signf(-steer_input) == signf(drift) else 0.3)
	var rate := lerpf(2.6, 1.5, clampf(fast / 35.0, 0.0, 1.0)) * (1.5 if absf(want) < absf(_steer) else 1.0)
	_steer = move_toward(_steer, clampf(want, -MAX_STEER, MAX_STEER), rate * delta)
	for w in wheels:
		w.steer = _steer if w.front else 0.0


func _wheel_forces(w: WheelSim, xf: Transform3D, push: float, brake: float, idle: bool, delta: float) -> void:
	var hub := xf * w.at
	var up := xf.basis.y
	var arm := hub - (xf * center_of_mass)
	var hub_v := linear_velocity + angular_velocity.cross(arm)
	var bar := w.load
	if not w.grounded:
		w.slip = 0.0
		w.turning = move_toward(w.turning, 0.0 if handbrake and not w.front else w.turning + signf(push) * 30.0 * delta, 40.0 * delta)
		w.spin = fposmod(w.spin - w.turning / w.radius * delta, TAU)
		return
	var load := maxf(w.spring(hub_v.dot(up)) + bar, 0.0)
	w.load = load
	apply_force(up * load, hub - global_position)
	if load <= 0.0:
		return
	# base da área de contato: para a frente e para o lado, deitada no chão
	var heading := xf.basis * (Basis(Vector3.UP, w.steer) * Vector3.FORWARD)
	var long := heading.slide(w.normal).normalized()
	var side := long.cross(w.normal)
	var v := linear_velocity + angular_velocity.cross(w.contact - xf * center_of_mass) - w.ground_velocity
	var vl := v.dot(long)
	var vs := v.dot(side)
	var grip := float(model.mechanics.grip) * float(SURFACES[surface].grip) * lerpf(1.0, 0.78, _wet)
	var share := mass * 0.25
	var weight := get_gravity() * share
	var lock := handbrake and not w.front
	if lock:
		grip *= 0.72
	elif not w.front:
		grip *= 1.06
	var most := grip * load
	# de lado: a força que zeraria o deslize, limitada pela curva do pneu
	var angle := absf(atan2(vs, absf(vl) + 1.2))
	var curve := minf(angle / 0.13, 1.0) * lerpf(1.0, 0.82, clampf((angle - 0.16) / 0.5, 0.0, 1.0))
	var fy := clampf(-vs * share / delta * 0.85 - weight.dot(side), -most * curve - 60.0, most * curve + 60.0)
	# ao comprido: motor, freio e arrasto
	var fx := push
	var hold := 0.0
	if lock:
		hold = most
	elif brake > 0.0:
		hold = brake * grip * load * (1.02 if w.front else 0.7)
	elif idle and absf(vl) < 0.8:
		hold = most * 0.7                       # parado, o câmbio segura até na ladeira
	if hold > 0.0:
		fx += clampf(-vl * share / delta - weight.dot(long), -hold, hold)
	fx -= vl * (_rolling + float(SURFACES[surface].drag) * share * 0.9)
	# círculo de atrito
	var total := Vector2(fx, fy).length()
	w.slip = move_toward(w.slip, 0.0, delta * 6.0)
	if total > most:
		if lock and Vector2(vl, vs).length() > 1.0:
			# travada, arrasta contra o movimento
			var dir := Vector2(vl, vs).normalized()
			fx = -dir.x * most
			fy = -dir.y * most * 0.8
		else:
			fx *= most / total
			fy *= most / total
		w.slip = maxf(w.slip, clampf((total / most - 1.0) * 1.4 + (0.45 if lock else 0.0), 0.0, 1.0) * clampf(Vector2(vl, vs).length() / 4.0 + absf(push) / 9000.0, 0.0, 1.0))
	if angle > 0.2:
		w.slip = maxf(w.slip, clampf((angle - 0.2) * 2.5, 0.0, 1.0) * clampf(absf(vs) / 3.0, 0.0, 1.0))
	_grab(w, up, long * fx, side * fy)
	w.turning = 0.0 if lock else vl + signf(push) * (w.slip * 6.0 if absf(push) > most else 0.0)
	w.spin = fposmod(w.spin - w.turning / w.radius * delta, TAU)


## A força do pneu, ao comprido e de lado. O ponto de aplicação sobe um pouco: a carroceria deita menos nas curvas.
func _grab(w: WheelSim, up: Vector3, along: Vector3, aside: Vector3) -> void:
	var point := w.contact + up * (center_of_mass.y * LEAN)
	apply_force(along + aside, point - global_position)


## Ar, apoio nas curvas e estabilidade.
func _body_forces(xf: Transform3D, v: Vector3, ground: int, _delta: float) -> void:
	var fast := v.length()
	apply_central_force(-v * fast * float(model.mechanics.drag))
	if ground == 0:
		# no ar, tende a cair de rodas para baixo
		var tilt := xf.basis.y.cross(Vector3.UP)
		apply_torque(tilt * mass * 2.4 - angular_velocity * mass * 0.5)
		return
	apply_central_force(-xf.basis.y * fast * fast * 0.9)
	# o giro acompanha o volante: o carro responde, mas não roda sozinho
	var yaw := angular_velocity.dot(xf.basis.y)
	var want := speed * tan(_steer) / _wheelbase
	var most := 9.0 / maxf(absf(speed), 3.0)
	want = clampf(want, -most, most)
	var help := 1.1 if handbrake else 2.6
	apply_torque(xf.basis.y * (want - yaw) * inertia.y * help * (ground / 4.0))


func _update_surface(delta: float) -> void:
	_surface_t -= delta
	if _surface_t > 0.0:
		return
	_surface_t = 0.12
	var layout: CityLayout = WorldRegistry.layout
	if layout == null:
		surface = "asfalto"
		return
	var p := global_position
	if layout.is_road(p):
		surface = "asfalto"
	elif p.z > float(layout.coast.get("calcadao_z", [220, 230])[1]) + 0.5 and p.y < 0.6:
		surface = "areia"
	elif layout.block_at(p.x, p.z).is_empty() and p.y > 0.6:
		surface = "terra"
	else:
		surface = "calcada"


## Sem ninguém ao volante e parado: congela de novo.
func _rest(brake: float, delta: float) -> void:
	if is_driven() or brake <= 0.0 or _hung > 0.0 or linear_velocity.length() > 0.12 or angular_velocity.length() > 0.08:
		_still = 0.0
		return
	_still += delta
	if _still > 0.8:
		park()


# ------------------------------------------------------------------ batidas e resgate

func _check_crash(v: Vector3, delta: float) -> void:
	var jump := v - _before
	jump.y *= 0.5
	if jump.length() < CRASH_MIN * 0.6 + delta * 9.0:
		return
	var hits := get_colliding_bodies()
	if hits.is_empty() and jump.length() < 5.0:
		return
	var strength := jump.length()
	if strength < CRASH_MIN:
		return
	var other: Node = hits[0] if not hits.is_empty() else null
	# a lataria amassa do lado de onde veio o tranco
	var push := global_transform.basis.inverse() * jump.normalized()
	push.y = 0.0
	push = push.normalized() if push.length() > 0.05 else Vector3.BACK
	var half := dims * 0.5
	var out := -push
	var k := minf(half.x / maxf(absf(out.x), 0.001), half.z / maxf(absf(out.z), 0.001))
	var point := out * k + Vector3(0, minf(dims.y * 0.42, 0.72), 0)
	visual.dent(point, push * clampf((strength - 2.0) * 0.022, 0.02, 0.2), clampf(0.35 + strength * 0.035, 0.4, 0.8))
	harm((strength - CRASH_MIN) * (strength - CRASH_MIN) * 0.22 + (strength - CRASH_MIN) * 1.1)
	audio.on_crash(strength)
	crashed.emit(strength, global_transform * point, other)


func harm(amount: float) -> void:
	condition = maxf(minf(least, condition), condition - amount)
	if condition <= 0.0 and engine_on:
		set_engine(false)
	visual.set_condition(condition / MAX_CONDITION)
	condition_changed.emit(condition)


func repair() -> void:
	condition = MAX_CONDITION
	visual.clear_dents()
	visual.set_condition(1.0)
	condition_changed.emit(condition)


## O estado em que ele estava: quanto o motor aguenta e onde está amassado (VehicleVisual.dents_to_array).
func set_wear(p_condition: float, dents: Array) -> void:
	condition = p_condition
	visual.dents_from_array(dents)
	visual.set_condition(condition / MAX_CONDITION)


## Capotou, ficou pendurado, afundou ou saiu do mapa: volta em pé para o último lugar bom.
func _rescue(delta: float) -> bool:
	var up := global_transform.basis.y.y
	_firm_t -= delta
	if _firm_t <= 0.0 and up > 0.9 and wheels.all(func(w: WheelSim) -> bool: return w.grounded):
		_firm_t = 0.6
		_firm_before = firm
		firm = global_transform
	_flipped = _flipped + delta if up < 0.45 and linear_velocity.length() < 1.5 else 0.0
	var off := not (wheels[0].grounded or wheels[1].grounded) or not (wheels[2].grounded or wheels[3].grounded)
	_hung = _hung + delta if off and linear_velocity.length() < 0.6 else 0.0
	_sink(delta)
	if global_position.y > VOID_Y and _flipped < 1.8 and _hung < HUNG and sunk < SINK:
		return false
	var back := _firm_before if sunk > 0.0 else firm
	var fwd := -back.basis.z
	place(back.origin + Vector3(0, 0.15, 0), CityLayout.yaw_from_dir(Vector3(fwd.x, 0, fwd.z)))
	_flipped = 0.0
	_hung = 0.0
	if sunk > 0.0:
		sunk = 0.0
		harm(DUNKED)
		set_engine(is_driven() and condition > 0.0)
	return true


## Na água funda, desce devagar até ser tirado dela.
func _sink(delta: float) -> void:
	var layout: CityLayout = WorldRegistry.layout
	if layout == null or not layout.is_under(global_position, UNDER_WATER):
		return
	if sunk == 0.0:
		Splash.burst(get_parent(), Vector3(global_position.x, layout.water_level, global_position.z), 2.2)
		set_engine(false)
		dunked.emit()
	sunk += delta
	linear_velocity = linear_velocity.move_toward(Vector3.DOWN, delta * 24.0)
	angular_velocity = angular_velocity.move_toward(Vector3.ZERO, delta * 5.0)


# ------------------------------------------------------------------ entrar e sair

## Carroceria de ônibus: portas de folhas na lateral direita.
func is_tall() -> bool:
	return (model.form as Dictionary).has("tall")


## Lugar do assento (quadril de quem senta) e lado da porta: 0 motorista, 1 carona, e as pontas do banco de trás.
func seat(i: int) -> Vector3:
	var s: Array = (model.cabin.seats as Array)[mini(i, (model.cabin.seats as Array).size() - 1)]
	if i >= REAR_RIGHT and s.size() > 3:          # [x, y, z, largura]: um banco inteiriço
		return Vector3(float(s[3]) * (0.27 if i == REAR_RIGHT else -0.27), s[1], s[2])
	return Vector3(s[0], s[1], s[2])


## Do quadril de quem senta no banco `i` até o forro do teto, por cima da cabeça (m).
func headroom(i: int) -> float:
	var s := seat(i)
	return VehicleCatalog.roof_over(kind, s.x, s.z + 0.16) - LINING - s.y


## Tem banco de trás, com portas?
func has_rear() -> bool:
	return (model.cabin.seats as Array).size() > REAR_RIGHT and not is_tall()


## Ponto no chão ao lado da porta do assento.
func door_point(i: int) -> Vector3:
	return global_transform * _door_local(i)


func _door_local(i: int) -> Vector3:
	if is_tall():                         # ônibus: todos descem pela porta da frente, do lado da calçada
		var g: Array = model.form.tall.gates[0]
		return Vector3(dims.x * 0.5 + 0.48, 0.0, (float(g[0]) + float(g[1])) * 0.5)
	var s := seat(i)
	return Vector3((-1.0 if s.x <= 0.0 else 1.0) * (dims.x * 0.5 + 0.48), 0.0, s.z - 0.12)


## O meio do vão das portas de trás (z): da coluna até a caixa da roda. O banco, e quem espera fora da folha aberta,
## ficam mais para trás.
func rear_gap() -> float:
	var f: Dictionary = model.form
	return (float(f.doors[1]) + minf(float(f.doors[2]), float(f.axles[1]) - float(f.arch))) * 0.5


## Onde quem desce do banco `i` pode ficar em pé: do lado da porta, do outro lado, atrás ou na frente.
func exit_spot(i: int = 0) -> Vector3:
	var half := dims * 0.5
	var spots := [_door_local(0), _door_local(1), Vector3(-half.x - 0.5, 0, half.z * 0.6), Vector3(half.x + 0.5, 0, half.z * 0.6),
		Vector3(0, 0, half.z + 0.6), Vector3(0, 0, -half.z - 0.6)]
	if i == 1:                                  # o carona deixa a porta do motorista para o fim: é por lá que ele desce
		spots = [spots[1], spots[3], spots[4], spots[5], spots[2], spots[0]]
	elif i >= REAR_RIGHT:
		var side := 1.0 if i == REAR_RIGHT else -1.0
		spots = [_door_local(i), Vector3(side * (half.x + 0.95), 0, _door_local(i).z), Vector3(side * (half.x + 0.5), 0, half.z * 0.75), spots[4],
			_door_local(REAR_LEFT if i == REAR_RIGHT else REAR_RIGHT)]
	var body := CapsuleShape3D.new()
	body.radius = 0.28
	body.height = 1.5
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = body
	q.collision_mask = MASK
	q.exclude = [get_rid()]
	var space := get_world_3d().direct_space_state
	for at: Vector3 in spots:
		var p := global_transform * at
		var ray := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.0, 0), p - Vector3(0, 1.6, 0), 1 | 32)
		ray.exclude = [get_rid()]
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or (hit.normal as Vector3).y < 0.6:
			continue
		p = hit.position
		q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 1.05, 0))
		if space.intersect_shape(q, 1).is_empty():
			# nada entre o banco e o lugar (um muro fino, por exemplo)
			var way := PhysicsRayQueryParameters3D.create(global_transform * Vector3(0, 0.9, at.z * 0.5), p + Vector3(0, 0.9, 0), 1)
			if space.intersect_ray(way).is_empty():
				return p
	return global_transform * Vector3(0, dims.y + 0.05, 0)      # cercado por todos os lados: em cima do carro


## Mãos e pés de quem está no banco `i` (LimbReach), no espaço do boneco. `size`: escala do corpo.
func limbs_of(i: int, size: float) -> Dictionary:
	var s := seat(i)
	var floor_y := float(model.cabin.floor)
	var out := {}
	var ankle := Vector3(0.11, floor_y + 0.1, s.z - 0.7)
	if i == 0:
		out = visual.grips()
		ankle.x = 0.13
	out["pe_e"] = Vector3(s.x - ankle.x, ankle.y, ankle.z + 0.06)
	out["pe_d"] = Vector3(s.x + ankle.x - (0.05 if i == 0 else 0.0), ankle.y + (0.02 if i == 0 else 0.0), ankle.z)
	for k: String in out:
		out[k] = ((out[k] as Vector3) - s) / size
	return out


func get_interaction_point() -> Vector3:
	return door_point(0)


# ------------------------------------------------------------------ entrar e sair

## O corpo que entra pelo banco `i`, acompanha o veículo e desce.
func take_seat(i: int, body: Node3D, settled: bool = false) -> Seating:
	return Seating.new(self, i, body, settled)


## Existe lugar para uma pessoa no assento `i`?
func has_seat(i: int) -> bool:
	return i < REAR_RIGHT or has_rear()


## Por que lado entra quem vai dirigir e está em `_from` (assento de door_point).
func way_in(_from: Vector3) -> int:
	return 0


## Segundos até: começar a sentar e já dirigir; começar a se levantar e estar de pé, do lado de fora.
func pace() -> Vector4:
	return Vector4(0.28, 0.95, 0.32, 0.8)


func open_door(i: int) -> void:
	visual.set_door(visual.door_of(i), true)
	AudioManager.play_sfx_3d("carro_porta_abre", door_point(i), -4.0)


func shut_door(i: int, quiet: bool = false) -> void:
	visual.set_door(visual.door_of(i), false)
	if not quiet:
		AudioManager.play_sfx_3d("carro_porta", door_point(i), -4.0)


## Olhos de quem dirige, a partir do quadril.
func eyes() -> Vector3:
	return DriveCamera.EYE


## Para onde esses olhos olham: inclinação (rad) e abertura (graus).
func gaze() -> Vector2:
	return Vector2(DriveCamera.EYE_PITCH, DriveCamera.CABIN_FOV)


## Caída no chão, à espera de quem a levante?
func is_down() -> bool:
	return false


## Pega de "dirigir" nas duas portas da frente. `available`: (veículo) -> bool.
func add_handles(available: Callable, on_use: Callable) -> void:
	for i in 2:
		var it := Interactable.create("", "Dirigir %s" % ("%s %s" % [model.ending, model.type] if has_siren() else "o " + String(model.name)), 0.7)
		it.position = _door_local(i) + Vector3(0, 0.9, 0)
		it.max_angle_deg = 110.0
		it.broadcast = false
		it.available_provider = available.bind(self)
		it.interacted.connect(func(_by: Node) -> void: on_use.call(self))
		add_child(it)


## Pega das portas de trás. `text`: (veículo, assento) -> String do aviso ("" = nada a fazer ali).
func add_rear_handles(text: Callable, on_use: Callable) -> void:
	if not has_rear():
		return
	for i: int in [REAR_RIGHT, REAR_LEFT]:
		var it := Interactable.create("", "", 0.7)
		it.position = _door_local(i) + Vector3(0, 0.9, 0)
		it.max_angle_deg = 110.0
		it.broadcast = false
		it.prompt_provider = text.bind(self, i)
		it.available_provider = func() -> bool: return it.get_prompt() != ""
		it.interacted.connect(func(_by: Node) -> void: on_use.call(self, i))
		add_child(it)


# ------------------------------------------------------------------ persistência

func to_dict() -> Dictionary:
	var out := {"siren": siren_on, "visible": visible}
	if drivable:
		var p := global_position
		var f := -global_transform.basis.z
		out.merge({"pos": [p.x, p.y, p.z], "yaw": CityLayout.yaw_from_dir(Vector3(f.x, 0, f.z)), "condition": condition, "dents": visual.dents_to_array()})
	return out


func from_dict(d: Dictionary) -> void:
	set_present(bool(d.get("visible", visible)))
	set_siren(bool(d.get("siren", false)))
	if drivable and d.has("pos"):
		place(Util.vec3(d.pos), float(d.get("yaw", 0.0)))
		set_wear(float(d.get("condition", MAX_CONDITION)), d.get("dents", []))


## O lugar dele no mapa, para onde reset() o leva.
func home() -> Vector3:
	return _car.get("pos", Vector3.ZERO)


## Volta ao lugar e ao estado do mapa (novo jogo).
func reset() -> void:
	set_siren_mode(Siren.OFF)
	set_engine(false)
	driver = null
	locked = String(_car.get("locked", ""))
	repair()
	place(_car.get("pos", Vector3.ZERO), float(_car.get("yaw", 0.0)))
	park()
	set_present(not bool(_car.get("hidden", false)))
