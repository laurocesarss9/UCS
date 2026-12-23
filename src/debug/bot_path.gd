class_name BotPath
extends RefCounted
## O caminho a pé de um robô num trecho curto, contornando o que estiver no meio: carros parados, gente, postes, muros.
## Quem joga faz isso com os olhos; aqui é uma grade pequena, examinada só por onde a procura passa.

const CELL := 0.45
const REACH := 18.0                     # não procura mais longe do que isto (m)
const STEP_UP := 0.45                   # degrau mais alto que Ventura sobe
const MASK := 1 | 4 | 8 | 32            # cenário, gente, veículos e objetos
const BODY := 0.3

const AROUND := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

var _space: PhysicsDirectSpaceState3D
var _query := PhysicsShapeQueryParameters3D.new()
var _from: Vector3
var _floor := {}                        # casa da grade → altura do chão (NAN: não dá para ficar ali)


## De onde `who` está até `near` metros de `to`. Vazio: não há por onde.
static func find(who: CollisionObject3D, to: Vector3, near: float) -> PackedVector3Array:
	var p := BotPath.new()
	p._space = who.get_world_3d().direct_space_state
	p._from = who.global_position
	p._query.shape = WalkProbe.shape(BODY)
	p._query.collision_mask = MASK
	p._query.exclude = [who.get_rid()]
	return p._search(to, near)


func _search(to: Vector3, near: float) -> PackedVector3Array:
	var goal := Vector2(to.x, to.z)
	_floor[Vector2i.ZERO] = _from.y           # está ali: vale, mesmo encostado em alguma coisa
	var came := {}
	var cost := {Vector2i.ZERO: 0.0}
	var open := {Vector2i.ZERO: _spot(Vector2i.ZERO).distance_to(goal)}
	while not open.is_empty():
		var at := Vector2i.ZERO
		var least := INF
		for k: Vector2i in open:
			if open[k] < least:
				least = open[k]
				at = k
		open.erase(at)
		if _spot(at).distance_to(goal) < maxf(near, CELL):
			return _trace(came, at)
		for d: Vector2i in AROUND:
			var next := at + d
			var c: float = cost[at] + Vector2(d).length() * CELL
			if c >= float(cost.get(next, INF)) or c > REACH * 2.0 or Vector2(next).length() * CELL > REACH:
				continue
			var y := _height(next, float(_floor[at]))
			if is_nan(y) or absf(y - float(_floor[at])) > STEP_UP:
				continue
			cost[next] = c
			came[next] = at
			open[next] = c + _spot(next).distance_to(goal)
	return PackedVector3Array()


func _spot(k: Vector2i) -> Vector2:
	return Vector2(_from.x + k.x * CELL, _from.z + k.y * CELL)


## O chão da casa, vindo de um chão a `from_y`, ou NAN se há alguma coisa nela.
func _height(k: Vector2i, from_y: float) -> float:
	if _floor.has(k):
		return _floor[k]
	var p := _spot(k)
	var y: Variant = WalkProbe.ground_y(_space, Vector3(p.x, from_y, p.y))
	var out := NAN
	if y != null:
		_query.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, float(y) + (WalkProbe.LOW + WalkProbe.HIGH) * 0.5, p.y))
		if _space.intersect_shape(_query, 1).is_empty():
			out = float(y)
	_floor[k] = out
	return out


func _trace(came: Dictionary, at: Vector2i) -> PackedVector3Array:
	var out := PackedVector3Array()
	while came.has(at):
		var p := _spot(at)
		out.append(Vector3(p.x, float(_floor[at]), p.y))
		at = came[at]
	out.reverse()
	return out
