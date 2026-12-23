class_name CallDispute
extends CallScene
## Discussão entre duas pessoas na calçada (Quarrel). A tensão sobe enquanto ninguém media: vira empurrão e,
## no fim, cada um vai embora sem nada resolvido. Ouvir os dois lados abre a saída justa.

var quarrel: Quarrel

var _case: Dictionary = {}
var _shop: Dictionary = {}
var _unit: SupportUnit


func choose_place(center: Vector3) -> bool:
	var list: Array = (def.pretextos as Array).duplicate()
	list.shuffle()
	var first: Dictionary = CallBook.pick(def.pretextos, "pretextos")
	list.erase(first)
	list.push_front(first)
	for p: Dictionary in list:
		match String(p.lugar):
			"botequim":
				_shop = find_shop(center, ["botequim"])
				if _shop.is_empty():
					continue
				place = shop_front(_shop, 2.3, 2.6)
			"rua":
				place = find_spot(center, func(q: Vector3) -> bool: return _near_road(q, 4.0))
			_:
				place = find_spot(center, func(q: Vector3) -> bool: return _near_road(q, 6.0))
		if place.is_finite():
			_case = p
			return true
	return false


func compose() -> void:
	roles = (_case.papeis as Dictionary).duplicate()
	person("a", {"max_age": 60})
	person("b", {"max_age": 60})
	words.merge({
		"versao_a": _case.a, "versao_b": _case.b, "quem_cede": _case.cede, "quem_perde": _case.perde,
		"justo": _case.justo, "justo_fala": _case.justo_fala, "justo_fim": _case.justo_fim,
		"torto": _case.torto, "torto_fala": _case.torto_fala, "torto_fim": _case.torto_fim,
	}, true)


func enter() -> void:
	audience = 2
	var c := free_near(place)
	place = c
	quarrel = Quarrel.new(self, c, along, {"a": _case.gritos_a, "b": _case.gritos_b}, def.empurrao)
	quarrel.broke.connect(finish.bind("sozinhos"))
	spawn("a", quarrel.spot("a"), c + along, "point")
	spawn("b", quarrel.spot("b"), c - along, "arms_crossed")
	for k: String in ["a", "b"]:
		(people[k] as NPC).rig.mood = "irritado"
	match String(_case.id):
		"retrovisor":
			_park_car(c)
			var bike := SceneProps.bicycle()
			add_child(bike)
			bike.global_transform = Transform3D(Basis(Vector3.UP, CityLayout.yaw_from_dir(along) + 0.4), ground(c - along * 2.6 + curb * 0.4))
		"ponto":
			for s: float in [-1.0, 1.0]:
				var wall := room_to(c + along * 2.0 * s, -curb, 2.2)
				var st := SceneProps.stall(rng, Color.from_hsv(rng.randf(), 0.5, 0.75))
				add_child(st)
				st.global_transform = Transform3D(Basis(Vector3.UP, CityLayout.yaw_from_dir(curb)),
					ground(c + along * 2.0 * s - curb * maxf(wall - 0.5, 0.0)))


## Carro encostado no meio-fio, na altura da discussão (se houver vaga).
func _park_car(c: Vector3) -> void:
	var to := to_road(c)
	if to.length() < 0.1:
		return
	for off: float in [0.0, 5.0, -5.0, 9.0, -9.0]:
		var p := c + to + curb * 1.05 + along * off
		p.y = layout.surface_height(p.x, p.z)
		var q := PhysicsShapeQueryParameters3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.9, 0.9, 4.7)
		q.shape = box
		q.transform = Transform3D(Basis(Vector3.UP, CityLayout.yaw_from_dir(along)), p + Vector3(0, 0.9, 0))
		q.collision_mask = 1 | 2 | 4 | 8 | 32
		if not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty() or not layout.is_carriageway(p.x, p.z):
			continue
		park_car("sedan", p)
		return


func tick(delta: float) -> void:
	quarrel.tick(delta)


func _look_around() -> void:
	quarrel.look_around()


func status_text() -> String:
	if not entered:
		return String(def.objetivo)
	if marks.has("ouviu_a") != marks.has("ouviu_b"):
		return "Ouça %s também" % words["b.nome_curto" if marks.has("ouviu_a") else "a.nome_curto"]
	if marks.has("ouviu_a"):
		return "Decida como encerrar a discussão"
	return "Ouça os dois lados antes que piore"


func prompt_for(key: String) -> String:
	return "Falar com %s" % words[key + ".nome_curto"] if quarrel.shoving <= 0.0 else ""


func interact(key: String) -> void:
	quarrel.hush()
	talk(key, key)


## "juntar": Ventura chama os dois; param de gesticular e olham para quem está mediando.
func on_stage(stage: String) -> void:
	if stage != "juntar":
		return
	quarrel.hush()
	for k: String in ["a", "b"]:
		if has(k):
			(people[k] as NPC).face_point(player.global_position)
			(people[k] as NPC).rig.look_target = player.head_position()


func on_talk_end(_id: String) -> void:
	quarrel.cool()


func on_over(outcome: String) -> void:
	audience = -1
	if not entered:
		return
	if outcome == "conduzidos":
		stay("a")
		stay("b")
		quarrel.pose("a", "arms_crossed")
		_send_for_both()
	elif outcome in ["justo", "torto"]:
		leave("a", 3.5)
		leave("b", 5.5 if outcome == "justo" else 1.0)
	else:
		leave("a", 0.8)
		leave("b", 2.4)


func _send_for_both() -> void:
	_unit = SupportUnit.new()
	police.world_root.add_child(_unit)
	if not _unit.request(layout, crowd, place):
		_unit.queue_free()
		_unit = null
		return
	_unit.fetch_if_far(place)
	_unit.ready_to_receive.connect(func() -> void:
		var list: Array[NPC] = []
		for k: String in ["a", "b"]:
			if has(k) and (people[k] as NPC).busy_by == self:
				(people[k] as NPC).busy_by = null
				list.append(people[k])
		DialogueManager.bark_as(_unit.officer_name, PoliceText.line("apoio/levar_dois"), _unit.officer)
		_unit.take_all(list)
		_unit = null)


## Os objetos de cena ficam até Ventura se afastar.
func closing(_delta: float) -> bool:
	if _unit != null:
		return false
	if not entered or get_child_count() == 0:
		return true
	var d := place.distance_to(player.global_position)
	return d > 95.0 or (d > 50.0 and not crowd._in_view(place))


func on_abort() -> void:
	if _unit != null and is_instance_valid(_unit):
		_unit.remove_now()
	_unit = null
