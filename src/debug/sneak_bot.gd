class_name SneakBot
extends RefCounted
## Robô que entra sem ser visto: escolhe quem ninguém está olhando, dá a volta no campo de visão dos
## outros, chega pelas costas (a pé de longe, abaixado de perto) e rende em silêncio. Usa os comandos do
## jogador e não é perfeito: se alguém percebe, a cena segue para o impasse, como com qualquer pessoa.
## Com um `errand` (um botão a apertar, por exemplo), vai primeiro até lá, sempre que ninguém olha para o lugar.
## Serve aos testes e ao robô que joga a campanha.

const GRASP := 1.35               # a que distância das costas ele quer chegar
const PATIENCE := 45.0            # segundos parado esperando a hora, antes de arriscar
const SEEN_COST := 14.0           # quanto custa, no caminho, um passo à vista de alguém

var fight: Confrontation
var player: Player
var taken := 0
var errand := Vector3.INF

var _target: Opponent
var _bound := false               # a caminho do `errand`
var _path := PackedVector3Array()
var _i := 0
var _t := 0.0
var _map_t := 0.0
var _seen: Array[Vector2i] = []   # células à vista de alguém, com custo alto na malha
var _waited := 0.0


func _init(f: Confrontation) -> void:
	fight = f
	player = f.player
	player.use_input_override = true


func stop() -> void:
	player.input_override = Vector2.ZERO
	player.use_input_override = false
	player.crouching = false
	_forget_views()


func tick(delta: float) -> void:
	player.input_override = Vector2.ZERO
	if fight.phase != Confrontation.Phase.SNEAK or fight.is_staging() or not fight.grid.is_ready():
		return
	_t -= delta
	_map_t -= delta
	if _map_t <= 0.0:
		_map_t = 1.0
		_note_views()
	if _t <= 0.0:
		_t = 0.3
		_think()
	if _target != null and fight.npc_prompt(_target.npc) != "":
		fight.npc_interacted(_target.npc, player)
		taken += 1
		_target = null
		_waited = 0.0
		return
	player.crouching = _near_someone(Opponent.BEHIND + 0.4) or _in_view(player.global_position, Opponent.SIGHT)
	if _target == null and not _bound or _i >= _path.size():
		_waited += delta
		return
	_walk(delta)


# ------------------------------------------------------------------ a hora certa

func _think() -> void:
	_target = null
	_bound = errand.is_finite() and not _in_view(errand, Opponent.SIGHT)
	if _bound:
		_path = fight.grid.path(player.global_position, errand)
		_i = 0
		return
	var best_d := INF
	for o in fight.active_foes():
		if _waited < PATIENCE and (_is_watched(o) or o.beat.size() > 1 and _faces(o)):
			continue
		var path := fight.grid.path(player.global_position, _back_of(o))
		var d := 0.0
		var from := player.global_position
		for p in path:
			d += from.distance_to(p)
			from = p
		if _waited < PATIENCE and maxf(0.0, d - Opponent.BEHIND) / 3.1 + 2.8 > _turns_in(o):
			continue          # não dá tempo: ele vai se virar antes
		if not path.is_empty() and d < best_d:
			best_d = d
			_target = o
			_path = path
			_i = 0


func _back_of(o: Opponent) -> Vector3:
	return o.position() + o.npc.global_transform.basis.z * GRASP


## Outra pessoa veria este ser rendido?
func _is_watched(o: Opponent) -> bool:
	return fight.active_foes().any(func(w: Opponent) -> bool: return w != o and _sees(w, o.position(), 16.0, 66.0))


## Células que alguém vê, mesmo com Ventura abaixado: o caminho dá a volta nelas.
func _note_views() -> void:
	_forget_views()
	var g := fight.grid
	var reach := ceili((Opponent.SIGHT_LOW + 1.5) / WalkGrid.CELL)
	for w in fight.active_foes():
		var fwd := -w.npc.global_transform.basis.z
		var c := g.cell_of(w.position())
		for dz in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				var n := c + Vector2i(dx, dz)
				if not g.is_free(n):
					continue
				var d := Vector3(dx, 0, dz)
				if d.length() < reach and (d.length() < 2.0 or fwd.angle_to(d) < deg_to_rad(70.0)):
					g._astar.set_point_weight_scale(n, SEEN_COST)
					_seen.append(n)


func _forget_views() -> void:
	if is_instance_valid(fight):
		for n in _seen:
			fight.grid._astar.set_point_weight_scale(n, 1.0)
	_seen.clear()


## Segundos até quem faz ronda dar meia-volta (quem fica parado não se vira).
func _turns_in(o: Opponent) -> float:
	if o.beat.size() < 2:
		return INF
	var left := o.position().distance_to(o.beat[o._beat_i])
	return left / 1.15 + 2.5 if o._t <= 0.0 else 0.0


## O alvo está olhando para onde Ventura está?
func _faces(o: Opponent) -> bool:
	return _sees(o, player.global_position, 15.0, 85.0)


func _in_view(at: Vector3, reach: float) -> bool:
	return fight.active_foes().any(func(w: Opponent) -> bool: return _sees(w, at, reach, 66.0))


func _sees(w: Opponent, at: Vector3, reach: float, cone: float) -> bool:
	var to := at - w.position()
	to.y = 0.0
	return to.length() < reach and (-w.npc.global_transform.basis.z).angle_to(to) < deg_to_rad(cone) \
		and Ballistics.open(fight.space(), w.eye(), at + Vector3(0, 0.9, 0))


func _near_someone(reach: float) -> bool:
	return fight.active_foes().any(func(w: Opponent) -> bool: return w.position().distance_to(player.global_position) < reach)


# ------------------------------------------------------------------ andar

func _walk(delta: float) -> void:
	var d := _path[_i] - player.global_position
	d.y = 0.0
	if d.length() < 0.3:
		_i += 1
		return
	d = d.normalized()
	# não dá um passo para dentro do campo de visão de alguém
	if _waited < PATIENCE and _in_view(player.global_position + d * 0.9, Opponent.SIGHT_LOW + 1.0) and not _in_view(player.global_position, Opponent.SIGHT_LOW + 1.0):
		_waited += delta
		return
	player.camera_rig.yaw = CityLayout.yaw_from_dir(d)
	player.input_override = Vector2(0, -1)
