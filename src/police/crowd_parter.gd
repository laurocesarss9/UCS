class_name CrowdParter
extends RefCounted
## Abre caminho na calçada: quem está na frente de alguém correndo dá um passo para o lado, olha e
## depois segue a vida. Quem não consegue sair a tempo leva um esbarrão.

const AHEAD := 7.5               # olha até aqui à frente de quem corre
const WIDTH := 1.1               # meia largura da faixa que precisa ficar livre
const STEP_SPEED := 3.0
const HOLD := 1.7                # segundos afastado antes de seguir
const EVERY := 0.1

signal bumped(n: NPC)            # a pessoa não saiu a tempo do caminho do primeiro corredor

var crowd: Crowd
var moved := 0                   # quantas pessoas já deram passagem
var _aside: Array[Dictionary] = []      # {npc, to, t, runner}
var _bumped: Dictionary = {}     # id da instância → já esbarrou
var _t := 0.0


func _init(c: Crowd) -> void:
	crowd = c


## `runners`: quem corre (Node3D) e a velocidade de cada um (Vector3), em pares.
func tick(delta: float, runners: Array) -> void:
	for i in range(_aside.size() - 1, -1, -1):
		var a := _aside[i]
		var n: NPC = a.npc
		a.t += delta
		if not is_instance_valid(n) or n.busy_by != self or float(a.t) > HOLD:
			if is_instance_valid(n) and n.busy_by == self:
				n.hand_back()
			_aside.remove_at(i)
			continue
		if float(a.t) < 0.6:
			n.drive(a.to, STEP_SPEED, delta, false)
		if is_instance_valid(a.runner):
			n.face_point((a.runner as Node3D).global_position)
			n.rig.look_target = (a.runner as Node3D).global_position + Vector3(0, 1.5, 0)
	_t -= delta
	if _t > 0.0:
		return
	_t = EVERY
	for k in runners.size():
		_clear_way(runners[k][0], runners[k][1], runners, k == 0)


func _clear_way(who: Node3D, vel: Vector3, runners: Array, first: bool) -> void:
	vel.y = 0.0
	if vel.length() < 2.5:
		return
	var dir := vel.normalized()
	var side := Vector3(-dir.z, 0.0, dir.x)
	for n in crowd.people_near(who.global_position, AHEAD):
		if n.busy_by != null or n.is_seated() or runners.any(func(r: Array) -> bool: return r[0] == n):
			continue
		var to := n.global_position - who.global_position
		var ahead := to.dot(dir)
		var off := to.dot(side)
		if ahead < -0.2 or absf(off) > WIDTH or absf(to.y) > 1.6:
			continue
		if first and ahead < 0.7 and absf(off) < 0.5 and not _bumped.has(n.get_instance_id()):
			_bumped[n.get_instance_id()] = true
			bumped.emit(n)
		_step_aside(n, side, off, who)


func _step_aside(n: NPC, side: Vector3, off: float, who: Node3D) -> void:
	var first := 1.0 if off >= 0.0 else -1.0
	for s: float in [first, -first]:
		var p := n.global_position + side * (s * (WIDTH + 0.25) - off)
		if not n.fits_at(p):
			continue
		var y: Variant = WalkProbe.ground_y(n.get_world_3d().direct_space_state, p)
		if y == null or absf(float(y) - n.global_position.y) > 0.35:
			continue
		if not n.take_over(self):
			return
		n.hold()
		if not n.has_umbrella():
			n.rig.pose = "palms"
		_aside.append({"npc": n, "to": Vector3(p.x, float(y), p.z), "t": 0.0, "runner": who})
		moved += 1
		return


func release() -> void:
	for a in _aside:
		if is_instance_valid(a.npc) and (a.npc as NPC).busy_by == self:
			(a.npc as NPC).hand_back()
	_aside.clear()
	_bumped.clear()
