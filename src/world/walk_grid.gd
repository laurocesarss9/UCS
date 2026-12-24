class_name WalkGrid
extends RefCounted
## Malha local de caminhada (A*), montada na hora a partir da física, para lugares que não estão na
## rede de pedestres: um pátio, o meio da rua, o entorno de um confronto. Construída aos poucos
## (build) para não travar o jogo; guarda também as células encostadas em obstáculos, que são os
## candidatos a cobertura (CoverFinder).

const CELL := 0.75
const WAIST := 1.0                   # altura em que se procura obstáculo fino entre duas células
const RISE := 0.35                   # num lugar plano, o que passa disso é o alto de um obstáculo, não chão
const NONE := Vector2i(-1, -1)

var size := Vector2i.ZERO
var edges: Array[Vector2i] = []       # células livres vizinhas de um obstáculo

var _origin := Vector2.ZERO
var _base_y := 0.0
var _top := INF                       # chão mais alto que se aceita
var _astar := AStarGrid2D.new()
var _y := PackedFloat32Array()
var _free := PackedByteArray()
var _next := 0


## `flat`: lugar de chão plano (um pátio), onde ninguém anda por cima de capô, bancada ou mureta.
func begin(center: Vector3, half: Vector2, flat: bool = false) -> void:
	size = Vector2i(ceili(half.x * 2.0 / CELL), ceili(half.y * 2.0 / CELL))
	_origin = Vector2(center.x, center.z) - Vector2(size) * CELL * 0.5
	_base_y = center.y
	_top = center.y + RISE if flat else INF
	_astar.region = Rect2i(Vector2i.ZERO, size)
	_astar.cell_size = Vector2(CELL, CELL)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.update()
	_y.resize(size.x * size.y)
	_free.resize(size.x * size.y)
	edges.clear()
	_next = 0


func is_ready() -> bool:
	return size.x > 0 and _next >= size.x * size.y * 2


## Testa mais `budget` células: primeiro o que ocupa cada uma, depois o que passa entre elas. Verdadeiro
## quando a malha está pronta.
func build(space: PhysicsDirectSpaceState3D, budget: int = 260) -> bool:
	var total := size.x * size.y
	if is_ready():
		return true
	var q := _query()
	var ray := _ray()
	var last := mini(_next + budget, total * 2)
	while _next < last:
		var i := _next % total
		var c := Vector2i(i % size.x, i / size.x)
		if _next < total:
			_test(space, q, c)
		else:
			_test_gaps(space, ray, c)
		_next += 1
	if not is_ready():
		return false
	for i in total:
		_note_edge(Vector2i(i % size.x, i / size.x))
	return true


## Refaz um trecho da malha: uma porta que abriu, um portão que fechou.
func refresh(space: PhysicsDirectSpaceState3D, center: Vector3, reach: float) -> void:
	if not is_ready():
		return
	var a := (cell_of(center - Vector3(reach, 0, reach))).clamp(Vector2i.ZERO, size - Vector2i.ONE)
	var b := (cell_of(center + Vector3(reach, 0, reach))).clamp(Vector2i.ZERO, size - Vector2i.ONE)
	var q := _query()
	var ray := _ray()
	for z in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			_test(space, q, Vector2i(x, z))
	for z in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			_test_gaps(space, ray, Vector2i(x, z))
	var zone := Rect2i(a - Vector2i.ONE, b - a + Vector2i(3, 3))
	edges = edges.filter(func(c: Vector2i) -> bool: return not zone.has_point(c))
	for z in range(zone.position.y, zone.end.y):
		for x in range(zone.position.x, zone.end.x):
			if _inside(Vector2i(x, z)):
				_note_edge(Vector2i(x, z))


func _query() -> PhysicsShapeQueryParameters3D:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = WalkProbe.shape()
	q.collision_mask = WalkProbe.MASK
	return q


## Há chão e cabe uma pessoa nesta célula?
func _test(space: PhysicsDirectSpaceState3D, q: PhysicsShapeQueryParameters3D, c: Vector2i) -> void:
	var p := _flat(c)
	p.y = _base_y
	var y: Variant = WalkProbe.ground_y(space, p)
	var free := y != null
	if free:
		p.y = float(y)
		free = p.y <= _top
	if free:
		q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, (WalkProbe.LOW + WalkProbe.HIGH) * 0.5, 0))
		free = space.intersect_shape(q, 1).is_empty()
	_y[c.y * size.x + c.x] = p.y
	_mark(c, free)


func _mark(c: Vector2i, free: bool) -> void:
	_free[c.y * size.x + c.x] = 1 if free else 0
	_astar.set_point_solid(c, not free)


func _ray() -> PhysicsRayQueryParameters3D:
	var r := PhysicsRayQueryParameters3D.new()
	r.collision_mask = WalkProbe.MASK
	return r


## Um obstáculo fino (folha de porta, grade) cabe entre duas células livres: fecha a mais perto dele.
func _test_gaps(space: PhysicsDirectSpaceState3D, ray: PhysicsRayQueryParameters3D, c: Vector2i) -> void:
	for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
		var n := c + d
		if not is_free(c) or not is_free(n):
			continue
		ray.from = point_of(c) + Vector3(0, WAIST, 0)
		ray.to = point_of(n) + Vector3(0, WAIST, 0)
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			_mark(c if ray.from.distance_to(hit.position) < CELL * 0.5 else n, false)


func _note_edge(c: Vector2i) -> void:
	if _free[c.y * size.x + c.x] == 0:
		return
	for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var n := c + d
		if _inside(n) and _free[n.y * size.x + n.x] == 0:
			edges.append(c)
			return


func _inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < size.x and c.y < size.y


func _flat(c: Vector2i) -> Vector3:
	return Vector3(_origin.x + (c.x + 0.5) * CELL, 0.0, _origin.y + (c.y + 0.5) * CELL)


func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x - _origin.x) / CELL), floori((p.z - _origin.y) / CELL))


func point_of(c: Vector2i) -> Vector3:
	var p := _flat(c)
	p.y = _y[c.y * size.x + c.x]
	return p


func is_free(c: Vector2i) -> bool:
	return _inside(c) and _free[c.y * size.x + c.x] == 1


func contains(p: Vector3) -> bool:
	return _inside(cell_of(p))


## Célula livre mais perto de um ponto (NONE se não houver a até `reach` células).
func nearest_free(p: Vector3, reach: int = 5) -> Vector2i:
	var c := cell_of(p)
	if is_free(c):
		return c
	var best := NONE
	var best_d := INF
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var n := c + Vector2i(dx, dz)
			if is_free(n):
				var f := _flat(n)
				var d := Vector2(f.x - p.x, f.z - p.z).length_squared()
				if d < best_d:
					best_d = d
					best = n
	return best


## Caminho a pé entre dois pontos, já sem as quinas desnecessárias. Vazio se não houver. `avoid`:
## posições de pessoas paradas a contornar (valem só para esta busca).
func path(a: Vector3, b: Vector3, avoid: Array[Vector3] = []) -> PackedVector3Array:
	var out := PackedVector3Array()
	var ca := nearest_free(a)
	var cb := nearest_free(b)
	if ca == NONE or cb == NONE:
		return out
	var shut: Array[Vector2i] = []
	for p in avoid:
		var c := cell_of(p)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var n := c + Vector2i(dx, dz)
				if n != ca and n != cb and is_free(n) and Vector2(_flat(n).x - p.x, _flat(n).z - p.z).length() < 0.72:
					shut.append(n)
					_mark(n, false)
	var ids := _astar.get_id_path(ca, cb)
	out = _simplify(ids, cb)
	for n in shut:
		_mark(n, true)
	return out


func _simplify(ids: Array[Vector2i], goal: Vector2i) -> PackedVector3Array:
	var out := PackedVector3Array()
	if ids.is_empty():
		return out
	var i := 0
	while i < ids.size() - 1:
		var j := mini(i + 14, ids.size() - 1)
		while j > i + 1 and not line_free(ids[i], ids[j]):
			j -= 1
		out.append(point_of(ids[j]))
		i = j
	if out.is_empty():
		out.append(point_of(goal))
	return out


## Reta livre entre duas células?
func line_free(a: Vector2i, b: Vector2i) -> bool:
	var d := Vector2(b - a)
	var n := ceili(d.length() / 0.4)
	for k in range(1, n):
		var f := Vector2(a) + Vector2(0.5, 0.5) + d * (float(k) / n)
		if not is_free(Vector2i(floori(f.x), floori(f.y))):
			return false
	return true
