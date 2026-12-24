class_name WalkLines
extends RefCounted
## Por onde se anda, dando a volta no que fica no caminho. O que é grande (banca, quiosque, posto de salva-vidas, pilar dos
## Arcos ou do elevado) está em `layout.solids`, em planta; postes, troncos e lixeiras, em `thin_things`.
##
## `settle` ajeita as calçadas quando tudo já está no lugar: elas correm entre as árvores e os prédios e só contornam o que
## é grande e as filas dos pontos de ônibus. PedGraph usa o resto para as faixas de pedestre (`free_middle`) e para ligar
## cada porta à rede (`way_round`).

## Planta de cada coisa que barra a passagem (m).
const SIZES := {"banca": Vector2(2.6, 1.6), "kiosk": Vector2(6.0, 3.8), "lifeguard": Vector2(2.6, 2.2),
	"coffee_cart": Vector2(4.4, 1.2)}
## Meia largura do que é fino.
const THIN := {"tree": 0.28, "lamp": 0.16, "bin": 0.28, "orelhao": 0.45, "traffic_light": 0.14, "street_sign": 0.08, "stop_sign": 0.08}
const CELL := 16.0           # casas do índice das coisas finas
const QUEUE := Vector2(5.2, 0.8)     # quem espera o ônibus, no abrigo e ao lado dele
const ROOM := 0.5            # da linha ao que ela contorna (m)
const BODY := 0.22           # meia pessoa: com menos que isto, a linha atravessa
const DETOUR := 8.0          # quanto uma volta pode alongar o caminho (m)
const TIGHT := 0.3           # nos desvios, quanto da largura da calçada se usa: um atrás do outro
const LANDING := 1.6         # calçada livre em cada ponta de uma faixa de pedestre


static func settle(layout: CityLayout) -> void:
	layout.solids = _solids(layout)
	var blocked := layout.solids + _at_stops(layout, QUEUE, BusShelter.BACK - QUEUE.y * 0.5 + 0.08)
	for loop in layout.walk_loops:
		var pts: PackedVector3Array = loop.points
		var room := PackedFloat32Array()
		room.resize(pts.size())
		room.fill(1.0)
		var block: Dictionary = layout.blocks[int(loop.block)] if loop.has("block") else {}
		var open := func(p: Vector2) -> bool:
			if not block.is_empty() and not (block.rect as Rect2).grow(-0.3).has_point(p):
				return false
			for side: Vector2 in [Vector2.ZERO, Vector2(ROOM, 0), Vector2(-ROOM, 0), Vector2(0, ROOM), Vector2(0, -ROOM)]:
				if not layout.lot_at(p.x + side.x, p.y + side.y).is_empty():
					return false
			return true
		var reach := _reach(pts)
		for solid in blocked:
			if not reach.intersects(solid):
				continue
			var way := _around(pts, room, bool(loop.get("closed", false)), solid, open)
			pts = way[0]
			room = way[1]
			reach = _reach(pts)
		loop.points = pts
		loop.room = room


## O retângulo em que uma linha pode encostar em alguma coisa.
static func _reach(pts: PackedVector3Array) -> Rect2:
	var out := Rect2(_flat(pts[0]), Vector2.ZERO)
	for p in pts:
		out = out.expand(_flat(p))
	return out.grow(ROOM + 0.1)


static func _solids(layout: CityLayout) -> Array[Rect2]:
	var out := Aqueduct.footprints(layout)
	out.append_array(WayLayout.footprints(layout))
	for y in layout.yards:
		out.append_array(y.solids)
	for pr in layout.props:
		if SIZES.has(pr.type):
			var size: Vector2 = SIZES[pr.type]
			if absf(sin(float(pr.yaw))) > 0.7:
				size = Vector2(size.y, size.x)
			out.append(Rect2(Vector2(pr.pos.x, pr.pos.z) - size * 0.5, size))
	return out


## O vidro do fundo de cada abrigo de ônibus: quem vai esperar entra pelos lados ou pela frente.
static func shelter_backs(layout: CityLayout) -> Array[Rect2]:
	return _at_stops(layout, Vector2(3.5, 0.16), BusShelter.BACK)


## Uma porta em `p`, na fachada de direção `along`, posta ao lado do abrigo de ônibus que estiver encostado nela.
static func beside_shelter(layout: CityLayout, p: Vector2, along: Vector2) -> Vector2:
	for back in shelter_backs(layout):
		var off := (p - back.get_center()).dot(along)
		var clear := maxf(back.size.x, back.size.y) * 0.5 + 0.8
		if back.grow(1.2).has_point(p) and absf(off) < clear:
			return p + along * ((clear if off >= 0.0 else -clear) - off)
	return p


## Em cada ponto de ônibus, um retângulo deste tamanho, `back` metros atrás do meio do abrigo.
static func _at_stops(layout: CityLayout, size: Vector2, back: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for stop in layout.bus.stops:
		var c := stop.pos + Basis(Vector3.UP, stop.yaw) * Vector3(-0.05, 0.0, back)
		var flat := Vector2(size.y, size.x) if absf(sin(stop.yaw)) > 0.7 else size
		out.append(Rect2(Vector2(c.x, c.z) - flat * 0.5, flat))
	return out


## Troncos, postes, lixeiras e orelhões, em planta, por casa de CELL metros.
static func thin_things(layout: CityLayout) -> Dictionary:
	var out := {}
	for entry: Array in [["tree", layout.trees], ["lamp", layout.lamps], ["", layout.props]]:
		for it: Dictionary in entry[1]:
			var half := float(THIN.get(entry[0] if entry[0] != "" else it.type, 0.0))
			if half > 0.0 and not it.has("raised"):
				var p := Vector2(it.pos.x, it.pos.z)
				(out.get_or_add(Vector2i((p / CELL).floor()), []) as Array).append(Rect2(p - Vector2.ONE * half, Vector2.ONE * half * 2.0))
	return out


# ------------------------------------------------------------------ calçadas

## A linha com a volta em `solid`, se ela o atravessa: [pontos, largura que sobra em cada um].
static func _around(pts: PackedVector3Array, room: PackedFloat32Array, closed: bool, solid: Rect2, open: Callable) -> Array:
	var n := pts.size()
	var box := solid.grow(ROOM)
	var start := 0
	while start < n and closed and box.has_point(_flat(pts[start])):
		start += 1
	if start == n:
		return [pts, room]
	var enter := Vector2(-1.0, 0.0)               # [trecho, fração] onde a linha chega ao contorno e onde sai dele
	var leave := Vector2.ZERO
	for k in (n if closed else n - 1):
		var i := (start + k) % n
		var cut := _clip(_flat(pts[i]), _flat(pts[(i + 1) % n]), box.grow(-0.02))
		if cut.x < cut.y:
			if enter.x < 0.0:
				enter = Vector2(i, cut.x)
			leave = Vector2(i, cut.y)
		elif enter.x >= 0.0:
			break
	if enter.x < 0.0:
		return [pts, room]
	var a := pts[int(enter.x)].lerp(pts[(int(enter.x) + 1) % n], enter.y)
	var b := pts[int(leave.x)].lerp(pts[(int(leave.x) + 1) % n], leave.y)
	var turn := _along_box(box, _flat(a), _flat(b), open)
	if turn.is_empty():
		return [pts, room]
	var out := PackedVector3Array()
	var left := PackedFloat32Array()
	var wrapped := leave.x < enter.x             # o desvio passa pelo começo da lista
	for i in range(int(leave.x) + 1 if wrapped else 0, int(enter.x) + 1):
		out.append(pts[i])
		left.append(room[i])
	for p: Vector2 in turn:
		out.append(Vector3(p.x, a.y, p.y))
		left.append(TIGHT)
	if not wrapped:
		for i in range(int(leave.x) + 1, n):
			out.append(pts[i])
			left.append(room[i])
	return [out, left]


## De `a` a `b` pela beira de `box`, pelo lado mais curto em que dá para andar (vazio: por nenhum dos dois).
static func _along_box(box: Rect2, a: Vector2, b: Vector2, open: Callable) -> PackedVector2Array:
	var corners := _corners(box)
	var marks := [0.0, box.size.x, box.size.x + box.size.y, box.size.x * 2.0 + box.size.y]
	var whole := (box.size.x + box.size.y) * 2.0
	var from := _mark(box, a)
	var to := _mark(box, b)
	var best := PackedVector2Array()
	var best_len := INF
	for dir: float in [1.0, -1.0]:
		var total := fposmod((to - from) * dir, whole)
		var passed: Array = []
		for c in 4:
			var d := fposmod((float(marks[c]) - from) * dir, whole)
			if d > 0.01 and d < total - 0.01:
				passed.append([d, corners[c]])
		passed.sort_custom(func(u: Array, v: Array) -> bool: return u[0] < v[0])
		if total < best_len and passed.all(func(e: Array) -> bool: return open.call(e[1])):
			best_len = total
			best = PackedVector2Array([a])
			for e: Array in passed:
				best.append(e[1])
			best.append(b)
	return best


## Onde um ponto da beira fica na volta de `box`, em metros a partir da quina noroeste.
static func _mark(box: Rect2, p: Vector2) -> float:
	var near := [absf(p.y - box.position.y), absf(p.x - box.end.x), absf(p.y - box.end.y), absf(p.x - box.position.x)]
	match near.find(near.min()):
		0:
			return p.x - box.position.x
		1:
			return box.size.x + p.y - box.position.y
		2:
			return box.size.x + box.size.y + box.end.x - p.x
	return box.size.x * 2.0 + box.size.y + box.end.y - p.y


# ------------------------------------------------------------------ faixas de pedestre e portas

## O meio da maior parte livre da faixa de pedestre `band`, no sentido da largura dela (x, se a travessia é em z).
static func free_middle(band: Rect2, along_z: bool, solids: Array[Rect2]) -> float:
	var zone := band.grow_individual(0.0, LANDING, 0.0, LANDING) if along_z else band.grow_individual(LANDING, 0.0, LANDING, 0.0)
	var from := band.position.x if along_z else band.position.y
	var to := band.end.x if along_z else band.end.y
	var free: Array[Vector2] = [Vector2(from, to)]
	for solid in solids:
		if not solid.intersects(zone):
			continue
		var a := (solid.position.x if along_z else solid.position.y) - BODY
		var b := (solid.end.x if along_z else solid.end.y) + BODY
		var rest: Array[Vector2] = []
		for f in free:
			if b <= f.x or a >= f.y:
				rest.append(f)
				continue
			if a > f.x:
				rest.append(Vector2(f.x, a))
			if b < f.y:
				rest.append(Vector2(b, f.y))
		free = rest
	var best := Vector2(from, from)
	for f in free:
		if f.y - f.x > best.y - best.x:
			best = f
	return (best.x + best.y) * 0.5 if best.y > best.x else (from + to) * 0.5


## Dá para ir reto de `a` a `b`?
static func is_free(a: Vector3, b: Vector3, solids: Array[Rect2]) -> bool:
	return not solids.any(func(s: Rect2) -> bool: return _crosses(_flat(a), _flat(b), s))


## Por onde ir de `a` a `b` sem atravessar nada: [dá para chegar?, os pontos do meio do caminho]. Quem está sentado a uma
## mesa ou num banco de dentro dela sai primeiro pelo lado dele.
static func way(a: Vector3, b: Vector3, solids: Array[Rect2]) -> Array:
	var from := a
	var points := PackedVector2Array()
	for s in solids:
		if s.has_point(_flat(a)):
			points.append(_way_out(_flat(a), s.grow(ROOM)))
			from = Vector3(points[0].x, a.y, points[0].y)
			break
	if is_free(from, b, solids):
		return [true, points]
	var turns := way_round(from, b, solids)
	points.append_array(turns)
	return [not turns.is_empty(), points]


## Quinas por onde passar para ir de `a` a `b` sem atravessar nada (vazio: dá para ir direto, ou não há volta curta).
static func way_round(a: Vector3, b: Vector3, solids: Array[Rect2]) -> PackedVector2Array:
	var from := _flat(a)
	var to := _flat(b)
	var best := PackedVector2Array()
	for solid in solids:
		if not _crosses(from, to, solid):
			continue
		var corners := _corners(solid.grow(ROOM))
		var best_len := from.distance_to(to) + DETOUR
		for i in 4:
			for j: int in [i, (i + 1) % 4, (i + 3) % 4]:
				var way := PackedVector2Array([from, corners[i], corners[j], to])
				var length := 0.0
				var free := true
				for k in 3:
					length += way[k].distance_to(way[k + 1])
					free = free and not solids.any(func(s: Rect2) -> bool: return _crosses(way[k], way[k + 1], s))
				if free and length < best_len:
					best_len = length
					best = PackedVector2Array([corners[i]] if i == j else [corners[i], corners[j]])
		break
	return best


# ------------------------------------------------------------------ geometria

static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


## Saída mais curta de dentro de `r`.
static func _way_out(p: Vector2, r: Rect2) -> Vector2:
	var out := Vector2(r.position.x, p.y)
	for q: Vector2 in [Vector2(r.end.x, p.y), Vector2(p.x, r.position.y), Vector2(p.x, r.end.y)]:
		if q.distance_to(p) < out.distance_to(p):
			out = q
	return out


static func _corners(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


## Uma pessoa indo reto de `a` a `b` passaria por dentro de `solid`? Quem sai de junto dele, ou vai ficar ali, pode roçar.
static func _crosses(a: Vector2, b: Vector2, solid: Rect2) -> bool:
	var cut := _clip(a, b, solid.grow(minf(BODY, minf(_gap(a, solid), _gap(b, solid)) - 0.02)))
	return cut.x < cut.y


static func _gap(p: Vector2, r: Rect2) -> float:
	return p.distance_to(p.clamp(r.position, r.end))


## O pedaço do segmento que fica dentro de `r`, em frações dele (x ≥ y: nenhum).
static func _clip(a: Vector2, b: Vector2, r: Rect2) -> Vector2:
	var t0 := 0.0
	var t1 := 1.0
	for axis in 2:
		var d := b[axis] - a[axis]
		var lo := r.position[axis] - a[axis]
		var hi := r.end[axis] - a[axis]
		if absf(d) < 0.0001:
			if lo > 0.0 or hi < 0.0:
				return Vector2(1.0, 0.0)
			continue
		t0 = maxf(t0, minf(lo / d, hi / d))
		t1 = minf(t1, maxf(lo / d, hi / d))
	return Vector2(t0, t1)
