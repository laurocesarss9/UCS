class_name RoadDuty
extends Node
## O trabalho de viatura que cabe ao PoliceDirector: mandar um carro encostar, e o que Ventura causa ao volante (gente
## atropelada, batidas, sustos) e quem ele deixa esperando por causa disso.

const SCARES := 4                  # sustos seguidos até virar "direção perigosa"
const SCARE_WINDOW := 25.0
const CRASHES := 3                 # e batidas seguidas até virar "direção imprudente"
const CRASH_WINDOW := 45.0

var director: PoliceDirector
var accident: Accident             # alguém atropelado esperando socorro
var crash: CarCrash                # batida da viatura com um carro do trânsito
var stop: TrafficStop              # carro mandado encostar
var watch: RoadWatch               # o que Ventura vê do trânsito
var memory: Dictionary = {}        # carros já parados neste plantão: identidade (Motorist) → {gentil}

var _scares: Array[float] = []     # momentos em que alguém saltou da frente da viatura
var _crashes: Array[float] = []    # momentos das batidas da viatura


func setup(d: PoliceDirector) -> void:
	name = "Volante"
	director = d
	watch = RoadWatch.new()
	add_child(watch)
	watch.setup(self)
	d.crowd.sense.struck.connect(_on_struck)
	d.crowd.sense.scared.connect(_on_scared)


func is_busy() -> bool:
	return accident != null or crash != null or stop != null and not stop.is_handed_over()


## Desfaz o que estiver em andamento, sem consequências.
func reset() -> void:
	if accident != null:
		accident.cancel()
	if crash != null:
		crash.cancel()
	if stop != null:
		stop.cancel()
	watch.reset()
	_scares.clear()
	_crashes.clear()


## A perseguição de carro em andamento, se houver.
func chase() -> CarChase:
	return stop.chase if stop != null else null


# ------------------------------------------------------------------ mandar encostar

## O que o botão de ordem faz agora, ao volante ("" = nada).
func verb() -> String:
	if chase() != null:
		return stop.chase.verb()
	if stop != null:
		return "Repetir a ordem" if stop.can_insist() else ""
	return "Mandar encostar" if watch.target != null and director.is_idle() else ""


func give_order() -> void:
	if chase() != null:
		stop.chase.order()
		return
	match verb():
		"Repetir a ordem":
			stop.order()
		"Mandar encostar":
			pull_over(watch.target)


func pull_over(c: TrafficCar) -> TrafficStop:
	if not director.is_idle() or not RoadWatch.can_stop(c):
		return null
	_begin_stop(c)
	return stop


func _begin_stop(c: TrafficCar) -> void:
	var s := TrafficStop.new()
	add_child(s)
	take(s)
	s.begin(self, c, watch.fault_of(c))


## Este carro passa a ser o assunto de Ventura na rua: o que ele mandou encostar, ou o que a história pôs lá (StoryChase).
func take(s: TrafficStop) -> void:
	stop = s
	stop.resolved.connect(_on_stop_resolved)


## É a história que conduz esta fuga, com as falas dela?
func is_scripted() -> bool:
	return stop != null and stop.texts != ""


func _on_stop_resolved(outcome: String) -> void:
	var s := stop
	stop = null
	director.calls.on_stop_ended(s, outcome)
	if s.get_parent() == self:
		s.queue_free()


# ------------------------------------------------------------------ gente

## Um carro solto pegou alguém: a viatura, um que Ventura jogou em cima da pessoa ou o que foge dele.
func _on_struck(n: NPC, car: Vehicle, velocity: Vector3) -> void:
	if not director.active or (car.blame() != null and car.blame() != director.player):
		return
	_open_accident(_cause(car), car, false)
	accident.add(n, car, velocity)


## Uma moto do trânsito foi ao chão (Traffic.toppled). Se ia alguém nela, o que houvesse com essa pessoa acaba aqui, fosse
## parada, fuga ou conversa de batida: agora é socorrer.
func on_bike_down(c: TrafficCar, by: Vehicle) -> void:
	if not director.active or not (c.body.awake as Motorcycle).spilled:
		return
	var cause := _cause(by)
	var n: NPC = null
	var why := ""
	if stop != null and stop.other == c:
		if chase() != null and cause == Accident.Cause.PUSHED:
			cause = Accident.Cause.PATROL if stop.chase.is_reeling() else Accident.Cause.SLIP
		why = "transito/fuga/motivos/" + stop.file.flight if stop.fled else ""
		n = stop.give_up()
	elif crash != null and crash.other == c:
		n = crash.give_up()
	if cause == Accident.Cause.PATROL:
		_count_crash()
	_open_accident(cause, by, true)
	accident.add_rider(n if n != null else bring_out(c), c, by, why)


## Quem responde pelo que `car` (nulo: nenhum) acabou de atingir.
func _cause(car: Vehicle) -> Accident.Cause:
	if car != null and car.blame() == director.player:
		return Accident.Cause.PATROL
	if car != null and chase() != null and stop.other.body.awake == car and not stop.chase.is_reeling():
		stop.hurt = true
		return Accident.Cause.FUGITIVE
	return Accident.Cause.PUSHED


func _open_accident(cause: Accident.Cause, car: Vehicle, from_bike: bool) -> void:
	if accident != null:
		return
	accident = Accident.new()
	add_child(accident)
	accident.begin(director, cause, car, from_bike)
	accident.resolved.connect(_on_accident_resolved)


## Quem vai neste carro deixa de ser o boneco da malha e vira uma pessoa, com a ficha dela.
func bring_out(c: TrafficCar) -> NPC:
	var district := director.world.district_at(c.position())
	district = district if district != "" else "princesa"
	var who := CarFile.of(c, district, director.layout).driver
	var n := director.crowd.borrow(who.appearance, district)
	n.person = who
	n.person_seed = who.seed
	return n


func _on_accident_resolved(outcome: String) -> void:
	var a := accident
	accident = null
	if outcome != "":
		director.last_outcome = outcome
	a.queue_free()


## Gente pulando da frente da viatura, uma atrás da outra: também tem consequência.
func _on_scared(_n: NPC, car: Vehicle, _speed: float) -> void:
	if not director.active or car.blame() != director.player or accident != null:
		return
	if _too_many(_scares, SCARES, SCARE_WINDOW):
		director.witnesses.peak = SCARES
		director.apply_outcome("direcao/perigosa", null)


## Anota mais um momento em `list`. Já são `limit` em `window` segundos? Então recomeça a conta.
static func _too_many(list: Array[float], limit: int, window: float) -> bool:
	var now := Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)
	list.append(now)
	while list[0] < now - window:
		list.pop_front()
	if list.size() < limit:
		return false
	list.clear()
	return true


# ------------------------------------------------------------------ carros

## A viatura bateu num carro do trânsito (Traffic.struck): o motorista vai querer falar com Ventura.
func on_car_struck(other: TrafficCar, by: Vehicle, strength: float) -> void:
	if not director.active or by.blame() != director.player:
		return
	if crash != null and crash.other == other:
		crash.add(strength)
		return
	if stop != null and stop.other == other:
		if stop.chase != null:
			stop.chase.hit(strength)
		return
	var support := other.trip as ServiceTrip
	if support != null and support.rammed:
		return
	_count_crash()
	if support != null:
		_on_support_struck(support)
		return
	if other.trip is Stranded:
		director.calls.on_car_struck(other)      # quem dirige já está na calçada, por causa de outra batida
		return
	if not director.is_idle():
		return
	if director.calls.wants_car(other):
		_begin_stop(other)                       # é o carro que a Central procura: ficou parado do jeito difícil
		return
	crash = CarCrash.new()
	add_child(crash)
	crash.begin(director, other, by, strength)
	crash.resolved.connect(_on_crash_resolved)


func _count_crash() -> void:
	if director.on_duty():
		GameState.service_count("batidas")       # as da viatura
	if _too_many(_crashes, CRASHES, CRASH_WINDOW):
		director.apply_outcome("direcao/imprudente", null)


func _on_crash_resolved(outcome: String) -> void:
	var c := crash
	crash = null
	if outcome != "":
		director.last_outcome = outcome
	c.queue_free()


## Bateu em quem vinha ajudar: não há motorista para acalmar, há colega (ou paciente) esperando.
func _on_support_struck(trip: ServiceTrip) -> void:
	trip.rammed = true
	director.last_outcome = "bateu_" + trip.kind
	DialogueManager.bark_as(trip.crew, PoliceText.line("direcao/apoio/" + trip.kind), trip.vehicle())
	director.apply_outcome("direcao/bateu_" + trip.kind, null)
