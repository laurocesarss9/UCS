class_name CarSteps
extends RefCounted
## Caminho a pé em volta de um carro parado: de onde alguém está até uma porta (ou outro ponto ao lado dele), dando a
## volta na lataria pelo lado mais curto e, se puder, sem poste nem parede no meio.

const CLEAR := 0.5                 # do meio do corpo à lataria, ao dobrar uma quina (m)
const RUB := 0.2                   # e o mínimo num trecho reto: a porta já fica bem perto
const BLOCKED := 8.0               # quanto pesa, em metros, um trecho com alguma coisa no caminho


static func around(car: Vehicle, from: Vector3, to: Vector3) -> PackedVector3Array:
	var half := _half(car)
	var a := _out_of(_flat(car, from), half)
	var b := _out_of(_flat(car, to), half)
	var corners: Array[Vector2] = []
	for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		corners.append((half + Vector2(CLEAR, CLEAR)) * k)
	var space := car.get_world_3d().direct_space_state
	var best: Array[Vector2] = [b]
	var best_cost := INF
	for first in 4:
		for turn: int in [1, -1]:
			for count in 4:
				var way: Array[Vector2] = []
				for k in count:
					way.append(corners[posmod(first + turn * k, 4)])
				way.append(b)
				var cost := _cost(car, space, a, way, half, best_cost)
				if cost < best_cost:
					best_cost = cost
					best = way
	var out := PackedVector3Array()
	for p in best:
		out.append(_ground(car, space, p))
	return out


## O carro está no meio do caminho reto de `a` a `b`?
static func is_between(car: Vehicle, a: Vector3, b: Vector3) -> bool:
	return _crosses(_flat(car, a), _flat(car, b), _half(car) + Vector2(RUB, RUB))


## Metros do caminho, mais o que pesa cada trecho obstruído. INF se passa por dentro do carro.
static func _cost(car: Vehicle, space: PhysicsDirectSpaceState3D, from: Vector2, way: Array[Vector2], half: Vector2, limit: float) -> float:
	var cost := 0.0
	var at := from
	for p in way:
		if _crosses(at, p, half + Vector2(RUB, RUB)):
			return INF
		cost += at.distance_to(p)
		at = p
	if cost >= limit:
		return cost
	at = from
	for p in way:
		if at.distance_to(p) > 0.05 and not WalkProbe.clear(space, _ground(car, space, at), _ground(car, space, p)):
			cost += BLOCKED
		at = p
	return cost


static func _half(car: Vehicle) -> Vector2:
	var half := car.footprint_half()
	return Vector2(half.x, half.z)


static func _flat(car: Vehicle, p: Vector3) -> Vector2:
	var l := car.footprint().affine_inverse() * p
	return Vector2(l.x, l.z)


static func _ground(car: Vehicle, space: PhysicsDirectSpaceState3D, p: Vector2) -> Vector3:
	var out := car.footprint() * Vector3(p.x, 0.0, p.y)
	var y: Variant = WalkProbe.ground_y(space, out)
	if y != null:
		out.y = float(y)
	return out


## Quem está encostado (ou dentro) da lataria começa do lado de fora dela, pela face mais próxima.
static func _out_of(p: Vector2, half: Vector2) -> Vector2:
	var h := half + Vector2(RUB, RUB) * 1.05
	if absf(p.x) >= h.x or absf(p.y) >= h.y:
		return p
	if h.x - absf(p.x) < h.y - absf(p.y):
		return Vector2(h.x * (1.0 if p.x >= 0.0 else -1.0), p.y)
	return Vector2(p.x, h.y * (1.0 if p.y >= 0.0 else -1.0))


## O segmento passa por dentro do retângulo de meias medidas `h`?
static func _crosses(a: Vector2, b: Vector2, h: Vector2) -> bool:
	var d := b - a
	var t0 := 0.0
	var t1 := 1.0
	for axis in 2:
		if absf(d[axis]) < 0.0001:
			if absf(a[axis]) >= h[axis]:
				return false
			continue
		var u := (-h[axis] - a[axis]) / d[axis]
		var v := (h[axis] - a[axis]) / d[axis]
		t0 = maxf(t0, minf(u, v))
		t1 = minf(t1, maxf(u, v))
		if t0 >= t1:
			return false
	return true
