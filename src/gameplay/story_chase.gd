class_name StoryChase
extends TrafficStop
## Perseguição de uma missão (objetivo "chase", data/police/fugas.json). Quem foge é um personagem, e a cena já começa com
## os dois carros andando: Ventura ao volante, o parceiro no banco do carona.
##
## Por dentro é a de qualquer plantão (CarChase): o cerco, a busca, os trancos, a ordem pelo alto-falante e o que ela
## custa são os mesmos. Mudam as falas, e o fim: não há janela, multa nem prisão aqui. Alcançado, perdido ou deixado em
## paz, a história segue dali, e as flags dizem como foi: "<flag>" (alcancado | escapou | desistiu), "<flag>_como"
## (rendeu, cercado, bateu, achado, risco) e "<flag>_ferido", se ele atropelou alguém.
##
## Ventura cair, ou ser levado para longe no meio, vale como ter perdido o carro de vista. Continuar um jogo salvo
## durante a fuga a recomeça do início.

const DARK := 0.35                       # o corte fica escuro por tanto tempo (s)
const BESIDE_HIM := 19.0                 # parado, espera a viatura chegar a esta distância (m)...
const SLOW := 1.5                        # ... e parar...
const WAIT := 16.0                       # ... por até tanto tempo (s)
const DOCK_LIMIT := 22.0                 # sem achar onde encostar por tanto tempo, para onde estiver (s)
const FADE := 0.7
const TRIES := [0.0, 5.0, 10.0, -5.0, 15.0]      # a largada, um pouco à frente ou atrás, se houver um carro no lugar (m)
const LOOSE_END := 170.0                 # quem foi embora some, longe assim ou fora da vista (m)

var id := ""
var def: Dictionary = {}
var mission: MissionDirector
var result := ""                         # como terminou ("": ainda não)

var _begun := false
var _dark := 0.0                         # segundos que faltam para a imagem abrir
var _over := false                       # a história já sabe como foi
var _lines: Array = []                   # [quem, fala] esperando a vez
var _told: Array[int] = []               # momentos da conversa que já aconteceram
var _asked := ""                         # o que a HUD está pedindo
var _farewell := false                   # já disseram o que havia para dizer com ele parado
var _fade_t := -1.0


## Começa a perseguição `p_id`. Nulo se ela não existir.
static func start(p_mission: MissionDirector, p_id: String) -> StoryChase:
	var d: Variant = PoliceText.node("fugas/" + p_id)
	if not d is Dictionary:
		push_error("[StoryChase] perseguição inexistente: %s" % p_id)
		return null
	var s := StoryChase.new()
	s.name = "Perseguicao"
	s.id = p_id
	s.def = d
	s.texts = "fugas/%s/falas" % p_id
	s.mission = p_mission
	s.director = p_mission.police
	s.road = s.director.road
	s.player = s.director.player
	p_mission.add_child(s)
	return s


func is_running() -> bool:
	return _begun and not _over


# ------------------------------------------------------------------ começo

func _physics_process(delta: float) -> void:
	if _over:
		_see_him_off()
		return
	if not _begun:
		if director.active and director.is_idle() and not DialogueManager.is_active() and not mission.cinematics.is_playing():
			_begin()
		return
	if not Traffic.current.cars.has(other):
		cancel()
		return
	_t += delta
	if _dark > 0.0:
		_dark -= delta
		if _dark <= 0.0:
			EventBus.fade_requested.emit(false, FADE)
	_guide()
	if chase != null:
		_listen()
	_speak()
	match phase:
		Phase.ORDERED:
			if _is_stranded():
				_on_docked()
			elif _t > DOCK_LIMIT:
				trip.dock()
		Phase.WAITING:
			_wait_for_patrol(delta)


## Corta para a rua. O escuro cobre a troca de lugar e deixa o trânsito surgir em volta.
func _begin() -> void:
	_begun = true
	_dark = DARK
	EventBus.fade_requested.emit(true, 0.0)
	_district = String(def.bairro)
	_know_him()
	_place_patrol()
	if not _place_him():
		push_warning("[StoryChase] %s: sem lugar na rua para o carro que foge" % id)
		_conclude_story("escapou")
		return
	fled = true
	checked = true
	_enter(Phase.FLEEING)
	road.take(self)
	chase = CarChase.new()
	add_child(chase)
	chase.ended.connect(_on_chase_ended)
	chase.begin(self)
	_guide()


## Quem foge e o carro dele: o personagem no lugar de quem o sorteio poria ao volante.
func _know_him() -> void:
	var c: Dictionary = def.carro
	var who := String(def.quem)
	file = CarFile.make(String(c.modelo), VehicleCatalog.PAINT_NAMES.find(String(c.cor)), VehicleCatalog.plate_index(String(c.placa)), _district, director.layout)
	file.complaint = ""
	file.late = false
	file.flight = ""
	file.bails = false
	file.leaves = false
	person = file.driver
	person.appearance = Appearance.for_character(who)
	person.first_name = DialogueManager.speaker_name(who)
	person.name_known = true
	person.calm = float(def.calma)
	person.fear = 1.0 - person.calm


func _place_patrol() -> void:
	var from: Dictionary = def.viatura
	var patrol := mission.entities.vehicle(String(from.id))
	var on := _on_road(from)
	var l: RoadNetwork.Lane = on.lane
	var at := l.at(on.s)
	var yaw := CityLayout.yaw_from_dir(l.heading(on.s))
	player.teleport(at, yaw)                 # recomeça o trânsito e a polícia em volta
	patrol.locked = ""
	patrol.repair()
	patrol.set_present(true)
	patrol.place(at + Vector3(0, 0.02, 0), yaw)
	mission.driving.start_at_wheel(patrol, float(from.anda))
	var mate := mission.entities.npc(String(def.parceiro))
	if director.partner.npc != mate:
		director.partner.join(mate)
	director.partner.ride_in(patrol)


func _place_him() -> bool:
	var c: Dictionary = def.carro
	var on := _on_road(def.largada)
	var l: RoadNetwork.Lane = on.lane
	for more: float in TRIES:
		var s := float(on.s) + more
		if s < 4.0 or s > l.length - 4.0:
			continue
		other = Traffic.current.spawn(String(c.modelo), l, s, Roam.new({"kind": String(c.modelo),
			"paint": VehicleCatalog.PAINT_NAMES.find(String(c.cor)), "plate": VehicleCatalog.plate_index(String(c.placa))}))
		if other != null:
			other.v = float(def.largada.anda)
			return true
	return false


## O ponto da rua ({em: [x, z], rumo: [x, z]}): {lane, s}.
func _on_road(place: Dictionary) -> Dictionary:
	var at := Util.vec2(place.em)
	var way := Util.vec2(place.rumo)
	return Traffic.current.net.nearest(Vector3(at.x, 0.0, at.y), Vector3(way.x, 0.0, way.y), 12.0)


## Ele não sai do bairro que conhece.
func brief(flight: Getaway) -> void:
	var at := Util.vec2(def.casa.em)
	flight.home = Vector3(at.x, 0.0, at.y)
	flight.leash = Util.vec2(def.casa.guia)
	flight.local = true
	flight.wind = float(def.folego)


# ------------------------------------------------------------------ o que se diz

## O que a HUD pede.
func _guide() -> void:
	var key := "parado"
	if chase != null:
		key = "busca" if chase.phase == CarChase.Phase.SEARCH else "fuga"
	if key != _asked:
		_asked = key
		MissionManager.set_hint(String(def.avisos[key]).format(file.words(), "{_}"))


## Momentos da conversa: {"em": segundos de fuga} | {"aperto": quanto o cerco já fechou} | {"quando": busca | risco | tranco}.
func _listen() -> void:
	var list: Array = def.conversa
	for i in list.size():
		if _told.has(i) or not _is_time(list[i]):
			continue
		_told.append(i)
		_lines.append_array(list[i].falas)


func _is_time(m: Dictionary) -> bool:
	if m.has("em"):
		return chase.time >= float(m.em) and chase.phase == CarChase.Phase.RUN
	if m.has("aperto"):
		return chase.pressure >= float(m.aperto) and chase.phase == CarChase.Phase.RUN
	match String(m.quando):
		"busca":
			return chase.phase == CarChase.Phase.SEARCH
		"tranco":
			return chase.hits > 0
		"risco":
			return chase.scares >= 2
	return false


func is_speaking() -> bool:
	return not _lines.is_empty() or DialogueManager.is_barking()


## Uma fala de cada vez, depois do rádio. Com "luzes" no fim dela, as da viatura se apagam primeiro.
func _speak() -> void:
	if _lines.is_empty() or DialogueManager.is_barking() or DialogueManager.is_active() or director.radio_net.is_busy():
		return
	var l: Array = _lines.pop_front()
	var who := String(l[0])
	if l.size() > 2 and player.ride != null:
		player.ride.set_siren_mode(Vehicle.Siren.OFF)
	if who != String(def.quem):
		DialogueManager.bark(who, String(l[1]))
	elif npc != null:
		npc.comment(String(l[1]))
	else:
		DialogueManager.bark_as(person.label(), String(l[1]), other.body.awake)


func status_text() -> String:
	return "Procurando onde encostar" if phase == Phase.ORDERED else ""


func record_text() -> String:
	return person.label()


## Não há conversa pela janela: a que importa é outra.
func npc_prompt(_n: NPC) -> String:
	return ""


# ------------------------------------------------------------------ fim

func _after_chase(outcome: String, hidden: PullOver) -> void:
	_lines.clear()
	GameState.set_flag(String(def.flag) + "_como", fled_how)
	if outcome == "parou":
		result = "alcancado"
		_enter(Phase.ORDERED)
		_pull_in(hidden)
		return
	_conclude(_way_out(outcome))
	_conclude_story(outcome)


## Parou: o boneco da malha dá lugar ao personagem.
func _embody() -> void:
	super()
	npc.character_key = String(def.quem)
	npc.display_name = person.label()


## Encostado. Com a viatura parada por perto, dizem o que têm a dizer, e a cena se fecha.
func _wait_for_patrol(delta: float) -> void:
	if _fade_t >= 0.0:
		_fade_t += delta
		if _fade_t > FADE + 0.1:
			_conclude_story(result)
		return
	if _t > 1.2 and car.engine_on:
		car.set_engine(false)
	var wheels := player.ride
	var near := player.global_position.distance_to(car.global_position) < BESIDE_HIM and (wheels == null or wheels.linear_velocity.length() < SLOW)
	if not _farewell:
		if near or _t > WAIT:
			_farewell = true
			_lines.append_array(def.fim.bateu if fled_how == "bateu" else def.fim.parou)
	elif _lines.is_empty() and not DialogueManager.is_barking() and not director.radio_net.is_busy():
		_fade_t = 0.0
		EventBus.fade_requested.emit(true, FADE)


## A história segue: deixa a rua livre e avisa a missão, depois que o resto deste passo terminar.
func _conclude_story(p_result: String) -> void:
	if _over:
		return
	_over = true
	result = p_result
	GameState.set_flag(String(def.flag), result)
	if hurt:
		GameState.set_flag(String(def.flag) + "_ferido")
	if result == "alcancado":
		_clear_street()
	_leave_road()
	_tell.call_deferred()


func _tell() -> void:
	EventBus.chase_finished.emit(id, result)
	if _fade_t >= 0.0 or _dark > 0.0:
		EventBus.fade_requested.emit(false, FADE)


func _leave_road() -> void:
	director.witnesses.release()
	WorldRegistry.clear_marker(MARKER)
	if road.stop == self:
		resolved.emit("")


## Tira da rua o carro e quem estava nele.
func _clear_street() -> void:
	if npc != null and is_instance_valid(npc):
		director.crowd.dismiss(npc)
	npc = null
	if other != null and Traffic.current != null and Traffic.current.cars.has(other):
		Traffic.current.drop(other)
	other = null


## Quem escapou, ou foi deixado em paz, vai embora: o carro some quando Ventura não estiver vendo.
func _see_him_off() -> void:
	if other != null and Traffic.current.cars.has(other) and Traffic.current.sees(other) \
			and other.position().distance_to(player.global_position) < LOOSE_END:
		return
	_clear_street()
	queue_free()


## Teletransporte, cinemática ou queda no meio: vale como tê-lo perdido, a não ser que já estivesse parado.
func cancel() -> void:
	if _over:
		return
	_undo()
	_conclude_story(result if result != "" else "escapou")


## Fim da partida: desfaz sem contar nada a ninguém.
func drop() -> void:
	if not _over:
		_over = true
		_undo()
		if _begun:
			_leave_road()
	_clear_street()
	queue_free()


func _undo() -> void:
	_lines.clear()
	if chase != null:
		chase.cancel()
		chase.queue_free()
		chase = null
	_clear_street()
