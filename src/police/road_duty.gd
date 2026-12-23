class_name RoadDuty
extends Node
## O trabalho de viatura que cabe ao PoliceDirector: o que Ventura causa ao volante (gente atropelada, batidas,
## sustos) e quem ele deixa esperando por causa disso.

const SCARES := 4                  # sustos seguidos até virar "direção perigosa"
const SCARE_WINDOW := 25.0
const CRASHES := 3                 # e batidas seguidas até virar "direção imprudente"
const CRASH_WINDOW := 45.0

var director: PoliceDirector
var accident: Accident             # alguém atropelado esperando socorro
var crash: CarCrash                # batida da viatura com um carro do trânsito

var _scares: Array[float] = []     # momentos em que alguém saltou da frente da viatura
var _crashes: Array[float] = []    # momentos das batidas da viatura


func setup(d: PoliceDirector) -> void:
	name = "Volante"
	director = d
	d.crowd.sense.struck.connect(_on_struck)
	d.crowd.sense.scared.connect(_on_scared)


func is_busy() -> bool:
	return accident != null or crash != null


## Desfaz o que estiver em andamento, sem consequências.
func reset() -> void:
	if accident != null:
		accident.cancel()
	if crash != null:
		crash.cancel()
	_scares.clear()
	_crashes.clear()


# ------------------------------------------------------------------ gente

## A viatura pegou alguém. Só conta o que Ventura provocou: dirigindo ou jogando outro carro em cima.
func _on_struck(n: NPC, car: Vehicle, velocity: Vector3) -> void:
	if not director.active or (car.driver != null and car.driver != director.player):
		return
	if accident == null:
		accident = Accident.new()
		add_child(accident)
		accident.begin(director, car)
		accident.resolved.connect(_on_accident_resolved)
	accident.add(n, velocity)


func _on_accident_resolved(_outcome: String) -> void:
	var a := accident
	accident = null
	a.queue_free()


## Gente pulando da frente da viatura, uma atrás da outra: também tem consequência.
func _on_scared(_n: NPC, car: Vehicle, _speed: float) -> void:
	if not director.active or car.driver != director.player or accident != null:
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
	if not director.active or by.driver != director.player:
		return
	if crash != null and crash.other == other:
		crash.add(strength)
		return
	var support := other.trip as ServiceTrip
	if support != null and support.rammed:
		return
	GameState.service_count("batidas")
	if _too_many(_crashes, CRASHES, CRASH_WINDOW):
		director.apply_outcome("direcao/imprudente", null)
	if support != null:
		_on_support_struck(support)
		return
	if not director.is_idle():
		return
	crash = CarCrash.new()
	add_child(crash)
	crash.begin(director, other, by, strength)
	crash.resolved.connect(_on_crash_resolved)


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
