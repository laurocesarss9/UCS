class_name BusService
extends RefCounted
## Os ônibus das linhas (BusNetwork) em serviço: quantos rodam a cada hora, espalhados pelo trajeto, e quais viram
## carro de verdade no trânsito quando passam perto do jogador. Também responde por quem está subindo ou descendo:
## enquanto isso a pessoa não conversa com ninguém.

const TICK := 0.5
const NIGHT := Vector2(22.5, 5.0)      # com menos carros na rua, das 22h30 às 5h
const SIGN_ROWS := 8                   # fileiras de assets/vehicles/letreiros.png
const SPREAD := 0.2                    # quanto a distância entre um ônibus e outro varia no começo
## Quanto dos lugares vai ocupado, por hora do dia.
const LOAD := [0.12, 0.08, 0.06, 0.06, 0.12, 0.35, 0.75, 0.95, 0.85, 0.6, 0.5, 0.5, 0.6, 0.6, 0.5, 0.55, 0.7, 0.92, 0.95, 0.75, 0.55, 0.42, 0.32, 0.2]

var traffic: Traffic
var net: BusNetwork
var trips: Array[BusTrip] = []
var rng := RandomNumberGenerator.new()
var floor_y := 0.9                     # altura do corredor e do degrau de baixo
var step_y := 0.36
var stats := {"subiram": 0, "desceram": 0}

var _t := 0.0
var _load := -1.0


func _init(t: Traffic) -> void:
	traffic = t
	net = t.layout.bus
	rng.seed = t.layout.seed_value + 1722
	var m := VehicleCatalog.model(BusNetwork.MODEL)
	floor_y = float(m.cabin.floor)
	step_y = BusCabin.low_step(m)


func tick(dt: float, hour: float) -> void:
	for t in trips:
		if t.car != null:
			t.step(dt)
	_t -= dt
	if _t > 0.0:
		return
	_t = TICK
	_roster(hour)
	_fill_seats(hour)
	for t in trips:
		if t.car == null:
			t.drift(TICK)
		elif (t.is_lost() or t.retiring) and t.car.position().distance_to(traffic.center()) > Traffic.NEAR_SPAWN and not traffic.sees(t.car):
			traffic.drop(t.car)               # volta a surgir na linha dele, em outro lugar


## Quem passa por perto entra no trânsito. `warm`: a cena acabou de ser cortada, pode surgir à vista.
func show(warm: bool) -> void:
	if not traffic.enabled:
		return
	for t in trips:
		if t.car != null or t.is_resting() or t.retiring:
			continue
		var spot := t.line.spot(t.at)
		var l: RoadNetwork.Lane = spot[0]
		if l.junction != null or l.length < net.half.z * 2.0 + 2.0 or traffic.is_closed(l):
			continue
		if traffic.may_appear(l.at(float(spot[1])), l.dir, net.half.z, warm):
			var car := traffic.spawn(BusNetwork.MODEL, l, float(spot[1]), t)
			if car != null:
				t.enter_street(car)


# ------------------------------------------------------------------ quantos na rua

func _roster(hour: float) -> void:
	var night := hour >= NIGHT.x or hour < NIGHT.y
	for l in net.lines:
		var on: Array[BusTrip] = []
		for t in trips:
			if t.line == l and not t.retiring:
				on.append(t)
		var want := l.count.y if night else l.count.x
		if on.is_empty() and want > 0:
			var from := rng.randf() * l.length
			for k in want:
				var at := from + l.length * (k + rng.randf_range(-SPREAD, SPREAD)) / want
				trips.append(BusTrip.new(self, l, k, fposmod(at, l.length)))
		elif on.size() < want:
			trips.append(BusTrip.new(self, l, _free_number(l), _widest_gap(l, on)))
		elif on.size() > want:
			on[on.size() - 1].retiring = true
	for i in range(trips.size() - 1, -1, -1):
		if trips[i].retiring and trips[i].car == null:
			trips.remove_at(i)


func _free_number(l: BusNetwork.Line) -> int:
	for n in 32:
		if not trips.any(func(t: BusTrip) -> bool: return t.line == l and t.number == n):
			return n
	return 0


## O meio do maior intervalo entre dois ônibus da linha.
func _widest_gap(l: BusNetwork.Line, on: Array[BusTrip]) -> float:
	var ats := on.map(func(t: BusTrip) -> float: return t.at)
	ats.sort()
	var best := 0.0
	var from := 0.0
	for i in ats.size():
		var a: float = ats[i]
		var b: float = ats[i + 1] if i + 1 < ats.size() else float(ats[0]) + l.length
		if b - a > best:
			best = b - a
			from = a
	return fposmod(from + best * 0.5, l.length)


func _fill_seats(hour: float) -> void:
	var i := int(hour) % 24
	var k := lerpf(LOAD[i], LOAD[(i + 1) % 24], hour - floorf(hour))
	if absf(k - _load) > 0.02:
		_load = k
		VehicleCatalog.set_crowding(BusNetwork.MODEL, k)


# ------------------------------------------------------------------ detalhes

func hiss(c: TrafficCar) -> void:
	AudioManager.play_sfx_3d("onibus_ar", c.transform() * Vector3(1.2, 0.8, -net.front_door), -7.0, rng.randf_range(0.94, 1.06), 55.0)


func npc_prompt(_n: NPC) -> String:
	return ""
