class_name FightBot
extends RefCounted
## Robô que enfrenta um confronto como um jogador mediano: procura cobertura, espia, atira com mão
## imprecisa, abaixa quando é atingido, recarrega, usa o kit, manda largar a arma e, no fim, algema e
## socorre. Usa os mesmos comandos do jogador. Serve aos testes de combate e às fotos.

enum Do { MOVE, HIDE, SHOOT, WORK }

var fight: Confrontation
var player: Player
var gunplay: Gunplay
var doing := Do.MOVE
var skill := 1.0                  # multiplica o erro da mão (menor = melhor)
var orders := true                # grita para largarem a arma
var finish_work := true           # algema e socorre no fim
var hits_taken := 0
var lowest := 100.0
var covers := 0                   # coberturas usadas
var fails := 0                    # tentativas de encostar sem conseguir

var _path := PackedVector3Array()
var _i := 0
var _spot: Dictionary = {}
var _last := Vector3.INF          # cobertura de onde não se via ninguém
var _blind := 0
var _t := 0.0
var _slow := 0.0                  # tempo sem sair do lugar, a caminho...
var _from := Vector3.ZERO         # ... e o lugar
var _seen := 0.0
var _shots := 0
var _order_t := 2.0
var _stick: BotStick
var _goal := Vector3.ZERO
var _foe: Opponent
var _jitter := Vector3.ZERO
var _jitter_t := 0.0
var _rng := RandomNumberGenerator.new()


func _init(f: Confrontation, p_seed: int = 7) -> void:
	fight = f
	player = f.player
	gunplay = f.gunplay
	_stick = BotStick.new(player)
	_rng.seed = p_seed
	f.player_hit.connect(func(_from: Vector3) -> void:
		hits_taken += 1
		if doing == Do.SHOOT:
			_duck(1.6))


func stop() -> void:
	_stick.drop()
	gunplay.bot_aim = false
	gunplay.bot_fire = false
	gunplay.bot_point = null


func tick(delta: float) -> void:
	player.input_override = Vector2.ZERO
	gunplay.bot_fire = false
	if player.downed or player.health <= 0.0 or fight.is_staging() or DialogueManager.is_active():
		gunplay.bot_aim = false
		return
	_order_t -= delta
	lowest = minf(lowest, player.health)
	if fight.phase == Confrontation.Phase.AFTERMATH or _nobody_armed():
		gunplay.bot_aim = false
		_clean_up(delta)
		return
	if fight.phase != Confrontation.Phase.SHOOTOUT:
		return
	if not gunplay.drawn:
		gunplay.draw()
	if not fight.grid.contains(player.global_position):
		_come_closer(delta)
		return
	match doing:
		Do.MOVE:
			_move(delta)
		Do.HIDE:
			_hide(delta)
		Do.SHOOT:
			_shoot(delta)


func _nobody_armed() -> bool:
	return fight.foe_points(player.global_position).is_empty()


# ------------------------------------------------------------------ andar

func _go(to: Vector3) -> bool:
	_goal = to
	var people: Array[Vector3] = []
	for o in fight.foes:
		if is_instance_valid(o.npc) and o.position().distance_to(to) > 0.6:
			people.append(o.position())
	_path = fight.grid.path(player.global_position, to, people)
	if _path.is_empty():
		_path = fight.grid.path(player.global_position, to)
	_i = 0
	_stick.rest()
	return not _path.is_empty()


## Longe demais para resolver qualquer coisa: chega perto antes de pensar em cobertura.
func _come_closer(delta: float) -> void:
	gunplay.bot_aim = false
	if player.cover.active:
		player.cover.leave()
	player.crouching = false
	if _i >= _path.size() or _goal != fight.center:
		_goal = fight.center
		_path = fight.way_in(player.global_position, _goal)
		_i = 0
	_spot = {}
	doing = Do.MOVE
	_walk(delta, true)


## Segue o caminho com o eixo de movimento. Verdadeiro quando chega.
func _walk(delta: float, sprint: bool = false) -> bool:
	if _i >= _path.size():
		Input.action_release("sprint")
		return true
	var d := _path[_i] - player.global_position
	d.y = 0.0
	if d.length() < 0.3:
		_i += 1
		return _i >= _path.size()
	# contornou alguém no caminho: o resto do trajeto pode ter mudado
	if _stick.swerved() and _go(_goal):
		return false
	_stick.push(d, delta)
	if sprint:
		Input.action_press("sprint")
	return false


func _pick_cover() -> void:
	var threats := fight.foe_points(player.global_position)
	var far := 22.0 if covers < 2 else 15.0          # vai chegando mais perto
	if _blind >= 2:
		# daqui não se vê ninguém: contorna até enxergar, como qualquer jogador
		_blind = 0
		_spot = CoverFinder.sight(fight.space(), fight.grid, player.global_position, threats[0], {}, _rng)
		if not _spot.is_empty() and _go(_spot.pos):
			return
	_spot = CoverFinder.search(fight.space(), fight.grid, player.global_position, threats,
		{"reach": 16.0, "near": 6.0, "far": far, "avoid": _last, "taken": fight.taken_spots(null).filter(func(p: Vector3) -> bool: return p.distance_to(player.global_position) > 0.5)}, _rng)
	if _spot.is_empty() or not _go(_spot.pos):
		_spot = {}
		_path = PackedVector3Array()


func _move(delta: float) -> void:
	gunplay.bot_aim = false
	if player.cover.active:
		player.cover.leave()
	if _spot.is_empty():
		_pick_cover()
		if _spot.is_empty():
			doing = Do.SHOOT       # sem cobertura nenhuma: enfrenta em pé
			_t = 2.0
			return
	_look_at_foe()
	if not _walk(delta, true):
		# preso em alguma coisa no caminho, ou só balançando de um lado para o outro: desiste daquele lugar
		_slow += delta
		if player.global_position.distance_to(_from) > 0.9:
			_from = player.global_position
			_slow = 0.0
		if _slow > 2.6:
			_slow = 0.0
			fails += 1
			_last = _spot.pos
			_spot = {}
		return
	covers += 1
	if not player.take_cover():
		fails += 1
		player.crouching = true
	doing = Do.HIDE
	_t = _rng.randf_range(0.5, 1.1)


func _look_at_foe() -> void:
	var l := fight.foe_points(player.global_position)
	if not l.is_empty():
		var d := l[0] - player.global_position
		player.camera_rig.yaw = CityLayout.yaw_from_dir(d)
		player.camera_rig.pitch = 0.0


# ------------------------------------------------------------------ cobertura e tiro

func _duck(seconds: float) -> void:
	doing = Do.HIDE
	gunplay.bot_aim = false
	_t = seconds
	_shots = 0


func _hide(delta: float) -> void:
	gunplay.bot_aim = false
	_look_at_foe()
	_t -= delta
	var w := gunplay.weapon()
	if player.health < 50.0 and gunplay.kit_count() > 0 and gunplay.healing <= 0.0:
		gunplay.heal()
	if gunplay.healing > 0.0 or w.is_reloading():
		return
	if w.loaded <= 3 and not w.is_dry() and w.start_reload():
		return
	if _t > 0.0:
		return
	_foe = _visible_foe()
	if _foe != null:
		_blind = 0
		doing = Do.SHOOT
		_t = _rng.randf_range(1.6, 2.6)
		_shots = 0
		_seen = 0.0
		return
	_seen += delta
	if _seen > 4.0:
		_seen = 0.0
		_blind += 1
		_last = player.global_position
		_spot = {}
		player.crouching = false
		doing = Do.MOVE


## Alguém armado que dá para ver levantando ou saindo pela quina.
func _visible_foe() -> Opponent:
	var best: Opponent = null
	var best_d := INF
	var eyes: Array[Vector3] = [player.global_position + Vector3(0, 1.45, 0)]
	if player.cover.active and player.cover.high:
		for s: float in [1.0, -1.0]:
			eyes.append(eyes[0] + player.cover.tangent() * s * 0.9)
	for o in fight.foes:
		if not o.is_armed():
			continue
		for e in eyes:
			if Ballistics.open(fight.space(), e, fight.body_of(o.npc)):
				var d := o.position().distance_to(player.global_position)
				if d < best_d:
					best_d = d
					best = o
	return best


func _shoot(delta: float) -> void:
	_t -= delta
	if _foe == null or not _foe.is_armed():
		_foe = _visible_foe()
	if _foe == null or _t <= 0.0 or _shots >= 5:
		_duck(_rng.randf_range(0.8, 1.5))
		return
	_jitter_t -= delta
	if _jitter_t <= 0.0:
		_jitter_t = 0.22
		var d := _foe.position().distance_to(player.global_position)
		var r := d * 0.028 * skill
		_jitter = Vector3(_rng.randfn(0.0, r), _rng.randfn(0.0, r * 0.8), _rng.randfn(0.0, r))
	var at := fight.body_of(_foe.npc) + _jitter
	var to := at - player.global_position
	player.camera_rig.yaw = CityLayout.yaw_from_dir(to)
	player.camera_rig.pitch = atan2(to.y - 1.45, Vector2(to.x, to.z).length())
	gunplay.bot_point = at
	gunplay.bot_aim = true
	if orders and _order_t <= 0.0 and fight.verb() != "":
		_order_t = 5.0
		fight.order()
	if gunplay.is_ready_to_fire() and gunplay.weapon().can_fire() and gunplay.weapon().bloom < 1.4 and _t < 1.9:
		gunplay.bot_fire = true
		_shots += 1
	if gunplay.weapon().is_empty():
		_duck(0.3)


# ------------------------------------------------------------------ depois

func _clean_up(delta: float) -> void:
	doing = Do.WORK
	if player.cover.active:
		player.cover.leave()
	player.crouching = false
	if not finish_work:
		return
	var best: Opponent = null
	var best_d := INF
	for o in fight.foes:
		if o.needs_police():
			var d := o.position().distance_to(player.global_position) - (6.0 if o.state == Opponent.State.WOUNDED else 0.0)
			if d < best_d:
				best_d = d
				best = o
	if best == null:
		return
	if best.position().distance_to(player.global_position) < 1.9:
		if fight.npc_prompt(best.npc) != "":
			fight.npc_interacted(best.npc, player)
		return
	if best != _foe or _i >= _path.size():
		_foe = best
		if not _go(best.position()):
			_path = PackedVector3Array([best.position()])
			_i = 0
	var to := best.position() - player.global_position
	player.camera_rig.yaw = CityLayout.yaw_from_dir(to)
	_walk(delta)
