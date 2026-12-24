class_name CallPatrol
extends CallScene
## Ronda a pé: passar por três pontos do comércio e conversar. É onde a rua conta o que viu; uma
## pergunta a mais rende um rumor, anotado na folha de serviço.

const POINTS := 3
const QUIT_DIST := 280.0
const NEARBY := Vector2(40.0, 170.0)   # a pé, a ronda começa logo ali (de, até: m)

var _points: Array[Dictionary] = []   # {pos, face, done}
var _with := -1
var _done := 0


func choose_place(center: Vector3) -> bool:
	place = find_spot(center, func(q: Vector3) -> bool: return _near_road(q, 5.0), NEARBY if reach == ON_FOOT else reach)
	if not place.is_finite():
		return false
	var shops: Array[Dictionary] = []
	for s: Dictionary in layout.shops:
		if ShopLayout.is_open(s, police.hour()) and shop_front(s, 1.5).distance_to(place) < 130.0:
			shops.append(s)
	shops.shuffle()
	for s in shops:
		if _points.size() < POINTS:
			_points.append({"pos": shop_front(s, 1.4, 1.9), "face": Vector3(s.out.x, 0, s.out.y), "shop": s, "done": false})
	orient()
	var way := 0.0
	while _points.size() < POINTS:
		_points.append({"pos": along_path(place, along if _points.size() % 2 == 0 else -along, way), "face": curb, "shop": {}, "done": false})
		way += 38.0
	# na ordem de quem anda: sempre o mais perto do anterior
	var from := center
	for i in _points.size():
		var best := i
		for j in range(i, _points.size()):
			if (_points[j].pos as Vector3).distance_to(from) < (_points[best].pos as Vector3).distance_to(from):
				best = j
		var t := _points[i]
		_points[i] = _points[best]
		_points[best] = t
		from = _points[i].pos
	place = _points[0].pos
	return true


func compose() -> void:
	for i in POINTS:
		var key := "local%d" % i
		roles[key] = roles.local if not (_points[i].shop as Dictionary).is_empty() else {"f": "Moradora", "m": "Morador"}
		person(key)


func enter() -> void:
	pass


func tick(_delta: float) -> void:
	var near := INF
	for i in POINTS:
		var p := _points[i]
		var d := player.global_position.distance_to(p.pos)
		near = minf(near, d)
		if not has("local%d" % i) and not p.done and d < SPAWN_RANGE:
			var at := free_near(p.pos)
			spawn("local%d" % i, at, at + (p.face as Vector3), "arms_crossed")
	if near > QUIT_DIST:
		finish("parcial" if _done > 0 else "")


func status_text() -> String:
	return "%s (%d de %d)" % [String(def.objetivo), _done, POINTS]


func prompt_for(key: String) -> String:
	var i := key.trim_prefix("local").to_int()
	return "Conversar com %s" % words[key + ".nome_curto"] if key.begins_with("local") and not _points[i].done else ""


func interact(key: String) -> void:
	_with = key.trim_prefix("local").to_int()
	for w: Array in [["conversa", "conversas"], ["rumor", "rumores"]]:
		words[w[0]] = CallBook.pick(CallBook.lines(def, w[1], district), w[1])
	files["local"] = files[key]
	roles["local"] = roles[key]
	people["local"] = people[key]
	(people[key] as NPC).rig.pose = "idle"
	talk("conversa", "local")


func on_act(act: String) -> void:
	if act == "rumor":
		GameState.service_note("Ouvido na ronda: %s" % words.rumor, police.place_name(player.global_position), police.hour())


func on_talk_end(_id: String) -> void:
	people.erase("local")
	files.erase("local")
	if _with < 0:
		return
	_points[_with].done = true
	leave("local%d" % _with, 25.0)
	_with = -1
	_done += 1
	if _done >= POINTS:
		finish("feita")
		return
	for p in _points:
		if not p.done:
			mark(p.pos)
			break
