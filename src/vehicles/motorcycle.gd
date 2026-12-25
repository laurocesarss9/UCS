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
const NUDGED := 0.7                    # no descanso, sem ninguém: empurrada a tanto (m/s), cai
const TOPPLE := 3.2                    # caindo: o que a leva até o chão, por quilo
const LIFT := Vector2(1.6, 1.2)        # levantar do chão: quanto leva, e em que ponto ela já está de pé (s)
const DRIFT := 0.12                    # ângulo de deriva de uma curva normal (rad)
const TRUE := 18.0                     # com que força segue a curva pedida (1/s)
const WALK_BACK := 1.1                 # sem marcha a ré: empurrada com os pés (m/s)

var bank := REST                       # inclinação (rad, positiva para a esquerda)
var stand := 1.0                       # descanso: 1 aberto, 0 recolhido
var tucked := 0.0                      # quanto quem a pilota se inclina sobre o tanque (rad; Saddle)
var fallen := false
var threw := Vector3.ZERO              # no último tombo: a velocidade que levava quem estava nela...
var spilled := false                   # ... se é que ia alguém

var _bank_v := 0.0
var _bars := 0.0                       # giro do guidão, devagar (rad)
var _side := 1.0                       # para que lado caiu...
var _dropped: Node3D                   # ... e com quem ao guidão
var _mounted := false                  # quem vai pilotar já a tirou do descanso
var _tread := 0.05                     # meia largura do pneu: em volta dela a moto rola para o lado
var _tyres: Array[CollisionShape3D] = []       # só contam no chão, com ela deitada
var _lifting: Tween
var _saddle: WeakRef                   # o Saddle de quem está nela, enquanto existir
var _helmet: Node3D                    # o de quem a pilota, em cima do banco (nas do trânsito, só quando alguém desce)
var _wearer: HumanoidRig               # quem está com ele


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
	return manned or hands or _mounted and (driver != null or _saddle != null and _saddle.get_ref() != null)


## Quanto o que se vê está deitado em relação ao corpo físico: rola em volta do pneu, sem sair do chão.
func tilt() -> Transform3D:
	return leaned(bank, _tread)


## O mesmo para qualquer moto, com pneus de `tread` metros de meia largura (a frota: FleetCar).
static func leaned(angle: float, tread: float) -> Transform3D:
	var turn := Basis(Vector3.BACK, angle)
	return Transform3D(turn, Vector3(-tread * angle, tread, 0.0) - turn * Vector3(0.0, tread, 0.0))


## Quanto deita quem faz, a `v` m/s, uma curva de `bend` (1/m, positiva para a esquerda); quase parado, pende para o pé
## que está no chão.
static func lean_for(v: float, bend: float) -> float:
	return lerpf(clampf(atan(v * v * bend / G), -MOST, MOST), FOOT, Saddle.footing(v))


## O mais que dá para deitar aqui (rad): na terra, na areia e na chuva, menos.
func most_bank() -> float:
	var grip := float(model.mechanics.grip) * float(SURFACES[surface].grip) * lerpf(1.0, 0.78, _wet)
	return minf(MOST, atan(grip * 0.82))


func _process(delta: float) -> void:
	stand = move_toward(stand, 0.0 if is_held() or fallen else 1.0, delta / STAND_TIME)
	if _helmet != null:
		_show_helmet()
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


## A curva mais fechada que ela faz agora (1/m): devagar, a do guidão no batente; depois, a da inclinação.
func tightest() -> float:
	return minf(tan(LOCK) / _wheelbase, G * tan(most_bank()) / maxf(speed * speed, 0.1))


## Guidão e inclinação. O comando pede uma curva; devagar o guidão vai direto a ela, e em velocidade ela vem de quanto a
## moto deitou.
func _turn_wheels(delta: float) -> void:
	var fast := absf(speed)
	var want := -steer_input * tightest()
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
	if freeze:
		return
	accel = asked
	# quem desce põe o descanso com ela ainda rolando um pouco, e só a larga parada: até lá, `driver` é essa pessoa
	if not fallen and not is_held() and driver == null and Vector2(linear_velocity.x, linear_velocity.z).length() > NUDGED:
		fall(-signf(linear_velocity.dot(global_transform.basis.x)), Vector3.ZERO)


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


## Levada pela faixa: deita conforme a curva. Parada por lá e sem ninguém, fica no descanso.
func follow_road(xf: Transform3D, distance: float, steer: float) -> void:
	var to := lean_for(speed, _pull.x / maxf(speed * speed, 0.1)) if is_held() else REST * stand
	bank = Util.damp(bank, to, 12.0, get_physics_process_delta_time())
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
	threw = linear_velocity if push == Vector3.INF else push
	spilled = is_held()
	_dropped = driver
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
	var at := ground_under(from.origin)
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


## Caída, ocupa o chão do lado em que tombou.
func footprint() -> Transform3D:
	var xf := global_transform
	if not fallen:
		return xf
	var over := Vector3(xf.basis.y.x, 0.0, xf.basis.y.z) * dims.y * 0.5
	return Transform3D(Basis(Vector3.UP, CityLayout.yaw_from_dir(-xf.basis.z)), xf.origin + over)


func footprint_half() -> Vector3:
	if not fallen:
		return super()
	var up := global_transform.basis.y
	return Vector3(dims.x * absf(up.y) + dims.y * Vector2(up.x, up.z).length(), dims.y, dims.z) * 0.5


func ground_under(p: Vector3) -> Vector3:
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


func has_seat(i: int) -> bool:
	return i == 0


func _door_local(i: int) -> Vector3:
	return Vector3(-0.56 if i == 0 else 0.56, 0.0, seat(0).z)


func take_seat(i: int, body: Node3D, settled: bool = false) -> Seating:
	_bring_helmet()
	_mounted = settled
	var s := Saddle.new(self, i, body, settled)
	_saddle = weakref(s)
	return s


## Monta-se pelo lado em que se está.
func way_in(from: Vector3) -> int:
	return 1 if (global_transform.affine_inverse() * from).x > 0.0 else 0


func pace() -> Vector4:
	return Vector4(0.0, Saddle.DRESS * Saddle.READY + Saddle.SWING.x + 0.1, 0.1, 0.1 + Saddle.SWING.y * (1.0 - Saddle.OFF) + Saddle.DRESS + 0.05)


## Sem portas: o que há para fazer é do Saddle, conforme o corpo sobe ou desce.
func open_door(_i: int) -> void:
	pass


func shut_door(_i: int, _quiet: bool = false) -> void:
	pass


func swing_door(_i: int, _left: bool = false, _seconds: float = 0.9) -> void:
	pass


## A cabeça vai para a frente e desce com quem se deita sobre o tanque.
func eyes() -> Vector3:
	return Basis(Vector3.RIGHT, -tucked * 0.85) * Vector3(0.0, 0.665, 0.02)


## Mais baixo que num carro: o painel e o guidão estão perto e lá embaixo.
func gaze() -> Vector2:
	return Vector2(-0.25, 76.0)


func is_down() -> bool:
	return fallen


## Enquanto ela escorrega, o que atingir ainda é de quem a pilotava.
func blame() -> Node3D:
	return _dropped if fallen and not freeze and is_instance_valid(_dropped) else driver


## Quem a pilota a segura em pé e recolhe o descanso, ou a deixa apoiada nele.
func hold(on: bool, quiet: bool = false) -> void:
	if _mounted == on:
		return
	_mounted = on
	if not quiet:
		AudioManager.play_sfx_3d("moto_descanso", global_position, -9.0, 1.05 if on else 0.94, 16.0)


## A cor do capacete de quem anda nela: o do grupamento, ou o do motociclista daquela placa.
func helmet_color() -> String:
	return MotoHelmet.POLICE if has_siren() else Motorist.helmet(plate)


## O capacete de quem anda nela passa a existir fora da cabeça: alguém vai montar ou descer.
func _bring_helmet() -> void:
	if _helmet != null:
		return
	_helmet = MotoHelmet.prop(MotoHelmet.colors({"outfit": "tactical"} if has_siren() else {"helmet_color": helmet_color()}))
	_helmet.transform = _on_seat()
	visual.add_child(_helmet)


## O capacete espera em cima do banco enquanto ninguém o usa. No espaço da moto, já com ela deitada no descanso.
func helmet_place() -> Transform3D:
	return tilt() * _on_seat()


func _on_seat() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, 0.35), seat(0) + Vector3(0.0, 0.068, 0.1))


## Alguém o pegou: só volta para o banco quando essa pessoa o tirar.
func take_helmet(by: HumanoidRig) -> void:
	_wearer = by


func _show_helmet() -> void:
	_helmet.visible = not fallen and not manned and not (is_instance_valid(_wearer) and (_wearer.has_helmet() or _wearer.is_holding_helmet()))


## Uma pega só, no meio dela: serve dos dois lados, e também com ela no chão.
func add_handles(available: Callable, on_use: Callable) -> void:
	var it := Interactable.create("", "", 1.0)
	it.position = Vector3(0.0, 0.55, seat(0).z)
	it.max_angle_deg = 110.0
	it.broadcast = false
	it.prompt_provider = func() -> String: return "Levantar a moto" if fallen else ("Pilotar a moto" if has_siren() else "Pilotar a " + String(model.name))
	it.available_provider = available.bind(self)
	it.interacted.connect(func(_by: Node) -> void: on_use.call(self))
	add_child(it)
	_bring_helmet()


## Onde fica quem a levanta do chão (no mundo): do lado para onde o banco caiu, ou do outro, se ali não couber. `up`: com
## ela já em pé.
func lift_spot(up: bool = false) -> Vector3:
	var over := Vector3(global_basis.y.x, 0.0, global_basis.y.z)
	over = over.normalized() if over.length() > 0.2 else -global_basis.x * _side
	var at := global_position - global_basis.z * -0.1
	var spot := at + over * (0.85 if up else 1.35)
	if not WalkProbe.clear(get_world_3d().direct_space_state, at + Vector3(0, 0.3, 0), spot, [get_rid()]):
		spot = at - over * 0.75
	return ground_under(spot)


## Onde as mãos de quem a levanta pegam: o guidão e a rabeta (no mundo).
func lift_grips() -> PackedVector3Array:
	var xf := global_transform * tilt()
	return PackedVector3Array([xf * Vector3(0.0, 1.05, -0.2), xf * Vector3(0.0, 0.88, 0.62)])
