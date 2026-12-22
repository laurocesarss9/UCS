class_name CoverFinder
extends RefCounted
## Onde se proteger. Uma cobertura serve quando algo sólido segura a reta de quem ameaça até o
## corpo abaixado e, dali, dá para enfrentar a ameaça: levantando (obstáculo baixo) ou saindo pela
## quina (parede alta).

const EYE := 1.45
const BODY := 0.72
const STEP := 0.9                  # passo para o lado ao sair pela quina
const TESTS := 16                  # candidatos testados na física por busca


## opts: reach (m a pé, em reta), near e far (distância desejada da ameaça), taken (pontos de outros),
## around (ponto de referência; padrão: `from`), avoid (ponto a evitar: de lá não se viu ninguém).
## Devolve {pos, out, low} ou {}.
static func search(space: PhysicsDirectSpaceState3D, grid: WalkGrid, from: Vector3, threats: Array[Vector3],
		opts: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	if threats.is_empty() or not grid.is_ready():
		return {}
	var reach := float(opts.get("reach", 14.0))
	var near := float(opts.get("near", 7.0))
	var far := float(opts.get("far", 22.0))
	var taken: Array = opts.get("taken", [])
	var around: Vector3 = opts.get("around", from)
	var avoid: Vector3 = opts.get("avoid", Vector3.INF)
	var main := threats[0]
	var list: Array = []
	for c in grid.edges:
		var p := grid.point_of(c)
		var d := p.distance_to(around)
		if d > reach or p.distance_to(avoid) < 2.2:
			continue
		var used := false
		for t: Vector3 in taken:
			if t.distance_to(p) < 1.6:
				used = true
				break
		if used:
			continue
		var dt := p.distance_to(main)
		if dt < near * 0.6:
			continue
		var off := maxf(0.0, near - dt) + maxf(0.0, dt - far)
		list.append([p.distance_to(from) * 0.6 + off * 0.9 + rng.randf() * 2.2, p])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var best := {}
	var best_score := INF
	for i in mini(TESTS, list.size()):
		var spot := evaluate(space, grid, list[i][1], main)
		if spot.is_empty():
			continue
		var score := float(list[i][0]) - (0.8 if spot.low else 0.0)
		for k in range(1, threats.size()):
			if Ballistics.open(space, threats[k] + Vector3(0, EYE, 0), spot.pos + Vector3(0, BODY, 0)):
				score += 3.5
		if score < best_score:
			best_score = score
			best = spot
	return best


## Lugar de onde se enxerga alguém que não aparece da cobertura atual: o mais perto de `from`, entre
## `near` e `far` metros do alvo. Mesmo formato de search(), ou {}.
static func sight(space: PhysicsDirectSpaceState3D, grid: WalkGrid, from: Vector3, target: Vector3,
		opts: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	if not grid.is_ready():
		return {}
	var near := float(opts.get("near", 4.5))
	var far := float(opts.get("far", 13.0))
	var taken: Array = opts.get("taken", [])
	var body := target + Vector3(0, BODY, 0)
	var best := {}
	var best_d := INF
	for i in 48:
		var a := rng.randf() * TAU
		var r := rng.randf_range(near, far)
		var c := grid.cell_of(target + Vector3(cos(a) * r, 0.0, sin(a) * r))
		if not grid.is_free(c):
			continue
		var p := grid.point_of(c)
		var d := p.distance_to(from)
		if d >= best_d or taken.any(func(t: Vector3) -> bool: return t.distance_to(p) < 1.6):
			continue
		if not Ballistics.open(space, p + Vector3(0, EYE, 0), body) or grid.path(from, p).is_empty():
			continue
		best_d = d
		best = {"pos": p, "out": p, "low": true}
	return best


## O ponto serve de cobertura contra esta ameaça? {pos, out, low} ou {}.
static func evaluate(space: PhysicsDirectSpaceState3D, grid: WalkGrid, p: Vector3, threat: Vector3) -> Dictionary:
	var eye := threat + Vector3(0, EYE, 0)
	if Ballistics.open(space, eye, p + Vector3(0, BODY, 0)):
		return {}
	if Ballistics.open(space, eye, p + Vector3(0, EYE, 0)):
		return {"pos": p, "out": p, "low": true}
	var to := threat - p
	to.y = 0.0
	var side := Vector3(-to.z, 0.0, to.x).normalized()
	for s: float in [1.0, -1.0]:
		var o := p + side * s * STEP
		if grid.is_free(grid.cell_of(o)) and Ballistics.open(space, eye, o + Vector3(0, EYE, 0)):
			return {"pos": p, "out": o, "low": false}
	return {}
