class_name Weaver
extends RefCounted
## Quem passa entre os outros carros: a viatura e a ambulância de sirene ligada, quem foge. Olha a rua à frente,
## acha uma brecha em que caiba entre os que encostaram ou estão parados (`find`) e diz quanto frear por quem
## ainda a fecha (`press`). Quem está andando é seguido, não contornado.

const Lane := RoadNetwork.Lane
const LOOK := 62.0                       # até onde procura (m)
const ROOM := 0.24                       # folga de cada lado (m)
const SLOW := 2.6                        # quem anda mais que isto é seguido (m/s)
const CLOSE := 26.0                      # a que distância de quem vai passar rente já diminuiu (RoadTrip.squeeze) (m)
const DRIFT := 1.3                       # quanto consegue ir para o lado por segundo (m), para saber se dá tempo
const STEER := 0.55                      # e, devagar, por metro que anda
const LINE_UP := 32.0                    # vai virar a tão pouco (m): prefere a faixa dela às brechas
const SOON := 0.8                        # quanto adianta o movimento dos outros para o lado (s)
const EDGE := 0.12                       # do carro ao fim da pista livre
const FORK := 2.0                        # quem ainda sai da mesma faixa para outro lado ocupa tanto do meio dela


## Alguém no caminho: entre `from` e `to` metros à direita do meio da faixa, o meio do nosso carro não cabe.
class Wall:
	var who: Object
	var from := 0.0
	var to := 0.0
	var gap := 0.0                         # metros até ele (negativo: já ao lado)
	var speed := 0.0
	var behind := false                    # vem atrás, mais rápido: não dá para entrar na frente dele

	func holds(x: float) -> bool:
		return x > from + 0.01 and x < to - 0.01


var car: TrafficCar
var slot := 0.0                          # a brecha: metros à direita do meio da faixa
var free := 0.0                          # metros livres por ali
var band := Vector2(-INF, INF)           # não sai mais que isto do meio da faixa
var squeezed := false                    # passa rente a alguém nos próximos metros...
var slowest := INF                       # ... e a quanto anda o mais lento deles (m/s)
var leader: TrafficCar = null            # quem segura, depois de press()
var leader_gap := INF

var _walls: Array[Wall] = []
var _streets: Array[Vector3] = []        # por rua à frente: até onde pode ir para cada lado, e a quantos metros começa


func _init(c: TrafficCar) -> void:
	car = c


## Para que lado ir agora: o que deixa andar mais longe, sem sair muito de onde está nem de onde quer ficar (`wish`).
func find(wish: float = 0.0) -> float:
	_look()
	var care := 0.5 if is_zero_approx(wish) else 6.0      # quanto lhe custa ficar longe de onde quer (por metro)
	var turn := car.next_turn()
	if turn != null and turn.turn != RoadNetwork.Turn.STRAIGHT and (car.lane == turn or car.to_line() < LINE_UP):
		care = maxf(care, 3.0)
	var here := band
	for e in _streets:
		if e.z < 1.0:
			here = Vector2(maxf(here.x, e.x), minf(here.y, e.y))
	var best := clampf(wish, here.x, maxf(here.x, here.y))
	var score := -INF
	var reach := minf(LOOK, car.trip.span()) if car.trip != null else LOOK
	var tries: Array[float] = [best, slot]
	for w in _walls:
		tries.append(w.from)
		tries.append(w.to)
	for x in tries:
		if x < here.x - 0.01 or x > here.y + 0.01:
			continue
		var far := reach
		for e in _streets:
			if x < e.x - 0.01 or x > e.y + 0.01:
				far = minf(far, e.z)             # a rua seguinte é mais estreita: volta antes de entrar nela
		for w in _walls:
			if w.behind and w.holds(car.side):
				continue                         # já está na frente dele
			# o que está ao lado também barra a passagem de um lado para o outro
			if w.holds(x) or w.gap < 0.5 and w.from > minf(x, car.side) and w.to < maxf(x, car.side):
				far = minf(far, maxf(w.gap, 0.0))
		var s := far - absf(x - car.side) * 2.4 - absf(x - wish) * care + (2.5 if absf(x - slot) < 0.3 else 0.0)
		if s > score:
			score = s
			best = x
			free = far
	slot = best
	slowest = INF
	for w in _walls:
		if w.gap < CLOSE and w.speed < SLOW and slot > w.from - 0.9 and slot < w.to + 0.9:
			slowest = minf(slowest, w.speed)
	squeezed = slowest < INF
	return slot


## Freada por quem fecha a passagem: todo o tempo, ou só até dar para ir para o lado.
func press() -> float:
	var out := 0.0
	leader = null
	leader_gap = INF
	for w in _walls:
		if w.behind or w.gap < -car.half.y:
			continue
		var shut := w.holds(slot)
		if not shut and not w.holds(car.side):
			continue
		# metros que precisa andar até ter saído da frente dele
		var need := (car.side - w.from if slot < car.side else w.to - car.side) * maxf(1.0 / STEER, car.v * TrafficCar.SLIDE / (DRIFT * car.nimble)) + 0.4
		if not shut and need < w.gap:
			continue
		if w.who is TrafficCar and w.gap < leader_gap:
			leader = w.who
			leader_gap = w.gap
		out = maxf(out, car.press_for(maxf(w.gap, 0.1), car.v - w.speed) if shut else car.press_for(maxf(w.gap, 0.1), car.v - w.speed, 0.5, 0.45))
	return out


func _look() -> void:
	_walls.clear()
	_streets.clear()
	var d := -car.s
	for k in range(-1, car.route.size()):
		var l := car.lane if k < 0 else car.route[k]
		if d > LOOK:
			break
		if l.junction == null:
			var e := _edges(l)
			_streets.append(Vector3(e.x, e.y, maxf(d, 0.0)))
			for o: Lane in [l, l.left, l.right]:
				if o != null:
					_add_lane(o, TrafficCar.across(l, o), d)
		else:
			_add_lane(l, 0.0, d)
			for t in l.junction.turns:
				if t != l and not l.forks.has(t):
					_add_crossing(t)
		for other: Lane in l.forks:
			for c: TrafficCar in car.traffic.on_lane(other):
				if c.s - c.half.y < float(l.forks[other]):
					_add(c, -FORK, FORK, d + c.s - c.half.y, c.v)
		d += l.length
	# o que não é do trânsito e está parado no caminho (a viatura de Ventura, um carro batido)
	for m in car.traffic.others:
		if absf(m.speed) < 0.6 and is_instance_valid(m.owner):
			_add_there(m)


## Quem atravessa o cruzamento ao lado, vindo de outra faixa: vale o lugar em que está. O que só cruza o caminho
## já terá passado (Traffic.claim), a não ser que tenha parado ali.
func _add_crossing(t: Lane) -> void:
	for c: TrafficCar in car.traffic.on_lane(t):
		if c != car and (c.v < SLOW or c.forward().dot(car.forward()) > 0.5):
			_add_there(c.mover)


func _add_there(m: RoadMover) -> void:
	if m.pos.distance_squared_to(car.position()) > LOOK * LOOK or not m.on_level(car.position()) or not car.locate(m.pos, LOOK):
		return
	var right := Vector3(-car.way.z, 0.0, car.way.x)
	var wide := absf(right.dot(m.right)) * m.half.x + absf(right.dot(m.fwd)) * m.half.y
	var deep := absf(car.way.dot(m.right)) * m.half.x + absf(car.way.dot(m.fwd)) * m.half.y
	_add(m.owner, car.spot.y - wide, car.spot.y + wide, car.spot.x - deep, maxf(m.velocity().dot(car.way), 0.0))


func _add_lane(l: Lane, off: float, d: float) -> void:
	for c: TrafficCar in car.traffic.on_lane(l):
		if c == car or c.also == l:
			continue
		var w := c.sway()
		var drift := c.side_v * SOON         # vai para o lado: conta já com onde vai estar
		_add(c, w.x - c.half.x + minf(drift, 0.0) + off, w.y + c.half.x + maxf(drift, 0.0) + off, d + c.s - c.half.y, c.v)


## `ahead`: metros do meio do nosso carro até a traseira do outro.
func _add(who: Object, from: float, to: float, ahead: float, speed: float) -> void:
	var gap := ahead - car.half.y
	var long: float = (who as TrafficCar).half.y if who is TrafficCar else (who as Vehicle).mover.half.y if who is Vehicle else 2.2
	var past := -2.0 * (long + car.half.y) - gap      # metros entre a nossa traseira e a frente dele
	if gap > LOOK or past > 0.8 + maxf(speed - car.v, 0.0) * 1.4:
		return
	var w := Wall.new()
	w.who = who
	w.behind = past > 0.0
	w.from = from - car.half.x - ROOM
	w.to = to + car.half.x + ROOM
	w.gap = gap
	w.speed = speed
	_walls.append(w)


## Até onde o meio do carro pode ir para os lados, contando as faixas vizinhas de mesmo sentido.
func _edges(l: Lane) -> Vector2:
	var a := l
	while a.left != null:
		a = a.left
	var b := l
	while b.right != null:
		b = b.right
	var out := Vector2(TrafficCar.across(l, a) - car.traffic.room_of(a).x, TrafficCar.across(l, b) + car.traffic.room_of(b).y)
	return Vector2(minf(out.x + car.half.x + EDGE, 0.0), maxf(out.y - car.half.x - EDGE, 0.0))
