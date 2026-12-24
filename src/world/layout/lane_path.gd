class_name LanePath
extends RefCounted
## Um caminho pela malha das ruas: por que conversão se sai de cada trecho e em que faixa se anda nele. É o que
## segue quem tem destino no trânsito: a linha de um ônibus, a viatura que vem atender.
##
## Um trecho é o conjunto das faixas de mesmo sentido entre dois cruzamentos, representado pela do meio-fio.

const Lane := RoadNetwork.Lane

var path: Array[Lane] = []               # faixas e conversões em ordem; nas avenidas, a faixa em que se anda
var cum := PackedFloat32Array()          # metros do começo do caminho até cada uma
var length := 0.0
var start: Dictionary = {}               # id de faixa ou conversão → metros até o começo dela (com as faixas ao lado)
var turns: Dictionary = {}               # id da faixa → conversão por onde o caminho segue
var keep: Dictionary = {}                # id da faixa → a faixa em que se anda nesse trecho


## Monta o caminho pelos trechos, em ordem (`loop`: do último volta ao primeiro). Devolve o que deu errado, ou "".
func trace(roads: Array[Lane], loop: bool = false) -> String:
	for i in roads.size():
		var side_by_side := abreast(roads[i])
		var next: Lane = roads[(i + 1) % roads.size()] if loop or i + 1 < roads.size() else null
		var ride: Lane = roads[i]
		if next != null:
			ride = null
			for a in side_by_side:
				for t in a.next:
					if curbside(t.next[0]) == next:
						turns[a.id] = t
						ride = a if ride == null else ride
		if ride == null:
			return "não passa da faixa %d para a %d" % [roads[i].id, next.id]
		for a in side_by_side:
			if start.has(a.id):
				return "passa duas vezes pela faixa %d" % a.id
			start[a.id] = length
			keep[a.id] = ride
		path.append(ride)
		cum.append(length)
		length += ride.length
		if next != null:
			for a in side_by_side:
				if turns.has(a.id):
					start[(turns[a.id] as Lane).id] = length
			var t: Lane = turns[ride.id]
			path.append(t)
			cum.append(length)
			length += t.length
	return ""


## Faixa e metros nela, a `d` metros do começo do caminho.
func spot(d: float) -> Array:
	var i := clampi(cum.bsearch(d, false) - 1, 0, path.size() - 1)
	return [path[i], clampf(d - cum[i], 0.0, path[i].length)]


## O lugar a `d` metros do começo do caminho.
func place(d: float) -> Vector3:
	var on := spot(d)
	return (on[0] as Lane).at(float(on[1]))


## Metros do começo do caminho até `s` metros da faixa `l` (que tem de estar nele).
func at(l: Lane, s: float) -> float:
	return float(start[l.id]) + s


## O caminho mais curto de uma faixa a outra. Nulo se não houver.
static func between(net: RoadNetwork, from: Lane, to: Lane) -> LanePath:
	var way := net.route(from, to)
	if way.is_empty():
		return null
	var out := LanePath.new()
	return out if out.trace(roads_of(way)) == "" else null


## Os trechos por onde passa uma sequência de faixas e conversões (RoadNetwork.route).
static func roads_of(way: Array[Lane]) -> Array[Lane]:
	var out: Array[Lane] = []
	for step in way:
		if step.junction == null and (out.is_empty() or curbside(step) != out[out.size() - 1]):
			out.append(curbside(step))
	return out


static func curbside(l: Lane) -> Lane:
	while l.right != null:
		l = l.right
	return l


## As faixas do mesmo sentido, da do meio-fio para a de dentro.
static func abreast(l: Lane) -> Array[Lane]:
	var out: Array[Lane] = []
	var a := curbside(l)
	while a != null:
		out.append(a)
		a = a.left
	return out
