class_name CallCrash
extends CallScene
## Batida entre dois carros numa avenida. Eles ficam onde bateram, de pisca-alerta ligado, e o trânsito dá a volta;
## quem dirigia discute na calçada (Quarrel). Cada um conta a sua versão, e os carros contam a deles: por dentro, por
## fora e no asfalto ficou o que aconteceu. Ventura diz quem errou, ou deixa para a perícia. Às vezes alguém se machucou,
## e só fala disso se perguntarem.

const LEAST := 60.0                   # trecho de rua em que cabem os dois carros e o desvio dos outros (m)
const ENDS := Vector2(32.0, 24.0)     # folga até o começo (cabe quem chega e vai dar a volta) e até o fim da faixa
const APART := 30.0                   # o segundo carro surge a esta distância do primeiro, e só depois encosta nele
const CLEAR := 26.0                   # nenhum outro carro tão perto quando eles surgem
const FAR := 120.0                    # daqui em diante, na falta de um momento fora da vista, surgem assim mesmo...
const PATIENCE := 4.0                 # ... depois de esperar tanto tempo (s)
const STAGE := 110.0                  # as pessoas entram em cena quando Ventura chega a esta distância: de carro é logo
const WHO_HURT := ["", "", "", "a", "b"]  # sorteio de quem se machucou, de leve
const PROOF := 2                      # com tantas pistas, a decisão tem em que se apoiar
const CRUSH := 0.09                   # quanto uma lataria entrou na outra (m)
const SHAPE := Vector2(38.0, 60.0)    # estado em que ficam os carros (Vehicle.condition)
const TRACK := 0.7                    # do meio do carro até a marca de cada pneu (m)
const ANGLE := 24.0                   # rodas viradas até o fim (graus)
## Onde se olha cada coisa: frações da meia largura e do meio comprimento do carro; no meio, a altura (m).
const ANCHORS := {
	"janela": Vector3(1.04, 1.0, 0.0), "traseira": Vector3(0.9, 0.7, 1.02), "lado": Vector3(1.04, 0.6, 0.62),
	"roda": Vector3(1.04, 0.45, -0.62), "calcada": Vector3(1.6, 0.3, 0.0),
}

var quarrel: Quarrel
var cars: Dictionary = {}             # "a" e "b" → TrafficCar, depois que entram na rua
var hurt := ""                        # quem se machucou ("" = ninguém)

var _case: Dictionary = {}
var _ids: Dictionary = {}             # que carros são: chave → {kind, paint, plate}
var _lane: RoadNetwork.Lane
var _at := 0.0
var _wait := 0.0                      # esperando para surgir sem ninguém ver (s)
var _heard: Dictionary = {}           # quem já contou o que viu
var _seen: Dictionary = {}            # pistas já olhadas: id → {prova}
var _clues: Dictionary = {}           # e as que há para olhar: id → Interactable
var _unit: SupportUnit
var _medic_here := false
var _helped := false
var _bumped := false
var _going: Array[Dictionary] = []    # quem volta para o carro e vai embora: {key, wait, back}


# ------------------------------------------------------------------ lugar

func choose_place(center: Vector3) -> bool:
	var traffic := Traffic.current
	if traffic == null or traffic.target() == 0:
		return false
	_case = CallBook.pick((def.casos as Array).filter(func(c: Dictionary) -> bool: return traffic.dark or not bool(c.get("noite", false))), "casos")
	return _find_lane(center)


## Faixa do meio-fio de uma avenida (os outros passam pela de dentro), com calçada (no túnel e no elevado não há), longe de
## esquina, travessia, ponto de ônibus e carro estacionado, e onde os dois possam surgir sem ninguém ver. Na que entra pela
## borda do mapa não passa quase ninguém, e a que sai por ela acaba onde Ventura não chega.
func _find_lane(center: Vector3) -> bool:
	var traffic := Traffic.current
	var lanes := traffic.net.lanes_near(center, reach.y).filter(func(l: RoadNetwork.Lane) -> bool:
		return l.junction == null and l.count > 1 and l.right == null and l.goes_on and l.length > LEAST and not l.prev.is_empty() \
			and not traffic.is_closed(l) and not l.road.has("way"))
	for i in 40:
		if lanes.is_empty():
			return false
		var l: RoadNetwork.Lane = lanes[rng.randi() % lanes.size()]
		var want := rng.randf_range(ENDS.x, l.length - ENDS.y)
		var spot := Curb.find(traffic, l, want, Vector2(1.0, 4.8), ENDS.x, l.length - ENDS.y)
		if spot.cost - absf(spot.at - want) * 0.5 > 0.1:
			continue
		var p := l.at(spot.at)
		var d := p.distance_to(center)
		if d < reach.x or d > reach.y or crowd.alerts.has(police.world.district_at(p)) or layout.ped.nearest(spot.beside, 9.0) < 0:
			continue
		if d < Traffic.OPEN_SPAWN and not traffic.may_appear(p, l.heading(spot.at), 5.0, false):
			continue
		_lane = l
		_at = spot.at
		place = spot.beside
		return true
	return false


func compose() -> void:
	roles.merge(_case.get("papeis", {}), true)
	for k: String in ["a", "b"]:
		var kinds: Array = _case.carros[k]
		var id := String(kinds[rng.randi() % kinds.size()])
		var m := VehicleCatalog.model(id)
		var paint := VehicleCatalog.paint_index(Color(String(m.color))) if m.has("color") else rng.randi() % VehicleCatalog.PAINTS.size()
		_ids[k] = {"kind": id, "paint": paint, "plate": _free_plate()}
		var file := CarFile.make(id, paint, _ids[k].plate, district, layout)
		var who := "Taxista" if id == "taxi" else "Motorista d%s %s" % [m.ending, m.type]
		roles[k] = {"f": who, "m": who}
		_sign_up(k, file.driver)
		for w: String in ["carro", "o_carro", "do_carro"]:
			words["%s.%s" % [k, w]] = file.words()[w]
		words["%s.O_carro" % k] = String(file.words().o_carro).left(1).to_upper() + String(file.words().o_carro).substr(1)
	person("testemunha", {"max_age": 70})
	hurt = String(CallBook.pick(WHO_HURT, "machucado"))
	for k: String in ["a", "b", "testemunha"]:
		words["conta_" + k] = _case.conta[k]
	for k: String in ["a", "b"]:
		words["pergunta_" + k] = _case.pergunta[k]
		words["detalhe_" + k] = _case.detalhe[k]
		words["corpo_" + k] = def.corpo[hurt if hurt != "" else "bem"][k]
	if hurt != "":
		words["ferido"] = hurt
		words["ferido_fala"] = CallBook.pick(def.ferido_fala, "ferido")
		words.merge((files[hurt] as PersonFile).words("ferido."), true)


## Quem dirige é a pessoa que a placa diz: a mesma que apareceria se Ventura parasse este carro na rua.
func _sign_up(key: String, f: PersonFile) -> void:
	f.issue = {}
	files[key] = f
	HumanoidMesh.request(f.appearance)
	refresh_words(key)


func _free_plate() -> int:
	var taken := Traffic.current.cars.map(func(c: TrafficCar) -> int: return c.body.plate) + _ids.values().map(func(id: Dictionary) -> int: return id.plate)
	var i := rng.randi() % VehicleCatalog.PLATES
	while taken.has(i) and taken.size() < VehicleCatalog.PLATES:
		i = (i + 1) % VehicleCatalog.PLATES
	return i


# ------------------------------------------------------------------ os carros

func step(delta: float) -> void:
	if cars.is_empty():
		_wait += delta
		_put_on_street()
	super(delta)


func is_there() -> bool:
	return not cars.is_empty() and player.global_position.distance_to(place) < STAGE


func vehicle(key: String) -> Vehicle:
	return (cars[key] as TrafficCar).body.awake if cars.has(key) else null


func _put_on_street() -> void:
	var traffic := Traffic.current
	var here := _lane.at(_at)
	var hidden := not traffic._any_seen(here, _lane.heading(_at), 5.0)
	if not hidden and (_wait < PATIENCE or player.global_position.distance_to(here) < FAR) or not _make_room(traffic, here):
		return
	var ahead := String(_case.frente)
	var behind := Quarrel.other(ahead)
	var first := traffic.spawn(_ids[ahead].kind, _lane, _at, Stranded.new(_ids[ahead]))
	if first == null:
		return
	var second := traffic.spawn(_ids[behind].kind, _lane, _at - APART if _at > APART + 4.0 else _at + APART, Stranded.new(_ids[behind]))
	if second == null:
		traffic.drop(first)
		return
	cars = {ahead: first, behind: second}
	_pose(first, ahead, _at)
	# o de trás vem encostando até bater
	var s := _at - first.half.y - second.half.y - 0.5
	_pose(second, behind, s)
	while s < _at and not Fleet.touching(first.transform(), vehicle(ahead).dims * 0.5, second.transform(), vehicle(behind).dims * 0.5, 0.0):
		s += 0.03
		_pose(second, behind, s)
	_pose(second, behind, s + CRUSH)
	for k: String in cars:
		_wreck(k)
	_dress(first, second)


## Tira do caminho os carros da rua que ninguém está vendo. Falso se sobrou algum.
func _make_room(traffic: Traffic, at: Vector3) -> bool:
	for c: TrafficCar in traffic.cars.duplicate():
		if c.position().distance_to(at) > APART + CLEAR:
			continue
		if traffic.is_needed(c) or c.tended or traffic.sees(c):
			return false
		traffic.drop(c)
	return true


func _pose(c: TrafficCar, key: String, s: float) -> void:
	var p: Array = _case.pose[key]
	var turned: bool = (_case.get("rodas", []) as Array).has(key)
	c.stand(s, float(p[0]), deg_to_rad(float(p[1])), deg_to_rad(ANGLE) if turned else 0.0)


func _wreck(key: String) -> void:
	var v := vehicle(key)
	var lit: bool = (_case.get("acesos", []) as Array).has(key)
	v.set_engine(lit)
	v.manned = false
	if not lit and Traffic.current.dark:
		(cars[key] as TrafficCar).habit = Motorist.Habit.NO_LIGHTS
	v.harm(Vehicle.MAX_CONDITION - rng.randf_range(SHAPE.x, SHAPE.y))
	var at: Array = _case.amassado[key]
	var half := v.dims * 0.5
	var p := Vector3(half.x * float(at[0]), 0.56, half.z * float(at[1]))
	var push := Vector3(-signf(p.x) * 0.08 if absf(at[0]) > 0.6 else 0.0, 0.0, -signf(p.z) * 0.17)
	v.visual.dent(p, push, 0.8)


## O que ficou no chão e dentro dos carros.
func _dress(ahead: TrafficCar, behind: TrafficCar) -> void:
	var rear := behind.transform()
	var nose := rear * Vector3(0.0, 0.0, -behind.half.y)
	var shards := SceneProps.shards(rng)
	add_child(shards)
	shards.global_position = (nose + ahead.transform() * Vector3(0.0, 0.0, ahead.half.y)) * 0.5 + Vector3(0, 0.01, 0)
	var skid := float(_case.freada)
	if skid > 0.0:
		var marks_on_road := SkidMarks.new()
		add_child(marks_on_road)
		for side: float in [-TRACK, TRACK]:
			for i in ceili(skid / 0.4):
				var z := -behind.base * 0.5 + 0.4 * i
				marks_on_road.add(rear * Vector3(side, 0.0, z + 0.4), rear * Vector3(side, 0.0, z), Vector3.UP, 0.17, 1.0 - 0.4 * i / skid * 0.8)
	for key: String in _case.get("objetos", {}):
		var v := vehicle(key)
		var prop := SceneProps.phone() if String(_case.objetos[key]) == "celular" else SceneProps.groceries(rng)
		v.add_child(prop)
		prop.position = v.seat(1) + (Vector3(0.04, -0.09, -0.16) if String(_case.objetos[key]) == "celular" else Vector3(0.0, -0.42, -0.62))


# ------------------------------------------------------------------ em cena

func enter() -> void:
	audience = 2
	place = free_near(place)
	quarrel = Quarrel.new(self, place, along, _case.gritos, def.empurrao)
	quarrel.broke.connect(_break_up)
	spawn("a", quarrel.spot("a"), place + along, "point")
	spawn("b", quarrel.spot("b"), place - along, "arms_crossed")
	for k: String in ["a", "b"]:
		(people[k] as NPC).rig.mood = "dor" if k == hurt else "irritado"
	spawn("testemunha", free_near(place + along * 3.4 - curb * 0.4), place, "arms_crossed")
	for c: Dictionary in _case.pistas:
		_put_clue(c)
	mark(place)


## Algo que dá para olhar: aceso enquanto Ventura estiver a pé por perto e não tiver olhado.
func _put_clue(c: Dictionary) -> void:
	var where := String(c.onde)
	var it := Interactable.create("", CallBook.fill(String(c.olhar), words), 0.7)
	it.max_angle_deg = 100.0
	it.available_provider = func() -> bool: return not over and player.ride == null and not DialogueManager.is_active()
	it.interacted.connect(func(_by: Node) -> void: _look_at(c, it))
	add_child(it)
	if where == "asfalto":
		var behind: TrafficCar = cars[Quarrel.other(String(_case.frente))]
		it.global_position = behind.transform() * Vector3(behind.half.x * 0.6, 0.3, behind.half.y + 1.3)
	else:
		var car: TrafficCar = cars[where.get_slice(":", 0)]
		var at: Vector3 = ANCHORS[where.get_slice(":", 1)]
		it.global_position = car.transform() * Vector3(car.half.x * at.x, at.y, car.half.y * at.z)
		it.ignore_body = car.body.awake
	var glow := ObjectiveMarker.new()
	glow.base_height = 0.42
	glow.active = true
	it.add_child(glow)
	_clues[String(c.id)] = it


func _look_at(c: Dictionary, it: Interactable) -> void:
	_note(String(c.id), String(c.prova))
	player.face_towards(it.global_position)
	quarrel.quiet(5.0)
	DialogueManager.bark("ventura", CallBook.fill(String(c.ve), words))
	_clues.erase(String(c.id))
	it.queue_free()


func _note(id: String, proof: String) -> void:
	_seen[id] = proof
	AudioManager.play_ui("evidencia")


func tick(delta: float) -> void:
	quarrel.tick(delta)
	_mind_medic()


func _look_around() -> void:
	quarrel.look_around()


func status_text() -> String:
	if not entered:
		return CallBook.fill(String(def.objetivo), words)
	for k: String in ["a", "b"]:
		if not _heard.has(k) and has(k):
			return "Ouça os dois lados antes que piore" if not _heard.has(Quarrel.other(k)) else "Ouça %s também" % words[k + ".nome_curto"]
	var all := (_case.pistas as Array).size()
	var seen := all - _clues.size()
	return "Olhe os carros antes de decidir · pistas: %d de %d" % [seen, all] if seen < all else "Diga aos dois o que você viu"


func prompt_for(key: String) -> String:
	if quarrel.shoving > 0.0 or key == "testemunha" and _heard.has(key):
		return ""
	return "Falar com %s" % words[key + ".nome_curto"]


func interact(key: String) -> void:
	quarrel.hush()
	words["silencio"] = def.silencio if has("a") and has("b") else def.silencio_so
	talk(key, key)


func on_act(act: String) -> void:
	var what := act.get_slice(":", 1)
	match act.get_slice(":", 0):
		"ouviu":
			_heard[what] = true
			if what == "testemunha":
				_seen["testemunha"] = ""
			_see_if_ready()
		"corpo":
			if hurt != "":
				marks["dor"] = true
		"ambulancia":
			marks.erase("dor")
			_call_ambulance()
		"culpa":
			_judge(what)


## Ouviu os dois (ou quem ficou): já pode decidir.
func _see_if_ready() -> void:
	if ["a", "b"].all(func(k: String) -> bool: return _heard.has(k) or not has(k)):
		marks["pode_decidir"] = true


func on_stage(stage: String) -> void:
	if stage != "juntar":
		return
	quarrel.hush()
	for k: String in ["a", "b"]:
		if has(k) and not (people[k] as NPC).is_seated():
			(people[k] as NPC).face_point(player.global_position)
			(people[k] as NPC).rig.look_target = player.head_position()


func on_talk_end(_id: String) -> void:
	quarrel.cool()


# ------------------------------------------------------------------ a decisão

## Ventura diz de quem foi o erro (`who`: a | b | ambos | pericia). O que ele viu sustenta, ou não, o que ele diz.
func _judge(who: String) -> void:
	var truth := String(_case.culpa)
	var outcome := "pericia" if who == "pericia" else ("errada" if who != truth else ("justa" if _seen.size() >= PROOF else "chute"))
	var said: Dictionary = def.pericia
	if outcome == "pericia":
		words.merge({"fundamento": said.fala, "reacao": CallBook.pick(said.reacao, "reacao"), "fecho": said.fecho}, true)
		_answer("a")
	else:
		words["fundamento"] = _grounds() + " " + String(def.acusa[who])
		words["fecho"] = CallBook.pick(def.fecho[outcome], "fecho/" + outcome)
		if outcome == "justa":
			words["reacao"] = _case.admite
			_answer("a" if truth == "ambos" else truth)
		elif outcome == "chute":
			words["reacao"] = CallBook.pick(def.duvida, "duvida")
			_answer("a" if truth == "ambos" else truth)
		elif who == "ambos":
			words["reacao"] = CallBook.pick(def.revolta_meio, "revolta_meio")
			_answer(Quarrel.other(truth))
		else:
			words["reacao"] = CallBook.pick(def.so_eu if truth == "ambos" else def.revolta, "revolta")
			_answer(who)
	finish_after_talk(outcome)


## Quem responde. Se foi embora na ambulância, quem ficou leva o recado.
func _answer(key: String) -> void:
	if not has(key):
		key = Quarrel.other(key)
		words["reacao"] = CallBook.pick(def.recado, "recado")
	words["quem_reage"] = key
	words.merge((files[key] as PersonFile).words("quem."), true)
	words.merge((files[Quarrel.other(key)] as PersonFile).words("outro."), true)


## "Não tem marca de freada no asfalto, e tem um celular aceso no banco."
func _grounds() -> String:
	var said: Array[String] = []
	for c: Dictionary in _case.pistas:
		if _seen.has(String(c.id)) and said.size() < 2:
			said.append(CallBook.fill(String(c.prova), words))
	if said.is_empty():
		return String(def.so_de_ouvir)
	var text := ", e ".join(said) + "."
	return text.left(1).to_upper() + text.substr(1)


# ------------------------------------------------------------------ quem se machucou

func _call_ambulance() -> void:
	_helped = true
	quarrel.settled = true
	var n: NPC = people[hurt]
	n.rig.pose = "sit_floor"
	_unit = SupportUnit.new()
	police.world_root.add_child(_unit)
	_unit.delay = 2.0
	_unit.attend = n
	if not _unit.request(layout, crowd, place, "ambulancia"):
		_unit.queue_free()
		_unit = null
		return
	_unit.ready_to_receive.connect(func() -> void: _medic_here = true)


## O socorrista chegou até a pessoa e a leva, assim que ninguém estiver no meio de uma conversa.
func _mind_medic() -> void:
	if not _medic_here or DialogueManager.is_active():
		return
	_medic_here = false
	var n: NPC = people[hurt]
	DialogueManager.bark_as(_unit.officer_name, String(CallBook.pick(def.socorrista, "socorrista")), _unit.officer)
	_forget(hurt)
	n.busy_by = null
	_unit.take(n)
	_unit = null
	if not over:
		_see_if_ready()


## A pessoa saiu desta cena: quem cuida dela agora é outro.
func _forget(key: String) -> void:
	var n: NPC = people[key]
	people.erase(key)
	for i in range(_leaving.size() - 1, -1, -1):
		if _leaving[i].npc == n:
			_leaving.remove_at(i)


# ------------------------------------------------------------------ fim

func _break_up() -> void:
	say("a", String(CallBook.pick(def.acabou_mal, "acabou_mal")))
	finish("sozinhos")


func on_over(outcome: String) -> void:
	audience = -1
	for id: String in _clues:
		(_clues[id] as Interactable).queue_free()
	_clues.clear()
	if not entered:
		return
	if outcome != "" and hurt != "":
		police.apply(def.extras.socorro if _helped else def.extras.descaso)
	for k: String in ["a", "b"]:
		if not has(k) or k == hurt and _unit != null:
			continue                         # foi, ou está indo, com o socorrista
		if outcome in ["", "pericia"]:
			stay(k)
		else:
			_going.append({"key": k, "wait": rng.randf_range(1.2, 3.4), "back": null})
	if outcome not in ["", "pericia"] and hurt != "" and not _helped:
		get_tree().create_timer(4.0, false).timeout.connect(func() -> void:
			if has(hurt):
				say(hurt, String(CallBook.pick(def.ninguem_perguntou, "ninguem_perguntou"))))


func can_leave(n: NPC) -> bool:
	return not (_unit != null and n == people.get(hurt)) and not _going.any(func(g: Dictionary) -> bool: return people.get(g.key) == n)


func closing(delta: float) -> bool:
	_mind_medic()
	for i in range(_going.size() - 1, -1, -1):
		if _drive_home(_going[i], delta):
			_going.remove_at(i)
	if _unit != null or not _going.is_empty():
		return false
	var d := place.distance_to(player.global_position)
	return d > 95.0 or d > 50.0 and not crowd._in_view(place)


## Volta para o carro e segue viagem. Verdadeiro quando não há mais o que esperar desta pessoa.
func _drive_home(g: Dictionary, delta: float) -> bool:
	var key := String(g.key)
	if not has(key):
		return true
	if g.back == null:
		g.wait = float(g.wait) - delta
		if float(g.wait) > 0.0:
			return false
		if not _can_go(key):
			say(key, String(CallBook.pick(def.guincho, "guincho")))
			stay(key)
			return true
		g.back = BackToCar.new(people[key], vehicle(key))
	if not _can_go(key):
		stay(key)
		return true
	if not (g.back as BackToCar).tick(delta):
		return false
	var n: NPC = people[key]
	var v := vehicle(key)
	_forget(key)
	crowd.dismiss(n, false)
	v.manned = true
	v.set_engine(true)
	((cars[key] as TrafficCar).trip as Stranded).go()
	return true


## O carro ainda anda, e o da frente também vai sair?
func _can_go(key: String) -> bool:
	var c: TrafficCar = cars[key]
	if not Traffic.current.cars.has(c) or not c.trip is Stranded or c.loose or vehicle(key).condition <= Traffic.WRECK:
		return false
	var ahead := String(_case.frente)
	return key == ahead or not (cars[ahead] as TrafficCar).trip is Stranded or _going.any(func(g: Dictionary) -> bool: return g.key == ahead)


## A viatura acertou um dos carros batidos: ninguém acredita.
func on_car_struck(c: TrafficCar) -> void:
	if _bumped or not cars.values().has(c):
		return
	_bumped = true
	police.apply(def.extras.bateu_de_novo)
	say(cars.find_key(c), String(CallBook.pick(def.bateu_de_novo, "bateu_de_novo")))


func on_abort() -> void:
	if _unit != null and is_instance_valid(_unit):
		_unit.remove_now()
	_unit = null
	_tow()


## Os carros que ninguém levou saem da rua com a cena.
func _tow() -> void:
	var traffic := Traffic.current
	for c: TrafficCar in cars.values():
		if traffic != null and is_instance_valid(traffic) and traffic.cars.has(c) and c.trip is Stranded:
			traffic.drop(c)
	cars.clear()


func _exit_tree() -> void:
	super()
	_tow()
