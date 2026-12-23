class_name TrailFollower
extends RefCounted
## Faz um NPC andar atrás de alguém pisando no mesmo rastro: contorna esquinas, sobe escadarias e
## atravessa becos por onde o líder passou, sem precisar de busca de caminho. Usado por quem está
## sob custódia, por quem é acompanhado até algum lugar e por policiais aliados.
##
## Onde há espaço, anda meio passo ao lado do rastro (`side`), para não tapar a câmera; em beco
## estreito volta para trás do líder. Quem acompanha de igual para igual (`abreast`) anda no passo
## do líder, sem ficar para trás, e troca de lado quando o seu não dá. Árvore, poste ou banco no meio do caminho dele não
## é falta de espaço: chega para um lado, passa e volta (`_lane`).

const CRUMB := 0.35              # um ponto do rastro a cada tanto
const MAX_CRUMBS := 400
const ROOM := 1.5                # quem estava ao lado e vai para trás deixa o líder abrir esta distância
const AHEAD := 6                 # quantos passos (CRUMB) à frente procura o que está no caminho...
const DETOURS := [1.0, 0.72, 0.45, 1.35, 0.0]    # ... e por onde passa então: frações do afastamento para o lado
const SLIM := 0.26               # largura de ombros, para isso (raio, m)

var leader: Node3D
var npc: NPC
var gap := 1.25                  # distância que mantém do líder, pelo rastro
var side := -0.55                # deslocamento lateral (negativo = esquerda de quem anda)
var tight_gap := 0.0             # onde não cabe ao lado, fica a esta distância atrás (0 = a mesma)
var max_speed := 4.5
var abreast := false             # lado a lado: no passo do líder e de qualquer lado
var stopped := false             # espera onde está

var _trail := PackedVector3Array()
var _side_now := 0.0
var _lane := 0.0                 # afastamento neste momento: o de sempre, ou o que desvia de alguma coisa
var _lane_timer := 0.0
var _side_timer := 0.0
var _doubt := 0                  # vezes seguidas em que o lado pareceu ter mudado (livre ou não)
var _lead := Vector3.INF         # onde o líder estava...
var _pace := 0.0                 # ... e a que velocidade anda
var _heading := Vector3.FORWARD  # o rumo do último passo dele


func _init(p_npc: NPC, p_leader: Node3D) -> void:
	npc = p_npc
	leader = p_leader


func reset() -> void:
	_trail.clear()


## Comprimento do rastro que falta até o líder.
func trail_length() -> float:
	var s := 0.0
	var prev := npc.global_position
	for p in _trail:
		s += prev.distance_to(p)
		prev = p
	return s + prev.distance_to(leader.global_position)


## O mesmo para quem anda ao lado: conta no rumo do rastro, sem o afastamento para o lado.
func _lag() -> float:
	var s := 0.0
	for i in _trail.size():
		s += _trail[i].distance_to(_trail[i + 1] if i + 1 < _trail.size() else leader.global_position)
	var out := _lateral(_trail[0])
	var d := _trail[0] - npc.global_position
	var across := absf(d.dot(out))
	return s + maxf(0.0, d.dot(Vector3(out.z, 0.0, -out.x))) + maxf(0.0, across - absf(_lane) - 0.3)


func tick(delta: float) -> void:
	var lp := leader.global_position
	if abreast and _lead.is_finite():
		_pace = lerpf(_pace, minf(lp.distance_to(_lead) / delta, max_speed), minf(1.0, delta * 8.0))
	_lead = lp
	var last := _trail[_trail.size() - 1] if not _trail.is_empty() else npc.global_position
	if last.distance_to(lp) > CRUMB:
		_heading = _flat(lp - last)
		_trail.append(lp)
		if _trail.size() > MAX_CRUMBS:
			_trail.remove_at(0)
	if stopped or _trail.is_empty():
		return
	_side_timer -= delta
	if _side_timer <= 0.0:
		_side_timer = 0.2
		_choose_side()
	_lane_timer -= delta
	if _lane_timer <= 0.0:
		_lane_timer = 0.1
		_lane = _way_through()
	var left := _lag() if abreast and _side_now != 0.0 else trail_length()
	var want := tight_gap if _side_now == 0.0 and tight_gap > 0.0 else gap
	if left <= (want if _pace < 0.5 else CRUMB) or _side_now == 0.0 and tight_gap > 0.0 and left < ROOM:
		return
	var speed := clampf((_pace if _pace >= 0.5 else 0.0) + (left - want) * 2.2, 0.35, max_speed)
	var budget := speed * delta
	# avança pelos pontos do rastro; o último trecho vai com o deslocamento lateral
	while not _trail.is_empty() and budget >= 0.0:
		var target := _trail[0] + _lateral(_trail[0]) * _lane
		if npc.drive(target, speed, delta) > 0.12:
			return
		_trail.remove_at(0)
		budget = -1.0


## Ao lado ou atrás. Quem muda também de distância só troca quando tem certeza: um poste não é um beco.
func _choose_side() -> void:
	var now := 0.0
	if absf(side) > 0.01:
		if _side_free(side):
			now = side
		elif abreast and _side_free(-side):
			now = -side
	if now == _side_now:
		_doubt = 0
		return
	_doubt += 1
	var sure := 3 if now == 0.0 or _side_now == 0.0 or not _side_free(_side_now) else 8       # se este lado serve, sem pressa
	if tight_gap <= 0.0 or _doubt >= sure:
		_doubt = 0
		_side_now = now


## O afastamento com que passa por tudo o que há nos próximos passos.
func _way_through() -> float:
	if _side_now == 0.0:
		return 0.0
	var space := npc.get_world_3d().direct_space_state
	var points := _next_steps(space)
	for k: float in DETOURS:
		if _is_open(space, points, _side_now * k):
			return _side_now * k
	return _side_now


## O passo que ele acaba de dar e os próximos: pelo rastro e, dali em diante, em frente.
func _next_steps(space: PhysicsDirectSpaceState3D) -> PackedVector3Array:
	var first := _lateral(_trail[0])
	var points := PackedVector3Array([_trail[0] - Vector3(first.z, 0.0, -first.x) * CRUMB])
	for i in mini(_trail.size(), AHEAD):
		points.append(_trail[i])
	while points.size() <= AHEAD:
		var p := points[points.size() - 1] + _heading * CRUMB
		var y: Variant = WalkProbe.ground_y(space, p)
		if y == null:
			break
		points.append(Vector3(p.x, float(y), p.z))
	return points


func _is_open(space: PhysicsDirectSpaceState3D, points: PackedVector3Array, off: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = WalkProbe.shape(SLIM)
	q.collision_mask = WalkProbe.MASK
	for i in points.size():
		var d := _flat(points[i + 1] - points[i]) if i + 1 < points.size() else _heading
		var p := points[i] + Vector3(-d.z, 0.0, d.x) * off
		q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, (WalkProbe.LOW + WalkProbe.HIGH) * 0.5, 0))
		if not space.intersect_shape(q, 1).is_empty():
			return false
		if absf(off) > absf(_side_now):          # mais para fora: cuidado com o meio-fio
			var y: Variant = WalkProbe.ground_y(space, p)
			if y == null or absf(float(y) - points[i].y) > 0.12:
				return false
	return true


## Para a direita de quem anda no rastro. Com o líder parado em cima do último ponto, vale o rumo em que ele vinha: se
## dependesse de onde está quem segue, o lugar giraria junto, e ele daria voltas em torno do líder.
func _lateral(at: Vector3) -> Vector3:
	var d := (_trail[1] if _trail.size() > 1 else leader.global_position) - at
	d = _flat(d) if Vector2(d.x, d.z).length() > CRUMB * 0.5 else _heading
	return Vector3(-d.z, 0.0, d.x)


func _flat(d: Vector3) -> Vector3:
	d.y = 0.0
	return d.normalized() if d.length() > 0.001 else _heading


func _side_free(which: float) -> bool:
	var at := _trail[0]
	var off := _lateral(at) * (which + signf(which) * 0.3)
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.7, 0), at + Vector3(0, 0.7, 0) + off, 1 | 8 | 32)
	if not npc.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		return false
	# degrau ou barranco ao lado: melhor ficar no rastro
	var p := at + off
	var g := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.7, 0), p + Vector3(0, -0.5, 0), 1)
	var hit := npc.get_world_3d().direct_space_state.intersect_ray(g)
	return not hit.is_empty() and absf((hit["position"] as Vector3).y - at.y) < 0.12
