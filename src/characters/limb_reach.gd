class_name LimbReach
extends RefCounted
## Braços e pernas que alcançam um ponto: dobra em dois segmentos resolvida por geometria, por cima da pose
## (mãos no volante, pés nos pedais). Os alvos ficam no espaço do esqueleto e valem para o punho e o tornozelo.

## membro → [osso de cima, osso de baixo, ponta, para onde a junta aponta (no espaço do pai), lado da dobra]
const LIMBS := {
	"mao_e": [HumanoidMesh.UARM_L, HumanoidMesh.LARM_L, HumanoidMesh.HAND_L, Vector3(-0.55, -1.0, 0.25), 1.0],
	"mao_d": [HumanoidMesh.UARM_R, HumanoidMesh.LARM_R, HumanoidMesh.HAND_R, Vector3(0.55, -1.0, 0.25), 1.0],
	"pe_e": [HumanoidMesh.ULEG_L, HumanoidMesh.LLEG_L, HumanoidMesh.FOOT_L, Vector3(-0.22, 1.0, -0.2), -1.0],
	"pe_d": [HumanoidMesh.ULEG_R, HumanoidMesh.LLEG_R, HumanoidMesh.FOOT_R, Vector3(0.22, 1.0, -0.2), -1.0],
}
const RATE := 5.0

var _weight: Dictionary = {}          # membro → 0 a 1
var _last: Dictionary = {}            # último alvo, para soltar sem tranco


func is_idle() -> bool:
	return _weight.is_empty()


## Aplica os alvos (membro → Vector3) sobre a pose já assentada no esqueleto.
func apply(sk: Skeleton3D, targets: Dictionary, dt: float) -> void:
	for limb: String in LIMBS:
		var on := targets.has(limb)
		if not on and not _weight.has(limb):
			continue
		if on:
			_last[limb] = targets[limb]
		var w := move_toward(float(_weight.get(limb, 0.0)), 1.0 if on else 0.0, dt * RATE)
		if w <= 0.0 and not on:
			_weight.erase(limb)
			_last.erase(limb)
			continue
		_weight[limb] = w
		_bend(sk, LIMBS[limb], _last[limb], w)


static func _bend(sk: Skeleton3D, limb: Array, target: Vector3, weight: float) -> void:
	var upper: int = limb[0]
	var lower: int = limb[1]
	var tip: int = limb[2]
	var parent := sk.get_bone_global_pose(sk.get_bone_parent(upper))
	var root := parent * sk.get_bone_rest(upper).origin
	var l1 := sk.get_bone_rest(lower).origin.length()
	var l2 := sk.get_bone_rest(tip).origin.length()
	var way := target - root
	var dist := clampf(way.length(), absf(l1 - l2) + 0.02, l1 + l2 - 0.004)
	var dir := way.normalized()
	var pole: Vector3 = (parent.basis * (limb[3] as Vector3)).slide(dir).normalized()
	var a := acos(clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0))
	var up := dir * cos(a) + pole * sin(a)
	var joint := root + up * l1
	var low := (root + dir * dist - joint) / l2
	var hinge := pole.cross(dir).normalized() * float(limb[4])
	var top := Basis(hinge, -up, hinge.cross(-up)).orthonormalized()
	var bottom := Basis(hinge, -low, hinge.cross(-low)).orthonormalized()
	var q1 := (parent.basis.orthonormalized().inverse() * top).get_rotation_quaternion()
	var q2 := (top.inverse() * bottom).get_rotation_quaternion()
	sk.set_bone_pose_rotation(upper, sk.get_bone_pose_rotation(upper).slerp(q1, weight))
	sk.set_bone_pose_rotation(lower, sk.get_bone_pose_rotation(lower).slerp(q2, weight))
