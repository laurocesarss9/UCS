class_name Ally
extends Fighter
## Policial ao lado de Ventura num confronto (Pacheco, o apoio que chegou): acompanha, acha
## proteção perto dele, segura a atenção dos outros, algema quem se rendeu, socorre quem caiu e, uma
## vez por confronto, levanta Ventura. Raramente resolve sozinho: a cena é do jogador.

enum State { FOLLOW, MOVE, COVER, PEEK, TASK }

const NEAR_PLAYER := 11.0          # além disso, procura outra cobertura mais perto dele
const TASK_TIME := {"algemar": 2.2, "socorrer": 3.0, "levantar": 2.6}

var display_name := "Pacheco"
var state := State.FOLLOW
var task: Dictionary = {}          # {kind, foe} em andamento
var pressed := 0.0                 # segundos sem pôr a cabeça para fora (levou um susto)

var _t := 1.0
var _burst := 0
var _target: Opponent
var _follow_t := 0.0
var _said := 6.0
var _work := 0.0
var _blind := 0                    # vezes seguidas em que espiou e não viu ninguém
var _coming := false               # ainda vem pela rua, de fora da malha do confronto


func setup(p_fight: Confrontation, p_npc: NPC, p_name: String, gun_id: String = "arara9") -> void:
	attach(p_fight, p_npc, gun_id)
	display_name = p_name
	stance = "aim"
	aim_error = 1.7


func say(event: String, cooldown: float = 7.0) -> void:
	if _said > 0.0 and event not in ["levanta", "levantou", "abriram", "fim", "fim_conversa"]:
		return
	_said = cooldown
	DialogueManager.bark_as(display_name, PoliceText.line("confronto/parceiro/" + event), npc)


func tick(delta: float) -> void:
	_said = maxf(0.0, _said - delta)
	pressed = maxf(0.0, pressed - delta)
	if gun != null:
		if gun.tick(delta):
			gun.reserve = int(gun.def.reserva)      # o parceiro não fica sem munição
		npc.rig.reload_t = gun.reload_progress()
	match state:
		State.FOLLOW:
			_follow(delta)
		State.MOVE:
			_move(delta)
		State.COVER:
			_hide(delta)
		State.PEEK:
			_peek(delta)
		State.TASK:
			_do_task(delta)


# ------------------------------------------------------------------ acompanhar

func _follow(delta: float) -> void:
	var p := fight.player
	npc.rig.arms = "armed" if has_gun_out() else ""
	set_low(p.is_low() and fight.phase == Confrontation.Phase.SNEAK)
	_follow_t -= delta
	var d := npc.global_position.distance_to(p.global_position)
	if _follow_t <= 0.0:
		_follow_t = 0.5
		if d > 4.2:
			var back := p.global_transform.basis.z * 2.0 + p.global_transform.basis.x * 1.2
			go(p.global_position + back)
	if walk(delta, clampf(d * 0.75, 1.5, 6.0)):
		npc.face_point(npc.global_position - p.global_transform.basis.z * 5.0 if fight.phase == Confrontation.Phase.SNEAK
			else _where_to_look())


func _where_to_look() -> Vector3:
	var list := fight.foe_points(npc.global_position)
	return list[0] if not list.is_empty() else fight.player.global_position


# ------------------------------------------------------------------ troca de tiros

func engage() -> void:
	show_gun(true)
	if state != State.TASK:
		take_cover()


func take_cover() -> void:
	state = State.MOVE
	set_low(false)
	_coming = not fight.grid.contains(npc.global_position) and go(fight.player.global_position)
	if _coming:
		return
	var threats := fight.foe_points(npc.global_position)
	if threats.is_empty() or not find_cover(threats, {"reach": 13.0, "near": 7.0, "far": 28.0, "around": fight.player.global_position}):
		spot = {"pos": npc.global_position, "out": npc.global_position, "low": true}
		_path = PackedVector3Array()
		_i = 0


func _move(delta: float) -> void:
	npc.rig.arms = "armed"
	var there := walk(delta, RUN)
	if _coming and (there or fight.grid.contains(npc.global_position)):
		take_cover()
	elif there:
		state = State.COVER
		set_low(bool(spot.low))
		_t = fight.rng.randf_range(0.6, 1.4)


func _hide(delta: float) -> void:
	var foes := fight.foe_points(npc.global_position)
	npc.rig.strafe = Vector2(0, 1)
	npc.rig.aim_pitch = 0.0
	npc.rig.arms = "reload" if gun.is_reloading() else ("armed" if bool(spot.low) else "ready_high")
	if foes.is_empty():
		state = State.FOLLOW
		set_low(false)
		return
	npc.face_point(foes[0])
	step_to(spot.pos, 2.8, delta)
	if gun.is_reloading() or pressed > 0.0:
		return
	if gun.is_empty():
		gun.start_reload()
		say("recarrega")
		return
	_t -= delta
	if _t > 0.0:
		return
	if npc.global_position.distance_to(fight.player.global_position) > NEAR_PLAYER or not is_protected_from(foes[0]):
		say("cobre")
		take_cover()
		return
	_target = fight.ally_target(self)
	if _target == null:
		_t = 0.8
		return
	state = State.PEEK
	_burst = fight.rng.randi_range(1, 3)
	_t = 0.5


func _peek(delta: float) -> void:
	if _target == null or not _target.is_armed() or pressed > 0.0:
		_back()
		return
	set_low(false)
	var there := step_to(spot.out, 2.6, delta)
	var at := fight.body_of(_target.npc)
	aim_at(at)
	_t -= delta
	if not there or _t > 0.0:
		return
	if _burst <= 0 or gun.is_empty():
		_back()
		return
	if not gun.can_fire():
		return
	_burst -= 1
	if Ballistics.open(fight.space(), eye(), at):
		_blind = 0
		fight.on_ally_shot(self, shoot(at, 1.6, fight.is_threat))
	elif _burst <= 0:
		_blind += 1
		if _blind >= 3 and go_look(_target.position()):
			_blind = 0
			state = State.MOVE
			return
	_t = float(gun.def.intervalo) * fight.rng.randf_range(1.4, 2.4)


func _back() -> void:
	state = State.COVER
	set_low(bool(spot.low))
	_t = fight.rng.randf_range(1.4, 3.0)


## Levou um tiro de raspão ou um susto grande: some atrás da cobertura por um tempo.
func press(seconds: float, dir: Vector3) -> void:
	pressed = maxf(pressed, seconds)
	npc.rig.flinch(dir, 0.8)
	if state == State.PEEK:
		_back()


# ------------------------------------------------------------------ algemar, socorrer, levantar

func is_free() -> bool:
	return state != State.TASK


## kind: "algemar", "socorrer" (foe) ou "levantar" (Ventura).
func give_task(kind: String, foe: Opponent = null) -> void:
	task = {"kind": kind, "foe": foe}
	state = State.TASK
	_work = 0.0
	set_low(false)
	npc.rig.arms = ""
	npc.rig.strafe = Vector2(0, 1)
	var who: Node3D = foe.npc if foe != null else fight.player
	var beside := who.global_transform.basis.x * 0.7 if kind != "algemar" else who.global_transform.basis.z * 0.65
	if not go(who.global_position + beside):
		_path = PackedVector3Array([who.global_position + beside])
		_i = 0
	if kind == "levantar":
		say("levanta")
	elif foe != null:
		say("rendido" if kind == "algemar" else "ferido", 9.0)


func _do_task(delta: float) -> void:
	var foe: Opponent = task.foe
	if foe != null and not foe.needs_police():
		_task_done()
		return
	if not walk(delta, 5.4 if task.kind == "levantar" else 3.2):
		return
	var who: Node3D = foe.npc if foe != null else fight.player
	npc.face_point(who.global_position)
	npc.rig.pose = "cuffing" if task.kind == "algemar" else "tend"
	_work += delta
	if _work < float(TASK_TIME[task.kind]):
		return
	match String(task.kind):
		"algemar":
			foe.cuff()
		"socorrer":
			foe.aid()
		"levantar":
			fight.hands.lift()
			say("levantou")
	_task_done()


func _task_done() -> void:
	task = {}
	npc.rig.pose = "idle"
	state = State.FOLLOW
	if fight.phase == Confrontation.Phase.SHOOTOUT:
		take_cover()
