class_name Aftermath
extends Node
## Depois de um confronto: a ambulância busca quem foi socorrido e a viatura leva quem foi algemado.
## Corre sozinho, em segundo plano, enquanto o jogo segue; some quando os dois carros vão embora.
## Quem foi preso e ainda tem o que dizer (offer_talk) espera sentado até a conversa ou até a viatura.

const GROUP := "depois"

var director: PoliceDirector
var _jobs: Array[Dictionary] = []      # {unit, kind, people, ready}
var _waiting: Array[NPC] = []
var _talks: Dictionary = {}            # id da instância → {prompt, act}
var _how: Dictionary = {}


## `how` (opcional): access (Vector3: onde os carros param), walk (WalkGrid de um lugar murado, para quem
## vem a pé) e patrol_delay (segundos até a viatura sair).
static func start(p_director: PoliceDirector, cuffed: Array[NPC], hurt: Array[NPC], how: Dictionary = {}) -> Aftermath:
	var a := Aftermath.new()
	a.name = "Depois"
	a.director = p_director
	a._how = how
	p_director.add_child(a)
	a.add_to_group(GROUP)
	for n in cuffed + hurt:
		n.busy_by = a
		a._waiting.append(n)
	if not hurt.is_empty():
		a._call("ambulancia", hurt, 6.0)
	if not cuffed.is_empty():
		a._call("viatura", cuffed, float(how.get("patrol_delay", 9.0 if hurt.is_empty() else 14.0)))
	return a


func _call(kind: String, people: Array[NPC], delay: float) -> void:
	var u := SupportUnit.new()
	director.world_root.add_child(u)
	u.delay = delay
	u.attend = people[0]
	u.walk = _how.get("walk")
	if not u.request(director.layout, director.crowd, _how.get("access", people[0].global_position), kind):
		u.queue_free()
		_vanish(people)
		return
	var job := {"unit": u, "kind": kind, "people": people, "ready": false}
	_jobs.append(job)
	u.ready_to_receive.connect(_on_ready.bind(job))
	u.left.connect(_on_left.bind(u))


func _on_ready(job: Dictionary) -> void:
	job.ready = true
	if job.kind == "viatura" and director.gunplay.restock():
		EventBus.notify("A viatura repôs sua munição e seus curativos.", "info")


func _process(_delta: float) -> void:
	for job in _jobs:
		# ninguém é levado no meio de uma frase
		if bool(job.ready) and not _in_talk(job.people):
			job.ready = false
			_hand_over(job)


func _in_talk(people: Array[NPC]) -> bool:
	return people.any(func(n: NPC) -> bool: return is_instance_valid(n) and n.is_in_dialogue())


func _hand_over(job: Dictionary) -> void:
	var u: SupportUnit = job.unit
	var list: Array[NPC] = []
	for n: NPC in job.people:
		if is_instance_valid(n) and n.busy_by == self:
			n.rig.pose = "idle" if job.kind == "ambulancia" else "cuffed"
			if n.rig.has_helmet():
				n.rig.wear_helmet(false)           # quem caiu de uma moto: só o socorrista o tira
				AudioManager.play_sfx_3d("capacete", n.head_position(), -8.0, 1.0, 14.0)
			list.append(n)
			_waiting.erase(n)
	if list.is_empty():
		u.dismiss()
	else:
		u.take_all(list)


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


# ------------------------------------------------------------------ quem ainda tem o que dizer

## Oferece uma conversa com alguém que espera a viatura. Vale uma vez.
func offer_talk(n: NPC, prompt: String, act: Callable) -> void:
	_talks[n.get_instance_id()] = {"prompt": prompt, "act": act}


## A viatura que ainda não saiu sai agora: não há mais o que esperar.
func hurry() -> void:
	_talks.clear()
	for job in _jobs:
		(job.unit as SupportUnit).hurry(2.0)


func npc_prompt(n: NPC) -> String:
	var t: Dictionary = _talks.get(n.get_instance_id(), {})
	return String(t.prompt) if not t.is_empty() and not DialogueManager.is_active() else ""


func npc_interacted(n: NPC, _by: Node) -> void:
	if npc_prompt(n) == "":
		return
	var t: Dictionary = _talks[n.get_instance_id()]
	(t.act as Callable).call()
	hurry()


## Desfaz na hora (teletransporte, fim da partida).
func cancel() -> void:
	for n in _waiting:
		if is_instance_valid(n) and n.busy_by == self:
			director.crowd.dismiss(n, true)
	_waiting.clear()
	queue_free()
