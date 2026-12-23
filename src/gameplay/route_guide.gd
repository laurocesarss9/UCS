class_name RouteGuide
extends Node
## O caminho até onde Ventura vai, para o minimapa e o mapa: pelas ruas e respeitando a mão, para quem dirige;
## pelas calçadas, becos e escadarias, para quem está a pé. O destino é o ponto marcado no mapa ou, sem ele, o do
## chamado, o de quem está sob custódia ou o da missão. Dirigindo, diz também a próxima conversão.

const Lane := RoadNetwork.Lane
const Turn := RoadNetwork.Turn
const MARK := "destino"                  # o ponto marcado no mapa, em WorldRegistry.markers
const MARK_COLOR := UITheme.TEAL
const EVERY := 0.2
const REPLAN := 1.4                      # refaz o caminho no máximo a cada tantos segundos
const OFF_CAR := 17.0                    # mais longe que isto da linha, mudou de caminho
const OFF_FOOT := 11.0
const NEAR_ENOUGH := 26.0                # perto assim o marcador basta
const ARRIVE_CAR := 16.0
const ARRIVE_FOOT := 7.0
const ACROSS := 21.0                     # o destino pode ficar de qualquer lado da rua, avenida inclusive
const JOIN_CAR := 7.0                    # a linha sai de onde se está e entra no caminho a tantos metros à frente
const JOIN_FOOT := 2.0
const WALK_COST := 4.0                   # um metro a pé depois de estacionar pesa como tantos de carro

var line := PackedVector3Array()         # do jogador ao destino; vazio sem rota
var left := 0.0                          # metros que faltam
var color := MARK_COLOR
var driving_route := false

var _layout: CityLayout
var _driving: Driving
var _path := PackedVector3Array()
var _cum := PackedFloat32Array()
var _turns: Array[Dictionary] = []       # [{at, side, street}] na ordem do caminho
var _at := 0.0
var _seg := 0
var _goal := Vector3.INF
var _t := 0.0
var _plan_t := 0.0


func setup(layout: CityLayout, driving: Driving) -> void:
	name = "Rota"
	_layout = layout
	_driving = driving
	EventBus.player_teleported.connect(func(_p: Vector3) -> void: _drop())


# ------------------------------------------------------------------ destino marcado no mapa

func mark(x: float, z: float) -> void:
	WorldRegistry.set_marker(MARK, Vector3(x, _layout.surface_height(x, z), z), {"color": MARK_COLOR, "label": "Destino"})
	_drop()


func unmark() -> void:
	WorldRegistry.clear_marker(MARK)
	_drop()


func marked() -> Vector3:
	return WorldRegistry.markers[MARK].position if WorldRegistry.markers.has(MARK) else Vector3.INF


## Para onde ir agora: {position, color, radius}. Vazio se não há para onde.
func target() -> Dictionary:
	var from := WorldRegistry.player.global_position if WorldRegistry.player != null else Vector3.ZERO
	for id: String in [MARK, "chamado", Custody.MARKER]:
		if WorldRegistry.markers.has(id):
			return _outside(WorldRegistry.markers[id], from)
	for w: Dictionary in MissionManager.get_waypoints():
		return _outside(w, from)
	return {}


## Dentro da área procurada não há mais caminho a mostrar.
func _outside(m: Dictionary, from: Vector3) -> Dictionary:
	var area := str(m.get("kind", "")) == "area"
	if area and Vector2(from.x - m.position.x, from.z - m.position.z).length() < float(m.get("radius", 20.0)):
		return {}
	return {"position": m.position, "color": m.get("color", UITheme.ACCENT)}


# ------------------------------------------------------------------ ciclo

func _process(delta: float) -> void:
	_plan_t -= delta
	_t -= delta
	if _t > 0.0 or WorldRegistry.player == null:
		return
	_t = EVERY
	update()


func update() -> void:
	var p: Vector3 = _driving.car.global_position if _driving.is_driving() else WorldRegistry.player.global_position
	_check_arrival(p)
	var to := target()
	if to.is_empty() or Vector2(to.position.x - p.x, to.position.z - p.z).length() < NEAR_ENOUGH:
		_drop()
		return
	color = to.color
	var wheels := _driving.is_driving()
	if wheels != driving_route or not _goal.is_finite() or _goal.distance_to(to.position) > 6.0:
		driving_route = wheels
		_plan(p, to.position)
	elif not _follow(p) and _plan_t <= 0.0:
		_plan(p, to.position)
	_rest(p)


func _check_arrival(p: Vector3) -> void:
	var m := marked()
	if not m.is_finite():
		return
	var d := Vector2(m.x - p.x, m.z - p.z).length()
	# de carro, chegar à porta da quadra já é chegar: o resto se faz a pé
	var by_car := _driving.is_driving()
	if d < (ARRIVE_CAR if by_car else ARRIVE_FOOT) or by_car and d < 55.0 and not _path.is_empty() and left < 9.0:
		unmark()
		EventBus.notification_requested.emit("Você chegou ao destino", "positive")


func _drop() -> void:
	_path = PackedVector3Array()
	_goal = Vector3.INF
	_turns.clear()
	line = PackedVector3Array()
	left = 0.0
	_plan_t = 0.0


func _plan(p: Vector3, to: Vector3) -> void:
	_plan_t = REPLAN
	_goal = to
	_at = 0.0
	_seg = 0
	_turns.clear()
	if driving_route:
		var way := by_street(_layout.streets, p, -_driving.car.global_transform.basis.z, to)
		_path = way.get("points", PackedVector3Array())
		_turns.assign(way.get("turns", []))
	else:
		_path = _layout.ped.route(p, to)
	_cum = PackedFloat32Array([0.0])
	for i in range(1, _path.size()):
		_cum.append(_cum[i - 1] + _path[i - 1].distance_to(_path[i]))
	_follow(p)


## Onde se está no caminho. Falso se saiu dele.
func _follow(p: Vector3) -> bool:
	if _path.size() < 2:
		return false
	var best := INF
	var ahead := 0.0
	var i := maxi(_seg - 1, 0)
	while i < _path.size() - 1 and (i < _seg + 4 or ahead < 60.0):
		var a := _path[i]
		var d := _path[i + 1] - a
		var k := clampf((p - a).dot(d) / maxf(d.length_squared(), 0.001), 0.0, 1.0)
		var q := a + d * k
		var gap := Vector2(q.x - p.x, q.z - p.z).length() + absf(q.y - p.y) * 0.5
		if gap < best - 0.01:
			best = gap
			_seg = i
			_at = _cum[i] + d.length() * k
		ahead += d.length()
		i += 1
	return best < (OFF_CAR if driving_route else OFF_FOOT)


func _rest(p: Vector3) -> void:
	line = PackedVector3Array()
	left = 0.0
	if _path.size() < 2:
		return
	line.append(p)
	# entra no caminho logo à frente, sem cortar em diagonal até a próxima esquina
	var i := _seg
	var on := minf(_at + (JOIN_CAR if driving_route else JOIN_FOOT), _cum[_cum.size() - 1])
	while i < _path.size() - 2 and _cum[i + 1] < on:
		i += 1
	line.append(_path[i].lerp(_path[i + 1], clampf((on - _cum[i]) / maxf(_cum[i + 1] - _cum[i], 0.001), 0.0, 1.0)))
	line.append_array(_path.slice(i + 1))
	left = _cum[_cum.size() - 1] - _at


## A próxima conversão de quem dirige: {side (RoadNetwork.Turn), dist, street}. Sem nenhuma pela frente, `side` é
## STRAIGHT e `dist` é o que falta até o destino. Vazio a pé ou sem rota.
func next_turn() -> Dictionary:
	if not driving_route or line.is_empty():
		return {}
	for t in _turns:
		if t.at > _at - 2.0:
			return {"side": t.side, "dist": maxf(t.at - _at, 0.0), "street": t.street}
	return {"side": Turn.STRAIGHT, "dist": left, "street": ""}


# ------------------------------------------------------------------ pelas ruas

## O caminho mais curto pela malha, de quem está em `from` virado para `dir`: {points, turns, length}. Se por ali
## não há saída (a pista que deixa a cidade), manda dar meia-volta. Vazio se não houver caminho.
static func by_street(net: RoadNetwork, from: Vector3, dir: Vector3, to: Vector3) -> Dictionary:
	var way := _shortest(net, net.nearest(from, dir), to)
	if way.is_empty():
		var other := net.nearest(from, -dir)
		way = _shortest(net, other, to)
		if not way.is_empty():
			(way.turns as Array).push_front({"at": 0.0, "side": Turn.BACK, "street": String(other.lane.road.get("name", ""))})
	return way


static func _shortest(net: RoadNetwork, a: Dictionary, to: Vector3) -> Dictionary:
	var b := net.nearest(to, Vector3.ZERO, 110.0)
	if a.is_empty() or b.is_empty():
		return {}
	var best := {}
	var cost := INF
	for l in net.lanes_near(to, float(b.gap) + ACROSS):
		var s := RoadNetwork.project(l, to)
		var gap := l.at(s).distance_to(Vector3(to.x, 0.0, to.z))
		if gap > float(b.gap) + ACROSS:
			continue
		var way := _trace(_legs(net, a.lane, a.s, l, s), a.s, s)
		if not way.is_empty() and way.length + gap * WALK_COST < cost:
			cost = way.length + gap * WALK_COST
			best = way
	return best


static func _legs(net: RoadNetwork, a: Lane, s0: float, b: Lane, s1: float) -> Array[Lane]:
	# as faixas ao lado, de mesmo sentido, até a ponta: por qualquer uma se sai do trecho
	var side := {a: [a] as Array[Lane]}
	var queue: Array[Lane] = [a]
	while not queue.is_empty():
		var l: Lane = queue.pop_front()
		for o: Lane in [l.left, l.right]:
			if o != null and not side.has(o):
				side[o] = (side[l] as Array[Lane]) + ([o] as Array[Lane])
				queue.append(o)
	if not side.has(b) or s1 > RoadNetwork.project(b, a.at(s0)) - 3.0:
		return net.route(a, b)
	# o destino ficou para trás neste mesmo trecho: dá a volta na quadra
	var out: Array[Lane] = []
	var best := INF
	for l: Lane in side:
		for t in l.next:
			var way: Array[Lane] = net.route(t, b) if t.open else ([] as Array[Lane])
			var run := 0.0
			for w in way:
				run += w.length
			if not way.is_empty() and run < best:
				best = run
				out = (side[l] as Array[Lane]) + way
	return out


static func _trace(legs: Array[Lane], s0: float, s1: float) -> Dictionary:
	if legs.is_empty():
		return {}
	var pts := PackedVector3Array()
	var turns: Array[Dictionary] = []
	var total := 0.0
	var s := s0
	for i in legs.size():
		var l := legs[i]
		var on: Lane = legs[i + 1] if i + 1 < legs.size() else null
		if on != null and (l.left == on or l.right == on):
			s = RoadNetwork.project(on, l.at(s))         # muda de faixa sem sair do lugar
			continue
		var end := l.length if on != null else maxf(s1, s)
		if l.junction != null and l.turn != Turn.STRAIGHT:
			turns.append({"at": total, "side": l.turn, "street": String(l.next[0].road.get("name", ""))})
		pts.append(l.at(s))
		for k in l.pts.size():
			if l.cum[k] > s + 0.1 and l.cum[k] < end - 0.1:
				pts.append(l.pts[k])
		pts.append(l.at(end))
		total += end - s
		s = 0.0
	return {"points": pts, "turns": turns, "length": total}
