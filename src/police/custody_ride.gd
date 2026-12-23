class_name CustodyRide
extends RefCounted
## Alguém sob custódia e o banco de trás da viatura: ir até a porta, sentar com a mão de Ventura na cabeça, viajar e
## descer. Aqui fica só o movimento; o que se diz no caminho é do CustodyTalk, e o que cada coisa vale, da Custody.

signal boarded()
signal stepped_out()

enum Step { ON_FOOT, TO_DOOR, SITTING, ABOARD, GETTING_OUT }

const REACH := 6.5                     # a esta distância da porta, a pessoa vai até ela (m)
const PACE := 1.7
const WALK_LIMIT := 7.0                # passou disso andando (s), senta de onde está
const POSE := "ride_cuffed"
const TURN := 0.3                      # diante do vão, vira de costas para o banco (s)
const CLEAR := Vector2(1.2, 1.0)       # Ventura abre caminho: para fora da lataria e para trás do vão (m)...
const HOLD := Vector2(0.5, 0.9)        # ... e chega junto, para guiar a cabeça

var car: Vehicle
var step := Step.ON_FOOT

var _npc: NPC
var _player: Player
var _door := Vehicle.REAR_RIGHT        # a porta em uso (do assento desse lado)
var _t := 0.0
var _path := PackedVector3Array()
var _i := 0
var _turn := 0.0
var _held := false                     # Ventura está à porta, com o controle travado


func _init(npc: NPC, player: Player) -> void:
	_npc = npc
	_player = player


func is_aboard() -> bool:
	return step == Step.ABOARD


## Entrando ou saindo do carro agora?
func is_busy() -> bool:
	return step in [Step.TO_DOOR, Step.SITTING, Step.GETTING_OUT]


func can_reach(v: Vehicle, door: int) -> bool:
	return step == Step.ON_FOOT and _npc.global_position.distance_to(v.door_point(door)) < REACH


# ------------------------------------------------------------------ entrar e sair

func put_in(v: Vehicle, door: int) -> void:
	car = v
	_begin(Step.TO_DOOR, door)
	_path = CarSteps.around(v, _npc.global_position, v.door_point(door))
	_i = 0
	_turn = 0.0
	_npc.rig.look_target = null


func take_out(door: int) -> void:
	_begin(Step.GETTING_OUT, door)
	_stand_by(HOLD)
	_npc.get_out(car.exit_spot(door))


func _begin(s: Step, door: int) -> void:
	step = s
	_t = 0.0
	_door = door
	car.visual.set_door(car.visual.door_of(door), true)
	AudioManager.play_sfx_3d("carro_porta_abre", car.door_point(door), -4.0)
	_held = true
	_player.set_control(false)
	_stand_by(CLEAR)


## Ventura vai para trás do vão da porta: `off` para fora da lataria e para trás do meio dele.
func _stand_by(off: Vector2) -> void:
	var side := 1.0 if _door == Vehicle.REAR_RIGHT else -1.0
	var at := car.to_global(Vector3(side * (car.dims.x * 0.5 + off.x), 0.0, car.rear_gap() + off.y))
	if WalkProbe.clear(_player.get_world_3d().direct_space_state, _player.global_position, at):
		_player.glide_to(at, 1.8)


func tick(delta: float) -> void:
	if step == Step.ON_FOOT:
		return
	if not is_instance_valid(car):
		drop()
		return
	_t += delta
	match step:
		Step.TO_DOOR:
			_player.face_towards(car.door_point(_door))
			if _i < _path.size() and _t < WALK_LIMIT:
				if _npc.drive(_path[_i], PACE, delta) < 0.12:
					_i += 1
				return
			_npc.face_point(_npc.global_position + (_npc.global_position - car.global_position).slide(Vector3.UP).project(car.global_transform.basis.x))
			_turn += delta
			if _turn > TURN:
				_sit()
		Step.SITTING:
			_guide_head()
			if _t > _npc.seating.time + 0.2:
				_finish(Step.ABOARD)
				boarded.emit()
		Step.GETTING_OUT:
			_player.face_towards(_npc.global_position)
			if _npc.seating != null:
				_guide_head()
				_t = 0.0
			elif _t > 0.35:
				_npc.rig.pose = "cuffed"
				_finish(Step.ON_FOOT)
				stepped_out.emit()


func _sit() -> void:
	step = Step.SITTING
	_t = 0.0
	_stand_by(HOLD)
	_npc.sit_in(car, _door)
	_npc.seating.pose = POSE


## A mão por cima da cabeça de quem passa pela porta.
func _guide_head() -> void:
	_player.face_towards(_npc.global_position)
	var p := _npc.head_position() + Vector3(0, 0.1, 0)
	var arm := "mao_e" if _door == Vehicle.REAR_RIGHT else "mao_d"
	_player.rig.reach = {arm: _player.rig.global_transform.affine_inverse() * p} if p.distance_to(_player.head_position()) < 1.1 else {}


func _finish(s: Step) -> void:
	step = s
	car.visual.set_door(car.visual.door_of(_door), false)
	AudioManager.play_sfx_3d("carro_porta", car.door_point(_door), -3.0)
	_let_go()


func _let_go() -> void:
	if not _held:
		return
	_held = false
	_player.glide_to(null)
	_player.rig.reach = {}
	_player.set_control(_player.health > 0.0)


## Desfaz na hora: a pessoa fica de pé onde está, fora do carro.
func drop() -> void:
	if is_instance_valid(car) and is_busy():
		car.visual.set_door(car.visual.door_of(_door), false)
	_let_go()
	if _npc.seating != null:
		var spot := car.exit_spot(_door) if is_instance_valid(car) else _npc.global_position
		_npc.stand_free()
		_npc.place(spot, _npc.rotation.y, false)
	step = Step.ON_FOOT
