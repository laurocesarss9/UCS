class_name TrafficCar
extends RefCounted
## Um motorista do trânsito e o carro dele. Anda pela malha das ruas (RoadNetwork): o meio do carro está a `s`
## metros do começo de `lane` e `side` metros à direita do meio dela; `route` diz por onde segue. Dez vezes por
## segundo ele olha em volta e decide quanto acelerar (`think`); a cada passo de física, só anda (`step`).
##
## O espaço que ele quer do carro da frente cresce com a velocidade e com a pressa com que se aproxima (modelo
## de motorista inteligente, IDM). Linha de retenção, gente, faixa de pedestres e carro parado entram na mesma
## conta, como se fossem um carro à frente.

const Lane := RoadNetwork.Lane
const Turn := RoadNetwork.Turn

const BRAKE := 2.3                       # freada tranquila (m/s²)
const HARD := 7.5                        # a mais forte
const GAP := 2.0                         # espaço parado atrás de alguém (m)...
const DETOUR := 10.5                     # ... e atrás de quem bateu e fechou a faixa: sobra espaço para dar a volta
const LINE := 0.5                        # e atrás da linha de retenção
const SLIDE := 1.7                       # velocidade máxima para o lado, ao mudar de faixa (m/s)...
const STEER := 0.34                      # ... e, devagar, quanto vai para o lado por metro que anda
const PLAN := 3                          # quantas faixas à frente o caminho já está escolhido
const SAMPLES := [0.0, 0.5, 1.0, 1.6, 2.3]  # instantes em que prevê onde os outros vão estar (s)
const SAMPLES_SLOW := [0.0, 0.5, 1.0, 1.6, 2.3, 3.0]        # devagar, leva mais tempo para sair da frente de quem atravessa
const ROOM_BESIDE := 0.32                # folga ao passar rente a alguma coisa
const HEARD := 55.0                      # de quão longe ouve a sirene que vem atrás (m)
const ONCOMING := 7.0                    # de frente, só abre caminho se ela vem pela faixa ao lado, sem canteiro entre os dois (m)
const LIT := 24.0                        # e vê as luzes de uma viatura em serviço que já calou a dela
const CREEP := 2.6                       # quanto passa da linha, no vermelho, para abrir caminho à sirene
const STOP_FOR := 24.0                   # só para quando ela chega a tão pouco (m); antes, segue encostado
const FED_UP := 14.0                     # sirene parada atrás por mais que isto (s): volta a cuidar da vida
const PASSAGE := 2.4                     # largura de rua de que uma viatura precisa para passar por ele (m)
const BOXED := 1.5                       # preso na fila sem conseguir abrir essa largura por tanto tempo (s): avança
const HURRY := 1.3                       # sem essa largura, vai a tanto do limite até a próxima esquina
const LOOK_FIRST := 1.0                  # e, no vermelho, para este tempo antes de avançar com cuidado (s)
const LONG_TURN := 0.78                  # quanto da velocidade de um carro o ônibus faz nas conversões
const HASTE := 1.42                      # quanto do limite faz quem corre
const FAST := 1.22                       # e a partir de quanto se nota
const WEAVE := 0.42                      # quanto balança na faixa quem dirige olhando o celular (m)
const INSIDE := 2.1                      # meia largura + desvio para o lado até aqui: não invade a faixa vizinha (m)

var traffic: Traffic
var body: FleetCar
var mover: RoadMover
var kind := "sedan"
var half := Vector2(0.9, 2.2)            # meia largura e meio comprimento
var base := 2.6                          # entre-eixos
var wheel_r := 0.31
var long := false                        # ônibus: só avenida ou a linha dele, sem pressa
var bike := false                        # moto: deita nas curvas e, parada, põe o pé no chão
var trip: RoadTrip = null                # tem destino (linha de ônibus, chamado): por onde segue e onde para
var weaver: Weaver = null                # com pressa: procura por onde passar entre os outros
var threads := false                     # moto cujo motorista não espera atrás da fila parada...
var corridor: Corridor = null            # ... e agora passa por ela, ou está voltando para a faixa

var lane: Lane
var s := 0.0
var prev: Lane                           # de onde veio: a traseira ainda pode estar lá
var also: Lane                           # faixa vizinha que ainda ocupa enquanto muda
var route: Array[Lane] = []              # conversões e faixas seguintes
var claims: Array[Lane] = []             # conversões reservadas (Traffic.claim), até a traseira sair delas
var v := 0.0
var a := 0.0
var side := 0.0                          # para a direita do meio da faixa, no eixo da frente
var tail := 0.0                          # e no de trás, que vai aonde o da frente o puxa
var side_to := 0.0
var side_v := 0.0

var pace := 1.0                          # quanto do limite da rua ele usa
var accel := 1.7
var headway := 1.35                      # segundos atrás do da frente
var react := 0.5                         # demora para sair no verde
var bite := 1.6                          # quanto freia para as curvas que vêm (m/s²)
var nimble := SLIDE                      # e o quanto vai para o lado, no máximo (m/s)
var patience := 5.0                      # segundos esperando até buzinar
var polite := true                       # para na faixa sem sinal
var number := 0
var habit := Motorist.Habit.NONE         # costume fora da regra que este motorista tem
var ran_light := -INF                    # quando avançou um sinal fechado (Traffic.now)

var waiting := 0.0                       # segundos parado
var line_t := 0.0                        # segundos parado na linha de um cruzamento
var barred := false                      # espera a vez num cruzamento, mesmo que também passe gente na frente dele
var why := ""                            # o que está segurando o carro (testes, depuração)
var held_by: Object = null               # quem está na frente e não é do trânsito
var asks: Lane = null                    # preso atrás de quem bateu, pede para entrar nesta faixa (Traffic.asking)
var cramped := false                     # e perto demais dele: precisa que lhe deem espaço atrás (TightSpot)
var blinker := 0
var siren_t := 0.0                       # há quanto tempo abre caminho para uma sirene
var hurry := false                       # sirene atrás numa rua estreita: parado, só atrapalharia; vai em frente
var waved := false                       # a polícia o mandou ir em frente (RoadTrip.is_waved_on)
var boxed_t := 0.0                       # há quanto tempo está parado atrapalhando a sirene
var alarm := 0.0                         # assustado: foge ou para, por tantos segundos
var alarm_at := Vector3.ZERO

# Quando bate, ou quase, o carro vira um Vehicle solto e sai das faixas até sossegar (Traffic._watch_loose).
var loose := false
var loose_t := 0.0                       # segundos solto
var calm_t := 0.0                        # e parado, depois da batida
var hit := 0.0                           # a batida mais forte que levou (m/s)
var was_still := false                   # estava parado quando bateram nele
var down := false                        # é uma moto, e está caída
var tended := false                      # a polícia está cuidando da batida: o motorista espera
var limping := false                     # voltou a andar amassado: ainda é um Vehicle, levado pela faixa
var real := false                        # é sempre assim: tem portas, giroflex, sirene (RoadTrip.real)
var yaw_off := 0.0                       # rumo que falta corrigir depois de voltar para a faixa
var astray := false                      # voltou torto ou por cima da vizinha: os outros ainda desviam dele

var spot := Vector2.ZERO                 # resultado de locate(): metros à frente e à direita do meio da faixa
var way := Vector3.FORWARD               # e o rumo do caminho ali

var _lead: TrafficCar
var _lead_gap := INF
var _change_t := 0.0
var _slow_t := 0.0                       # há quanto tempo o da frente atrapalha
var _tight := false                      # saindo de trás de quem bateu: volante no batente (TightSpot)...
var _backs := false                      # ... e de ré, se ainda não cabe
var _lets := -1                          # número de quem está deixando entrar na frente
var _aside := 0                          # sirene por perto: encosta à esquerda (-1) ou à direita (1)
var _siren_gap := 0.0                    # metros entre ela e a traseira deste carro
var _shut_in := false                    # ela parou bem atrás dele, sem ter por onde sair
var _crept := false                      # passou da linha de retenção para abrir caminho
var _gave := {}                          # faixa de pedestres → segundos que já esperou nela
var _horn_t := 0.0
var _xf := Transform3D.IDENTITY
var _steer := 0.0


func _init(t: Traffic, p_kind: String, temper: float) -> void:
	traffic = t
	kind = p_kind
	var m := VehicleCatalog.model(kind)
	var h := VehicleCatalog.half_size(kind)
	half = Vector2(h.x, h.z)
	var axles: Array = m.form.axles
	base = absf(float(axles[1]) - float(axles[0]))
	wheel_r = float(m.form.wheel[0])
	long = half.y > 4.0
	bike = VehicleCatalog.is_moto(kind)
	threads = bike and temper > Corridor.PATIENT
	pace = lerpf(0.84, 1.14, temper)
	accel = lerpf(1.35, 2.3, temper) * (0.6 if long else (1.3 if bike else 1.0))
	headway = lerpf(1.75, 0.95, temper)
	react = lerpf(0.95, 0.25, temper)
	patience = lerpf(8.0, 2.6, temper)
	polite = temper < 0.68
	mover = RoadMover.new(self, half)


## O costume deste motorista muda como ele dirige.
func take_habit(h: Motorist.Habit) -> void:
	habit = h
	match h:
		Motorist.Habit.SPEEDING:
			pace = HASTE
			accel = 2.3
			headway = minf(headway, 1.05)
			polite = false
		Motorist.Habit.PHONE:
			pace = 0.84
			react = 2.2


## Depois de uma conversa com a polícia, dirige direito. A lâmpada queimada continua queimada.
func mend_ways() -> void:
	if habit != Motorist.Habit.DEAD_LAMP:
		habit = Motorist.Habit.NONE
	pace = minf(pace, 1.0)


## O que ele está fazendo de errado agora, para quem olha.
func offence() -> Motorist.Habit:
	var shows := false
	match habit:
		Motorist.Habit.NO_LIGHTS:
			shows = (traffic.dark or bike) and v > 1.0
		Motorist.Habit.DEAD_LAMP:
			shows = traffic.dark or body.lights & Vehicle.Light.STOP != 0
		Motorist.Habit.SPEEDING:
			shows = lane.junction == null and v > lane.speed * FAST
		Motorist.Habit.RED_LIGHT:
			shows = traffic.now - ran_light < 5.0
		Motorist.Habit.PHONE:
			shows = v > 5.0 and trip == null
	return habit if shows else Motorist.Habit.NONE


# ------------------------------------------------------------------ lugar

## O ponto do caminho a `d` metros do meio do carro (negativo: atrás).
func path_at(d: float) -> Vector3:
	var x := s + d
	if x < 0.0:
		if prev != null:
			return prev.at(maxf(prev.length + x, 0.0))
		return lane.pts[0] + lane.heading(0.0) * x
	if x <= lane.length:
		return lane.at(x)
	x -= lane.length
	for l in route:
		if x <= l.length:
			return l.at(x)
		x -= l.length
	var last := lane if route.is_empty() else route[route.size() - 1]
	return last.at(last.length) + last.heading(last.length) * x


func position() -> Vector3:
	return _xf.origin


func transform() -> Transform3D:
	return _xf


func forward() -> Vector3:
	return -_xf.basis.z


## Até onde o eixo do carro vai para os lados do meio da faixa, de um para-choque ao outro: (mais à esquerda, mais
## à direita). Quem está mudando de faixa já tem a frente numa e ainda a traseira na outra.
func sway() -> Vector2:
	var mid := (side + tail) * 0.5
	var lean := absf(side - tail) * half.y / base
	return Vector2(mid - lean, mid + lean)


## Cabe todo na faixa dele, sem invadir a vizinha?
func is_inside() -> bool:
	var w := sway()
	return maxf(-w.x, w.y) < INSIDE - half.x


## Distância do para-choque da frente até o fim da faixa.
func to_line() -> float:
	return lane.length - s - half.y


## Conversão em que vai entrar (ou já está).
func next_turn() -> Lane:
	if lane.junction != null:
		return lane
	return route[0] if not route.is_empty() else null


## Já tem a vez no próximo cruzamento, ou está nele?
func has_right() -> bool:
	return lane.junction != null or not route.is_empty() and claims.has(route[0])


func can_stop(dist: float, how: float = 3.2) -> bool:
	return v * v / (2.0 * maxf(dist, 0.1)) < how


## Com a sirene atrás e sem ter para onde encostar, ou porque mandaram ir em frente: o vermelho não o segura.
func runs_light() -> bool:
	return hurry or waved


## Parado no vermelho por causa dela: já olhou e vai avançar.
func is_pushed() -> bool:
	return runs_light() and line_t > LOOK_FIRST


## Encostado antes do cruzamento para uma sirene passar: não segura a vez de ninguém.
func gives_way() -> bool:
	return _aside != 0 and not hurry and v < 0.3 and to_line() > -0.5


## Em serviço e com pressa: passa entre os outros e avança o sinal com cuidado.
func is_urgent() -> bool:
	return trip != null and trip.urgent


## Parado de vez no meio da rua: quem vem atrás tem de dar a volta.
func is_blocking() -> bool:
	return trip != null and trip.blocks


## Com a sirene tocando: os outros abrem caminho.
func is_loud() -> bool:
	return real and body.awake != null and body.awake.siren == Vehicle.Siren.SOUND


# ------------------------------------------------------------------ olhar em volta

func think(dt: float) -> void:
	var urgent := is_urgent()
	corridor = Corridor.of(self, _lead, _lead_gap) if bike and not urgent and (corridor != null or _aside == 0) else null
	why = ""
	barred = false
	held_by = null
	asks = null
	alarm = maxf(0.0, alarm - dt)
	_horn_t = maxf(0.0, _horn_t - dt)
	_change_t = maxf(0.0, _change_t - dt)
	_aside = 0 if urgent or trip != null and (trip.deaf or trip.is_docked()) else _hear_siren(dt)
	waved = trip != null and trip.is_waved_on()
	if _aside == 0:
		hurry = false
		boxed_t = 0.0
	if urgent and weaver == null:
		weaver = Weaver.new(self)
	var by: Weaver = weaver if urgent else corridor        # quem acha por onde passar, se ele não segue atrás dos outros
	side_to = weaver.find(trip.wish()) if urgent else corridor.goal if corridor != null else _drift()
	var top := _top_speed()
	var press := 0.0                       # quanto os obstáculos mandam frear (m/s²)
	press = maxf(press, _mind_queue(by) if by != null else _mind_leader())
	press = maxf(press, _let_in() if not urgent else 0.0)
	press = maxf(press, _mind_junctions(dt))
	press = maxf(press, _mind_crossings(dt) if not urgent else 0.0)
	press = maxf(press, _mind_stop())
	press = maxf(press, _mind_others())
	press = maxf(press, _mind_people())
	if _aside != 0 and not hurry:
		top = _mind_siren(top)
	if alarm > 0.0 and not urgent:
		top = _mind_alarm(top)
	var x := v / maxf(top, 0.2)
	a = clampf(maxf(accel * (1.0 - x * x * x * x), -maxf(BRAKE, bite) * 1.4) - press, -HARD, accel)
	if top <= 0.0:
		a = minf(a, -BRAKE if alarm <= 0.0 else -HARD * 0.75)
	if v < 0.05 and a < 0.05:
		a = 0.0
		v = 0.0
	waiting = waiting + dt if v < 0.25 else 0.0
	_consider_lanes(dt)
	_honk_at_blocker()
	_signal()


## Onde fica na faixa, sem nada que o faça desviar: no meio, a não ser quem dirige olhando o celular.
func _drift() -> float:
	if habit != Motorist.Habit.PHONE or trip != null or lane.junction != null or v < 4.0:
		return 0.0
	return sin(traffic.now * 0.95 + number) * WEAVE


## Limite da rua, do temperamento e das curvas que vêm.
func _top_speed() -> float:
	var top := _limit(lane)
	var d := lane.length - s
	var reach := v * v / (2.0 * bite) + 6.0
	for l in route:
		if d > reach:
			break
		var most := _limit(l)
		if most < top:
			top = minf(top, sqrt(most * most + 2.0 * bite * maxf(d - 1.0, 0.0)))
		d += l.length
	if is_urgent():
		return minf(top, trip.squeeze) if weaver.squeezed else top
	return minf(top, corridor.top) if corridor != null else top


## Até quanto ele anda em `l`. Nas conversões a pressa conta pouco, e o ônibus vai mais devagar.
func _limit(l: Lane) -> float:
	if is_urgent():
		return trip.rush(l)
	if l.junction == null:
		return l.speed * (maxf(pace, HURRY) if hurry else pace)
	return l.speed * minf(pace, 1.05) * (LONG_TURN if long and l.turn != Turn.STRAIGHT else 1.0)


## Freada pedida por algo a `gap` metros, do qual se aproxima a `closing` m/s.
func press_for(gap: float, closing: float, room: float = GAP, time: float = -1.0) -> float:
	var t := headway if time < 0.0 else time
	var want := room + maxf(0.0, v * t + v * closing / (2.0 * sqrt(accel * BRAKE)))
	var k := want / maxf(gap, 0.05)
	return minf(accel * k * k, HARD * 1.5)


## O carro do trânsito logo à frente, nesta faixa ou nas seguintes.
func _mind_leader() -> float:
	_lead = null
	_lead_gap = INF
	_tight = false
	_backs = false
	cramped = false
	var look := 12.0 + v * 3.0 + v * v / (2.0 * BRAKE)
	var out := 0.0
	for l: Lane in [lane, also]:
		if l == null:
			continue
		var list: Array = traffic.on_lane(l)
		var i := traffic.place_in(l, self) + 1
		while i > 0 and i < list.size() and (_is_beside(list[i], l) or l == also and _slips_by(list[i])):
			i += 1
		if i > 0 and i < list.size():
			var c: TrafficCar = list[i]
			var gap := _gap_to(c)
			if gap < _lead_gap:
				_lead_gap = gap
				_lead = c
	_mind_forks(lane, 0.0)
	if _lead == null:
		var d := lane.length - s
		for k in route.size():
			if d > look:
				break
			var l := route[k]
			for c: TrafficCar in traffic.on_lane(l):
				if not _is_beside(c, l):
					_lead = c
					_lead_gap = d + _lead.s - _lead.half.y - half.y
					break
			_mind_forks(l, d + s)
			if _lead != null:
				break
			d += l.length
	if _lead != null and _lead_gap < look:
		var room := GAP
		if faces_blocker() or lane.junction != null and _lead.is_blocking() and _lead.lane.left != null:
			room = DETOUR
		elif also != null and _lead.lane == also:
			room = maxf(GAP, _way_out(_lead))        # para antes de não ter mais como sair de trás dele
		out = press_for(_lead_gap, v - _lead.v, room)
		if _lead.corridor != null and (_lead_gap < 0.0 or _lead.v > v):       # uma moto voltando para a faixa: abre lugar sem susto
			out = minf(press_for(_lead_gap, v - _lead.v, GAP * 0.5, 0.4), Corridor.YIELD)
		if out > accel * 0.8:
			why = "carro"
			if faces_blocker() or also != null and _lead.is_blocking() or _lead.cramped:
				_backs = TightSpot.backs(self, _lead, _lead_gap, _way_out(_lead))
	return out


## Alguém na faixa ao lado está preso atrás de uma batida e pede para entrar nesta: quem ainda pode parar com calma abre
## espaço, e o espera um pouco. Depois é a vez do seguinte: um de cada lado, como um zíper.
func _let_in() -> float:
	var c: TrafficCar = traffic.asking.get(lane.id)
	if c == null or c.asks != lane or also != null or waiting > TightSpot.ENOUGH:
		_lets = -1
		return 0.0
	var gap := _gap_to(c)
	if _lets != c.number and (gap < TightSpot.OPENING or not can_stop(gap - TightSpot.OPENING, BRAKE)):
		return 0.0
	_lets = c.number
	var out := press_for(gap, v, TightSpot.OPENING, 0.6)
	if out > accel * 0.8:
		why = "gentileza"
	return out


## Metros livres até a traseira de `c`, na mesma faixa ou na do lado.
func _gap_to(c: TrafficCar) -> float:
	return c.s - s - c.half.y - half.y


## Com `c` parado à frente: quantos metros precisa andar até ter saído de trás dele, para a faixa que está tomando ou, se
## ainda não escolheu, para o lado mais curto.
func _way_out(c: TrafficCar) -> float:
	if c.v >= 0.5:
		return INF
	var at := c.sway() + Vector2.ONE * across(lane, c.lane)
	var over := INF
	if lane.left != null if also == null else across(lane, also) > 0.0:
		over = side - at.x
	if lane.right != null if also == null else across(lane, also) < 0.0:
		over = minf(over, at.y - side)
	over += c.half.x + half.x + ROOM_BESIDE
	return over * maxf(1.0 / (TightSpot.STEER if c.is_blocking() else STEER), v / nimble) + 0.5 if over > 0.0 else 0.0


## `c` está parado na faixa que ele deixa, mas dá para sair de trás dele antes de chegar.
func _slips_by(c: TrafficCar) -> bool:
	var by := _way_out(c) < _gap_to(c)
	_tight = _tight or by and c.is_blocking()
	return by


## O da frente bateu e não sai dali, e há outra faixa por onde passar.
func faces_blocker() -> bool:
	return _lead != null and _lead.is_blocking() and also == null and lane.junction == null and (lane.left != null or lane.right != null)


## Com pressa, ou no corredor: só segura quem fecha a passagem.
func _mind_queue(by: Weaver) -> float:
	for l: Lane in [lane, also]:
		if l != null:
			traffic.place_in(l, self)        # passou à frente de alguém: a fila da faixa muda
	_tight = false
	_backs = false
	cramped = false
	var out := by.press()
	_lead = by.leader
	_lead_gap = by.leader_gap
	if out > accel * 0.8:
		why = "carro"
	return out


## Encostado (o ônibus na baia do ponto): dá para passar por ele sem sair da faixa `l`? Tem de haver espaço de onde
## este carro está até o meio da faixa para onde vai: quem está mudando de faixa aparece nas duas, com o lado medido
## da nova. Parado enquanto entra em `l`, não está encostado: vai terminar de entrar. A moto que vem pelo corredor também
## passa ao lado, até querer voltar para `l`: aí ele a deixa entrar.
func _is_beside(c: TrafficCar, l: Lane) -> bool:
	var rub := ROOM_BESIDE
	if c.corridor != null and (c.corridor.passing or c.lane != l):
		rub = Corridor.RUB
	elif c.corridor != null or c.v >= 0.5 or c.also != null and c.lane == l:
		return false
	var to := across(l, lane) if l == lane or l == also else 0.0
	var from := to + side if l == lane or l == also else 0.0
	var at := c.sway() + Vector2.ONE * across(l, c.lane)
	var room := c.half.x + half.x + rub
	return at.x - maxf(from, to) > room or minf(from, to) - at.y > room


## Quantos metros à direita do meio de `l` corre a faixa vizinha `other`.
static func across(l: Lane, other: Lane) -> float:
	return (other.pts[0] - l.pts[0]).dot(Vector3(-l.dir.z, 0.0, l.dir.x)) if other != l else 0.0


## Quem saiu da mesma faixa para outro lado: enquanto os caminhos correm juntos, também está à frente.
## `d`: metros do começo da conversão `l`, contados do começo da nossa faixa.
func _mind_forks(l: Lane, d: float) -> void:
	for other: Lane in l.forks:
		var apart: float = l.forks[other]
		for c: TrafficCar in traffic.on_lane(other):
			var gap := d + c.s - s - c.half.y - half.y
			if c.s - c.half.y < apart and d + c.s > s and gap < _lead_gap:
				_lead = c
				_lead_gap = gap


## Linhas de retenção dentro da distância de freada: reserva cada cruzamento ou para antes dele. Dois podem
## estar tão perto que, ao entrar no primeiro, já é preciso saber se o segundo está aberto.
func _mind_junctions(dt: float) -> float:
	if trip != null and trip.stops_here():
		return 0.0                          # para no ponto antes: ainda não é hora de pedir a vez
	var reach := v * v / (2.0 * BRAKE) + v * 0.6 + 4.0
	var d := to_line()
	var first := lane.junction == null
	if not first or d > 3.0 or v > 0.5:
		line_t = 0.0
	if not first or d > 1.5:
		_crept = false
	for l in route:
		if d > reach:
			break
		if l.junction != null:
			if first and d < 3.0 and v < 0.5:
				line_t += dt
			if first and _aside != 0 and d < 1.0:
				_crept = true
			# com o bico já além da linha não há mais o que esperar
			if not (first and d < -0.8 and not _crept) and (_bike_goes_first(l) or not traffic.claim(self, l, d)):
				why = "vez"
				barred = first
				return press_for(d + LINE + (minf(CREEP, half.y - 0.3) if first and _aside != 0 else 0.0), v, LINE, 0.55)
			first = false
		d += l.length
	return 0.0


## Uma moto que veio pelo corredor está ao lado, mais à frente: a vez é dela.
func _bike_goes_first(l: Lane) -> bool:
	return _lead != null and _lead.corridor != null and _lead.lane == lane and _lead_gap < 0.0 and not claims.has(l)


## Faixas de pedestres sem sinal (ou na saída de uma conversão): dá passagem a quem espera na calçada.
func _mind_crossings(dt: float) -> float:
	var out := 0.0
	var reach := v * v / (2.0 * BRAKE) + v * 0.5 + 3.0
	var d := -s
	for k in range(-1, route.size()):
		var l := lane if k < 0 else route[k]
		if d > reach + half.y:
			break
		for w3 in l.walks:
			var ahead := d + w3.x - half.y
			if ahead < -0.4 or ahead > reach:
				continue
			var w := traffic.crosswalks.walks[int(w3.z)]
			if not polite or traffic.obeys_signal(w) or not w.waiting(traffic.now):
				continue
			var spent := float(_gave.get(w.id, 0.0))
			if spent > 5.0 or (v > 1.0 and not can_stop(ahead, 2.8)):
				continue
			_gave[w.id] = spent + (dt if v < 0.4 else 0.0)
			var p := press_for(ahead + 0.2, v, LINE, 0.5)
			if p > out:
				out = p
				why = "travessia"
		d += l.length
	if _gave.size() > 6:
		_gave.clear()
	return out


## Ônibus: o ponto em que vai parar.
func _mind_stop() -> float:
	var left := trip.think() if trip != null else INF
	if left > v * v / (2.0 * BRAKE) + v * 2.0 + 10.0:
		return 0.0
	why = "ponto"
	return press_for(left + LINE, v, LINE, 0.55)


## Veículos fora da malha (a viatura do jogador, o apoio, um carro batido): cede, segue ou passa ao lado.
func _mind_others() -> float:
	var out := 0.0
	var reach := v * v / (2.0 * BRAKE) + v * 1.2 + 16.0
	for m in traffic.others:
		if m == mover or (is_urgent() or corridor != null) and absf(m.speed) < 0.6:
			continue                         # parado: já está na conta de quem procura por onde passar
		var d := m.pos - _xf.origin
		if d.length_squared() > (reach + m.half.y) ** 2 or absf(d.y) > RoadMover.STOREY or not is_instance_valid(m.owner):
			continue
		var vel := m.velocity()
		for t: float in SAMPLES:
			if t > 0.0 and absf(m.speed) < 0.6:
				break
			if not locate(m.pos + vel * t, reach):
				continue
			var right := Vector3(-way.z, 0.0, way.x)
			var wide := absf(right.dot(m.right)) * m.half.x + absf(right.dot(m.fwd)) * m.half.y
			var deep := absf(way.dot(m.right)) * m.half.x + absf(way.dot(m.fwd)) * m.half.y
			var gap := spot.x - deep - half.y
			if gap < -half.y * 1.6 or absf(spot.y - side) > wide + half.x + ROOM_BESIDE:
				continue
			if t > 0.0 and absf(gap / maxf(v, 1.5) - t) > 1.1:
				continue                     # passa antes ou depois dele
			var along := vel.dot(way)
			if absf(m.speed) < 0.6:
				var pass_at := _pass_beside(spot.y, wide)
				if not is_nan(pass_at) and gap > -1.0:
					side_to = pass_at
					# só freia se ainda não abriu o bastante
					if absf(pass_at - side) < 0.35:
						continue
					out = maxf(out, press_for(maxf(gap, 0.6), v - 1.6, 0.6, 0.4))
					break
			var p := press_for(maxf(gap, 0.1), v - along)
			if p > out:
				out = p
				why = "veículo"
				held_by = m.owner
			break
	return out


## Quanto se afastar do meio da faixa para passar ao lado de algo parado, ou NAN se não couber.
func _pass_beside(at: float, wide: float) -> float:
	var room := traffic.room_of(lane)
	var need := wide + half.x + ROOM_BESIDE + 0.08
	var best := NAN
	for to: float in [at - need, at + need]:
		if to < 0.0 and -to > room.x - half.x or to > 0.0 and to > room.y - half.x:
			continue
		if is_nan(best) or absf(to) < absf(best):
			best = to
	return best


## Gente na pista: freia para não chegar lá junto com ela.
func _mind_people() -> float:
	var out := 0.0
	var reach := v * v / (2.0 * 3.0) + v * 1.0 + 7.0
	for w in traffic.walkers:
		var d := w.pos - _xf.origin
		if d.length_squared() > (reach + half.y) ** 2 or absf(d.y) > RoadMover.STOREY:
			continue
		for t: float in SAMPLES if v > 3.0 else SAMPLES_SLOW:
			if t > 0.0 and w.vel.length_squared() < 0.05:
				break
			if not locate(w.pos + w.vel * t, reach):
				continue
			var gap := spot.x - half.y - 0.3
			# à frente dele, quem chega perto já conta; ao lado, só quem vai encostar na lataria
			if gap < -half.y * 1.5 or absf(spot.y - side) > half.x + (0.75 if gap >= 0.0 else 0.12):
				continue
			if t > 0.0 and (t < _time_to(gap) - 1.0 or t > _time_to(gap + half.y * 2.0 + 0.8) + (0.3 if gap >= 0.0 else 0.0)):
				continue                    # a pessoa chega ali antes dele, ou depois que ele já passou inteiro
			var p := press_for(maxf(gap, 0.05), v, 1.3, 0.5)
			if p > out:
				out = p
				why = "gente"
				held_by = w.who
			break
	return out


## Em quanto tempo anda mais `d` metros, acelerando de onde está.
func _time_to(d: float) -> float:
	return (sqrt(v * v + 2.0 * accel * maxf(d, 0.0)) - v) / accel


## Vem uma sirene por trás, ou de frente na mesma rua? Para que lado encostar (-1, 1), ou 0. Quem está na faixa
## da esquerda encosta à esquerda e o da direita, à direita: abre-se um corredor no meio. Numa rua de uma faixa só,
## entre carros estacionados, não sobra largura: em vez de parar na frente da viatura, ele se apressa (`hurry`) e
## sai do caminho na primeira esquina. A moto que está no corredor, por onde a sirene quer passar, também.
func _hear_siren(dt: float) -> int:
	var fed_up := false
	for m in traffic.sirens:
		var l := m.local(_xf.origin)
		var same := m.fwd.dot(forward())
		if not m.on_level(_xf.origin) or absf(same) < 0.5 or absf(l.x) > (9.0 if same > 0.0 else ONCOMING) or l.y < -m.half.y - 3.0 or l.y > (HEARD if m.loud else LIT):
			continue
		siren_t = siren_t + dt if absf(m.speed) < 1.0 else 0.0
		if siren_t > FED_UP:
			fed_up = true
			continue
		_siren_gap = l.y - m.half.y - half.y
		_shut_in = siren_t > 1.0 and same > 0.0 and _siren_gap < 5.0 and absf(l.x) < half.x + m.half.x + 0.2
		if lane.junction == null:
			var behind := same > 0.0 and l.y > 0.0 and (lane.count == 1 or corridor != null)
			boxed_t = boxed_t + dt if behind and v < 0.3 and _way_left() < PASSAGE else 0.0
			if not behind:
				hurry = false
			elif not hurry and (corridor != null or not _leaves_way() or boxed_t > BOXED):
				hurry = true
				traffic.turn_off(self)
		return -1 if same > 0.0 and lane.left == null and lane.right != null else 1
	if not fed_up:
		siren_t = maxf(0.0, siren_t - dt)
	return 0


## Nesta rua de uma faixa só, encostado o mais que dá, sobra largura para uma viatura passar?
func _leaves_way() -> bool:
	var room := traffic.room_of(lane)
	return room.x + room.y - half.x * 2.0 - 0.15 > PASSAGE


## E agora, como está: quantos metros sobram à esquerda dele.
func _way_left() -> float:
	return traffic.room_of(lane).x + sway().x - half.x


func _mind_siren(top: float) -> float:
	# no meio de uma mudança de faixa: fica na que já tem mais dele
	if also != null and not has_right() and absf(side) > absf(across(lane, also)) * 0.5:
		var gap := across(lane, also)
		traffic.swap_lanes(self)
		_shift_by(gap)
		_aside = -1 if lane.left == null and lane.right != null else 1
	var room := traffic.room_of(lane)
	side_to = -maxf(0.0, room.x - half.x - 0.15) if _aside < 0 else maxf(0.0, room.y - half.x - 0.15)
	if lane.junction != null or prev != null and s < half.y + 1.0:
		return minf(top, 5.0)                # não para no meio do cruzamento, nem com a traseira nele
	if _siren_gap > STOP_FOR:
		return minf(top, 7.0)
	why = "sirene"
	if _shut_in:
		return minf(top, 2.4)                # vai um pouco à frente, para ela ter como sair de trás
	var left := maxf(absf(side_to - side), absf(side_to - tail))        # rola até a traseira encostar também
	return minf(top, clampf(left * 2.4, 1.8, 4.5) if left > 0.15 else 0.0)


## Tiro ou batida feia perto: para longe do que está à frente, foge do que ficou para trás.
func _mind_alarm(top: float) -> float:
	var d := alarm_at - _xf.origin
	if d.dot(forward()) > 0.0:
		return 0.0 if d.length() < 45.0 and lane.junction == null else top
	return top * 1.3


## Onde o ponto cai no caminho do carro: `spot` = (metros à frente do meio, metros à direita da faixa).
func locate(p: Vector3, reach: float) -> bool:
	var d := -s
	var best := INF
	for k in range(-1, route.size()):
		var l := lane if k < 0 else route[k]
		if d > reach + half.y:
			break
		var at := RoadNetwork.project(l, p)
		var q := l.at(at)
		var off := Vector3(p.x - q.x, 0.0, p.z - q.z)
		var gap := off.length_squared()
		if gap < best - 0.01:
			best = gap
			way = l.heading(at)
			spot = Vector2(d + at, off.dot(Vector3(-way.z, 0.0, way.x)))
			if gap > 0.01 and (at <= 0.0 and k < 0 or at >= l.length and k == route.size() - 1):
				# antes do começo ou depois do fim: conta também o que sobra ao comprido
				spot.x += off.dot(way)
		d += l.length
	return best < 64.0 and spot.x > -half.y - 1.0 and spot.x < reach + half.y


# ------------------------------------------------------------------ mudar de faixa

func _consider_lanes(dt: float) -> void:
	if lane.junction != null or lane.left == null and lane.right == null or is_blocking() or corridor != null:
		return                               # no cruzamento, numa faixa só, parado de vez onde bateu, ou entre duas filas
	var left_m := lane.length - s
	var goal := trip.lane_wanted() if trip != null else null
	if also != null:
		_settle_between(goal)
		return
	if is_urgent():
		return                               # vai se chegando para ela pelas brechas (Weaver) e troca ao passar da metade
	var must := goal != lane if goal != null else not traffic.leads_on(lane, self)
	if must:
		why = why if why != "" else "sem saída"
	# o que ainda precisa ter de rua à frente, para já estar na outra faixa ao chegar à esquina
	var room := half.y + (8.0 + v * 1.4 if must and goal != null and trip.late else 12.0 + v * 2.2)
	# o da frente atrapalha há algum tempo, ou não vai sair dali
	var shut := faces_blocker()
	var slow := _lead != null and _lead_gap < 9.0 + v * 1.8 and _lead.v < lane.speed * pace - 3.5 and _lead.why != "vez" and _lead.lane == lane
	_slow_t = _slow_t + dt if slow or shut or held_by is Vehicle or alarm > 0.0 else 0.0
	if _change_t > 0.0 or v < 1.2 and not shut or left_m < room or s < half.y and not shut or has_right():
		return
	if not must and _slow_t < (0.8 if shut or held_by is Vehicle else 1.6 + patience * 0.2 + (6.0 if goal != null else 0.0)):
		return
	# para dar a volta, serve até uma faixa que não leva aonde ele vai, se depois dá tempo de voltar
	var round_it := shut and lane.length - _lead.s > TightSpot.RETURN
	for to: Lane in [lane.left, lane.right]:
		if to == null or not to.open or s < half.y and traffic.is_coming_into(to) or not round_it and not traffic.leads_on(to, self) or must and goal != null and signi(to.index - lane.index) != signi(goal.index - lane.index):
			continue
		if _fits(to, must or shut):
			_move_to(to)
			return
		if shut and waiting > TightSpot.ASK:
			asks = to
			traffic.asking[to.id] = self


## Cabe na faixa ao lado sem fechar ninguém, e vale a pena?
func _fits(to: Lane, must: bool) -> bool:
	var ahead := INF
	for c: TrafficCar in traffic.on_lane(to):
		var d := c.s - s
		var gap := absf(d) - c.half.y - half.y
		if d >= 0.0:
			ahead = minf(ahead, gap)
			if gap < 2.0 + maxf(0.0, v - c.v) * 1.6:
				return false
		elif gap < 3.0 + maxf(0.0, c.v - v) * 1.8:
			return false
	for t in to.prev:                        # e quem ainda sai do cruzamento para ela
		for c: TrafficCar in traffic.on_lane(t):
			if s + t.length - c.s - c.half.y - half.y < 3.0 + maxf(0.0, c.v - v) * 1.8:
				return false
	for m in traffic.others:
		var at := RoadNetwork.project(to, m.pos)
		if m.pos.distance_to(to.at(at)) < m.half.x + 1.6 and at > s - 12.0 - maxf(0.0, m.speed - v) * 2.0 and at < s + 16.0 + v * 1.5:
			return false
	return must or ahead > _lead_gap + 8.0 or held_by is Vehicle


func _move_to(to: Lane) -> void:
	var gap := across(lane, to)
	traffic.switch_lane(self, to)
	_shift_by(gap)
	_change_t = 5.0
	_slow_t = 0.0


## Com pressa, andando entre duas faixas: conta como dele a que precisa pegar, ou a que já tem mais do carro.
func _settle_between(goal: Lane) -> void:
	if not is_urgent() or lane.length - s < half.y + 1.0:
		return
	var gap := across(lane, also)
	var there := side / gap                  # 0: no meio da sua; 1: no meio da outra
	if there > 0.6 and goal != lane or there > 0.4 and goal == also:
		traffic.swap_lanes(self)
		_shift_by(gap)


func _shift_by(gap: float) -> void:
	side -= gap
	tail -= gap
	side_to -= gap
	if weaver != null:
		weaver.slot -= gap


# ------------------------------------------------------------------ buzina e luzes

func _honk_at_blocker() -> void:
	if _horn_t > 0.0 or waiting < patience:
		return
	var blocked := held_by != null and why in ["veículo", "gente"]
	# o da frente dormiu no verde
	if not blocked and _lead != null and _lead_gap < 5.0 and _lead.waiting > 3.0 and _lead.why == "" and _lead.lane == lane:
		blocked = true
	if not blocked and not faces_blocker():
		return
	_horn_t = traffic.rng.randf_range(4.5, 10.0)
	traffic.horn(self)


## Farol aceso: à noite, no túnel e, de moto, o dia inteiro.
func needs_lights() -> bool:
	return traffic.dark or bike or lane.in_tunnel(s)


func _signal() -> void:
	blinker = 0
	if (also != null or absf(side) > 1.0) and corridor == null:
		blinker = 1 if side < 0.0 else -1
	elif absf(side_to) > 0.4 and v < 3.0 and corridor == null:
		blinker = signi(int(signf(side_to)))
	else:
		var t := next_turn()
		if t != null and t.turn != Turn.STRAIGHT and (lane.junction != null or lane.length - s < 38.0):
			blinker = 1 if t.turn == Turn.RIGHT else -1
	if trip != null and not trip.signals:
		blinker = 0
	elif trip != null and trip.blinker != 0:
		blinker = trip.blinker
	var on := FleetCar.DRIVER | Vehicle.Light.ON
	var lit := needs_lights() and habit != Motorist.Habit.NO_LIGHTS
	if lit:
		on |= Vehicle.Light.HEAD
	if habit == Motorist.Habit.DEAD_LAMP:
		on |= FleetCar.DEAD_LAMP
	if _backs:
		on |= Vehicle.Light.REVERSE
	elif a < -0.7 or v < 0.15:
		on |= Vehicle.Light.STOP
	if blinker in [-1, 2]:
		on |= Vehicle.Light.LEFT
	if blinker in [1, 2]:
		on |= Vehicle.Light.RIGHT
	body.lights = on
	if limping:
		var car := body.awake
		car.indicator = blinker
		car.headlights = lit
		car.brake_light = on & Vehicle.Light.STOP != 0
		car.refresh_lights()


# ------------------------------------------------------------------ andar

func step(delta: float) -> void:
	v = maxf(v + a * delta, 0.0)
	var go := v * delta if not _backs or v > 0.0 else -TightSpot.BACK * delta
	s += go
	while s > lane.length:
		if route.is_empty():
			s = lane.length
			v = 0.0
			break
		traffic.next_lane(self)
	_slide(delta)
	_put(go, delta)


## Vai para o lado que quer, tão mais devagar quanto menor a velocidade.
func _slide(delta: float) -> void:
	var gap := side_to - side
	var most := minf(nimble, v * (Weaver.STEER if weaver != null or corridor != null else TightSpot.STEER if _tight else STEER))
	var want := clampf(gap * 1.5, -most, most)
	side_v = move_toward(side_v, want, delta * 3.2)
	if v < 0.05:
		side_v = 0.0
	side += side_v * delta
	tail += (side - tail) * (1.0 - exp(-v * delta / base))
	if is_inside():
		if also != null:
			traffic.left_lane(self)
		astray = astray and absf(yaw_off) > 0.15
	elif also == null and lane.junction == null and (is_urgent() or corridor != null):
		var beside := lane.left if side < 0.0 else lane.right
		if beside != null:
			traffic.straddle(self, beside)


func _put(go: float, delta: float) -> void:
	var front := path_at(base * 0.5)
	var back := path_at(-base * 0.5)
	var dir := (front - back)
	var climb := atan2(dir.y, base)           # nas rampas, o carro inclina com elas
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.001 else lane.heading(s)
	var right := Vector3(-dir.z, 0.0, dir.x)
	var at := (front + back) * 0.5 + right * (side + tail) * 0.5
	var yaw := atan2(-dir.x, -dir.z) - atan2(side - tail, base)
	yaw_off *= exp(-absf(go) / 2.2)
	yaw += yaw_off
	var before := _xf
	_xf = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, climb), at)
	var turned := angle_difference(atan2(before.basis.z.x, before.basis.z.z), yaw) if go > 0.004 else 0.0
	var curve := clampf(-turned / go, -0.35, 0.35) if go > 0.004 else 0.0
	if go > 0.004:
		_steer = Util.damp(_steer, clampf(-atan(curve * base), -0.6, 0.6), 9.0, delta)
	body.steer = _steer
	body.spin = fposmod(body.spin - go / wheel_r, TAU)
	if bike:
		body.foot = Saddle.footing(v)
		body.bank = Util.damp(body.bank, Motorcycle.lean_for(v, -curve), 6.0, delta)
	if limping:
		body.awake.follow_road(_xf, go, _steer)
	else:
		traffic.fleet.carry(body, _xf)
		traffic.fleet.set_solid(body, waiting > 1.2)
	mover.put(_xf, v if go >= 0.0 else -TightSpot.BACK, curve)
	mover.loud = is_loud()


## Põe o carro na malha sem vir de lugar nenhum (acabou de surgir, ou voltou de uma batida).
func settle() -> void:
	_put(0.0, 0.016)
	body.before = _xf
	mover.put(_xf, v, 0.0)


## Fica parado a `at` metros do começo da faixa e `off` à direita do meio dela, com o nariz `turn` radianos para a
## esquerda e as rodas da frente viradas `wheels`.
func stand(at: float, off: float, turn: float, wheels: float) -> void:
	traffic.shift(self, at)
	v = 0.0
	a = 0.0
	side = off - tan(turn) * base * 0.5
	tail = off + tan(turn) * base * 0.5
	side_to = side
	_steer = wheels
	settle()


## Encostou em alguém: freia no ato, e o motorista leva um tempo até seguir.
func bump() -> void:
	v = minf(v, 0.8)
	a = -HARD
	alarm = 2.5
	alarm_at = _xf.origin + forward() * 4.0


## Solto na física: o lugar dele é o do Vehicle.
func follow_body() -> void:
	_xf = body.awake.global_transform.orthonormalized()
	v = maxf(body.awake.speed, 0.0)
