class_name RoadSense
extends RefCounted
## O que faz quem está a pé quando um carro vem para cima: leva um instante para perceber, sai para o lado livre
## (um passo com calma, ou um salto, conforme a pressa) e reclama. Quem não tem para onde ir ou não vê a tempo
## é atingido: devagar, é só um esbarrão; mais que isso, `struck` avisa quem cuida das consequências.

signal struck(npc: NPC, car: Vehicle, velocity: Vector3)
signal scared(npc: NPC, car: Vehicle, speed: float)

const HORIZON := 1.5                    # segundos à frente em que o carro assusta
const LOUD_HORIZON := 3.2               # com buzina ou sirene
const CLEAR := 0.75                     # folga que a pessoa quer do carro (m)
const BODY := 0.24
const HARM := 2.4                       # batida mais lenta que isso só empurra (m/s)
const REACT := [0.12, 0.42]             # segundos até sair do lugar
const FORGET := 1.2
const MAX_PACE := 4.6

var crowd: Crowd

var _minds: Dictionary = {}             # id da instância → {wait, seen, told}
var _rng := RandomNumberGenerator.new()


func _init(c: Crowd) -> void:
	crowd = c
	_rng.seed = c.layout.seed_value + 313


func tick(delta: float) -> void:
	for m in RoadMover.all:
		var car := m.owner as Vehicle
		if car != null and absf(m.speed) > 0.9:
			_watch(m, car, delta)
	for id: int in _minds.keys():
		_minds[id].seen = float(_minds[id].seen) + delta
		if float(_minds[id].seen) > FORGET:
			_minds.erase(id)


## Quem está em volta do carro, da multidão ou da história.
func _people(m: RoadMover, reach: float) -> Array[NPC]:
	var out := crowd.people_near(m.pos, reach)
	for id: String in WorldRegistry.entities:
		var n := WorldRegistry.entities[id] as NPC
		if n != null and n.visible and n.global_position.distance_to(m.pos) < reach:
			out.append(n)
	return out


func _watch(m: RoadMover, car: Vehicle, delta: float) -> void:
	var v := absf(m.speed)
	var way := signf(m.speed)
	var horizon := LOUD_HORIZON if m.loud else HORIZON
	for n in _people(m, v * horizon + m.half.y + 2.0):
		if absf(n.global_position.y - m.pos.y) > 2.0:
			continue
		var at := m.local(n.global_position)
		var ahead := at.y * way
		if ahead < -m.half.y - 0.4:
			continue
		var side := at.x - m.bend(at.y)
		var gap := absf(side) - m.half.x
		if absf(at.x) - m.half.x < BODY and ahead < m.half.y + BODY:
			_touch(n, m, car, at)
		elif gap < CLEAR + minf(v * 0.02, 0.4) and not n.is_dodging():
			_alarm(n, m, car, side, maxf(ahead - m.half.y, 0.0) / v, delta)


## A lataria chegou na pessoa.
func _touch(n: NPC, m: RoadMover, car: Vehicle, at: Vector2) -> void:
	# de que lado ela está: na frente (ou atrás, de ré) leva a batida; ao lado, só é empurrada
	var h := m.half
	var way := signf(m.speed)
	var front := h.y - at.y * way < h.x - absf(at.x) + 0.35
	var out := m.fwd * way if front else m.right * signf(at.x)
	var hit := car.linear_velocity.dot(out)
	if hit >= HARM and n.mode == NPC.Mode.AMBIENT and n.busy_by == null and struck.has_connections():
		_minds.erase(n.get_instance_id())
		struck.emit(n, car, car.linear_velocity)
		return
	var need := (h.y - at.y * way if front else h.x - absf(at.x)) + BODY + 0.04
	n.shove(out * need)
	_grumble(n, car, "esbarrao")


func _alarm(n: NPC, m: RoadMover, car: Vehicle, side: float, left: float, delta: float) -> void:
	var id := n.get_instance_id()
	if not _minds.has(id):
		var wait := _rng.randf_range(REACT[0], REACT[1])
		_minds[id] = {"wait": wait * (0.4 if m.loud or n.is_noticing() else 1.0), "seen": 0.0, "told": false}
		if left > 0.5:
			n.rig.look_target = m.pos + Vector3(0, 1.0, 0)
	var mind: Dictionary = _minds[id]
	mind.seen = 0.0
	mind.wait = float(mind.wait) - delta
	if float(mind.wait) > 0.0:
		return
	# para o lado em que já está; bem no meio, ou sem espaço, para o outro
	var s := signf(side) if absf(side) > 0.05 else (1.0 if _rng.randf() < 0.5 else -1.0)
	var to := _spot(n, m, s, side)
	if not to.is_finite():
		to = _spot(n, m, -s, side)
	if not to.is_finite():
		if n.is_seated():
			return
		n.hold(m.pos)            # sem saída: se encolhe e torce
		n.held = false
		mind.wait = 0.3
		return
	var pace := clampf(n.global_position.distance_to(to) / maxf(left - 0.12, 0.22), 1.3, MAX_PACE)
	n.dodge(to, pace, m.pos)
	if pace > 2.6 and absf(m.speed) > 4.0:
		scared.emit(n, car, absf(m.speed))
		_grumble(n, car, "quase")


## Lugar livre ao lado do caminho do carro, ou INF.
func _spot(n: NPC, m: RoadMover, s: float, side: float) -> Vector3:
	var need := s * (m.half.x + CLEAR + 0.3) - side
	var from := n.global_position
	for k: float in [1.0, 0.72]:
		var p := from + m.right * need * k
		p.y = from.y
		var y: Variant = WalkProbe.ground_y(n.get_world_3d().direct_space_state, p)
		if y == null or absf(float(y) - from.y) > 0.6:
			continue
		p.y = float(y)
		if n.fits_at(p):
			return p
	return Vector3.INF


func _grumble(n: NPC, car: Vehicle, what: String) -> void:
	var player := WorldRegistry.player as Player
	if player == null or player.ride != car or n.mode != NPC.Mode.AMBIENT or n.busy_by != null or DialogueManager.is_active():
		return
	var id := n.get_instance_id()
	if _minds.has(id) and bool(_minds[id].told):
		return
	if _minds.has(id):
		_minds[id].told = true
	if _rng.randf() < 0.6:
		n.comment(PoliceText.line("direcao/" + what))
