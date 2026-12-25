class_name PullOver
extends RoadTrip
## Alguém que a polícia mandou encostar. Leva um instante para entender que é com ele, dá a seta, vai para a faixa do
## meio-fio e procura onde parar: nesta rua, se ainda couber, ou na próxima. Num sinal fechado, espera o verde, a não
## ser que repitam a ordem ou toquem a sirene atrás dele. Fica com o pisca-alerta ligado; liberado, volta a ser um carro
## comum. Da conversa cuida quem mandou parar (TrafficStop).

signal arrived()

enum Phase { GOING, DOCKED, LEAVING }

const SOFT := 2.4                      # freia assim para encostar (m/s²)
const MARGIN := 5.0                    # e deixa esta folga até o lugar (m)
const ALIGN := 3.2                     # metros que anda para cada metro que vai para o lado
const FARTHER := 9.0                   # procura a partir daí, um pouco adiante (m)
const REACH := 24.0
const CORNER := 6.0                    # não para mais perto que isto da esquina (m)
const PICKY := 14.0                    # por tanto tempo recusa lugar ruim, como em cima da faixa (s)
const STUCK := 5.0                     # alguma coisa fechou o caminho: para ali mesmo (s)...
const QUEUE := 45.0                    # ... mas numa fila de sinal espera ela andar, mais que o vermelho mais longo
const WAVED := 26.0                    # de quão perto a sirene o faz avançar o sinal (m)
const SLOW := 0.86                     # vai mais devagar que o costume
const DISMOUNT := 0.35                 # de moto, mais esta folga até o meio-fio: é por ali que se desce (m)

var phase := Phase.GOING
var notice := 1.0                      # segundos até entender que é com ele
var skip := 0                          # quantas ruas ainda passa antes de parar (tem quem demore)
var anywhere := false                  # já mandaram duas vezes: serve qualquer lugar junto ao meio-fio
var quiet := false                     # quer sumir de vista: sem seta nem pisca-alerta

var _spot: Curb = null
var _t := 0.0                          # segundos procurando; na saída, quanto ainda espera uma brecha
var _shut_t := 0.0                     # e há quantos alguma coisa fecha o caminho, sem contar a espera no sinal


func _init() -> void:
	real = true
	needed = true
	deaf = true
	late = true


func enter_street(c: TrafficCar) -> void:
	super(c)
	signals = not quiet
	c.pace = minf(c.pace, SLOW)
	c.alarm = 0.0
	if not c.has_right() and c.route.any(func(l: Lane) -> bool: return l.edge == 1):
		c.route.clear()                      # ia embora do mapa: escolhe outra rua
		c.traffic.extend(c)


func vehicle() -> Vehicle:
	return car.body.awake if car != null else null


## Já entendeu e está obedecendo?
func is_obeying() -> bool:
	return phase == Phase.GOING and notice <= 0.0


# ------------------------------------------------------------------ o que o motorista pergunta

func think() -> float:
	blinker = 0
	match phase:
		Phase.DOCKED:
			blinker = 2
			car.side_to = car.side
			return 0.0
		Phase.LEAVING:
			blinker = -1 if car.side > 0.0 else 1
			if _t > 0.0:
				car.side_to = car.side
				return 0.0
			return INF
	if notice > 0.0:
		return INF
	blinker = 1
	var last := INF
	if car.lane.edge == 1:                   # sem outro caminho, veio para a rua que sai do mapa: para antes da borda
		skip = 0
		last = maxf(car.lane.inside - car.half.y - car.s, 0.0)
		if _is_there(last):
			dock()
			return 0.0
	if car.lane.junction != null or skip > 0 or car.corridor != null or car.lane != LanePath.curbside(car.lane):
		return last                          # de moto, entre duas filas: antes, volta para a faixa
	if _spot == null or _spot.lane != car.lane or _spot.at < car.s - 1.0:
		_spot = _look_for_spot()
	if _spot == null:
		if anywhere and car.v < 0.3 and car.s > car.half.y and not car.barred and not car.has_right():
			dock()                           # parado numa fila: ali mesmo
			return 0.0
		return last                          # não cabe mais nesta rua: na próxima
	var left := _spot.at - car.s
	_ease_in(left, _spot.pull)
	if _is_there(left):
		dock()
		return 0.0
	return maxf(left, 0.0)


func _look_for_spot() -> Curb:
	var l := car.lane
	var half := car.half + Vector2(DISMOUNT if car.bike else 0.0, 0.0)
	var pull := car.traffic.room_of(l).y - half.x
	var near := car.s + car.v * car.v / (2.0 * SOFT) + MARGIN + ALIGN * absf(pull - car.side)
	var far := minf(l.inside - car.half.y - (1.0 if anywhere else CORNER), near + REACH)
	if near > far:
		return null
	var c := Curb.find(car.traffic, l, minf(near + FARTHER, far), half, near, far)
	return c if c.cost < (Curb.COSTS.travessia if _t < PICKY and not anywhere else INF) else null


func lane_wanted() -> Lane:
	return LanePath.curbside(car.lane) if is_obeying() else null


## Havendo outra rua, não pega a que sai do mapa.
func turn_at(l: Lane) -> Lane:
	var inside := l.next.filter(func(t: Lane) -> bool: return t.next[0].goes_on)
	return inside.pick_random() if inside.size() < l.next.size() and not inside.is_empty() else null


func stops_here() -> bool:
	return phase == Phase.DOCKED or phase == Phase.GOING and _spot != null and _spot.lane == car.lane


func is_docked() -> bool:
	return phase == Phase.DOCKED or phase == Phase.LEAVING and _t > 0.0


## Parado num cruzamento, já mandaram duas vezes ou a viatura toca a sirene logo atrás.
func is_waved_on() -> bool:
	if not is_obeying() or anywhere:
		return is_obeying()
	for m in car.traffic.sirens:
		var at := m.local(car.position())
		if m.loud and at.y > 0.0 and at.y < WAVED and absf(at.x) < 6.0 and m.fwd.dot(car.forward()) > 0.5:
			return true
	return false


# ------------------------------------------------------------------ andamento

func step(dt: float) -> void:
	if car.loose:
		return
	match phase:
		Phase.GOING:
			if notice > 0.0:
				notice -= dt
				return
			_t += dt
			_shut_t = _shut_t + dt if car.waiting > 0.0 and not car.barred and car.why in ["veículo", "gente", "sem saída"] else 0.0
			if _shut_t > STUCK or car.waiting > QUEUE:
				dock()
			if skip > 0 and car.lane.junction != null and car.s < car.v * dt * 1.5:
				skip -= 1
		Phase.LEAVING:
			_t = 0.0 if _t > 0.0 and _way_out() else maxf(_t - dt, 0.0)
			if _t <= 0.0 and absf(car.side) < 0.5:
				car.traffic.end_trip(car)


## Para onde está.
func dock() -> void:
	phase = Phase.DOCKED
	car.v = 0.0
	car.a = 0.0
	arrived.emit()


## Pode ir.
func leave() -> void:
	phase = Phase.LEAVING
	needed = false
	_t = LET_PASS
