class_name Traffic
extends Node3D
## O trânsito em volta do jogador: quantos carros há e por onde entram e somem, quem está em cada faixa, de
## quem é a vez nos cruzamentos e o que os motoristas precisam saber do que não é do trânsito (gente na pista,
## viaturas, sirenes, carros batidos). Cada motorista é um TrafficCar; quem desenha é a Fleet.
##
## Cruzamento: a conversão é reservada antes da linha de retenção (`claim`) e só por quem não cruza o caminho
## de outra reserva. Com sinal, só no verde; sem sinal, passa quem chegou antes. A exceção é quem tem uma sirene
## atrás e nenhum lugar para encostar: para, olha e avança, e quem vem pela outra rua o deixa sair.

signal struck(car: TrafficCar, by: Vehicle, strength: float)
signal toppled(car: TrafficCar, by: Vehicle)     # uma moto foi ao chão (`by`: o que a atingiu; nulo se não foi um veículo)

const Lane := RoadNetwork.Lane
const Turn := RoadNetwork.Turn
const DATA := "res://data/world/transito.json"

const THINK := 6                         # cada motorista pensa uma vez a cada tantos passos de física
const LOOK := 0.1                        # de quanto em quanto tempo se olha quem está na pista (s)
const TICK := 0.5                        # e se completa a lotação
const NEAR_SPAWN := 70.0                 # não surge mais perto que isto, nem escondido
const FAR_SPAWN := 235.0
const OPEN_SPAWN := 265.0                # à vista, só tão longe que mal se percebe
const GONE := 300.0
const AVENUE_WEIGHT := 2.6               # as avenidas levam mais carros por metro
const SIGHT := 320.0
const LANES_EVERY := 25.0                # refaz a lista de faixas em volta quando o centro anda isto
const WARM := 1.5                        # depois de um corte de imagem, pode surgir em qualquer lugar (s)
const MEDIAN := 2.3                      # meia largura do canteiro das avenidas largas
const LIMP_AWAY := 70.0                  # amassado, longe e fora da vista: volta a ser um carro comum da frota
const JAM := Vector2(40.0, 40.0)         # preso há tantos segundos, a mais de tantos metros e fora da vista: some
const LAST_ONE := 4.2                    # quem está na calçada conta com o último carro a cruzar até este tempo antes (s)
const NOBODY := 4.5                      # quem avança o sinal só vai se ninguém chegar nestes segundos
const SHORT_LINK := 25.0                 # quarteirão tão curto que quem vem pelo anterior já conta como chegando (m)
const WRECK := 25.0                      # com menos que isto de estado, não anda mais (Vehicle.condition)

static var current: Traffic


## O que está reservado num cruzamento e quem espera a vez.
class Box:
	var claims: Dictionary = {}           # TrafficCar → conversão reservada
	var queue: Array[TrafficCar] = []


## Alguém a pé na pista, ou a um passo dela.
class Walker:
	var who: Node3D
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var seen := 0.0


var layout: CityLayout
var net: RoadNetwork
var fleet: Fleet
var crowd: Crowd
var clock: TimeOfDay
var plan := SignalPlan.new()
var crosswalks: Crosswalks
var lights: TrafficLights
var buses: BusService                    # as linhas de ônibus
var sound := TrafficSound.new()
var cars: Array[TrafficCar] = []
var others: Array[RoadMover] = []        # veículos de fora do trânsito, por perto
var sirens: Array[RoadMover] = []
var walkers: Array[Walker] = []
var asking: Dictionary = {}              # id da faixa → quem, preso na do lado, pede para entrar nela (TrafficCar.asks)
var rng := RandomNumberGenerator.new()
var now := 0.0
var dark := false                        # hora de acender os faróis
var enabled := true
var closed: Array[Rect2] = []            # áreas onde ninguém entra (cena de missão, confronto)
var stats := {"surgiram": 0, "sumiram": 0, "batidas": 0}

var _on: Array[Array] = []               # por faixa: os carros nela, do mais atrás ao mais à frente
var _boxes: Array[Box] = []
var _known: Dictionary = {}              # id de quem está a pé → Walker
var _blocked: Dictionary = {}            # id da faixa → até quando evitá-la
var _data: Dictionary = {}
var _tick := 0
var _look_t := 0.0
var _fill_t := 0.0
var _warm := WARM
var _lanes: Array[Lane] = []             # faixas onde pode surgir alguém, em volta do centro
var _weights := PackedFloat32Array()
var _lanes_at := Vector3.INF


# ------------------------------------------------------------------ montagem

func setup(l: CityLayout, f: Fleet, c: Crowd, tod: TimeOfDay) -> void:
	name = "Transito"
	layout = l
	net = l.streets
	fleet = f
	crowd = c
	clock = tod
	rng.seed = l.seed_value + 4242
	crosswalks = Crosswalks.build(l)
	lights = TrafficLights.new()
	add_child(lights)
	lights.setup(l, plan)
	add_child(sound)
	sound.setup(self)
	_data = Util.load_json(DATA)
	for i in net.lanes.size():
		_on.append([])
	for i in net.junctions.size():
		_boxes.append(Box.new())
	buses = BusService.new(self)
	EventBus.player_teleported.connect(func(_p: Vector3) -> void: restart())
	fleet.crowded_out.connect(_on_crowded_out)


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null
	for c in cars:
		c.mover.hide()


## Tira todo mundo e enche de novo em volta do jogador (teletransporte, novo jogo).
func restart() -> void:
	for i in range(cars.size() - 1, -1, -1):
		drop(cars[i])
	_known.clear()
	walkers.clear()
	asking.clear()
	_blocked.clear()
	_warm = WARM
	_lanes_at = Vector3.INF
	_look()                                   # o que está parado em volta mudou junto


# ------------------------------------------------------------------ ciclo

func _physics_process(delta: float) -> void:
	var hour := clock.hour if clock != null else 12.0
	advance(delta, hour)


## Um passo do trânsito (o teste chama direto, para simular minutos em segundos).
func advance(delta: float, hour: float) -> void:
	now += delta
	_tick += 1
	plan.tick(delta, hour)
	dark = TimeOfDay.night > 0.3 or Weather.ground_wet > 0.55
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = LOOK
		_look()
	_fill_t -= delta
	if _fill_t <= 0.0 or _warm > 0.0:
		_fill_t = TICK
		buses.show(_warm > 0.0)
		_clear_ways()
		_fill(_warm > 0.0)
	_warm = maxf(0.0, _warm - delta)
	for i in range(cars.size() - 1, -1, -1):
		var c := cars[i]
		if c.trip != null:
			c.trip.step(delta)
		if c.body.awake != null and not (c.limping and c.body.awake.is_parked()):
			_watch_loose(c, delta)
			continue
		if (_tick + c.number) % THINK == 0:
			_free_boxes(c)
			c.think(THINK * delta)
			if not _reconsider(c):
				continue
			if c.limping and not c.real and c.position().distance_to(center()) > LIMP_AWAY and not sees(c):
				_heal(c)
		c.step(delta)
		if c.lane.edge == 1 and c.s > c.lane.length - 1.0:
			drop(c)
	buses.tick(delta, hour)


## Quem está preso há muito tempo tenta outro caminho; fora da vista, some (e devolve falso).
func _reconsider(c: TrafficCar) -> bool:
	if c.waiting < 6.0:
		return true
	if (c.held_by is Vehicle or c.faces_blocker()) and c.waiting > 8.0:
		_blocked[c.lane.id] = now + 20.0
	if not c.has_right() and c.why == "vez" and c.waiting > 9.0 and fmod(c.waiting, 6.0) < THINK * 0.02 \
			and not _signed_red(c):
		c.route.clear()
		extend(c)
	if c.waiting > JAM.x and not _signed_red(c) and not is_needed(c) and c.position().distance_to(center()) > JAM.y and not sees(c):
		drop(c)
		return false
	return true


# ------------------------------------------------------------------ batidas

## Solto na física: sai das faixas e vira obstáculo para os outros. Se ninguém bateu nele, volta logo a andar;
## se bateram, para, liga o alerta e só segue quando a polícia terminar com ele, ou por conta própria.
func _watch_loose(c: TrafficCar, delta: float) -> void:
	var v := c.body.awake
	if not c.loose:
		c.loose = true
		c.loose_t = 0.0
		c.calm_t = 0.0
		c.was_still = c.v < 0.6
		_off_lanes(c)
		c.mover.hide()
		v.led = false
		v.headlights = dark
		if not c.limping:
			v.crashed.connect(_on_crashed.bind(c))
		c.limping = false
		if not v.is_down():
			v.set_engine(true)
			horn(c)
		if c.bike:
			Motorist.warm(c.body.plate)        # pode cair daqui a pouco
	c.loose_t += delta
	c.follow_body()
	_check_down(c, null)
	c.waiting = c.waiting + delta if c.v < 0.3 else 0.0
	if v.condition <= WRECK and v.engine_on:
		v.set_engine(false)
	if c.trip != null and c.trip.wrestle(delta):
		return
	if c.hit <= 0.0:
		if c.loose_t > 0.5:
			rejoin(c, 0.9)
		return
	if not v.is_parked():
		return
	c.calm_t += delta
	if v.indicator != 2 and not c.down:
		v.indicator = 2
		v.refresh_lights()
	if c.tended:
		return
	var away := v.global_position.distance_to(center()) > LIMP_AWAY and not sees(c)
	if c.calm_t > 5.0 + c.patience and v.condition > WRECK and rejoin(c, 0.6):
		return
	if away and c.calm_t > 8.0:
		drop(c)


## A frota precisou do lugar deste carro na física: se já andava, volta a ser um carro comum; batido, some.
func _on_crowded_out(b: FleetCar) -> void:
	var c := b.owner as TrafficCar
	if c.limping:
		_heal(c)
	else:
		drop(c)


## Amassado que voltou a andar vira de novo um carro da frota (sem os amassados: só longe dos olhos).
func _heal(c: TrafficCar) -> void:
	fleet.resume(c.body)
	c.limping = false
	c.hit = 0.0
	c.settle()


func _on_crashed(strength: float, _point: Vector3, other: Node, c: TrafficCar) -> void:
	if not c.loose:
		return
	c.hit = maxf(c.hit, strength)
	stats.batidas += 1
	var by := other as Vehicle
	if not _check_down(c, by):
		by = _who_hit(c.body.awake, by)
		if by != null:
			struck.emit(c, by, strength)


## Quem bateu em `it`. O corpo em que ele encosta (`other`) pode ser outro, o carro com que já estava batido: vale quem
## chegou dirigindo.
func _who_hit(it: Vehicle, other: Vehicle) -> Vehicle:
	if other != null and other.blame() != null:
		return other
	for v: Vehicle in Vehicle.loose:
		if v != it and v.blame() != null and Fleet.touching(v.footprint(), v.footprint_half(), it.footprint(), it.footprint_half(), 1.0):
			return v
	return other


## Está caída? Se acabou de cair, avisa. O boneco da malha some da moto: quem ia nela agora é uma pessoa no chão.
func _check_down(c: TrafficCar, by: Vehicle) -> bool:
	var v := c.body.awake
	if v.is_down() == c.down:
		return c.down
	c.down = not c.down
	if c.down:
		c.hit = maxf(c.hit, 1.0)
		toppled.emit(c, _who_hit(v, by))
		v.manned = false
		v.indicator = 0
		v.refresh_lights()
	return c.down


## Há outro veículo solto encostado, ou chegando? Com os dois parados, só conta quem está mesmo por cima dele: a viatura
## colada na traseira, esperando o sinal, não pode segurar quem está na frente.
func _crowded(v: Vehicle, gap: float) -> bool:
	for o: Vehicle in Vehicle.loose:
		if o == v or not is_instance_valid(o) or o.global_position.distance_to(v.global_position) > 16.0:
			continue
		var toward := o.linear_velocity - v.linear_velocity
		var still := toward.length() < 0.5
		for t: float in [0.0, 0.35, 0.7]:
			if Fleet.touching(o.global_transform.translated(toward * t), o.dims * 0.5, v.global_transform, v.dims * 0.5, -0.05 if still else gap):
				return true
	return false


## Retoma a faixa mais perto, se estiver virado para ela e houver lugar (`room`: metros livres em volta). Amassado,
## continua sendo o mesmo carro.
func rejoin(c: TrafficCar, room: float) -> bool:
	var v := c.body.awake
	if v.is_down() or _crowded(v, room):
		return false
	var xf := v.global_transform.orthonormalized()
	var fwd := Vector3(-xf.basis.z.x, 0.0, -xf.basis.z.z).normalized()
	var best: Lane = null
	var score := INF
	for l: Lane in net.lanes_near(xf.origin, 6.0) + net.turns_at(xf.origin):
		if not l.open and not l.blind or l.junction == null and not _fits_street(l, c):
			continue
		var at := net.project(l, xf.origin)
		if at < 1.0 and l.junction == null or at > l.length - 0.5:
			continue
		var gap := RoadNetwork.flat_gap(l.at(at), xf.origin)
		var turn := absf(fwd.angle_to(l.heading(at)))
		if gap < 3.4 and turn < 1.0 and absf(l.at(at).y - xf.origin.y) < RoadMover.STOREY and gap + turn * 3.0 < score:
			score = gap + turn * 3.0
			best = l
	if best == null:
		return false
	var s := net.project(best, xf.origin)
	for o: TrafficCar in _on[best.id]:
		if absf(o.s - s) < o.half.y + c.half.y + 1.0:
			return false
	var dir := best.heading(s)
	c.lane = best
	c.prev = best.prev[0] if best.junction != null else null
	c.s = s
	c.side = (xf.origin - best.at(s)).dot(Vector3(-dir.z, 0.0, dir.x))
	c.tail = c.side
	c.side_v = 0.0
	c.yaw_off = angle_difference(CityLayout.yaw_from_dir(dir), CityLayout.yaw_from_dir(fwd))
	c.astray = not c.is_inside() or absf(c.yaw_off) > 0.15
	c.v = maxf(v.speed, 0.0)
	c.a = 0.0
	c.route.clear()
	_join(c, best)
	extend(c)
	if best.junction != null:
		_boxes[best.junction.id].claims[c] = best
		c.claims.append(best)
	c.loose = false
	c.waiting = 0.0
	c.limping = c.hit > 0.0 or c.real
	v.indicator = 0
	if c.limping:
		v.park()
		v.led = true
	else:
		fleet.resume(c.body)
	c.settle()
	c.mover.show()
	return true


## Tiro ou coisa pior perto dali: quem está de frente para, quem já passou acelera.
func scare(at: Vector3, radius: float) -> void:
	for c in cars:
		if c.position().distance_to(at) < radius:
			c.alarm = rng.randf_range(7.0, 14.0)
			c.alarm_at = at


func _signed_red(c: TrafficCar) -> bool:
	var t := c.next_turn()
	return t != null and t.junction.lights and not plan.asleep and plan.aspect(t.junction, t.group) != SignalPlan.Aspect.GREEN


# ------------------------------------------------------------------ quem está em cada faixa

func on_lane(l: Lane) -> Array:
	return _on[l.id]


func _join(c: TrafficCar, l: Lane) -> void:
	var list := _on[l.id]
	var i := 0
	while i < list.size() and (list[i] as TrafficCar).s < c.s:
		i += 1
	list.insert(i, c)


## Leva um carro parado para outro ponto da faixa em que está (uma cena que já começa com ele ali).
func shift(c: TrafficCar, s: float) -> void:
	_on[c.lane.id].erase(c)
	c.s = s
	_join(c, c.lane)


## Lugar do carro na fila da faixa. Quem passou por um ônibus encostado no ponto troca de lugar com ele.
func place_in(l: Lane, c: TrafficCar) -> int:
	var list := _on[l.id]
	var i := list.find(c)
	while i >= 0 and i < list.size() - 1 and (list[i + 1] as TrafficCar).s < c.s:
		list[i] = list[i + 1]
		i += 1
		list[i] = c
	return i


## Passou do fim da faixa: entra na próxima do caminho.
func next_lane(c: TrafficCar) -> void:
	_on[c.lane.id].erase(c)
	if c.also != null:
		left_lane(c)
	c.prev = c.lane
	c.s -= c.lane.length
	c.lane = c.route.pop_front()
	_join(c, c.lane)
	extend(c)


## Muda para a faixa ao lado (as duas começam e acabam juntas). Ocupa as duas até sair da antiga.
func switch_lane(c: TrafficCar, to: Lane) -> void:
	c.also = c.lane
	c.prev = null
	c.lane = to
	_join(c, to)
	c.route.clear()
	extend(c)


## Invade a faixa ao lado sem mudar para ela: quem vem atrás, nas duas, conta com ele.
func straddle(c: TrafficCar, l: Lane) -> void:
	c.also = l
	_join(c, l)


## Entre duas faixas, passa a seguir a outra (e desiste da conversão que já tinha reservado).
func swap_lanes(c: TrafficCar) -> void:
	for i in range(c.claims.size() - 1, -1, -1):
		if c.route.has(c.claims[i]):
			_unclaim(c, c.claims[i])
	var was := c.lane
	c.lane = c.also
	c.also = was
	c.prev = null
	c.route.clear()
	extend(c)


func left_lane(c: TrafficCar) -> void:
	_on[c.also.id].erase(c)
	c.also = null


# ------------------------------------------------------------------ caminhos

## Esta conversão serve para este carro?
func _may_take(t: Lane, c: TrafficCar) -> bool:
	var to := t.next[0]
	if to.blind:
		return c.trip != null and c.trip.may_use(to)
	return t.open and to.open and _fits_street(to, c) and (not is_closed(to) or c.is_urgent())


## Ônibus só anda em avenida, a não ser nas ruas por onde passa a linha dele.
func _fits_street(l: Lane, c: TrafficCar) -> bool:
	return not c.long or l.count > 1 or c.trip != null and c.trip.may_use(l)


## Há saída no fim desta faixa?
func leads_on(l: Lane, c: TrafficCar) -> bool:
	if l.edge == 1:
		return true
	for t in l.next:
		if _may_take(t, c):
			return true
	return false


## Alguém no cruzamento vai sair por `l`?
func is_coming_into(l: Lane) -> bool:
	return l.prev.any(func(t: Lane) -> bool: return not on_lane(t).is_empty())


func is_closed(l: Lane) -> bool:
	for r in closed:
		if r.has_point(Vector2(l.pts[0].x, l.pts[0].z)) or r.has_point(Vector2(l.pts[1].x, l.pts[1].z)) \
				or r.has_point(Vector2((l.pts[0].x + l.pts[1].x) * 0.5, (l.pts[0].z + l.pts[1].z) * 0.5)):
			return true
	return false


## Escolhe por onde seguir até ter algumas faixas pela frente.
func extend(c: TrafficCar) -> void:
	var last := c.lane if c.route.is_empty() else c.route[c.route.size() - 1]
	var ahead := 0
	for l in c.route:
		ahead += int(l.junction == null)
	while ahead < TrafficCar.PLAN:
		if last.junction != null:
			last = last.next[0]
			c.route.append(last)
			ahead += 1
			continue
		var t := _pick_turn(last, c)
		if t == null:
			return
		c.route.append(t)
		last = t


## Sirene atrás, sem lugar para encostar: refaz o caminho para sair da frente na próxima esquina.
func turn_off(c: TrafficCar) -> void:
	if c.has_right() or c.trip != null:
		return
	c.route.clear()
	extend(c)


func _pick_turn(l: Lane, c: TrafficCar) -> Lane:
	var way := c.trip.turn_at(l) if c.trip != null else null
	if way != null and _may_take(way, c) and (c.is_urgent() or float(_blocked.get(way.next[0].id, 0.0)) <= now):
		return way
	var ways: Array[Lane] = []
	var weights := PackedFloat32Array()
	for t in l.next:
		if not _may_take(t, c) or c.trip != null and c.trip.stays and not t.next[0].goes_on:
			continue
		var w: float = [1.0, 3.0, 1.1, 0.25][t.turn + 1]
		if c.hurry:
			w = (0.6 if t.turn == Turn.STRAIGHT else 1.0) * (3.0 if t.next[0].count > 1 else 1.0)
		if float(_blocked.get(t.next[0].id, 0.0)) > now:
			w *= 0.02
		if not leads_on(t.next[0], c) and t.next[0].left == null and t.next[0].right == null:
			w *= 0.01
		ways.append(t)
		weights.append(w)
	if ways.is_empty():
		return way if way != null and _may_take(way, c) else null
	return ways[rng.rand_weighted(weights)]


# ------------------------------------------------------------------ cruzamentos

## Reserva a conversão `t`, cuja linha de retenção está a `d` metros. Verdadeiro se já é a vez deste carro.
func claim(c: TrafficCar, t: Lane, d: float) -> bool:
	var j := t.junction
	var box := _boxes[j.id]
	var signed := j.lights and not plan.asleep
	var urgent := c.is_urgent()
	# uma sirene vem pela outra rua: quem ainda pode parar, para, mesmo no verde e já com a vez
	var yields := d > 0.2 and not sirens.is_empty() and _siren_due(c, j) and c.can_stop(d, 4.5)
	if c.claims.has(t):
		if not yields and (not signed or c.runs_light() or urgent or plan.aspect(j, t.group) == SignalPlan.Aspect.GREEN or d < 0.2 or not c.can_stop(d, 3.0)):
			return true
		_unclaim(c, t)                        # ou demorou demais e o sinal fechou
	if yields:
		return false
	if signed and not urgent:
		match plan.aspect(j, t.group):
			SignalPlan.Aspect.RED:
				if not c.is_pushed():
					if not _sneaks_by(c, t, box):
						return false
					c.ran_light = now
			SignalPlan.Aspect.YELLOW:
				if c.can_stop(d):
					return false
			SignalPlan.Aspect.GREEN:
				if c.v < 1.0 and plan.since(j, t.group) < (c.react if c.corridor == null else Corridor.REACT) + 0.4:
					return false
	if not box.queue.has(c):
		box.queue.append(c)
	if (plan.asleep if j.lights else j.stop_sign) and t.group == 1 and not urgent and (c.line_t < 0.5 or _avenue_coming(t)) and c.line_t < 15.0:
		return false                          # sinal piscando ou placa de pare: quem vem da rua para e espera a avenida
	if not urgent and not _room_beyond(c, t, box):
		return false
	for o: TrafficCar in box.claims:
		if o != c and _clash(c, t, o, box.claims[o]) and not (urgent and _went_through(o, box.claims[o], t)):
			return false
	for o in box.queue:
		if o == c or urgent:
			break
		var way := o.next_turn()
		var pushed := (o.is_pushed() or o.is_urgent()) and c.can_stop(d, 4.0)
		if way == null or way.junction != j or signed and not pushed and plan.aspect(j, way.group) != SignalPlan.Aspect.GREEN:
			continue                          # o sinal fechou para ele: não segura quem está no verde
		# chegou antes, ou tem uma sirene (nele ou atrás). Indo os dois para a mesma faixa, a vez é dele mesmo sem caber
		# ainda: senão um ônibus nunca entra, porque os carros menores cabem antes
		if (pushed or o.line_t > (10.0 if signed else 0.3)) and _clash(c, t, o, way) \
				and (o.is_urgent() or way.next[0] == t.next[0] or _room_beyond(o, way, box)):
			return false
	box.queue.erase(c)
	box.claims[c] = t
	c.claims.append(t)
	return true


## Tem quem avance o sinal fechado quando não vem ninguém: nem carro, nem gente a pé.
func _sneaks_by(c: TrafficCar, t: Lane, box: Box) -> bool:
	if c.habit != Motorist.Habit.RED_LIGHT or c.trip != null or not box.claims.is_empty():
		return false
	for l in t.junction.into:
		if l == c.lane or l.group == t.group:
			continue
		for o: TrafficCar in _on[l.id]:
			if o.to_line() < maxf(o.v, 4.0) * NOBODY:
				return false
	for m in others:
		if absf(m.speed) > 1.0 and m.pos.distance_to(t.junction.center) < absf(m.speed) * NOBODY + 8.0 and absf(m.fwd.dot(c.forward())) < 0.6:
			return false
	return not walkers.any(func(w: Walker) -> bool: return w.pos.distance_to(t.junction.center) < 16.0)


## Quem vai por esta conversão tem a preferência agora?
func is_clear_way(t: Lane) -> bool:
	if not t.junction.lights:
		return t.junction.stop_sign and t.group == 0
	return t.group == 0 if plan.asleep else plan.aspect(t.junction, t.group) == SignalPlan.Aspect.GREEN


## Já atravessou e só a traseira ficou no cruzamento, na mesma rua para onde vai `t`: quem tem pressa o contorna.
func _went_through(o: TrafficCar, by: Lane, t: Lane) -> bool:
	var to := t.next[0]
	return o.prev == by and o.lane.junction == null and (o.lane == to or o.lane == to.left or o.lane == to.right)


## Os dois não podem fazer estas conversões ao mesmo tempo?
func _clash(c: TrafficCar, t: Lane, o: TrafficCar, other: Lane) -> bool:
	return t.conflicts.has(other) or (c.long or o.long) and t.tight.has(other)


## Uma sirene chega a este cruzamento por outra rua, ou já espera na linha para atravessar?
func _siren_due(c: TrafficCar, j: RoadNetwork.Junction) -> bool:
	for m in sirens:
		var on_lane := m.owner as TrafficCar
		if on_lane != null and on_lane != c and on_lane.why == "vez" and on_lane.lane.to == j and _clash(c, c.next_turn(), on_lane, on_lane.next_turn()):
			return true
		if not m.on_level(j.center):
			continue
		var to := Vector3(j.center.x, 0.0, j.center.z) - Vector3(m.pos.x, 0.0, m.pos.z)
		var ahead := to.dot(m.fwd)
		if m.speed > 3.0 and ahead > -6.0 and ahead < 16.0 + m.speed * 3.0 and absf(to.dot(m.right)) < 10.0 and absf(m.fwd.dot(c.forward())) < 0.6:
			return true
	return false


func _unclaim(c: TrafficCar, t: Lane) -> void:
	var box := _boxes[t.junction.id]
	if box.claims.get(c) == t:
		box.claims.erase(c)
	box.queue.erase(c)
	c.claims.erase(t)


## Solta os cruzamentos de que a traseira já saiu, e o que reservou mas não consegue alcançar.
func _free_boxes(c: TrafficCar) -> void:
	for i in range(c.claims.size() - 1, -1, -1):
		var t := c.claims[i]
		if t == c.lane or c.route.has(t):
			if t != c.lane and (c.waiting > 2.5 and c.to_line() > 1.5 or c.gives_way()):
				_unclaim(c, t)
		elif c.lane.junction != null or c.s > c.half.y + 0.5:
			_unclaim(c, t)


## Cabe do outro lado? Ninguém para no meio do cruzamento.
func _room_beyond(c: TrafficCar, t: Lane, box: Box) -> bool:
	var need := c.half.y * 2.0 + 2.0
	for o: TrafficCar in box.claims:
		if o != c and (box.claims[o] as Lane).next[0] == t.next[0]:
			need += o.half.y * 2.0 + 2.0
	var list := _on[t.next[0].id]
	if list.is_empty():
		return true
	var first: TrafficCar = list[0]
	return first.s - first.half.y + (first.v * 1.6 if first.a > -1.0 else 0.0) > need


## Alguém da avenida chega a este cruzamento nos próximos segundos?
func _avenue_coming(t: Lane) -> bool:
	return t.junction.into.any(func(l: Lane) -> bool: return l.group == 0 and _is_coming(l, 0.0))


## Vem alguém por esta faixa, que acaba a `beyond` metros dali? Num quarteirão curto e vazio, olha também o anterior.
func _is_coming(l: Lane, beyond: float) -> bool:
	var list := _on[l.id]
	if not list.is_empty():
		var c: TrafficCar = list[list.size() - 1]
		return c.v > 2.0 and (c.to_line() + beyond) / c.v < 3.6
	return l.length + beyond < SHORT_LINK and l.prev.any(func(p: Lane) -> bool: return _is_coming(p, beyond + l.length))


# ------------------------------------------------------------------ pedestres

func obeys_signal(w: Crosswalks.Walk) -> bool:
	return w.junction != null and w.junction.lights and not plan.asleep


## Quem está na calçada pode atravessar agora? `pace`: a que velocidade; `waited`: há quanto tempo espera.
func may_cross(w: Crosswalks.Walk, who: Node3D, pace: float, waited: float) -> bool:
	w.asking[who.get_instance_id()] = now
	var need := w.length / pace
	if obeys_signal(w):
		return plan.red_left(w.junction, w.group) > need * 0.92 and not _coming(w, 1.6, who)
	# sem sinal, quem espera demais aceita uma brecha menor
	return not _coming(w, need * (1.0 if waited < 20.0 else 0.65) + 0.6, who)


## Algum carro passa por esta faixa nos próximos `seconds`?
func _coming(w: Crosswalks.Walk, seconds: float, who: Node3D) -> bool:
	for i in w.lanes.size():
		var l := w.lanes[i]
		var span := w.spans[i]
		# o sinal acabou de fechar e alguém ainda atravessa o cruzamento: espera ele sair, mesmo que esteja longe
		var ahead := maxf(seconds, LAST_ONE) if l.junction != null and l.turn == Turn.STRAIGHT and obeys_signal(w) else seconds
		for c: TrafficCar in _on[l.id]:
			if _reaches(c, span.x - c.s, span.y - c.s, ahead, w):
				return true
		if l.junction == null:
			continue
		for up in l.prev:
			for c: TrafficCar in _on[up.id]:
				if c.next_turn() == l and (c.claims.has(l) or not obeys_signal(w)):
					var d := up.length - c.s
					if _reaches(c, d + span.x, d + span.y, ahead, w):
						return true
	var mid := Vector3(w.rect.get_center().x, 0.0, w.rect.get_center().y)
	for m in others:
		if absf(m.speed) < 1.0 or not m.on_level(mid):
			continue
		var at := m.local(mid) * signf(m.speed)
		var reach := absf(m.speed) * clampf(seconds, 1.5, 4.0) + m.half.y
		if at.y > -3.0 and at.y < reach and absf(at.x) < w.length * 0.5 + 2.0:
			return true
	for m in sirens:
		if absf(m.speed) > 1.0 and m.pos.distance_to(who.global_position) < 55.0 and m.local(mid).y > 0.0:
			return true                       # sirene chegando: espera passar
	return false


## Onde está o carro mais perto que vem para esta faixa (para onde olha quem espera), ou INF.
func nearest_coming(w: Crosswalks.Walk) -> Vector3:
	var best := 45.0
	var out := Vector3.INF
	for i in w.lanes.size():
		var l := w.lanes[i]
		for up: Lane in [l] + l.prev:
			for c: TrafficCar in _on[up.id]:
				var d := w.spans[i].x - c.s + (0.0 if up == l else up.length)
				if d > 0.0 and d < best:
					best = d
					out = c.position()
	return out


func _reaches(c: TrafficCar, enter: float, leave: float, seconds: float, w: Crosswalks.Walk) -> bool:
	if leave < -c.half.y - 0.3:
		return false                          # já passou
	var d := enter - c.half.y
	if d < 0.0:
		return true                           # está em cima dela
	if c.v < 0.4:
		return c.why == "" and d < 3.0 and c.a > 0.2
	if c.why == "travessia" and c._gave.has(w.id) and c.can_stop(d, 3.0):
		return false                          # vai dar passagem
	return d / c.v < seconds


# ------------------------------------------------------------------ o que está fora da malha

func center() -> Vector3:
	return crowd.focus() if crowd != null and WorldRegistry.player != null else Vector3.ZERO


func _look() -> void:
	var c := center()
	others.clear()
	sirens.clear()
	for m in RoadMover.all:
		if m.pos.distance_squared_to(c) > GONE * GONE:
			continue
		var on_lane := m.owner as TrafficCar
		if on_lane != null and on_lane.real and on_lane.is_urgent():
			sirens.append(m)
		if on_lane != null and not on_lane.astray:
			continue
		others.append(m)
		var car := m.owner as Vehicle
		if car != null and car.siren == Vehicle.Siren.SOUND and car.driver != null:
			sirens.append(m)
	walkers.clear()
	if crowd == null:
		return
	for n in crowd.people_near(c, 160.0):
		_note(n)
	for id: String in WorldRegistry.entities:
		var n := WorldRegistry.entities[id] as NPC
		if n != null and n.visible and n.seating == null:
			_note(n)
	var p := WorldRegistry.player as Player
	if p != null and p.ride == null:
		_note(p)
	for id: int in _known.keys():
		if now - (_known[id] as Walker).seen > 1.0:
			_known.erase(id)


## Guarda onde está e para onde vai quem pisa na pista, ou vai pisar no próximo segundo.
func _note(n: Node3D) -> void:
	var p := n.global_position
	var up := layout.way_at(p) != null             # no elevado ou no túnel: ali tudo é pista
	if not up and (p.y > 0.9 or p.y < -0.5):
		return
	var id := n.get_instance_id()
	var w: Walker = _known.get(id)
	if w == null:
		w = Walker.new()
		w.who = n
		w.pos = p
		_known[id] = w
	elif now > w.seen:
		var moved := (p - w.pos) / (now - w.seen)
		w.vel = moved if moved.length_squared() < 100.0 else Vector3.ZERO
		w.pos = p
	w.seen = now
	var soon := p + w.vel
	if up or p.y < 0.11 and layout.is_carriageway(p.x, p.z) or w.vel.length_squared() > 1.0 and layout.is_carriageway(soon.x, soon.z):
		walkers.append(w)


# ------------------------------------------------------------------ espaço dos lados

## Metros livres à esquerda e à direita do meio da faixa.
func room_of(l: Lane) -> Vector2:
	if l.junction != null:
		return Vector2(1.5, 1.5)
	var offs := RoadNetwork.lane_offsets(l.road)
	var side := (offs[1] - offs[0]) * 0.5 if offs.size() > 1 else 0.0
	var right := side if l.right != null else l.free_side
	var left := side
	if l.left == null:
		if l.count == 1:
			left = l.free_side
		elif l.road.has("avenue"):
			left = RoadNetwork.width_of(l.road) * 0.5 + offs[0]
		else:
			left = offs[0] - (MEDIAN if RoadNetwork.width_of(l.road) >= 20.0 else 0.15)
	return Vector2(left, right)


# ------------------------------------------------------------------ lotação

func target() -> int:
	if not enabled:
		return 0
	return roundi(float(Settings.profile.get("cars", 26)) * _by_hour(_data.movimento))


## O valor de agora numa lista de 24 horas.
func _by_hour(list: Array) -> float:
	var h := clock.hour if clock != null else 12.0
	var i := int(h) % 24
	return lerpf(float(list[i]), float(list[(i + 1) % 24]), h - floorf(h))


func _fill(warm: bool) -> void:
	var c := center()
	var want := target()
	for i in range(cars.size() - 1, -1, -1):
		var car := cars[i]
		if car.tended or is_needed(car):
			continue
		var d := car.position().distance_to(c)
		if d > GONE and (d > SIGHT or not sees(car)):
			drop(car)
		elif cars.size() > want + 3 and d > NEAR_SPAWN and not sees(car) and (car.trip == null or want == 0):
			drop(car)
	if cars.size() >= want:
		return
	_find_lanes(c)
	if _lanes.is_empty():
		return
	var tries := (want - cars.size()) * 6 if warm else 8
	while tries > 0 and cars.size() < want:
		tries -= 1
		var l := _lanes[rng.rand_weighted(_weights)]
		var at := rng.randf_range(3.0, maxf(l.length - 6.0, 4.0))
		if may_appear(l.at(at), l.heading(at), 0.0, warm):
			spawn(_pick_kind(l), l, at)


## Uma sirene presa numa fila que ninguém vê: quem tranca a rua some, em vez de atrasar o atendimento.
func _clear_ways() -> void:
	for c in cars.filter(func(o: TrafficCar) -> bool: return o.is_urgent() and o.waiting > 1.0 and o.why == "carro"):
		var o: TrafficCar = c.weaver.leader
		if o != null and cars.has(o) and not is_needed(o) and not o.tended and _is_hidden(o):
			drop(o)


## Pode surgir um carro aqui? Longe e fora da vista (`reach`: até onde vai de cada lado do meio dele); depois de um
## corte de imagem, em qualquer lugar que não seja em cima do jogador.
func may_appear(p: Vector3, dir: Vector3, reach: float, warm: bool) -> bool:
	var d := p.distance_to(center())
	if warm:
		return d > 16.0 + reach and d < FAR_SPAWN
	if d > OPEN_SPAWN + 20.0 or d < NEAR_SPAWN + reach:
		return false
	return d > OPEN_SPAWN or not _any_seen(p, dir, reach)


## Está num serviço que ainda não acabou: não some, mesmo longe.
func is_needed(c: TrafficCar) -> bool:
	return c.trip != null and c.trip.needed


func _find_lanes(c: Vector3) -> void:
	if _lanes_at.distance_to(c) < LANES_EVERY:
		return
	_lanes_at = c
	_lanes.clear()
	_weights.clear()
	for l in net.lanes_near(c, FAR_SPAWN + 30.0):
		if l.length < 12.0 or is_closed(l):
			continue
		_lanes.append(l)
		_weights.append(l.length * (AVENUE_WEIGHT if l.count > 1 else 1.0))


func _pick_kind(_l: Lane) -> String:
	var mix: Dictionary = _data.mistura.noite if dark else _data.mistura.dia
	var kinds: Array = mix.keys()
	var weights := PackedFloat32Array(mix.values())
	weights[kinds.find("moto")] *= _by_hour(_data.motos)
	return kinds[rng.rand_weighted(weights)]


## Põe um carro na faixa (`trip`: o que ele vai fazer, se tiver destino). Nulo se não houver espaço para ele ali.
func spawn(kind: String, l: Lane, at: float, trip: RoadTrip = null) -> TrafficCar:
	var c := TrafficCar.new(self, kind, rng.randf() * (1.0 if trip == null else 0.55))
	c.trip = trip
	if at < c.half.y or at > l.length - c.half.y:
		at = clampf(at, c.half.y, maxf(l.length - c.half.y - 0.5, c.half.y))
	for list: Array in [_on[l.id]] + l.next.map(func(t: Lane) -> Array: return _on[t.id]) + l.prev.map(func(t: Lane) -> Array: return _on[t.id]):
		for o: TrafficCar in list:
			if o.position().distance_to(l.at(at)) < o.half.y + c.half.y + 5.0 + maxf(o.v, l.speed) * 0.9:
				return null
	for m in others:
		if m.pos.distance_to(l.at(at)) < m.half.y + c.half.y + 8.0 + absf(m.speed):
			return null
	c.lane = l
	c.s = at
	c.v = minf(l.speed * 0.7, sqrt(2.0 * 2.0 * maxf(c.to_line(), 0.0)))
	var m := VehicleCatalog.model(kind)
	var paint := trip.paint() if trip != null else -1
	if paint < 0:
		paint = VehicleCatalog.paint_index(Color(String(m.color))) if m.has("color") else rng.randi() % VehicleCatalog.PAINTS.size()
	var plate := trip.plate() if trip != null else -1
	if plate < 0:
		plate = _free_plate()
	if trip == null and not c.long:
		c.take_habit(Motorist.habit_of(kind, paint, plate))
	c.body = fleet.add_moving(kind, paint, plate, Transform3D(Basis.IDENTITY, l.at(at)))
	c.body.owner = c
	stats.surgiram += 1
	c.number = stats.surgiram
	_join(c, l)
	if trip != null:
		trip.car = c                          # já escolhe por onde vai
	extend(c)
	cars.append(c)
	c.settle()
	if trip != null and trip.real:
		_make_real(c)
	c.mover.show()
	if trip != null:
		trip.enter_street(c)
	return c


## Uma placa que nenhum carro da rua tenha agora.
func _free_plate() -> int:
	var taken := {}
	for c in cars:
		taken[c.body.plate] = true
	var i := rng.randi() % VehicleCatalog.PLATES
	while taken.has(i) and taken.size() < VehicleCatalog.PLATES:
		i = (i + 1) % VehicleCatalog.PLATES
	return i


## Vira um Vehicle, levado pela faixa: com portas, giroflex e sirene.
func _make_real(c: TrafficCar) -> void:
	var v := fleet.embody(c.body)
	c.real = true
	if c.limping or c.loose:
		return                                 # já era: bateu, e está solto ou voltou a andar
	c.limping = true
	v.manned = true
	v.set_engine(true)
	v.headlights = dark
	v.crashed.connect(_on_crashed.bind(c))
	v.led = true
	c.settle()


## Dá o que fazer a um carro que já está na rua.
func assign(c: TrafficCar, trip: RoadTrip) -> void:
	c.trip = trip
	if trip.real:
		_make_real(c)
	trip.enter_street(c)


## O serviço acabou: vira um carro comum do trânsito.
func end_trip(c: TrafficCar) -> void:
	c.trip = null
	c.real = false
	c.weaver = null
	fleet.unpin(c.body)


## Tira o carro das faixas e solta tudo o que ele reservou.
func _off_lanes(c: TrafficCar) -> void:
	_on[c.lane.id].erase(c)
	if c.also != null:
		_on[c.also.id].erase(c)
		c.also = null
	for b in _boxes:
		b.claims.erase(c)
		b.queue.erase(c)
	c.claims.clear()
	c.asks = null
	c.corridor = null


func drop(c: TrafficCar) -> void:
	if c.trip != null:
		c.trip.leave_street()
	cars.erase(c)
	_off_lanes(c)
	c.mover.hide()
	c.body.owner = null
	fleet.remove(c.body)
	stats.sumiram += 1


## Longe e fora da imagem, ou perto mas atrás de um prédio?
func _is_hidden(c: TrafficCar) -> bool:
	var d := c.position().distance_to(center())
	if d > NEAR_SPAWN:
		return not sees(c)
	var cam := get_viewport().get_camera_3d()
	return d > NEAR_SPAWN * 0.5 and cam != null and _is_covered(cam, c.position())


## Algum pedaço deste carro aparece na imagem agora?
func sees(c: TrafficCar) -> bool:
	return _any_seen(c.position(), c.forward(), c.half.y if c.long else 0.0)


func _any_seen(p: Vector3, dir: Vector3, reach: float) -> bool:
	return _seen(p) or reach > 0.0 and (_seen(p + dir * reach) or _seen(p - dir * reach))


## Está na imagem agora? (dentro do quadro e sem prédio na frente)
func _seen(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var at := p + Vector3(0, 1.0, 0)
	return cam.is_position_in_frustum(at) and cam.global_position.distance_to(at) < SIGHT and not _is_covered(cam, p)


## Há um prédio entre a câmera e o ponto?
func _is_covered(cam: Camera3D, p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, p + Vector3(0, 1.0, 0), 1)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# ------------------------------------------------------------------ sons

func horn(c: TrafficCar) -> void:
	if c.real and c.body.awake != null and c.body.awake.siren != Vehicle.Siren.OFF:
		AudioManager.play_sfx_3d("sirene_curta", c.position(), -4.0, 1.1, 60.0)      # pede passagem com um toque curto
		return
	AudioManager.play_sfx_3d("buzina", c.position() + Vector3(0, 0.8, 0), -6.0, rng.randf_range(0.9, 1.12) * (1.24 if c.bike else 1.0), 70.0)


## Os dois toques de quem passa de moto pelo corredor.
func tap(c: TrafficCar) -> void:
	AudioManager.play_sfx_3d("buzina_moto", c.position() + Vector3(0, 0.9, 0), -8.0, 0.94 + 0.03 * (c.number % 5), 45.0)


func summary() -> String:
	var v := 0.0
	var still := 0
	for c in cars:
		v += c.v
		still += int(c.v < 0.3)
	return "Trânsito: %d de %d carros · média %.0f km/h · %d parados" % [cars.size(), target(), v / maxf(cars.size(), 1.0) * 3.6, still]
