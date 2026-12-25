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
const TRAFFIC_HORIZON := 0.9            # os carros do trânsito param sozinhos: só assusta o que está em cima
const RUN_OVER := 3.4                   # vida que Ventura perde por m/s do carro que o pega a pé

var crowd: Crowd

var _minds: Dictionary = {}             # id da instância → {wait, seen, told}
var _spared := 0.0                      # segundos até um carro poder atingir Ventura de novo
var _rng := RandomNumberGenerator.new()


func _init(c: Crowd) -> void:
	crowd = c
	_rng.seed = c.layout.seed_value + 313


func tick(delta: float) -> void:
	for m in RoadMover.all:
		var car := m.owner as Vehicle
		if car == null:
			continue
		if absf(m.speed) > 0.9:
			_watch(m, car, delta)
		elif car.is_down() and not car.is_parked():
			_step_back(m, car)
	_watch_traffic(delta)
	for id: int in _minds.keys():
		_minds[id].seen = float(_minds[id].seen) + delta
		if float(_minds[id].seen) > FORGET:
			_minds.erase(id)


## Quem está em volta do carro, da multidão ou da história.
func _people(m: RoadMover, reach: float) -> Array[NPC]:
	var out := crowd.people_near(m.pos, reach)
	for id: String in WorldRegistry.entities:
		var n := WorldRegistry.entities[id] as NPC
		if n != null and n.visible and n.seating == null and n.global_position.distance_to(m.pos) < reach:
			out.append(n)
	return out


func _watch(m: RoadMover, car: Vehicle, delta: float) -> void:
	var horizon := LOUD_HORIZON if m.loud else HORIZON
	for n in _people(m, absf(m.speed) * horizon + m.half.y + 2.0):
		_mind(n, m, car, delta)


func _mind(n: NPC, m: RoadMover, car: Vehicle, delta: float) -> void:
	if absf(n.global_position.y - m.pos.y) > 2.0:
		return
	var v := absf(m.speed)
	var way := signf(m.speed)
	var at := m.local(n.global_position)
	var ahead := at.y * way
	if ahead < -m.half.y - 0.4:
		return
	var side := at.x - m.bend(at.y)
	var gap := absf(side) - m.half.x
	if absf(at.x) - m.half.x < BODY and ahead < m.half.y + BODY:
		_touch(n, m, car, at)
	elif gap < CLEAR + minf(v * 0.02, 0.4) and not n.is_dodging():
		_alarm(n, m, car, side, maxf(ahead - m.half.y, 0.0) / v, delta)


## Uma moto parada que tomba: quem está do lado em que ela cai pula para trás.
func _step_back(m: RoadMover, moto: Vehicle) -> void:
	var line := m.local(moto.global_position).x          # a dos pneus: ela tomba para o outro lado
	if absf(line) < 0.12:
		return
	for n in _people(m, m.half.y + 1.0):
		var at := m.local(n.global_position)
		if n.seating != null or n.is_dodging() or (at.x - line) * line > 0.0 or not m.covers(n.global_position, BODY):
			continue
		var to := _spot(n, m, -signf(line), at.x)
		if to.is_finite():
			n.dodge(to, 2.6, moto.global_position)


## Os motoristas do trânsito freiam para quem está na pista (Traffic.walkers). Sobra quem surge em cima da hora:
## a pessoa salta de lado; Ventura, se não sair, leva a batida.
func _watch_traffic(delta: float) -> void:
	_spared = maxf(0.0, _spared - delta)
	if Traffic.current == null:
		return
	for w in Traffic.current.walkers:
		if not is_instance_valid(w.who):
			continue
		for m in RoadMover.near(w.who.global_position, 11.0):
			if not (m.owner is TrafficCar) or m.speed < 1.2:
				continue
			var n := w.who as NPC
			if n == null:
				_run_over(w.who as Player, m)
				continue
			if m.local(n.global_position).y - m.half.y < m.speed * TRAFFIC_HORIZON:
				_mind(n, m, null, delta)


func _run_over(p: Player, m: RoadMover) -> void:
	if p == null or _spared > 0.0 or p.health <= 0.0:
		return
	var at := m.local(p.global_position)
	if absf(at.x) > m.half.x + 0.22 or at.y < -m.half.y or at.y > m.half.y + 0.45 or m.speed < 1.8 or absf(p.global_position.y - m.pos.y) > 1.2:
		return
	_spared = 1.5
	var front := at.y > m.half.y - 0.6
	var strength := m.speed * (1.0 if front else 0.35)
	p.damage(strength * RUN_OVER, "carro")
	p.stagger(clampf(strength * 0.09, 0.2, 0.9))
	p.rig.flinch(m.fwd if front else m.right * signf(at.x), clampf(strength * 0.12, 0.3, 1.0))
	AudioManager.play_sfx_3d("batida_leve", p.global_position + Vector3(0, 0.7, 0), clampf(-12.0 + strength, -12.0, -2.0), 0.8, 50.0)
	(m.owner as TrafficCar).bump()


## A lataria chegou na pessoa.
func _touch(n: NPC, m: RoadMover, car: Vehicle, at: Vector2) -> void:
	# de que lado ela está: na frente (ou atrás, de ré) leva a batida; ao lado, só é empurrada
	var h := m.half
	var way := signf(m.speed)
	var front := h.y - at.y * way < h.x - absf(at.x) + 0.35
	var out := m.fwd * way if front else m.right * signf(at.x)
	var hit := m.velocity().dot(out) if car == null else car.linear_velocity.dot(out)
	if car != null and hit >= HARM and n.mode == NPC.Mode.AMBIENT and n.busy_by == null and struck.has_connections():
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
	if car != null and pace > 2.6 and absf(m.speed) > 4.0:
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
	if car == null or player == null or player.ride != car or n.mode != NPC.Mode.AMBIENT or n.busy_by != null or DialogueManager.is_active():
		return
	var id := n.get_instance_id()
	if _minds.has(id) and bool(_minds[id].told):
		return
	if _minds.has(id):
		_minds[id].told = true
	if _rng.randf() < 0.6:
		n.comment(PoliceText.line("direcao/" + what, null, {"veiculo": PoliceText.MOTO if car is Motorcycle else PoliceText.CAR}))
