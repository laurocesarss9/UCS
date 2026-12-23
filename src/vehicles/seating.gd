class_name Seating
extends RefCounted
## Alguém dentro de um veículo: entra, acompanha o carro e desce. Serve a qualquer corpo com HumanoidRig: Ventura ao
## volante, o motorista que a polícia parou, o parceiro, quem vai detido no banco de trás.

const MOVE := 0.48                     # segundos para sentar ou levantar

var car: Vehicle
var seat := 0
var pose := ""                         # "drive", "ride" ou "ride_cuffed" (vazio: a do banco)
var leaving := false
var limbs: Dictionary = {}             # membro (LimbReach) → ponto no espaço do carro, em vez do volante ou dos pés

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


## Terminou de descer?
func is_out() -> bool:
	return leaving and _k <= 0.0


## Um passo de física: leva o corpo junto com o carro.
func step(body: Node3D, rig: HumanoidRig, delta: float) -> void:
	_k = move_toward(_k, 0.0 if leaving else 1.0, delta / MOVE)
	var k := smoothstep(0.0, 1.0, _k)
	var s := car.seat(seat)
	var place := Transform3D(Basis.IDENTITY, Vector3(s.x, 0.0, s.z))
	if k < 1.0:
		place = Transform3D(Basis(_from.basis.get_rotation_quaternion().slerp(Quaternion.IDENTITY, k)), _from.origin.lerp(place.origin, k))
	body.global_transform = car.global_transform * place
	rig.position = Vector3(0, s.y * k, 0)
	rig.speed = 0.0
	rig.crouch = 0.0
	rig.airborne = false
	rig.strafe = Vector2(0, 1)
	if leaving:
		rig.pose = "idle"
	else:
		rig.pose = pose if pose != "" else ("drive" if seat == 0 else "ride")
	rig.reach = {} if leaving or _k < 0.5 else _reach(s, rig.scale.y)


func _reach(s: Vector3, size: float) -> Dictionary:
	var out := car.limbs_of(seat, size)
	for limb: String in limbs:
		out[limb] = ((limbs[limb] as Vector3) - s) / size
	return out


## O corpo volta a ser de quem anda.
static func stand(rig: HumanoidRig) -> void:
	rig.position = Vector3.ZERO
	rig.pose = "idle"
	rig.reach = {}
