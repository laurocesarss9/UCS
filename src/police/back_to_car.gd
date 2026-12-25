class_name BackToCar
extends RefCounted
## Quem desceu do carro volta para ele: contorna a lataria, abre a porta e senta ao volante. Numa moto, monta pelo lado em
## que está; se a derrubaram, antes a ergue do chão. Daí em diante o carro pode seguir viagem, com o boneco da malha no
## lugar da pessoa.

const SIT := 0.8                         # da porta aberta até poder sair (s)
const LIMIT := 12.0                      # preso no caminho por tanto tempo: entra (ou ergue a moto) assim mesmo

## Esperando a moto caída parar de vez, a caminho, erguendo-a e entrando.
enum Step { WAITS, WALKS, LIFTS, SITS }

var npc: NPC
var car: Vehicle
var step := Step.WALKS

var _pace := 1.4
var _hoist: BikeLift                     # erguendo a moto...
var _spot := Vector3.ZERO                # ... e onde os pés terminam
var _lying := false                      # foi para uma moto caída que ele saiu andando
var _t := 0.0


func _init(p_npc: NPC, p_car: Vehicle, pace: float = 1.4) -> void:
	npc = p_npc
	car = p_car
	_pace = pace
	npc.held = false
	npc.rig.look_target = null
	npc.rig.pose = "idle"
	_go()


## Até a porta ou, com a moto no chão, até onde se pega nela.
func _go() -> void:
	step = Step.WALKS
	_t = 0.0
	_lying = car.is_down()
	var path := PackedVector3Array([npc.global_position])
	path.append_array(CarSteps.around(car, npc.global_position,
		(car as Motorcycle).lift_spot() if _lying else car.door_point(car.way_in(npc.global_position))))
	npc.walk_path(path, false, _pace)


## Um passo. Verdadeiro quando já está sentado, de porta fechada.
func tick(delta: float) -> bool:
	_t += delta
	if car.is_down() and not _lying:
		_drop_all()
		return false
	match step:
		Step.WAITS:
			if car.is_parked() and not npc.is_dodging() or _t > LIMIT:
				_go()
		Step.WALKS:
			if not npc.is_walking() or _t > LIMIT:
				_arrive()
		Step.LIFTS:
			npc.drive(_spot, 0.5, delta, false)
			npc.face_point(car.global_position)
			if _hoist.tick(delta):
				_hoist = null
				_go()
		Step.SITS:
			return _t > SIT and (npc.seating == null or npc.seating.is_settled())
	return false


func _arrive() -> void:
	npc.stop_walking()
	_t = 0.0
	if _lying:
		step = Step.LIFTS
		_spot = (car as Motorcycle).lift_spot(true)
		_hoist = BikeLift.new(car as Motorcycle, npc.rig)
		return
	step = Step.SITS
	car.swing_door(0)
	npc.sit_in(car, 0)


## Derrubaram a moto antes de a pessoa passar a perna: ela larga tudo e começa de novo quando a moto parar. Se caiu junto,
## quem cuida disso é o socorro (RoadDuty.on_bike_down).
func _drop_all() -> void:
	if (car as Motorcycle).spilled and step == Step.SITS:
		return
	if npc.seating != null:
		npc.stand_free()
	npc.stop_walking()
	step = Step.WAITS
	_lying = true
	_t = 0.0
