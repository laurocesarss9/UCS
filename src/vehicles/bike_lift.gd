class_name BikeLift
extends RefCounted
## Alguém ergue uma moto caída: agacha, pega no guidão e na rabeta, levanta com as pernas e a deixa no descanso. Aqui ficam
## a pose e as mãos; quem chama traz o corpo até Motorcycle.lift_spot() e, com ela subindo, até lift_spot(true). Serve a
## Ventura (Driving) e a quem derrubaram a moto (BackToCar).

var moto: Motorcycle
var rig: HumanoidRig

var _t := 0.0


func _init(p_moto: Motorcycle, p_rig: HumanoidRig) -> void:
	moto = p_moto
	rig = p_rig
	moto.lift()


## Um passo de física. Verdadeiro quando ela já está de pé no descanso, e as mãos, livres.
func tick(delta: float) -> bool:
	_t += delta
	if _t >= Motorcycle.LIFT.x and not moto.is_lifting():
		drop()
		return true
	rig.effort = smoothstep(0.0, 1.0, _t / Motorcycle.LIFT.y)
	rig.pose = "heave" if _t < Motorcycle.LIFT.y else "idle"
	rig.reach = {}
	if _t < Motorcycle.LIFT.y:
		var to := rig.global_transform.affine_inverse()
		var grips := moto.lift_grips()
		for k in 2:
			var p := to * grips[k]
			rig.reach["mao_e" if p.x < (to * grips[1 - k]).x else "mao_d"] = p
	return false


## Solta a moto: acabou, ou foi interrompido.
func drop() -> void:
	rig.pose = "idle"
	rig.reach = {}
