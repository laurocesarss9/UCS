class_name RideWatch
extends RefCounted
## O que quem vai no banco do carona repara em como Ventura dirige: batida, sinal vermelho, pressa, contramão, calçada,
## sirene à toa, carro nas últimas. Com as luzes ligadas é emergência, e só batida e capotamento contam.

signal noticed(what: String)            # chave em parceiro.json/direcao

const TICK := 0.2
const BUMP := 3.4                       # m/s: batida que merece comentário...
const HARD := 8.5                       # ... e a que assusta
const BUMP_EVERY := 1.5
const HOLD := {"capotou": 1.0, "calcada": 1.2, "contramao": 1.6, "rapido": 3.0, "sirene": 16.0, "amassada": 5.0}      # segundos até reparar
const RED_SINCE := 1.0                  # o sinal já estava vermelho há tanto tempo (s)
const HASTE := 1.55                     # vezes a velocidade da rua...
const HASTE_MORE := 3.0                 # ... e mais isto (m/s)
const RUIN := 38.0                      # estado do carro (0 a 100)
const YARD := 48.0                      # no pátio da base, quem manda é quem conhece

var director: PoliceDirector
var car: Vehicle

var _t := 0.0
var _for: Dictionary = {}               # o quê → segundos seguidos (INF: já reparou, espera passar)
var _ahead: RoadNetwork.Lane = null     # a faixa em que o carro vinha
var _bump_cd := 0.0


func _init(d: PoliceDirector) -> void:
	director = d


func begin(v: Vehicle) -> void:
	end()
	car = v
	car.crashed.connect(_on_crashed)


func end() -> void:
	if is_instance_valid(car) and car.crashed.is_connected(_on_crashed):
		car.crashed.disconnect(_on_crashed)
	car = null
	_ahead = null
	_for.clear()


func tick(delta: float) -> void:
	_bump_cd = maxf(0.0, _bump_cd - delta)
	_t += delta
	if _t < TICK or not is_instance_valid(car):
		return
	var dt := _t
	_t = 0.0
	var at := car.global_position
	var fwd := -car.global_transform.basis.z
	var v := car.linear_velocity.length()
	var free := car.siren == Vehicle.Siren.OFF and not _at_base(at)
	var near := {}
	if Traffic.current != null:
		near = Traffic.current.net.nearest(at, Vector3.ZERO, 7.0)
	var lane: RoadNetwork.Lane = near.get("lane")
	_hold("capotou", car.global_transform.basis.y.y < 0.25, dt)
	_hold("calcada", free and v > 3.0 and _on_sidewalk(at), dt)
	_hold("contramao", free and v > 5.0 and lane != null and float(near.gap) < 1.7 and lane.heading(near.s).dot(fwd) < -0.7, dt)
	_hold("rapido", free and v > (lane.speed if lane != null else RoadNetwork.FAST) * HASTE + HASTE_MORE, dt)
	_hold("sirene", car.siren == Vehicle.Siren.SOUND and director.is_idle() and director.calls.state == CallDirector.State.QUIET, dt)
	_hold("amassada", car.condition < RUIN, dt)
	_watch_light(at, lane if lane != null and lane.heading(near.s).dot(fwd) > 0.7 else null, free and v > 3.0)


## Reparou? Só depois de durar um pouco, e uma vez até a situação acabar.
func _hold(what: String, on: bool, dt: float) -> void:
	if not on:
		_for.erase(what)
		return
	_for[what] = float(_for.get(what, 0.0)) + dt
	if float(_for[what]) >= float(HOLD[what]) and _for[what] < INF:
		_for[what] = INF
		noticed.emit(what)


## Entrou no cruzamento com o sinal dele fechado?
func _watch_light(at: Vector3, lane: RoadNetwork.Lane, counts: bool) -> void:
	if _ahead != null and _ahead.to != null and _ahead.to.rect.has_point(Vector2(at.x, at.z)):
		var j := _ahead.to
		var plan := Traffic.current.plan
		if counts and j.lights and plan.aspect(j, _ahead.group) == SignalPlan.Aspect.RED \
				and SignalPlan.CYCLE - plan.red_left(j, _ahead.group) > _red_from(_ahead.group) + RED_SINCE:
			noticed.emit("sinal")
		_ahead = null
	elif lane != null:
		_ahead = lane


## Segundo do ciclo em que o vermelho deste grupo começa.
static func _red_from(group: int) -> float:
	return float(SignalPlan.GREEN[group]) + SignalPlan.YELLOW


func _on_sidewalk(at: Vector3) -> bool:
	var block := director.layout.block_at(at.x, at.z)
	return not block.is_empty() and bool(block.city) and not director.layout.is_carriageway(at.x, at.z)


func _at_base(at: Vector3) -> bool:
	var base: Variant = WorldRegistry.get_target_position(PoliceDirector.BASE)
	return base != null and at.distance_to(base) < YARD


func _on_crashed(strength: float, _point: Vector3, _other: Node) -> void:
	if strength < BUMP or _bump_cd > 0.0:
		return
	_bump_cd = BUMP_EVERY
	noticed.emit("batida_forte" if strength > HARD else "batida")
