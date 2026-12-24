class_name Curb
extends RefCounted
## Um lugar para encostar numa rua, e a procura pelo melhor: fora da esquina, da faixa de pedestres e do ponto de
## ônibus, e onde não haja carro estacionado entre este e a calçada. Usam a viatura que vem atender (SupportUnit) e
## quem a polícia mandou encostar (PullOver).

const Lane := RoadNetwork.Lane
const STEP := 1.5                      # passo da procura (m)
const TRIES := 21
const EDGE := 0.15                     # folga até o meio-fio
## O que um lugar ruim custa, em metros que valeria andar para fugir dele.
const COSTS := {"batida": 40.0, "travessia": 9.0, "ponto": 6.0, "estacionado": 3.5, "aperto": 4.0}

var lane: Lane
var at := 0.0                          # meio do carro, em metros na faixa
var pull := 0.0                        # e quanto fica à direita do meio dela (negativo: à esquerda)
var beside := Vector3.ZERO             # na calçada, ao lado do carro
var cost := INF


## O melhor lugar perto de `want`, entre `low` e `high` metros da faixa. `half`: meia largura e meio comprimento do
## carro; `left`: do lado esquerdo (rua de mão única).
static func find(traffic: Traffic, l: Lane, want: float, half: Vector2, low: float, high: float, left: bool = false) -> Curb:
	var out := Curb.new()
	out.lane = l
	var space := traffic.room_of(l)
	var room := maxf((space.x if left else space.y) - half.x - EDGE, 0.02)
	out.pull = -room if left else room
	var tight := 0.0 if l.count > 1 or (space.y if left else space.x) + room - half.x > TrafficCar.PASSAGE else float(COSTS.aperto)
	var bus := traffic.layout.bus
	for k in TRIES:
		@warning_ignore("integer_division")
		var s := want + STEP * float((k + 1) / 2) * (1.0 if k % 2 == 1 else -1.0)
		if s < low or s > high:
			continue
		var c := absf(s - want) * 0.5 + tight
		if l.walks.any(func(w: Vector3) -> bool: return s + half.y + 0.5 > w.x and s - half.y - 0.5 < w.y):
			c += float(COSTS.travessia)
		for st in bus.stops:
			if st.lane == l and absf(s - st.door + bus.front_door) < half.y + bus.half.z + 2.0:
				c += float(COSTS.ponto)
		if traffic.on_lane(l).any(func(o: TrafficCar) -> bool: return o.trip != null and o.trip.blocks and absf(o.s - s) < o.half.y + half.y + 1.5):
			c += float(COSTS.batida)
		var p := sidewalk(traffic.layout, l, s, left)
		for o in traffic.fleet.parked_near(l.at(s) + (p - l.at(s)) * 0.6, 4.0):
			if absf((o.at.origin - p).dot(l.heading(s))) < o.half.z + 0.55:
				c += float(COSTS.estacionado)
				break
		if c < out.cost:
			out.cost = c
			out.at = s
			out.beside = p
	return out


## Na calçada, ao lado de quem encostou a `s` metros da faixa.
static func sidewalk(layout: CityLayout, l: Lane, s: float, left: bool) -> Vector3:
	var off: float = RoadNetwork.lane_offsets(l.road)[l.index]
	var curb := RoadNetwork.width_of(l.road) * 0.5 + (off if left else -off)
	var ahead := l.heading(s)
	var side := Vector3(-ahead.z, 0.0, ahead.x).normalized() * (-1.0 if left else 1.0)
	if l.road.has("way"):
		return l.at(s + 0.3) + side * (curb - 0.7)        # no túnel e no elevado não há calçada: rente à mureta
	var p := l.at(s + 0.3) + side * (curb + 0.8)
	p.y = layout.surface_height(p.x, p.z)
	return p
