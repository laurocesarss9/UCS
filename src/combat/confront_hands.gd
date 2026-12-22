class_name ConfrontHands
extends RefCounted
## O que se faz com as mãos num confronto: render pelas costas, algemar quem se rendeu, socorrer quem
## caiu e levantar Ventura. Cada coisa é uma encenação curta (pose e tempo, nunca procedimento) em que
## o jogador fica sem o controle; quem resiste à algema vira uma disputa (Struggle). Os parceiros
## livres ajudam, mas deixam a vez para Ventura.

const TIME := {"algemar": 2.0, "socorrer": 2.8, "render": 1.7}
const LINES := {"algemar": "algema", "socorrer": "socorro", "render": "silencio"}
const HELP_DELAY := {"algemar": 4.0, "socorrer": 9.0}      # quanto o parceiro espera antes de ir
const HELP_EVERY := 0.5
const BEHIND_REACH := 2.3
const BEHIND_ANGLE := 95.0
const LIFTED_HEALTH := 50.0
const LIFT_LIMIT := 14.0            # o parceiro não achou caminho: a cena não pode ficar presa

var fight: Confrontation
var director: PoliceDirector
var player: Player
var fell := 0                       # vezes em que Ventura caiu

var _now: Dictionary = {}           # {kind, foe, t, walk, resists}: o que ele está fazendo
var _help_t := 0.0
var _down_t := 0.0


func _init(f: Confrontation) -> void:
	fight = f
	director = f.director
	player = f.player


func busy() -> bool:
	return not _now.is_empty()


func clear() -> void:
	_now = {}


func tick(delta: float) -> void:
	if busy():
		_step(delta)
	if player.downed and fight.phase == Confrontation.Phase.SHOOTOUT:
		_down_t += delta
		if _down_t > LIFT_LIMIT:
			lift()
	if fight.phase in [Confrontation.Phase.SHOOTOUT, Confrontation.Phase.AFTERMATH]:
		_help_t -= delta
		if _help_t <= 0.0:
			_help_t = HELP_EVERY
			_send_help()


# ------------------------------------------------------------------ o que dá para fazer com alguém

func prompt(o: Opponent) -> String:
	if o == null or busy() or player.downed or DialogueManager.is_active():
		return ""
	match o.state:
		Opponent.State.SURRENDER:
			return "Algemar"
		Opponent.State.STUNNED:
			return "Algemar antes que se recupere"
		Opponent.State.WOUNDED:
			return "Socorrer" if fight.phase == Confrontation.Phase.AFTERMATH or not _under_fire() else ""
		Opponent.State.POST:
			return "Render em silêncio" if _behind(o) else ""
	return ""


func interact(o: Opponent) -> void:
	if prompt(o) == "":
		return
	match o.state:
		Opponent.State.SURRENDER, Opponent.State.STUNNED:
			start("algemar", o)
		Opponent.State.WOUNDED:
			start("socorrer", o)
		Opponent.State.POST:
			start("render", o)


func _under_fire() -> bool:
	return fight.foes.any(func(o: Opponent) -> bool:
		return o.is_armed() and o.position().distance_to(player.global_position) < 40.0)


## Ventura está nas costas de alguém que ainda não percebeu nada?
func _behind(o: Opponent) -> bool:
	if fight.phase != Confrontation.Phase.SNEAK or o.aware >= 0.6:
		return false
	var to := player.global_position - o.position()
	to.y = 0.0
	return to.length() < BEHIND_REACH and (-o.npc.global_transform.basis.z).angle_to(to) > deg_to_rad(BEHIND_ANGLE)


# ------------------------------------------------------------------ a encenação

func start(kind: String, o: Opponent) -> void:
	# quem se rendeu não resiste; quem foi pego de surpresa ou atordoado, às vezes
	_now = {"kind": kind, "foe": o, "t": 0.0, "walk": 0.0, "resists": kind != "socorrer"
		and o.state != Opponent.State.SURRENDER and Struggle.resists(o.person, true, "reclama")}
	fight.gunplay.holster(true)
	player.cover.leave()
	player.crouching = false
	player.set_control(false)
	player.glide_to(_spot_by(o, kind), 2.8)
	o.caught = kind != "socorrer"
	if kind == "render":
		o.npc.rig.pose = "hands_up"
		o.npc.rig.look_target = null
		o.npc.hold()
	DialogueManager.bark("ventura", PoliceText.line("confronto/ventura/" + String(LINES[kind]), o.person))


## De que lado da pessoa Ventura fica: o primeiro em que ele cabe (nenhum: onde está).
func _spot_by(o: Opponent, kind: String) -> Vector3:
	var b := o.npc.global_transform.basis
	var spots: Array[Vector3] = [b.z * 0.64, b.x * 0.72, -b.x * 0.72, -b.z * 0.72]
	if kind == "socorrer":
		spots = [b.x * 0.72, -b.x * 0.72, -b.z * 0.78, b.z * 0.7]
	for s in spots:
		if o.npc.fits_at(o.position() + s):
			return o.position() + s
	return player.global_position


func _step(delta: float) -> void:
	var o: Opponent = _now.foe
	if player.downed or player.health <= 0.0:
		_now = {}
		o.caught = false
		director.end_struggle()
		return
	if director.struggle != null:
		player.face_towards(o.position())
		return
	_now.walk = float(_now.walk) + delta
	if player.is_gliding() and float(_now.walk) < 1.6:
		return
	player.glide_to(null)
	player.face_towards(o.position())
	player.rig.pose = "tend" if _now.kind == "socorrer" else "cuffing"
	if _now.kind != "socorrer" and o.npc.rig.pose in ["kneel", "hands_up", "stunned"] and float(_now.t) > 0.5:
		o.npc.rig.pose = "cuffed"
	_now.t = float(_now.t) + delta
	if bool(_now.resists) and float(_now.t) > 0.6:
		_now.resists = false
		director.start_struggle(o.npc, o.person).ended.connect(_on_struggle.bind(o))
		return
	if float(_now.t) >= float(TIME[_now.kind]):
		_complete(String(_now.kind), o)


func _complete(kind: String, o: Opponent) -> void:
	_let_go(o)
	if kind == "socorrer":
		o.aid()
		fight.bark(o, "socorrido")
		return
	o.show_gun(false)
	o.cuff()
	fight.bark(o, "render_quieto" if kind == "render" else "algemado")
	if kind == "render":
		GameState.service_count("rendicoes")


## A pessoa resistiu à algema: foi contida ou se soltou (sem a arma, que ficou no chão).
func _on_struggle(held: bool, o: Opponent) -> void:
	if not busy():
		return
	if held:
		o.npc.rig.pose = "cuffed"
		return
	_let_go(o)
	o.break_free()
	if fight.phase == Confrontation.Phase.SNEAK:
		fight.alarm(o)


## Fim da encenação: o jogador volta a mandar em Ventura.
func _let_go(o: Opponent) -> void:
	_now = {}
	o.caught = false
	player.rig.pose = "idle"
	player.set_control(player.health > 0.0)


# ------------------------------------------------------------------ parceiros

## Parceiros livres cuidam de quem espera (dando a Ventura a chance de ir primeiro).
func _send_help() -> void:
	if fight.allies.is_empty() or player.downed:
		return
	for o in fight.foes:
		if not o.needs_police() or (busy() and _now.foe == o):
			o.waited = 0.0
			continue
		var kind := "socorrer" if o.state == Opponent.State.WOUNDED else "algemar"
		o.waited += HELP_EVERY
		if fight.phase == Confrontation.Phase.SHOOTOUT and (kind == "socorrer" or _threat_near(o.position(), 13.0)):
			continue
		if o.waited < float(HELP_DELAY[kind]) or _is_helped(o):
			continue
		for a in fight.allies:
			if a.is_free():
				a.give_task(kind, o)
				break


func _threat_near(p: Vector3, reach: float) -> bool:
	var l := fight.foe_points(p)
	return not l.is_empty() and l[0].distance_to(p) < reach


func _is_helped(o: Opponent) -> bool:
	return fight.allies.any(func(a: Ally) -> bool: return a.state == Ally.State.TASK and a.task.get("foe") == o)


# ------------------------------------------------------------------ Ventura cai

## Chamado pelo Player quando a vida acaba. Verdadeiro: alguém vai levantá-lo.
func on_player_fall() -> bool:
	fell += 1
	if fight.phase != Confrontation.Phase.SHOOTOUT or fight.allies.is_empty() or fell > 1:
		return false
	player.downed = true
	_now = {}
	fight.gunplay.holster(true)
	player.set_control(false)
	player.cover.leave()
	player.glide_to(null)
	player.rig.pose = "wounded"
	TimeWarp.pulse(0.35, 0.9)
	_down_t = 0.0
	var best := fight.allies[0]
	for a in fight.allies:
		if a.position().distance_to(player.global_position) < best.position().distance_to(player.global_position):
			best = a
	best.give_task("levantar")
	return true


func lift() -> void:
	if not player.downed:
		return
	player.downed = false
	player.health = LIFTED_HEALTH
	player.health_changed.emit(player.health, Player.MAX_HEALTH)
	player.rig.pose = "idle"
	player.set_control(true)
	fight.hold_fire(2.0)
