class_name BusNetwork
extends RefCounted
## As linhas de ônibus no mapa: por que ruas cada uma passa e em que pontos para. Do arquivo de dados vêm só os
## lugares por onde a linha passa; o caminho sai da malha das ruas. Os abrigos vêm do mobiliário das avenidas e,
## na orla, dos dados: aqui cada um vai para onde o ônibus consiga encostar (longe da esquina, sem poste nem
## árvore na frente das portas, sem carro parado na baia) e ganha os lugares de quem espera.
## Quem põe os ônibus na rua é o BusService.

const Lane := RoadNetwork.Lane
const DATA := "res://data/world/onibus.json"
const MODEL := "onibus"
const WAYS := {"L": Vector3.RIGHT, "O": Vector3.LEFT, "N": Vector3.FORWARD, "S": Vector3.BACK}

const SET_BACK := 1.95                  # do meio-fio ao meio do abrigo (m)
const PLATE := 1.3                      # a porta da frente para junto da placa, adiante do meio do abrigo
const CURB_GAP := 0.3                   # do ônibus parado ao meio-fio
const CLEAR_BACK := 0.6                 # a traseira já saiu do cruzamento...
const CLEAR_FRONT := 1.2                # ... e a frente não chega à linha de retenção
const CHANGE_ROOM := 26.0               # quem entra na avenida pela faixa de dentro ainda tem de vir para a de fora
const PULL_ROOM := 5.0                  # rua que o ônibus gasta para cada metro que vai para o lado
const BAY := Vector2(16.0, 9.0)         # vagas livres atrás e na frente do ônibus parado, onde se estaciona
const SEARCH := 1.5                     # passo da procura por um lugar livre
const JUST_PASSED := 30.0               # até esta distância, um ponto que ficou para trás conta como passado (m)
## Onde se espera: [ao longo da calçada, para trás do abrigo, pose]. Banco e em pé.
const SEATS := [[1.18, 0.12, "phone"], [-0.62, 0.32, "sit"], [0.3, 0.32, "sit"], [-1.32, 0.14, "arms_crossed"], [2.3, 0.25, "idle"], [-2.35, 0.2, "phone"]]
## Espaço de cada objeto da calçada, para não ficar na frente de uma porta (raio, m).
const GIRTH := {"tree": 0.45, "lamp": 0.35, "bin": 0.45, "orelhao": 0.6, "bench": 1.1, "banca": 1.9, "bar_table": 0.9, "kiosk": 4.0,
	"traffic_light": 0.3, "street_sign": 0.3, "bus_stop": 3.2}


class Stop:
	var id := 0
	var lane: Lane                       # a faixa junto ao meio-fio
	var door := 0.0                      # onde para a porta da frente (m na faixa)
	var pull := 0.0                      # quanto o ônibus vai para a direita, a partir do meio da faixa
	var pos := Vector3.ZERO              # meio do abrigo
	var yaw := 0.0                       # de frente para a rua
	var prop: Dictionary = {}
	var first_spot := 0                  # o primeiro dos lugares de espera (layout.ambient_spots)
	var lines: Array[Line] = []


class Line:
	var id := ""
	var name := ""
	var sign := ""
	var index := 0                       # fileira dela no letreiro
	var loop := false
	var count := Vector2i.ONE            # ônibus na rua: de dia e de noite
	var path: Array[Lane] = []           # faixas e conversões em ordem; nas avenidas, a faixa em que ele anda
	var cum := PackedFloat32Array()      # metros do começo da linha até cada uma
	var length := 0.0
	var start: Dictionary = {}           # id de faixa ou conversão → metros até o começo dela (com as faixas ao lado)
	var turns: Dictionary = {}           # id da faixa → conversão por onde a linha segue
	var keep: Dictionary = {}            # id da faixa → a faixa em que ele anda nesse trecho
	var stops: Array[Stop] = []          # na ordem em que passa
	var marks := PackedFloat32Array()    # e a quantos metros da linha fica cada um

	## Faixa e metros nela, a `d` metros do começo da linha.
	func spot(d: float) -> Array:
		var i := clampi(cum.bsearch(d, false) - 1, 0, path.size() - 1)
		return [path[i], clampf(d - cum[i], 0.0, path[i].length)]

	## Quanto falta de `a` até `b` andando para a frente (negativo: acabou de passar). Na linha circular, o que ficou
	## mais para trás que isso só chega na próxima volta.
	func ahead(a: float, b: float) -> float:
		return wrapf(b - a, -JUST_PASSED, length - JUST_PASSED) if loop else b - a


var lines: Array[Line] = []
var stops: Array[Stop] = []
var company := ""
var half := Vector3(1.25, 1.5, 5.7)
var front_door := 4.5                   # do meio do ônibus à porta da frente (para a frente)
var mid_door := -0.6                    # e à do meio
var stats := {"vagas": 0, "abrigos_movidos": 0, "sem_lugar": 0}

var _net: RoadNetwork


static func build(layout: CityLayout) -> BusNetwork:
	var n := BusNetwork.new()
	n._net = layout.streets
	var form: Dictionary = VehicleCatalog.model(MODEL).form
	n.half = VehicleCatalog.half_size(MODEL)
	n.front_door = -(float(form.tall.gates[0][0]) + float(form.tall.gates[0][1])) * 0.5
	n.mid_door = -(float(form.tall.gates[1][0]) + float(form.tall.gates[1][1])) * 0.5
	var d: Dictionary = Util.load_json(DATA)
	n.company = String(d.get("empresa", ""))
	for def: Dictionary in d.get("linhas", []):
		n._add_line(def)
	for at: Array in d.get("pontos", []):
		n._new_shelter(layout, Vector3(float(at[0]), 0.0, float(at[1])))
	n._place_stops(layout)
	n._link()
	return n


# ------------------------------------------------------------------ caminho das linhas

func _add_line(def: Dictionary) -> void:
	var l := Line.new()
	l.id = String(def.id)
	l.name = String(def.nome)
	l.sign = String(def.letreiro)
	l.index = lines.size()
	l.loop = bool(def.get("volta", false))
	l.count = Vector2i(int(def.carros[0]), int(def.carros[1]))
	var legs: Array[Lane] = []
	for v: Array in def.via:
		var hit := _net.nearest(Vector3(float(v[0]), 0.0, float(v[1])), WAYS[String(v[2])])
		if hit.is_empty():
			push_error("BusNetwork: a linha %s passa longe de qualquer rua em %s" % [l.id, v])
			return
		legs.append(_curbside(hit.lane))
	if l.loop:
		legs.append(legs[0])
	# trechos entre cruzamentos, cada um representado pela faixa do meio-fio
	var roads: Array[Lane] = [legs[0]]
	for i in legs.size() - 1:
		var way := _net.route(legs[i], legs[i + 1])
		if way.is_empty():
			push_error("BusNetwork: a linha %s não tem caminho de %s a %s" % [l.id, def.via[i], def.via[(i + 1) % def.via.size()]])
			return
		for step in way:
			if step.junction == null and _curbside(step) != roads[roads.size() - 1]:
				roads.append(_curbside(step))
	if l.loop and roads.size() > 1:
		roads.pop_back()
	_trace(l, roads)
	lines.append(l)


## Em cada trecho, por que conversão a linha segue e em que faixa o ônibus anda.
func _trace(l: Line, roads: Array[Lane]) -> void:
	for i in roads.size():
		var side_by_side := abreast(roads[i])
		var next: Lane = roads[(i + 1) % roads.size()] if l.loop or i + 1 < roads.size() else null
		var ride: Lane = roads[i]
		if next != null:
			ride = null
			for a in side_by_side:
				for t in a.next:
					if _curbside(t.next[0]) == next:
						l.turns[a.id] = t
						ride = a if ride == null else ride
		if ride == null:
			push_error("BusNetwork: a linha %s não passa da faixa %d para a %d" % [l.id, roads[i].id, next.id])
			return
		for a in side_by_side:
			if l.start.has(a.id):
				push_error("BusNetwork: a linha %s passa duas vezes pela faixa %d" % [l.id, a.id])
			l.start[a.id] = l.length
			l.keep[a.id] = ride
		l.path.append(ride)
		l.cum.append(l.length)
		l.length += ride.length
		if next != null:
			for a in side_by_side:
				if l.turns.has(a.id):
					l.start[(l.turns[a.id] as Lane).id] = l.length
			var t: Lane = l.turns[ride.id]
			l.path.append(t)
			l.cum.append(l.length)
			l.length += t.length


static func _curbside(l: Lane) -> Lane:
	while l.right != null:
		l = l.right
	return l


## As faixas do mesmo sentido, da do meio-fio para a de dentro.
static func abreast(l: Lane) -> Array[Lane]:
	var out: Array[Lane] = []
	var a := _curbside(l)
	while a != null:
		out.append(a)
		a = a.left
	return out


# ------------------------------------------------------------------ pontos

func _new_shelter(layout: CityLayout, near: Vector3) -> void:
	var hit := _net.nearest(near)
	if hit.is_empty():
		push_error("BusNetwork: ponto longe de qualquer rua em %s" % near)
		return
	layout.props.append({"type": "bus_stop", "pos": Vector3(near.x, layout.sidewalk_h, near.z), "yaw": 0.0})


func _place_stops(layout: CityLayout) -> void:
	for i in range(layout.props.size() - 1, -1, -1):
		var pr: Dictionary = layout.props[i]
		if pr.type != "bus_stop":
			continue
		var st := Stop.new()
		st.prop = pr
		st.lane = _curbside(_net.nearest(pr.pos).lane)
		for l in lines:
			if l.start.has(st.lane.id):
				st.lines.append(l)
		if st.lines.is_empty():
			layout.props.remove_at(i)           # nenhuma linha passa aqui
			continue
		stops.append(st)
	stops.reverse()
	for i in stops.size():
		var st := stops[i]
		st.id = i
		_settle(layout, st)
		st.prop.stop = i
		st.prop.lines = st.lines.map(func(l: Line) -> Array: return [l.id, l.sign])
		st.first_spot = layout.ambient_spots.size()
		for s: Array in SEATS:
			layout.ambient_spots.append({"pos": st.pos + Vector3(float(s[0]), 0.0, float(s[1])).rotated(Vector3.UP, st.yaw), "yaw": st.yaw,
				"pose": s[2], "district": _district(layout, st), "stop": i})


static func _district(layout: CityLayout, st: Stop) -> String:
	var blk := layout.block_at(st.pos.x, st.pos.z)
	return String(blk.get("district", "")) if not blk.is_empty() else "praia"


## Leva o abrigo para o lugar livre mais perto em que o ônibus caiba.
func _settle(layout: CityLayout, st: Stop) -> void:
	var l := st.lane
	var curb := RoadNetwork.width_of(l.road) * 0.5 - RoadNetwork.lane_offsets(l.road)[l.index]
	st.pull = maxf(0.0, curb - half.x - CURB_GAP)
	st.yaw = CityLayout.yaw_from_dir(l.dir.cross(Vector3.UP) * -1.0)
	var low := half.z + CLEAR_BACK
	if st.lines.any(func(ln: Line) -> bool: return _comes_inside(ln, l)):
		low = half.z + CHANGE_ROOM
	low += maxf(0.0, st.pull - 1.0) * PULL_ROOM + front_door
	var high := l.length - half.z - CLEAR_FRONT + front_door
	low = minf(low, high)
	var was := RoadNetwork.project(l, st.prop.pos) + PLATE
	var want := clampf(was, low, high)
	var found := false
	for k in 60:
		var at := want + SEARCH * float((k + 1) / 2) * (1.0 if k % 2 == 1 else -1.0)
		if at >= low and at <= high and _in_the_way(layout, st, at, curb).is_empty():
			st.door = at
			found = true
			break
	if not found:
		st.door = want
		stats.sem_lugar += 1
		for item: Array in _in_the_way(layout, st, want, curb):
			(item[0] as Array).erase(item[1])       # só árvore, lixeira e orelhão
	stats.abrigos_movidos += int(absf(st.door - was) > 0.1)
	st.pos = _shelter_at(layout, l, st.door, curb)
	st.prop.pos = st.pos
	st.prop.yaw = st.yaw
	if RoadNetwork.parks(l.road):
		_clear_bay(layout, st, curb)


## A linha chega a esta avenida por uma faixa que não é a do meio-fio?
func _comes_inside(ln: Line, l: Lane) -> bool:
	for id: int in ln.turns:
		var to: Lane = (ln.turns[id] as Lane).next[0]
		if _curbside(to) == l and _net.lanes[id] == ln.keep[id]:
			return to != l
	return false


func _shelter_at(layout: CityLayout, l: Lane, door: float, curb: float) -> Vector3:
	var p := l.at(door - PLATE) + Vector3(-l.dir.z, 0.0, l.dir.x) * (curb + SET_BACK)
	return Vector3(p.x, layout.sidewalk_h, p.z)


## O que atrapalha um ponto com a porta da frente em `door`: [[lista, objeto], ...]. Entrada de loja e quiosque não
## saem do lugar: contam como um objeto de lista vazia.
func _in_the_way(layout: CityLayout, st: Stop, door: float, curb: float) -> Array:
	var l := st.lane
	var right := Vector3(-l.dir.z, 0.0, l.dir.x)
	var o := l.at(0.0)
	var mid := door - front_door + mid_door
	# [de, até] ao longo da faixa, [de, até] a partir do meio-fio
	var zones := [Rect2(door - PLATE - 2.1, SET_BACK - 0.9, 4.2, 1.7), Rect2(door - 0.75, 0.0, 1.5, SET_BACK), Rect2(mid - 0.85, 0.0, 1.7, SET_BACK + 0.4)]
	var out: Array = []
	for entry: Array in [["tree", layout.trees], ["lamp", layout.lamps], ["", layout.props]]:
		for it: Dictionary in entry[1]:
			if is_same(it, st.prop):
				continue
			var p: Vector3 = it.pos - o
			var u := p.dot(l.dir)
			if u < door - 14.0 or u > door + 10.0:
				continue
			var at := Vector2(u, p.dot(right) - curb)
			var kind := String(entry[0]) if entry[0] != "" else String(it.type)
			var r := float(GIRTH.get(kind, 0.6))
			if zones.any(func(z: Rect2) -> bool: return z.grow(r).has_point(at)):
				out.append([entry[1] if kind in ["tree", "bin", "orelhao"] else [], it])
	var at_shop := ShopLayout.doorway_at(layout, _shelter_at(layout, l, door, curb), 2.3)
	if not at_shop.is_empty():
		out.append([[], at_shop])
	return out


## Onde se estaciona junto ao meio-fio, a baia do ônibus fica sem vagas.
func _clear_bay(layout: CityLayout, st: Stop, curb: float) -> void:
	var l := st.lane
	var right := Vector3(-l.dir.z, 0.0, l.dir.x)
	var c := st.door - front_door
	for i in range(layout.cars.size() - 1, -1, -1):
		var car: Dictionary = layout.cars[i]
		var p: Vector3 = car.pos - l.at(0.0)
		var u := p.dot(l.dir) - c
		var w := p.dot(right)
		if car.has("id") or u < -half.z - BAY.x or u > half.z + BAY.y or w < 0.5 or w > curb + 1.0:
			continue
		layout.cars.remove_at(i)
		stats.vagas += 1


## Os pontos de cada linha, na ordem em que ela passa.
func _link() -> void:
	for l in lines:
		var list: Array = []
		for st in stops:
			if st.lines.has(l):
				list.append([float(l.start[st.lane.id]) + st.door, st])
		list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for e: Array in list:
			l.marks.append(e[0])
			l.stops.append(e[1])


# ------------------------------------------------------------------ consultas

func line(id: String) -> Line:
	for l in lines:
		if l.id == id:
			return l
	return null


## O ponto mais perto de `p`, a até `r` metros.
func stop_near(p: Vector3, r: float = 4.0) -> Stop:
	var best: Stop = null
	for st in stops:
		var d := st.pos.distance_to(p)
		if d < r:
			r = d
			best = st
	return best
