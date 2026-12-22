class_name TrailFollower
extends RefCounted
## Faz um NPC andar atrás de alguém pisando no mesmo rastro: contorna esquinas, sobe escadarias e
## atravessa becos por onde o líder passou, sem precisar de busca de caminho. Usado por quem está
## sob custódia, por quem é acompanhado até algum lugar e por policiais aliados.
##
## Onde há espaço, anda meio passo ao lado do rastro (`side`), para não tapar a câmera; em beco
## estreito volta para trás do líder.

const CRUMB := 0.35              # um ponto do rastro a cada tanto
const MAX_CRUMBS := 400

var leader: Node3D
var npc: NPC
var gap := 1.25                  # distância que mantém do líder, pelo rastro
var side := -0.55                # deslocamento lateral (negativo = esquerda de quem anda)
var max_speed := 4.5
var stopped := false             # espera onde está

var _trail := PackedVector3Array()
var _side_now := 0.0
var _side_timer := 0.0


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


func tick(delta: float) -> void:
	var lp := leader.global_position
	var last := _trail[_trail.size() - 1] if not _trail.is_empty() else npc.global_position
	if last.distance_to(lp) > CRUMB:
		_trail.append(lp)
		if _trail.size() > MAX_CRUMBS:
			_trail.remove_at(0)
	if stopped or _trail.is_empty():
		return
	var left := trail_length()
	if left <= gap:
		return
	_side_timer -= delta
	if _side_timer <= 0.0:
		_side_timer = 0.2
		_side_now = side if absf(side) > 0.01 and _side_free() else 0.0
	var speed := clampf((left - gap) * 2.2, 0.35, max_speed)
	var budget := speed * delta
	# avança pelos pontos do rastro; o último trecho vai com o deslocamento lateral
	while not _trail.is_empty() and budget >= 0.0:
		var target := _trail[0] + _lateral(_trail[0]) * _side_now
		if npc.drive(target, speed, delta) > 0.12:
			return
		_trail.remove_at(0)
		budget = -1.0


func _lateral(at: Vector3) -> Vector3:
	var next := _trail[1] if _trail.size() > 1 else leader.global_position
	var d := next - at
	d.y = 0.0
	if d.length() < 0.05:
		d = leader.global_position - npc.global_position
		d.y = 0.0
	d = d.normalized()
	return Vector3(-d.z, 0.0, d.x)


func _side_free() -> bool:
	var at := _trail[0]
	var off := _lateral(at) * (side + signf(side) * 0.3)
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.7, 0), at + Vector3(0, 0.7, 0) + off, 1 | 8 | 32)
	if not npc.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		return false
	# degrau ou barranco ao lado: melhor ficar no rastro
	var p := at + off
	var g := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.7, 0), p + Vector3(0, -0.5, 0), 1)
	var hit := npc.get_world_3d().direct_space_state.intersect_ray(g)
	return not hit.is_empty() and absf((hit["position"] as Vector3).y - at.y) < 0.12
