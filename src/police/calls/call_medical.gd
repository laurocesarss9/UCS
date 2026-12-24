class_name CallMedical
extends CallScene
## Alguém passou mal na calçada. O que Ventura faz até a ambulância chegar é o que se espera de
## qualquer pessoa presente: abrir espaço, conversar, não sair do lado. Sem procedimento médico: isso
## é com o socorrista, que chega de verdade, avalia e leva a pessoa.

const STAY_RANGE := 9.0
const NEXT_DOOR := 70.0               # tão perto de um pronto-socorro, ninguém chamaria ambulância (m)

var _unit: SupportUnit
var _good := 0
var _bad := false
var _eta := 80.0                      # a ambulância chega mesmo sem Ventura
var _waiting := false
var _ring := 3
var _calls := 2.0


## Perto do asfalto: a ambulância precisa chegar.
func choose_place(center: Vector3) -> bool:
	place = find_spot(center, func(q: Vector3) -> bool: return _near_road(q, 6.0) and float(HealthCare.way_to(layout, q).gap) > NEXT_DOOR)
	return place.is_finite()


func compose() -> void:
	person("vitima", {"min_age": 24})
	person("acomp", {"max_age": 60})
	words["pro_hospital"] = HealthCare.way_to(layout, place).para
	for i in _ring:
		person("roda%d" % i)


func accept() -> void:
	super()
	_eta = clampf(player.global_position.distance_to(place) / 3.2 + 50.0, 65.0, 125.0)


func enter() -> void:
	audience = 1
	var wall := room_to(place, -curb, 3.2)
	var spot := free_near(place - curb * maxf(wall - 0.55, 0.0), 1.2)
	place = spot
	spawn("vitima", spot, spot + curb, "sit_floor")
	spawn("acomp", free_near(spot + along * 0.95 + curb * 0.25, 0.6), spot, "palms")
	for i in _ring:
		var a := deg_to_rad([-62.0, -18.0, 26.0][i])
		spawn("roda%d" % i, free_near(spot + curb.rotated(Vector3.UP, a) * 1.55, 0.6), spot, ["idle", "arms_crossed", "idle"][i])


func tick(delta: float) -> void:
	if not marks.has("falou"):
		_calls -= delta
		if _calls <= 0.0 and dist_to("acomp") < 28.0 and not DialogueManager.is_active() and not police.radio_net.is_busy():
			_calls = 7.0
			say("acomp", String(CallBook.pick(def.aqui, "aqui")))
		if elapsed > _eta and not DialogueManager.is_active():
			_send_unit()
			finish("tarde")
	elif _waiting and _unit != null and dist_to("vitima") > STAY_RANGE and not marks.has("saiu"):
		marks["saiu"] = true
		say("vitima", String(CallBook.pick(def.saiu, "saiu")))


func status_text() -> String:
	if _waiting:
		return "Fique com %s até a ambulância chegar" % (files.vitima as PersonFile).first_name
	return "Fale com quem está ajudando" if entered else String(def.objetivo)


func prompt_for(key: String) -> String:
	return "Ajudar" if key in ["acomp", "vitima"] and not marks.has("falou") else ""


func interact(_key: String) -> void:
	marks["falou"] = true
	talk("acompanhante", "acomp")


func on_act(act: String) -> void:
	if act.begins_with("bom:"):
		_good += 1
	elif act.begins_with("ruim:"):
		_bad = true
	elif act == "espera":
		(files.vitima as PersonFile).name_known = true
		_waiting = true
	elif act == "embarca":
		finish_after_talk(grade())


func grade() -> String:
	return "ruim" if _bad else ("bom" if _good >= 2 and not marks.has("saiu") else "medio")


func on_stage(stage: String) -> void:
	match stage:
		"espaco":
			for i in _ring:
				if has("roda%d" % i):
					var n: NPC = people["roda%d" % i]
					var away := n.global_position - place
					away.y = 0.0
					n.held = false
					n.walk_to(free_near(place + away.normalized() * 3.1, 1.2), 1.2, "idle", CityLayout.yaw_from_dir(-away.normalized()))
		"ajoelhar":
			player.glide_to(free_near(place + curb * 0.85 - along * 0.35, 0.6))
			player.rig.pose = "tend"


func on_talk_end(id: String) -> void:
	player.glide_to(null)
	if id == "acompanhante":
		_send_unit()


func _send_unit() -> void:
	if _unit != null:
		return
	_unit = SupportUnit.new()
	police.world_root.add_child(_unit)
	_unit.delay = 2.0
	_unit.attend = people.vitima
	if not _unit.request(layout, crowd, place, "ambulancia"):
		_unit.queue_free()
		_unit = null
		if not over:
			finish(grade())
		return
	_unit.ready_to_receive.connect(_on_medic)


func _on_medic() -> void:
	if over:
		_take()
		return
	if DialogueManager.is_active() or dist_to("vitima") > STAY_RANGE:
		var g := grade()
		_take()
		finish(g)
		return
	voices["medico"] = {"name": _unit.officer_name, "color": "#FFB48A"}
	words["avaliacao"] = def.avaliacao[grade()]
	people["medico"] = _unit.officer
	talk("medico", "medico")


## A ambulância leva a pessoa (que sai desta cena).
func _take() -> void:
	if _unit == null or not has("vitima"):
		return
	var v: NPC = people.vitima
	people.erase("vitima")
	people.erase("medico")
	for i in range(_leaving.size() - 1, -1, -1):
		if _leaving[i].npc == v:
			_leaving.remove_at(i)
	v.busy_by = null
	_unit.take(v)
	_unit = null


func on_over(outcome: String) -> void:
	audience = -1
	if _unit != null and outcome != "tarde":
		_take()
	elif outcome == "tarde" and has("vitima"):
		stay("vitima")


## Com a ambulância a caminho, o paciente espera por ela, mesmo que Ventura vá embora.
func can_leave(n: NPC) -> bool:
	return _unit == null or n != people.get("vitima")


## A cena só se desfaz depois que a ambulância levar a pessoa.
func closing(_delta: float) -> bool:
	return _unit == null


func on_abort() -> void:
	if _unit != null and is_instance_valid(_unit):
		_unit.remove_now()
	_unit = null
