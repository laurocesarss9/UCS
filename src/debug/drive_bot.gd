class_name DriveBot
extends RefCounted
## Robô ao volante, para testes e fotos: segue a malha das ruas (RoadNetwork) até um lugar, com os mesmos
## comandos de quem joga (Driving.autopilot). Não olha sinal, a não ser que `wait` mande parar; o trânsito, só com
## `careful`: anda atrás de quem se move, espera na fila do sinal, passa ao lado de quem parou de vez e freia para quem
## está a pé na frente.

const LOOK_EVERY := 0.1                 # de quanto em quanto tempo olha a rua (s)
const SIDE_STEP := 0.35                  # desvios que tenta: de tanto em tanto, para os dois lados (m)
const SIDE_MOST := 4.55
const ROOM := 0.22                      # folga de cada lado (m)...
const TIGHT := 0.05                     # ... e a que aceita, bem devagar, por um tempo, depois de NARROW segundos parado (m)
const NARROW := 4.0
const CREEP := 1.3                      # (m/s)
const PASS := 14.0                      # quanto o desvio tem de estar livre à frente (m)
const PASSING := 4.5                    # a que velocidade passa ao lado de quem está parado (m/s)
const GIVE_UP := 2.5                    # encostado em alguma coisa, ou sem brecha, por mais que isto (s): dá ré
const BACK := 1.7                       # por quanto tempo (s)
const LEAN := 0.32                      # moto: quanto ela leva para deitar, e só então virar (s)
const NOSE := 2.6                       # a que distância para de quem está na frente (m)
const STEP_ASIDE := 1.5                 # e a que velocidade cruza a calçada com gente nela, que assim tem tempo de sair (m/s)

var driving: Driving
var cruise := 13.0                      # m/s
var grip := 3.6                         # quanto aceita ser jogado para o lado nas curvas (m/s²)
var wait: Callable                      # () -> bool: verdadeiro = pare
var path := PackedVector3Array()
var done := true
var stuck := 0.0                        # segundos tentando andar sem sair do lugar
var careful := false
var patience := 40.0                    # atrás de quem só espera a vez dele, antes de procurar por onde passar (s)

var _leader: TrafficCar = null           # quem ele segue (tail), e a quantos metros
var _gap := 9.0
var _i := 0
var _shift := 0.0                       # quanto sai do caminho para a direita, contornando alguém (m)
var _shift_to := 0.0
var _free := INF                        # e até que velocidade a rua à frente deixa ir (m/s)
var _look_t := 0.0
var _held := 0.0                        # segundos parado querendo andar
var _back := 0.0
var _beside: Array[RID] = []            # veículos em que está encostado de lado: não o impedem de recuar
var _queue_t := 0.0                     # segundos parado na fila
var _room := ROOM
var _shut := false                      # o que está na frente não vai sair dali, e não há por onde passar
var _tight_t := 0.0
var _probe := PhysicsShapeQueryParameters3D.new()


func _init(d: Driving) -> void:
	driving = d


## Traça o caminho até a rua mais perto de `to`. Falso se não houver.
func go(net: RoadNetwork, to: Vector3) -> bool:
	var car := driving.car
	var front := -car.global_transform.basis.z
	var a := net.nearest(car.global_position, front)
	var b := net.nearest(to)
	if a.is_empty() or b.is_empty():
		return false
	var legs := net.route(a.lane, b.lane)
	if legs.is_empty():
		return false
	var pts := PackedVector3Array()
	var s0 := minf(float(a.s) + 6.0, legs[0].length)
	for k in legs.size():
		var l := legs[k]
		var last := k == legs.size() - 1
		var swaps := not last and (legs[k + 1] == l.left or legs[k + 1] == l.right)
		var s1: float = b.s if last else clampf(s0 + 4.0, 0.0, l.length * 0.5) if swaps else l.length
		var s := s0
		while s < s1:
			pts.append(l.at(s))
			s += 1.5
		s = maxf(s0, s1)
		pts.append(l.at(s))
		if not swaps:
			s0 = 0.0
			continue
		# mudança de faixa: entra na outra adiante de onde saiu desta, acompanhando a rua se ela faz curva
		s0 = minf(maxf(s, l.length * 0.5) + 12.0, legs[k + 1].length)
		var n := int((s0 - s) / 1.5)
		for i in range(1, n):
			var q := lerpf(s, s0, float(i) / n)
			pts.append(l.at(q).lerp(legs[k + 1].at(q), float(i) / n))
	follow(pts)
	return true


## Vai atrás de um carro do trânsito, por onde ele for passando, a `gap` metros. Não acaba sozinho: ver stop().
func tail(c: TrafficCar, gap: float = 9.0) -> void:
	follow(PackedVector3Array([driving.car.global_position, c.path_at(-c.half.y)]))
	_leader = c
	_gap = gap


func follow(points: PackedVector3Array) -> void:
	_leader = null
	path = points
	done = path.size() < 2
	_i = 0
	stuck = 0.0
	_shift = 0.0
	_shift_to = 0.0
	_free = INF


func tick(delta: float) -> void:
	var car := driving.car
	if done or car == null or not driving.is_driving():
		driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": true}
		return
	var p := car.global_position
	if _leader != null:
		var tip := _leader.position() - _leader.forward() * _leader.half.y
		if _flat(tip - path[path.size() - 1]) > 1.2:
			path.append(tip)
	while _i < path.size() - 1 and _flat(path[_i + 1] - p) < _flat(path[_i] - p) + 0.05:
		_i += 1
	var v := car.speed
	# ponto de mira à frente, e a menor velocidade que as curvas até lá pedem
	var aim := _ahead(2.4 + maxf(v, 0.0) * 0.5)
	var limit := cruise
	var prev := (path[mini(_i + 1, path.size() - 1)] - path[_i]).normalized()
	var run := 0.0
	for k in range(_i + 1, path.size() - 1):
		var d := path[k + 1] - path[k]
		run += d.length()
		if run > 6.0 + v * v * 0.09:
			break
		var bend := absf(prev.signed_angle_to(d.normalized(), Vector3.UP)) / maxf(d.length(), 0.3)
		prev = d.normalized()
		if bend > 0.02:
			limit = minf(limit, sqrt(grip / bend + run * 6.0))
	var bends := limit if car is Motorcycle else INF       # atrás de alguém, o carro derrapa e segue; a moto cairia
	var left := _flat(path[path.size() - 1] - p)
	limit = minf(limit, sqrt(maxf(left - 2.0, 0.0) * 5.0) + 0.6)
	if _leader != null:
		limit = minf(minf(cruise, maxf(_leader.v + (left - _gap - car.dims.z * 0.5) * 0.7, 0.0)), bends)
	if wait.is_valid() and wait.call():
		limit = 0.0
	if careful:
		_look_t -= delta
		_queue_t = _queue_t + delta if absf(v) < 0.5 else 0.0
		_tight_t = NARROW if _queue_t > NARROW else _tight_t - delta
		_room = TIGHT if _tight_t > 0.0 else ROOM
		if _look_t <= 0.0:
			_look_t = LOOK_EVERY
			_look(car)
		_shift = move_toward(_shift, _shift_to, clampf(v * 0.35, 0.4, 2.4) * delta)
		limit = minf(limit, minf(_free, CREEP) if _tight_t > 0.0 and _shift_to != 0.0 else _free)
		limit = minf(limit, _for_people(car))
	if _leader == null and _i >= path.size() - 2 and left < 3.5:
		done = true
	if car is Motorcycle:
		limit = minf(limit, 3.0 + cruise / (1.0 + _astray(p)))       # fora da linha, volta para ela com calma
	var to := car.global_transform.affine_inverse() * aim
	var steer := _steer_bike(car as Motorcycle) if car is Motorcycle else clampf(atan2(to.x, -to.z) * 2.6, -1.0, 1.0)
	var accel := clampf((limit - v) * 0.45, -1.0, 1.0)
	if limit < 0.3 and v < 0.4:
		accel = 0.0
	stuck = stuck + delta if absf(v) < 0.5 and (accel > 0.2 or _back > 0.0) else 0.0
	if careful and _backs_off(car, accel, delta):
		driving.autopilot = {"accel": -0.6, "steer": -signf(steer) * 0.7 if _beside.is_empty() else 0.0, "handbrake": false}
		return
	_beside.clear()
	driving.autopilot = {"accel": accel, "steer": steer, "handbrake": limit < 0.3 and v < 0.6}


## A que distância do caminho está (m).
func _astray(p: Vector3) -> float:
	var out := INF
	for k in range(maxi(_i - 1, 0), mini(_i + 2, path.size() - 1)):
		out = minf(out, _flat(Geometry3D.get_closest_point_to_segment(p, path[k] + _right(k) * _shift, path[k + 1] + _right(k) * _shift) - p))
	return out


## Mira a partir de onde a moto vai estar quando tiver deitado, e pede a curva que leva dali até o caminho.
func _steer_bike(bike: Motorcycle) -> float:
	var v := maxf(bike.speed, 0.0)
	var soon := LEAN * smoothstep(3.0, 8.0, v)          # devagar quem manda é o guidão, sem demora
	var there := Transform3D(bike.global_basis.rotated(Vector3.UP, bike.angular_velocity.y * soon), bike.global_position + bike.linear_velocity * soon)
	var to := there.affine_inverse() * _ahead(2.2 + v * (0.42 + soon))
	return clampf(2.0 * to.x / maxf(to.x * to.x + to.z * to.z, 1.0) / bike.tightest(), -1.0, 1.0)


## Encostou em alguma coisa parada: um pouco de ré, virando para o outro lado, e tenta de novo. Espremido ao lado de outro
## veículo, recua reto.
func _backs_off(car: Vehicle, accel: float, delta: float) -> bool:
	if _back > 0.0:
		_back -= delta
		return true
	var dir := -car.global_transform.basis.z
	var touching := not _hits(car, car.global_position + dir * 0.5, dir).is_empty()
	_held = _held + delta if absf(car.speed) < 0.4 and (accel > 0.2 or touching or _shut) else 0.0
	if _held > GIVE_UP:
		_beside.clear()
		for hit in _hits(car, car.global_position, dir, 4):
			var v := hit.collider as Vehicle
			if v != null and absf(car.mover.local(v.global_position).x) > car.mover.half.x + 0.3:
				_beside.append(hit.rid)
		if _hits(car, car.global_position - dir * 1.6, dir).is_empty():
			_held = 0.0
			_back = BACK
		else:
			_beside.clear()
	return _back > 0.0


func stop() -> void:
	done = true
	driving.autopilot = {}


## O que ele vê e tenta agora, para quem lê o registro de uma viagem que não chegou.
func report() -> String:
	var car := driving.car
	if car == null:
		return "fora do volante"
	var out := "desvio de %.1f para %.1f m, livre até %.1f m/s, fila há %.0f s, parado há %.0f s" % [_shift, _shift_to, _free, _queue_t, stuck]
	for m in RoadMover.near(car.global_position, 16.0):
		if m == car.mover:
			continue
		var c := m.owner as TrafficCar
		var at := car.mover.local(m.pos)
		out += "\n    %s a (%.1f, %.1f) m, virado %.0f°, a %.1f m/s%s" % [c.body.kind if c != null else _name_of(m.owner as Vehicle), at.x, at.y,
			rad_to_deg(car.mover.fwd.signed_angle_to(m.fwd, Vector3.UP)), m.speed, (", " + c.why) if c != null and c.why != "" else ""]
	return out


## Um veículo solto da malha das ruas: do trânsito, depois de uma batida, ou um dos estacionados que alguém tirou do lugar.
func _name_of(v: Vehicle) -> String:
	for c in Traffic.current.cars:
		if c.body.awake == v:
			return "%s do trânsito, solto há %.0f s, batida de %.1f m/s, calmo há %.0f s%s" % [v.kind, c.loose_t, c.hit, c.calm_t,
				", com alguém cuidando" if c.tended else ""]
	return "%s que não é do trânsito, em %s" % [v.kind, v.global_position]


func _ahead(dist: float) -> Vector3:
	var run := 0.0
	for k in range(_i, path.size() - 1):
		run += path[k].distance_to(path[k + 1])
		if run >= dist:
			return path[k + 1] + _right(k + 1) * _shift
	return path[path.size() - 1] + _right(path.size() - 1) * _shift


func _right(k: int) -> Vector3:
	var a := mini(k, path.size() - 2)
	var d := (path[a + 1] - path[a]).normalized()
	return Vector3(-d.z, 0.0, d.x)


## Quem está no caminho: atrás de quem anda, acompanha; de quem está parado, procura por onde passar.
func _look(car: Vehicle) -> void:
	var near := RoadMover.near(car.global_position, 34.0)
	near.erase(car.mover)
	var far := 9.0 + car.speed * 1.6 + car.speed * car.speed / 9.0
	var hit := _first(near, car, _shift_to, far)
	_shut = false
	if hit.is_empty() and _shift_to != 0.0 and _first(near, car, 0.0, PASS, true).is_empty():
		_shift_to = 0.0
	if hit.is_empty():
		_free = PASSING if _shift_to != 0.0 else INF
		_slip(near, car, far)
		return
	var top := INF
	if hit.who == null or absf((hit.who as RoadMover).speed) < 1.0 and not (_is_waiting(hit.who, car) and _queue_t < patience):
		# por onde dá para ir mais longe, com o menor desvio
		var reach := maxf(PASS, float(hit.at) + 7.0)
		for i in int(SIDE_MOST / SIDE_STEP) * 2 + 1:
			var side := SIDE_STEP * ceilf(i * 0.5) * (1.0 if i % 2 == 0 else -1.0)
			var way := _first(near, car, side, reach)
			if way.is_empty():
				_shift_to = side
				_free = PASSING
				_slip(near, car, far)
				return
			if float(way.at) > float(hit.at) + 4.0:
				_shift_to = side
				hit = way
				top = PASSING
		_shut = float(hit.at) < (NOSE if _queue_t > patience else 1.5)
	var m: RoadMover = hit.who
	var along := maxf(m.velocity().dot(-car.global_transform.basis.z), 0.0) if m != null else 0.0
	_free = minf(along + sqrt(maxf(float(hit.at) - NOSE, 0.0) * 5.0), maxf(top, along))


## Parado na frente dele, no mesmo rumo, mas só até o sinal abrir ou a fila andar? Quem encostou para a sirene, não: abriu
## caminho para ele passar.
func _is_waiting(m: RoadMover, car: Vehicle) -> bool:
	var c := m.owner as TrafficCar
	return c != null and c.why != "sirene" and (c.trip == null or not c.trip.blocks and not c.trip.is_docked()) and m.fwd.dot(-car.global_transform.basis.z) > 0.5


## Até que velocidade dá para ir sem pegar quem está a pé na frente (m/s).
func _for_people(car: Vehicle) -> float:
	var out := INF
	for w in (Traffic.current.walkers if Traffic.current != null else []):
		if not is_instance_valid(w.who) or w.who == driving.player:
			continue
		var at := car.mover.local(w.who.global_position)
		var gap := at.y - car.mover.half.y
		if gap > -0.5 and gap < 4.0 + car.speed * 2.2 and absf(at.x - car.mover.bend(at.y)) < car.mover.half.x + 0.9:
			out = minf(out, sqrt(maxf(gap - 2.0, 0.0) * 9.0))
	# ao cruzar a calçada (portão, oficina), quem está no caminho não está na pista
	var way := path.slice(_i, _i + 10)
	for n: NPC in driving.police.crowd.people_near(car.global_position, car.mover.half.y + 4.0 + car.speed * 2.2):
		var at := n.global_position
		if n.seating == null and Array(way).any(func(p: Vector3) -> bool: return _flat(p - at) < car.mover.half.x + 0.6):
			out = minf(out, maxf(sqrt(maxf(_flat(at - car.global_position) - car.mover.half.y - 2.0, 0.0) * 9.0), STEP_ASIDE))
	return out


## Ainda não chegou ao lado por onde vai passar: devagar o bastante para chegar antes do obstáculo.
func _slip(near: Array[RoadMover], car: Vehicle, far: float) -> void:
	if absf(_shift_to - _shift) < 0.25:
		return
	var hit := _first(near, car, _shift, far)
	if not hit.is_empty():
		_free = minf(_free, maxf(1.4, (float(hit.at) - 1.0) * 0.7))


## O primeiro obstáculo do caminho, desviado `side` metros, até `far` metros à frente do para-choque: {who, at}, com
## `who` nulo para o que não anda (estacionado, poste, fora do asfalto). Vazio: livre.
func _first(near: Array[RoadMover], car: Vehicle, side: float, far: float, beside: bool = false) -> Dictionary:
	var layout: CityLayout = WorldRegistry.layout
	var body := car.mover.half.x + _room
	var run := -car.mover.half.y
	# `beside`: também o que ainda está ao lado da traseira
	for k in range(maxi(_i - 3, 0) if beside else _i, path.size() - 1):
		var d := path[k + 1] - path[k]
		run += d.length() if k >= _i else 0.0
		if run > far:
			break
		var p := path[k + 1] + _right(k + 1) * side
		var when := maxf(run, 0.0) / maxf(car.speed, 4.0)
		for m in near:
			# quem cruza o caminho: onde vai estar quando a viatura chegar lá
			var ahead := m.velocity() * when if absf(m.speed) > 1.5 and absf(m.fwd.dot(d.normalized())) < 0.6 else Vector3.ZERO
			if m.covers(p - ahead, body):
				return {"who": m, "at": maxf(run, 0.0)}
		if side == 0.0:
			continue
		if not layout.is_road(p):
			return {"who": null, "at": maxf(run, 0.0)}
		if k % 2 == 0 and d.length() > 0.1 and not _hits(car, p, d.normalized()).is_empty():
			return {"who": null, "at": run + car.mover.half.y}        # aqui `p` é o meio da viatura, não o para-choque
	return {}


## Em que a viatura encostaria se estivesse em `p`, virada para `dir` (até `most` coisas).
func _hits(car: Vehicle, p: Vector3, dir: Vector3, most: int = 1) -> Array[Dictionary]:
	if _probe.shape == null:
		var box := BoxShape3D.new()
		_probe.shape = box
		_probe.collision_mask = Vehicle.MASK
	_probe.exclude = [car.get_rid()] + _beside        # o mesmo robô troca de veículo
	(_probe.shape as BoxShape3D).size = Vector3(car.dims.x + _room * 2.0, 0.7, car.dims.z)
	_probe.transform = Transform3D(Basis(Vector3.UP, CityLayout.yaw_from_dir(dir)), Vector3(p.x, 0.85, p.z))
	return car.get_world_3d().direct_space_state.intersect_shape(_probe, most)


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()
