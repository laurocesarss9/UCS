class_name BackToCar
extends RefCounted
## Quem desceu do carro volta para ele: contorna a lataria, abre a porta e senta ao volante. Daí em diante o carro pode
## seguir viagem, com o boneco da malha no lugar da pessoa.

const SIT := 0.8                         # da porta aberta até poder sair (s)
const LIMIT := 12.0                      # preso no caminho por tanto tempo: entra assim mesmo

var npc: NPC
var car: Vehicle

var _sitting := false
var _t := 0.0


func _init(p_npc: NPC, p_car: Vehicle, pace: float = 1.4) -> void:
	npc = p_npc
	car = p_car
	npc.held = false
	npc.rig.look_target = null
	npc.rig.pose = "idle"
	var path := PackedVector3Array([npc.global_position])
	path.append_array(CarSteps.around(car, npc.global_position, car.door_point(0)))
	npc.walk_path(path, false, pace)


## Um passo. Verdadeiro quando já está sentado, de porta fechada.
func tick(delta: float) -> bool:
	_t += delta
	if _sitting:
		return _t > SIT
	if not npc.is_walking() or _t > LIMIT:
		_sitting = true
		_t = 0.0
		car.swing_door(0)
		npc.sit_in(car, 0)
	return false
