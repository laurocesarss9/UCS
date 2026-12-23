class_name BusTrip
extends RefCounted
## Um ônibus em serviço numa linha. Longe do jogador é só uma conta: quantos metros já andou. Perto, há um TrafficCar
## na rua (`car`), que anda como os outros e consulta a viagem para saber por onde seguir, em que faixa ficar e onde
## encostar. No ponto ele para com a porta da frente junto ao totem, abre as portas, espera quem sobe e quem desce
## (BusBoarding), fecha e sai.

enum Phase { ROAD, OPENING, OPEN, CLOSING }

const Lane := RoadNetwork.Lane
const CRUISE := 0.5                    # longe: fração do limite da rua que ele faz, contando sinais e paradas
const CRUISE_TURN := 3.2
const REST := [12.0, 35.0]             # no ponto final, fora do mapa (s)
const DECIDE := 75.0                   # a esta distância do ponto resolve se para (m)
const PULL_FROM := 19.0                # a esta começa a encostar, e mais cedo quanto mais tiver de ir para o lado
const PULL_MORE := 3.6
const PULL_END := 6.0                  # perto assim já está junto do meio-fio, só endireitando
const GIVE_UP := 11.0                  # perto assim e ainda na outra faixa: perdeu o ponto
const THERE := 0.6                     # folga para considerar que chegou
const PASSED := 1.5
const DOOR_TIME := 0.9
const STAY := [4.5, 8.5]               # portas abertas, no mínimo (s)
const LONGEST := 28.0                  # e no máximo
const LET_PASS := 7.0                  # quanto espera uma brecha para sair da baia (s)

var service: BusService
var line: BusNetwork.Line
var number := 0                        # qual ônibus da linha
var at := 0.0                          # metros andados na linha (meio do ônibus)
var car: TrafficCar = null
var phase := Phase.ROAD
var retiring := false                  # recolhe à garagem assim que sair de vista
var blinker := 0
var served := 0                        # pontos atendidos (testes)

var _next := -1                        # próximo ponto da linha
var _stops := false                    # vai parar nele
var _asked := false                    # já resolveu
var _astray := false                   # saiu da linha para contornar alguma coisa
var _t := 0.0
var _stay := 0.0
var _rest := 0.0
var _boarding: BusBoarding = null


func _init(s: BusService, l: BusNetwork.Line, n: int, from: float) -> void:
	service = s
	line = l
	number = n
	at = from


## Placa cuja fileira no letreiro é a desta linha (ver vehicle_surface.gdshaderinc).
func plate() -> int:
	var rows := range(line.index, BusService.SIGN_ROWS, service.net.lines.size())
	return int(rows[number % rows.size()]) + BusService.SIGN_ROWS * (number / rows.size())


# ------------------------------------------------------------------ longe

func drift(dt: float) -> void:
	if _rest > 0.0:
		_rest -= dt
		return
	var l: Lane = line.spot(at)[0]
	at += dt * (CRUISE_TURN if l.junction != null else l.speed * CRUISE)
	if at < line.length:
		return
	if line.loop:
		at -= line.length
	else:
		at = 0.0
		_rest = service.rng.randf_range(REST[0], REST[1])


func is_resting() -> bool:
	return _rest > 0.0


# ------------------------------------------------------------------ na rua

func enter_street(c: TrafficCar) -> void:
	car = c
	phase = Phase.ROAD
	_seek()


func leave_street() -> void:
	_cancel()
	car = null
	if at >= line.length - 2.0 and not line.loop:
		at = line.length


## Próximo ponto a uma distância em que ainda dá para parar.
func _seek() -> void:
	_next = -1
	_forget()
	var best := INF
	for i in line.stops.size():
		var gap := line.ahead(at + service.net.front_door, line.marks[i])
		if gap > 9.0 and gap < best:
			best = gap
			_next = i


func _forget() -> void:
	_asked = false
	_stops = false
	if _boarding != null:
		_boarding.cancel()
		_boarding = null


func _pass() -> void:
	_forget()
	_next += 1
	if _next >= line.stops.size():
		_next = 0 if line.loop else -1


func gap() -> float:
	return line.ahead(at + service.net.front_door, line.marks[_next]) if _next >= 0 else INF


func stop() -> BusNetwork.Stop:
	return line.stops[_next] if _next >= 0 else null


## O motorista pergunta: quantos metros faltam até onde tem de parar? INF: nada o segura; 0: fica onde está.
func think() -> float:
	blinker = 0
	if car.limping or not line.start.has(car.lane.id):
		_astray = true
		return INF                              # amassado, ou contornando uma rua fechada
	at = float(line.start[car.lane.id]) + car.s
	if _astray:
		_astray = false
		_seek()                                 # de volta à linha, talvez alguns pontos adiante
	if phase != Phase.ROAD:
		car.side_to = stop().pull
		blinker = 1 if phase != Phase.CLOSING else -1
		return 0.0
	if _next < 0:
		return INF
	var left := gap()
	if left < -PASSED:
		_pass()
		return INF
	if not _asked and left < DECIDE:
		_asked = true
		_boarding = BusBoarding.new(service, self, stop())
		_stops = _boarding.is_worth_it()
	if not _stops:
		return INF
	var st := stop()
	if car.lane != st.lane:
		var coming := car.lane.junction != null and car.lane.next[0] == st.lane     # o ponto é logo depois da esquina
		if left < GIVE_UP and not coming:
			_stops = false
		return left if coming or car.route.has(st.lane) else INF
	var from := PULL_FROM + PULL_MORE * st.pull
	car.side_to = st.pull * (1.0 - smoothstep(PULL_END, from, left))
	if left < from + 10.0:
		blinker = 1
	if left < THERE and car.v < 0.12:
		car.v = 0.0
		_open()
		return 0.0
	return maxf(left, 0.0)


## Em que faixa precisa estar: a do ponto, se vai parar nesta rua; senão, a que leva adiante. Nulo fora da linha.
func lane_wanted() -> Lane:
	if not line.keep.has(car.lane.id):
		return null
	if _next >= 0 and (_stops or not _asked):
		var st := stop()
		if line.start[st.lane.id] == line.start[car.lane.id] and gap() > GIVE_UP:
			return st.lane
	return line.keep[car.lane.id]


## Vai parar antes do fim da faixa em que está? (não pede a vez no cruzamento seguinte)
func stops_here() -> bool:
	return phase != Phase.ROAD or _stops and car.lane == stop().lane


## Parado no ponto?
func is_docked() -> bool:
	return phase != Phase.ROAD


## Fora da linha, contornando alguma coisa?
func is_lost() -> bool:
	return car != null and not car.loose and not car.tended and not line.start.has(car.lane.id)


# ------------------------------------------------------------------ portas

func _open() -> void:
	phase = Phase.OPENING
	_t = 0.0
	_stay = service.rng.randf_range(STAY[0], STAY[1])
	service.hiss(car)


## A cada passo de física, enquanto está na rua.
func step(dt: float) -> void:
	if car.loose:
		_cancel()
		return
	if phase == Phase.ROAD:
		return
	_t += dt
	match phase:
		Phase.OPENING:
			car.body.open = smoothstep(0.0, DOOR_TIME, _t)
			if _t >= DOOR_TIME:
				phase = Phase.OPEN
				_t = 0.0
				_boarding.open()
		Phase.OPEN:
			_boarding.step(dt)
			if _t > _stay and _boarding.is_done() or _t > LONGEST:
				_boarding.cancel()
				phase = Phase.CLOSING
				_t = 0.0
				service.hiss(car)
		Phase.CLOSING:
			car.body.open = 1.0 - smoothstep(0.0, DOOR_TIME, _t)
			if _t >= DOOR_TIME and (_t > LET_PASS or _way_out()):
				car.body.open = 0.0
				phase = Phase.ROAD
				served += 1
				_pass()


## Ninguém vem na faixa a ponto de ter de frear por causa dele.
func _way_out() -> bool:
	if car.side < 1.0:
		return true
	for c: TrafficCar in service.traffic.on_lane(car.lane):
		var behind := car.s - car.half.y - c.s - c.half.y
		if c != car and behind > -car.half.y * 2.0 and c.v > 1.5 and behind < c.v * 3.0:
			return false
	return true


## Bateram nele, ou ele saiu de cena: fecha tudo e quem estava subindo volta para a calçada.
func _cancel() -> void:
	if phase != Phase.ROAD:
		car.body.open = 0.0
	phase = Phase.ROAD
	_forget()
