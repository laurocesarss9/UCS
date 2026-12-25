class_name ServiceTrip
extends RoadTrip
## Viatura ou ambulância que vem atender: surge longe da vista, atravessa a cidade de sirene ligada, encosta e
## espera. Liberada, vira um carro do trânsito como os outros. Do que acontece na calçada (quem desce, quem é
## levado) cuida quem a chamou (SupportUnit).

signal arrived()

enum Phase { GOING, DOCKED, LEAVING }

const RUN := 150.0                       # de quantos metros sai, de preferência
const RUN_MIN := 60.0
const RUN_MAX := 330.0
const SORT_OUT := 45.0                   # surge a pelo menos isto do fim da rua, se ainda tiver de mudar de faixa (m)
const TRIES := 60                        # lugares que examina antes de aceitar um à vista
const QUIET := 48.0                      # perto assim a sirene cala e ficam só as luzes (m)
const ALIGN := 3.0                       # metros que anda para cada metro que ainda tem de ir para o lado
const ASKEW := 0.7                       # ao chegar, pode faltar isto para o lugar certo (m)
const FARTHER := 16.0                    # quanto passa do lugar, se alguém ao lado não a deixou encostar (m)
const STUCK := 5.0                       # presa por tanto tempo (s)...
const WALKABLE := 45.0                   # ... e a tão pouco do lugar (m): para ali mesmo
const CHANGE := 14.0                     # perto assim e ainda na faixa de dentro: para em fila dupla
const TOUGH := 40.0                      # em serviço, por mais que apanhe, o carro continua andando (Vehicle.least)

var kind := "viatura"
var phase := Phase.GOING
var stop_lane: Lane
var stop_at := 0.0                       # onde fica o meio do carro, em metros na faixa
var pull := 0.0                          # e quanto vai para a direita do meio dela
var siren := true                        # vem com o som ligado
var lost := false                        # saiu do caminho, e daqui não há outro
var crew := ""                           # quem vem nela
var crew_index := 0                      # e o lugar dessa pessoa na lista (Motorist.crew_look)
var rammed := false                      # Ventura bateu nela

var _way: LanePath = null
var _more := FARTHER                     # quanto ainda pode passar do lugar
var _t := 0.0


func _init(p_kind: String, lane: Lane, at: float, p_pull: float) -> void:
	kind = p_kind
	stop_lane = lane
	stop_at = at
	pull = p_pull
	real = true
	urgent = true
	needed = true


## Dá para chegar a esse ponto da faixa vindo de longe? Num trecho que começa na beira do mapa, ou aonde nenhuma rua
## leva, não há de onde sair.
static func has_way_in(net: RoadNetwork, l: Lane, at: float) -> bool:
	return not net.upstream(l, at, RUN_MIN, RUN_MAX).is_empty()


## Põe o carro na rua, longe e fora da vista. `anywhere`: se não houver um lugar assim, à vista mesmo. Falso se não
## conseguiu agora.
func set_out(traffic: Traffic, anywhere: bool = false) -> bool:
	var spots := traffic.net.upstream(stop_lane, stop_at, RUN_MIN, RUN_MAX)
	spots.sort_custom(func(a: Array, b: Array) -> bool: return absf(float(a[2]) - RUN) < absf(float(b[2]) - RUN))
	var half := VehicleCatalog.half_size(kind).z
	for i in mini(spots.size(), TRIES):
		var l: Lane = spots[i][0]
		if l.length < half * 2.0 + 2.0 or not traffic.may_appear(l.at(float(spots[i][1])), l.heading(float(spots[i][1])), half, false):
			continue
		if _start(traffic, l, float(spots[i][1])):
			return true
	if not anywhere:
		return false
	spots.sort_custom(func(a: Array, b: Array) -> bool:
		return (a[0] as Lane).at(a[1]).distance_to(traffic.center()) > (b[0] as Lane).at(b[1]).distance_to(traffic.center()))
	for spot: Array in spots:
		if _start(traffic, spot[0], float(spot[1])):
			return true
	return false


func _start(traffic: Traffic, l: Lane, at: float) -> bool:
	_way = LanePath.between(traffic.net, l, stop_lane)
	if _way == null or _way.keep.get(l.id, l) != l and l.length - at < SORT_OUT:
		return false
	return traffic.spawn(kind, l, at, self) != null


## Uma placa cujo motorista é quem vem nela.
func plate() -> int:
	var n := (Motorist.CREWS[kind] as Array).size()
	@warning_ignore("integer_division")
	return crew_index + n * (randi() % (VehicleCatalog.PLATES / n))


func vehicle() -> Vehicle:
	return car.body.awake if car != null else null


## Quantos metros faltam até onde vai parar (INF: fora do caminho).
func left() -> float:
	if car == null or _way == null or not _way.start.has(car.lane.id):
		return INF
	return _way.at(stop_lane, stop_at) - _way.at(car.lane, car.s)


# ------------------------------------------------------------------ na rua

func enter_street(c: TrafficCar) -> void:
	super(c)
	c.accel = 2.7
	c.headway = 0.9
	c.patience = 3.0
	var v := vehicle()
	v.least = TOUGH
	v.set_siren_mode(Vehicle.Siren.SOUND if siren else Vehicle.Siren.LIGHTS)


## Quer a faixa por onde o caminho segue e, perto do lugar, o meio-fio.
func wish() -> float:
	if phase != Phase.GOING:
		return car.side if is_docked() else 0.0
	var to := lane_wanted()
	if to != null and to != car.lane and car.lane.junction == null:
		return TrafficCar.across(car.lane, to)
	var d := left()
	return _pulling(d, pull) if not is_inf(d) and (car.lane == stop_lane or d < 30.0) else 0.0


func span() -> float:
	return left() + car.half.y + 1.0 if phase == Phase.GOING else INF


func think() -> float:
	blinker = 0
	match phase:
		Phase.DOCKED:
			car.side_to = car.side
			return 0.0
		Phase.LEAVING:
			if _t > 0.0:
				return 0.0
			# numa rua sem volta, vai até o fim e fica por lá até ninguém ver
			return maxf(car.lane.length - car.s - car.half.y - 1.0, 0.0) if car.lane.blind else INF
	var d := left()
	if is_inf(d):
		if car.lane.junction == null:
			_way = LanePath.between(car.traffic.net, car.lane, stop_lane)      # contornou alguma coisa: outro caminho
			lost = _way == null
			if not lost and not car.has_right():
				car.route.clear()
				car.traffic.extend(car)
		return INF
	if car.waiting > STUCK and d < WALKABLE and car.why != "vez":
		_dock_here()
		return 0.0
	if stop_lane.road == car.lane.road and stop_lane.dir.dot(car.lane.dir) > 0.9 and car.lane != stop_lane and car.lane.junction == null and _way.keep.get(car.lane.id) == stop_lane and d < CHANGE:
		stop_lane = car.lane                 # não deu para chegar à faixa do meio-fio
		pull = 0.0
	if car.lane == stop_lane and d < PULL_FROM:
		blinker = 1 if pull >= 0.0 else -1
		# alguém ao lado não a deixou encostar: segue mais um pouco
		var short := (absf(pull - car.side) - ASKEW) * ALIGN - d
		if short > 0.0 and _more > 0.0 and stop_at + short < stop_lane.length - car.half.y - 1.0:
			_more -= short
			stop_at += short
			d += short
	if _is_there(d):
		_dock_here()
		return 0.0
	return maxf(d, 0.0)


func _dock_here() -> void:
	stop_lane = car.lane
	stop_at = car.s
	pull = car.side
	car.v = 0.0
	car.a = 0.0
	phase = Phase.DOCKED
	vehicle().set_siren_mode(Vehicle.Siren.LIGHTS)
	arrived.emit()


func step(dt: float) -> void:
	if car.loose:
		return
	if phase == Phase.GOING:
		if siren and left() < QUIET:
			vehicle().set_siren_mode(Vehicle.Siren.LIGHTS)
	elif phase == Phase.LEAVING and _t > 0.0:
		_t = 0.0 if _way_out() else _t - dt


## Pode ir embora. `hurried`: com a sirene (a ambulância com alguém dentro).
func leave(hurried: bool = false) -> void:
	phase = Phase.LEAVING
	_t = LET_PASS
	urgent = hurried
	var v := vehicle()
	if v != null:
		v.set_siren_mode(Vehicle.Siren.SOUND if hurried else Vehicle.Siren.OFF)


func turn_at(l: Lane) -> Lane:
	return _way.turns.get(l.id) if _way != null and phase == Phase.GOING else null


func may_use(l: Lane) -> bool:
	return not l.blind or l == stop_lane


func lane_wanted() -> Lane:
	return _way.keep.get(car.lane.id) if _way != null and phase == Phase.GOING else null


func stops_here() -> bool:
	return phase == Phase.DOCKED or phase == Phase.GOING and car.lane == stop_lane


func is_docked() -> bool:
	return phase == Phase.DOCKED or phase == Phase.LEAVING and _t > 0.0
