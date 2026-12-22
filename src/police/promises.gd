class_name Promises
extends Node
## Promessas que Ventura faz a comerciantes ("passo aqui no fim da tarde"). Valem: no horário
## combinado o lugar aparece no mapa e a pessoa espera na porta. Aparecer rende confiança; não
## aparecer, o contrário. Ficam guardadas com a carreira (GameState.service.promessas).

const FROM := 16.5                    # fim de tarde
const UNTIL := 19.5
const SHOW := 70.0                    # a pessoa espera na porta quando Ventura chega a esta distância
const TICK := 0.5

var director: PoliceDirector

var _accum := 0.0
var _npc: NPC                         # quem está esperando agora
var _of: Dictionary = {}              # a promessa de quem está esperando


func setup(d: PoliceDirector) -> void:
	name = "Promessas"
	director = d


static func list() -> Array:
	return GameState.service.promessas


## Promete voltar à loja no próximo fim de tarde (uma promessa por loja).
func make(shop: Dictionary, person: PersonFile, role: String) -> void:
	for p: Dictionary in list():
		if p.loja == shop.id:
			return
	var c: Vector2 = shop.door_c
	var o: Vector2 = shop.out
	list().append({
		"loja": String(shop.id), "nome": String(shop.title), "papel": role, "genero": person.gender,
		"aparencia": person.appearance.duplicate(true), "porta": [c.x + o.x * 1.1, c.y + o.y * 1.1], "frente": [o.x, o.y],
		"valendo": not is_time(director.hour()),      # prometida já no fim da tarde: vale para o dia seguinte
	})


static func is_time(h: float) -> bool:
	return h >= FROM and h < UNTIL


func _physics_process(delta: float) -> void:
	_accum += delta
	if _accum < TICK or not director.active:
		return
	_accum = 0.0
	var now := is_time(director.hour())
	var due: Dictionary = {}
	for p: Dictionary in list().duplicate():
		if now and bool(p.valendo):
			if not bool(p.get("lembrou", false)):
				p["lembrou"] = true
				EventBus.notify("Fim de tarde: você prometeu passar em %s." % p.nome, "info")
			if due.is_empty():
				due = p
		elif not now:
			if bool(p.get("lembrou", false)):
				_broken(p)
			else:
				p.valendo = true
	if due.is_empty() or MissionManager.is_active():
		_leave()
		return
	var at := _door(due)
	if not WorldRegistry.markers.has("promessa"):
		WorldRegistry.set_marker("promessa", at, {"label": "Prometeu passar aqui", "kind": "point", "color": UITheme.TEAL})
	var d := director.player.global_position.distance_to(at)
	if _npc == null and d < SHOW and director.is_idle():
		_wait_at(due, at)
	elif _npc != null and d > SHOW + 25.0:
		_leave()


func _door(p: Dictionary) -> Vector3:
	return Vector3(float(p.porta[0]), director.layout.surface_height(float(p.porta[0]), float(p.porta[1])), float(p.porta[1]))


func _wait_at(p: Dictionary, at: Vector3) -> void:
	_of = p
	_npc = director.crowd.borrow(p.aparencia, "princesa")
	_npc.take_over(self)
	_npc.display_name = String(p.papel)
	_npc.place(at, CityLayout.yaw_from_dir(Vector3(float(p.frente[0]), 0.0, float(p.frente[1]))))
	_npc.set_pose("arms_crossed")
	_npc.hold()


func _leave() -> void:
	WorldRegistry.clear_marker("promessa")
	if _npc != null and is_instance_valid(_npc) and _npc.busy_by == self:
		director.crowd.dismiss(_npc, false)
	_npc = null
	_of = {}


func npc_prompt(_n: NPC) -> String:
	return "Cumprimentar %s" % String(_of.papel).to_lower() if not _of.is_empty() and director.is_idle() else ""


func npc_interacted(n: NPC, _by: Node) -> void:
	if npc_prompt(n) == "":
		return
	list().erase(_of)
	WorldRegistry.clear_marker("promessa")
	n.rig.pose = "idle"
	n.comment(PoliceText.line("promessa/cumpriu"), String(_of.papel))
	director.apply_outcome("promessa_cumprida", null, "Promessa cumprida em %s" % _of.nome)
	# continua na porta até Ventura se afastar; depois volta ao balcão
	_of = {}
	_npc = null
	var crowd := director.crowd
	var player := director.player
	var t := get_tree().create_timer(6.0, false)
	t.timeout.connect(func() -> void:
		if is_instance_valid(n) and n.busy_by == self:
			if n.global_position.distance_to(player.global_position) > 30.0 and not crowd._in_view(n.global_position):
				crowd.dismiss(n, false)
			else:
				crowd.reattach(n))


func _broken(p: Dictionary) -> void:
	list().erase(p)
	if _of == p:
		_leave()
	WorldRegistry.clear_marker("promessa")
	director.apply_outcome("promessa_quebrada", null, "Promessa não cumprida em %s" % p.nome)
	EventBus.notify("Você não apareceu em %s." % p.nome, "negative")


## Tira de cena quem estava esperando (teletransporte, missão); a promessa continua valendo.
func reset() -> void:
	_leave()
