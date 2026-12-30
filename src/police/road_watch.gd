class_name RoadWatch
extends Node
## Os olhos de Ventura no trânsito, ao volante da viatura: qual carro está na frente dele, pronto para receber a ordem
## de encostar (`target`), e quem anda fora da regra. Uma infração só conta depois de um tempo à vista.

signal noticed(car: TrafficCar, habit: Motorist.Habit)

const TICK := 0.1
const SIGHT := 46.0                    # até onde percebe uma infração (m)
const CONE := 0.28                     # cosseno de quanto o olhar abre para cada lado
const NOTICE := 0.8                    # segundos à vista até ter certeza
const MEMORY := 40.0                   # e por quanto tempo guarda que viu (s)
const FAR := 38.0                      # o alvo está no máximo a isto, de para-choque a para-choque (m)
const FAR_NOTED := 55.0                # quem ele viu errar, um pouco mais longe
const WIDE := 4.6                      # e a isto para o lado
const WIDE_NOTED := 8.5
const KEEP := 10.0                     # vantagem de quem já era o alvo (m)

var road: RoadDuty
var target: TrafficCar = null          # quem encosta se Ventura mandar agora
var noted: Dictionary = {}             # TrafficCar → {habit, until}

var _seen: Dictionary = {}             # TrafficCar → segundos à vista fazendo algo errado
var _t := 0.0


func setup(r: RoadDuty) -> void:
	name = "Olhar"
	road = r


## A viatura que Ventura dirige agora; nulo a pé ou noutro carro.
func patrol_car() -> Vehicle:
	var car := road.director.player.ride
	return car if car != null and car.has_siren() and car.driver == road.director.player else null


## O que Ventura viu este carro fazer (NONE: nada).
func fault_of(c: TrafficCar) -> Motorist.Habit:
	return noted[c].habit if noted.has(c) else Motorist.Habit.NONE


func reset() -> void:
	target = null
	noted.clear()
	_seen.clear()


func _physics_process(delta: float) -> void:
	_t += delta
	if _t < TICK:
		return
	var dt := _t
	_t = 0.0
	var me := patrol_car()
	var traffic := Traffic.current
	if me == null or traffic == null or not road.director.active or not road.director.on_duty():
		target = null
		return
	for c: TrafficCar in noted.keys():
		if not traffic.cars.has(c) or traffic.now > float(noted[c].until):
			noted.erase(c)
	for c: TrafficCar in _seen.keys():
		if not traffic.cars.has(c):
			_seen.erase(c)
	_watch(me, traffic, dt)
	target = _pick(me, traffic)


func _watch(me: Vehicle, traffic: Traffic, dt: float) -> void:
	var fwd := -me.global_transform.basis.z
	for c in traffic.cars:
		if c.habit == Motorist.Habit.NONE or noted.has(c) or not can_stop(c):
			continue
		var to := c.position() - me.global_position
		var d := to.length()
		if d > SIGHT or d > 6.0 and to.dot(fwd) < d * CONE or c.offence() == Motorist.Habit.NONE:
			_seen.erase(c)
			continue
		_seen[c] = float(_seen.get(c, 0.0)) + dt
		if _seen[c] < NOTICE or not _in_view(me, c):
			continue
		_seen.erase(c)
		noted[c] = {"habit": c.habit, "until": traffic.now + MEMORY}
		noticed.emit(c, c.habit)


## Dá para mandar este carro encostar? Ônibus de linha, serviço, quem acabou de bater e quem já está saindo do mapa, não.
static func can_stop(c: TrafficCar) -> bool:
	return not c.long and (c.trip == null or c.trip.stoppable) and not c.loose and not c.tended and not Motorist.CREWS.has(c.kind) \
		and c.lane.edge != 1


## Ventura enxerga este carro, até `far` metros? A menos de `near`, conta mesmo fora da imagem: dá para ouvir o motor.
static func can_see(player: Player, c: TrafficCar, far: float, near: float) -> bool:
	var to := c.position() + Vector3(0, 1.1, 0)
	var d := player.global_position.distance_to(to)
	var cam := WorldRegistry.camera
	if d > far or d > near and cam != null and not cam.is_position_in_frustum(to):
		return false
	var q := PhysicsRayQueryParameters3D.create(player.global_position + Vector3(0, 1.5, 0), to, 1)
	return player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _in_view(me: Vehicle, c: TrafficCar) -> bool:
	var q := PhysicsRayQueryParameters3D.create(me.global_position + Vector3(0, 1.5, 0), c.position() + Vector3(0, 1.1, 0), 1)
	return me.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## O carro logo à frente, no mesmo rumo; de preferência um que ele viu errar.
func _pick(me: Vehicle, traffic: Traffic) -> TrafficCar:
	var back := me.global_transform.affine_inverse()
	var fwd := -me.global_transform.basis.z
	var best: TrafficCar = null
	var score := INF
	for c in traffic.cars:
		var known := noted.has(c)
		var at := back * c.position()
		var gap := -at.z - me.dims.z * 0.5 - c.half.y
		if gap < -1.0 or gap > (FAR_NOTED if known else FAR) or absf(at.x) > (WIDE_NOTED if known else WIDE):
			continue
		if not can_stop(c) or c.forward().dot(fwd) < 0.6:
			continue
		var cost := gap + absf(at.x) * 4.0 - (30.0 if known else 0.0) - (KEEP if c == target else 0.0)
		if cost < score and _in_view(me, c):
			score = cost
			best = c
	return best
