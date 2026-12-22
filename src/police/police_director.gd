class_name PoliceDirector
extends Node
## Trabalho policial na rua: escolhe quem está na mira do olhar, dá a ordem de parada e cuida do
## que vem depois (abordagem, custódia, viatura de apoio, plateia), aplica as consequências e
## anota tudo na folha de serviço. Uma ocorrência por vez.
##
## Comando: a ação "order" é um verbo só, conforme a situação. "aim" aproxima a câmera para
## observar alguém de longe (roupa, o que está fazendo).

const LOOK_RANGE := 26.0          # alcance do olhar de perto (botão de observar)
const ORDER_RANGE := 20.0         # até onde uma ordem é ouvida
const NEAR_RANGE := 8.0           # sem observar: só quem está à frente, perto
const HINTS := 3                  # primeiras abordagens em que a HUD explica o comando

var world: World
var layout: CityLayout
var crowd: Crowd
var player: Player
var camera_rig: CameraRig
var world_root: Node3D
var radio_net: PoliceRadio
var witnesses: Witnesses
var encounter: Encounter
var custody: Custody
var active := false               # partida em andamento
var target: NPC                   # quem está na mira do olhar
var aiming := false
var last_outcome := ""            # último desfecho (testes e HUD)

var _scan := 0.0
var _level := 0                   # intensidade do que está acontecendo, para a plateia


func setup(w: World, p: Player, cam: CameraRig, c: Crowd) -> void:
	name = "Policia"
	world = w
	layout = w.layout
	player = p
	camera_rig = cam
	crowd = c
	world_root = w.entities_root
	radio_net = PoliceRadio.new()
	add_child(radio_net)
	radio_net.setup(p)
	witnesses = Witnesses.new()
	add_child(witnesses)
	witnesses.setup(c)
	WorldRegistry.world_clock = hour
	EventBus.player_teleported.connect(func(_p: Vector3) -> void: reset())
	EventBus.cinematic_started.connect(func(_id: String) -> void: reset())
	player.died.connect(reset)


## Encerra tudo o que estiver em andamento, sem consequências.
func reset() -> void:
	set_aim(false)
	target = null
	if encounter != null:
		encounter.cancel()
	if custody != null:
		custody.cancel()
	witnesses.release()
	radio_net.clear()


func hour() -> float:
	return world.time_of_day.hour if world.time_of_day != null else 12.0


func radio(id: String, lines: Array) -> void:
	radio_net.say(id, lines)


func is_idle() -> bool:
	return encounter == null and custody == null


## O jogador está no controle, na rua, sem conversa nem cinemática.
func can_act() -> bool:
	return active and player.control_enabled and player.health > 0.0 and not DialogueManager.is_active()


# ------------------------------------------------------------------ olhar e ordem

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("order") and not event.is_echo() and can_act():
		give_order()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not active:
		return
	set_aim(can_act() and Input.is_action_pressed("aim"))
	_scan -= delta
	if _scan <= 0.0 or aiming:
		_scan = 0.12
		target = pick_target() if can_act() else null
	if encounter != null and is_instance_valid(encounter.npc):
		witnesses.watch(encounter.npc.global_position, _level)
	elif custody != null:
		witnesses.watch(custody.npc.global_position, _level)


## Intensidade do que está acontecendo, para a plateia (ver Witnesses).
func set_level(level: int) -> void:
	_level = level


func set_aim(on: bool) -> void:
	if on == aiming:
		return
	aiming = on
	player.aiming = on
	camera_rig.aim = on


## Quem está na mira do olhar: observando, a pessoa mais perto do centro da tela; sem observar, a
## mais próxima à frente. Personagens da história não contam (têm conversa própria).
func pick_target() -> NPC:
	var ray := camera_rig.view_ray()
	var from: Vector3 = ray[0]
	var dir: Vector3 = ray[1]
	var best: NPC = null
	var best_score := INF
	for n in crowd.people_near(player.global_position, LOOK_RANGE if aiming else NEAR_RANGE):
		if n.busy_by != null and (encounter == null or n != encounter.npc) and not (n.busy_by is Witnesses):
			continue
		var p := n.global_position + Vector3(0, 1.0 if n.is_seated() else 1.25, 0)
		var to := p - from
		if to.dot(dir) <= 0.2:
			continue
		var off := to.length() * sin(minf(dir.angle_to(to), PI * 0.5))      # distância até o raio do olhar
		var d := player.global_position.distance_to(n.global_position)
		var score: float
		if aiming:
			if off > 0.75 + d * 0.035:
				continue
			score = off + d * 0.02
		else:
			var flat := Vector3(dir.x, 0, dir.z).normalized()
			var pd := n.global_position - player.global_position
			pd.y = 0.0
			if pd.length() > 0.6 and flat.angle_to(pd.normalized()) > deg_to_rad(38.0):
				continue
			score = d + rad_to_deg(flat.angle_to(pd.normalized())) * 0.08
		if score < best_score and _visible(n):
			best_score = score
			best = n
	return best


func _visible(n: NPC) -> bool:
	var q := PhysicsRayQueryParameters3D.create(player.global_position + Vector3(0, 1.6, 0), n.global_position + Vector3(0, 1.3, 0), 1)
	return player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## O verbo do botão de ordem agora ("" = nada a fazer): a HUD mostra, give_order() executa.
func order_verb() -> String:
	if encounter != null:
		return "Mandar parar" if encounter.phase in [Encounter.Phase.ORDERED, Encounter.Phase.IGNORED] or encounter.mood == "duvida" \
			and encounter.phase == Encounter.Phase.HELD else ""
	if custody != null or target == null:
		return ""
	return "Pedir para parar" if player.global_position.distance_to(target.global_position) <= NEAR_RANGE else "Mandar parar"


func give_order() -> void:
	if encounter != null:
		encounter.order_again()
		return
	if custody != null:
		EventBus.notify("Você já está com %s sob custódia." % custody.person.first_name, "info")
		return
	var n := target if target != null and is_instance_valid(target) else pick_target()
	if n == null or player.global_position.distance_to(n.global_position) > ORDER_RANGE:
		return
	start_encounter(n, player.global_position.distance_to(n.global_position) > NEAR_RANGE)


# ------------------------------------------------------------------ abordagem

## Ficha da pessoa (criada na primeira vez).
func person_for(n: NPC) -> PersonFile:
	if n.person == null:
		if n.citizen_id >= 0 and crowd.routine != null:
			n.person = PersonFile.resident(crowd.routine.citizens, n.citizen_id, n.rig.appearance, hour())
		else:
			n.person = PersonFile.passerby(n.person_seed, n.rig.appearance, n.district, layout)
	return n.person


func start_encounter(n: NPC, firm: bool = false) -> Encounter:
	if not is_idle() or (n.busy_by != null and not (n.busy_by is Witnesses)):
		return null
	witnesses.begin()
	n.busy_by = null
	_level = 0
	encounter = Encounter.new()
	encounter.finished.connect(_on_encounter_finished)
	encounter.custody_requested.connect(_on_custody_requested)
	encounter.fled.connect(_on_fled)
	add_child(encounter)
	encounter.begin(self, n, person_for(n), firm)
	return encounter


func _on_encounter_finished(outcome: String) -> void:
	var e := encounter
	encounter = null
	e.queue_free()
	if outcome != "":
		GameState.service_count("abordagens")
		if not e.has_reason() and not e.found:
			GameState.service_count("sem_motivo")
		if e.searched:
			GameState.service_count("revistas")
		if e.seized:
			GameState.service_count("apreensoes")
		e.person.stops += 1
		e.person.last_polite = e.polite
		GameState.remember_person(e.person.cid, e.polite)
		apply_outcome(outcome, e.person)
	last_outcome = outcome
	witnesses.release()


func _on_custody_requested(justified: bool) -> void:
	var e := encounter
	encounter = null
	GameState.service_count("abordagens")
	if e.searched:
		GameState.service_count("revistas")
	if not justified:
		GameState.service_count("sem_motivo")
	e.person.stops += 1
	GameState.remember_person(e.person.cid, false)
	custody = Custody.new()
	custody.weak = e.searched and not e.has_reason() and String(e.person.issue.get("tipo", "")) == "objeto"
	custody.ended.connect(_on_custody_ended)
	add_child(custody)
	custody.begin(self, e.npc, e.person, justified, e.ground_text())
	e.queue_free()


func _on_custody_ended(outcome: String) -> void:
	var c := custody
	custody = null
	if outcome != "":
		if outcome.begins_with("conducao"):
			GameState.service_count("conducoes")
		apply_outcome(outcome, c.person)
	last_outcome = outcome
	_level = 0
	c.queue_free()
	witnesses.release()


func _on_fled() -> void:
	_on_encounter_finished("")


# ------------------------------------------------------------------ consequências

## Reputação, XP e registro do desfecho (abordagem.json/consequencias), com o peso de quem viu.
func apply_outcome(outcome: String, person: PersonFile, note: String = "") -> void:
	var c: Variant = PoliceText.node("consequencias/" + outcome)
	if not (c is Dictionary):
		push_warning("[PoliceDirector] desfecho sem consequência: %s" % outcome)
		return
	var rep: Dictionary = (c.rep as Dictionary).duplicate()
	var seen := witnesses.peak >= 3
	if seen and c.has("plateia"):
		_add(rep, c.plateia)
	if witnesses.filmed and c.has("filmado"):
		_add(rep, c.filmado)
	var total := 0
	for f: String in rep:
		total += int(rep[f])
		GameState.add_reputation(f, int(rep[f]))
	if int(c.xp) > 0:
		GameState.add_xp(int(c.xp))
	var text := note if note != "" else String(c.registro)
	if person != null and person.name_known:
		text += " · " + person.full_name()
	if witnesses.filmed and (c.has("filmado") or total < 0):
		text += " · filmado por quem passava"
	GameState.service_note(text, place_name(player.global_position), hour(),
		"positivo" if total > 0 else ("negativo" if total < 0 else "neutro"))
	# fora de missão não há pontos de salvamento: guarda a carreira a cada ocorrência
	if not MissionManager.is_active():
		SaveSystem.save_game.call_deferred()


static func _add(into: Dictionary, more: Dictionary) -> void:
	for f: String in more:
		into[f] = int(into.get(f, 0)) + int(more[f])


## "Rua das Amendoeiras, Princesa" ou "Morro do Sabiá".
func place_name(p: Vector3) -> String:
	var id := world.district_at(p)
	var info: Dictionary = world.district_info(id)
	var d := String(info.get("name", ""))
	return d if id == "sabia" else "%s, %s" % [PersonFile.street_near(layout, p), d]
