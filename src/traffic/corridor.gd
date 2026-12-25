class_name Corridor
extends Weaver
## O corredor: a moto passa entre as duas filas paradas, ou entre a fila e o lado da rua, e vai esperar o verde lá na
## frente. Procura por onde cabe como a viatura com pressa (Weaver), mas sem os direitos dela: para no sinal e para quem
## atravessa. Quando a fila anda, ou não há mais quem passar, volta para o meio da faixa: espera ficar sem ninguém ao
## lado, e quem vem atrás lhe dá lugar.

const NEAR := 24.0                       # entra quando falta tanto para a fila (m)
const PASS := 5.0                        # passa a tanto mais do que ela anda (m/s)...
const RUN := 8.0                         # ... e, com uma sirene atrás, a tanto
const STILL := 0.4                       # fila que anda menos que isto está parada (m/s)
const CORNER := 14.0                     # tão perto da esquina (m), só passa por fila parada: alguém pode virar por cima dela
const SLACK := 0.45                      # o quanto pode ir além do meio do corredor (m)
const ASIDE := 0.6                       # já foi tanto para um lado (m): não atravessa a fila para ir para o outro
const KERB := 0.15                       # junto aos carros estacionados, deixa esta folga a mais (m)...
const FAR := 1.9                         # ... e não vai mais longe que isto do meio da faixa
const CLEAR := 1.2                       # para voltar, quer tanto de rua livre na frente e atrás (m)...
const LATER := 1.2                       # ... mais o que quem se aproxima anda em tantos segundos
const FALL_BACK := 2.0                   # para ficar para trás de quem está ao lado, anda tanto menos que ele (m/s)...
const SOFT := 2.4                        # ... e freia assim (m/s²)
const BACK := 0.3                        # tão perto do meio da faixa, já voltou (m)
const RUB := 0.18                        # os carros não se incomodam com a moto que passa a esta distância deles (m)
const YIELD := 4.0                       # e, para deixá-la voltar, freiam no máximo assim (m/s²)
const PATIENT := 0.2                     # tem quem prefira esperar na fila (temperamento)
const REACT := 0.1                       # quem está lá na frente sai assim que abre (s)
const TAP := Vector2(1.8, 5.0)           # passando rente aos dois lados, avisa com dois toques de buzina a cada tantos segundos...
const QUIET := 3                         # ... menos um em cada tantos motociclistas

var passing := true                      # vai passando pela fila; falso: quer voltar para a faixa
var goal := 0.0                          # onde quer estar: metros à direita do meio da faixa
var top := INF                           # e a quanto pode ir, com gente parada rente aos dois lados

var _gap := INF                          # até quem vai à frente, na faixa dela (negativo: ainda está ao lado)
var _flow := 0.0                         # e a quanto ele anda
var _clear := true                       # ninguém ao lado, no meio da faixa
var _first_gap := INF                    # até outra moto do corredor, que cruza o caminho desta e vai primeiro
var _first_v := 0.0
var _tap := 0.0                          # hora do próximo toque


## O corredor em que `c` está ou entra agora, ou nulo. `lead`: quem ele seguia, a `gap` metros.
static func of(c: TrafficCar, lead: TrafficCar, gap: float) -> Corridor:
	var out := c.corridor
	if out != null:
		if not out.passing and absf(c.side) < BACK and absf(c.tail) < BACK:
			return null
		out._plan()
		return out
	var to := _queue(c, lead, gap)
	if to > NEAR:
		return null
	out = Corridor.new(c)
	out._plan()
	return out if out.free > to + 3.0 else null


## Metros até a fila parada na frente de `c`; INF se não há, ou se ele não é de passar.
static func _queue(c: TrafficCar, lead: TrafficCar, gap: float) -> float:
	if not c.threads or c.trip != null or c.alarm > 0.0 or c.lane.junction != null or c.also != null or not c.traffic.leads_on(c.lane, c):
		return INF
	if lead != null and lead.lane == c.lane and lead.v < SLOW and lead.corridor == null:
		return gap
	var v := c.held_by as Vehicle if is_instance_valid(c.held_by) else null
	if v == null or absf(v.mover.speed) > 0.6:
		return INF
	return c.mover.local(v.mover.pos).y - v.mover.half.y - c.half.y


func _plan() -> void:
	_look_around()
	var l := car.lane
	if car.trip != null or l.junction != null or _gap > NEAR or _flow > (STILL if _may_be_cut_off() else SLOW):
		passing = false
	elif _flow < STILL:
		passing = true
	band = Vector2(-INF if l.left == null else TrafficCar.across(l, l.left) * 0.5 - SLACK, INF if l.right == null else TrafficCar.across(l, l.right) * 0.5 + SLACK)
	if car.side < -ASIDE:
		band.y = 0.0
	elif car.side > ASIDE:
		band.x = 0.0
	goal = find(_wish())
	if not passing and _clear:
		goal = 0.0
	elif not _clear and absf(goal) < ASIDE and absf(car.side) > ASIDE:
		goal = car.side                      # fechou tudo na frente, mas tem gente ao lado: fica onde está
	slot = goal
	top = slowest + (RUN if car.hurry else PASS) if squeezed else INF
	if passing and squeezed and car.v > SLOW and car.number % QUIET != 0 and car.traffic.now > _tap:
		_tap = car.traffic.now + randf_range(TAP.x, TAP.y)      # fora do sorteio do trânsito, que os testes repetem
		car.traffic.tap(car)


## O meio do corredor: entre as duas faixas ou, do lado de fora, entre a fila e os carros estacionados. Numa rua de uma
## faixa só, começa por onde couber.
func _wish() -> float:
	var l := car.lane
	var out := signf(car.side) if absf(car.side) > ASIDE else 0.0
	var beside := l.right if out > 0.0 or out == 0.0 and l.right != null else l.left
	if beside != null:
		return TrafficCar.across(l, beside) * 0.5
	if out == 0.0 or l.junction != null:
		return slot
	var room := car.traffic.room_of(l)
	return out * minf((room.y if out > 0.0 else room.x) - car.half.x - EDGE - KERB, FAR)


## Perto da esquina, do lado para onde os carros desta faixa podem virar.
func _may_be_cut_off() -> bool:
	return car.to_line() < CORNER and (car.lane.right if car.side > 0.0 else car.lane.left) == null


## Quem está na faixa dela: à frente, ao lado e logo atrás.
func _look_around() -> void:
	_gap = INF
	_flow = 0.0
	_clear = true
	_first_gap = INF
	if car.prev != null:
		for c: TrafficCar in car.traffic.on_lane(car.prev):
			_mind(c, car.prev, c.s - car.prev.length - car.s)
	var d := -car.s
	for k in range(-1, car.route.size()):
		if d > NEAR + 6.0:
			break
		var l := car.lane if k < 0 else car.route[k]
		for c: TrafficCar in car.traffic.on_lane(l):
			_mind(c, l, d + c.s)
		for other: Lane in l.forks:
			for c: TrafficCar in car.traffic.on_lane(other):
				if c.s - c.half.y < float(l.forks[other]):
					_mind(c, other, d + c.s)
		d += l.length
	for m in car.traffic.others:
		var p := car.mover.local(m.pos)
		if m != car.mover and m.on_level(car.position()) and absf(p.x + car.side) < m.half.x + car.half.x + ROOM:
			_count(p.y, m.half.y, m.velocity().dot(car.forward()))


## `c`, que corre por `l`, com o meio a `d` metros do dela (negativo: atrás). Outra moto no corredor não ocupa a faixa, nem
## quem está encostado de um lado.
func _mind(c: TrafficCar, l: Lane, d: float) -> void:
	if c != car and c.lane == l and _goes_first(c, d):
		var apart := absf(d) - c.half.y - car.half.y
		_clear = _clear and apart > CLEAR
		if apart < _first_gap:
			_first_gap = apart
			_first_v = c.v
	if c == car or c.corridor != null and (c.corridor.passing or c.lane != l):
		return
	var at := c.sway() + Vector2.ONE * TrafficCar.across(l, c.lane)
	var wide := c.half.x + car.half.x + ROOM
	if at.x < wide and at.y > -wide:
		_count(d, c.half.y, c.v)


## Duas motos na frente da fila, lado a lado ou uma de cada lado dela, e o sinal abre: se vão as duas para o meio da rua, ou
## se uma vira para o lado da outra, os caminhos se cruzam. Passa primeiro quem já tem a vez e está mais à frente.
func _goes_first(c: TrafficCar, d: float) -> bool:
	if c.corridor == null or absf(d) > NEAR or not c.has_right() and (c.v < STILL or passing and c.corridor.passing):
		return false
	var mine := car.lane if car.lane.junction != null else car.next_turn()
	var its := c.lane if c.lane.junction != null else c.next_turn()
	if mine != its and mine != null and its != null and (_bend(mine) - _bend(its)) * signf(car.side - c.side) > 0.0:
		return false                         # cada uma vai para o seu lado
	if c.has_right() != car.has_right():
		return c.has_right()
	return d > 0.3 or d > -0.3 and c.number < car.number


## Para onde vai a conversão, da mais à esquerda (o retorno) à mais à direita.
static func _bend(t: Lane) -> float:
	return -2.0 if t.turn == RoadNetwork.Turn.BACK else float(t.turn)


func _count(d: float, long: float, speed: float) -> void:
	var apart := absf(d) - long - car.half.y
	var closing := car.v - speed if d >= 0.0 else speed - car.v
	if apart < CLEAR + maxf(closing, 0.0) * LATER:
		_clear = false
	if d >= 0.0 and apart < _gap:
		_gap = apart
		_flow = speed


## Quem fecha a passagem e, para voltar, também quem vai à frente na faixa.
func press() -> float:
	var out := super()
	if _first_gap < 0.5:
		out = maxf(out, car.accel + SOFT)
	elif _first_gap < INF:
		out = maxf(out, car.press_for(_first_gap, car.v - _first_v))
	if passing or is_inf(_gap):
		return out
	if _gap > 0.5:
		return maxf(out, car.press_for(_gap, car.v - _flow))
	return maxf(out, car.accel + SOFT) if car.v > maxf(_flow - FALL_BACK, 0.0) else out
