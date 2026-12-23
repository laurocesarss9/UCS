class_name Accident
extends Node
## Atropelamento. A pessoa cai, consciente, e não levanta sem ajuda. Ventura pode parar, descer e ficar com ela
## até a ambulância estar a caminho, ou ir embora: aí quem estava na rua socorre, e a conta chega para ele.
## Se quem atropelou foi o carro que ele persegue, parar conta a favor, e seguir atrás também pesa.
## Ninguém morre, e o que se vê é só alguém sentado no chão com dor.

signal resolved(outcome: String)

enum Cause { PATROL, PUSHED, FUGITIVE }  # a viatura, um carro que ela jogou em cima da pessoa, o carro em fuga

const MARKER := "acidente"
const NEWS := {Cause.PATROL: "Você atropelou uma pessoa", Cause.PUSHED: "O carro que você empurrou atropelou uma pessoa",
	Cause.FUGITIVE: "O carro em fuga atropelou uma pessoa"}
const FLEE_DIST := 70.0                 # longe assim por FLEE_TIME, foi embora
const FLEE_TIME := 2.0
const STAY := 14.0
const PATIENCE := 50.0                  # sem Ventura por perto, a rua se vira sozinha
const HELP_TIME := 3.4
const GRAVE := 11.0                     # m/s: batida em alta velocidade

var director: PoliceDirector
var player: Player
var victims: Array[Dictionary] = []     # {npc, person, from, to, t, time, spin, helped}
var place := Vector3.ZERO
var grave := false
var cause := Cause.PATROL
var patrol: Vehicle                     # a que Ventura dirigia

var _alone := 0.0
var _away := 0.0
var _help := {}                         # {victim, t, walk}
var _called := false
var _voice := 2.4


func begin(p_director: PoliceDirector, p_cause: Cause) -> void:
	name = "Acidente"
	director = p_director
	player = director.player
	patrol = player.ride
	cause = p_cause
	director.witnesses.begin()
	director.witnesses.lines.assign(PoliceText.node(_path("plateia")))
	if not is_fugitive():
		GameState.service_count("atropelamentos")
	EventBus.notify(NEWS[cause] + ". Pare e preste socorro.", "negative")


## Foi o carro que Ventura persegue?
func is_fugitive() -> bool:
	return cause == Cause.FUGITIVE


## As falas mudam com quem atropelou.
func _path(key: String) -> String:
	return "direcao/%s%s" % ["fuga/" if is_fugitive() else "", key]


## Mais uma pessoa atingida (por qual carro, e a velocidade dele na hora).
func add(n: NPC, car: Vehicle, velocity: Vector3) -> void:
	var space := n.get_world_3d().direct_space_state
	var person := director.person_for(n)
	n.set_umbrella(false)
	n.stand_up()
	director.crowd.detach(n)
	director.crowd.guests.append(n)
	n.busy_by = self
	n.hold()
	var v := Vector3(velocity.x, 0.0, velocity.z)
	var speed := v.length()
	grave = grave or speed > GRAVE
	# cai para a frente e para o lado, fora do caminho do carro, até onde houver lugar
	var side := n.global_position - car.global_position
	side.y = 0.0
	var dir := (v.normalized() * 0.75 + side.slide(v.normalized()).normalized() * 0.65).normalized()
	var to := n.global_position
	for k: float in [1.0, 0.7, 0.4, 0.2]:
		var p := n.global_position + dir * clampf(speed * 0.3, 0.7, 4.6) * k
		var y: Variant = WalkProbe.ground_y(space, p)
		if y != null:
			p.y = float(y)
			if WalkProbe.clear(space, n.global_position, p):
				to = p
				break
	var dist := n.global_position.distance_to(to)
	victims.append({"npc": n, "person": person, "from": n.global_position, "to": to, "t": 0.0, "time": 0.32 + dist * 0.1, "helped": false})
	n.rig.look_target = null
	n.rig.flinch(v.normalized(), 1.0)
	n.rig.pose = "wounded"
	n.rig.mood = "dor"
	AudioManager.play_sfx_3d("batida_leve", n.global_position + Vector3(0, 0.6, 0), clampf(-10.0 + speed * 0.7, -10.0, 0.0), 0.72, 60.0)
	if victims.size() == 1:
		place = to
		WorldRegistry.set_marker(MARKER, to, {"kind": "point", "label": "Socorrer"})


func is_open() -> bool:
	return victims.any(func(d: Dictionary) -> bool: return not d.helped)


func status_text() -> String:
	if not _help.is_empty():
		return "Fique com a pessoa"
	return "Pare a viatura, desça e socorra a pessoa" if player.ride != null else "Socorra a pessoa ferida"


func _physics_process(delta: float) -> void:
	for d in victims:
		_fly(d, delta)
	director.witnesses.watch(place, 2)
	_voice -= delta
	if _voice <= 0.0 and _help.is_empty():
		_voice = 9.0
		for d in victims:
			if not d.helped and not DialogueManager.is_active() and (d.npc as NPC).global_position.distance_to(player.global_position) < 30.0:
				_speak(d, "direcao/queda")
				break
	if not _help.is_empty():
		_step_help(delta)
		return
	var near := player.global_position.distance_to(place)
	_away = _away + delta if near > FLEE_DIST else 0.0
	_alone = _alone + delta if near > STAY or player.ride != null else 0.0
	if _away > FLEE_TIME or _alone > PATIENCE:
		_finish("seguiu_fuga" if is_fugitive() else "fugiu")


func _fly(d: Dictionary, delta: float) -> void:
	if float(d.t) >= 1.0:
		return
	var n: NPC = d.npc
	d.t = minf(1.0, float(d.t) + delta / float(d.time))
	var k := float(d.t)
	var ease := 1.0 - (1.0 - k) * (1.0 - k)
	n.global_position = (d.from as Vector3).lerp(d.to, ease) + Vector3(0, sin(k * PI) * 0.22, 0)


func _speak(d: Dictionary, path: String) -> void:
	(d.npc as NPC).comment(PoliceText.line(path, d.person))


# ------------------------------------------------------------------ socorro

func npc_prompt(n: NPC) -> String:
	if not _help.is_empty() or player.ride != null or DialogueManager.is_active():
		return ""
	return "Socorrer" if victims.any(func(d: Dictionary) -> bool: return d.npc == n and not d.helped and float(d.t) >= 1.0) else ""


func npc_interacted(n: NPC, _by: Node) -> void:
	if npc_prompt(n) == "":
		return
	for d in victims:
		if d.npc == n:
			_help = {"victim": d, "t": 0.0, "walk": 0.0}
	director.gunplay.holster(true)
	player.crouching = false
	player.set_control(false)
	var b := n.global_transform.basis
	var spot := player.global_position
	for s: Vector3 in [b.x * 0.72, -b.x * 0.72, -b.z * 0.8, b.z * 0.72]:
		if n.fits_at(n.global_position + s):
			spot = n.global_position + s
			break
	player.glide_to(spot, 2.8)
	DialogueManager.bark("ventura", PoliceText.line(_path("ventura/socorro")))


func _step_help(delta: float) -> void:
	var d: Dictionary = _help.victim
	_help.walk = float(_help.walk) + delta
	if player.is_gliding() and float(_help.walk) < 1.8:
		return
	player.glide_to(null)
	player.face_towards((d.npc as NPC).global_position)
	player.rig.pose = "tend"
	_help.t = float(_help.t) + delta
	if float(_help.t) > 1.2 and not _called:
		_called = true
		var at := {"na_rua": director.where(place)}
		director.radio("acidente", [["ventura", PoliceText.line(_path("ventura/radio"), null, at)],
			["central", PoliceText.line(_path("central/socorro"), null, at)]])
	if float(_help.t) < HELP_TIME:
		return
	d.helped = true
	_help = {}
	player.rig.pose = "idle"
	player.set_control(player.health > 0.0)
	var gender := Appearance.gender_of((d.npc as NPC).rig.appearance, (d.npc as NPC).person_seed)
	_speak(d, "direcao/vitima_f" if gender == "f" else "direcao/vitima")
	GameState.service_count("socorros")
	_wrap_up()


## Todos atendidos: acabou.
func _wrap_up() -> void:
	if not is_open() and _help.is_empty():
		_finish("socorreu" + ("_fuga" if is_fugitive() else ("_grave" if grave else "")))


## Com mais de uma pessoa no chão, a que Ventura não está socorrendo (`current`: a que o parceiro já escolheu). Nulo: a que
## sobrou é com Ventura.
func spare_victim(current: NPC = null) -> NPC:
	var open := victims.filter(func(d: Dictionary) -> bool: return not d.helped and float(d.t) >= 1.0)
	var mine: Variant = _help.get("victim")
	if current != null and (mine == null or mine.npc != current) and open.any(func(d: Dictionary) -> bool: return d.npc == current):
		return current
	if open.size() < 2 and mine == null:
		return null
	open.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return player.global_position.distance_to((a.npc as NPC).global_position) > player.global_position.distance_to((b.npc as NPC).global_position))
	for d: Dictionary in open:
		if mine == null or d.npc != mine.npc:
			return d.npc
	return null


## O parceiro cuidou desta pessoa.
func helped_by_partner(n: NPC) -> void:
	for d in victims:
		if d.npc == n and not d.helped:
			d.helped = true
			GameState.service_count("socorros")
			_wrap_up()
			return


# ------------------------------------------------------------------ fim

func _finish(outcome: String) -> void:
	if outcome in ["fugiu", "seguiu_fuga"]:
		director.radio("acidente", [["central", PoliceText.line(_path("central/fuga"), null, {"na_rua": director.where(place)})]])
	if outcome == "fugiu" and is_instance_valid(patrol):
		patrol.locked = "Esta viatura foi bloqueada pela Corregedoria até o fim do plantão."
	director.apply_outcome("direcao/" + outcome, null)
	_close()
	var hurt: Array[NPC] = []
	for d in victims:
		(d.npc as NPC).global_position = d.to
		hurt.append(d.npc)
	victims.clear()
	Aftermath.start(director, [], hurt)
	resolved.emit(outcome)


func _close() -> void:
	WorldRegistry.clear_marker(MARKER)
	director.witnesses.release()
	set_physics_process(false)


## Desfaz na hora, sem consequências (teletransporte, fim da partida).
func cancel() -> void:
	if not _help.is_empty():
		player.glide_to(null)
		player.rig.pose = "idle"
		player.set_control(true)
	_close()
	for d in victims:
		if is_instance_valid(d.npc):
			director.crowd.dismiss(d.npc, true)
	victims.clear()
	resolved.emit("")
