class_name Motorcycle
extends Vehicle
## Moto: duas rodas em linha e alguém que a equilibra. Cada roda é um par de WheelSim lado a lado, e o resto do jogo
## continua vendo quatro. O corpo físico anda em pé; quem deita é a parte visível, o banco e a câmera (`tilt`), e é da
## inclinação que sai a curva: primeiro a moto deita, depois ela vira. Devagar, manda o guidão.
##
## Sem ninguém, fica no descanso, deitada um pouco para a esquerda. Numa batida forte vai ao chão: o corpo passa a rolar
## de verdade, escorrega e para deitado, até alguém levantar (`lift`).

signal fell(push: Vector3)             # foi ao chão; `push`: a velocidade que levava quem estava nela

const G := 9.8
const MOST := deg_to_rad(42.0)         # até onde deita, no seco
const LOCK := deg_to_rad(32.0)         # guidão no batente
const BARS := Vector2(2.2, 6.0)        # devagar, a curva é do guidão; daqui em diante, da inclinação (m/s)
const EAGER := 7.5                     # com que pressa deita: mola (1/s)...
const QUICK := 2.6                     # ... e o mais depressa que vai (rad/s)
const HOLD := Vector2(40.0, 5.5)       # o que a mantém em pé: força e amortecimento, por quilo
const SIDE := 0.05                     # do meio da roda até cada WheelSim do par (m)
const DIVE := 0.45                     # onde o freio e o motor empurram, em fração da altura do centro de massa: quanto a frente mergulha
const REST := deg_to_rad(11.0)         # no descanso
const FOOT := deg_to_rad(3.0)          # parada, com o pé esquerdo no chão
const STAND_TIME := 0.4                # abrir ou recolher o descanso (s)
const THROWN := 5.5                    # tranco que derruba quem está nela (m/s)...
const SHOVED := 3.4                    # ... e de lado basta este
const TOPPLE := 3.2                    # caindo: o que a leva até o chão, por quilo
const LIFT := Vector2(1.15, 0.85)      # levantar do chão: quanto leva, e em que ponto ela já está de pé (s)
const DRIFT := 0.12                    # ângulo de deriva de uma curva normal (rad)
const TRUE := 18.0                     # com que força segue a curva pedida (1/s)
const WALK_BACK := 1.1                 # sem marcha a ré: empurrada com os pés (m/s)

var bank := REST                       # inclinação (rad, positiva para a esquerda)
var stand := 1.0                       # descanso: 1 aberto, 0 recolhido
var fallen := false

var _bank_v := 0.0
var _bars := 0.0                       # giro do guidão, devagar (rad)
var _side := 1.0                       # para que lado caiu
var _mounted := false                  # quem vai pilotar já a tirou do descanso
var _tread := 0.05                     # meia largura do pneu: em volta dela a moto rola para o lado
var _tyres: Array[CollisionShape3D] = []       # só contam no chão, com ela deitada
var _lifting: Tween


# ------------------------------------------------------------------ montagem

func setup(car: Dictionary) -> void:
	super(car)
	_rolling = 1.1
	_tread = float(model.form.wheel[1]) * 0.5
	for i: int in [0, 2]:
		var tyre := CylinderShape3D.new()
		tyre.radius = wheels[i].radius
		tyre.height = _tread * 2.0
		var cs := CollisionShape3D.new()
		cs.shape = tyre
		cs.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.0, wheels[i].at.y, wheels[i].at.z))
		cs.disabled = true
		add_child(cs)
		_tyres.append(cs)
	crashed.connect(_on_hit)


func _new_visual() -> VehicleVisual:
	return MotoVisual.new()


func _hubs(kit: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	for hub: Vector3 in kit.hubs:
		out.append(hub - Vector3(SIDE, 0.0, 0.0))
		out.append(hub + Vector3(SIDE, 0.0, 0.0))
	return out


## Cada par de WheelSim é uma roda só: um risco por eixo.
func tracks() -> PackedInt32Array:
	return PackedInt32Array([0, 2])


func engine_spot() -> Vector3:
	return Vector3(0.0, 0.52, -0.1)


func scraping() -> float:
	return linear_velocity.length() if fallen and not freeze else 0.0


# ------------------------------------------------------------------ equilíbrio

## Tem alguém que a segura em pé?
func is_held() -> bool:
	return manned or hands or driver != null and _mounted


## Quanto o que se vê está deitado em relação ao corpo físico: rola em volta do pneu, sem sair do chão.
func tilt() -> Transform3D:
	var turn := Basis(Vector3.BACK, bank)
	return Transform3D(turn, Vector3(-_tread * bank, _tread, 0.0) - turn * Vector3(0.0, _tread, 0.0))


## O mais que dá para deitar aqui (rad): na terra, na areia e na chuva, menos.
func most_bank() -> float:
	var grip := float(model.mechanics.grip) * float(SURFACES[surface].grip) * lerpf(1.0, 0.78, _wet)
	return minf(MOST, atan(grip * 0.82))


func _process(delta: float) -> void:
	stand = move_toward(stand, 0.0 if is_held() or fallen else 1.0, delta / STAND_TIME)
	if not freeze:
		return
	if not fallen and visible:
		_feel_shove()
	if not led:
		_lean_to(0.0 if fallen else (FOOT if is_held() else REST * stand), delta)
	(visual as MotoVisual).settle()


func _lean_to(to: float, delta: float) -> void:
	_bank_v += ((to - bank) * EAGER * EAGER - _bank_v * EAGER * 1.9) * delta
	_bank_v = clampf(_bank_v, -QUICK, QUICK)
	bank += _bank_v * delta


## Guidão e inclinação. O comando pede uma curva; devagar o guidão vai direto a ela, e em velocidade ela vem de quanto a
## moto deitou.
func _turn_wheels(delta: float) -> void:
	var fast := absf(speed)
	var hard := tan(LOCK) / _wheelbase
	var want := -steer_input * minf(hard, G * tan(most_bank()) / maxf(fast * fast, 0.1))
	_bars = move_toward(_bars, atan(want * _wheelbase), 2.4 * delta)
	var still := 1.0 - smoothstep(0.4, 1.8, fast)
	var idle := FOOT if is_held() else REST * stand
	_lean_to(lerpf(atan(fast * fast * want / G), idle, still), delta)
	var bend := lerpf(tan(_bars) / _wheelbase, G * tan(bank) / maxf(fast * fast, 4.0), smoothstep(BARS.x, BARS.y, fast))
	_steer = atan(bend * _wheelbase)
	# em alta, corrige o que o pneu cede; se a traseira escorregou, a roda da frente aponta para onde a moto vai
	var lag := (speed * bend - angular_velocity.y) * smoothstep(7.0, 14.0, speed)
	_steer = clampf(_steer + clampf(lag * 0.14, -0.06, 0.06) + _slide() * 0.8, -LOCK, LOCK)
	for w in wheels:
		w.steer = _steer if w.front else 0.0


## Quanto a traseira escapou além do que uma curva comum pede (rad, positivo para a esquerda).
func _slide() -> float:
	if speed < 4.0:
		return 0.0
	var local := global_transform.basis.inverse() * linear_velocity
	var drift := atan2(-local.x, -local.z)
	return signf(drift) * clampf(absf(drift) - DRIFT, 0.0, 0.6)


## Sem marcha a ré: para trás ela só vai empurrada com os pés.
func _physics_process(delta: float) -> void:
	var asked := accel
	if accel < 0.0 and speed < 0.4:
		accel = maxf(accel, -0.4) if speed > -WALK_BACK else 0.0
	super(delta)
	if not freeze:
		accel = asked


func _wheel_forces(w: WheelSim, xf: Transform3D, push: float, brake: float, idle: bool, delta: float) -> void:
	if fallen:
		w.grounded = false
		w.slip = 0.0
		return
	super(w, xf, push, brake, idle, delta)


## De lado, a força age na altura do centro de massa: quem deita a moto é o piloto, não o pneu.
func _grab(w: WheelSim, up: Vector3, along: Vector3, aside: Vector3) -> void:
	var from := w.contact - global_position
	apply_force(aside, from + up * center_of_mass.y)
	apply_force(along, from + up * (center_of_mass.y * DIVE))


func _body_forces(xf: Transform3D, v: Vector3, ground: int, delta: float) -> void:
	if fallen:
		apply_central_force(-v * mass * 0.5)
		apply_torque(-angular_velocity * inertia.z * 1.5)
		# ainda em pé, tomba para o lado em que caiu; de rodas para cima, volta a deitar
		if xf.basis.y.y > 0.5:
			apply_torque(xf.basis.z * _side * mass * TOPPLE)
		elif xf.basis.y.y < -0.1:
			apply_torque(xf.basis.z * -signf(xf.basis.x.y) * mass * TOPPLE * 1.6)
		return
	super(xf, v, ground, delta)
	if ground > 0:
		# o apoio do ar é o de um carro: devolve o que sobra para uma moto
		apply_central_force(xf.basis.y * v.length_squared() * 0.9 * (1.0 - mass / 1300.0))
		var yaw := angular_velocity.dot(xf.basis.y)
		if handbrake:
			# com a roda de trás travada ela atravessa, mas não roda
			apply_torque(xf.basis.y * _slide() * inertia.y * 26.0)
		else:
			# quem pilota segue a curva que a inclinação pede: em alta, um tico de deriva já abriria muito
			apply_torque(xf.basis.y * (speed * tan(_steer) / _wheelbase - yaw) * inertia.y * TRUE)
	var roll := asin(clampf(xf.basis.x.y, -1.0, 1.0))
	apply_torque(xf.basis.z * (-roll * HOLD.x - angular_velocity.dot(xf.basis.z) * HOLD.y) * mass)


## Levada pela faixa: deita conforme a curva.
func follow_road(xf: Transform3D, distance: float, steer: float) -> void:
	bank = clampf(atan(_pull.x / G), -MOST, MOST)
	super(xf, distance, steer)


# ------------------------------------------------------------------ cair e levantar

func _on_hit(strength: float, _point: Vector3, _other: Node) -> void:
	if fallen:
		return
	var aside := (linear_velocity - _before).dot(global_transform.basis.x)
	if strength > THROWN or absf(aside) > SHOVED or not is_held():
		fall(-signf(aside) if absf(aside) > 1.0 else 0.0, _before)


## Vai ao chão. `side`: para a esquerda (1) ou para a direita (−1); 0 = para onde já estava deitada. `push`: a velocidade
## que quem estava nela levava.
func fall(side: float = 0.0, push: Vector3 = Vector3.INF) -> void:
	if fallen:
		return
	if side == 0.0:
		side = signf(bank) if absf(bank) > 0.02 else 1.0
	var threw := linear_velocity if push == Vector3.INF else push
	release()
	fallen = true
	_mounted = false
	global_transform = global_transform * tilt()
	bank = 0.0
	_bank_v = 0.0
	_steer = 0.0
	_bars = 0.0
	for cs in _tyres:
		cs.disabled = false
	physics_material_override.friction = 0.55
	_side = side
	angular_velocity += global_transform.basis.z * side * 1.6
	set_engine(false)
	audio.on_crash(4.0)
	fell.emit(threw)


## Alguém bate numa moto parada no descanso: ela cai.
func _feel_shove() -> void:
	for v in Vehicle.loose:
		if v == self or v.global_position.distance_squared_to(global_position) > 36.0 or v.linear_velocity.length() < 0.6:
			continue
		var here := v.global_transform.translated(v.linear_velocity * 0.05)
		if Fleet.touching(here, v.dims * 0.5, global_transform, Vector3(0.2, 0.6, dims.z * 0.5), 0.06):
			var push := v.linear_velocity
			fall(-signf(push.dot(global_transform.basis.x)), Vector3.ZERO)
			start_moving(push * 0.45)
			return


## Quem está ao lado a põe de pé, no descanso. Leva LIFT.x segundos.
func lift() -> void:
	if not fallen or _lifting != null:
		return
	park()
	var from := global_transform
	var f := -from.basis.z
	var at := _ground_under(from.origin)
	var to := Transform3D(Basis(Vector3.UP, CityLayout.yaw_from_dir(Vector3(f.x, 0.0, f.z))), at)
	bank = REST
	var leaning := to * tilt()
	bank = 0.0
	_lifting = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_lifting.tween_method(func(k: float) -> void: global_transform = from.interpolate_with(leaning, smoothstep(0.0, 1.0, k)), 0.0, 1.0, LIFT.y)
	_lifting.tween_callback(func() -> void:
		_lifting = null
		_stand_up()
		global_transform = to
		firm = to
		# solta: assenta no chão, na ladeira também, e volta a dormir
		release())


func is_lifting() -> bool:
	return _lifting != null


func _ground_under(p: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.8, 0), p - Vector3(0, 1.5, 0), 1 | 32)
	ray.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position if not hit.is_empty() else p


## De pé outra vez, no descanso (sem cena).
func _stand_up() -> void:
	if _lifting != null:
		_lifting.kill()
		_lifting = null
	fallen = false
	bank = REST
	_bank_v = 0.0
	stand = 1.0
	for cs in _tyres:
		cs.disabled = true
	physics_material_override.friction = 0.25


func place(at: Vector3, yaw: float) -> void:
	_stand_up()
	if is_held():
		stand = 0.0
		bank = FOOT
	super(at, yaw)


## Caída, espera quem a levante: só a água e o vazio a devolvem.
func _rescue(delta: float) -> bool:
	if not fallen and global_transform.basis.y.y < 0.5:
		fall()
	if fallen and global_position.y > VOID_Y and sunk < SINK:
		_sink(delta)
		return false
	return super(delta)


# ------------------------------------------------------------------ montar e descer

## O quadril de quem pilota (0) e de quem vai na garupa (1).
func seat(i: int) -> Vector3:
	var hip := Util.vec3(model.form.moto.hip)
	return hip if i == 0 else hip + Vector3(0.0, 0.055, 0.36)


func headroom(_i: int) -> float:
	return INF


func has_rear() -> bool:
	return false


func _door_local(i: int) -> Vector3:
	return Vector3(-0.56 if i == 0 else 0.56, 0.0, seat(0).z)
