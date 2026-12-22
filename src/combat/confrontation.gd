class_name Confrontation
extends Node
## Um confronto armado, do primeiro olhar ao último socorro.
##
##   ESPREITA → ninguém percebeu Ventura: dá para chegar por trás e render em silêncio
##   IMPASSE  → armas apontadas, ninguém disparou: a tensão sobe sozinha e a conversa (Parley) baixa
##   TIROS    → cada lado procura cobertura (Opponent, Ally); a rua corre (Panic)
##   DEPOIS   → algemar quem se rendeu, socorrer quem caiu; viatura e ambulância vêm (Aftermath)
##
## Quem ameaça só é ameaça enquanto está armado e de pé. Nada aqui é morte: quem cai fica ferido e,
## sem socorro, piora. O começo vem de uma cena (missão) ou de um chamado, pela `spec`:
##   id, center, half (área da malha), phase, tension, foes [{role, person, npc, ...}],
##   allies [{npc, name}], civilians [NPC], exits [Vector3] (por onde se foge), leader (papel),
##   ways (jeitos de falar só desta história, ver Parley), aftermath (ver Aftermath.start),
##   waits (a cena decide o que fazer se Ventura se afastar antes de ser notado)
## Um envolvido com "ameaca" (Node3D) já começa apontando a arma para essa pessoa.

signal alarmed(by: Opponent)
signal phase_changed(phase: Phase)
signal player_hit(from: Vector3)
signal ended(result: Dictionary)

enum Phase { SNEAK, STANDOFF, SHOOTOUT, AFTERMATH, OVER }

const ORDER_RANGE := 26.0
const TALK_RANGE := 24.0
const LEFT_RANGE := 75.0            # Ventura foi embora
const NEAR_MISS := 1.4
const ANNOUNCED := 0.3              # tensão de quando Ventura se mostra por conta própria
const STAGE_TIME := {"algemar": 2.0, "socorrer": 2.8, "render": 1.7}
const SHOUT_EVERY := 3.6
const LIFTED_HEALTH := 50.0
const HELP_DELAY := {"algemar": 4.0, "socorrer": 9.0}      # o parceiro espera: a vez é de Ventura

var id := ""
var director: PoliceDirector
var player: Player
var gunplay: Gunplay
var camera_rig: CameraRig
var grid := WalkGrid.new()
var fx: CombatFx
var rng := RandomNumberGenerator.new()
var phase := Phase.SNEAK
var center := Vector3.ZERO
var foes: Array[Opponent] = []
var allies: Array[Ally] = []
var civilians: Array[NPC] = []
var exits: Array[Vector3] = []
var tension := 0.35
var parley: Parley
var panic: Panic
var lied := false                   # prometeu que ninguém seria preso
var shots := 0                      # disparos de Ventura
var hits := 0
var first_shot := false             # o primeiro disparo foi da polícia
var fell := 0                       # vezes em que Ventura caiu
var fought := false                 # chegou a haver tiroteio
var time := 0.0
var note := ""                      # recado da cena para a HUD ("Apoio chega em 20 s")
var extra_ways: Dictionary = {}     # jeitos de falar que só esta história tem (Parley)
var aftermath: Dictionary = {}      # como a viatura e a ambulância chegam (Aftermath.start)
var after: Aftermath = null         # quem está esperando viatura ou ambulância, quando acaba
var waits := false

var _by_npc: Dictionary = {}        # id da instância → Opponent
var _leader_role := ""
var _fire_hold := 0.0
var _shout_cd := 0.0
var _stage: Dictionary = {}         # {kind, foe, t, arrived}: algemando, socorrendo...
var _assign_t := 0.0
var _calm_t := 0.0                  # segundos desde que ninguém mais ameaça
var _lift_t := 0.0
var _whizz := 0.0
var _heard := false                 # alguém ouviria Ventura se ele se anunciasse agora
var _heard_t := 0.0


func begin(p_director: PoliceDirector, spec: Dictionary) -> void:
	name = "Confronto"
	director = p_director
	player = director.player
	gunplay = director.gunplay
	camera_rig = director.camera_rig
	fx = CombatFx.of(director.world_root)
	rng.randomize()
	id = String(spec.get("id", ""))
	center = spec.center
	tension = float(spec.get("tension", 0.35))
	_leader_role = String(spec.get("leader", ""))
	exits.assign(spec.get("exits", []))
	extra_ways = spec.get("ways", {})
	aftermath = (spec.get("aftermath", {}) as Dictionary).duplicate()
	waits = bool(spec.get("waits", false))
	civilians.assign(spec.get("civilians", []))
	for n in civilians:
		n.busy_by = self
	grid.begin(center, spec.get("half", Vector2(20, 20)))
	for d: Dictionary in spec.get("foes", []):
		add_foe(d)
	for d: Dictionary in spec.get("allies", []):
		add_ally(d.npc, String(d.name))
	player.catch_fall = _on_player_fall
	_set_phase(spec.get("phase", Phase.STANDOFF))
	if phase == Phase.STANDOFF:
		_face_everyone()


func add_foe(d: Dictionary) -> Opponent:
	var o := Opponent.new()
	o.setup(self, d)
	foes.append(o)
	_by_npc[o.npc.get_instance_id()] = o
	return o


func add_ally(n: NPC, ally_name: String) -> Ally:
	var a := Ally.new()
	a.setup(self, n, ally_name)
	allies.append(a)
	match phase:
		Phase.SNEAK:
			a.say("segue")
		Phase.STANDOFF:
			a.show_gun(true)
			_outnumber()
		Phase.SHOOTOUT:
			a.engage()
			_outnumber()
	return a


## Chegou mais polícia no meio da situação: a tensão sobe, mas a vontade de resistir cai mais.
func _outnumber() -> void:
	if time < 1.0:
		return
	tension = minf(tension + 0.07, maxf(tension, 0.95))
	if parley != null:
		parley.will = maxf(0.05, parley.will - 0.15)
	for o in active_foes():
		o.nerve = maxf(0.05, o.nerve - 0.1)
	if leader() != null:
		bark(leader(), "cercado")


func space() -> PhysicsDirectSpaceState3D:
	return player.get_world_3d().direct_space_state


func _set_phase(p: Phase) -> void:
	if p == Phase.STANDOFF:
		AudioManager.play_music("impasse", 1.2)
	elif phase == Phase.STANDOFF and p in [Phase.AFTERMATH, Phase.OVER]:
		AudioManager.stop_music(3.0)
	phase = p
	phase_changed.emit(p)


# ------------------------------------------------------------------ consultas

func foe_of(n: Node) -> Opponent:
	return _by_npc.get(n.get_instance_id()) if n != null else null


func is_threat(n: Node) -> bool:
	var o := foe_of(n)
	return o != null and o.is_armed() and (phase in [Phase.STANDOFF, Phase.SHOOTOUT] or phase == Phase.SNEAK and o.threatens != null)


## Quem dá para atordoar com a Enguia: qualquer um dos envolvidos que ainda esteja de pé.
func is_stunnable(n: Node) -> bool:
	var o := foe_of(n)
	return o != null and o.is_active()


func calm_reason(n: NPC) -> String:
	var o := foe_of(n)
	if o == null:
		return "Não é ameaça"
	match o.state:
		Opponent.State.SURRENDER, Opponent.State.CUFFED:
			return "Já se rendeu"
		Opponent.State.WOUNDED, Opponent.State.AIDED:
			return "Está ferid%s" % ("a" if o.person.gender == "f" else "o")
		Opponent.State.FLEE:
			return "Está fugindo, desarmad%s" % ("a" if o.person.gender == "f" else "o")
	return "Desarmad%s" % ("a" if o.person.gender == "f" else "o") if not o.is_armed() else "Ainda não ameaçou ninguém"


func is_police(n: Node) -> bool:
	if n == player:
		return true
	for a in allies:
		if a.npc == n:
			return true
	return false


## Onde mirar em alguém: o tronco, mais baixo para quem está abaixado.
func body_of(n: Node3D) -> Vector3:
	var low := false
	if n == player:
		low = player.is_low()
	elif n is NPC:
		low = (n as NPC).is_low()
	return n.global_position + Vector3(0, 0.72 if low else 1.18, 0)


func active_foes() -> Array[Opponent]:
	var out: Array[Opponent] = []
	for o in foes:
		if o.is_active():
			out.append(o)
	return out


func count_state(states: Array) -> int:
	var n := 0
	for o in foes:
		if o.state in states:
			n += 1
	return n


func _sorted_points(list: Array[Vector3], from: Vector3) -> Array[Vector3]:
	list.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(from) < b.distance_squared_to(from))
	return list


func police_points(from: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if not player.downed:
		out.append(player.global_position)
	for a in allies:
		out.append(a.position())
	return _sorted_points(out, from)


func foe_points(from: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for o in foes:
		if o.is_armed():
			out.append(o.position())
	return _sorted_points(out, from)


func nearest_police(from: Vector3) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	if not player.downed:
		best = player
		best_d = player.global_position.distance_to(from)
	for a in allies:
		var d := a.position().distance_to(from)
		if d < best_d:
			best_d = d
			best = a.npc
	return best


func taken_spots(except: Fighter) -> Array:
	var out: Array = []
	for o in foes:
		if o != except and o.is_active() and not o.spot.is_empty():
			out.append(o.spot.pos)
	for a in allies:
		if a != except and not a.spot.is_empty():
			out.append(a.spot.pos)
	if not except is Opponent:
		out.append(player.global_position)
	return out


# ------------------------------------------------------------------ ciclo

func _physics_process(delta: float) -> void:
	if phase == Phase.OVER:
		return
	time += delta
	if not grid.is_ready():
		grid.build(space())
	_fire_hold = maxf(0.0, _fire_hold - delta)
	_shout_cd = maxf(0.0, _shout_cd - delta)
	_whizz = maxf(0.0, _whizz - delta)
	for o in foes:
		o.tick(delta)
	for a in allies:
		a.tick(delta)
	_step_stage(delta)
	match phase:
		Phase.SNEAK:
			_heard_t -= delta
			if _heard_t <= 0.0:
				_heard_t = 0.25
				_heard = _within_earshot()
		Phase.STANDOFF:
			_hold_off(delta)
		Phase.SHOOTOUT:
			if player.downed:
				_wait_for_help(delta)
		Phase.AFTERMATH:
			_calm_t += delta
	if phase in [Phase.STANDOFF, Phase.SHOOTOUT, Phase.SNEAK] and active_foes().is_empty():
		_settle_down()
	if phase in [Phase.SHOOTOUT, Phase.AFTERMATH]:
		_assign_t -= delta
		if _assign_t <= 0.0:
			_assign_t = 0.5
			_assign_help()
	if phase == Phase.AFTERMATH and _stage.is_empty() and _nobody_waiting():
		_finish()
	elif phase != Phase.OVER and is_far() and not (waits and phase == Phase.SNEAK):
		_abandon()


## Ventura saiu de perto?
func is_far() -> bool:
	return player.global_position.distance_to(center) > LEFT_RANGE + maxf(grid.size.x, grid.size.y) * WalkGrid.CELL * 0.5


func needs_someone() -> bool:
	return foes.any(func(o: Opponent) -> bool: return o.needs_police())


func _nobody_waiting() -> bool:
	# quem está fugindo ainda está em cena até dobrar a esquina
	if needs_someone() or count_state([Opponent.State.FLEE]) > 0 and _calm_t < 20.0:
		return false
	for a in allies:
		if not a.is_free():
			return false
	return true


# ------------------------------------------------------------------ espreita e impasse

## Alguém percebeu a polícia.
func alarm(by: Opponent) -> void:
	if phase != Phase.SNEAK:
		return
	tension = maxf(tension, 0.72 if gunplay.drawn else 0.5)
	if by != null:
		bark(by, "alarme")
	AudioManager.play_sfx("alerta", -4.0)
	_set_phase(Phase.STANDOFF)
	alarmed.emit(by)
	_face_everyone()


## A polícia se anuncia, antes que alguém perceba: a cena decide com quanta tensão começa.
func announce(p_tension: float) -> void:
	if phase != Phase.SNEAK:
		return
	tension = clampf(p_tension + (0.15 if gunplay.drawn else 0.0), 0.0, 0.95)
	_set_phase(Phase.STANDOFF)
	alarmed.emit(null)
	_face_everyone()


## Há alguém dos envolvidos à vista e ao alcance da voz?
func _within_earshot() -> bool:
	for o in active_foes():
		if o.position().distance_to(player.global_position) < TALK_RANGE and Ballistics.open(space(), player.head_position(), o.eye()):
			return true
	return false


func can_announce() -> bool:
	return phase == Phase.SNEAK and _heard and not DialogueManager.is_active()


func _face_everyone() -> void:
	for o in foes:
		if o.is_active():
			o.stand_off()
	for a in allies:
		a.show_gun(true)
	if parley == null and leader() != null:
		parley = Parley.new()
		parley.setup(self, leader())
		parley.finished.connect(_on_parley)
		add_child(parley)


## Com quem se conversa: o papel pedido pela cena ou quem tem mais nervo.
func leader() -> Opponent:
	var best: Opponent = null
	for o in foes:
		if not o.is_active() or o.gun == null:
			continue
		if o.role == _leader_role or o.key == _leader_role:
			return o
		if best == null or o.nerve > best.nerve:
			best = o
	return best


func _hold_off(delta: float) -> void:
	if DialogueManager.is_active():
		return
	var near := foe_points(player.global_position)
	if near.is_empty():
		return
	var d := near[0].distance_to(player.global_position)
	var rate := 0.013
	if gunplay.drawn:
		rate += 0.01
		if player.aiming:
			rate += 0.022
	else:
		rate -= 0.004
	if d < 6.0:
		rate += 0.06
	elif d > 17.0:
		rate -= 0.006
	if player.velocity.length() > 5.0 and d < 22.0:
		rate += 0.05
	tension = clampf(tension + rate * delta, 0.0, 1.0)
	_calm_t -= delta
	if _calm_t <= 0.0:
		_calm_t = rng.randf_range(7.0, 12.0)
		var l := leader()
		if l != null:
			bark(l, "alto")
	if tension >= 1.0:
		open_fire(false)


func can_talk() -> bool:
	if phase != Phase.STANDOFF or parley == null or DialogueManager.is_active():
		return false
	return leader() != null and leader().position().distance_to(player.global_position) < TALK_RANGE


func talk() -> void:
	if leader() != parley.foe:
		parley.turn_to(leader())
	parley.talk()


func _on_parley(how: String) -> void:
	if phase != Phase.STANDOFF:
		return
	match how:
		"cedeu":
			TimeWarp.pulse(0.45, 0.7)
			parley.foe.surrender()
			for o in active_foes():
				# quem vê o outro largar quase sempre larga junto
				if rng.randf() < 1.05 - o.nerve * 0.35 or exits.is_empty():
					o.surrender()
				else:
					o.flee()
		"explodiu":
			open_fire(false)


# ------------------------------------------------------------------ tiros

func open_fire(by_police: bool) -> void:
	if phase in [Phase.SHOOTOUT, Phase.AFTERMATH, Phase.OVER]:
		return
	first_shot = by_police
	fought = true
	_set_phase(Phase.SHOOTOUT)
	if DialogueManager.active_id == Parley.DIALOGUE:
		DialogueManager.stop()
	if not grid.is_ready():
		grid.build(space(), 1 << 20)
	_fire_hold = 1.4
	AudioManager.play_music("confronto", 0.5)
	panic = Panic.start(director, director.crowd, center)
	for n in civilians:
		n.rig.pose = "cower"
	for o in foes:
		if o.is_active():
			o.engage()
	for a in allies:
		a.engage()
	if not allies.is_empty():
		allies[0].say("abriram")


## Quem pode disparar agora: poucos por vez, e ninguém logo depois de Ventura ser atingido.
func may_fire(o: Opponent) -> bool:
	if phase != Phase.SHOOTOUT or _fire_hold > 0.0:
		return false
	var busy := 0
	for f in foes:
		if f != o and f.state == Opponent.State.PEEK:
			busy += 1
	return busy < (2 if foes.size() > 2 else 1)


func pick_target(o: Opponent) -> Node3D:
	var best: Node3D = null
	var best_score := 0.0
	var list: Array = [] if player.downed else [[player, 1.0]]
	for a in allies:
		list.append([a.npc, 0.5])
	for it: Array in list:
		var n: Node3D = it[0]
		var s := float(it[1]) * (1.0 if o.can_see(n) else 0.35) * rng.randf_range(0.7, 1.3)
		s /= 1.0 + n.global_position.distance_to(o.position()) * 0.03
		if s > best_score:
			best_score = s
			best = n
	return best


func ally_target(a: Ally) -> Opponent:
	var best: Opponent = null
	var best_d := INF
	for o in foes:
		if o.is_armed():
			var d := o.position().distance_to(a.position()) * (1.0 if o.state == Opponent.State.PEEK else 1.4)
			if d < best_d:
				best_d = d
				best = o
	return best


func on_player_shot(from: Vector3, hit: Dictionary, w: Firearm) -> void:
	var o := foe_of(hit.node)
	if w.is_stun():
		if o != null and o.is_active():
			hits += 1
			o.stun(float(w.def.atordoa))
			if phase == Phase.SNEAK:
				_noise(o.position(), 9.0)
		return
	shots += 1
	if phase == Phase.SNEAK:
		alarm(null)
	open_fire(true)
	var dir: Vector3 = ((hit.pos as Vector3) - from).normalized()
	if o != null and o.is_armed():
		hits += 1
		o.hurt(w.damage_at(float(hit.dist)), dir)
	for f in foes:
		if f != o and f.is_active() and _dist_to_line(f.position() + Vector3(0, 1.0, 0), from, hit.pos) < NEAR_MISS:
			f.shake(0.03, "susto")


func on_ally_shot(_a: Ally, hit: Dictionary) -> void:
	var o := foe_of(hit.node)
	if o != null and o.is_armed():
		o.hurt(9.0, hit.dir)
	else:
		for f in foes:
			if f.is_active() and _dist_to_line(f.position() + Vector3(0, 1.0, 0), hit.from, hit.pos) < NEAR_MISS:
				f.shake(0.03, "susto")


func on_opponent_shot(o: Opponent, hit: Dictionary) -> void:
	var dir: Vector3 = hit.dir
	if hit.node == player:
		player.damage(o.gun.damage_at(float(hit.dist)) * rng.randf_range(0.85, 1.15), "tiro")
		player.rig.flinch(dir, 0.9)
		camera_rig.shake(0.7)
		_fire_hold = 0.85
		player_hit.emit(o.position())
		return
	for a in allies:
		if hit.node == a.npc:
			a.press(4.5, dir)
			return
	if _whizz <= 0.0 and _dist_to_line(player.head_position(), hit.from, hit.pos) < 1.5:
		_whizz = 0.25
		AudioManager.play_sfx("zunido", -7.0, rng.randf_range(0.9, 1.15))
		camera_rig.shake(0.16)


static func _dist_to_line(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var k := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * k)


## Barulho perto de quem está de vigia.
func _noise(at: Vector3, reach: float) -> void:
	for o in foes:
		if o.state == Opponent.State.POST and o.position().distance_to(at) < reach:
			o.aware = minf(1.0, o.aware + 0.6)


# ------------------------------------------------------------------ ordem ("Larga a arma!")

func verb() -> String:
	if not _stage.is_empty() or player.downed:
		return ""
	if phase == Phase.SNEAK:
		return "Se anunciar" if can_announce() else ""
	if phase == Phase.STANDOFF:
		return "Conversar" if can_talk() else ""
	if phase == Phase.SHOOTOUT and aimed_foe() != null:
		return "Larga a arma!"
	return ""


func order() -> void:
	if can_announce() and _stage.is_empty():
		DialogueManager.bark("ventura", PoliceText.line("confronto/ventura/anuncia"))
		announce(ANNOUNCED)
	elif phase == Phase.STANDOFF and can_talk():
		talk()
	elif phase == Phase.SHOOTOUT and _shout_cd <= 0.0:
		var o := aimed_foe()
		if o != null:
			_shout_cd = SHOUT_EVERY
			var kind := "larga_ferido" if o.health < 45.0 else ("larga_cercado" if active_foes().size() == 1 else "larga")
			DialogueManager.bark("ventura", PoliceText.line("confronto/ventura/" + kind, o.person))
			o.ordered(pressure_on(o))


## O envolvido de pé mais perto do centro da tela, ao alcance da voz.
func aimed_foe() -> Opponent:
	var ray := camera_rig.view_ray()
	var best: Opponent = null
	var best_a := deg_to_rad(20.0)
	for o in foes:
		if not o.is_active() or o.position().distance_to(player.global_position) > ORDER_RANGE:
			continue
		var a := (ray[1] as Vector3).angle_to(o.position() + Vector3(0, 1.1, 0) - (ray[0] as Vector3))
		if a < best_a:
			best_a = a
			best = o
	return best


## O que pesa contra quem ainda segura a arma: estar só, exposto, sem munição, machucado, cercado.
func pressure_on(o: Opponent) -> float:
	var p := 0.0
	var n := active_foes().size()
	if n == 1:
		p += 0.3
	if foes.size() > n:
		p += 0.12
	if o.gun == null or o.gun.is_empty():
		p += 0.3
	if o.health < 50.0:
		p += 0.25
	if o.state in [Opponent.State.MOVE, Opponent.State.STUNNED]:
		p += 0.2
	var pinned := 0
	for q in police_points(o.position()):
		if not o.is_protected_from(q):
			pinned += 1
	p += minf(pinned * 0.15, 0.3)
	if player.global_position.distance_to(o.position()) < 9.0 and gunplay.drawn:
		p += 0.15
	return p


# ------------------------------------------------------------------ o que acontece com cada um

func bark(o: Opponent, event: String) -> void:
	if DialogueManager.is_active():
		return
	o.npc.comment(PoliceText.line("confronto/falas/" + event, o.person))


func _shake_others(o: Opponent, amount: float) -> void:
	var left := active_foes()
	for f in left:
		if f != o:
			f.shake(amount + (0.12 if left.size() == 1 else 0.0), "sozinho" if left.size() == 1 else "")


func on_surrender(o: Opponent) -> void:
	_shake_others(o, 0.09)


func on_stunned(o: Opponent) -> void:
	bark(o, "choque")
	_shake_others(o, 0.08)


func on_wounded(o: Opponent) -> void:
	_shake_others(o, 0.13)


## Sem socorro por tempo demais.
func on_worsened(_o: Opponent) -> void:
	EventBus.notify("Alguém ferido está piorando. Socorra logo.", "negative")


func on_cuffed(_o: Opponent) -> void:
	GameState.service_count("conducoes")


func on_aided(_o: Opponent) -> void:
	GameState.service_count("socorros")


func on_fled(o: Opponent) -> void:
	_by_npc.erase(o.npc.get_instance_id())
	o.release()
	director.crowd.run_off(o.npc, player.global_position)
	_shake_others(o, 0.12)


## Arma largada no chão: fica em cena até o fim.
func drop_gun(kind: String, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = HandProp.mesh_for(kind)
	add_child(mi)
	var y: Variant = WalkProbe.ground_y(space(), at)
	mi.global_transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.FORWARD, PI * 0.5),
		Vector3(at.x, (float(y) if y != null else at.y) + 0.02, at.z))
	AudioManager.play_sfx_3d("impacto_metal", at, -10.0, 1.4)


# ------------------------------------------------------------------ algemar, socorrer, render

func npc_prompt(n: NPC) -> String:
	var o := foe_of(n)
	if o == null or not _stage.is_empty() or player.downed or DialogueManager.is_active():
		return ""
	match o.state:
		Opponent.State.SURRENDER:
			return "Algemar"
		Opponent.State.STUNNED:
			return "Algemar antes que se recupere"
		Opponent.State.WOUNDED:
			return "Socorrer" if phase == Phase.AFTERMATH or not _under_fire() else ""
		Opponent.State.POST:
			return "Render em silêncio" if _behind(o) else ""
	return ""


func npc_interacted(n: NPC, _by: Node) -> void:
	var o := foe_of(n)
	if npc_prompt(n) == "":
		return
	match o.state:
		Opponent.State.SURRENDER, Opponent.State.STUNNED:
			start_stage("algemar", o)
		Opponent.State.WOUNDED:
			start_stage("socorrer", o)
		Opponent.State.POST:
			start_stage("render", o)


func _under_fire() -> bool:
	for o in foes:
		if o.is_armed() and o.position().distance_to(player.global_position) < 40.0:
			return true
	return false


## Ventura está nas costas de alguém que ainda não percebeu nada?
func _behind(o: Opponent) -> bool:
	if phase != Phase.SNEAK or o.aware >= 0.6:
		return false
	var to := player.global_position - o.position()
	to.y = 0.0
	return to.length() < 2.3 and (-o.npc.global_transform.basis.z).angle_to(to) > deg_to_rad(95.0)


func start_stage(kind: String, o: Opponent) -> void:
	# quem se rendeu não resiste; quem foi pego de surpresa ou atordoado, às vezes
	_stage = {"kind": kind, "foe": o, "t": 0.0, "walk": 0.0, "resists": kind != "socorrer"
		and o.state != Opponent.State.SURRENDER and Struggle.resists(o.person, true, "reclama")}
	gunplay.holster(true)
	player.cover.leave()
	player.crouching = false
	player.set_control(false)
	var b := o.npc.global_transform.basis
	var spots: Array[Vector3] = [b.z * 0.64, b.x * 0.72, -b.x * 0.72, -b.z * 0.72]
	if kind == "socorrer":
		spots = [b.x * 0.72, -b.x * 0.72, -b.z * 0.78, b.z * 0.7]
	var at := player.global_position
	for s in spots:
		if o.npc.fits_at(o.position() + s):
			at = o.position() + s
			break
	player.glide_to(at, 2.8)
	o.caught = kind != "socorrer"
	if kind == "render":
		o.npc.rig.pose = "hands_up"
		o.npc.rig.look_target = null
		o.npc.hold()
	DialogueManager.bark("ventura", PoliceText.line("confronto/ventura/" + {"algemar": "algema", "socorrer": "socorro", "render": "silencio"}[kind], o.person))


func _step_stage(delta: float) -> void:
	if _stage.is_empty():
		return
	var o: Opponent = _stage.foe
	if player.downed or player.health <= 0.0:
		_stage = {}
		o.caught = false
		director.end_struggle()
		return
	if director.struggle != null:
		player.face_towards(o.position())
		return
	_stage.walk = float(_stage.walk) + delta
	if player.is_gliding() and float(_stage.walk) < 1.6:
		return
	player.glide_to(null)
	player.face_towards(o.position())
	player.rig.pose = "tend" if _stage.kind == "socorrer" else "cuffing"
	if _stage.kind != "socorrer" and o.npc.rig.pose in ["kneel", "hands_up", "stunned"] and float(_stage.t) > 0.5:
		o.npc.rig.pose = "cuffed"
	_stage.t = float(_stage.t) + delta
	if bool(_stage.resists) and float(_stage.t) > 0.6:
		_stage.resists = false
		director.start_struggle(o.npc, o.person).ended.connect(_on_struggle.bind(o))
		return
	if float(_stage.t) < float(STAGE_TIME[_stage.kind]):
		return
	var kind := String(_stage.kind)
	_stage = {}
	o.caught = false
	player.rig.pose = "idle"
	player.set_control(player.health > 0.0)
	match kind:
		"socorrer":
			o.aid()
			bark(o, "socorrido")
		"render":
			o.show_gun(false)
			o.cuff()
			bark(o, "render_quieto")
			GameState.service_count("rendicoes")
		_:
			o.show_gun(false)
			o.cuff()
			bark(o, "algemado")


## A pessoa resistiu à algema: foi contida ou se soltou (sem a arma, que ficou no chão).
func _on_struggle(held: bool, o: Opponent) -> void:
	if _stage.is_empty():
		return
	if held:
		o.npc.rig.pose = "cuffed"
		return
	_stage = {}
	o.caught = false
	player.rig.pose = "idle"
	player.set_control(player.health > 0.0)
	o.break_free()
	if phase == Phase.SNEAK:
		alarm(o)


func is_staging() -> bool:
	return not _stage.is_empty()


## Parceiros livres cuidam de quem espera (dando a Ventura a chance de ir primeiro).
func _assign_help() -> void:
	if allies.is_empty() or player.downed:
		return
	for o in foes:
		if not o.needs_police() or (not _stage.is_empty() and _stage.foe == o):
			o.waited = 0.0
			continue
		var kind := "socorrer" if o.state == Opponent.State.WOUNDED else "algemar"
		o.waited += 0.5
		if phase == Phase.SHOOTOUT and (kind == "socorrer" or _threat_near(o.position(), 13.0)):
			continue
		if o.waited < float(HELP_DELAY[kind]) or _helper_of(o) != null:
			continue
		for a in allies:
			if a.is_free():
				a.give_task(kind, o)
				break


func _threat_near(p: Vector3, reach: float) -> bool:
	var l := foe_points(p)
	return not l.is_empty() and l[0].distance_to(p) < reach


func _helper_of(o: Opponent) -> Ally:
	for a in allies:
		if a.state == Ally.State.TASK and a.task.get("foe") == o:
			return a
	return null


# ------------------------------------------------------------------ Ventura cai

## Chamado pelo Player quando a vida acaba. Verdadeiro: alguém vai levantá-lo.
func _on_player_fall() -> bool:
	fell += 1
	if phase != Phase.SHOOTOUT or allies.is_empty() or fell > 1:
		return false
	player.downed = true
	_stage = {}
	gunplay.holster(true)
	player.set_control(false)
	player.cover.leave()
	player.glide_to(null)
	player.rig.pose = "wounded"
	TimeWarp.pulse(0.35, 0.9)
	_lift_t = 0.0
	var best := allies[0]
	for a in allies:
		if a.position().distance_to(player.global_position) < best.position().distance_to(player.global_position):
			best = a
	best.give_task("levantar")
	return true


func _wait_for_help(delta: float) -> void:
	_lift_t += delta
	if _lift_t > 14.0:
		lift_player()          # o parceiro não achou caminho: não deixa a cena presa


func lift_player() -> void:
	if not player.downed:
		return
	player.downed = false
	player.health = LIFTED_HEALTH
	player.health_changed.emit(player.health, Player.MAX_HEALTH)
	player.rig.pose = "idle"
	player.set_control(true)
	_fire_hold = 2.0


# ------------------------------------------------------------------ fim

## Ninguém mais ameaça ninguém.
func _settle_down() -> void:
	var was_shooting := phase == Phase.SHOOTOUT
	_calm_t = 0.0
	_set_phase(Phase.AFTERMATH)
	if was_shooting:
		TimeWarp.pulse(0.4, 0.8)
		AudioManager.stop_music(3.5)
	if panic != null and is_instance_valid(panic):
		panic.calm()
	for n in civilians:
		if is_instance_valid(n):
			n.rig.pose = "idle"
			n.rig.look_target = null
	for a in allies:
		a.show_gun(true)
	if not allies.is_empty() and (was_shooting or needs_someone()):
		allies[0].say("fim" if fought or shots > 0 else "fim_conversa")
	if player.downed:
		lift_player()


## Como terminou, em uma palavra (chave de confronto.json/consequencias).
func outcome() -> String:
	var hurt := count_state([Opponent.State.WOUNDED, Opponent.State.AIDED])
	for o in foes:
		if o.grave:
			return "grave"
		if o.toy and o.state in [Opponent.State.WOUNDED, Opponent.State.AIDED]:
			return "engano"
	if hurt > 0:
		return "feridos"
	if foes.size() > 0 and count_state([Opponent.State.GONE, Opponent.State.FLEE]) >= foes.size():
		return "fugiram"
	if fought or shots > 0:
		return "rendicao"
	if foes.any(func(o: Opponent) -> bool: return o.toy):
		return "brinquedo"
	return "conversa" if parley != null and parley.rounds > 0 else "silencio"


func result(how: String) -> Dictionary:
	return {
		"id": id, "how": how, "foes": foes.size(), "cuffed": count_state([Opponent.State.CUFFED]),
		"wounded": count_state([Opponent.State.WOUNDED, Opponent.State.AIDED]), "fled": count_state([Opponent.State.GONE, Opponent.State.FLEE]),
		"shots": shots, "hits": hits, "foe_shots": foes.reduce(func(n: int, o: Opponent) -> int: return n + o.shots, 0), "first_shot": first_shot, "fell": fell, "lied": lied, "time": time,
	}


func _finish() -> void:
	var r := result(outcome())
	_close()
	var cuffed: Array[NPC] = []
	var hurt: Array[NPC] = []
	for o in foes:
		if o.state == Opponent.State.CUFFED:
			cuffed.append(o.npc)
		elif o.state == Opponent.State.AIDED:
			hurt.append(o.npc)
		elif o.state == Opponent.State.FLEE:
			director.crowd.run_off(o.npc, player.global_position)
	if not cuffed.is_empty() or not hurt.is_empty():
		if bool(aftermath.get("inside", false)):
			aftermath["walk"] = grid
		after = Aftermath.start(director, cuffed, hurt, aftermath)
	ended.emit(r)


## Ventura foi embora: quem estava armado some.
func _abandon() -> void:
	var r := result("fugiram")
	_close()
	for o in foes:
		if o.state != Opponent.State.GONE and is_instance_valid(o.npc):
			director.crowd.dismiss(o.npc, true)
	ended.emit(r)


func _close() -> void:
	_set_phase(Phase.OVER)
	_stage = {}
	if panic != null and is_instance_valid(panic):
		panic.calm()
	AudioManager.stop_music(3.0)
	player.catch_fall = Callable()
	for o in foes:
		if o.state != Opponent.State.GONE:
			o.release()
	for a in allies:
		a.release()
		a.npc.rig.pose = "idle"
		if a.npc.busy_by == self:
			a.npc.hand_back()
	for n in civilians:
		if is_instance_valid(n) and n.busy_by == self:
			n.hand_back()


## Desfaz na hora, sem consequências (teletransporte, fim da partida, morte).
func cancel() -> void:
	if phase == Phase.OVER:
		return
	var had_stage := not _stage.is_empty()
	_close()
	TimeWarp.reset()
	if DialogueManager.active_id == Parley.DIALOGUE:
		DialogueManager.stop()
	player.downed = false
	if had_stage or player.rig.pose in ["wounded", "cuffing", "tend"]:
		player.rig.pose = "idle"
	for o in foes:
		if o.state != Opponent.State.GONE and is_instance_valid(o.npc):
			director.crowd.dismiss(o.npc, false)
	ended.emit(result(""))
