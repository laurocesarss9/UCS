class_name DriveCamera
extends RefCounted
## Câmera de quem está ao volante: atrás do carro (perto ou longe) ou nos olhos do motorista. O CameraRig
## chama `update` no lugar da câmera a pé enquanto houver um veículo.

enum View { NEAR, FAR, CABIN }

const LABELS := ["Câmera perto", "Câmera longe", "Câmera interna"]
const DISTANCE := [3.4, 5.4]         # além da metade do comprimento do carro
const HEIGHT := [1.55, 2.1]
const PITCH := [-0.13, -0.19]
const CHASE_UP := 0.8                 # perseguindo: mais alta, um pouco mais longe e mais inclinada, para ver por cima do
const CHASE_ARM := 1.0               # teto da viatura quem vai à frente
const CHASE_PITCH := -0.045
const LOOK_UP := 0.42
const LOOK_DOWN := -0.95
const RECENTER_AFTER := 1.3
const FOV_BOOST := 13.0              # campo de visão a mais em alta velocidade
const FAST := 32.0                   # m/s em que o efeito de velocidade é total
const CABIN_FOV := 64.0
const EYE := Vector3(0.0, 0.655, -0.06)   # olhos de quem dirige, a partir do quadril: vê a rua, o painel e o volante
const EYE_PITCH := -0.085
const LEVEL := Vector2(0.3, 0.55)     # na moto, quanto da inclinação dela a câmera acompanha: de fora e nos olhos de quem pilota

var vehicle: Vehicle
var view := View.NEAR
var look_back := false

var _look := Vector2.ZERO            # giro que o jogador deu, além de "atrás do carro" (x inclinação, y giro)
var _idle := 9.0
var _heading := 0.0
var _slope := 0.0
var _pivot := Vector3.ZERO
var _arm := 5.0
var _boost := 0.0
var _hunt := 0.0                     # 0 a 1: em perseguição
var _blend := 0.0                    # chegando ao carro: 0 = de onde a câmera estava, 1 = no lugar
var _from := Transform3D.IDENTITY
var _back := 0.0
var _time := 0.0
var _jolt := 0.0
var _bank := 0.0                     # inclinação da moto (rad)


func begin(car: Vehicle, rig: CameraRig) -> void:
	vehicle = car
	_from = rig.camera.global_transform
	_blend = 0.0
	_look = Vector2.ZERO
	_idle = 9.0
	var f := -car.global_transform.basis.z
	_heading = atan2(-f.x, -f.z)
	_pivot = _pivot_of(car.global_transform)
	_arm = _distance()
	car.crashed.connect(_on_crash)


func end() -> void:
	if vehicle != null and is_instance_valid(vehicle) and vehicle.crashed.is_connected(_on_crash):
		vehicle.crashed.disconnect(_on_crash)
	vehicle = null
	look_back = false


func next_view() -> String:
	view = ((view + 1) % 3) as View
	_look = Vector2.ZERO
	return LABELS[view]


func is_cabin() -> bool:
	return vehicle != null and view == View.CABIN and _blend >= 0.6


## De dentro, virado para trás: o corpo de quem dirige ficaria bem na frente da câmera.
func is_facing_back() -> bool:
	return is_cabin() and absf(_turned()) > 1.35


## Giro da cabeça dentro do carro (rad, positivo para a esquerda). Olha-se para trás por cima do ombro direito.
func _turned() -> float:
	return _look.y - PI * 0.9 * _back


## Quanto a câmera olha para o lado de fora do rumo do carro (rad); em teste, 0 = bem atrás.
func offset_yaw() -> float:
	return _look.y


func turn(yaw: float, pitch: float) -> void:
	_look.y = wrapf(_look.y + yaw, -PI, PI)
	_look.x = clampf(_look.x + pitch, LOOK_DOWN, LOOK_UP)
	_idle = 0.0


func _on_crash(strength: float, _p: Vector3, _o: Node) -> void:
	_jolt = clampf(strength * 0.09, 0.0, 1.0)


func _distance() -> float:
	return vehicle.dims.z * 0.5 + float(DISTANCE[mini(view, 1)]) + _boost * 1.3 + _hunt * CHASE_ARM


func _pivot_of(xf: Transform3D) -> Vector3:
	return xf.origin + Vector3(0, maxf(float(HEIGHT[mini(view, 1)]), vehicle.dims.y * 0.92) + _hunt * CHASE_UP, 0)


func update(rig: CameraRig, delta: float) -> void:
	_time += delta
	_idle += delta
	_jolt = move_toward(_jolt, 0.0, delta * 1.8)
	_blend = move_toward(_blend, 1.0, delta / 0.75)
	_hunt = Util.damp(_hunt, 1.0 if rig.chase else 0.0, 1.8, delta)
	var xf := vehicle.get_global_transform_interpolated() if vehicle.is_inside_tree() else vehicle.global_transform
	if xf.origin.distance_squared_to(vehicle.global_position) > 9.0:
		xf = vehicle.global_transform
	var speed := vehicle.linear_velocity.length() if not vehicle.freeze else absf(vehicle.speed)
	_boost = Util.damp(_boost, clampf(speed / FAST, 0.0, 1.0), 2.4, delta)
	if _idle > RECENTER_AFTER and speed > 2.0:
		_look = _look.lerp(Vector2.ZERO, 1.0 - exp(-2.6 * delta))
	_back = move_toward(_back, 1.0 if look_back else 0.0, delta * 9.0)
	_bank = Util.damp(_bank, vehicle.tilt().basis.get_euler().z, 14.0, delta)
	var want := _cabin(xf) if view == View.CABIN else _chase(rig, xf, speed, delta)
	var fov := lerpf(rig._base_fov, vehicle.gaze().y, 1.0 if view == View.CABIN else 0.0) + FOV_BOOST * _boost * _boost
	# tremor de estrada e de batida
	var rough := _boost * _boost * (0.9 if vehicle.surface in ["asfalto", "calcada"] else 2.4) * 0.0016 + _jolt * 0.02
	want.basis = want.basis * Basis.from_euler(Vector3(sin(_time * 31.0) * rough, sin(_time * 23.0 + 1.3) * rough, sin(_time * 27.0 + 0.4) * rough * 0.7))
	if _blend < 1.0:
		var k := smoothstep(0.0, 1.0, _blend)
		want = Transform3D(Basis(_from.basis.get_rotation_quaternion().slerp(want.basis.get_rotation_quaternion(), k)), _from.origin.lerp(want.origin, k))
	rig.global_position = want.origin
	rig.camera.global_transform = want
	rig.camera.fov = lerpf(rig.camera.fov, fov, 1.0 - exp(-5.0 * delta))
	rig.camera.h_offset = 0.0
	rig.camera.v_offset = 0.0
	# ao descer, a câmera a pé retoma daqui
	rig.yaw = wrapf(_heading + _look.y, -PI, PI)


## Nos olhos do motorista: acompanha o balanço do carro.
func _cabin(xf: Transform3D) -> Transform3D:
	var s := vehicle.seat(0)
	var eye := s + vehicle.eyes()
	# olhando para trás ou para o lado, a cabeça chega para o meio e sai do encosto
	var turned := _turned()
	eye.x += clampf(-turned, -1.0, 1.0) * 0.14
	eye.z -= 0.2 * smoothstep(0.9, 2.4, absf(turned))
	var local := Basis.from_euler(Vector3(clampf(_look.x, -0.7, 0.4) + vehicle.gaze().x, turned, 0.0))
	return Transform3D(xf.basis.orthonormalized() * Basis(Vector3.BACK, _bank * LEVEL.y) * local, xf * vehicle.tilt() * eye)


## Atrás do carro, com um atraso que faz sentir a curva; numa derrapagem, olha para onde ele vai.
func _chase(rig: CameraRig, xf: Transform3D, speed: float, delta: float) -> Transform3D:
	var f := -xf.basis.z
	var want_yaw := atan2(-f.x, -f.z)
	var v := vehicle.linear_velocity
	if speed > 4.0 and v.dot(f) > 0.0:
		want_yaw = lerp_angle(want_yaw, atan2(-v.x, -v.z), 0.45)
	_heading = Util.damp_angle(_heading, want_yaw, lerpf(3.4, 6.0, _boost), delta)
	_slope = Util.damp(_slope, clampf(asin(clampf(f.y, -1.0, 1.0)), -0.35, 0.35), 3.0, delta)
	var target := _pivot_of(xf)
	if _pivot.distance_squared_to(target) > 100.0:
		_pivot = target
	_pivot = Vector3(target.x, Util.damp(_pivot.y, target.y, 9.0, delta), target.z)
	var yaw := _heading + _look.y + PI * _back
	var basis := Basis.from_euler(Vector3(float(PITCH[mini(view, 1)]) + _hunt * CHASE_PITCH + _look.x + _slope * 0.7 * cos(_look.y) * (1.0 - 2.0 * _back), yaw,
		_bank * LEVEL.x * cos(yaw - _heading)))
	var arm := _distance()
	var space := rig.get_world_3d().direct_space_state
	var free := maxf(1.2, arm * rig._sweep(space, _pivot, basis.z * arm) - 0.1)
	_arm = free if free < _arm else Util.damp(_arm, free, 4.0, delta)
	return Transform3D(basis, _pivot + basis.z * _arm)
