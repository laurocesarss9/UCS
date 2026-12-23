class_name Panic
extends Node
## A rua quando alguém aponta uma arma ou dispara: quem está perto se encolhe protegendo a cabeça,
## quem está mais longe corre para longe, um ou outro filma de trás de alguma coisa. Quando acaba
## (calm), cada um se levanta aos poucos e segue a vida.

const GROUP := "panico"              # pode haver mais de um susto ao mesmo tempo
const TICK := 0.35
const NEAR := 8.0                    # mais perto que isso, quase todo mundo se encolhe
const MAX_PEOPLE := 26
const FILM_FROM := 24.0

var crowd: Crowd
var center := Vector3.ZERO
var radius := 45.0
var filmed := false
var active := true

var _people: Array[Dictionary] = []  # {npc, how: "encolhe"|"corre"|"filma", t}
var _seen: Dictionary = {}
var _accum := 0.0
var _rng := RandomNumberGenerator.new()


static func start(parent: Node, p_crowd: Crowd, at: Vector3, p_radius: float = 45.0) -> Panic:
	var p := Panic.new()
	p.name = "Panico"
	p.add_to_group(GROUP)
	p.crowd = p_crowd
	p.center = at
	p.radius = p_radius
	parent.add_child(p)
	if Traffic.current != null:
		Traffic.current.scare(at, p_radius + 12.0)
	p._rng.randomize()
	p._react()
	return p


## Acabou: quem se encolheu levanta e vai embora. O nó se apaga quando não houver mais ninguém.
func calm() -> void:
	active = false
	for d in _people:
		if d.how != "corre":
			d.t = minf(float(d.t), _rng.randf_range(1.5, 6.0))


func count() -> int:
	return _people.size()


func _physics_process(delta: float) -> void:
	_accum += delta
	if _accum < TICK:
		return
	var dt := _accum
	_accum = 0.0
	if active:
		_react()
	for i in range(_people.size() - 1, -1, -1):
		var d := _people[i]
		var n: NPC = d.npc
		if not is_instance_valid(n) or n.busy_by != self:
			_people.remove_at(i)
			continue
		d.t = float(d.t) - dt
		var over := float(d.t) <= 0.0
		if d.how == "corre":
			over = not n.is_walking() or float(d.t) <= -25.0
		elif active and d.how == "encolhe":
			d.t = maxf(float(d.t), 0.5)         # enquanto dura, ninguém se levanta
			over = false
		if over:
			_people.remove_at(i)
			_let_go(n)
	if not active and _people.is_empty():
		queue_free()


func _react() -> void:
	for n in crowd.people_near(center, radius):
		if _people.size() >= MAX_PEOPLE:
			return
		if _seen.has(n.get_instance_id()) or n.mode != NPC.Mode.AMBIENT:
			continue
		if n.busy_by != null and not (n.busy_by is Witnesses):
			continue
		_seen[n.get_instance_id()] = true
		n.busy_by = self
		n.rig.set_prop("celular", false)
		n.rig.look_target = null
		var d := n.global_position.distance_to(center)
		if d > FILM_FROM and _rng.randf() < 0.14 and not n.is_seated() and not n.has_umbrella():
			n.hold(center)
			n.rig.pose = "film"
			n.rig.set_prop("celular", true)
			filmed = true
			_people.append({"npc": n, "how": "filma", "t": _rng.randf_range(9.0, 16.0)})
		elif d < NEAR or _rng.randf() < 0.22 or not _run(n):
			_cower(n)
		else:
			_people.append({"npc": n, "how": "corre", "t": 0.0})


func _cower(n: NPC) -> void:
	n.set_umbrella(false)
	if n.is_seated():
		n.stand_up()
	n.hold()
	n.rig.pose = "cower"
	_people.append({"npc": n, "how": "encolhe", "t": _rng.randf_range(7.0, 13.0)})


## Corre pela rede de calçadas para longe do perigo.
func _run(n: NPC) -> bool:
	var g := crowd.layout.ped
	var from := n.global_position
	var a := g.nearest(from, 18.0)
	if a < 0:
		return false
	var away := from - center
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3.RIGHT
	for i in 7:
		var q := from + away.rotated(Vector3.UP, _rng.randf_range(-0.9, 0.9)) * _rng.randf_range(30.0, 60.0)
		q.y = crowd.layout.surface_height(q.x, q.z)
		var b := g.nearest(q, 25.0)
		if b < 0 or g.position(b).distance_to(center) < from.distance_to(center) + 12.0:
			continue
		var path := g.find_path(a, b)
		if path.size() < 2:
			continue
		# não passa pelo meio do perigo para fugir dele
		var worst := INF
		for p in path:
			worst = minf(worst, p.distance_to(center))
		if worst < minf(from.distance_to(center) * 0.75, 10.0):
			continue
		if n.is_seated():
			n.stand_up()
		n.set_umbrella(false)
		n.held = false
		n.walk_path(path, false, _rng.randf_range(3.6, 4.7))
		n.set_current_speed(2.0)
		return true
	return false


func _let_go(n: NPC) -> void:
	n.rig.set_prop("celular", false)
	n.busy_by = null
	n.held = false
	crowd.settle(n)


func _exit_tree() -> void:
	for d in _people:
		if is_instance_valid(d.npc) and (d.npc as NPC).busy_by == self:
			_let_go(d.npc)
	_people.clear()
