class_name PedGraph
extends RefCounted
## Rede de pedestres da cidade: calçadas em volta das quadras, faixas de pedestre (a pista fica um
## degrau abaixo da calçada), calçadão da orla e os caminhos e escadarias da comunidade. Entradas
## (portas de prédios, lojas e casas, bancos, pontos de ônibus) viram nós presos ao ponto de
## caminhada mais próximo. Os caminhos saem do A* da engine (AStar3D).
##
## Quem usa: Citizens (lugares de cada morador) e CityRoutine (quem anda de um lugar a outro).

const CITY_STEP := 8.0       # subdivisão das calçadas e do calçadão (m)
const HILL_STEP := 4.0       # amostragem dos caminhos da comunidade (m)...
const HILL_STRAY := 0.12     # ... e quanto a linha pode se afastar do piso: quem mora ali pisa onde ela passa
const LINK_CROSS := 8.0      # alcance para prender a ponta de uma faixa na calçada
const LINK_HILL := 12.0      # alcance para prender a ponta de um caminho da comunidade
const LINK_SIDE := 4.0       # calçadas abertas (orla) encostadas em outras calçadas
const LINK_AROUND := 14.0    # até onde procurar outro ponto da rede quando o mais perto está atrás de alguma coisa
const CROSS_WEIGHT := 1.5    # atravessar a rua custa um pouco mais que andar na calçada
const HILL_SIDE := 7.0       # becos do morro a menos disso (sem casa no meio) se ligam
const HILL_SIDE_DY := 2.0    # ... se o desnível for de no máximo alguns degraus...
const HILL_SLOPE := 0.8      # ... e nenhum pedaço for mais íngreme que isto (m por m)
const HILL_LEDGE := 0.4      # ... nem tiver degrau mais alto que isto
const HILL_SIDE_GAP := 10.0  # no máximo uma passagem a cada tantos metros entre dois becos
const BUCKET := 16.0

enum Kind { WALK, CROSS, HILL, ENTRANCE }

var astar := AStar3D.new()
## Tipo (Kind) e grupo (polilinha/faixa de origem) de cada nó, pelo id.
var kinds := PackedByteArray()
var groups := PackedInt32Array()
var stats := {}

## Passagens entre becos vizinhos, por fora das trilhas (FavelaBuilder abre as muretas nelas).
var passages: Array[PackedVector3Array] = []

var _solids: Array[Rect2] = []   # o que é grande e fica no caminho (WalkLines)
var _thin: Dictionary = {}       # e o que é fino: poste, tronco, lixeira
var _barriers: Array[Rect2] = [] # muros e cercas das quadras com plano
var _ground: Callable            # altura do chão em (x, z)
var _buckets: Dictionary = {}  # Vector2i → PackedInt32Array (nós de caminhada, sem entradas)
var _group_count := 0
## Por nó do morro: distância pela rede até o asfalto e o ponto onde se chega nele (para estimar
## viagens sem rodar o A*). Nós da cidade: −1.
var exit_dist := PackedFloat32Array()
var exit_pos := PackedVector3Array()


static func build(layout: CityLayout) -> PedGraph:
	var t0 := Time.get_ticks_usec()
	var g := PedGraph.new()
	g._solids = layout.solids + WalkLines.shelter_backs(layout)
	g._thin = WalkLines.thin_things(layout)
	for y in layout.yards:
		g._barriers.append_array(y.barriers)
	g._ground = layout.surface_height
	var open_nodes: Array[int] = []
	var gates: Array[int] = []            # pontas dos caminhos por dentro das quadras que ainda não chegaram à calçada
	for loop: Dictionary in layout.walk_loops:
		var closed := bool(loop.get("closed", false))
		var ids := g._add_polyline(loop.points, closed, CITY_STEP, Kind.WALK)
		if not closed:
			open_nodes.append_array(ids)
		if loop.get("inside", false):
			gates.append_array([ids[0], ids[ids.size() - 1]])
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
		g._dock(layout, id)
	# calçadas abertas da orla correm ao lado das calçadas das quadras: passagem entre elas
	for id in open_nodes:
		var n := g.nearest(g.astar.get_point_position(id), LINK_SIDE, g.groups[id])
		if n >= 0 and not g.astar.are_points_connected(id, n):
			g.join(id, n)
			gates.erase(id)
	# a ponta de um caminho por dentro de uma quadra vai até o ponto da calçada que houver, mesmo longe da entrada
	for id in gates:
		var n := g.nearest(g.astar.get_point_position(id), LINK_CROSS, g.groups[id])
		if n >= 0 and not g.astar.are_points_connected(id, n):
			g.join(id, n)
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


## Cria uma entrada (porta, banco, ponto de ônibus) presa ao ponto de caminhada mais próximo ou, se há uma barraca ou uma
## mesa no meio que não dá para contornar, ao mais próximo a que se chega.
## Devolve o id do nó (sem ligação se não houver caminho por perto).
func add_entrance(p: Vector3, link_max: float = 25.0) -> int:
	var n := nearest(p, link_max)
	if n >= 0 and not _reaches(p, position(n)):
		for other in nodes_near(p, minf(link_max, LINK_AROUND)):
			if _reaches(p, position(other)):
				n = other
				break
	var id := _new_point(p, Kind.ENTRANCE, _group_count)
	_group_count += 1
	if n >= 0:
		join(id, n)
	return id


## Liga dois nós: em linha reta ou, com um quiosque ou um poste no meio, em volta dele.
func join(a: int, b: int) -> void:
	var last := a
	for p: Vector2 in WalkLines.way(position(a), position(b), _things_between(position(a), position(b)))[1]:
		var id := _new_point(Vector3(p.x, _ground.call(p.x, p.y), p.y), Kind.ENTRANCE, groups[a])
		astar.connect_points(last, id)
		last = id
	astar.connect_points(last, b)


## Vai-se de `a` a `b` sem atravessar nada, reto ou com um desvio?
func _reaches(a: Vector3, b: Vector3) -> bool:
	return WalkLines.way(a, b, _things_between(a, b))[0]


## O que pode atrapalhar quem vai de `a` a `b`, com o que há em volta de cada obstáculo.
func _things_between(a: Vector3, b: Vector3) -> Array[Rect2]:
	var box := Rect2(a.x, a.z, 0.0, 0.0).expand(Vector2(b.x, b.z)).grow(1.0)
	var near := box.grow(WalkLines.DETOUR)
	var things := _things_in(box) + _barriers_in(box)
	if things.is_empty():
		return things
	for thing in things:
		box = box.merge(thing.grow(WalkLines.ROOM + 0.5).intersection(near))
	return _things_in(box) + _barriers_in(box)


func _barriers_in(box: Rect2) -> Array[Rect2]:
	return _barriers.filter(func(s: Rect2) -> bool: return s.intersects(box))


## O que pode atrapalhar quem passa por ali, em planta.
func _things_in(box: Rect2) -> Array[Rect2]:
	var out: Array[Rect2] = _solids.filter(func(s: Rect2) -> bool: return s.intersects(box))
	for x in range(floori(box.position.x / WalkLines.CELL), floori(box.end.x / WalkLines.CELL) + 1):
		for z in range(floori(box.position.y / WalkLines.CELL), floori(box.end.y / WalkLines.CELL) + 1):
			for s: Rect2 in _thin.get(Vector2i(x, z), []):
				if s.intersects(box):
					out.append(s)
	return out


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
	# quem já está no meio de um trecho segue dali, sem voltar ao começo dele
	for k in range(mini(out.size() - 1, 5) - 1, -1, -1):
		if Geometry3D.get_closest_point_to_segment(from, out[k], out[k + 1]).distance_to(from) < 0.8:
			out = out.slice(k + 1)
			break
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
		# caminho já vem com um ponto por metro: guarda um a cada `step` metros, ou antes se a escada muda de rampa
		var last := 0
		ids.append(_new_point(pts[0], kind, group))
		for i in range(1, n):
			if i == n - 1 or pts[last].distance_to(pts[i]) >= step or _strays(pts, last, i + 1):
				ids.append(_new_point(pts[i], kind, group))
				last = i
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


## Prende a ponta de um caminho da comunidade: aos dois lados do trecho em que ela desemboca, à calçada ou, se der para
## passar, ao beco mais perto. Beco sem saída também existe.
func _dock(layout: CityLayout, id: int) -> void:
	var p := position(id)
	var best := LINK_HILL
	var ends := []
	for o in nodes_near(p, HILL_STEP * 2.0):
		if kinds[o] != Kind.HILL or groups[o] == groups[id] or not astar.are_points_connected(o, o + 1):
			continue
		var d := Geometry3D.get_closest_point_to_segment(p, position(o), position(o + 1)).distance_to(p)
		if groups[o] == groups[o + 1] and d < minf(best, 1.0):
			best = d
			ends = [o, o + 1]
	if ends.is_empty():
		var n := nearest(p, LINK_HILL, groups[id])
		if n >= 0 and kinds[n] == Kind.HILL:
			_pass(layout, id, n)
		elif n >= 0:
			ends = [n]
	for n: int in ends:
		if not astar.are_points_connected(id, n):
			astar.connect_points(id, n)


## Abre uma passagem entre dois pontos de becos diferentes, se der para andar de um ao outro.
func _pass(layout: CityLayout, a: int, b: int) -> bool:
	if astar.are_points_connected(a, b):
		return false
	var way := _across(layout, position(a), position(b))
	if way.is_empty():
		return false
	var last := a
	for k in range(1, way.size() - 1):
		var step := _new_point(way[k], Kind.HILL, groups[a], 1.0, false)
		astar.connect_points(last, step)
		last = step
	astar.connect_points(last, b)
	passages.append(way)
	return true


## Cortando reto de um ponto do caminho a outro, a linha sairia do piso?
static func _strays(pts: PackedVector3Array, from: int, to: int) -> bool:
	for i in range(from + 1, to):
		if Geometry3D.get_closest_point_to_segment(pts[i], pts[from], pts[to]).distance_to(pts[i]) > HILL_STRAY:
			return true
	return false


## Becos que correm perto um do outro no morro: na vida real há sempre uma passagem entre eles.
## Liga pontos de caminhos diferentes a até HILL_SIDE m, sem casa no meio e sem barranco (o terreno
## entre os dois acompanha a reta), espaçando as passagens.
func _link_hill_sides(layout: CityLayout, hill_ids: PackedInt32Array) -> int:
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
					var gk := Vector2i(mini(groups[id], groups[o]), maxi(groups[id], groups[o]))
					var prev: Array = done.get(gk, [])
					var near_prev := false
					for pp: Vector3 in prev:
						if pp.distance_to(p) < HILL_SIDE_GAP:
							near_prev = true
							break
					if near_prev or not _pass(layout, id, o):
						continue
					prev.append(p)
					done[gk] = prev
					made += 1
	return made


## A passagem de `p` a `q`, um ponto por metro, pisando no chão (vazia: há uma casa, um degrau alto ou um barranco no meio).
func _across(layout: CityLayout, p: Vector3, q: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array([p])
	var length := Vector2(q.x - p.x, q.z - p.z).length()
	var n := maxi(2, ceili(length))
	var y := p.y
	for k in range(1, n * 4 + 1):
		var at := p.lerp(q, k / (n * 4.0))
		if k < n * 4:
			if layout.favela.house_at(at.x, at.z, -0.2) >= 0 or not layout.lot_at(at.x, at.z).is_empty():
				return PackedVector3Array()
			at.y = layout.surface_height(at.x, at.z)
		if absf(at.y - y) > HILL_LEDGE:
			return PackedVector3Array()
		y = at.y
		if k % 4 == 0:
			if absf(y - out[out.size() - 1].y) > HILL_SLOPE * length / n:
				return PackedVector3Array()
			out.append(at)
	return out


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
	var things := _things_in(r.grow(WalkLines.LANDING))
	if walk_z:
		var x := WalkLines.free_middle(r, true, things)
		pts = [Vector3(x, ys, r.position.y - 1.2), Vector3(x, 0.0, r.position.y), Vector3(x, 0.0, r.end.y),
			Vector3(x, ys, r.end.y + 1.2)]
	else:
		var z := WalkLines.free_middle(r, false, things)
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
			join(end, n)
