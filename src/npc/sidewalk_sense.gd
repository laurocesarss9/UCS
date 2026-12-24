class_name SidewalkSense
extends RefCounted
## Gente que se cruza a pé: quem vai topar com outra pessoa chega para um lado, passa e volta à linha em que andava.
## De frente, os dois cedem um pouco (cada um para a sua direita); quem está parado é contornado; quem não tem tempo de
## sair do caminho anda mais devagar. Vale para os pedestres completos: os figurantes (FarCrowd) estão longe demais para
## se notar. Cada pessoa olha em volta uma vez a cada EVERY passos de física.

const REACH := Crowd.DEMOTE             # até esta distância do jogador (m)
const EVERY := 12
const AHEAD := 3.2                      # quanto olha para a frente (m)
const BEHIND := 0.35                    # já passou: pode voltar
const SPACE := 0.62                     # entre uma pessoa e outra ao passar, de meio a meio (m)
const MOST := 1.6                       # o mais que sai da linha em que anda (m)
const SLOWER := 0.25                    # quem vai no mesmo rumo e no mesmo passo (até esta diferença, m/s)...
const ABREAST := 0.8                    # ... só atrapalha se estiver ao lado (m)
const STEP := 0.12                      # degrau que não desce nem sobe para desviar (o meio-fio)
const PAST := 0.9                       # e quanto anda ao lado da linha depois de passar (m)
const SLOWEST := 0.35                   # o mínimo do passo de quem espera poder passar
const EVEN := 0.1                       # bem de frente (até estes metros para o lado), cada um vai para a sua direita


## Alguém no caminho: o meio de quem anda não cabe entre `from` e `to` (metros à direita da linha dele).
class Wall:
	var from := 0.0
	var to := 0.0
	var side := 0.0                        # por onde combinam passar: −1 à esquerda dela, 1 à direita (0: tanto faz)
	var ahead := 0.0
	var time := 0.0                        # segundos até chegar a ela

	func holds(x: float, agreed: bool = false) -> bool:
		return (x > from + 0.005 or agreed and side > 0.0) and (x < to - 0.005 or agreed and side < 0.0)


var crowd: Crowd

var _people: Array[NPC] = []
var _aside: Array[NPC] = []              # quem está fora da linha por causa de alguém
var _query := PhysicsShapeQueryParameters3D.new()
var _frame := 0


func _init(c: Crowd) -> void:
	crowd = c
	_query.shape = WalkProbe.shape(WalkProbe.SLIM)
	_query.collision_mask = WalkProbe.MASK


func tick(center: Vector3) -> void:
	_frame += 1
	if _frame % EVERY == 0:
		_look_around(center)
	for i in range(_frame % EVERY, _people.size(), EVERY):
		if not is_instance_valid(_people[i]) or not _people[i].is_strolling():
			continue
		var n := _people[i]
		n.pace = 1.0
		n.sway = _way_past(n)
		if n.sway != 0.0 and not _aside.has(n):
			_aside.append(n)


## Pode parar aqui um instante (olhar uma vitrine, o celular) sem que alguém venha logo atrás ou esteja em cima?
func has_room(n: NPC) -> bool:
	return not _people.any(func(o: Variant) -> bool: return is_instance_valid(o) and o != n and (o as NPC).global_position.distance_squared_to(n.global_position) < 6.0)


## Outra pessoa já está neste lugar?
func is_taken(p: Vector3, by: NPC) -> bool:
	return _people.any(func(o: Variant) -> bool: return is_instance_valid(o) and o != by and (o as NPC).global_position.distance_to(p) < SPACE)


func _look_around(center: Vector3) -> void:
	_people = crowd.people_near(center, REACH)
	for id: String in WorldRegistry.entities:
		var n := WorldRegistry.entities[id] as NPC
		if n != null and n.visible and n.seating == null and n.global_position.distance_to(center) < REACH and not _people.has(n):
			_people.append(n)
	for i in range(_aside.size() - 1, -1, -1):
		if is_instance_valid(_aside[i]) and _aside[i].sway != 0.0 and _people.has(_aside[i]):
			continue
		if is_instance_valid(_aside[i]):
			_aside[i].sway = 0.0             # ficou para trás: ninguém mais olha por ele
			_aside[i].pace = 1.0
		_aside.remove_at(i)


## A quantos metros da linha `n` passa por quem está à frente dele (0: segue nela).
func _way_past(n: NPC) -> float:
	var walls := _in_the_way(n)
	if walls.is_empty():
		return 0.0
	var now := n.off_line()
	var near := AHEAD
	var tries: Array[float] = [0.0]
	for w in walls:
		tries.append(w.from)
		tries.append(w.to)
		near = minf(near, maxf(w.ahead, 0.6))
	for agreed: bool in [true, false]:         # não dá pelo lado combinado: qualquer um
		var ranked: Array[Vector2] = []           # (quanto custa, para onde)
		for x in tries:
			if absf(x) <= MOST and not walls.any(func(w: Wall) -> bool: return w.holds(x, agreed)):
				ranked.append(Vector2(absf(x - now) + absf(x) * 0.6, x))
		ranked.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		for r in ranked:
			if _is_open(n, r.y, near + PAST):
				n.pace = _pace_for(walls, now, r.y)
				return r.y
	n.pace = SLOWEST                          # apertado demais: espera um pouco e vai como está
	return now


## Anda mais devagar quem ainda não terá saído da frente quando chegar à outra pessoa.
func _pace_for(walls: Array[Wall], now: float, to: float) -> float:
	var out := 1.0
	for w in walls:
		if w.holds(now) and w.ahead > 0.2:
			var need := (now - w.from if to < now else w.to - now) / NPC.SIDE_PACE
			out = minf(out, w.time / maxf(need, 0.05))
	return clampf(out, SLOWEST, 1.0)


func _in_the_way(n: NPC) -> Array[Wall]:
	var way := n.heading()
	var right := Vector3(-way.z, 0.0, way.x)
	var at := n.global_position
	var off := n.off_line()
	var v := maxf(n.current_speed(), 0.4)
	var out: Array[Wall] = []
	for o in _people:
		if not is_instance_valid(o) or o == n:
			continue
		var d := o.global_position - at
		if absf(d.x) > AHEAD or absf(d.z) > AHEAD or absf(d.y) > 1.0:
			continue
		var ahead := d.dot(way)
		if ahead < -BEHIND or ahead > AHEAD:
			continue
		var vel := o.heading() * o.current_speed()
		var along := vel.dot(way)
		var beside := along > v - SLOWER and along > 0.3      # vai no mesmo rumo, no mesmo passo
		if beside and absf(ahead) > ABREAST:
			continue
		var w := Wall.new()
		w.time = maxf(ahead - 0.3, 0.0) / maxf(v - along, 0.3)
		var x := d.dot(right) + off + vel.dot(right) * minf(w.time, 1.2)     # onde estará, se cruza o caminho
		var half := SPACE
		if (beside or along < -0.15) and o.is_strolling():
			# de frente ou lado a lado, os dois se afastam do meio entre eles, e a conta de cada um dá o mesmo lado
			w.side = -signf(x - off) if absf(x - off) > EVEN else -1.0 if beside and ahead < 0.0 else 1.0
			x = (x + off) * 0.5
			half = SPACE * 0.5 + 0.05
		w.from = x - half
		w.to = x + half
		w.ahead = ahead
		out.append(w)
	return out


## Dá para andar `side` metros à direita da linha pelos próximos `far` metros, sem encostar em nada nem descer da calçada?
func _is_open(n: NPC, side: float, far: float) -> bool:
	var way := n.heading()
	var aside := Vector3(-way.z, 0.0, way.x) * side
	var space := n.get_world_3d().direct_space_state
	var from := n.on_line(0.4)
	var to := n.on_line(far)
	for on: Vector3 in [n.on_line(far * 0.5), to]:
		var here: Variant = WalkProbe.ground_y(space, on)          # numa escadaria, o mesmo degrau
		var there: Variant = WalkProbe.ground_y(space, on + aside)
		if here == null or there == null or absf(float(there) - float(here)) > STEP:
			return false
	_query.transform = Transform3D(Basis.IDENTITY, from + aside + Vector3(0, (WalkProbe.LOW + WalkProbe.HIGH) * 0.5, 0))
	_query.motion = to - from
	var hit := space.cast_motion(_query)
	return hit.is_empty() or hit[0] >= 1.0
