class_name PedGraph
extends RefCounted
## Rede de pedestres da cidade: calçadas em volta das quadras, faixas de pedestre (a pista fica um
## degrau abaixo da calçada), calçadão da orla e os caminhos e escadarias da comunidade. Entradas
## (portas de prédios, lojas e casas, bancos, pontos de ônibus) viram nós presos ao ponto de
## caminhada mais próximo. Os caminhos saem do A* da engine (AStar3D).
##
## Quem usa: Citizens (lugares de cada morador) e CityRoutine (quem anda de um lugar a outro).

const CITY_STEP := 8.0       # subdivisão das calçadas e do calçadão (m)
const HILL_STEP := 4.0       # amostragem dos caminhos da comunidade (m)
const LINK_CROSS := 8.0      # alcance para prender a ponta de uma faixa na calçada
const LINK_HILL := 12.0      # alcance para prender a ponta de um caminho da comunidade
const LINK_SIDE := 4.0       # calçadas abertas (orla) encostadas em outras calçadas
const CROSS_WEIGHT := 1.5    # atravessar a rua custa um pouco mais que andar na calçada
const HILL_SIDE := 7.0       # becos do morro a menos disso (sem casa no meio) se ligam
const HILL_SIDE_DY := 2.0    # ... se o desnível for de no máximo alguns degraus
const HILL_SIDE_GAP := 10.0  # no máximo uma passagem a cada tantos metros entre dois becos
const BUCKET := 16.0

enum Kind { WALK, CROSS, HILL, ENTRANCE }

var astar := AStar3D.new()
## Tipo (Kind) e grupo (polilinha/faixa de origem) de cada nó, pelo id.
var kinds := PackedByteArray()
var groups := PackedInt32Array()
var stats := {}

var _buckets: Dictionary = {}  # Vector2i → PackedInt32Array (nós de caminhada, sem entradas)
var _group_count := 0
## Por nó do morro: distância pela rede até o asfalto e o ponto onde se chega nele (para estimar
## viagens sem rodar o A*). Nós da cidade: −1.
var exit_dist := PackedFloat32Array()
var exit_pos := PackedVector3Array()


static func build(layout: CityLayout) -> PedGraph:
	var t0 := Time.get_ticks_usec()
	var g := PedGraph.new()
	var open_nodes: Array[int] = []
	for loop: Dictionary in layout.walk_loops:
		var closed := bool(loop.get("closed", false))
		var ids := g._add_polyline(loop.points, closed, CITY_STEP, Kind.WALK)
		if not closed:
			open_nodes.append_array(ids)
	var hill_ends: Array[int] = []
	var hill_ids := PackedInt32Array()
	var fav := layout.favela
	if fav != null:
		for p: Dictionary in fav.paths:
			var ids := g._add_polyline(p.points, false, HILL_STEP, Kind.HILL)
			hill_ids.append_array(ids)
			if ids.size() >= 2:
				hill_ends.append(ids[0])
				hill_ends.append(ids[ids.size() - 1])
	for c: Dictionary in layout.crossings:
		g._add_crossing(layout, c)
	for id in hill_ends:
		var n := g.nearest(g.astar.get_point_position(id), LINK_HILL, g.groups[id])
		if n >= 0 and not g.astar.are_points_connected(id, n):
			g.astar.connect_points(id, n)
	# calçadas abertas da orla correm ao lado das calçadas das quadras: passagem entre elas
	for id in open_nodes:
		var n := g.nearest(g.astar.get_point_position(id), LINK_SIDE, g.groups[id])
		if n >= 0 and not g.astar.are_points_connected(id, n):
			g.astar.connect_points(id, n)
	var side := g._link_hill_sides(layout, hill_ids) if fav != null else 0
	g._compute_exits()
	g.stats = {"nos": g.astar.get_point_count(), "componentes": g.components().size(), "passagens_morro": side,
		"ms": (Time.get_ticks_usec() - t0) / 1000.0}
	return g


## Distância pela rede de um nó até o asfalto e onde se chega: [−1, posição] para nós da cidade.
## Entradas (portas) herdam do vizinho.
func exit_of(id: int) -> Array:
	if id < exit_dist.size():
		var d := exit_dist[id]
		return [d, exit_pos[id]] if d >= 0.0 else [-1.0, astar.get_point_position(id)]
	var best: Array = [-1.0, astar.get_point_position(id)]
	var p := astar.get_point_position(id)
	for n in astar.get_point_connections(id):
		if n >= exit_dist.size():
			continue
		if exit_dist[n] < 0.0:
			return [-1.0, p]
		var d := exit_dist[n] + p.distance_to(astar.get_point_position(n))
		if float(best[0]) < 0.0 or d < float(best[0]):
			best = [d, exit_pos[n]]
	return best


## Nó de caminhada mais próximo (sem entradas), opcionalmente fora de um grupo; −1 se nenhum.
func nearest(p: Vector3, max_d: float = 30.0, skip_group: int = -1) -> int:
	var best := -1
	var best_d := max_d * max_d
	var r := ceili(max_d / BUCKET)
	var k0 := _key(p)
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var ids: PackedInt32Array = _buckets.get(Vector2i(k0.x + dx, k0.y + dz), PackedInt32Array())
			for id in ids:
				if skip_group >= 0 and groups[id] == skip_group:
					continue
				var q := astar.get_point_position(id)
				# desnível conta em dobro (não prende uma porta no caminho do andar de cima)
				var d := Vector2(q.x - p.x, q.z - p.z).length_squared() + 4.0 * (q.y - p.y) * (q.y - p.y)
				if d < best_d:
					best_d = d
					best = id
	return best


## Pontos de caminhada a até `radius` m (com o mesmo peso de altura de nearest), do mais perto ao
## mais longe.
func nodes_near(p: Vector3, radius: float) -> PackedInt32Array:
	var found: Array = []
	var r := ceili(radius / BUCKET)
	var k0 := _key(p)
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			for id: int in _buckets.get(Vector2i(k0.x + dx, k0.y + dz), PackedInt32Array()):
				var q := astar.get_point_position(id)
				var d := Vector2(q.x - p.x, q.z - p.z).length_squared() + 4.0 * (q.y - p.y) * (q.y - p.y)
				if d < radius * radius:
					found.append([d, id])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out := PackedInt32Array()
	for e: Array in found:
		out.append(e[1])
	return out


## Cria uma entrada (porta, banco, ponto de ônibus) presa ao ponto de caminhada mais próximo.
## Devolve o id do nó (sem ligação se não houver caminho por perto).
func add_entrance(p: Vector3, link_max: float = 25.0) -> int:
	var n := nearest(p, link_max)
	var id := _new_point(p, Kind.ENTRANCE, _group_count)
	_group_count += 1
	if n >= 0:
		astar.connect_points(id, n)
	return id


## Caminho entre dois nós (vazio se não houver ligação).
func find_path(a: int, b: int) -> PackedVector3Array:
	if a < 0 or b < 0:
		return PackedVector3Array()
	if a == b:
		return PackedVector3Array([astar.get_point_position(a)])
	return astar.get_point_path(a, b)


## Caminho de um ponto qualquer a outro, pela rede, sem voltar atrás para pegar o primeiro nó.
func route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := find_path(nearest(from, 40.0), nearest(to, 40.0))
	while out.size() > 1 and out[1].distance_to(from) < out[0].distance_to(out[1]) + 0.5:
		out.remove_at(0)
	while out.size() > 1 and out[out.size() - 2].distance_to(to) < out[out.size() - 1].distance_to(out[out.size() - 2]) + 0.5:
		out.remove_at(out.size() - 1)
	out.append(to)
	return out


func position(id: int) -> Vector3:
	return astar.get_point_position(id)


func node_count() -> int:
	return astar.get_point_count()


## Componentes conexos (listas de ids), do maior para o menor.
func components() -> Array:
	var seen := PackedByteArray()
	seen.resize(astar.get_point_count())
	var out: Array = []
	for start in astar.get_point_count():
		if seen[start]:
			continue
		var comp := PackedInt32Array()
		var stack: Array[int] = [start]
		seen[start] = 1
		while not stack.is_empty():
			var id: int = stack.pop_back()
			comp.append(id)
			for nb in astar.get_point_connections(id):
				if not seen[nb]:
					seen[nb] = 1
					stack.append(nb)
		out.append(comp)
	out.sort_custom(func(a: PackedInt32Array, b: PackedInt32Array) -> bool: return a.size() > b.size())
	return out


## Desloca um caminho para o lado (faixa de cada pedestre: não andam todos em fila no mesmo risco).
static func offset_path(points: PackedVector3Array, lane: float) -> PackedVector3Array:
	var n := points.size()
	if n < 2 or absf(lane) < 0.01:
		return points
	var out := PackedVector3Array()
	out.resize(n)
	for i in n:
		var a := points[maxi(i - 1, 0)]
		var b := points[mini(i + 1, n - 1)]
		var t := Vector2(b.x - a.x, b.z - a.z)
		if t.length_squared() < 0.0001:
			out[i] = points[i]
			continue
		t = t.normalized()
		var side := Vector3(-t.y, 0.0, t.x) * lane
		out[i] = points[i] + side
	# as pontas (porta, banco) ficam onde estão
	out[0] = points[0]
	out[n - 1] = points[n - 1]
	return out


## Comprimento de uma polilinha.
static func length_of(points: PackedVector3Array) -> float:
	var s := 0.0
	for i in range(1, points.size()):
		s += points[i - 1].distance_to(points[i])
	return s


# ------------------------------------------------------------------ montagem

## `linkable`: entra no índice de vizinhança (portas e pontas de faixa podem se prender a ele).
## Entradas e os pontos no meio da pista ficam fora.
func _new_point(p: Vector3, kind: int, group: int, weight: float = 1.0, linkable: bool = true) -> int:
	var id := astar.get_point_count()
	astar.add_point(id, p, weight)
	kinds.append(kind)
	groups.append(group)
	if linkable and kind != Kind.ENTRANCE:
		var k := _key(p)
		var arr: PackedInt32Array = _buckets.get(k, PackedInt32Array())
		arr.append(id)
		_buckets[k] = arr
	return id


func _key(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / BUCKET), floori(p.z / BUCKET))


## Polilinha subdividida (calçada) ou amostrada (caminho denso da comunidade); devolve os ids.
func _add_polyline(pts: PackedVector3Array, closed: bool, step: float, kind: int) -> PackedInt32Array:
	var ids := PackedInt32Array()
	var n := pts.size()
	if n < 2:
		return ids
	var group := _group_count
	_group_count += 1
	var dense := kind == Kind.HILL
	if dense:
		# caminho já vem com um ponto por metro: guarda um a cada `step` metros
		var acc := 0.0
		ids.append(_new_point(pts[0], kind, group))
		for i in range(1, n):
			acc += pts[i - 1].distance_to(pts[i])
			if acc >= step or i == n - 1:
				ids.append(_new_point(pts[i], kind, group))
				acc = 0.0
	else:
		var seg_count := n if closed else n - 1
		for i in seg_count:
			var a := pts[i]
			var b := pts[(i + 1) % n]
			var k := maxi(1, ceili(a.distance_to(b) / step))
			for s in k:
				ids.append(_new_point(a.lerp(b, float(s) / k), kind, group))
		if not closed:
			ids.append(_new_point(pts[n - 1], kind, group))
	for i in range(1, ids.size()):
		astar.connect_points(ids[i - 1], ids[i])
	if closed and ids.size() > 2:
		astar.connect_points(ids[ids.size() - 1], ids[0])
	return ids


## Becos que correm perto um do outro no morro: na vida real há sempre uma passagem entre eles.
## Liga pontos de caminhos diferentes a até HILL_SIDE m, sem casa no meio e sem barranco (o terreno
## entre os dois acompanha a reta), espaçando as passagens.
func _link_hill_sides(layout: CityLayout, hill_ids: PackedInt32Array) -> int:
	var fav := layout.favela
	var done: Dictionary = {}   # Vector2i(grupo, grupo) → Array[Vector3] passagens já feitas
	var made := 0
	for id in hill_ids:
		var p := astar.get_point_position(id)
		var k0 := _key(p)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var cell: PackedInt32Array = _buckets.get(Vector2i(k0.x + dx, k0.y + dz), PackedInt32Array())
				for o in cell:
					if o <= id or kinds[o] != Kind.HILL or groups[o] == groups[id]:
						continue
					var q := astar.get_point_position(o)
					if Vector2(q.x - p.x, q.z - p.z).length() > HILL_SIDE or absf(q.y - p.y) > HILL_SIDE_DY:
						continue
					if astar.are_points_connected(id, o):
						continue
					var gk := Vector2i(mini(groups[id], groups[o]), maxi(groups[id], groups[o]))
					var prev: Array = done.get(gk, [])
					var near_prev := false
					for pp: Vector3 in prev:
						if pp.distance_to(p) < HILL_SIDE_GAP:
							near_prev = true
							break
					if near_prev or not _clear_between(layout, fav, p, q):
						continue
					astar.connect_points(id, o)
					prev.append(p)
					done[gk] = prev
					made += 1
	return made


func _clear_between(layout: CityLayout, fav: FavelaLayout, p: Vector3, q: Vector3) -> bool:
	for k in range(1, 6):
		var t := k / 6.0
		var x := lerpf(p.x, q.x, t)
		var z := lerpf(p.z, q.z, t)
		if fav.house_at(x, z, 0.3) >= 0:
			return false
		if not layout.lot_at(x, z).is_empty():
			return false
		var ground := fav.path_height_at(x, z)
		if ground == -INF:
			ground = layout.terrain.height(x, z)
		if absf(ground - lerpf(p.y, q.y, t)) > 1.2:
			return false
	return true


## Dijkstra a partir das bocas do morro (nós do morro ligados a calçada ou faixa), andando só pelo
## morro: para cada nó, a distância até o asfalto e o ponto de saída.
func _compute_exits() -> void:
	var n := astar.get_point_count()
	exit_dist.resize(n)
	exit_pos.resize(n)
	exit_dist.fill(-1.0)
	var best := PackedFloat64Array()   # 64 bits: a fila guarda floats de 64 e compara com isto
	best.resize(n)
	best.fill(INF)
	var heap: Array = []   # [dist, id] (fila simples; o morro tem poucas centenas de nós)
	for id in n:
		if kinds[id] != Kind.HILL:
			continue
		for o in astar.get_point_connections(id):
			if kinds[o] == Kind.WALK or kinds[o] == Kind.CROSS:
				var d := astar.get_point_position(id).distance_to(astar.get_point_position(o))
				if d < best[id]:
					best[id] = d
					exit_pos[id] = astar.get_point_position(o)
					heap.append([d, id])
	while not heap.is_empty():
		var bi := 0
		for i in range(1, heap.size()):
			if float(heap[i][0]) < float(heap[bi][0]):
				bi = i
		var top: Array = heap[bi]
		heap[bi] = heap[heap.size() - 1]
		heap.pop_back()
		var id := int(top[1])
		if float(top[0]) > best[id]:
			continue
		var pid := astar.get_point_position(id)
		for o in astar.get_point_connections(id):
			if kinds[o] != Kind.HILL:
				continue
			var d := best[id] + pid.distance_to(astar.get_point_position(o))
			if d < best[o]:
				best[o] = d
				exit_pos[o] = exit_pos[id]
				heap.append([d, o])
	for id in n:
		if kinds[id] == Kind.HILL and best[id] < INF:
			exit_dist[id] = best[id]


## Faixa de pedestre: calçada → pista → pista → calçada, presa nas calçadas dos dois lados.
func _add_crossing(layout: CityLayout, c: Dictionary) -> void:
	var r: Rect2 = c.rect
	# direção da travessia: perpendicular à via em que a faixa está pintada; sem via conhecida, a
	# que tem as duas pontas fora da pista
	var cx := r.get_center().x
	var cz := r.get_center().y
	var rd := layout.road_at(cx, cz)
	var az: Array = layout.coast.get("avenue_z", [])
	var walk_z: bool
	if az.size() == 2 and cz > float(az[0]) and cz < float(az[1]):
		walk_z = true  # avenida da orla (eixo x): atravessa em z, com parada no canteiro
	elif String(rd.get("axis", "")) in ["x", "z"]:
		walk_z = rd.axis == "x"
	else:
		var z_ok := layout.road_at(cx, r.position.y - 1.2).is_empty() and layout.road_at(cx, r.end.y + 1.2).is_empty()
		var x_ok := layout.road_at(r.position.x - 1.2, cz).is_empty() and layout.road_at(r.end.x + 1.2, cz).is_empty()
		walk_z = z_ok if z_ok != x_ok else String(c.get("stripes_along", "z")) == "z"
	var ys := layout.sidewalk_h
	var pts: Array[Vector3] = []
	if walk_z:
		var x := r.get_center().x
		pts = [Vector3(x, ys, r.position.y - 1.2), Vector3(x, 0.0, r.position.y), Vector3(x, 0.0, r.end.y),
			Vector3(x, ys, r.end.y + 1.2)]
	else:
		var z := r.get_center().y
		pts = [Vector3(r.position.x - 1.2, ys, z), Vector3(r.position.x, 0.0, z), Vector3(r.end.x, 0.0, z),
			Vector3(r.end.x + 1.2, ys, z)]
	var group := _group_count
	_group_count += 1
	var ids: Array[int] = []
	for i in pts.size():
		var on_road := i == 1 or i == 2
		ids.append(_new_point(pts[i], Kind.CROSS, group, CROSS_WEIGHT if on_road else 1.0, not on_road))
	for i in range(1, ids.size()):
		astar.connect_points(ids[i - 1], ids[i])
	for end: int in [ids[0], ids[3]]:
		var n := nearest(astar.get_point_position(end), LINK_CROSS, group)
		if n >= 0:
			astar.connect_points(end, n)
