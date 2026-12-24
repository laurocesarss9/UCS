class_name Opponent
extends Fighter
## Alguém que ameaça num confronto. Tem nervo (`nerve`), que cai quando leva um susto, perde
## companhia, fica sem munição ou é cercado; sem nervo, larga a arma. Rende-se, foge, é algemado ou
## fica ferido e precisa de socorro: ninguém simplesmente some de cena.
##
##   POSTO → IMPASSE → DESLOCA ⇄ COBERTURA ⇄ ESPIA → (ATORDOADO) → RENDIDO → ALGEMADO
##                                                 ↘ FERIDO → SOCORRIDO      ↘ FUGIU

enum State { POST, STANDOFF, MOVE, COVER, PEEK, STUNNED, FLEE, SURRENDER, CUFFED, WOUNDED, AIDED, GONE }

const ACTIVE := [State.POST, State.STANDOFF, State.MOVE, State.COVER, State.PEEK, State.STUNNED]
const SIGHT := 24.0                # alcance da vista de quem está de vigia
const SIGHT_LOW := 12.0            # com Ventura abaixado
const BEHIND := 3.2                # perto demais: percebe até de costas
const WORSEN := 120.0              # segundos até um ferido sem socorro piorar

var key := ""
var role := ""
var person: PersonFile
var profile: Dictionary = {}
var state := State.POST
var health := 100.0
var nerve := 0.5
var aware := 0.0                   # 0..1: quanto já desconfia (vigia)
var worse := 0.0                   # 0..1: estado de quem está ferido
var grave := false                 # piorou sem socorro
var post := Vector3.ZERO
var post_yaw := 0.0
var post_pose := "arms_crossed"
var beat: Array[Vector3] = []      # ronda entre pontos
var shots := 0
var toy := false                   # a arma era de brinquedo
var caught := false                # Ventura está com ele agora (rendendo, algemando)
var waited := 0.0                  # há quanto tempo espera algema ou socorro
var threatens: Node3D = null       # em quem está com a arma apontada desde o começo (um assalto)

var _t := 0.0
var _check := 0.0
var _burst := 0
var _peeks := 0
var _blind := 0                    # vezes seguidas em que espiou e não viu ninguém
var _warm := 0                     # disparos já feitos nesta troca (os primeiros erram mais)
var _target: Node3D
var _beat_i := 0
var _said := 0.0
var _placed := false               # já escolheu onde ficar no impasse


func setup(p_fight: Confrontation, d: Dictionary) -> void:
	role = String(d.role)
	key = String(d.get("key", role))
	person = d.person
	profile = PoliceText.node("confronto/perfis/" + role)
	var guns: Array = profile.arma
	var id := String(d.get("arma", guns[p_fight.rng.randi() % guns.size()] if not guns.is_empty() else ""))
	attach(p_fight, d.npc, id)
	toy = gun != null and not gun.is_real()
	stance = String(profile.get("postura", "aim_one"))
	health = float(profile.vida)
	nerve = clampf(float(profile.coragem) + p_fight.rng.randf_range(-0.08, 0.08), 0.05, 1.0)
	aim_error = float(profile.pontaria)
	post = d.get("posto", npc.global_position)
	post_yaw = float(d.get("yaw", npc.rotation.y))
	post_pose = String(d.get("pose", "arms_crossed"))
	beat.assign(d.get("ronda", []))
	threatens = d.get("ameaca")
	if threatens != null:
		show_gun(true)
	_t = p_fight.rng.randf_range(0.0, 2.0)


func is_active() -> bool:
	return state in ACTIVE


## O nervo aparece no rosto: dá para ver quem está perto de desistir.
func _face() -> String:
	if not is_active() or state == State.POST:
		return ""
	return "raiva" if nerve > 0.55 else ("irritado" if nerve > 0.3 else "medo")


func is_armed() -> bool:
	return gun != null and is_active()


## Precisa de alguém: algemar quem se rendeu, socorrer quem caiu.
func needs_police() -> bool:
	return state in [State.SURRENDER, State.WOUNDED]


func tick(delta: float) -> void:
	if state == State.GONE or not is_instance_valid(npc):
		return
	_said = maxf(0.0, _said - delta)
	if caught:
		return
	if gun != null:
		gun.tick(delta)
		npc.rig.reload_t = gun.reload_progress()
	npc.rig.mood = _face()
	match state:
		State.POST:
			_stand_guard(delta)
		State.STANDOFF:
			_face_off(delta)
		State.MOVE:
			_move(delta)
		State.COVER:
			_hide(delta)
		State.PEEK:
			_peek(delta)
		State.STUNNED:
			_t -= delta
			if _t <= 0.0:
				if fight.rng.randf() < 0.75 - nerve * 0.5:
					surrender()
				else:
					npc.rig.pose = "idle"
					show_gun(true)
					take_cover()
		State.FLEE:
			_run_away(delta)
		State.WOUNDED:
			worse = minf(1.0, worse + delta / WORSEN)
			if worse >= 1.0 and not grave:
				grave = true
				fight.on_worsened(self)


# ------------------------------------------------------------------ vigia

func _stand_guard(delta: float) -> void:
	if beat.size() > 1 and aware < 0.35:
		_t -= delta
		if _t <= 0.0:
			if npc.drive(beat[_beat_i], 1.15, delta) < 0.2:
				_beat_i = (_beat_i + 1) % beat.size()
				_t = fight.rng.randf_range(2.5, 6.0)
				npc.rig.pose = post_pose
			elif npc.rig.pose != "idle":
				npc.rig.pose = "idle"
	if threatens != null and is_instance_valid(threatens):
		aim_at(threatens.global_position + Vector3(0, 1.2, 0) if aware < 0.35 else null)
	_check -= delta
	if _check > 0.0:
		return
	_check = 0.15
	var p := fight.player
	var seen := _notices(p) + _finds_someone()
	if seen > 0.0:
		aware = minf(1.0, aware + seen * 0.15)
		if aware >= 0.35:
			npc.face_point(p.global_position)
			npc.rig.look_target = p.global_position + Vector3(0, 1.4, 0)
			if _said <= 0.0:
				say("desconfia", 8.0)
		if aware >= 1.0:
			fight.alarm(self)
	else:
		aware = maxf(0.0, aware - 0.15 * 0.14)
		if aware < 0.2 and npc.rig.look_target != null:
			npc.rig.look_target = null
			if beat.is_empty() and threatens == null:
				npc.face_point(npc.global_position + Vector3(-sin(post_yaw), 0, -cos(post_yaw)))


## Quanto percebe o jogador agora, por segundo (0 = não vê nem ouve).
func _notices(p: Player) -> float:
	var to := p.global_position - npc.global_position
	to.y = 0.0
	var d := to.length()
	var low := p.is_low()
	if d < lerpf(BEHIND, 1.7, fight.din) and not low:
		return 2.4
	if p.sprinting and d < lerpf(9.0, 4.0, fight.din):
		return 1.4
	var reach := SIGHT_LOW if low else SIGHT
	if d > reach:
		return 0.0
	var fwd := -npc.global_transform.basis.z
	fwd.y = 0.0
	if fwd.angle_to(to) > deg_to_rad(62.0) or not can_see(p, low):
		return 0.0
	return lerpf(2.6, 0.45, d / reach) * (0.6 if low else 1.0)


## Viu um companheiro algemado ou caído: alguém está por perto.
func _finds_someone() -> float:
	for o in fight.foes:
		if o == self or not o.state in [State.CUFFED, State.WOUNDED, State.SURRENDER]:
			continue
		var to := o.position() - npc.global_position
		to.y = 0.0
		if to.length() < 15.0 and (-npc.global_transform.basis.z).angle_to(to) < deg_to_rad(60.0) and can_see(o.npc, true):
			return 1.5
	return 0.0


# ------------------------------------------------------------------ impasse

func stand_off() -> void:
	state = State.STANDOFF
	_placed = false
	npc.rig.pose = "idle"
	npc.rig.look_target = null
	show_gun(true)


## Fica perto de onde está, atrás de alguma coisa se houver, com a arma em Ventura.
func _face_off(delta: float) -> void:
	var p := fight.player
	var at := p.global_position
	if not _placed and fight.grid.is_ready():
		_placed = true
		# procura proteção, mas não vai para onde a voz não chega
		if gun == null or not find_cover([at], {"reach": 7.0, "near": 7.0, "far": Confrontation.TALK_RANGE - 6.0}):
			_path = PackedVector3Array()
			_i = 0
	if _i < _path.size() and not DialogueManager.is_active():
		walk(delta, 2.4, at)
	else:
		npc.rig.strafe = Vector2(0, 1)
		npc.face_point(at)
	if gun != null:
		aim_at(at + Vector3(0, 1.25, 0) if fight.tension > 0.3 or fight.gunplay.drawn else null)
	elif npc.rig.pose == "idle" and _i >= _path.size():
		npc.rig.pose = "palms"


# ------------------------------------------------------------------ troca de tiros

func say(event: String, cooldown: float = 5.0) -> void:
	if _said > 0.0 and event != "rende" and event != "ferido":
		return
	_said = cooldown
	fight.bark(self, event)


## Começa a se mexer: quem está desarmado corre; quem está armado procura proteção.
func engage() -> void:
	npc.rig.look_target = null
	npc.rig.pose = "idle"
	if gun == null or toy:
		if gun != null:
			# a de brinquedo não sustenta blefe nenhum
			nerve = minf(nerve, 0.12)
		if fight.rng.randf() < 0.55 or fight.exits.is_empty():
			surrender()
		else:
			flee()
		return
	show_gun(true)
	take_cover()


## Espiou e não viu ninguém, mais de uma vez: muda de lugar, chegando mais perto.
func _reposition() -> void:
	_blind = 0
	var at := _target.global_position
	var from := npc.global_position
	say("muda")
	state = State.MOVE
	_peeks = 0
	set_low(false)
	if find_cover([at], {"reach": 13.0, "near": 5.0, "far": 15.0, "around": from.lerp(at, 0.4), "avoid": spot.pos}) or go_look(at):
		return
	take_cover()


func take_cover() -> void:
	state = State.MOVE
	_peeks = 0
	set_low(false)
	if not find_cover(fight.police_points(npc.global_position), {"reach": 15.0, "near": 8.0, "far": 24.0}):
		# sem proteção por perto: enfrenta de onde está
		spot = {"pos": npc.global_position, "out": npc.global_position, "low": true}
		_path = PackedVector3Array()
		_i = 0


func _move(delta: float) -> void:
	var enemy := fight.nearest_police(npc.global_position)
	var watch: Variant = enemy.global_position if enemy != null and npc.global_position.distance_to(enemy.global_position) < 11.0 else null
	npc.rig.arms = "armed" if stance == "aim" else ""
	if walk(delta, RUN, watch):
		state = State.COVER
		set_low(bool(spot.low))
		_t = fight.rng.randf_range(0.5, 1.3)
		_warm = 0


func _hide(delta: float) -> void:
	var enemy := fight.nearest_police(npc.global_position)
	npc.rig.strafe = Vector2(0, 1)
	npc.rig.arms = "reload" if gun.is_reloading() else ("ready_high" if not bool(spot.low) and stance == "aim" else ("armed" if stance == "aim" else ""))
	npc.rig.aim_pitch = 0.0
	if enemy != null:
		npc.face_point(enemy.global_position)
	step_to(spot.pos, 2.8, delta)
	if gun.is_reloading():
		return
	if gun.is_empty():
		if gun.is_dry():
			shake(0.5, "sem_municao")
			if is_active():
				_t = 1.0
			return
		gun.start_reload()
		say("recarrega")
		return
	_check -= delta
	if _check <= 0.0:
		_check = 0.5
		# flanqueado, ou no mesmo lugar há tempo demais: muda
		if enemy != null and not is_protected_from(enemy.global_position) or _peeks >= 3 and fight.rng.randf() < 0.3:
			say("muda")
			take_cover()
			return
	_t -= delta
	if _t <= 0.0 and enemy != null and fight.may_fire(self):
		_target = fight.pick_target(self)
		if _target == null:
			_t = 0.6
			return
		state = State.PEEK
		_burst = fight.rng.randi_range(int(profile.rajada[0]), int(profile.rajada[1]))
		_t = float(profile.reacao)


func _peek(delta: float) -> void:
	if _target == null or not is_instance_valid(_target) or not fight.is_police(_target):
		_back_to_cover()
		return
	set_low(false)
	var there := step_to(spot.out, 2.6, delta)
	var at := fight.body_of(_target)
	aim_at(at)
	if not there:
		return
	_t -= delta
	if _t > 0.0:
		return
	if gun.is_empty() or _burst <= 0:
		_back_to_cover()
		return
	if not gun.can_fire():
		return
	if not Ballistics.open(fight.space(), eye(), at):
		_burst -= 1
		_t = 0.35
		if _burst <= 0:
			_blind += 1
			if _blind >= 2:
				_reposition()
			else:
				_back_to_cover()
		return
	_blind = 0
	# os primeiros disparos de cada troca passam longe: dá tempo de se proteger
	var grace := 2.8 if _warm < 2 else (1.5 if _warm < 4 else 0.95)
	if _target is Player:
		var v := (_target as Player).velocity
		grace *= 1.0 + clampf(Vector2(v.x, v.z).length() / 6.0, 0.0, 1.0) * 0.9
	_warm += 1
	shots += 1
	_burst -= 1
	var hit := shoot(at, grace, fight.is_police)
	fight.on_opponent_shot(self, hit)
	_t = float(gun.def.intervalo) * fight.rng.randf_range(1.0, 1.7)
	if _burst <= 0:
		_t = 0.25


func _back_to_cover() -> void:
	state = State.COVER
	_peeks += 1
	set_low(bool(spot.low))
	_t = fight.rng.randf_range(float(profile.pausa[0]), float(profile.pausa[1]))


# ------------------------------------------------------------------ nervo, rendição e fuga

## Perde (ou ganha) nervo. Sem nervo, larga a arma.
func shake(amount: float, why: String = "") -> void:
	if not is_active() or state == State.POST:
		return
	nerve = clampf(nerve - amount, -0.2, 1.0)
	if why != "" and why != "susto":
		say(why)
	if nerve <= 0.0 and state != State.STUNNED:
		if fight.exits.is_empty() or fight.rng.randf() < 0.8 or npc.global_position.distance_to(fight.player.global_position) < 9.0:
			surrender()
		else:
			flee()


## Ventura mandou largar a arma. `pressure`: cercado, na mira, sozinho... (0..1)
func ordered(pressure: float) -> bool:
	if not is_active():
		return false
	var chance := clampf(0.4 - nerve + pressure * 0.75, 0.0, 0.97)
	if fight.rng.randf() < chance:
		surrender()
		return true
	shake(0.06, "resiste")
	return state == State.SURRENDER


func surrender() -> void:
	if not is_active():
		return
	state = State.SURRENDER
	npc.rig.arms = ""
	npc.rig.aim_pitch = 0.0
	npc.rig.strafe = Vector2(0, 1)
	set_low(false)
	_drop_gun()
	npc.rig.pose = "kneel"
	npc.face_point(fight.player.global_position)
	say("rende")
	fight.on_surrender(self)


func _drop_gun() -> void:
	if gun != null and has_gun_out():
		show_gun(false)
		fight.drop_gun(String(gun.def.modelo), npc.global_position - npc.global_transform.basis.z * 0.7 + npc.global_transform.basis.x * 0.4)


func flee() -> void:
	if fight.exits.is_empty():
		surrender()
		return
	var best := fight.exits[0]
	var best_d := INF
	for e in fight.exits:
		var d := e.distance_to(npc.global_position) - e.distance_to(fight.player.global_position) * 0.8
		if d < best_d:
			best_d = d
			best = e
	state = State.FLEE
	npc.rig.arms = ""
	npc.rig.strafe = Vector2(0, 1)
	set_low(false)
	npc.rig.pose = "idle"
	_drop_gun()
	say("foge")
	if not go(best):
		state = State.POST
		surrender()


func _run_away(delta: float) -> void:
	if not walk(delta, 5.6):
		return
	state = State.GONE
	fight.on_fled(self)


# ------------------------------------------------------------------ atingido

func stun(seconds: float) -> void:
	if not is_active():
		return
	state = State.STUNNED
	_t = seconds
	npc.rig.arms = ""
	npc.rig.strafe = Vector2(0, 1)
	set_low(false)
	npc.rig.pose = "stunned"
	_drop_gun()
	nerve = maxf(0.02, nerve - 0.35)
	fight.on_stunned(self)


func hurt(amount: float, dir: Vector3) -> void:
	if not is_active():
		return
	health -= amount
	npc.rig.flinch(dir, 1.0)
	if health <= 0.0:
		fall()
		return
	shake(0.2, "atingido")
	if state == State.PEEK:
		_back_to_cover()


func fall() -> void:
	state = State.WOUNDED
	npc.rig.arms = ""
	npc.rig.strafe = Vector2(0, 1)
	set_low(false)
	_drop_gun()
	npc.rig.pose = "wounded"
	npc.rig.look_target = null
	say("ferido")
	fight.on_wounded(self)


func cuff() -> void:
	state = State.CUFFED
	npc.rig.pose = "sit_cuffed"
	AudioManager.play_sfx_3d("algema", npc.global_position + Vector3(0, 1, 0), -2.0)
	fight.on_cuffed(self)


## Soltou-se na hora da algema (Struggle): a arma ficou no chão, e agora só pensa em ir embora.
func break_free() -> void:
	if gun != null:
		show_gun(false)
		fight.drop_gun(String(gun.def.modelo), npc.global_position + npc.global_transform.basis.x * 0.5)
		gun = null
	toy = false
	flee()


func aid() -> void:
	state = State.AIDED
	npc.rig.pose = "wounded"
	fight.on_aided(self)
