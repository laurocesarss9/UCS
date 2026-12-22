class_name CallDispute
extends CallScene
## Discussão entre duas pessoas na calçada. A tensão sobe enquanto ninguém media: vira empurrão e,
## no fim, cada um vai embora sem nada resolvido. Ouvir os dois lados abre a saída justa.

const HEAT := 55.0                    # segundos para a tensão encher
const SHOVES := 3                     # no terceiro empurrão, os dois vão embora por conta própria
const RANGE := 32.0                   # os gritos aparecem na legenda até esta distância

var _case: Dictionary = {}
var _shop: Dictionary = {}
var _tension := 0.15
var _shout := 0.6
var _turn := 0
var _shoves := 0
var _shoving := 0.0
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
				place = find_spot(center, MIN_DIST, MAX_DIST, func(q: Vector3) -> bool: return _near_road(q, 4.0))
			_:
				place = find_spot(center, MIN_DIST, MAX_DIST, func(q: Vector3) -> bool: return _near_road(q, 6.0))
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
	spawn("a", c - along * 0.62, c + along, "point")
	spawn("b", c + along * 0.62, c - along, "arms_crossed")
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
		var car := ParkedVehicle.new()
		car.setup({"id": "", "kind": "sedan", "pos": p, "yaw": CityLayout.yaw_from_dir(along),
			"color": Color.from_hsv(rng.randf(), 0.45, 0.55), "seed": rng.randf() * 9.0})
		add_child(car)
		return


func tick(delta: float) -> void:
	if _shoving > 0.0:
		_step_shove(delta)
	if DialogueManager.is_active() or over:
		return
	var d := player.global_position.distance_to(place)
	_shout -= delta
	if _shout <= 0.0 and _shoving <= 0.0:
		_shout = rng.randf_range(2.8, 4.4)
		_turn = 1 - _turn
		var k := "a" if _turn == 0 else "b"
		_pose(k, ["point", "palms", "talk"][rng.randi() % 3])
		(people[k] as NPC).rig.mood = "raiva"
		_pose("b" if k == "a" else "a", "arms_crossed" if rng.randf() < 0.6 else "idle")
		if d < RANGE and not police.radio_net.is_busy():
			say(k, String(CallBook.pick(_case["gritos_" + k], "gritos_" + k)))
	if d < 45.0:
		_tension += delta / HEAT
	if _tension >= 1.0 and _shoving <= 0.0:
		_shove()


func _pose(key: String, pose: String) -> void:
	if has(key):
		(people[key] as NPC).rig.pose = pose


## Olham um para o outro; só dão atenção a Ventura quando ele encosta.
func _look_around() -> void:
	if DialogueManager.is_active():
		return
	for k: String in ["a", "b"]:
		if not has(k) or (people[k] as NPC).busy_by != self:
			continue
		var n: NPC = people[k]
		var other: NPC = people["b" if k == "a" else "a"]
		n.rig.look_target = player.head_position() if dist_to(k) < 2.0 else other.head_position()
		if _shoving <= 0.0:
			n.face_point(other.global_position)


func _shove() -> void:
	_shoves += 1
	_tension = 0.45
	marks["empurrao"] = true
	if _shoves >= SHOVES:
		finish("sozinhos")
		return
	_shoving = 1.6
	var k := "a" if _turn == 0 else "b"
	_pose(k, "halt")
	AudioManager.play_sfx_3d("roupa", place, 0.0, 0.8)
	if player.global_position.distance_to(place) < RANGE:
		say("b" if k == "a" else "a", String(CallBook.pick(def.empurrao, "empurrao")))


func _step_shove(delta: float) -> void:
	_shoving -= delta
	var k := "b" if _turn == 0 else "a"              # quem levou o empurrão
	var side := 1.0 if k == "b" else -1.0
	var back := 0.62 + (0.85 if _shoving > 0.9 else 0.0)
	(people[k] as NPC).drive(place + along * back * side, 2.6 if _shoving > 0.9 else 0.9, delta, false)
	if _shoving < 0.9:
		_pose("a" if k == "b" else "b", "palms")


func status_text() -> String:
	if not entered:
		return String(def.objetivo)
	if marks.has("ouviu_a") != marks.has("ouviu_b"):
		return "Ouça %s também" % words["b.nome_curto" if marks.has("ouviu_a") else "a.nome_curto"]
	if marks.has("ouviu_a"):
		return "Decida como encerrar a discussão"
	return "Ouça os dois lados antes que piore"


func prompt_for(key: String) -> String:
	return "Falar com %s" % words[key + ".nome_curto"] if _shoving <= 0.0 else ""


func interact(key: String) -> void:
	_pose("a", "idle")
	_pose("b", "idle")
	talk(key, key)


## "juntar": Ventura chama os dois; param de gesticular e olham para quem está mediando.
func on_stage(stage: String) -> void:
	if stage != "juntar":
		return
	for k: String in ["a", "b"]:
		_pose(k, "idle")
		if has(k):
			(people[k] as NPC).face_point(player.global_position)
			(people[k] as NPC).rig.look_target = player.head_position()


func on_talk_end(_id: String) -> void:
	_tension = maxf(0.0, _tension - 0.4)


func on_over(outcome: String) -> void:
	audience = -1
	if not entered:
		return
	if outcome == "conduzidos":
		stay("a")
		stay("b")
		_pose("a", "arms_crossed")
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
