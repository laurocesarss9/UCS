class_name BusBoarding
extends RefCounted
## Uma parada de ônibus com gente: quem espera por aquela linha faz fila junto à lataria e sobe pela porta da frente,
## um de cada vez; quem chegou desce pela do meio e segue pela calçada. São moradores da agenda (os que voltam do
## trabalho em outro bairro) e gente de passagem. As pessoas são conduzidas daqui (NPC.drive) e, no fim, devolvidas.

const PACE := 1.25                     # m/s
const MOST_UP := 6
const MOST_DOWN := 4
const REACH := 5.0                     # quem espera a até tantos metros do abrigo
const QUEUE := 0.62                    # de um na fila ao seguinte (m)
const OFF := 0.5                       # e da fila à lataria
const DEEP := 1.7                      # some dentro do ônibus depois de andar isto no corredor

## Etapas de quem sobe: a fila, a porta, os degraus, o corredor. E a de quem desce ao pisar na calçada.
const IN_LINE := 0
const DOOR := 1
const AISLE := 4
const ON_WALK := 3


class Rider:
	var npc: NPC
	var cid := -1                      # morador da agenda, ou −1
	var path: Array[Vector3] = []
	var i := 0
	var wait := 0.0
	var from := Vector3.ZERO           # onde esperava


var service: BusService
var trip: BusTrip
var stop: BusNetwork.Stop
var up := 0                            # quantos subiram e desceram aqui
var down := 0

var _crowd: Crowd
var _coming: Array[Dictionary] = []    # quem vai descer: {cid} ou {row}
var _up: Array[Rider] = []
var _down: Array[Rider] = []


## Criada com o ônibus ainda chegando: dá tempo de montar o corpo de quem vai descer.
func _init(s: BusService, t: BusTrip, st: BusNetwork.Stop) -> void:
	service = s
	trip = t
	stop = st
	_crowd = s.traffic.crowd
	if _crowd == null or not _crowd.enabled:
		return
	if _crowd.routine != null:
		for cid in _crowd.routine.back_at_stop(st.id).slice(0, MOST_DOWN):
			_coming.append({"cid": cid})
	var some := roundi(2.6 * _crowd.activity_factor() * s.rng.randf())
	for k in mini(mini(some, _crowd.target_population() + 2 - _crowd.active.size()), MOST_DOWN - _coming.size()):
		_coming.append({"row": _crowd.random_row(_district())})
	for c in _coming:
		HumanoidMesh.request(_look(c))


func _district() -> String:
	return String(service.traffic.layout.ambient_spots[stop.first_spot].district)


func _look(c: Dictionary) -> Dictionary:
	return _crowd.routine.look_of(int(c.cid)) if c.has("cid") else _crowd.appearance_of_row(int(c.row))


## Vale a pena parar? Sempre que alguém vai descer ou está esperando esta linha; sem ninguém, às vezes.
func is_worth_it() -> bool:
	return not _coming.is_empty() or not waiting().is_empty() or service.rng.randf() < 0.5


## Quem está no ponto à espera desta linha. Cada pessoa tem a sua, entre as que param ali.
func waiting() -> Array[NPC]:
	var out: Array[NPC] = []
	if _crowd == null:
		return out
	for n in _crowd.people_near(stop.pos, REACH):
		if n.is_busy() or n.held or n.scene != null or n.is_walking() or n.is_dodging() or _stop_of(n) != stop.id:
			continue
		if stop.lines[absi(n.person_seed) % stop.lines.size()] == trip.line:
			out.append(n)
	return out


func _stop_of(n: NPC) -> int:
	if n.citizen_id >= 0:
		return _crowd.routine.stop_of(n.citizen_id)
	return int(service.traffic.layout.ambient_spots[n.spot_index].get("stop", -1)) if n.spot_index >= 0 else -1


# ------------------------------------------------------------------ portas abertas

func open() -> void:
	var xf := trip.car.transform()
	var z := -service.net.front_door
	var door := xf * Vector3(_beside(), _walk_y(), z)
	var who := waiting()
	who.sort_custom(func(a: NPC, b: NPC) -> bool: return a.global_position.distance_squared_to(door) < b.global_position.distance_squared_to(door))
	for n in who.slice(0, MOST_UP):
		if not n.take_over(service):
			continue
		var r := Rider.new()
		r.npc = n
		r.cid = n.citizen_id
		r.from = n.global_position
		if n.is_seated():
			n.stand_up()
			r.wait = 0.6
		elif not n.has_umbrella():
			n.rig.pose = "idle"
		r.path = [door, door]
		r.path.append_array(_steps(xf, z))
		r.path.append(xf * Vector3(0.0, service.floor_y, z + DEEP))
		_up.append(r)


## Do degrau de baixo ao corredor, na porta que fica em `z`.
func _steps(xf: Transform3D, z: float) -> Array[Vector3]:
	var low := service.step_y
	return [xf * Vector3(1.02, low, z), xf * Vector3(0.62, (low + service.floor_y) * 0.5, z), xf * Vector3(0.12, service.floor_y, z)]


## Do meio do ônibus a quem está na fila.
func _beside() -> float:
	return service.net.half.x + BusNetwork.CURB_GAP + OFF


func _walk_y() -> float:
	return service.traffic.layout.sidewalk_h


func step(dt: float) -> void:
	var xf := trip.car.transform()
	var free := _up.all(func(r: Rider) -> bool: return r.i == IN_LINE or r.i > AISLE)
	var rank := 0
	for r: Rider in _up.duplicate():
		if not _is_mine(r):
			_up.erase(r)
			continue
		if r.i == IN_LINE:
			rank += 1
			r.path[IN_LINE] = xf * Vector3(_beside(), _walk_y(), -service.net.front_door + QUEUE * rank)
		if not _walk(r, dt):
			continue
		if r.i == IN_LINE and not (rank == 1 and free):
			r.npc.set_current_speed(0.0)
			r.npc.face_point(r.path[DOOR])
		elif r.i + 1 < r.path.size():
			r.i += 1
			free = false
			if r.i == AISLE - 1:
				r.npc.set_umbrella(false)
		else:
			_up.erase(r)
			_ride(r)
	for r: Rider in _down.duplicate():
		if not _is_mine(r):
			_down.erase(r)
		elif _walk(r, dt):
			r.i += 1
			if r.i >= r.path.size():
				_down.erase(r)
				_set_free(r)
	if not _coming.is_empty() and _down.all(func(r: Rider) -> bool: return r.i >= ON_WALK):
		_let_out(_coming.pop_front(), xf)


## Ainda está nas mãos do embarque? (a multidão pode ter sido refeita no meio, num corte de cena)
func _is_mine(r: Rider) -> bool:
	return is_instance_valid(r.npc) and r.npc.busy_by == service and r.npc.visible


## Anda até o ponto da vez. Verdadeiro ao chegar.
func _walk(r: Rider, dt: float) -> bool:
	r.wait -= dt
	if r.wait > 0.0 or r.npc.is_dodging():
		return false
	var to := r.path[r.i]
	var p := WorldRegistry.player
	if p != null:
		var d := p.global_position - r.npc.global_position
		if d.length() < 0.75 and d.dot(to - r.npc.global_position) > 0.0:
			r.npc.set_current_speed(0.0)        # Ventura está na frente da porta
			return false
	return r.npc.drive(to, PACE, dt) < 0.06


func _let_out(who: Dictionary, xf: Transform3D) -> void:
	var z := -service.net.mid_door
	var from := xf * Vector3(0.05, service.floor_y, z + 0.3)
	var yaw := xf.basis.get_euler().y - PI * 0.5        # de frente para a porta
	var r := Rider.new()
	if who.has("cid"):
		r.cid = int(who.cid)
		r.npc = _crowd.routine.alight(r.cid, from, yaw)
		if r.npc == null:
			return
	else:
		r.npc = _crowd.borrow(_look(who), _district())
		r.npc.appearance_row = int(who.row)
		r.npc.place(from, yaw, false)
	r.npc.take_over(service)
	r.npc.set_pose("idle")
	r.path = _steps(xf, z)
	r.path.reverse()
	r.path.append(xf * Vector3(_beside(), _walk_y(), z))
	r.path.append(xf * Vector3(_beside() + service.rng.randf_range(0.6, 1.3), _walk_y(), z + service.rng.randf_range(-0.9, 0.9)))
	_down.append(r)


## Entrou: o morador só volta à rua na hora em que a agenda o traz de volta.
func _ride(r: Rider) -> void:
	up += 1
	service.stats.subiram += 1
	if r.cid >= 0:
		_crowd.routine.board(r.cid)
	_crowd.dismiss(r.npc, false)


func _set_free(r: Rider) -> void:
	down += 1
	service.stats.desceram += 1
	_crowd.reattach(r.npc)
	if r.cid < 0:
		_crowd.refresh_umbrella(r.npc)


func is_done() -> bool:
	return _coming.is_empty() and _up.is_empty() and _down.is_empty()


## As portas vão fechar: quem ainda está na fila volta a esperar; quem está nos degraus termina. Numa batida, vão todos
## para a calçada.
func cancel() -> void:
	_coming.clear()
	for r in _up:
		if not _is_mine(r):
			continue
		if r.i > DOOR and not trip.car.loose:
			_ride(r)
			continue
		if r.i > DOOR:
			r.npc.place(r.path[DOOR], r.npc.rotation.y, false)
		var sat := not r.npc._seat.is_empty()
		r.npc.hand_back()
		if not sat:
			r.npc.walk_to(r.from, 1.1, r.npc.home_pose)
	for r in _down:
		if _is_mine(r):
			if r.i <= ON_WALK:
				r.npc.place(r.path[ON_WALK], r.npc.rotation.y, false)
			_set_free(r)
	_up.clear()
	_down.clear()
