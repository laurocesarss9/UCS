class_name Garage
extends Node
## Garagem das bases: o quadro de chaves na parede, os veículos dele (data/vehicles/garagem.json), qual foi escolhido e o
## que cada patente libera. A escolha mora em GameState.garagem, com a carreira, e é uma só para as duas bases.
##
## Fica fora um veículo do quadro por vez: pegar outras chaves recolhe o que estava na rua e põe o novo, consertado, na vaga
## de saída daquela base. As viaturas e as motos do pátio não passam por aqui: seguem livres para quem chegar nelas.

signal opened(base: Dictionary)          # Ventura foi ao quadro desta base: é hora da tela

const PATH := "res://data/vehicles/garagem.json"
const MARKER := "garagem"
const BOARD := Vector3(0.0, 1.4, -0.36)  # onde se mexe no quadro, visto da parede: à frente dela, que tapa a vista (m)
const REACH := 0.9                       # tamanho dessa pega (m)
const BESIDE := 0.3                      # folga em volta de quem está na vaga de saída (m)
const AT_HOME := 1.5                     # um carro a menos que isto da vaga de outro está nela (m)
const FINE := 96.0                       # estado daqui para cima: não há o que consertar (de 100)
const PARTNER := 25.0                    # o parceiro a menos que isto se junta a Ventura na hora da troca (m)
const MARK_NEAR := 60.0                  # a esta distância, a marca do veículo aparece também na tela (m)

static var _data: Dictionary = {}

var session: GameSession

var _asked := ""                         # missão em andamento da última conta de mission_drives()
var _drives := false


func setup(s: GameSession) -> void:
	name = "Garagem"
	session = s
	for base: Dictionary in bases():
		var it := Interactable.create("quadro_" + String(base.id), "Abrir o quadro de chaves", REACH)
		it.position = _anchor(base.quadro) * BOARD
		it.available_provider = session.police.is_idle
		it.interacted.connect(func(_by: Node) -> void: opened.emit(base))
		add_child(it)
	EventBus.rank_changed.connect(_on_rank_changed)
	EventBus.player_spawned.connect(_unmark)
	MissionManager.mission_started.connect(func(_id: String) -> void: _unmark())
	session.driving.entered.connect(func(_car: Vehicle) -> void: _unmark())


# ------------------------------------------------------------------ dados e escolha


static func data() -> Dictionary:
	if _data.is_empty():
		_data = Util.load_json(PATH)
	return _data


## Os veículos do quadro, na ordem em que aparecem nele: {id, veiculo, nome, artigo, patente, texto}.
static func fleet() -> Array:
	return data().frota


static func item(id: String) -> Dictionary:
	for it: Dictionary in fleet():
		if it.id == id:
			return it
	return {}


## O último escolhido. Quem nunca escolheu, ou guardou uma escolha que já não existe, sai com a viatura.
static func chosen() -> Dictionary:
	var it := item(GameState.garagem)
	return it if not it.is_empty() and is_open(it) else item(data().padrao)


## A patente de Ventura já libera este veículo?
static func is_open(it: Dictionary) -> bool:
	return GameState.has_rank(it.patente)


## As bases que têm quadro de chaves: {id, nome, patio, quadro, saida}.
static func bases() -> Array:
	return data().bases


## O meio do pátio de cada uma, no mundo: é de onde se mede quem chegou à base.
static func yards(layout: CityLayout) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for base: Dictionary in bases():
		if layout.anchors.has(base.patio):
			out.append((layout.anchors[base.patio] as Transform3D).origin)
		for poi: Dictionary in layout.pois:
			if poi.id == base.patio:
				out.append(poi.position)
	return out


## O nome no começo de uma frase: "A picape".
static func subject(it: Dictionary) -> String:
	return "%s %s" % [String(it.artigo).to_upper(), String(it.nome).to_lower()]


func vehicle(it: Dictionary) -> Vehicle:
	return session.entities.vehicle(it.veiculo)


# ------------------------------------------------------------------ onde está cada um

func is_out(it: Dictionary) -> bool:
	return vehicle(it).visible


## Onde ele está agora, para a ficha: guardado, na vaga de saída de uma base ou na rua tal.
func place_of(it: Dictionary) -> String:
	if not is_out(it):
		return "Na garagem"
	var at := vehicle(it).global_position
	for base: Dictionary in bases():
		if at.distance_to(_anchor(base.saida).origin) < AT_HOME:
			return "Na vaga de saída da %s" % base.nome
	return "Na rua: " + session.police.place_name(at)


## A ficha de cada veículo do quadro desta base, na ordem dele: é o que a tela mostra (GarageMenu).
func sheets(base: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it: Dictionary in fleet():
		var v := vehicle(it)
		var note := "Vai para a vaga de saída do pátio." if not is_out(it) else "Volta para a vaga de saída do pátio."
		if v.condition < FINE:
			note = note.replace(".", ", já consertad%s." % it.artigo)
		for other: Dictionary in fleet():
			if other != it and is_out(other):
				note += " %s volta para a garagem." % subject(other)
		out.append({"id": it.id, "name": it.nome, "text": it.texto, "kind": v.kind, "color": v.color, "plate": v.plate,
			"seats": range(4).filter(v.has_seat).size(), "prisoner": v.has_rear(), "lanes": VehicleCatalog.is_moto(v.kind),
			"condition": v.condition, "place": place_of(it), "chosen": it == chosen(),
			"rank": "" if is_open(it) else str(it.patente), "why_not": why_not(it, base), "note": note})
	return out


# ------------------------------------------------------------------ pegar as chaves

## Por que as chaves deste não saem do quadro desta base agora. Vazio: é só pegar.
func why_not(it: Dictionary, base: Dictionary) -> String:
	if not session.police.on_duty():
		return "De folga, as chaves ficam no quadro"
	if not is_open(it):
		return "Liberada a partir de %s" % it.patente if it.artigo == "a" else "Liberado a partir de %s" % it.patente
	if mission_drives():
		return "A missão em andamento conta com a viatura: a troca fica para depois dela"
	for v in _on_slot(it, base):
		if not _can_go_home(v):
			return "Há um veículo na vaga de saída. Tire-o de lá primeiro"
	return ""


## Tira as chaves do quadro: o veículo vai para a vaga de saída desta base e o que estava fora volta para a garagem.
## Devolve se deu certo.
func take(id: String, base: Dictionary) -> bool:
	var it := item(id)
	if it.is_empty() or why_not(it, base) != "":
		return false
	var partner := session.police.partner
	if partner.npc != null and partner.distance() < PARTNER:
		partner.regroup()                        # ele pode estar na vaga, ou ainda descendo do carro que vai embora
	for other: Dictionary in fleet():
		vehicle(other).reset()
	for v in _on_slot(it, base):
		v.reset()
	session.own_car.restore()                    # se era o carro dele que estava na vaga, foi para casa sem conserto
	var slot := _anchor(base.saida)
	var car := vehicle(it)
	car.locked = ""
	car.place(slot.origin, slot.basis.get_euler().y)
	car.set_present(true)
	GameState.garagem = id
	WorldRegistry.set_marker(MARKER, slot.origin, {"label": it.nome, "color": UITheme.ACCENT, "near": MARK_NEAR})
	EventBus.notify("%s está na vaga de saída do pátio." % subject(it), "objective")
	if not MissionManager.is_active():
		SaveSystem.save_game.call_deferred()
	return true


## A missão em andamento cita um veículo do quadro? Então é ela que cuida da frota: põe, tranca e espera por ele.
func mission_drives() -> bool:
	if _asked != MissionManager.active_id:
		_asked = MissionManager.active_id
		var text := JSON.stringify(MissionManager.active_mission())
		_drives = fleet().any(func(it: Dictionary) -> bool: return text.contains('"%s"' % it.veiculo))
	return _drives


## Começo de plantão: o último escolhido espera no meio-fio, no lugar dele no mapa. Devolve qual é.
func start_shift() -> Dictionary:
	var it := chosen()
	vehicle(it).set_present(true)
	return it


## Quem ocupa, na vaga de saída, o lugar em que este ficaria. Os do quadro não contam: saem de lá de qualquer jeito.
func _on_slot(it: Dictionary, base: Dictionary) -> Array[Vehicle]:
	return occupants(_anchor(base.saida), VehicleCatalog.half_size(vehicle(it).kind)).filter(func(v: Vehicle) -> bool:
		return not fleet().any(func(f: Dictionary) -> bool: return vehicle(f) == v))


## Os veículos em cima de uma vaga, para quem tem estas meias medidas.
static func occupants(slot: Transform3D, half: Vector3) -> Array[Vehicle]:
	var out: Array[Vehicle] = []
	for m in RoadMover.near(slot.origin, half.z):
		var v := m.owner as Vehicle
		if v == null:
			continue
		for k in 15:
			if m.covers(slot * Vector3((k % 3 - 1) * half.x, 0.0, (k / 3 - 2) * 0.5 * half.z), BESIDE):
				out.append(v)
				break
	return out


## Um veículo do pátio volta sozinho para a vaga dele, se ninguém parou lá. Os outros, só quem dirige tira.
func _can_go_home(v: Vehicle) -> bool:
	if not session.entities.vehicles.values().has(v):
		return false
	return RoadMover.near(v.home(), AT_HOME).all(func(m: RoadMover) -> bool: return m.owner == v or m.gap(v.home()) > AT_HOME)


func _anchor(id: String) -> Transform3D:
	return session.world.layout.anchors[id]


func _unmark() -> void:
	WorldRegistry.clear_marker(MARKER)


## Quem acaba de ser promovido fica sabendo o que o quadro passou a oferecer.
func _on_rank_changed(rank: String) -> void:
	for it: Dictionary in fleet():
		if it.patente == rank:
			EventBus.notify("%s está liberada no quadro de chaves da base." % subject(it) if it.artigo == "a"
				else "%s está liberado no quadro de chaves da base." % subject(it), "positive")
