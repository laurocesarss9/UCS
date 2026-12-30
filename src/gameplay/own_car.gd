class_name OwnCar
extends Node
## O carro de Ventura, um Tiê usado que só ele dirige, e só de folga. Quando a folga começa, está na vaga particular da base
## em que ele trocou de roupa; dali em diante, fica onde for deixado, com uma marca no mapa.
##
## Suja, amassa e perde força como os outros, e a base não conserta carro de ninguém. Por pior que esteja, ainda anda: sempre
## dá para chegar à oficina. Estado, sujeira e amassados ficam com a carreira (GameState.own_car).

const ID := "carro_ventura"
const MARKER := "carro"
const LIMP := 12.0                 # pior que isto não fica (de 100): anda, mancando
const PER_KM := 0.2                # quanto suja em 1 km de asfalto seco (de 0, lavado, a 1, coberto de poeira)...
const MUD := 3.0                   # ... e no molhado ou fora do asfalto, vezes isto
const STEP := 0.01                 # diferença de sujeira que já vale mostrar
const HERE := 60.0                 # a menos que isto da porta do vestiário, o carro já está à mão (m)
const ASIDE := 3.0                 # vaga ocupada: ele fica ao lado dela, a cada tantos metros
const MARK_NEAR := 60.0            # a esta distância, a marca aparece também na tela (m)

var session: GameSession
var car: Vehicle


func setup(s: GameSession) -> void:
	name = "CarroProprio"
	session = s
	car = s.entities.vehicle(ID)
	car.least = LIMP
	car.condition_changed.connect(func(now: float) -> void:
		if now <= GameState.own_car.condition:      # piorou; quem o conserta é a oficina, não quem o manda para a vaga
			_keep())
	s.driving.entered.connect(func(_v: Vehicle) -> void: mark())
	s.driving.left.connect(func(_v: Vehicle) -> void: mark())
	EventBus.player_spawned.connect(mark)


func _physics_process(delta: float) -> void:
	if session.driving.car != car or not session.driving.is_driving():
		return
	var rough: bool = Weather.wet_at(car.global_position) > 0.3 or car.surface in ["terra", "areia"]
	var state := GameState.own_car
	state.dirt = minf(1.0, state.dirt + absf(car.speed) * delta * PER_KM / 1000.0 * (MUD if rough else 1.0))
	if absf(state.dirt - car.dirt) > STEP:
		car.dirt = state.dirt


## Anota na carreira o estado em que ele ficou.
func _keep() -> void:
	GameState.own_car.condition = car.condition
	GameState.own_car.dents = car.visual.dents_to_array()


## Põe nele o estado que a carreira guarda (partida aberta, ou alguém o mandou de volta à vaga).
func restore() -> void:
	car.set_wear(maxf(LIMP, GameState.own_car.condition), GameState.own_car.dents)
	car.dirt = GameState.own_car.dirt


# ------------------------------------------------------------------ onde ele está

## Começou a folga, com a tela escura. Se o carro já está por ali, não sai do lugar.
func come() -> void:
	car.locked = ""
	var me := session.player.global_position
	if car.global_position.distance_to(me) > HERE:
		var slot := _slot_near(me)
		car.park()
		car.place(slot.origin, slot.basis.get_euler().y)
	mark()


## A vaga particular da base mais perto de `p` ou, ocupada, o primeiro lugar livre ao lado dela.
func _slot_near(p: Vector3) -> Transform3D:
	var best: Transform3D
	var far := INF
	for base: Dictionary in Garage.bases():
		var slot: Transform3D = session.world.layout.anchors[base.particular]
		if slot.origin.distance_to(p) < far:
			far = slot.origin.distance_to(p)
			best = slot
	for k: int in [0, 1, -1, 2, -2]:
		var spot := best.translated_local(Vector3(k * ASIDE, 0.0, 0.0))
		if Garage.occupants(spot, VehicleCatalog.half_size(car.kind)).all(func(v: Vehicle) -> bool: return v == car):
			return spot
	return best


## De folga e fora dele, o mapa diz onde o carro ficou.
func mark() -> void:
	if GameState.off_duty and session.driving.car != car:
		WorldRegistry.set_marker(MARKER, car.global_position, {"label": "Seu carro" if car.locked == "" else "Seu carro (retido)", "color": UITheme.TEAL, "near": MARK_NEAR})
	else:
		WorldRegistry.clear_marker(MARKER)
