class_name Wheelman
extends RefCounted
## Quem não larga o volante depois de um tranco: com o carro solto na física, escolhe a faixa mais fácil de retomar e
## dirige até ela. Encostou em alguma coisa, dá ré e tenta de novo, algumas vezes. De volta ao rumo (`lined_up`), quem o
## chamou devolve o carro à malha (Traffic.rejoin).

const Lane := RoadNetwork.Lane
const REACH := 20.0                      # procura faixas até aqui (m)
const TOP := 11.0                        # anda assim até se endireitar (m/s)
const SHARP := 5.5                       # e assim com o volante todo virado
const HELD := 0.7                        # sem sair do lugar por tanto tempo (s): dá ré
const BACK := 1.3                        # por quanto tempo (s)
const TRIES := 4
const LIMIT := 14.0                      # não conseguiu em tantos segundos: desiste
const NEAR := 1.9                        # da faixa (m), e quase no rumo dela (rad): endireitou
const SKEW := 0.4
const LOOK_EVERY := 0.3

var car: Vehicle
var net: RoadNetwork
var lined_up := false
var beaten := false                      # preso: não há como sair dali

var _lane: Lane
var _look_t := 0.0
var _held := 0.0
var _back := 0.0
var _turn := 1.0                         # para que lado o volante estava quando empacou
var _tries := 0
var _t := 0.0


func _init(v: Vehicle, n: RoadNetwork) -> void:
	car = v
	net = n
	car.hands = true


## Um passo de física ao volante.
func tick(dt: float) -> void:
	_t += dt
	_look_t -= dt
	var p := car.global_position
	var fwd := _flat(-car.global_transform.basis.z).normalized()
	if _lane == null or _look_t <= 0.0:
		_look_t = LOOK_EVERY
		_lane = _easiest(p, fwd)
	if _lane == null or _t > LIMIT:
		_give_in()
		return
	var at := RoadNetwork.project(_lane, p)
	var ahead := at + 6.0 + maxf(car.speed, 0.0) * 0.55
	var aim := _lane.at(ahead) + _lane.heading(_lane.length) * maxf(ahead - _lane.length, 0.0)
	var to := car.global_transform.affine_inverse() * aim
	var angle := atan2(to.x, -to.z)
	lined_up = _back <= 0.0 and car.speed > 1.0 and _flat(p - _lane.at(at)).length() < NEAR \
		and absf(fwd.angle_to(_lane.heading(at))) < SKEW and at < _lane.length - 0.5
	car.handbrake = false
	if _back > 0.0:
		_back -= dt
		car.accel = -0.85
		car.steer_input = -_turn
		return
	car.steer_input = clampf(angle * 2.2, -1.0, 1.0)
	car.accel = clampf(((TOP if absf(angle) < 0.6 else SHARP) - car.speed) * 0.5, -1.0, 1.0)
	_held = _held + dt if absf(car.speed) < 0.6 else maxf(_held - dt * 2.0, 0.0)
	if _held > HELD:
		_held = 0.0
		_tries += 1
		_turn = signf(angle) if absf(angle) > 0.05 else 1.0
		_back = BACK
		if _tries > TRIES:
			_give_in()


## Tira as mãos do volante.
func let_go() -> void:
	car.hands = false
	car.accel = 0.0
	car.steer_input = 0.0
	car.handbrake = false


func _give_in() -> void:
	beaten = true
	let_go()


## Perto e mais ou menos no rumo em que o carro já está. Num cruzamento, a que começa logo adiante.
func _easiest(p: Vector3, fwd: Vector3) -> Lane:
	var best: Lane = null
	var score := INF
	for l in net.lanes_near(p, REACH):
		if not l.goes_on:
			continue
		var at := RoadNetwork.project(l, p)
		if at > l.length - 3.0:
			continue
		var gap := _flat(p - l.at(at)).length()
		var cost := gap + absf(fwd.angle_to(l.heading(at))) * 7.0 - (2.0 if l == _lane else 0.0)
		if gap < REACH and cost < score:
			score = cost
			best = l
	return best


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
