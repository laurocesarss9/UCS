class_name Aftermath
extends Node
## Depois de um confronto: a ambulância busca quem foi socorrido e a viatura leva quem foi algemado.
## Corre sozinho, em segundo plano, enquanto o jogo segue; some quando os dois carros vão embora.

const GROUP := "depois"

var director: PoliceDirector
var _jobs: Array[Dictionary] = []      # {unit, people}
var _waiting: Array[NPC] = []


static func start(p_director: PoliceDirector, cuffed: Array[NPC], hurt: Array[NPC]) -> Aftermath:
	var a := Aftermath.new()
	a.name = "Depois"
	a.director = p_director
	p_director.add_child(a)
	a.add_to_group(GROUP)
	for n in cuffed + hurt:
		n.busy_by = a
		a._waiting.append(n)
	if not hurt.is_empty():
		a._call("ambulancia", hurt, 6.0)
	if not cuffed.is_empty():
		a._call("viatura", cuffed, 9.0 if hurt.is_empty() else 14.0)
	return a


func _call(kind: String, people: Array[NPC], delay: float) -> void:
	var u := SupportUnit.new()
	director.world_root.add_child(u)
	u.delay = delay
	u.attend = people[0]
	if not u.request(director.layout, director.crowd, people[0].global_position, kind):
		u.queue_free()
		_vanish(people)
		return
	_jobs.append({"unit": u, "people": people})
	u.ready_to_receive.connect(func() -> void:
		var list: Array[NPC] = []
		for n in people:
			if is_instance_valid(n) and n.busy_by == self:
				n.rig.pose = "idle" if kind == "ambulancia" else "cuffed"
				list.append(n)
				_waiting.erase(n)
		if list.is_empty():
			u.dismiss()
		else:
			u.take_all(list))
	u.left.connect(_on_left.bind(u))


func _on_left(u: SupportUnit) -> void:
	for i in range(_jobs.size() - 1, -1, -1):
		if _jobs[i].unit == u:
			_jobs.remove_at(i)
	if _jobs.is_empty():
		queue_free()


## Sem rua por perto: ninguém fica plantado para sempre.
func _vanish(people: Array[NPC]) -> void:
	for n in people:
		_waiting.erase(n)
		director.crowd.dismiss(n, true)
	if _jobs.is_empty():
		queue_free()


func npc_prompt(_n: NPC) -> String:
	return ""


## Desfaz na hora (teletransporte, fim da partida).
func cancel() -> void:
	for n in _waiting:
		if is_instance_valid(n) and n.busy_by == self:
			director.crowd.dismiss(n, true)
	_waiting.clear()
	queue_free()
