class_name MotoVisual
extends VehicleVisual
## A parte visível de uma moto dirigível: deita inteira nas curvas (Motorcycle.tilt), o garfo gira no eixo inclinado da
## direção e afunda com a roda, a balança de trás sobe e desce em volta do quadro, e o descanso abre quando ninguém está
## nela. De longe, a malha leve da frota faz o mesmo no sombreador.

const FOLDED := Vector3(0.0, -0.12, 1.0)      # descanso recolhido: para onde aponta

var _moto: Motorcycle
var _fork: Node3D
var _legs: Node3D
var _swing: Node3D
var _prop: Node3D
var _head := Vector3.ZERO                     # por onde passa o eixo da direção...
var _axis := Vector3.UP                       # ... e para onde ele sobe
var _arm := Vector3.BACK                      # da ponta da balança no quadro até o eixo da roda
var _pivot := Vector3.ZERO
var _fold := Quaternion.IDENTITY              # do descanso aberto ao recolhido
var _foot := 0.0                              # pé de quem a pilota, quando é só o boneco da malha


func setup(car: Vehicle, kit: Dictionary) -> void:
	_moto = car as Motorcycle
	_head = kit.joints[Part.FORK][0]
	_axis = kit.joints[Part.FORK][1]
	_pivot = kit.joints[Part.SWING][0]
	_arm = (kit.hubs as PackedVector3Array)[1] - _pivot
	super(car, kit)
	_fork = _joint(Part.FORK)
	_legs = _joint(Part.LEGS)
	_swing = _joint(Part.SWING)
	_prop = _joint(Part.STAND)
	var open := Util.vec3(car.model.form.moto.stand[1]) - Util.vec3(car.model.form.moto.stand[0])
	_fold = Quaternion(open.normalized(), Vector3(open.x * 0.35, FOLDED.y, FOLDED.z).normalized())
	_hang_lamps()
	settle()


## Uma peça que se mexe, presa no seu eixo.
func _joint(part: int) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = CarShell.PART_NAMES[part].capitalize()
	pivot.position = _kit.joints[part][0]
	_hero.add_child(pivot)
	_part(pivot, part, _kit.joints[part][0])
	return pivot


## O farol vira com o guidão; as luzes da sirene ficam nos faroletes e no mastro.
func _hang_lamps() -> void:
	var f: Dictionary = _car.model.form.moto
	remove_child(_spot)
	_fork.add_child(_spot)
	_spot.position = Util.vec3(f.lamp.at) + Vector3(0.0, 0.0, -0.05) - _head
	if _beacons.is_empty():
		return
	var trim: Dictionary = _car.model.trim
	_beacons[0].position = Util.vec3(trim.strobes) + Vector3(0.0, 0.1, -0.12)
	_beacons[1].position = Vector3(float(trim.mast[0]), float(trim.mast[1]) + float(trim.mast[3]) + 0.2, float(trim.mast[2]))
	for o in _beacons:
		o.omni_range = 13.0


# ------------------------------------------------------------------ movimento

func follow(_delta: float) -> void:
	var w := _car.wheels
	_move(w[0].steer, (w[0].compression + w[1].compression) * 0.5, (w[2].compression + w[3].compression) * 0.5, w[0].spin, w[2].spin)


func settle() -> void:
	if _fork == null:
		return                                   # ainda montando
	for w in _car.wheels:
		w.compression = 0.0
		w.slip = 0.0
		w.turning = 0.0
	_move(_car.wheels[0].steer, 0.0, 0.0, _car.wheels[0].spin, _car.wheels[2].spin)


func roll(distance: float, steer: float = 0.0, _lean: Vector2 = Vector2.ZERO) -> void:
	for w in _car.wheels:
		w.spin = fposmod(w.spin - distance / w.radius, TAU)
		w.steer = steer if w.front else 0.0
	_move(steer, 0.0, 0.0, _car.wheels[0].spin, _car.wheels[2].spin)


## `front` e `rear`: quanto cada roda subiu (m).
func _move(steer: float, front: float, rear: float, spin: float, spin_rear: float) -> void:
	transform = _moto.tilt()
	var hubs: PackedVector3Array = _kit.hubs
	var turn := Basis(_axis, steer)
	var at := _head + turn * (hubs[0] + _axis * front - _head)
	_fork.basis = turn
	_legs.transform = Transform3D(turn, at)
	_wheels[0].transform = Transform3D(turn * Basis(Vector3.RIGHT, spin), at)
	var long := _arm.length()
	var swing := Basis(Vector3.RIGHT, asin(clampf(_arm.y / long, -1.0, 1.0)) - asin(clampf((_arm.y + rear) / long, -1.0, 1.0)))
	_swing.basis = swing
	_wheels[1].transform = Transform3D(Basis(Vector3.RIGHT, spin_rear), _pivot + swing * _arm)
	_prop.basis = Basis(Quaternion.IDENTITY.slerp(_fold, 1.0 - smoothstep(0.0, 1.0, _moto.stand)))
	_spin = spin_rear
	_turn_ring(steer)
	var foot := Saddle.footing(_car.speed)
	if foot != _foot:
		_foot = foot
		_paint.set_shader_parameter("foot", foot)


## Punhos de quem pilota: giram com o guidão.
func grips() -> Dictionary:
	var turn := Basis(_axis, _car.wheels[0].steer)
	var list: Array = _kit.grips
	var back := Vector3(0.0, 0.03, 0.075)         # da manopla até o punho
	return {"mao_e": _head + turn * ((list[0] as Vector3) + back - _head), "mao_d": _head + turn * ((list[1] as Vector3) + back - _head)}


## A lataria de uma moto é pouca: o amassado também.
func dent(at: Vector3, push: Vector3, radius: float) -> void:
	super(at, push * 0.35, radius * 0.45)
