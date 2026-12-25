class_name Seating
extends RefCounted
## Alguém dentro de um veículo: entra, acompanha o carro e desce. Serve a qualquer corpo com HumanoidRig: Ventura ao
## volante, o motorista que a polícia parou, o parceiro, quem vai detido no banco de trás.

const MOVE := 0.48                     # segundos para sentar ou levantar...
const REAR_MOVE := 1.1                 # ... e no banco de trás: senta de lado e só então traz as pernas
const SLIDE := 0.065                   # quanto a cabeça baixa quando alguém alto escorrega no banco (m; HumanoidRig.slouch)
const THROUGH := 0.36                  # descendo por trás, daqui em diante a cabeça já passou do teto (0 fora, 1 sentado)

var car: Vehicle
var seat := 0
var pose := ""                         # "drive", "ride" ou "ride_cuffed" (vazio: a do banco)
var leaving := false
var limbs: Dictionary = {}             # membro (LimbReach) → ponto no espaço do carro, em vez do volante ou dos pés

var time: float:                       # quanto leva para sentar ou levantar (s)
	get:
		return _takes()

var _from := Transform3D.IDENTITY      # de onde veio (ou para onde vai) o corpo, no espaço do carro
var _k := 0.0                          # 0 fora do carro, 1 sentado


## `settled`: já estava no carro, não precisa entrar.
func _init(p_car: Vehicle, p_seat: int, body: Node3D, settled: bool = false) -> void:
	car = p_car
	seat = p_seat
	_k = 1.0 if settled else 0.0
	_from = car.global_transform.affine_inverse() * body.global_transform


## Começa a descer para `spot` (chão, no mundo).
func leave(spot: Vector3) -> void:
	leaving = true
	_from = car.global_transform.affine_inverse() * Transform3D(Basis(Vector3.UP, car.rotation.y), spot)
	if _is_rear() and absf(_from.origin.x) > 0.3:
		_from.basis = Basis(Vector3.UP, _outward())


## Terminou de descer?
func is_out() -> bool:
	return leaving and _k <= 0.0


## Terminou de sentar?
func is_settled() -> bool:
	return not leaving and _k >= 1.0


## Um passo de física: leva o corpo junto com o carro.
func step(body: Node3D, rig: HumanoidRig, delta: float) -> void:
	_k = move_toward(_k, 0.0 if leaving else 1.0, delta / time)
	var k := smoothstep(0.0, 1.0, _k)
	var s := car.seat(seat)
	var place := Transform3D(Basis.IDENTITY, Vector3(s.x, 0.0, s.z))
	if k < 1.0:
		place = _by_rear_door(k, place.origin) if _is_rear() else \
			Transform3D(Basis(_from.basis.get_rotation_quaternion().slerp(Quaternion.IDENTITY, k)), _from.origin.lerp(place.origin, k))
	body.global_transform = car.global_transform * place
	rig.speed = 0.0
	rig.crouch = 0.0
	rig.airborne = false
	rig.strafe = Vector2(0, 1)
	rig.slouch = clampf((rig.sitting_height() - car.headroom(seat)) / SLIDE, 0.0, 1.0)
	var seated := pose if pose != "" else ("drive" if seat == 0 else "ride")
	rig.pose = "idle" if leaving and (k < THROUGH or not _is_rear()) else seated
	# atrás, o quadril desce junto com o corpo que se dobra, sem afundar antes de chegar ao banco
	rig.position = Vector3(0, s.y * (maxf(rig.pose_weight(seated), smoothstep(0.7, 1.0, _k)) if _is_rear() else k), 0)
	rig.reach = {} if leaving or _k < (0.85 if _is_rear() else 0.5) else _reach(s, rig.scale.y)


func _takes() -> float:
	return REAR_MOVE if _is_rear() else MOVE


func _is_rear() -> bool:
	return seat >= Vehicle.REAR_RIGHT


## Virado para fora pela porta desse lado (yaw, no espaço do carro).
func _outward() -> float:
	return -signf(_from.origin.x) * PI * 0.5


## Pela porta de trás: o quadril passa no meio do vão, de costas para o banco, e o corpo gira para a frente já lá dentro.
func _by_rear_door(k: float, to: Vector3) -> Transform3D:
	var bend := Vector3(signf(_from.origin.x) * 0.4, 0.0, car.rear_gap())
	var at := _from.origin.lerp(bend, k).lerp(bend.lerp(to, k), k)
	var yaw := lerp_angle(_from.basis.get_euler().y, _outward(), smoothstep(0.0, 0.3, k))
	return Transform3D(Basis(Vector3.UP, lerp_angle(yaw, 0.0, smoothstep(0.45, 1.0, k))), at)


func _reach(s: Vector3, size: float) -> Dictionary:
	var out := car.limbs_of(seat, size)
	for limb: String in limbs:
		out[limb] = ((limbs[limb] as Vector3) - s) / size
	return out


## Sai dali ainda de capacete? (Saddle)
func keeps_helmet() -> bool:
	return false


## O corpo volta a ser de quem anda.
static func stand(rig: HumanoidRig, helmet: bool = false) -> void:
	rig.position = Vector3.ZERO
	rig.pose = "idle"
	rig.reach = {}
	rig.bends = {}
	if not helmet:
		rig.wear_helmet(false)
	rig.hold_helmet()
