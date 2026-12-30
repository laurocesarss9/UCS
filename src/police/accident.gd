class_name Accident
extends Node
## Alguém atropelado, ou derrubado de uma moto. A pessoa cai, consciente, e não levanta sem ajuda. Ventura pode parar,
## descer e ficar com ela até a ambulância estar a caminho, ou ir embora: aí quem estava na rua socorre, e a conta chega
## para ele. Se quem fez isso foi o carro que ele persegue, ou se quem fugia caiu sozinho da moto, parar conta a favor, e ir
## embora também pesa. Ninguém morre, e o que se vê é só alguém sentado no chão com dor.
##
## Quem caiu de uma moto fica de capacete: quem o tira é o socorrista (Aftermath).

signal resolved(outcome: String)

## A viatura, um carro que ela jogou em cima da pessoa, o carro em fuga, ou o tombo de quem fugia de moto.
enum Cause { PATROL, PUSHED, FUGITIVE, SLIP }

const MARKER := "acidente"
## O aviso na tela: com quem estava a pé e com quem estava de moto. {O_carro} = "O carro" ou "A moto" que atingiu a pessoa.
const NEWS := {Cause.PATROL: ["Você atropelou uma pessoa", "Você derrubou uma pessoa da moto"],
	Cause.PUSHED: ["{O_carro} que você empurrou atropelou uma pessoa", "{O_carro} que você empurrou derrubou uma pessoa da moto"],
	Cause.FUGITIVE: ["{O_carro} em fuga atropelou uma pessoa", "{O_carro} em fuga derrubou uma pessoa da moto"],
	Cause.SLIP: ["", "Quem fugia caiu da moto"]}
## Onde ficam as falas de cada caso (direcao.json) e como terminam: Ventura socorreu, ou foi embora.
const VOICES := {Cause.PATROL: "", Cause.PUSHED: "", Cause.FUGITIVE: "fuga/", Cause.SLIP: "caiu/"}
const HELPED := {Cause.PATROL: "socorreu", Cause.PUSHED: "socorreu", Cause.FUGITIVE: "socorreu_fuga", Cause.SLIP: "socorreu_caiu"}
const LEFT := {Cause.PATROL: "fugiu", Cause.PUSHED: "fugiu", Cause.FUGITIVE: "seguiu_fuga", Cause.SLIP: "deixou_caiu"}
const FLEE_DIST := 70.0                 # longe assim por FLEE_TIME, foi embora
const FLEE_TIME := 2.0
const STAY := 14.0
const PATIENCE := 50.0                  # sem Ventura por perto, a rua se vira sozinha
const HELP_TIME := 3.4
const GRAVE := 11.0                     # m/s: batida em alta velocidade
const SKID := Vector2(0.45, 7.5)        # quem cai de uma moto escorrega tantos metros por m/s, até tantos
const ASIDE := 1.75                     # e para a pelo menos isto do meio do caminho de quem bateu (m)
const DAZED := 0.6                      # caído, até se sentar (s)

var director: PoliceDirector
var player: Player
var victims: Array[Dictionary] = []     # {npc, person, from, to, t, time, hop, helped} e, de moto, {bike, rest, why}
var place := Vector3.ZERO
var grave := false
var cause := Cause.PATROL
var patrol: Vehicle                     # a que Ventura dirigia (de folga, o carro dele)

var _first := PoliceText.CAR            # a primeira pessoa estava a pé (CAR) ou de moto (MOTO): é dela que se fala
var _alone := 0.0
var _away := 0.0
var _help := {}                         # {victim, t, walk}
var _called := false
var _voice := 2.4


## `car`: o que atingiu a pessoa (nulo: nada). `from_bike`: ela estava numa moto (add_rider), e não a pé (add).
func begin(p_director: PoliceDirector, p_cause: Cause, car: Vehicle, from_bike: bool) -> void:
	name = "Acidente"
	director = p_director
	player = director.player
	cause = p_cause
	patrol = car if cause == Cause.PATROL else player.ride
	_first = PoliceText.MOTO if from_bike else PoliceText.CAR
	director.witnesses.begin()
	director.witnesses.lines.assign(PoliceText.fitting(PoliceText.node(_path("plateia")), _first))
	if not is_fugitive() and not from_bike:
		GameState.service_count("atropelamentos")
	EventBus.notify(String(NEWS[cause][int(from_bike)]).format({"O_carro": "A moto" if car is Motorcycle else "O carro"}) \
		+ ". Pare e preste socorro.", "negative")


## Aconteceu por causa de quem Ventura persegue, e não por causa dele?
func is_fugitive() -> bool:
	return cause == Cause.FUGITIVE or cause == Cause.SLIP


## As falas mudam com quem fez aquilo.
func _path(key: String) -> String:
	return "direcao/" + String(VOICES[cause]) + key


## E com como a pessoa estava, a pé ou de moto.
func _line(key: String, words: Dictionary = {}) -> String:
	return PoliceText.line(_path(key), null, words.merged({"veiculo": _first}))


## Mais uma pessoa atingida, a pé (por qual carro, e a velocidade dele na hora).
func add(n: NPC, car: Vehicle, velocity: Vector3) -> void:
	n.set_umbrella(false)
	n.stand_up()
	director.crowd.detach(n)
	director.crowd.guests.append(n)
	var v := Vector3(velocity.x, 0.0, velocity.z)
	var speed := v.length()
	# cai para a frente e para o lado, fora do caminho do carro, até onde houver lugar
	var side := n.global_position - car.global_position
	side.y = 0.0
	var dir := (v.normalized() * 0.75 + side.slide(v.normalized()).normalized() * 0.65).normalized()
	var to := _landing(n, [dir * clampf(speed * 0.3, 0.7, 4.6)])
	_lay(n, speed, {"to": to, "time": 0.32 + n.global_position.distance_to(to) * 0.1, "hop": 0.22})
	n.rig.flinch(v.normalized(), 1.0)
	n.rig.pose = "wounded"


## Quem ia na moto `c` e foi ao chão com ela, com ou sem alguém bater (`car`). Escorrega no rumo em que vinha até sair do
## caminho de quem bateu. `why`: o que tem a contar depois de socorrido (caminho em PoliceText), se fugia.
func add_rider(n: NPC, c: TrafficCar, car: Vehicle, why: String = "") -> void:
	var moto := c.body.awake as Motorcycle
	var color := moto.helmet_color()
	if n.seating != null:
		n.stand_free()
	else:
		n.rig.perch = moto.seat(0).y / n.rig.scale.y
		n.rig.pose = "pilot"
		n.rig.step(1.0)                      # onde o boneco da malha estava, do jeito que estava
	n.rig.wear_helmet(true, color)
	var at := moto.to_global(Vector3(0.0, 0.0, moto.seat(0).z))
	at.y = director.layout.floor_at(at)
	n.place(at, moto.rotation.y, false)
	n.rig.pose = "tumble"
	c.tended = true                          # a moto fica onde caiu enquanto isto não acabar
	var v := moto.threw * Vector3(1, 0, 1)
	var speed := v.length()
	var dir := v / speed if speed > 0.5 else -moto.global_transform.basis.z * Vector3(1, 0, 1)
	var ahead := dir * clampf(speed * SKID.x, 0.5, SKID.y)
	var to := _landing(n, _ways_aside(at + ahead, ahead, dir, car))
	var blow := (car.linear_velocity - moto.threw).length() if car != null else 0.0
	_lay(n, maxf(speed, blow), {"to": to, "time": clampf(2.0 * at.distance_to(to) / maxf(speed, 4.0), 0.4, 1.3), "hop": 0.1,
		"bike": c, "rest": DAZED, "why": why})


## De um lado e do outro do caminho de `car`; primeiro, o mais perto (no meio, a direita: é onde fica a calçada).
func _ways_aside(p: Vector3, ahead: Vector3, dir: Vector3, car: Vehicle) -> Array[Vector3]:
	var way := car.linear_velocity * Vector3(1, 0, 1) if car != null else Vector3.ZERO
	way = way.normalized() if way.length() > 1.0 else dir
	var right := Vector3(-way.z, 0.0, way.x)
	var off := (p - car.global_position).dot(right) if car != null else 0.0
	var side := 1.0 if off > -0.35 else -1.0
	return [ahead + right * (side * maxf(absf(off), ASIDE) - off), ahead - right * (side * ASIDE + off)]


## Aonde chega quem cai numa destas direções (`ways`, por ordem de preferência), sem atravessar nada nem sair do chão.
func _landing(n: NPC, ways: Array[Vector3]) -> Vector3:
	var space := n.get_world_3d().direct_space_state
	var from := n.global_position
	for k: float in [1.0, 0.7, 0.4, 0.2]:
		for way in ways:
			var p := from + way * k
			var y: Variant = WalkProbe.ground_y(space, p)
			if y != null:
				p.y = float(y)
				if WalkProbe.clear(space, from, p):
					return p
	return from


## A pessoa vai para o chão. `speed`: a da batida; `how`: para onde e como (ver victims).
func _lay(n: NPC, speed: float, how: Dictionary) -> void:
	n.busy_by = self
	n.hold()
	grave = grave or speed > GRAVE
	victims.append({"npc": n, "person": director.person_for(n), "from": n.global_position, "t": 0.0, "helped": false}.merged(how))
	n.interactable.interact_priority = 1         # antes de qualquer porta de carro ali do lado
	n.rig.look_target = null
	n.rig.mood = "dor"
	AudioManager.play_sfx_3d("batida_leve", n.global_position + Vector3(0, 0.6, 0), clampf(-10.0 + speed * 0.7, -10.0, 0.0), 0.72, 60.0)
	if victims.size() == 1:
		place = how.to
		WorldRegistry.set_marker(MARKER, place, {"kind": "point", "label": "Socorrer"})


func is_open() -> bool:
	return victims.any(func(d: Dictionary) -> bool: return not d.helped)


func title() -> String:
	return "QUEDA DE MOTO" if _first == PoliceText.MOTO else "ATROPELAMENTO"


func status_text() -> String:
	if not _help.is_empty():
		return "Fique com a pessoa"
	if player.ride == null:
		return "Socorra a pessoa ferida"
	return "Pare %s, desça e socorra a pessoa" % ("a viatura" if director.on_duty() else "o carro")


func _physics_process(delta: float) -> void:
	for d in victims:
		_fly(d, delta)
	director.witnesses.watch(place, 2)
	_voice -= delta
	if _voice <= 0.0 and _help.is_empty():
		_voice = 9.0
		for d in victims:
			if not d.helped and not DialogueManager.is_active() and (d.npc as NPC).global_position.distance_to(player.global_position) < 30.0:
				_speak(d, "direcao/queda", _words(d))
				break
	if not _help.is_empty():
		_step_help(delta)
		return
	var near := player.global_position.distance_to(place)
	_away = _away + delta if near > FLEE_DIST else 0.0
	_alone = _alone + delta if near > STAY or player.ride != null else 0.0
	if _away > FLEE_TIME or _alone > PATIENCE:
		_finish(LEFT[cause])


func _fly(d: Dictionary, delta: float) -> void:
	var n: NPC = d.npc
	if float(d.t) >= 1.0:
		if d.has("rest") and float(d.rest) > 0.0:
			d.rest = float(d.rest) - delta
			if float(d.rest) <= 0.0:
				n.rig.pose = "wounded"
		return
	d.t = minf(1.0, float(d.t) + delta / float(d.time))
	var k := float(d.t)
	var ease := 1.0 - (1.0 - k) * (1.0 - k)
	n.global_position = (d.from as Vector3).lerp(d.to, ease) + Vector3(0, sin(k * PI) * float(d.hop), 0)


func _speak(d: Dictionary, path: String, words: Dictionary) -> void:
	(d.npc as NPC).comment(PoliceText.line(path, d.person, words))


func _words(d: Dictionary) -> Dictionary:
	return {"veiculo": PoliceText.MOTO if d.has("bike") else PoliceText.CAR}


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
	DialogueManager.bark("ventura", _line("ventura/socorro", _words(_help.victim)))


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
		director.radio("acidente", [["ventura", _line("ventura/radio", at)], ["central", _line("central/socorro", at)]])
	if float(_help.t) < HELP_TIME:
		return
	d.helped = true
	_help = {}
	player.rig.pose = "idle"
	player.set_control(player.health > 0.0)
	if str(d.get("why", "")) != "":
		_speak(d, d.why, CarFile.of(d.bike, "princesa", director.layout).words())
	else:
		var gender := Appearance.gender_of((d.npc as NPC).rig.appearance, (d.npc as NPC).person_seed)
		_speak(d, "direcao/vitima_f" if gender == "f" else "direcao/vitima", _words(d))
	GameState.service_count("socorros")
	_wrap_up()


## Todos atendidos: acabou.
func _wrap_up() -> void:
	if not is_open() and _help.is_empty():
		_finish(String(HELPED[cause]) + ("_grave" if grave and not is_fugitive() else ""))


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
	if outcome == LEFT[cause]:
		director.radio("acidente", [["central", _line("central/fuga", {"na_rua": director.where(place)})]])
	if outcome == "fugiu" and is_instance_valid(patrol):
		patrol.locked = "Esta viatura foi bloqueada pela Corregedoria até o fim do plantão." if director.on_duty() \
			else "O carro ficou retido para a perícia até a próxima folga."
	director.apply_outcome("direcao/" + outcome, null, "", _first)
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
	for d in victims:
		if is_instance_valid(d.npc):
			(d.npc as NPC).interactable.interact_priority = 0
		if d.has("bike"):
			(d.bike as TrafficCar).tended = false        # o guincho leva, quando ninguém estiver vendo
			(d.bike as TrafficCar).calm_t = 0.0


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
