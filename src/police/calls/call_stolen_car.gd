class_name CallStolenCar
extends CallScene
## Carro com queixa de furto rodando pelo bairro. A Central passa modelo, cor e placa; quem o vê passar vai ligando, e a
## área no mapa anda com ele. Há outros iguais na rua: vale a placa. Achado o carro, é uma parada como as outras
## (TrafficStop), com a queixa já sabida. Quem dirige pode ter levado o carro, comprado sem saber, pegado emprestado na
## família ou ser quem deu a queixa: só perguntando se descobre. Quem tem o que temer se espanta com a sirene.

const MARKER := "procurado"
const KINDS := ["hatch", "sedan", "suv", "picape"]
const FROM := Vector2(170.0, 285.0)   # onde o carro surge, de Ventura (m)
const LEASH := Vector2(60.0, 170.0)   # roda em volta das mesmas quadras (ver Roam.leash)...
const PACE := 0.72                    # ... devagar, sem rumo (parte do limite da rua)
# quanto mais ele roda, mais gente liga e mais certo fica o lugar: valores do começo e de depois de NARROW segundos
const NARROW := 80.0
const TIP_EVERY := Vector2(9.0, 3.0)  # de quanto em quanto tempo a área acompanha o carro (s)
const AREA := Vector2(75.0, 36.0)     # raio da área, e quanto o centro dela erra (m)
const BLUR := Vector2(36.0, 6.0)
const RADIO_EVERY := 32.0             # de quanto em quanto tempo a Central diz a rua (s)
const LOOK_EVERY := 0.15
const SPOT := Vector2(52.0, 32.0)     # reconhece o carro: da viatura e a pé (m)
const SPOT_TIME := 0.6                # à vista por tanto tempo, sem contar postes e troncos no meio (s)
const LOST := 9.0                     # fora da vista por tanto tempo, volta à busca (s)
const LOST_RANGE := 120.0
const HEARS := 55.0                   # a sirene tocando a esta distância espanta quem ia fugir (m)
const HEAR_TIME := 1.5
const LIMIT := 300.0                  # ninguém achou: outra equipe encontra o carro largado (s)
const TWINS := 2                      # quantos iguais, com outra placa
const TWIN_RANGE := 26.0
const TWIN_AWAY := 230.0

var car: TrafficCar                   # o carro procurado, depois que entra na rua
var file: CarFile
var found := false                    # Ventura já sabe qual é

var _case: Dictionary = {}
var _id: Dictionary = {}
var _roam: Roam
var _pace := 1.0                      # o ritmo de sempre de quem dirige
var _lane: RoadNetwork.Lane
var _at := 0.0
var _hunt := 0.0                      # segundos de busca
var _tip_t := 0.0
var _radio_t := RADIO_EVERY
var _look_t := 0.0
var _seen_t := 0.0
var _unseen_t := 0.0
var _heard_t := 0.0
var _twins := 0
var _compared: Dictionary = {}        # carros iguais cuja placa Ventura já leu
var _asked := false                   # a queixa foi conversada com quem dirige


func choose_place(center: Vector3) -> bool:
	var traffic := Traffic.current
	if traffic == null or traffic.target() == 0 or not calls.on_wheels():
		return false
	_case = CallBook.pick(def.casos, "casos")
	_id = _find_identity(traffic)
	if _id.is_empty() or not _find_lane(center):
		return false
	place = _lane.at(_at)
	return true


## O carro da queixa: um que tenha a história sorteada e que Ventura não tenha parado neste plantão.
func _find_identity(traffic: Traffic) -> Dictionary:
	var taken := {}
	for c in traffic.cars:
		taken[VehicleCatalog.plate_text(c.body.plate)] = true
	var memory := police.road.memory
	var want := func(f: CarFile) -> bool:
		return f.complaint == String(_case.queixa) and (not _case.has("foge") or (f.flight != "") == bool(_case.foge)) \
			and not taken.has(f.plate) and not memory.has(f.seed)
	var from := rng.randi() % (VehicleCatalog.PLATES * VehicleCatalog.PAINTS.size() * KINDS.size())
	return CarFile.find(KINDS, want, "princesa", layout, from, "queixa")


## Um trecho de rua fora da vista, a esta distância de Ventura, de onde se possa seguir sem sair do mapa.
func _find_lane(center: Vector3) -> bool:
	var traffic := Traffic.current
	var lanes := traffic.net.lanes_near(center, FROM.y)
	for i in 60:
		if lanes.is_empty():
			return false
		var l: RoadNetwork.Lane = lanes[rng.randi() % lanes.size()]
		if l.junction != null or l.length < 24.0 or not l.goes_on or not l.open or traffic.is_closed(l):
			continue
		var at := rng.randf_range(6.0, l.length - 12.0)
		var p := l.at(at)
		var d := p.distance_to(center)
		if d < FROM.x or d > FROM.y or crowd.alerts.has(police.world.district_at(p)) or not traffic.may_appear(p, l.heading(at), 2.5, false):
			continue
		_lane = l
		_at = at
		return true
	return false


func compose() -> void:
	file = CarFile.make(_id.kind, _id.paint, _id.plate, district, layout)
	words.merge(file.words(), true)
	var stories := (def.historias as Array).filter(func(s: Dictionary) -> bool: return (s.serve as Array).has(file.complaint))
	words["aviso"] = (CallBook.pick(stories, "historias") as Dictionary).texto
	var owner: Dictionary = CallBook.pick(def.donos, "donos")
	words.merge({"dono_feliz": owner.feliz, "dono_triste": owner.triste})


## Já procura desde a hora em que atendeu: a cena anda pela cidade.
func is_there() -> bool:
	return true


func accept() -> void:
	super()
	_point_area()


func enter() -> void:
	_put_on_street()


func _put_on_street() -> void:
	var traffic := Traffic.current
	if not traffic.may_appear(_lane.at(_at), _lane.heading(_at), 2.5, false) and not _find_lane(player.global_position):
		return
	_roam = Roam.new(_id)
	_roam.leash = LEASH
	car = traffic.spawn(_id.kind, _lane, _at, _roam)
	if car != null:
		_tip_t = 0.0
		_pace = car.pace
		car.pace = PACE
	else:
		_find_lane(player.global_position)       # a vaga na rua fechou: tenta outra no próximo passo


# ------------------------------------------------------------------ busca

func tick(delta: float) -> void:
	if not found and police.is_idle():
		_hunt += delta                           # às voltas com outra coisa na rua, o tempo não corre
	if car == null:
		_put_on_street()
		return
	var traffic := Traffic.current
	if is_stopped():
		found = true
		_unseen_t = 0.0
		WorldRegistry.clear_marker(MARKER)
		WorldRegistry.clear_marker("chamado")
		return
	if not traffic.cars.has(car):
		finish("sumiu")
		return
	if car.trip == null:
		_roam = Roam.new(_id)                    # a parada não terminou: ele segue rodando
		_roam.leash = LEASH
		traffic.assign(car, _roam)
	_look_t -= delta
	if _look_t <= 0.0:
		_look(LOOK_EVERY - _look_t)
		_look_t = LOOK_EVERY
	if over or is_stopped():
		return
	if found:
		_track()
	else:
		_tip_t -= delta
		_radio_t -= delta
		if _tip_t <= 0.0:
			_tip()
		if _hunt > LIMIT and not traffic.sees(car):
			traffic.drop(car)
			finish("sumiu")


## A polícia está às voltas com ele agora?
func is_stopped() -> bool:
	return car != null and police.road.stop != null and police.road.stop.other == car


func wants_car(c: TrafficCar) -> bool:
	return c == car


func _look(dt: float) -> void:
	var d := player.global_position.distance_to(car.position())
	var seen := RoadWatch.can_see(player, car, LOST_RANGE if found else HEARS, 10.0)
	_unseen_t = 0.0 if seen else _unseen_t + dt
	_seen_t = _seen_t + dt if seen and d < (SPOT.x if player.ride != null else SPOT.y) else maxf(_seen_t - dt * 0.5, 0.0)
	if not found and _seen_t > SPOT_TIME:
		_spot()
	elif found and _unseen_t > LOST:
		_lose()
	var patrol := police.road.watch.patrol_car()
	var loud := patrol != null and patrol.siren == Vehicle.Siren.SOUND and seen and d < HEARS
	_heard_t = _heard_t + dt if loud else 0.0
	if _heard_t > HEAR_TIME and file.flight != "":
		_heard_t = 0.0
		var stop := police.road.pull_over(car)
		if stop != null:
			stop.spook()
		return
	_spread_twins()
	_compare_twins()


## É a placa.
func _spot() -> void:
	found = true
	_unseen_t = 0.0
	WorldRegistry.clear_marker("chamado")
	_track()
	_name_place()
	AudioManager.play_ui("objetivo")
	police.radio("achou", [["ventura", _pick("achou")], ["central", _pick("achou_central")]])


func _lose() -> void:
	found = false
	_seen_t = 0.0
	_tip_t = 0.0
	WorldRegistry.clear_marker(MARKER)
	police.radio("perdeu", [["ventura", _pick("perdeu")]])


func _track() -> void:
	place = car.position()
	WorldRegistry.set_marker(MARKER, place, {"color": UITheme.ACCENT, "label": "Placa da queixa",
		"framed": police.road.watch.target == car})


## Alguém viu passar: a área acompanha o carro e, de vez em quando, a Central diz por onde ele vai.
func _tip() -> void:
	_tip_t = _by_now(TIP_EVERY)
	place = car.position()
	_name_place()
	_point_area()
	if _radio_t <= 0.0 and not police.radio_net.is_busy():
		_radio_t = RADIO_EVERY
		var way := PoliceDirector.toward(car.forward())
		words.merge({"sentido": way, "de_sentido": ("da " if way in ["praia", "UPA"] else "do ") + way}, true)
		police.radio("dica", [["central", _pick("dicas")]])


func _point_area() -> void:
	var off := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * _by_now(BLUR)
	mark(place + off, {"kind": "area", "radius": _by_now(AREA), "label": "Procurar"})


func _by_now(from_to: Vector2) -> float:
	return lerpf(from_to.x, from_to.y, clampf(_hunt / NARROW, 0.0, 1.0))


func _pick(list: String) -> String:
	return CallBook.fill(String(CallBook.pick(def[list], kind + "/" + list)), words)


# ------------------------------------------------------------------ os outros iguais a ele

func _is_twin(c: TrafficCar) -> bool:
	return c != car and c.kind == car.kind and VehicleCatalog.describe(c.kind, c.body.paint) == String(words.carro)


## O modelo e a cor são comuns: longe da vista, um carro da rua passa a ser igual ao da queixa. A placa, não.
func _spread_twins() -> void:
	if _twins >= TWINS:
		return
	var traffic := Traffic.current
	for c in traffic.cars:
		if c.kind != car.kind or c == car or c.trip != null or c.tended or c.body.awake != null \
				or c.position().distance_to(car.position()) > TWIN_AWAY or traffic.sees(c):
			continue
		if not _is_twin(c):
			if CarFile.make(c.kind, _id.paint, c.body.plate, district, layout).complaint != "":
				continue
			c.body.paint = _id.paint
		_twins += 1
		return


## Passou perto de um: Ventura lê a placa.
func _compare_twins() -> void:
	if found or _compared.size() >= TWINS or DialogueManager.is_active():
		return
	for c in Traffic.current.cars:
		if _is_twin(c) and not _compared.has(c) and RoadWatch.can_see(player, c, TWIN_RANGE, 0.0):
			_compared[c] = true
			words["outra"] = VehicleCatalog.plate_text(c.body.plate)
			DialogueManager.bark("ventura", _pick("outra_placa"))
			return


# ------------------------------------------------------------------ o que ficou decidido na parada

func on_stop_ended(stop: TrafficStop, outcome: String) -> void:
	if stop.other != car:
		return
	_asked = stop.talk != null and stop.talk.asked_theft
	_name_place()
	if outcome.begins_with("fuga_") and not stop.kept:
		finish("escapou")
	elif outcome in ["largou", "nao_parou", ""] and not stop.kept:
		found = false                            # não foi desta vez: ele continua por aí
		_tip_t = 0.0
		if car.trip != null:
			car.trip.needed = true               # ainda está saindo de onde encostou
	elif file.complaint in StopTalk.CLEARED:
		finish("esclarecido" if _asked else "sem_perguntar")
	else:
		finish("recuperado" if stop.kept else "deixou_ir")


## Quem deu a queixa também tem uma história: a Central conta, conforme o que Ventura descobriu.
func goodbye(outcome: String) -> Array:
	var said: Dictionary = def.encerramento
	var detail := outcome + "_" + file.complaint
	var pair: Dictionary = said[detail if _asked and said.has(detail) else outcome]
	var out: Array = []
	for who: String in ["ventura", "central"]:
		if pair.has(who):
			out.append([who, CallBook.fill(String(CallBook.pick(pair[who], "%s/%s/%s" % [kind, outcome, who])), words)])
	return out


func status_text() -> String:
	if is_stopped():
		return "É o carro da queixa. Ouça quem dirige antes de decidir"
	if found:
		return "Chegue sem sirene e mande encostar" if player.ride != null else "Volte para a viatura e vá atrás do carro"
	return "Procure %s, placa %s" % [words.um_carro, file.plate]


func on_wheels() -> String:
	return status_text()


# ------------------------------------------------------------------ fim

func on_over(_outcome: String) -> void:
	_let_go()


func on_abort() -> void:
	_let_go()


## O carro volta a ser um qualquer do trânsito; a queixa dele continua no sistema.
func _let_go() -> void:
	WorldRegistry.clear_marker(MARKER)
	var traffic := Traffic.current
	if car != null and traffic != null and traffic.cars.has(car) and car.trip == _roam:
		traffic.end_trip(car)
	if car != null:
		car.pace = _pace
	car = null
