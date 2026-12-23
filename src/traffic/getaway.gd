class_name Getaway
extends RoadTrip
## Quem não quis encostar e foge da polícia de carro. Vai depressa, sem seta, avançando os sinais; em cada esquina prefere
## a rua que o afasta da viatura e das filas, e nunca a que sai do mapa. Apertado, procura uma rua lateral. Não atropela
## ninguém: freia para quem está na pista, como os outros.
##
## Um tranco solta o carro na física, e ele luta para voltar à faixa (Wheelman). Quando a fuga acaba, quem decide é a
## perseguição (CarChase): ela troca esta viagem por outra (PullOver) ou manda parar onde está (`halt`).

signal halted()                        # parou onde mandaram
signal shaken(strength: float)         # levou um tranco

const AVENUE := 25.0                   # quanto faz nas avenidas (m/s)...
const STREET := 16.0                   # nas ruas...
const TURN := 8.0                      # nas conversões...
const CROSS := 11.5                    # e ao cruzar sem ter a preferência
const NERVE := Vector2(0.93, 1.08)     # vezes isto, do mais assustado ao mais frio
const SPURT := Vector2(1.06, 16.0)     # com a viatura colada, um pouco mais (vezes, m)
const EASE := Vector3(0.74, 45.0, 120.0)      # longe dela, vai tirando o pé (até tanto; de, a: m)
const TIRED := 0.9                     # e no fim, com o cerco fechando, já não rende
const PRESSED := 30.0                  # a tão pouco (m), procura uma rua lateral
const MEMORY := 6                      # não volta às últimas ruas por onde passou
const QUEUE := 45.0                    # conta quem está nos primeiros metros da rua seguinte
const HALT := 5.0                      # freada para parar onde está (m/s²)
const STUCK := 3.0                     # parado por tanto tempo com a rua fechada (s): está preso

var threat: Vehicle                    # de quem foge
var nerve := 0.5                       # 0: apavorado; 1: frio
var pressure := 0.0                    # quanto a perseguição já o apertou (0 a 1)
var stuck := false                     # não tem para onde ir

var _want: Lane = null                 # faixa em que quer estar para virar na esquina
var _street: Lane = null
var _been: Array[Vector2i] = []
var _halt := INF                       # metros até onde vai parar
var _wheelman: Wheelman
var _usual := {}


func _init(p_threat: Vehicle, p_nerve: float) -> void:
	threat = p_threat
	nerve = p_nerve
	real = true
	urgent = true
	needed = true
	deaf = true
	signals = false
	squeeze = 12.0


func enter_street(c: TrafficCar) -> void:
	super(c)
	_usual = {"accel": c.accel, "headway": c.headway, "patience": c.patience, "bite": c.bite, "nimble": c.nimble}
	c.accel = 4.2
	c.headway = 0.55
	c.patience = 1.6
	c.bite = 4.6
	c.nimble = 2.7
	c.alarm = 0.0


## Volta a dirigir como sempre (a viagem seguinte cuida do resto).
func calm_down() -> void:
	for k: String in _usual:
		car.set(k, _usual[k])
	car.weaver = null
	if _wheelman != null:
		_wheelman.let_go()
		_wheelman = null


## Para onde está, assim que der.
func halt() -> void:
	if is_inf(_halt):
		_halt = car.v * car.v / (2.0 * HALT) + 0.5


func is_halting() -> bool:
	return not is_inf(_halt)


func gap() -> float:
	return threat.global_position.distance_to(car.position()) if is_instance_valid(threat) else INF


# ------------------------------------------------------------------ o que o motorista pergunta

func think() -> float:
	return maxf(_halt, 0.0)


func wish() -> float:
	if is_halting() and car.lane.right == null:
		return car.traffic.room_of(car.lane).y - car.half.x - 0.15
	var to := lane_wanted()
	return TrafficCar.across(car.lane, to) if to != null and to != car.lane else 0.0


func lane_wanted() -> Lane:
	if car.lane.junction != null:
		return null
	if not car.lane.leads_inside():
		for beside: Lane in [car.lane.right, car.lane.left]:
			if beside != null and beside.leads_inside():
				return beside                    # daqui só se sai do mapa
	return _want


func stops_here() -> bool:
	return is_halting()


func is_docked() -> bool:
	return is_halting() and car.v < 0.1


func rush(l: Lane) -> float:
	var far := gap()
	var most := lerpf(NERVE.x, NERVE.y, nerve) * lerpf(1.0, TIRED, pressure)
	most *= SPURT.x if far < SPURT.y else lerpf(1.0, EASE.x, smoothstep(EASE.y, EASE.z, far))
	if l.junction == null:
		return (AVENUE if l.count > 1 else STREET) * most
	if l.turn != RoadNetwork.Turn.STRAIGHT:
		return TURN * lerpf(NERVE.x, NERVE.y, nerve)
	var top := AVENUE if l.speed > RoadNetwork.SLOW else STREET
	return top * most if car.traffic.is_clear_way(l) else minf(CROSS, top * most)


## A rua seguinte: longe da viatura e das filas, sem voltar por onde veio.
func turn_at(l: Lane) -> Lane:
	var best: Lane = null
	var score := -INF
	for t in l.next:
		var to := t.next[0]
		if not to.goes_on:
			continue
		var value := _worth(l, t, to) + car.traffic.rng.randf() * 5.0
		if value > score:
			score = value
			best = t
	return best


func _worth(l: Lane, t: Lane, to: Lane) -> float:
	var out := 0.0
	match t.turn:
		RoadNetwork.Turn.BACK:
			out -= 14.0
		RoadNetwork.Turn.LEFT:
			out -= 1.0
	var way := _way(to)
	for i in _been.size():
		if _been[i] == way or _been[i] == Vector2i(way.y, way.x):
			out -= 5.0 + i                   # as mais recentes, mais
	for c: TrafficCar in car.traffic.on_lane(to):
		if c.s < QUEUE and c != car:
			out -= 2.6 if c.v < 2.0 else 0.7
	if is_instance_valid(threat):
		var from := threat.global_position
		out += clampf((to.at(to.length).distance_to(from) - l.at(l.length).distance_to(from)) * 0.08, -6.0, 6.0)
	# com ela longe, a avenida rende mais; colada, é na esquina que se some de vista
	if gap() > PRESSED:
		out += 3.0 if to.count > 1 else 0.0
	elif t.turn == RoadNetwork.Turn.RIGHT or to.count == 1:
		out += 3.0
	return out


static func _way(l: Lane) -> Vector2i:
	return Vector2i(l.from.id if l.from != null else -1, l.to.id if l.to != null else -1)


## Entrou numa rua: guarda por onde passou e escolhe de novo o que vem depois.
func _enter(l: Lane) -> void:
	_street = l
	_been.append(_way(l))
	if _been.size() > MEMORY:
		_been.pop_front()
	_want = null
	if l.count > 1 and gap() < PRESSED and l.length > 40.0 and car.traffic.rng.randf() < 0.6:
		_want = LanePath.curbside(l)
	if not car.has_right():
		car.route.clear()
		car.traffic.extend(car)


# ------------------------------------------------------------------ andamento

func step(dt: float) -> void:
	if car.loose:
		return
	if car.lane != _street and car.lane.junction == null and car.lane != car.also:
		if _street == null or _way(car.lane) != _way(_street):
			_enter(car.lane)
		else:
			_street = car.lane
	stuck = car.waiting > STUCK and car.why != "vez"
	if is_halting():
		_halt -= car.v * dt
		if car.v < 0.1:
			car.v = 0.0
			halted.emit()


## Bateram nele. Enquanto o carro aguentar, briga para voltar à rua.
func wrestle(dt: float) -> bool:
	var v := car.body.awake
	if _wheelman == null:
		if v.condition <= Traffic.WRECK or is_halting() or stuck:
			return false
		_wheelman = Wheelman.new(v, car.traffic.net)
		shaken.emit(car.hit)
	_wheelman.tick(dt)
	if v.condition <= Traffic.WRECK or _wheelman.beaten or is_halting():
		stuck = true
		_wheelman.let_go()
		_wheelman = null
		return false
	if _wheelman.lined_up and car.loose_t > 0.5 and car.traffic.rejoin(car, 0.25):
		_wheelman.let_go()
		_wheelman = null
		_street = null
	return true
