class_name RoadNetwork
extends RefCounted
## A malha das ruas para quem dirige: faixas com mão, ligadas nos cruzamentos por conversões. Sai do mapa
## (CityLayout.roads e a avenida da orla); de próprio só tem a mão de cada rua estreita ("flow" nas grades).
##
## - Rua estreita: mão única, uma faixa no meio, carros parados dos dois lados.
## - Avenida (12 m ou mais): duas faixas por sentido. Dela não se vira à esquerda, a não ser que não haja
##   outra saída ou que ela tenha uma mão só.
## - Via por trajeto (RoadWay: túnel, elevado): como uma avenida, mas com curvas e subidas. As faixas dela têm vários
##   pontos, com altura, e podem passar por cima de outras ruas.
## - A faixa acaba na linha de retenção, antes da faixa de pedestres, e a seguinte começa depois da outra; a
##   conversão cobre o cruzamento inteiro.
## - Cruzamento com avenida tem sinal (`group` 0 = avenida, 1 = rua); nos outros passa quem chegou antes.
## Trecho sem volta (rua que acaba no morro) fica fechado (`open` falso): o trânsito não entra.

enum Turn { LEFT = -1, STRAIGHT = 0, RIGHT = 1, BACK = 2 }

const NARROW := 12.0                  # até esta largura, mão única
const MERGE := 14.0                   # cruzamentos mais próximos que isto funcionam como um só
const STOP_BACK := 4.9                # a faixa acaba a tantos metros do cruzamento
const START_OFF := 4.4                # e a seguinte começa a tantos metros dele
const RADIUS := 6.2                   # raio das conversões
const MAX_SHIFT := 6.0                # em frente, mas com a rua desencontrada até isto
const SLOW := 8.6                     # m/s nas ruas de bairro
const FAST := 14.5                    # nas avenidas
const TURN_SPEED := 4.8
const GRID := 32.0
const CROSS_GAP := 2.4                # conversões que passam a menos disto uma da outra se cruzam
const SWEEP := 3.6                    # e a menos disto, se um dos dois for um ônibus: ele varre mais rua ao virar
const LEVEL := 2.6                    # desnível a partir do qual uma faixa já é de outro andar
const EDGE := 3.0                     # folga até a borda do mapa, onde ele acaba para quem anda (m)


class Lane:
	var id := 0
	var road: Dictionary = {}                # rua de origem; vazio nas conversões
	var pts := PackedVector3Array()
	var cum := PackedFloat32Array()          # metros do começo até cada ponto (nas vias com curva, medidos no eixo dela)
	var length := 0.0
	var speed := SLOW
	var next: Array[Lane] = []
	var prev: Array[Lane] = []
	var junction: Junction = null            # conversão: o cruzamento que ela atravessa
	var to: Junction = null                  # faixa: o cruzamento no fim
	var from: Junction = null                # faixa: o cruzamento no começo
	var turn := Turn.STRAIGHT
	var group := 0                           # faixa: a que fase do sinal obedece
	var conflicts: Array[Lane] = []
	var tight: Array[Lane] = []              # conversões que passam rente: com um ônibus, também conflitam
	var forks: Dictionary = {}               # conversões que saem da mesma faixa → metros até se separarem
	var walks: Array[Vector3] = []           # faixas de pedestres no caminho: (entra, sai, índice em `crossings`)
	var dir := Vector3.FORWARD               # sentido no começo dela, em planta
	var end_dir := Vector3.FORWARD           # e no fim: outro nas conversões e nas vias com curva
	var left: Lane = null                    # vizinhas de mesmo sentido, para onde se pode mudar
	var right: Lane = null
	var index := 0                           # 0 = junto ao meio; a maior encosta no meio-fio
	var count := 1                           # faixas neste sentido
	var free_side := 0.0                     # metros livres à direita (para encostar)
	var open := true
	var blind := false                       # rua sem volta: o trânsito não entra, só quem vai parar nela
	var edge := 0                            # −1 nasce na borda do mapa, 1 acaba nela
	var goes_on := true                      # dá para seguir por ela sem nunca sair do mapa
	var inside := 0.0                        # até onde ela está dentro do mapa (m): a que acaba na borda passa dela
	var tunnels: Array[Vector2] = []         # trechos dela dentro de um túnel: (entra, sai)

	func at(s: float) -> Vector3:
		var i := _seg(s)
		var a := cum[i]
		var b := cum[i + 1]
		return pts[i].lerp(pts[i + 1], clampf((s - a) / maxf(b - a, 0.001), 0.0, 1.0))

	func in_tunnel(s: float) -> bool:
		return tunnels.any(func(t: Vector2) -> bool: return s > t.x and s < t.y)

	## O nome da rua a `s` metros, ou ao entrar por ela (a via do túnel muda de nome quando sai para o elevado).
	func street(s: float = 0.0) -> String:
		var way: RoadWay = road.get("way")
		return way.name_at(way.project(at(s))) if way != null else String(road.get("name", ""))

	func heading(s: float) -> Vector3:
		var i := _seg(s)
		return (pts[i + 1] - pts[i]).normalized()

	## Do fim dela, sem mudar de faixa, dá para seguir sem sair do mapa?
	func leads_inside() -> bool:
		return next.any(func(o: Lane) -> bool: return o.goes_on)

	func _seg(s: float) -> int:
		if pts.size() == 2 or s <= 0.0:
			return 0
		return clampi(cum.bsearch(s) - 1, 0, pts.size() - 2)

	## Mede a faixa. `marks`: as medidas prontas, iguais nas que correm lado a lado: assim, a mesma metragem é o mesmo lugar da
	## rua em todas elas, também nas curvas.
	func close(marks: PackedFloat32Array = PackedFloat32Array()) -> void:
		cum = marks
		if cum.is_empty():
			cum.append(0.0)
			for i in range(1, pts.size()):
				cum.append(cum[i - 1] + pts[i - 1].distance_to(pts[i]))
		length = cum[pts.size() - 1]
		var last := pts[pts.size() - 1] - pts[pts.size() - 2]
		end_dir = Vector3(last.x, 0.0, last.z).normalized()


class Junction:
	var id := 0
	var rect := Rect2()
	var center := Vector3.ZERO
	var lights := false
	var stop_sign := false                   # avenida sem sinal: quem vem da rua para na placa e espera a vez
	var turns: Array[Lane] = []              # conversões que passam por aqui
	var into: Array[Lane] = []               # faixas que chegam
	var out: Array[Lane] = []                # e que saem
	var streets := false                     # alguma rua chega aqui, além da avenida (fase 1 com carros)


var lanes: Array[Lane] = []                  # todas, faixas e conversões
var junctions: Array[Junction] = []
var astar := AStar3D.new()
var ways: Array[RoadWay] = []

var _grid: Dictionary = {}                   # Vector2i → Array[Lane] (só faixas)


static func build(layout: CityLayout) -> RoadNetwork:
	var n := RoadNetwork.new()
	n._junctions(layout)
	for rd: Dictionary in layout.roads + layout.avenue:
		if rd.kind == "segment":
			n._links(layout, rd)
	n.ways = layout.ways
	for w in n.ways:
		n._link_way(w)
	n._measure_inside(layout)
	for it: Dictionary in layout.entries("unsigned"):
		var j := n._junction_at(Vector2(it.at[0], it.at[1]))
		j.lights = false
		j.stop_sign = j.streets and j.into.any(func(l: Lane) -> bool: return l.group == 0)
	for j in n.junctions:
		n._turns(j)
	n._close_dead_ends()
	n._mark_ways_on()
	n._index()
	return n


# ------------------------------------------------------------------ cruzamentos

func _junctions(layout: CityLayout) -> void:
	var rects: Array[Rect2] = []
	for rd: Dictionary in layout.roads + layout.avenue:
		if rd.kind == "intersection" or rd.kind == "turnaround":
			rects.append(rd.rect)
	rects.append_array(tees(layout).map(func(t: Dictionary) -> Rect2: return t.rect))
	var i := 0
	while i < rects.size():
		var k := i + 1
		while k < rects.size():
			var a := rects[i]
			var b := rects[k]
			if absf(a.position.y - b.position.y) < 1.0 and a.grow_individual(MERGE, 0.0, MERGE, 0.0).intersects(b):
				rects[i] = a.merge(b)
				rects.remove_at(k)
				k = i + 1
			else:
				k += 1
		i += 1
	for r in rects:
		var j := Junction.new()
		j.id = junctions.size()
		j.rect = r
		j.center = Vector3(r.get_center().x, 0.0, r.get_center().y)
		junctions.append(j)


## Ruas que acabam no lado de uma avenida, sem cruzamento na grade: {rect: o cruzamento, mouth: a rua,
## side: para onde a avenida fica vista da rua (+1 sul, −1 norte)}.
static func tees(layout: CityLayout) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rd in layout.roads:
		if rd.kind != "segment" or rd.axis != "z":
			continue
		var r: Rect2 = rd.rect
		for side: float in [-1.0, 1.0]:
			var p := Vector2(r.get_center().x, (r.end.y if side > 0.0 else r.position.y) + side * 0.6)
			for main: Dictionary in layout.roads + layout.avenue:
				var m: Rect2 = main.rect
				if main.kind != "segment" or main.axis != "x" or not m.has_point(p):
					continue
				var rect := Rect2(r.position.x, m.position.y, r.size.x, m.size.y)
				if main.has("avenue"):
					rect = Rect2(r.position.x, float(layout.coast.avenue_z[0]), r.size.x,
						float(layout.coast.avenue_z[1]) - float(layout.coast.avenue_z[0]))
				out.append({"rect": rect, "mouth": rd, "side": side})
	return out


func _junction_at(p: Vector2) -> Junction:
	for j in junctions:
		if j.rect.has_point(p):
			return j
	return null


# ------------------------------------------------------------------ faixas

## Parte a rua nos cruzamentos que a atravessam e cria as faixas de cada trecho.
func _links(layout: CityLayout, rd: Dictionary) -> void:
	var r: Rect2 = rd.rect
	var along_x := String(rd.axis) == "x"
	var lo := r.position.x if along_x else r.position.y
	var hi := r.end.x if along_x else r.end.y
	var cuts: Array[Vector2] = []
	for j in junctions:
		if j.rect.intersects(r.grow(-0.5)):
			cuts.append(Vector2(j.rect.position.x, j.rect.end.x) if along_x else Vector2(j.rect.position.y, j.rect.end.y))
	cuts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var from := lo
	for c in cuts:
		_link(layout, rd, from, c.x)
		from = maxf(from, c.y)
	_link(layout, rd, from, hi)


func _link(layout: CityLayout, rd: Dictionary, a: float, b: float) -> void:
	if b - a < STOP_BACK + START_OFF + 2.0:
		return
	var along_x := String(rd.axis) == "x"
	var c := (rd.rect as Rect2).get_center()
	for sgn: float in ([float(rd.oneway)] if rd.has("oneway") else [1.0, -1.0]):
		var dir := Vector3(sgn, 0, 0) if along_x else Vector3(0, 0, sgn)
		var right := Vector3(-dir.z, 0, dir.x)
		var from := a if sgn > 0.0 else b
		var to := b if sgn > 0.0 else a
		var start := Vector3(from, 0, c.y) if along_x else Vector3(c.x, 0, from)
		var end := Vector3(to, 0, c.y) if along_x else Vector3(c.x, 0, to)
		var j0 := _junction_at(Vector2(start.x, start.z) - Vector2(dir.x, dir.z))
		var j1 := _junction_at(Vector2(end.x, end.z) + Vector2(dir.x, dir.z))
		var edge := 0
		var inside := layout.regions[int(rd.get("region", 0))].bounds.grow(-45.0)
		if j0 == null and not inside.has_point(Vector2(start.x, start.z)):
			edge = -1
		elif j1 == null and not inside.has_point(Vector2(end.x, end.z)):
			edge = 1
		if j0 != null:
			start += dir * START_OFF
		if j1 != null:
			end -= dir * STOP_BACK
		_abreast(rd, j0, j1, edge, func(off: float) -> PackedVector3Array: return PackedVector3Array([start + right * off, end + right * off]),
			PackedFloat32Array())


## Mede até onde cada faixa está dentro do mapa.
func _measure_inside(layout: CityLayout) -> void:
	for l in lanes:
		l.inside = l.length
		if l.edge != 1:
			continue
		var area := layout.regions[int(l.road.get("region", 0))].bounds.grow(-EDGE)
		while l.inside > 0.0 and not area.has_point(Vector2(l.at(l.inside).x, l.at(l.inside).z)):
			l.inside -= 1.0


## As faixas de uma via por trajeto, nos dois sentidos, entre os cruzamentos das pontas dela.
func _link_way(w: RoadWay) -> void:
	var ends: Array[Junction] = []
	for s: float in [0.0, w.length]:
		var p := w.at(s) + w.heading(s) * (-1.0 if s == 0.0 else 1.0)
		ends.append(_junction_at(Vector2(p.x, p.z)))
	for sgn: float in [1.0, -1.0]:
		var j0 := ends[0] if sgn > 0.0 else ends[1]
		var j1 := ends[1] if sgn > 0.0 else ends[0]
		var gaps := [START_OFF if j0 != null else 0.0, STOP_BACK if j1 != null else 0.0]
		var from: float = gaps[0] if sgn > 0.0 else gaps[1]
		var to: float = w.length - (gaps[1] if sgn > 0.0 else gaps[0])
		var made := lanes.size()
		_abreast(w.road, j0, j1, 0, func(off: float) -> PackedVector3Array: return w.line(sgn, off, from, to), w.marks(sgn, from, to))
		for span in w.spans(RoadWay.Part.TUNNEL):
			for l: Lane in lanes.slice(made):
				l.tunnels.append(Vector2(span.x - from, span.y - from) if sgn > 0.0 else Vector2(to - span.y, to - span.x))


## Cria as faixas de um sentido, lado a lado. `line`: (metros à direita do meio da rua) → por onde ela passa; `marks`: as
## medidas dela, se não forem as da própria linha.
func _abreast(rd: Dictionary, j0: Junction, j1: Junction, edge: int, line: Callable, marks: PackedFloat32Array) -> void:
	var wide := is_avenue(rd)
	var offs := lane_offsets(rd)
	var beside: Lane = null
	for i in offs.size():
		var l := Lane.new()
		l.left = beside
		if beside != null:
			beside.right = l
		beside = l
		l.road = rd
		l.index = i
		l.count = offs.size()
		l.speed = float(rd.get("speed", FAST if wide else SLOW))
		l.group = int(rd.get("group", 0 if wide else 1))
		l.edge = edge
		l.pts = line.call(offs[i])
		l.close(marks)
		var first := l.pts[1] - l.pts[0]
		l.dir = Vector3(first.x, 0.0, first.z).normalized()
		l.from = j0
		l.to = j1
		if i == offs.size() - 1:
			l.free_side = maxf(0.0, width_of(rd) * 0.5 - offs[i] - (2.15 if parks(rd) else 0.0))
		_add(l)
		if j0 != null:
			j0.out.append(l)
		if j1 != null:
			j1.into.append(l)
			j1.streets = j1.streets or not wide
	for j: Junction in [j0, j1]:
		if j != null and wide:
			j.lights = true


func _add(l: Lane) -> void:
	l.id = lanes.size()
	lanes.append(l)


static func width_of(rd: Dictionary) -> float:
	if rd.has("way"):
		return float(rd.width)
	var r: Rect2 = rd.rect
	return r.size.y if String(rd.axis) == "x" else r.size.x


static func is_avenue(rd: Dictionary) -> bool:
	return rd.has("avenue") or width_of(rd) >= NARROW


## Param carros junto ao meio-fio? Nas ruas estreitas e na avenida larga; nas outras a faixa da direita é
## dos ônibus e de quem encosta.
static func parks(rd: Dictionary) -> bool:
	return bool(rd.get("parks", not is_avenue(rd) or width_of(rd) >= 20.0))


## Distância do meio da rua ao meio de cada faixa, para a direita de quem anda.
static func lane_offsets(rd: Dictionary) -> PackedFloat32Array:
	if rd.has("lanes"):
		return PackedFloat32Array(rd.lanes)
	if rd.has("avenue"):
		return PackedFloat32Array([-2.2, 2.2])
	if not is_avenue(rd):
		return PackedFloat32Array([0.0])
	if width_of(rd) >= 20.0:
		return PackedFloat32Array([4.0, 7.9])        # canteiro no meio, carros parados na borda
	return PackedFloat32Array([2.05, 5.8])


## Para que lado aponta um carro parado junto ao meio-fio. `out`: da calçada para a rua.
static func parking_dir(rd: Dictionary, out: Vector3) -> Vector3:
	var along := Vector3(1, 0, 0) if String(rd.axis) == "x" else Vector3(0, 0, 1)
	if rd.has("oneway"):
		return along * float(rd.oneway)
	# mão dupla: o meio-fio fica à direita de quem anda
	return along if Vector3(-along.z, 0, along.x).dot(out) < 0.0 else -along


# ------------------------------------------------------------------ conversões

func _turns(j: Junction) -> void:
	for a in j.into:
		var opposed := j.out.any(func(o: Lane) -> bool: return o.dir.dot(a.end_dir) < -0.9 and o.group == 0)
		var dual := a.count > 1 and a.road.has("oneway") and not a.road.has("avenue")      # vira-se à esquerda das duas faixas
		var ways: Array = []                          # [conversão, faixa de saída]
		var spare: Array = []                         # só se não houver outra
		for b in j.out:
			var d := a.end_dir.dot(b.dir)
			var turn := Turn.STRAIGHT if d > 0.9 else (Turn.BACK if d < -0.9 else
				(Turn.RIGHT if a.end_dir.cross(b.dir).y < 0.0 else Turn.LEFT))
			var twin := b.index == mini(a.index, b.count - 1)
			match turn:
				Turn.STRAIGHT:
					if twin and _side_gap(a, b) < MAX_SHIFT:
						ways.append([turn, b])
				Turn.RIGHT:
					if a.index == a.count - 1 and b.index == b.count - 1:
						ways.append([turn, b])
					elif twin:
						spare.append([turn, b])
				Turn.LEFT:
					if a.index == 0 and b.index == 0 and not (opposed and a.count > 1) or dual and twin:
						ways.append([turn, b])
					elif twin:
						spare.append([turn, b])
				Turn.BACK:
					# retorno no fim da avenida: sem canteiro largo, só da faixa de fora para a de fora
					if twin and is_avenue(a.road) and (a.road.has("avenue") or a.index == a.count - 1):
						spare.append([turn, b])
		if ways.is_empty():
			ways = spare
		for w: Array in ways:
			_turn(j, a, w[1], w[0])
	for i in j.turns.size():
		for k in range(i + 1, j.turns.size()):
			if j.turns[i].prev[0] == j.turns[k].prev[0]:
				var apart := _fork(j.turns[i], j.turns[k])
				j.turns[i].forks[j.turns[k]] = apart
				j.turns[k].forks[j.turns[i]] = apart
				continue
			var gap := _gap(j.turns[i], j.turns[k])
			if gap < CROSS_GAP:
				j.turns[i].conflicts.append(j.turns[k])
				j.turns[k].conflicts.append(j.turns[i])
			elif gap < SWEEP:
				j.turns[i].tight.append(j.turns[k])
				j.turns[k].tight.append(j.turns[i])


func _turn(j: Junction, a: Lane, b: Lane, turn: int) -> void:
	var l := Lane.new()
	l.junction = j
	l.turn = turn as Turn
	l.dir = a.end_dir
	l.group = a.group
	l.pts = _path(a.pts[a.pts.size() - 1], a.end_dir, b.pts[0], b.dir, turn)
	l.close()
	l.speed = minf(a.speed, b.speed) if turn == Turn.STRAIGHT and l.pts.size() == 2 else TURN_SPEED
	_add(l)
	a.next.append(l)
	l.prev.append(a)
	l.next.append(b)
	b.prev.append(l)
	j.turns.append(l)


static func _side_gap(a: Lane, b: Lane) -> float:
	var d := b.pts[0] - a.pts[a.pts.size() - 1]
	return absf(d.dot(Vector3(-a.end_dir.z, 0, a.end_dir.x)))


## O traçado de quem sai de `p0` no rumo `d0` e chega a `p1` no rumo `d1`: reta, arco e reta.
static func _path(p0: Vector3, d0: Vector3, p1: Vector3, d1: Vector3, turn: int) -> PackedVector3Array:
	var out := PackedVector3Array([p0])
	match turn:
		Turn.STRAIGHT:
			var shift := (p1 - p0).dot(Vector3(-d0.z, 0, d0.x))
			if absf(shift) > 0.05:
				var reach := p0.distance_to(p1) * 0.42
				for i in range(1, 10):
					out.append(p0.bezier_interpolate(p0 + d0 * reach, p1 - d1 * reach, p1, i / 10.0))
		Turn.BACK:
			var gap := p1 - p0
			var across := gap - d0 * gap.dot(d0)
			var r := across.length() * 0.5
			var side := across.normalized()
			var c := p0 + d0 * maxf(2.0, gap.dot(d0) + 2.0) + side * r
			for i in 13:
				var t := PI * i / 12.0
				out.append(c - side * r * cos(t) + d0 * r * sin(t))
		_:
			var corner := p0 + d0 * (p1 - p0).dot(d0)
			var r := minf(RADIUS, minf(corner.distance_to(p0), corner.distance_to(p1)))
			var c := corner - d0 * r + d1 * r
			for i in 9:
				var t := PI * 0.5 * i / 8.0
				out.append(c - d1 * r * cos(t) + d0 * r * sin(t))
	if out[out.size() - 1].distance_to(p1) > 0.05:
		out.append(p1)
	return out


## Metros que dois caminhos saídos da mesma faixa correm juntos: até ali, um vai atrás do outro.
static func _fork(a: Lane, b: Lane) -> float:
	var s := 0.0
	while s < minf(a.length, b.length) and a.at(s).distance_to(b.at(s)) < CROSS_GAP:
		s += 0.5
	return s


## A quantos metros um do outro dois caminhos passam (zero se acabam na mesma faixa).
static func _gap(a: Lane, b: Lane) -> float:
	if a.next[0] == b.next[0]:
		return 0.0
	var n := int(ceilf(a.length / 1.5))
	var m := int(ceilf(b.length / 1.5))
	var best := INF
	for i in n + 1:
		var p := a.at(a.length * i / n)
		for k in m + 1:
			best = minf(best, p.distance_squared_to(b.at(b.length * k / m)))
	return sqrt(best)


# ------------------------------------------------------------------ o que fica de pé

## Fecha o que não tem volta. Da borda do mapa se entra e se sai: as pontas de lá contam como ligadas.
func _close_dead_ends() -> void:
	var seen := {}
	for l in lanes:
		seen[l] = [false, false]
	var seed_lane: Lane = null
	for l in lanes:
		if l.junction == null and l.count > 1 and l.to != null and (seed_lane == null or l.length > seed_lane.length):
			seed_lane = l
	if seed_lane == null:
		return
	for way in 2:
		var queue: Array[Lane] = [seed_lane]
		seen[seed_lane][way] = true
		var edges_in := false
		while not queue.is_empty():
			var l: Lane = queue.pop_back()
			var more: Array[Lane] = []
			more.append_array(l.next if way == 0 else l.prev)
			for o: Lane in [l.left, l.right]:
				if o != null:
					more.append(o)
			if l.edge == (1 if way == 0 else -1) and not edges_in:
				edges_in = true
				for o in lanes:
					if o.edge == (-1 if way == 0 else 1):
						more.append(o)
			for o in more:
				if not seen[o][way]:
					seen[o][way] = true
					queue.append(o)
	for l in lanes:
		l.open = seen[l][0] and seen[l][1]
		l.blind = seen[l][0] and not seen[l][1]


## Risca, até não sobrar mudança, as faixas que só levam para fora do mapa, mesmo mudando para a do lado.
func _mark_ways_on() -> void:
	for l in lanes:
		l.goes_on = l.open and l.edge != 1
	var changed := true
	while changed:
		changed = false
		for l in lanes:
			if l.goes_on and not [l, l.left, l.right].any(func(o: Lane) -> bool: return o != null and o.leads_inside()):
				l.goes_on = false
				changed = true


func _index() -> void:
	for l in lanes:
		astar.add_point(l.id, l.pts[0])
		if l.junction != null or not l.open:
			continue
		var seen := {}
		var s := 0.0
		while s <= l.length:
			var k := _cell(l.at(s))
			if not seen.has(k):
				seen[k] = true
				if not _grid.has(k):
					_grid[k] = []
				(_grid[k] as Array).append(l)
			s += 6.0
	for l in lanes:
		for o in l.next:
			if l.open and (o.open or o.blind) or l.blind:
				astar.connect_points(l.id, o.id, false)
		if l.right != null and l.open:
			astar.connect_points(l.id, l.right.id)


static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / GRID), floori(p.z / GRID))


## Marca, em cada faixa e conversão, por quais faixas de pedestres ela passa.
func link_crossings(crossings: Array[Dictionary]) -> void:
	for l in lanes:
		var box := AABB(l.pts[0], Vector3.ZERO)
		for p in l.pts:
			box = box.expand(p)
		var area := Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(0.5)
		for i in crossings.size():
			var r: Rect2 = crossings[i].rect
			if not r.intersects(area):
				continue
			var a := -1.0
			var b := -1.0
			var s := 0.0
			while s <= l.length:
				var p := l.at(s)
				if r.has_point(Vector2(p.x, p.z)):
					a = s if a < 0.0 else a
					b = s
				s += 0.4
			if a >= 0.0:
				l.walks.append(Vector3(a, b, i))
		l.walks.sort_custom(func(u: Vector3, v: Vector3) -> bool: return u.x < v.x)


# ------------------------------------------------------------------ consultas

## Faixas abertas que passam a até `r` metros de `p`, mais ou menos (`blind`: também as das ruas sem volta).
func lanes_near(p: Vector3, r: float, blind: bool = false) -> Array[Lane]:
	var out: Array[Lane] = []
	if blind:
		out.append_array(lanes.filter(func(l: Lane) -> bool:
			return l.blind and l.junction == null and flat_gap(l.at(project(l, p)), p) < r))
	var a := _cell(p - Vector3(r, 0, r))
	var b := _cell(p + Vector3(r, 0, r))
	for x in range(a.x, b.x + 1):
		for z in range(a.y, b.y + 1):
			for l: Lane in _grid.get(Vector2i(x, z), []):
				if not out.has(l):
					out.append(l)
	return out


## Conversões do cruzamento onde está `p` (vazio fora de cruzamento).
func turns_at(p: Vector3) -> Array[Lane]:
	for j in junctions:
		if j.rect.grow(1.5).has_point(Vector2(p.x, p.z)):
			return j.turns
	return []


## Metros ao longo da faixa do ponto mais próximo de `p`.
static func project(l: Lane, p: Vector3) -> float:
	var best := INF
	var out := 0.0
	for i in l.pts.size() - 1:
		var a := l.pts[i]
		var d := l.pts[i + 1] - a
		var len2 := d.length_squared()
		var t := clampf((p - a).dot(d) / maxf(len2, 0.0001), 0.0, 1.0)
		var gap := (a + d * t).distance_squared_to(p)
		if gap < best:
			best = gap
			out = lerpf(l.cum[i], l.cum[i + 1], t)
	return out


## Metros entre dois pontos em planta.
static func flat_gap(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## A altura da rua para quem está em `p`: a da via por trajeto em que ele está; fora delas, o nível da cidade.
func level_of(p: Vector3) -> float:
	for w in ways:
		if w.holds(p):
			return w.height_at(p.x, p.z)
	return 0.0


## A faixa mais perto de `p` (em planta, no andar em que ele está), de preferência no rumo `dir`: {lane, s, gap}. Vazio
## se não houver nenhuma perto.
func nearest(p: Vector3, dir: Vector3 = Vector3.ZERO, r: float = 40.0) -> Dictionary:
	var best := {}
	var score := INF
	var level := level_of(p)
	for l in lanes_near(p, r):
		var s := project(l, p)
		var at := l.at(s)
		var gap := flat_gap(at, p)
		if gap > r or absf(at.y - level) > LEVEL:
			continue
		var v := gap + (0.0 if dir == Vector3.ZERO else (1.0 - l.heading(s).dot(dir)) * 12.0)
		if v < score:
			score = v
			best = {"lane": l, "s": s, "gap": gap}
	return best


## Caminho de `from` até `to` pelas faixas e conversões (inclui as duas). Vazio se não houver.
func route(from: Lane, to: Lane) -> Array[Lane]:
	var out: Array[Lane] = []
	for id in astar.get_id_path(from.id, to.id):
		out.append(lanes[id])
	return out


## Lugares de onde se chega a `s` metros da faixa `to` andando de `least` a `most` metros, de `step` em `step`:
## [faixa, metros nela, distância a andar]. Do mais perto ao mais longe.
func upstream(to: Lane, s: float, least: float, most: float, step: float = 9.0) -> Array:
	var out: Array = []
	var seen := {}
	var queue: Array = [[0.0, to, s]]        # [distância do fim do trecho até lá, faixa, onde o trecho acaba]
	for beside: Lane in [to.left, to.right]:
		if beside != null:
			queue.append([0.0, beside, s])
	while not queue.is_empty():
		var near := 0
		for i in queue.size():
			if queue[i][0] < queue[near][0]:
				near = i
		var d: float = queue[near][0]
		var l: Lane = queue[near][1]
		var end: float = queue[near][2]
		queue.remove_at(near)
		if seen.has(l) or d > most:
			continue
		seen[l] = true
		if l.junction == null:
			var back := maxf(least - d, 0.0)
			while back <= end and d + back <= most:
				out.append([l, end - back, d + back])
				back += step
		for p in l.prev:
			if (p.open or p.blind) and not seen.has(p):
				queue.append([d + end, p, p.length])
				for beside: Lane in [p.left, p.right] if p.junction == null else []:
					if beside != null and not seen.has(beside):
						queue.append([d + end, beside, beside.length])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[2] < b[2])
	return out


## Quilômetros de rua, contados uma vez por faixa aberta.
func open_length() -> float:
	var out := 0.0
	for l in lanes:
		if l.open and l.junction == null:
			out += l.length
	return out
