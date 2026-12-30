class_name SupportUnit
extends Node3D
## Viatura de apoio: atravessa o trânsito até a rua mais perto de quem chamou (ServiceTrip), um policial desce, recebe
## quem vai ser levado e ela vai embora. No morro, onde não entra carro, ela espera na boca da comunidade (a saída
## mais próxima pela rede de pedestres). Também serve de ambulância (kind "ambulancia"), com um socorrista que vai
## até o paciente (`attend`).

const GROUP := "apoio"                 # todas as viaturas em serviço (PoliceDirector.reset() as remove)

signal ready_to_receive()
signal handed_over(npc: NPC)
signal left()

enum Phase { WAITING, COMING, ON_SCENE, BOARDING, LEAVING }

const RECEIVE_RANGE := 5.0
const DELAY := 5.0
const UNSEEN := 90.0                   # a esta distância e fora da vista, quem está a pé chega na hora
const SEARCH := 130.0                  # ruas a até esta distância de quem chamou (m); se não houver, mais longe
const CHOICES := 8                     # quantas ruas em volta compara antes de escolher onde parar
const ENTRANCE := 10.0                 # quanto a caminhada pode ser maior que a reta: além disso nem compara (m)
const FAR_WALK := 14.0                 # além disso, a pé vai pela calçada em vez de reto
const REACH_STEP := 4.0                # de quanto em quanto procura, numa rua, onde já consegue chegar (m)
const LATE := 75.0                     # presa em algum lugar há tanto tempo (s): vem outra
const HURT := 12.0                     # bateu e não volta para a rua em tanto tempo (s)
const GONE_AT := 26.0                  # indo embora, já se afastou isto (m)...
const OUT_OF_SIGHT := 70.0             # ... e com gente no banco de trás, isto
const LINGER := 30.0                   # ... ou presa no trânsito por tanto tempo (s)
const SEATS := 2                       # quantos cabem atrás

var kind := "viatura"
var delay := DELAY                     # segundos entre o pedido e a viatura aparecer na rua
var attend: Variant = null             # NPC ou ponto até onde vai quem desce (senão, espera na calçada)
var walk: WalkGrid = null              # malha do lugar (um pátio murado): caminho a pé até a pessoa
var layout: CityLayout
var crowd: Crowd
var traffic: Traffic
var trip: ServiceTrip                  # a viagem dela pelas ruas
var phase := Phase.WAITING
var stop_point := Vector3.ZERO         # onde a viatura para (ou parou)
var street := ""
var officer: NPC
var officer_name := "Sd. Amaral"
var officer_gender := "m"
var _crew := 0                         # qual da lista (Motorist.crew_look): é a mesma pessoa que se vê ao volante
## () -> Dictionary {npc, prompt} da pessoa a entregar agora (vazio se não houver ninguém perto)
var delivery: Callable
signal delivery_requested()

var vehicle: Vehicle:
	get:
		return trip.vehicle() if trip != null else null

var _lane: RoadNetwork.Lane            # a rua e o lugar nela em que vai encostar
var _at := 0.0
var _pull := 0.0
var _meet := Vector3.ZERO
var _dir := Vector3.FORWARD
var _side := Vector3.RIGHT             # lado da calçada
var _timer := DELAY
var _tries := 0
var _t := 0.0                          # segundos nesta fase
var _hurt_t := 0.0
var _carried := false                  # leva alguém
var _passengers: Array[Dictionary] = []  # {npc, path, i, wait, seat}: quem está indo para a porta de trás
var _seated: Array[NPC] = []           # e quem já está no banco
var _walk_i := 0
var _officer_path := PackedVector3Array()
var _walk_t := 0.0                 # tempo que o policial ainda tem para chegar (depois, dá-se por chegado)


## Escolhe a rua e o ponto de parada perto de `near`. Devolve falso se não houver rua.
func request(p_layout: CityLayout, p_crowd: Crowd, near: Vector3, p_kind: String = "viatura") -> bool:
	name = "Apoio"
	add_to_group(GROUP)
	kind = p_kind
	_timer = delay
	layout = p_layout
	crowd = p_crowd
	traffic = Traffic.current
	var base := near
	# no morro, a referência é a saída para o asfalto
	if layout.ped != null and not layout.is_road(near):
		var n := layout.ped.nearest(near, 40.0)
		if n >= 0:
			var ex := layout.ped.exit_of(n)
			if float(ex[0]) >= 0.0:
				base = ex[1]
	if traffic == null or not _choose_stop(base):
		return false
	var list: Array = PoliceText.node("apoio/socorristas" if kind == "ambulancia" else "apoio/oficiais")
	_crew = randi() % list.size()
	officer_name = String(list[_crew].nome)
	officer_gender = String(list[_crew].genero)
	return true


# ------------------------------------------------------------------ onde parar

## Compara os lugares das ruas em volta e fica com o de menor caminhada. Em linha reta não serve: a rua mais
## próxima pode estar do outro lado do quarteirão, e a pessoa daria a volta inteira.
func _choose_stop(base: Vector3) -> bool:
	var size := VehicleCatalog.half_size(kind)
	var half := Vector2(size.x, size.z)
	var lanes: Array = []
	var way := layout.way_at(base)
	for r: float in [SEARCH, SEARCH * 3.0]:
		for l in layout.streets.lanes_near(base, r, true):
			if l.road.has("way") and l.road.way != way:
				continue           # o elevado que passa por cima só serve a quem está nele
			if l.right == null and l.length > half.y * 2.0 + 6.0:
				lanes.append([RoadNetwork.flat_gap(l.at(RoadNetwork.project(l, base)), base), l])
		if not lanes.is_empty():
			break
	lanes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var best := INF
	for o: Array in lanes.slice(0, CHOICES):
		if float(o[0]) - ENTRANCE > best:
			break          # nem em linha reta compensaria
		var l: RoadNetwork.Lane = o[1]
		for left: bool in [false, true] if l.count == 1 and l.road.has("oneway") else [false]:
			var low := half.y + 1.0
			var high := maxf(l.length - half.y - 1.0, low)
			while low < high and not ServiceTrip.has_way_in(layout.streets, l, low):
				low = minf(low + REACH_STEP, high)          # na rua que nasce na beira do mapa, só dali em diante
			var want := RoadNetwork.project(l, base)
			for again in 2:
				var stop := Curb.find(traffic, l, clampf(want, low, high), half, low, high, left)
				var path := _on_foot(base, stop.beside)
				var cost := stop.cost + base.distance_to(path[0]) + PedGraph.length_of(path)
				if cost < best and ServiceTrip.has_way_in(layout.streets, l, stop.at):
					best = cost
					_lane = l
					_at = stop.at
					_pull = stop.pull
					_meet = stop.beside
				want = _way_out(path, stop)
				if absf(want - stop.at) < FAR_WALK:
					break          # senão há um muro entre os dois: para onde a pessoa sai na rua, não do outro lado dele
	if best == INF:
		return false
	street = _lane.street(_at)
	_dir = _lane.heading(_at)
	var right := Vector3(-_dir.z, 0.0, _dir.x)
	_side = right if _pull >= 0.0 else -right
	stop_point = _lane.at(_at) + right * _pull
	return true


## Em que altura da faixa de `stop` o caminho a pé `path` chega à calçada dela.
func _way_out(path: PackedVector3Array, stop: Curb) -> float:
	var reach := RoadNetwork.flat_gap(stop.beside, stop.lane.at(stop.at)) + 1.5
	for p in path:
		var s := RoadNetwork.project(stop.lane, p)
		if RoadNetwork.flat_gap(p, stop.lane.at(s)) < reach:
			return s
	return stop.at


## Onde o policial espera: na calçada, ao lado da viatura.
func meeting_point() -> Vector3:
	return _meet


func is_ready() -> bool:
	return phase == Phase.ON_SCENE


## Quantos metros de rua faltam para chegar.
func distance_left() -> float:
	return trip.left() if trip != null and phase == Phase.COMING else INF


## A viatura para longe de `place` (no morro, onde não entra carro)? Quem desce vai até lá buscar.
func fetch_if_far(place: Vector3) -> void:
	if meeting_point().distance_to(place) > FAR_WALK:
		attend = place


# ------------------------------------------------------------------ na rua

func _physics_process(delta: float) -> void:
	_t += delta
	if phase != Phase.WAITING and vehicle == null:
		_lost()
		return
	match phase:
		Phase.WAITING:
			_timer -= delta
			if _timer <= 0.0:
				_send()
		Phase.COMING:
			_watch_trip(delta)
		Phase.ON_SCENE:
			_walk_officer(delta)
		Phase.BOARDING:
			_walk_officer(delta)
			_board(delta)
		Phase.LEAVING:
			if _is_away():
				_part()


## Põe a viatura na rua. Não achou de onde: tenta de novo daqui a pouco e, depois, aceita até um lugar à vista.
func _send() -> void:
	trip = ServiceTrip.new(kind, _lane, _at, _pull)
	trip.crew = officer_name
	trip.crew_index = _crew
	_tries += 1
	if not trip.set_out(traffic, _tries > 5):
		trip = null
		_timer = 0.7
		return
	trip.arrived.connect(_arrive)
	phase = Phase.COMING
	_t = 0.0
	_hurt_t = 0.0


## A caminho: se bateu e não consegue voltar para a rua, ou não chega nunca, o policial segue a pé ou vem outra.
func _watch_trip(delta: float) -> void:
	_hurt_t = _hurt_t + delta if trip.car.loose else 0.0
	if _hurt_t < HURT and _t < LATE and not trip.lost:
		return
	if vehicle.global_position.distance_to(_meet) < ServiceTrip.WALKABLE and vehicle.is_parked():
		_arrive()
	elif not traffic.sees(trip.car) or _hurt_t > HURT * 2.0 or _t > LATE * 2.0:
		var car := trip.car
		trip.car = null
		if traffic.sees(car):
			traffic.end_trip(car)          # fica para trás, como qualquer carro batido
		else:
			traffic.drop(car)
		phase = Phase.WAITING
		_timer = 1.0


## A viatura sumiu da rua (o trânsito recomeçou). A caminho, vem outra; já aqui, a cena se desfaz.
func _lost() -> void:
	if phase != Phase.COMING:
		remove_now()
		return
	phase = Phase.WAITING
	_timer = 1.0


## Já vai longe: o carro segue no trânsito, e a cena acabou.
func _part() -> void:
	trip.needed = false
	if not trip.urgent and not trip.car.lane.blind:
		traffic.end_trip(trip.car)
	trip = null
	left.emit()
	queue_free()


## Parou: a cena fica onde ela está de fato, que pode ser antes do lugar escolhido.
func _anchor() -> void:
	var xf := vehicle.global_transform
	stop_point = Vector3(xf.origin.x, 0.0, xf.origin.z)
	_dir = Vector3(-xf.basis.z.x, 0.0, -xf.basis.z.z).normalized()
	var left := _pull < 0.0
	_side = Vector3(-_dir.z, 0.0, _dir.x) * (-1.0 if left else 1.0)
	if trip.car.lane.junction == null and not trip.car.loose:
		_meet = Curb.sidewalk(layout, trip.car.lane if left else LanePath.curbside(trip.car.lane), trip.car.s, left)


## Da porta do motorista até a calçada: direto, ou pela frente do carro.
func _way_to_curb() -> PackedVector3Array:
	if _pull < 0.0:
		return PackedVector3Array([meeting_point()])
	var nose := _dir * (vehicle.dims.z * 0.5 + 0.65)
	var flank := _side * (vehicle.dims.x * 0.5 + 0.4)
	return PackedVector3Array([stop_point - flank + nose, stop_point + flank + nose, meeting_point()])


func _arrive() -> void:
	phase = Phase.ON_SCENE
	_t = 0.0
	_anchor()
	vehicle.set_engine(false)
	vehicle.manned = false
	vehicle.swing_door(0)
	officer = crowd.borrow(Appearance.from_dict(Motorist.crew_look(kind, _crew)), "princesa")
	officer.take_over(self)
	officer.display_name = officer_name
	var door := vehicle.door_point(0)
	door.y = layout.floor_at(door)
	officer.place(door, CityLayout.yaw_from_dir(_dir), false)
	officer.rig.pose = "idle"
	_officer_path = _way_to_curb()
	if attend != null:
		var to := _attend_point()
		var back := meeting_point() - to
		back.y = 0.0
		_officer_path.append_array(_on_foot(meeting_point(), to + back.normalized() * minf(0.85, back.length())))
	_walk_i = 0
	_walk_t = 10.0 + PedGraph.length_of(_officer_path) / 1.1


func _attend_point() -> Vector3:
	return (attend as Node3D).global_position if attend is Node3D else attend


## Caminho a pé entre dois pontos: reto quando é perto; senão, pela calçada.
func _on_foot(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	if walk != null and walk.contains(from) and walk.contains(to):
		out = walk.path(from, to)
		if not out.is_empty():
			out.append(to)
			return out
	if layout.ped != null and from.distance_to(to) > FAR_WALK:
		return layout.ped.route(from, to)
	out.append(to)
	return out


func _walk_officer(delta: float) -> void:
	if officer == null or _walk_i >= _officer_path.size():
		return
	# quem foi buscar alguém volta no passo da pessoa; o socorrista, indo atender, tem pressa
	var speed := 1.7
	if attend != null and not _passengers.is_empty():
		speed = 1.05 if kind == "ambulancia" else 1.2
	elif kind == "ambulancia":
		speed = 2.6
	_walk_t = _walk_t - delta if not _unseen() else 0.0
	if phase == Phase.ON_SCENE and _walk_t <= 0.0:
		_walk_i = _officer_path.size() - 1        # algo no caminho: chegou o mais perto que deu
	if officer.drive(_officer_path[_walk_i], speed, delta) < 0.12 or phase == Phase.ON_SCENE and _walk_t <= 0.0:
		_walk_i += 1
		if _walk_i >= _officer_path.size() and phase == Phase.ON_SCENE:
			officer.rig.pose = "idle"
			if attend != null:
				officer.face_point(_attend_point())
			elif WorldRegistry.player != null:
				officer.face_point(WorldRegistry.player.global_position)
			ready_to_receive.emit()


# ------------------------------------------------------------------ entrega

func npc_prompt(_n: NPC) -> String:
	if phase != Phase.ON_SCENE or _walk_i < _officer_path.size() or not delivery.is_valid():
		return ""
	return String((delivery.call() as Dictionary).get("prompt", ""))


func npc_interacted(_n: NPC, _by: Node) -> void:
	if npc_prompt(officer) != "":
		delivery_requested.emit()


## A pessoa conduzida entra na viatura, o policial volta ao volante e vão embora.
func take(npc: NPC) -> void:
	take_all([npc])


func take_all(list: Array[NPC]) -> void:
	var longest := 0.0
	_carried = true
	var near := Vehicle.REAR_LEFT if _side.dot(vehicle.global_transform.basis.x) < 0.0 else Vehicle.REAR_RIGHT
	var far := Vehicle.REAR_RIGHT if near == Vehicle.REAR_LEFT else Vehicle.REAR_LEFT
	for i in list.size():
		var n := list[i]
		n.take_over(self)
		n.rig.look_target = null
		var seated := n.is_seated()
		n.stand_up()
		var seat := -1                                   # não cabe, ou é ambulância: entra e some lá dentro
		var door := stop_point + _side * (vehicle.dims.x * 0.5 + 0.28) - _dir * (0.7 if i == 0 else 1.5)
		if vehicle.has_rear() and i < SEATS:
			seat = far if i == 0 and list.size() > 1 else near       # o primeiro dá lugar ao segundo
			door = vehicle.door_point(near)
		door.y = layout.floor_at(door)
		var path := _on_foot(n.global_position, door)
		longest = maxf(longest, n.global_position.distance_to(path[0]) + PedGraph.length_of(path))
		_passengers.append({"npc": n, "path": path, "i": 0, "wait": 1.6 * i + (0.6 if seated else 0.0), "seat": seat})
	_go_back(longest)


## Quem desceu volta ao volante. `metres`: quanto os passageiros têm de andar.
func _go_back(metres: float = 0.0) -> void:
	phase = Phase.BOARDING
	_timer = 8.0 + metres / 0.9
	_officer_path = PackedVector3Array()
	if officer != null and officer.global_position.distance_to(meeting_point()) > 3.0:
		_officer_path.append_array(_on_foot(officer.global_position, meeting_point()))
	var back := _way_to_curb()
	back.reverse()
	_officer_path.append_array(back.slice(1))
	_officer_path.append(vehicle.door_point(0))
	_walk_i = 0


## Ainda não saiu: sai em no máximo `seconds`.
func hurry(seconds: float) -> void:
	if phase == Phase.WAITING:
		_timer = minf(_timer, seconds)


## Ninguém para levar: vai embora vazia.
func dismiss() -> void:
	if phase == Phase.WAITING:
		left.emit()
		queue_free()
	elif phase == Phase.ON_SCENE:
		_go_back(officer.global_position.distance_to(meeting_point()))
	elif phase == Phase.COMING:
		stop_point = vehicle.global_position
		_drive_away()


func _drive_away() -> void:
	phase = Phase.LEAVING
	_t = 0.0
	trip.leave(kind == "ambulancia" and _carried)


## Já saiu da cena. Com gente no banco de trás, só longe ou fora da vista: quem foi visto entrando não some lá de dentro.
func _is_away() -> bool:
	var far := vehicle.global_position.distance_to(stop_point)
	if _seated.is_empty():
		return far > GONE_AT or _t > HURT
	return far > OUT_OF_SIGHT or _t > LINGER or (_t > HURT and _unseen())


## Ninguém para ver: as caminhadas acabam na hora, para não segurar a rua à toa.
func _unseen() -> bool:
	return WorldRegistry.player != null and WorldRegistry.player.global_position.distance_to(stop_point) > UNSEEN \
		and not crowd._in_view(vehicle.global_position)


func _board(delta: float) -> void:
	_timer -= delta
	if _unseen():
		_timer = minf(_timer, 0.0)
	for k in range(_passengers.size() - 1, -1, -1):
		var p := _passengers[k]
		p.wait = float(p.wait) - delta
		if float(p.wait) > 0.0:
			continue
		var path: PackedVector3Array = p.path
		if (p.npc as NPC).drive(path[p.i], 1.2 if kind != "ambulancia" else 1.0, delta) < 0.12:
			p.i = int(p.i) + 1
		if int(p.i) >= path.size() or _timer <= 0.0:
			_passengers.remove_at(k)
			_load(p.npc, int(p.seat))
			handed_over.emit(p.npc)
	if _seated.any(func(n: NPC) -> bool: return n.seating != null and not n.seating.is_settled()):
		return
	if _passengers.is_empty() and (_walk_i >= _officer_path.size() or _timer <= -4.0):
		if officer != null:
			vehicle.swing_door(0)
			crowd.dismiss(officer, false)
			officer = null
		vehicle.manned = true
		vehicle.set_engine(true)
		_drive_away()


## Senta no banco de trás e vai embora com a viatura.
func _load(n: NPC, seat: int) -> void:
	var left := _side.dot(vehicle.global_transform.basis.x) < 0.0
	if seat < 0 or _unseen():
		vehicle.swing_door(2, left)
		crowd.dismiss(n, true)
		return
	var cuffed := n.rig.pose == "cuffed"
	vehicle.swing_door(2, left, Seating.REAR_MOVE + 0.2)
	n.sit_in(vehicle, seat)
	n.seating.pose = "ride_cuffed" if cuffed else "ride"
	_seated.append(n)


## Remove tudo na hora (teletransporte, fim da partida).
func remove_now() -> void:
	_send_people_away()
	_take_off_street()
	left.emit()
	queue_free()


func _send_people_away() -> void:
	if officer != null and is_instance_valid(officer):
		crowd.dismiss(officer, false)
	officer = null
	for n: Variant in _passengers.map(func(p: Dictionary) -> Variant: return p.npc) + _seated:
		if is_instance_valid(n):
			crowd.dismiss(n, true)
	_passengers.clear()
	_seated.clear()


func _take_off_street() -> void:
	if trip != null and trip.car != null and is_instance_valid(traffic) and traffic.is_inside_tree():
		traffic.drop(trip.car)
	trip = null


func _exit_tree() -> void:
	_send_people_away()      # a viatura some junto; os NPCs voltam ao pool
	_take_off_street()
