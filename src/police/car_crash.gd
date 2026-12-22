class_name CarCrash
extends Node
## Batida da viatura num carro do trânsito. O motorista desce, olha o estrago e espera Ventura. Assumir, mandar
## para a perícia, empurrar a culpa ou ir embora: cada saída muda o que pensam dele. A caminho de um chamado,
## com a sirene ligada, basta avisar a Central.

signal resolved(outcome: String)

const MARKER := "batida"
const DIALOGUE := "batida"
const FLEE_DIST := 75.0
const FLEE_TIME := 1.5
const PATIENCE := 50.0                  # sem Ventura por perto, o motorista desiste e liga ele mesmo
const STAY := 16.0
const DAZED := 9.0                      # m/s: o motorista sai tonto

enum Phase { STOPPING, OUT, WAITING, TALKING, BACK }

var director: PoliceDirector
var player: Player
var other: TrafficCar
var car: Vehicle                        # a viatura
var npc: NPC
var person: PersonFile
var phase := Phase.STOPPING
var strength := 0.0
var with_siren := false
var was_still := false

var _t := 0.0
var _away := 0.0
var _alone := 0.0
var _asked := false
var _outcome := ""
var _wreck: Vehicle
var _lines := {}
var _def := {}


func begin(p_director: PoliceDirector, p_other: TrafficCar, p_car: Vehicle, p_strength: float) -> void:
	name = "Batida"
	director = p_director
	player = director.player
	other = p_other
	car = p_car
	strength = p_strength
	with_siren = car.siren_on
	was_still = other.was_still
	other.tended = true
	_wreck = other.body.awake
	director.witnesses.begin()
	director.witnesses.lines.assign(PoliceText.node("direcao/plateia_batida"))
	DialogueManager.choice_made.connect(_on_choice)
	DialogueManager.finished.connect(_on_talk_over)
	DialogueManager.stopped.connect(_on_talk_over)


func add(more: float) -> void:
	strength = maxf(strength, more)


func place() -> Vector3:
	return _wreck.global_position if is_instance_valid(_wreck) else player.global_position


func status_text() -> String:
	match phase:
		Phase.WAITING, Phase.OUT:
			return "Pare, desça e fale com o motorista" if player.ride != null else "Fale com o motorista"
	return ""


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_wreck):
		_finish("")
		return
	_t += delta
	director.witnesses.watch(place(), 1)
	match phase:
		Phase.STOPPING:
			if _wreck.is_parked() and _t > 1.0 or _t > 6.0:
				_step_out()
		Phase.OUT:
			if not npc.is_walking() or _t > 6.0:
				phase = Phase.WAITING
				npc.hold(_wreck.global_position)
				npc.rig.pose = "palms" if strength < DAZED else "tired"
		Phase.WAITING:
			if player.global_position.distance_to(npc.global_position) < 7.0 and player.ride == null:
				npc.face_point(player.global_position)
				npc.rig.look_target = player.head_position()
		Phase.BACK:
			if not npc.is_walking() or _t > 7.0:
				_drive_off()
			return
	if phase != Phase.TALKING:
		_watch_leaving(delta)


## O motorista abre a porta e vai olhar onde amassou.
func _step_out() -> void:
	phase = Phase.OUT
	_t = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(other.number) + 77
	var district := director.world.district_at(place())
	district = district if district != "" else "princesa"
	person = PersonFile.passerby(int(rng.randi()), Appearance.random(rng, district), district, director.layout)
	npc = director.crowd.borrow(person.appearance, district)
	npc.person = person
	npc.person_seed = person.seed
	npc.busy_by = self
	var at := _wreck.door_point(0)
	at.y = director.layout.surface_height(at.x, at.z)
	var side := signf(_wreck.to_local(at).x)
	npc.place(at, CityLayout.yaw_from_dir(_wreck.global_transform.basis.x * side))
	_wreck.swing_door(0)
	_wreck.manned = false
	npc.rig.mood = "irritado" if strength < DAZED else "dor"
	var local := _wreck.to_local(car.global_position)
	var spot := at
	for z: float in [signf(local.z) * _wreck.dims.z * 0.34, signf(local.z) * _wreck.dims.z * 0.18]:
		var p := _wreck.global_transform * Vector3((_wreck.dims.x * 0.5 + 0.6) * side, 0.0, z)
		p.y = director.layout.surface_height(p.x, p.z)
		if npc.fits_at(p):
			spot = p
			break
	npc.walk_path(PackedVector3Array([at, spot]), false, 1.3)
	WorldRegistry.set_marker(MARKER, spot, {"kind": "point", "label": "Motorista"})
	var kind := "tonto" if strength >= DAZED else ("desce_parado" if was_still else ("desce_sirene" if with_siren else "desce"))
	npc.comment(PoliceText.line("direcao/batida/" + kind, person))


## Ventura foi embora? A caminho de um chamado e com a sirene, é aviso; senão, é fuga.
func _watch_leaving(delta: float) -> void:
	var d := player.global_position.distance_to(place())
	_away = _away + delta if d > FLEE_DIST else 0.0
	_alone = _alone + delta if d > STAY else 0.0
	if _away < FLEE_TIME and _alone < PATIENCE:
		return
	var at := {"na_rua": director.where(place())}
	if car.siren_on and director.calls.state == CallDirector.State.ACTIVE:
		director.radio("batida", [["ventura", PoliceText.line("direcao/ventura/batida_chamado", null, at)],
			["central", PoliceText.line("direcao/central/batida_chamado", null, at)]])
		_end("batida_chamado")
		return
	director.radio("batida", [["central", PoliceText.line("direcao/central/batida_fuga", null, at)]])
	_end("batida_fugiu")


# ------------------------------------------------------------------ conversa

func npc_prompt(_n: NPC) -> String:
	if phase not in [Phase.OUT, Phase.WAITING] or player.ride != null or DialogueManager.is_active():
		return ""
	return person.format("Falar com {o} motorista")


func npc_interacted(n: NPC, _by: Node) -> void:
	if npc_prompt(n) == "":
		return
	phase = Phase.TALKING
	WorldRegistry.clear_marker(MARKER)
	npc.hold(player.global_position)
	npc.rig.pose = "idle"
	player.face_towards(npc.global_position)
	director.gunplay.holster(true)
	var kind := "fala_parado" if was_still else ("fala_sirene" if with_siren else "fala")
	_lines = {"start": {"speaker": "pessoa", "text": PoliceText.line("direcao/batida/" + kind, person), "next": "hub"}}
	_build_hub()
	_def = {"start": "start", "speakers": {"pessoa": {"name": person.label()}}, "lines": _lines}
	DialogueManager.start_inline(DIALOGUE, _def, {"pessoa": npc, "ventura": player})


func _build_hub() -> void:
	var list: Array = []
	if not _asked:
		list.append({"text": person.format("Perguntar se {ele} se machucou"), "act": "perguntar"})
	list.append({"text": "Assumir a culpa e registrar o conserto", "act": "assumir"})
	list.append({"text": "Anotar tudo e deixar com a perícia", "act": "registrar"})
	list.append({"text": person.format("Dizer que a culpa foi {dele}"), "act": "empurrar"})
	for c: Dictionary in list:
		c["next"] = "resposta"
	_lines["hub"] = {"speaker": "", "text": PoliceText.line("direcao/batida/gesto", person), "choices": list}


func _on_choice(id: String, c: Dictionary) -> void:
	if id != DIALOGUE or phase != Phase.TALKING:
		return
	var act := String(c.get("act", ""))
	var last := "end"
	match act:
		"perguntar":
			_asked = true
			last = "hub"
		"assumir", "registrar", "empurrar":
			_outcome = {"assumir": "batida_assumiu", "registrar": "batida_registrou", "empurrar": "batida_empurrou"}[act]
	var path := act + ("_sirene" if act == "empurrar" and with_siren else "")
	_lines["resposta"] = {"speaker": "ventura", "text": PoliceText.line("direcao/ventura/batida_" + path, person), "next": "r2"}
	_lines["r2"] = {"speaker": "pessoa", "text": PoliceText.line("direcao/batida/" + ("tonto_responde" if act == "perguntar" and strength >= DAZED else path), person),
		"next": last}
	if act == "assumir":
		_lines["r2"]["moods"] = {"pessoa": "alivio"}
	_build_hub()


func _on_talk_over(id: String) -> void:
	if id != DIALOGUE or phase != Phase.TALKING:
		return
	if _outcome == "":
		phase = Phase.WAITING                 # a conversa foi interrompida: continua esperando
		_t = 0.0
		return
	_end(_outcome)


# ------------------------------------------------------------------ fim

## Desfecho decidido: o motorista volta para o carro e vai embora (ou espera o guincho, se não anda mais).
func _end(outcome: String) -> void:
	_outcome = outcome
	director.apply_outcome("direcao/" + outcome, person)
	WorldRegistry.clear_marker(MARKER)
	director.witnesses.release()
	if npc == null:
		_drive_off()
		return
	phase = Phase.BACK
	_t = 0.0
	npc.held = false
	npc.rig.look_target = null
	npc.rig.mood = ""
	if _wreck.condition <= Traffic.WRECK:
		npc.comment(PoliceText.line("direcao/batida/guincho", person))
		_drive_off()
		return
	var door := _wreck.door_point(0)
	door.y = director.layout.surface_height(door.x, door.z)
	npc.walk_path(PackedVector3Array([npc.global_position, door]), false, 1.3)


func _drive_off() -> void:
	if npc != null:
		if _wreck.condition <= Traffic.WRECK:
			director.crowd.reattach(npc)
		else:
			_wreck.swing_door(0)
			_wreck.manned = true
			director.crowd.dismiss(npc, false)
		npc = null
	_finish(_outcome)


func _finish(outcome: String) -> void:
	set_physics_process(false)
	other.tended = false
	other.calm_t = 0.0
	WorldRegistry.clear_marker(MARKER)
	resolved.emit(outcome)


## Desfaz na hora, sem consequências.
func cancel() -> void:
	director.witnesses.release()
	if npc != null and is_instance_valid(npc):
		director.crowd.dismiss(npc, false)
		npc = null
	_finish("")
