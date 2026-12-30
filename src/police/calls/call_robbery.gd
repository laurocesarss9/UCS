class_name CallRobbery
extends CallScene
## Assalto a um comércio do asfalto, com alguém armado na porta. Ventura chega antes do apoio e
## escolhe: ir por trás sem ser visto, conversar ou enfrentar (a pior ideia, com gente na calçada).
## Quem ameaça tem motivo próprio (desespero, hábito, cobrança de dívida) e a arma pode nem ser de
## verdade. O confronto é do Confrontation; aqui ficam o lugar, as pessoas, o policial que vem ajudar
## e a conversa com quem foi ameaçado.

const PATIENCE := 80.0               # segundos até irem embora com o dinheiro, se ninguém aparecer
const BACKUP := [30.0, 46.0]         # segundos até o apoio despontar na esquina, com Ventura já perto
const SHOUT_RANGE := 34.0
const JOIN := 13.0                   # a esta distância de Ventura, o apoio entra na situação
const CORNERS := 8                   # quantas esquinas compara para o apoio surgir
const CAR_SEEN := 20.0               # a polícia, reconhecida a esta distância da porta, espanta todo mundo...
const SIREN_HEARD := 60.0            # ... e a sirene, de bem mais longe

var fight: Confrontation
var how := ""                        # como o confronto terminou

var _case: Dictionary = {}
var _shop: Dictionary = {}
var _left := PATIENCE
var _shout := 1.2
var _turn := 0
var _panic: Panic
var _backup_t := 0.0
var _backup := 0                     # quem vem, na lista de oficiais
var _officer: NPC
var _joined := false
var _path := PackedVector3Array()
var _i := 0
var _replan := 0.0


func choose_place(center: Vector3) -> bool:
	for v: Dictionary in CallBook.deal(def.variantes, "variantes", police.hour()):
		_shop = find_shop(center, v.lugar)
		if _shop.is_empty() or String(_shop.district) == "sabia":
			continue
		place = shop_front(_shop, 2.6)
		_case = v
		return true
	return false


func compose() -> void:
	roles = (_case.papeis as Dictionary).duplicate()
	person("vitima", {"min_age": 26, "max_age": 66})
	for a: Dictionary in _case.armados:
		var p := person(String(a.chave), {"min_age": 20, "max_age": 48})
		p.fear = rng.randf_range(float(a.medo[0]), float(a.medo[1]))
		p.pride = rng.randf_range(float(a.orgulho[0]), float(a.orgulho[1]))
	var list: Array = PoliceText.node("apoio/oficiais")
	_backup = rng.randi() % list.size()
	_backup_t = rng.randf_range(BACKUP[0], BACKUP[1])
	words.merge({"na_loja": at_shop(_shop), "loja": String(_shop.title), "apoio": _backup_name(),
		"de_onde": "daqui mesmo, do porto" if district == "porto" else "lá do Porto Novo"}, true)


func accept() -> void:
	super.accept()
	police.radio("assalto_apoio", [["central", CallBook.fill(String(CallBook.pick(def.apoio, "assalto/apoio")), words)]])


func enter() -> void:
	var o: Vector2 = _shop.out
	var out := Vector3(o.x, 0.0, o.y)
	var side := Vector3(o.y, 0.0, -o.x)
	var door := free_near(shop_front(_shop, 0.75), 1.4)
	spawn("vitima", door, door + out, "hands_up").rig.mood = "medo"
	for a: Dictionary in _case.armados:
		var at := free_near(shop_front(_shop, 0.75 + float(a.fora), float(a.lado)), 1.6)
		# quem aponta olha para a porta (de costas para a rua); quem vigia olha ao longo da calçada
		spawn(String(a.chave), at, door if bool(a.get("aponta", false)) else at + side * float(a.lado) + out, "idle")
	_begin()


## As pessoas da cena passam para o confronto (espera se Ventura ainda estiver em outra ocorrência).
func _begin() -> void:
	if not police.is_idle():
		return
	if player.ride != null:
		_watch_car()
		return
	var foes: Array = []
	for a: Dictionary in _case.armados:
		var k := String(a.chave)
		var n: NPC = people[k]
		foes.append({"role": String(a.papel), "key": k, "npc": n, "person": files[k], "pose": "idle",
			"posto": n.global_position, "yaw": n.rotation.y, "ameaca": people.vitima if bool(a.get("aponta", false)) else null})
	# a malha da cena alcança Ventura onde ele estiver ao chegar
	var half := clampf(player.global_position.distance_to(place) + 5.0, 21.0, 32.0)
	fight = police.start_confrontation({
		"id": "assalto", "center": place, "half": Vector2(half, half), "phase": Confrontation.Phase.SNEAK, "tension": 0.4,
		"leader": "lider", "foes": foes, "civilians": [people.vitima],
		"exits": [along_path(place, along, 17.0), along_path(place, -along, 17.0)],
	})
	fight.alarmed.connect(func(_by: Opponent) -> void: (people.vitima as NPC).rig.pose = "cower")
	fight.ended.connect(_on_fight_ended)
	_panic = Panic.start(police, crowd, place, 15.0)


func tick(delta: float) -> void:
	_step_backup(delta)
	if how != "" or DialogueManager.is_active():
		return
	if fight == null:
		_begin()
	elif fight.phase == Confrontation.Phase.SNEAK:
		_shouts(delta)
		_left -= delta
		if _left <= 0.0:
			_left = INF
			for o in fight.active_foes():
				o.flee()


func on_wheels() -> String:
	if how != "":
		return super.on_wheels()
	return "Pare antes da esquina e chegue a pé: se virem a viatura, eles correm" if player.ride.is_recognized() \
		else "Pare por perto e desça: sem as luzes, ninguém sabe que é a polícia"


## Ventura ainda está no carro. Numa viatura que se reconhece, perto demais ou de sirene ligada, ele entrega a chegada:
## correm com o que pegaram.
func _watch_car() -> void:
	var car := player.ride
	var d := player.global_position.distance_to(place)
	if not car.is_recognized() or d > (SIREN_HEARD if car.siren == Vehicle.Siren.SOUND else CAR_SEEN):
		return
	for a: Dictionary in _case.armados:
		crowd.run_off(people[String(a.chave)], player.global_position)
	_panic = Panic.start(police, crowd, place, 12.0)
	_on_fight_ended({"how": "fugiram"})
	if not over:
		DialogueManager.bark("ventura", String(CallBook.pick(def.de_carro, "assalto/de_carro")))


## O que se ouve de longe, antes de alguém notar a polícia.
func _shouts(delta: float) -> void:
	_shout -= delta
	if _shout > 0.0 or police.radio_net.is_busy() or player.global_position.distance_to(place) > SHOUT_RANGE:
		return
	_shout = rng.randf_range(3.4, 5.2)
	_turn = 1 - _turn
	var k := "lider" if _turn == 1 else "vitima"
	if k == "vitima" or fight.foes.any(func(o: Opponent) -> bool: return o.key == k and o.is_active()):
		say(k, String(CallBook.pick(_case["gritos_" + k], "gritos_" + k)))


func _on_fight_ended(r: Dictionary) -> void:
	fight = null
	how = String(r.how)
	for a: Dictionary in _case.armados:
		people.erase(String(a.chave))        # viatura, ambulância ou fuga: já não são daqui
	if _panic != null and is_instance_valid(_panic):
		_panic.calm()
	if over or how == "":
		return
	if how == "fugiram" and player.global_position.distance_to(place) > 55.0:
		finish("fugiram")
		return
	var v: NPC = people.vitima
	v.take_over(self)
	v.hold(player.global_position)
	v.rig.pose = "tired"
	if _officer != null and _officer.take_over(self):
		_officer.hold()
	mark(v.global_position)


# ------------------------------------------------------------------ apoio a pé

func _step_backup(delta: float) -> void:
	if _joined:
		if fight != null:
			fight.note = ""
		return
	if _officer == null:
		if fight == null:
			return
		_backup_t -= delta
		fight.note = "Apoio (%s) chega em %d s" % [_backup_name(), ceili(maxf(_backup_t, 0.0)) + 9]
		if _backup_t <= 0.0:
			_send_officer()
		return
	_replan -= delta
	if _replan <= 0.0:
		_replan = 2.5
		_plan_to(player.global_position)
	if _i < _path.size() and _officer.drive(_path[_i], 4.4, delta) < 0.2:
		_i += 1
	if _officer.global_position.distance_to(player.global_position) < JOIN or _i >= _path.size():
		_join()


func _backup_name() -> String:
	return String(PoliceText.node("apoio/oficiais")[_backup].nome)


## Surge numa esquina fora da vista, a algumas dezenas de metros: a que tiver o caminho a pé mais curto até Ventura (o outro
## lado da avenida parece perto, e leva um minuto de volta pela faixa).
func _send_officer() -> void:
	var g := layout.ped
	var at := player.global_position
	var near: Array[Vector3] = []
	for id in g.nodes_near(place, 80.0):
		var p := g.position(id)
		if p.distance_to(at) >= 38.0 and not crowd._in_view(p) and not g.kinds[id] in [PedGraph.Kind.CROSS, PedGraph.Kind.ENTRANCE]:
			near.append(p)
	near.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(at) < b.distance_squared_to(at))
	var best := Vector3.INF
	var best_d := INF
	for k in range(0, near.size(), maxi(1, near.size() / CORNERS)):
		var way := g.route(near[k], at)
		var d := near[k].distance_to(way[0]) + PedGraph.length_of(way)
		if d < best_d:
			best_d = d
			best = near[k]
	if not best.is_finite():
		_backup_t = 3.0
		return
	_officer = crowd.borrow(Appearance.from_dict(Motorist.crew_look("viatura", _backup)), "princesa")
	_officer.take_over(self)
	_officer.display_name = _backup_name()
	_officer.place(best, 0.0)
	_officer.rig.set_prop("pistola", false)
	_replan = 0.0


func _plan_to(to: Vector3) -> void:
	_path = layout.ped.route(_officer.global_position, to)
	_i = 0


func _join() -> void:
	_joined = true
	if fight == null:
		_officer.hold(player.global_position)
		return
	DialogueManager.bark_as(_backup_name(), String(CallBook.pick(def.chegou, "assalto/chegou")), _officer)
	fight.add_ally(_officer, _backup_name())


# ------------------------------------------------------------------ depois

func status_text() -> String:
	return String(def.objetivo) if how == "" else "Fale com %s" % words["vitima.nome_curto"]


func prompt_for(key: String) -> String:
	return "Falar com %s" % words["vitima.nome_curto"] if key == "vitima" and how != "" else ""


func interact(_key: String) -> void:
	(people.vitima as NPC).rig.pose = "idle"
	if how in ["conversa", "brinquedo", "silencio"]:
		marks["paz"] = true
	talk(talk_id(), "vitima")


func talk_id() -> String:
	match how:
		"fugiram":
			return "fugiu"
		"engano":
			return "engano"
		"feridos", "grave":
			return "ferido"
	return "fim_" + String(_case.id)


func on_act(act: String) -> void:
	match act:
		"promessa":
			police.promises.make(_shop, files.vitima, String(words["vitima.papel"]))
			finish_after_talk("ronda_prometida")
		"conta":
			GameState.set_flag("pista_cobranca")
			finish_after_talk("pista_cobranca")


func on_over(_outcome: String) -> void:
	stay("vitima")
	_see_officer_off()


func on_abort() -> void:
	if fight != null:
		fight.cancel()
	if _panic != null and is_instance_valid(_panic):
		_panic.queue_free()
	if _officer != null:
		crowd.dismiss(_officer, false)
		_officer = null


## O apoio fica por ali até Ventura se afastar.
func _see_officer_off() -> void:
	if _officer != null:
		if _officer.take_over(self):
			_officer.hold()
		_leaving.append({"npc": _officer, "at": 0.0, "far": true})
