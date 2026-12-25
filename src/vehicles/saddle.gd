class_name Saddle
extends Seating
## Em cima de uma moto. Quem chega pega o capacete de cima do banco, põe, segura o guidão, passa a perna e só então a tira
## do descanso; para descer, o mesmo ao contrário. Andando, os pés vão nas pedaleiras e o corpo deita junto com ela; quase
## parada, o pé esquerdo desce ao chão.
##
## Quem salta para correr (`jump`) só passa a perna: vai de capacete, e a moto, sem ninguém que a segure, cai para o outro
## lado.

const DRESS := 0.62                    # pôr ou tirar o capacete (s). Dele, em fração:
const GRASP := 0.3                     # ... aqui as mãos chegam ao capacete, em cima do banco
const ABOVE := 0.66                    # ... aqui ele está acima da cabeça
const READY := 0.8                     # ... e aqui, na cabeça: a perna já começa a passar
const SWING := Vector2(0.75, 0.6)      # passar a perna, para subir e para descer (s)
const HURRY := 0.36                    # e saltando (s)
const OFF := 0.4                       # descendo, com a perna quase do lado de cá as mãos já vão ao capacete
const SIDE := 0.38                     # de pé ao lado dela: do meio da moto ao meio do corpo (m)
const TOWARD := 1.1                    # quanto se vira para o banco, para pegar o capacete (rad)
const HOP := 0.05                      # quanto o quadril sobe no meio do caminho
const OVER := 0.17                     # o pé passa a isto da altura do quadril de quem está sentado
const SOLE := 0.085                    # do tornozelo à sola
const PLANT := Vector3(-0.36, SOLE, -0.1)      # pé esquerdo no chão, a partir do quadril
const WALKS := Vector2(0.7, 1.7)       # m/s: até aqui, o pé fica no chão; daqui em diante, na pedaleira
const SPRINT := Vector2(12.0, 30.0)    # e entre estas velocidades se deita sobre o tanque
const KNEES := Vector3(0.35, 0.25, -1.0)
const ELBOWS := Vector3(0.9, -0.6, 0.3)
const PALMS := 2.35                    # mãos dos lados do capacete, dedos para cima e para a frente (rad)
const CHEEK := Vector3(0.142, -0.1, 0.05)      # ... e onde ficam os punhos, a partir do meio dele

var color := MotoHelmet.POLICE         # do capacete

var _moto: Motorcycle
var _way := -1.0                       # de que lado está quem monta ou desce (x da moto)
var _dress := 0.0                      # 0 sem capacete, 1 com ele
var _jumped := false
var _frame := Transform3D.IDENTITY     # a moto em pé: descendo, o corpo não vai com ela para o chão
var _feet: Dictionary = {}             # membro → onde está o tornozelo, no espaço da moto
var _tuck := 0.0


func _init(p_car: Vehicle, p_seat: int, body: Node3D, settled: bool = false) -> void:
	super(p_car, p_seat, body, settled)
	_moto = p_car as Motorcycle
	_way = 1.0 if _from.origin.x > 0.0 else -1.0
	_frame = _moto.global_transform
	color = _moto.helmet_color()
	if settled:
		_dress = 1.0
		_moto.hold(true, true)
		_change(body.get("rig") as HumanoidRig, 0.0)


func _takes() -> float:
	return (HURRY if _jumped else SWING.y) if leaving else SWING.x


## Quanto o pé esquerdo de quem pilota vai ao chão, a `v` m/s: 1 parada, 0 andando.
static func footing(v: float) -> float:
	return 1.0 - smoothstep(WALKS.x, WALKS.y, absf(v))


## Vai descer: o descanso primeiro.
func leave(spot: Vector3) -> void:
	super(spot)
	_way = 1.0 if _from.origin.x > 0.3 else -1.0
	_from.basis = Basis(Vector3.UP, _way * TOWARD)
	_moto.hold(false)


## Salta para `spot` e larga a moto, que tomba para o outro lado.
func jump(spot: Vector3) -> void:
	_jumped = true
	_frame = _moto.global_transform
	leave(spot)
	_moto.fall(signf(_way), Vector3.ZERO)


func is_out() -> bool:
	return leaving and _k <= 0.0 and (_dress <= 0.0 or _jumped)


## Saltou, ou a moto lhe faltou debaixo (um tombo): vai com ele na cabeça.
func keeps_helmet() -> bool:
	return _dress >= READY and (_jumped or not leaving)


func step(body: Node3D, rig: HumanoidRig, delta: float) -> void:
	_change(rig, delta)
	var k := smoothstep(0.0, 1.0, _k)
	var hip := car.seat(seat)
	var size := rig.scale.y
	var tilt := car.tilt()
	var place := _beside().interpolate_with(tilt * Transform3D(Basis.IDENTITY, Vector3(hip.x, 0.0, hip.z)), k)
	if not (leaving and _moto.fallen):
		_frame = car.global_transform
	body.global_transform = _frame * place
	rig.speed = 0.0
	rig.crouch = 0.0
	rig.airborne = false
	rig.strafe = Vector2(0, 1)
	rig.slouch = 0.0
	rig.position = Vector3.ZERO
	rig.pose = "pilot" if _k > 0.0 else "idle"
	rig.perch = lerpf(HumanoidRig.HIP, hip.y / size, k) + HOP * sin(PI * k)
	_tuck = lerpf(_tuck, float(car.model.form.moto.get("lean", 0.16)) + 0.5 * smoothstep(SPRINT.x, SPRINT.y, car.speed), 1.0 - exp(-3.0 * delta))
	rig.tuck = lerpf(0.0, _tuck, k) + 0.55 * sin(PI * k)
	_moto.tucked = rig.tuck
	rig.roll = _moto.bank * k
	_step_feet(tilt, hip, k, delta)
	var back := place.affine_inverse()
	rig.reach = {}
	rig.bends = {}
	if _k > 0.0:
		for limb: String in _feet:
			var flat := back.basis * (tilt.basis if limb == "pe_d" and not leaving or _feet[limb].y > SOLE + 0.1 else Basis.IDENTITY)
			rig.reach[limb] = Transform3D(flat, back * (_feet[limb] as Vector3) / size)
		rig.bends = {"pe_e": Vector3(-KNEES.x, KNEES.y, KNEES.z), "pe_d": KNEES}
	if _dress < 1.0 and (leaving or _k <= 0.0):
		_helmet_in_hands(rig, back, size)
	else:
		rig.hold_helmet()
		if not _jumped:
			_hold_bars(rig, tilt, back, size)
	for limb: String in limbs:
		rig.reach[limb] = back * (limbs[limb] as Vector3) / size


## Capacete e perna, na ordem: para subir, primeiro um e depois a outra; para descer, o capacete sai quando a perna já
## passou.
func _change(rig: HumanoidRig, delta: float) -> void:
	if not leaving:
		if rig.has_helmet() and _k <= 0.0:
			_dress = 1.0                       # ainda com ele, de um tombo
		_dress = move_toward(_dress, 1.0, delta / DRESS)
		if _dress >= READY:
			var was := _k
			_k = move_toward(_k, 1.0, delta / SWING.x)
			if was < 0.7 and _k >= 0.7:
				_moto.hold(true)
	else:
		_k = move_toward(_k, 0.0, delta / time)
		if _k < OFF and not _jumped:
			_dress = move_toward(_dress, 0.0, delta / DRESS)
	var on := _dress >= READY
	if on != rig.has_helmet():
		if _dress < 1.0:
			AudioManager.play_sfx_3d("capacete", rig.global_position + Vector3(0, 1.6, 0), -9.0, 1.0 if on else 1.12, 14.0)
		rig.wear_helmet(on, color)
	if _dress >= GRASP:
		_moto.take_helmet(rig)


## De pé ao lado da moto. Virado para o banco enquanto lida com o capacete, e depois para a frente dela.
func _beside() -> Transform3D:
	var turned := _way * TOWARD * (1.0 - smoothstep(GRASP, READY - 0.08, _dress))
	var stance := Transform3D(Basis(Vector3.UP, turned), Vector3(_way * SIDE, _from.origin.y, car.seat(seat).z + 0.02))
	return _from.interpolate_with(stance, smoothstep(0.0, GRASP + 0.05, _dress))


# ------------------------------------------------------------------ mãos

## Do banco à cabeça, passando pela frente do peito. As mãos vão dos lados.
func _helmet_in_hands(rig: HumanoidRig, back: Transform3D, size: float) -> void:
	var shrink := Transform3D(Basis.from_scale(Vector3.ONE / size), Vector3.ZERO)
	var low := shrink * back * _moto.helmet_place()
	low.basis = low.basis.orthonormalized()
	var worn := rig.helmet_place()
	var up := smoothstep(GRASP, ABOVE, _dress)
	var top := worn.origin + Vector3(0.0, 0.17, 0.0)
	var mid := Vector3((low.origin.x + top.x) * 0.5, lerpf(low.origin.y, top.y, 0.55), minf(low.origin.z, top.z) - 0.34)
	var at := low.origin.lerp(mid, up).lerp(mid.lerp(top, up), up)
	at = at.lerp(worn.origin, smoothstep(ABOVE, READY, _dress))
	if _dress >= GRASP and _dress < READY:
		rig.hold_helmet(Transform3D(Basis(low.basis.get_rotation_quaternion().slerp(worn.basis.get_rotation_quaternion(), up)), at), color)
	else:
		rig.hold_helmet()
	if _dress > 0.06 and _dress < 0.92:
		rig.reach.merge(palms(at), true)


## Onde ficam as mãos de quem segura o capacete que está em `at` (espaço do boneco), uma de cada lado.
static func palms(at: Vector3) -> Dictionary:
	var hold := Basis(Vector3.RIGHT, PALMS)
	return {"mao_e": Transform3D(hold, at + Vector3(-CHEEK.x, CHEEK.y, CHEEK.z)), "mao_d": Transform3D(hold, at + CHEEK)}


## Punhos no guidão: a mão do lado de cá já o segura para montar; a outra se apoia no tanque e chega junto com o corpo.
func _hold_bars(rig: HumanoidRig, tilt: Transform3D, back: Transform3D, size: float) -> void:
	var grips := car.visual.grips()
	var cap: Array = car.model.form.moto.cap
	var tank := Vector3(0.0, float(cap[0]) + 0.05, float(cap[1]) + 0.12)
	var over := smoothstep(0.35, 0.8, _k)
	for limb: String in grips:
		var at: Vector3 = grips[limb]
		if (limb == "mao_d") != (_way > 0.0):
			at = tank.lerp(at, over) + Vector3(0.0, 0.07 * sin(PI * over), 0.0)
		rig.reach[limb] = back * (tilt * at) / size
	rig.bends["mao_e"] = Vector3(-ELBOWS.x, ELBOWS.y, ELBOWS.z)
	rig.bends["mao_d"] = ELBOWS


# ------------------------------------------------------------------ pés

func _step_feet(tilt: Transform3D, hip: Vector3, k: float, delta: float) -> void:
	var peg := Util.vec3(car.model.form.moto.pegs[0])
	var rest := peg + Vector3(0.0, SOLE + 0.012, 0.05)
	var up_left := tilt * Vector3(-rest.x, rest.y, rest.z)
	var up_right := tilt * rest
	var plant := Vector3(PLANT.x, PLANT.y, hip.z + PLANT.z)
	var riding := 1.0 - footing(car.speed) if not leaving else 0.0
	var left := plant.lerp(up_left, riding) + Vector3(-0.06 * sin(PI * riding), 0.0, 0.0)
	if k >= 1.0:
		_ease("pe_e", left, delta)
		_ease("pe_d", up_right, delta)
		return
	# passando a perna: o pé do lado de cá não sai do chão, e o outro vai e volta por cima do banco, atrás do quadril
	var near := "pe_d" if _way > 0.0 else "pe_e"
	var far := "pe_e" if _way > 0.0 else "pe_d"
	var ground := _from.origin.y
	_feet[near] = Vector3(_way * lerpf(SIDE + 0.095, absf(PLANT.x), k), ground + SOLE, hip.z + lerpf(0.02, PLANT.z, k))
	var a := Vector3(_way * (SIDE - 0.095), ground + SOLE, hip.z + 0.02)
	var d := left if _way > 0.0 else up_right
	var u := smoothstep(0.08, 0.95, _k)
	var top := tilt * Vector3(0.0, hip.y + OVER, hip.z + 0.36)
	var h := (8.0 * top.y - a.y - d.y) / 6.0
	var b := Vector3(top.x + _way * 0.42, h, top.z + 0.12)
	var c := Vector3(top.x - _way * 0.42, h, top.z + 0.06)
	_feet[far] = a.bezier_interpolate(b, c, d, u)


## O pé vai aonde tem de ir, sem saltar.
func _ease(limb: String, to: Vector3, delta: float) -> void:
	var at: Vector3 = _feet.get(limb, to)
	_feet[limb] = at.lerp(to, 1.0 - exp(-14.0 * delta)) if at.distance_to(to) < 1.5 else to
