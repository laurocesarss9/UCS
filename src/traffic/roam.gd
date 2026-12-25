class_name Roam
extends RoadTrip
## Roda pela cidade sem sair do mapa nem sumir da rua: é o carro que alguém procura (CallStolenCar). Dirige como os outros,
## sem pressa; em cada esquina prefere uma rua nova, sem se afastar demais de onde começou. A polícia pode mandar encostar.
## Quem foge dela (Getaway) escolhe as ruas do mesmo jeito, com outras preferências.

const MEMORY := 6                      # não volta às últimas ruas por onde passou
const WHIM := 5.0                      # quanto o acaso pesa na escolha

var identity := {}                     # que carro é: {kind, paint, plate} (CarFile.find)
var home := Vector3.INF                # em volta de onde roda...
var leash := Vector2(150.0, 320.0)     # ... e a que distância dali começa a querer voltar, e quer muito (m)

var _want: Lane = null                 # faixa em que quer estar para virar na esquina
var _street: Lane = null
var _been: Array[Vector2i] = []


func _init(p_identity: Dictionary = {}) -> void:
	identity = p_identity
	needed = true
	stays = true
	stoppable = true


func paint() -> int:
	return int(identity.get("paint", -1))


func plate() -> int:
	return int(identity.get("plate", -1))


func enter_street(c: TrafficCar) -> void:
	super(c)
	if not home.is_finite():
		home = c.position()


func lane_wanted() -> Lane:
	if car.lane.junction != null:
		return null
	if not car.lane.leads_inside():
		for beside: Lane in [car.lane.right, car.lane.left]:
			if beside != null and beside.leads_inside():
				return beside                    # daqui só se sai do mapa
	return _want


func turn_at(l: Lane) -> Lane:
	var best: Lane = null
	var score := -INF
	for t in l.next:
		var to := t.next[0]
		if not to.goes_on:
			continue
		var value := _worth(l, t, to) + car.traffic.rng.randf() * WHIM
		if value > score:
			score = value
			best = t
	return best


## Quanto vale virar por `t`, da rua `l` para a rua `to`.
func _worth(_l: Lane, t: Lane, to: Lane) -> float:
	var out := -_repeats(to)
	match t.turn:
		RoadNetwork.Turn.BACK:
			out -= 14.0
		RoadNetwork.Turn.LEFT:
			out -= 1.0
	if home.is_finite():
		out -= _homesick(to)
	return out


## O que custa se afastar de casa: nada até a ponta da guia, e cada vez mais dali em diante.
func _homesick(to: Lane) -> float:
	return 12.0 * maxf(to.at(to.length).distance_to(home) - leash.x, 0.0) / (leash.y - leash.x)


## O que custa voltar a uma rua por onde acabou de passar (as mais recentes, mais).
func _repeats(to: Lane) -> float:
	var out := 0.0
	var way := _way(to)
	for i in _been.size():
		if _been[i] == way or _been[i] == Vector2i(way.y, way.x):
			out += 5.0 + i
	return out


static func _way(l: Lane) -> Vector2i:
	return Vector2i(l.from.id if l.from != null else -1, l.to.id if l.to != null else -1)


func step(_dt: float) -> void:
	if car.loose or car.lane == _street or car.lane.junction != null or car.lane == car.also:
		return
	if _street == null or _way(car.lane) != _way(_street):
		_enter(car.lane)
	else:
		_street = car.lane


## Entrou numa rua: guarda por onde passou e escolhe de novo o que vem depois.
func _enter(l: Lane) -> void:
	_street = l
	_been.append(_way(l))
	if _been.size() > MEMORY:
		_been.pop_front()
	_want = _lane_for(l)
	if not car.has_right():
		car.route.clear()
		car.traffic.extend(car)


## Em que faixa da rua nova quer ficar (nulo: tanto faz).
func _lane_for(_l: Lane) -> Lane:
	return null
