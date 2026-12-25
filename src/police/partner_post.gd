class_name PartnerPost
extends RefCounted
## Onde o parceiro se põe em cada ocorrência: atrás de quem foi abordado, na calçada numa parada de carro ou de moto, ao
## lado de quem resiste à algema, com a segunda pessoa ferida, junto de quem ficou sob custódia. Sempre fora do quadro da conversa e
## nunca na pista.
##
## Um posto é {key, pos, look, ref}: o lugar, para onde olha e o centro da cena; `pose`, `run` (vai correndo) e `done` (a
## cada tique, com os segundos parado ali) são opcionais.

const MOVED := 1.4                     # a cena andou mais que isto: escolhe de novo (m)
## Lugares possíveis, do melhor ao pior, em (para a frente, para o lado) de Ventura olhando para a pessoa: contados a
## partir dela...
const THERE: Array[Vector2] = [Vector2(1.75, 1.45), Vector2(1.75, -1.45), Vector2(0.3, 2.0), Vector2(0.3, -2.0)]
## ... e a partir dele.
const HERE: Array[Vector2] = [Vector2(-1.9, 1.4), Vector2(-1.9, -1.4), Vector2(-2.4, 0.0), Vector2(-0.3, 1.9), Vector2(-0.3, -1.9)]
const ALONE := 7.0                     # Ventura mais longe que isto da pessoa (m)
const HELD := [Encounter.Phase.HELD, Encounter.Phase.TALKING]

var partner: Partner
var director: PoliceDirector
var player: Player
var last := {}                         # o posto em que está
var _patient: NPC                      # de quem está cuidando num atropelamento


func _init(p: Partner) -> void:
	partner = p
	director = p.director
	player = p.player


## O posto para o que está acontecendo agora. Vazio: nenhum, acompanha Ventura.
func pick() -> Dictionary:
	if director.struggle != null:
		return _beside("disputa", director.struggle.npc.global_position, "cuffing")
	var e := director.encounter
	if e != null and is_instance_valid(e.npc) and HELD.has(e.phase):
		return _flank("abordagem%d" % e.get_instance_id(), e.npc.global_position, true)
	var c := director.custody
	if c != null and c.needs_guard():
		return _at_door(c.ride.car) if c.ride.is_aboard() else _beside("custodia", c.npc.global_position)
	var s := director.road.stop
	if s != null and is_instance_valid(s.car) and s.chase == null and not s.is_handed_over() and s.phase != TrafficStop.Phase.ORDERED:
		return _by_car(s.car, s.curb_side()) if s.rider == null else _by_bike(s)
	var a := director.road.accident
	if a != null:
		return _help_with(a)
	if DialogueManager.is_active():
		for who: Variant in DialogueManager.participants.values():
			if who is Node3D and is_instance_valid(who) and who != player and who != partner.npc:
				return _flank("conversa", (who as Node3D).global_position, false)
	return {}


## De lado e um pouco atrás: da pessoa parada (`beyond`), ou de Ventura, numa conversa.
func _flank(key: String, at: Vector3, beyond: bool) -> Dictionary:
	if not last.is_empty() and last.key == key and (last.ref as Vector3).distance_to(at) < MOVED:
		return last
	var me := player.global_position
	var dir := (at - me) * Vector3(1, 0, 1)
	dir = dir.normalized() if dir.length() > 0.1 else -player.global_transform.basis.z
	var side := Vector3(-dir.z, 0.0, dir.x)
	if (partner.npc.global_position - me).dot(side) < 0.0:
		side = -side
	var space := _space()
	var in_road := director.layout.is_road(me)
	var alone := me.distance_to(at) > ALONE            # Ventura ainda vem vindo: fica com a pessoa
	for from: Vector3 in ([at] if alone else ([at, me] if beyond else [me, at])):
		for o in (THERE if from == at else HERE):
			var p := from + dir * o.x + side * o.y
			if (in_road or not director.layout.is_road(p)) and WalkProbe.clear(space, from, p):
				return {"key": key, "pos": _floor(p), "look": at, "ref": at}
	return {"key": key, "pos": at - dir if alone else me - dir * 0.9, "look": at, "ref": at}         # apertado: junto de um deles


## Colado na pessoa, do outro lado dela; com ela junto de uma parede ou de um carro, do lado em que ele couber e que dê
## para alcançar: rente demais à parede, ele não chegaria reto e daria a volta na quadra.
func _beside(key: String, at: Vector3, pose: String = "idle") -> Dictionary:
	if not last.is_empty() and last.key == key and (last.ref as Vector3).distance_to(at) < 0.3:
		return last
	var dir := (at - player.global_position) * Vector3(1, 0, 1)
	dir = dir.normalized() if dir.length() > 0.1 else Vector3.FORWARD
	var side := Vector3(-dir.z, 0.0, dir.x)
	var gap := 0.62 if pose != "idle" else 0.95
	var pos := at
	for o: Vector2 in [Vector2(0.35, gap), Vector2(0.35, -gap), Vector2(gap, 0.0), Vector2(-0.35, gap), Vector2(-0.35, -gap)]:
		pos = _floor(at + dir * o.x + side * o.y)
		if partner.npc.fits_at(pos) and WalkProbe.clear(_space(), at, pos):
			break
	return {"key": key, "pos": pos, "look": at, "ref": at, "pose": pose, "run": pose != "idle"}


## De guarda na porta de trás da viatura, de costas para ela, do lado da calçada.
func _at_door(car: Vehicle) -> Dictionary:
	var side := 1.0
	var at := Vector3.ZERO
	for s: float in [1.0, -1.0]:
		at = car.to_global(Vector3(s * (car.dims.x * 0.5 + 0.55), 0.0, car.seat(Vehicle.REAR_RIGHT).z))
		side = s
		if not director.layout.is_road(at):
			break
	return {"key": "custodia_carro", "pos": _floor(at), "look": at + car.global_transform.basis.x * side * 5.0, "ref": car.global_position, "pose": "arms_crossed"}


## Parada de carro: do lado da calçada, na altura da porta de trás; se Ventura foi por ali, atrás do carro.
func _by_car(car: Vehicle, curb: float) -> Dictionary:
	var half := car.dims * 0.5
	var same := car.to_local(player.global_position).x * curb > half.x * 0.5
	var at := Vector3(curb * half.x * 0.7, 0.0, half.z + 0.75) if same else Vector3(curb * (half.x + 0.6), 0.0, half.z * 0.42)
	return {"key": "parada%s" % same, "pos": _floor(car.to_global(at)), "look": car.to_global(Vector3(0.0, 0.0, car.seat(0).z)), "ref": car.global_position}


## Parada de moto: espera na calçada, atrás dela; com a pessoa já de pé, fica do outro lado dela. Quando ela volta para a
## moto, ele não sai do lugar.
func _by_bike(s: TrafficStop) -> Dictionary:
	if s.phase == TrafficStop.Phase.BACK:
		return last
	if is_instance_valid(s.npc) and s.npc.seating == null:
		return _flank("parada_a_pe", s.npc.global_position, true)
	var half := s.car.dims * 0.5
	return {"key": "parada_moto", "pos": _floor(s.car.to_global(Vector3(s.curb_side() * (half.x + 1.1), 0.0, half.z + 0.6))),
		"look": s.car.global_position, "ref": s.car.global_position}


## Atropelamento: enquanto Ventura cuida de uma pessoa, ele cuida da outra.
func _help_with(a: Accident) -> Dictionary:
	var v := a.spare_victim(_patient if is_instance_valid(_patient) else null)
	_patient = v
	if v == null:
		return _flank("socorro", a.place, false)
	var post := _beside("socorro%d" % v.get_instance_id(), v.global_position, "tend")
	post["done"] = func(seconds: float) -> void:
		if seconds > Accident.HELP_TIME and is_instance_valid(a):
			a.helped_by_partner(v)
	return post


func _space() -> PhysicsDirectSpaceState3D:
	return partner.npc.get_world_3d().direct_space_state


func _floor(p: Vector3) -> Vector3:
	var y: Variant = WalkProbe.ground_y(_space(), p)
	return Vector3(p.x, float(y), p.z) if y != null else p
