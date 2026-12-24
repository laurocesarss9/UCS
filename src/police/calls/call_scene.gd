class_name CallScene
extends Node3D
## Base de um chamado da Central: onde é, quem está lá, as conversas e o desfecho. Cada tipo
## (CallNoise, CallTheft...) herda daqui e diz o que acontece em cena; os textos vêm de
## data/police/chamados.json (CallBook).
##
##   prepare()  escolhe o lugar e as pessoas (a Central já descreve o que for preciso)
##   accept()   Ventura aceitou: aparece o marcador
##   enter()    ele chegou perto: as pessoas entram em cena
##   step()     a cada tique, enquanto dura
##   finish()   desfecho ("" = nada a registrar); depois step_closing() solta as pessoas aos poucos
##
## Conversas: talk(id, com quem) monta o diálogo ao vivo a partir do JSON. As marcas (`marks`)
## guardam o que já se sabe e abrem escolhas; atos de uma fala ou escolha: "marca:x", "fim:x"
## (encerra com o desfecho x quando a conversa acabar) ou um nome tratado em on_act().

signal finished(outcome: String)

const DIALOGUE := "chamado"
const SPAWN_RANGE := 68.0            # as pessoas entram em cena quando Ventura chega a esta distância
const DRESS_TIME := 0.5              # tempo para as aparências ficarem prontas numa thread de fundo
const ON_FOOT := Vector2(60.0, 230.0)  # de quão longe chamam quem está a pé (de, até: m)...
const BY_CAR := Vector2(150.0, 480.0)  # ... e quem tem a viatura à mão
const OFF_ROAD := 45.0               # longe de carro, mas a uma caminhada curta da rua

var calls: CallDirector
var police: PoliceDirector
var crowd: Crowd
var layout: CityLayout
var player: Player
var kind := ""
var def: Dictionary = {}             # chamados.json/tipos/<kind>
var place := Vector3.ZERO
var district := ""
var reach := ON_FOOT
var along := Vector3.RIGHT           # direção da calçada
var curb := Vector3.BACK             # da calçada para a rua
var words: Dictionary = {}
var files: Dictionary = {}           # chave → PersonFile
var people: Dictionary = {}          # chave → NPC em cena
var roles: Dictionary = {}           # chave → {f, m}: como a pessoa é chamada ("Vizinha")
var voices: Dictionary = {}          # outras vozes das conversas: chave → {name, color}
var marks: Dictionary = {}
var entered := false
var over := false
var elapsed := 0.0                   # segundos desde que foi aceito
var audience := -1                   # quanto a cena chama a atenção de quem passa (Witnesses; −1 = nada)
var rng := RandomNumberGenerator.new()

var _talk := {}                      # conversa em andamento: {id, raw, lines, used}
var _used: Dictionary = {}
var _pending := ""
var _leaving: Array[Dictionary] = [] # {npc, at, far}: quem sai de cena depois do desfecho
var _close_t := 0.0
var _parked: Array[FleetCar] = []     # carros que a cena encostou na rua


# ------------------------------------------------------------------ ciclo

func prepare(p_calls: CallDirector, p_kind: String, center: Vector3) -> bool:
	calls = p_calls
	police = calls.police
	crowd = police.crowd
	layout = police.layout
	player = police.player
	kind = p_kind
	name = "Chamado_" + kind
	def = CallBook.type(kind)
	roles = (def.get("papeis", {}) as Dictionary).duplicate()
	rng.randomize()
	reach = BY_CAR if calls.on_wheels() else ON_FOOT
	if not choose_place(center):
		return false
	_name_place()
	compose()
	return true


func accept() -> void:
	DialogueManager.line_started.connect(_on_line)
	DialogueManager.choice_made.connect(_on_choice)
	DialogueManager.finished.connect(_on_dialogue_finished)
	mark(place)


func step(delta: float) -> void:
	elapsed += delta
	if not entered:
		if elapsed > DRESS_TIME and is_there():
			entered = true
			orient()
			enter()
		return
	_look_around()
	tick(delta)


func finish(outcome: String) -> void:
	if over:
		return
	over = true
	if DialogueManager.active_id == DIALOGUE:
		DialogueManager.stop()
	_disconnect()
	on_over(outcome)
	for k: String in people:
		if not _leaving.any(func(l: Dictionary) -> bool: return l.npc == people[k]):
			leave(k, rng.randf_range(0.6, 3.0))
	finished.emit(outcome)


## Depois do desfecho: cada um segue a vida. Verdadeiro quando não sobrou nada em cena.
func step_closing(delta: float) -> bool:
	_close_t += delta
	for i in range(_leaving.size() - 1, -1, -1):
		var l := _leaving[i]
		var n: NPC = l.npc
		if n.busy_by != null and n.busy_by != self:
			_leaving.remove_at(i)        # outro sistema assumiu (uma abordagem, a ambulância)
			crowd.guests.erase(n)
			if not crowd.active.has(n) and n.visible:
				crowd.active.append(n)
			continue
		if not can_leave(n):
			continue
		if bool(l.far):
			var d := n.global_position.distance_to(player.global_position)
			if d > 85.0 or (d > 45.0 and not crowd._in_view(n.global_position)):
				crowd.dismiss(n, false)
				_leaving.remove_at(i)
		elif _close_t >= float(l.at):
			_send_off(n)
			_leaving.remove_at(i)
	return closing(delta) and _leaving.is_empty()


## Desfaz tudo na hora, sem desfecho (teletransporte, missão, fim da partida).
func abort() -> void:
	over = true
	if DialogueManager.active_id == DIALOGUE:
		DialogueManager.stop()
	_disconnect()
	on_abort()
	for k: String in people:
		var n: NPC = people[k]
		if n.busy_by == null or n.busy_by == self:
			crowd.dismiss(n, false)
	people.clear()
	_leaving.clear()
	queue_free()


func _disconnect() -> void:
	WorldRegistry.clear_marker("chamado")
	for pair: Array in [[DialogueManager.line_started, _on_line], [DialogueManager.choice_made, _on_choice],
			[DialogueManager.finished, _on_dialogue_finished]]:
		var s: Signal = pair[0]
		if s.is_connected(pair[1]):
			s.disconnect(pair[1])


func _exit_tree() -> void:
	_disconnect()
	for c in _parked:
		if is_instance_valid(police.world.fleet):
			police.world.fleet.send_away(c)
	_parked.clear()


## Carro da cena, junto ao meio-fio e virado para a mão da rua. Vai embora com ela, fora da vista.
func park_car(car_kind: String, at: Vector3) -> FleetCar:
	var rd := layout.road_at(at.x, at.z)
	var dir := along if rd.is_empty() else RoadNetwork.parking_dir(rd, curb)
	var c := police.world.fleet.park({"kind": car_kind, "pos": at, "yaw": CityLayout.yaw_from_dir(dir),
		"color": Color(VehicleCatalog.PAINTS[rng.randi() % 8])})
	_parked.append(c)
	return c


# ------------------------------------------------------------------ o que cada tipo define

func choose_place(center: Vector3) -> bool:
	place = find_spot(center)
	return place.is_finite()


## Cria as fichas (person) e as palavras da cena; roda antes da chamada no rádio.
func compose() -> void:
	pass


## Ventura já chegou perto o bastante para a cena começar?
func is_there() -> bool:
	return player.global_position.distance_to(place) < SPAWN_RANGE


func enter() -> void:
	pass


func tick(_delta: float) -> void:
	pass


## O que fazer agora, em uma linha (HUD).
func status_text() -> String:
	return String(def.get("objetivo", ""))


## O mesmo, para quem chegou de viatura e ainda não desceu.
func on_wheels() -> String:
	return "Encoste e desça da viatura"


func prompt_for(_key: String) -> String:
	return ""


func interact(_key: String) -> void:
	pass


## O que o rádio faz agora ("" = nada): alguns chamados se encerram por ele.
func radio_text() -> String:
	return ""


func radio_pressed() -> void:
	pass


func on_act(_act: String) -> void:
	pass


func on_stage(_stage: String) -> void:
	pass


func on_talk_end(_id: String) -> void:
	pass


## O desfecho saiu: quem fica (stay), quem vai embora (leave), o que ainda acontece.
func on_over(_outcome: String) -> void:
	pass


func closing(_delta: float) -> bool:
	return true


func on_abort() -> void:
	pass


## Abordagem e custódia de alguém durante o chamado (ver PoliceDirector).
func on_encounter_ended(_enc: Encounter, _outcome: String) -> void:
	pass


func on_custody_secured(_person: PersonFile) -> void:
	pass


func on_custody_ended(_person: PersonFile, _outcome: String) -> void:
	pass


## Alguém escapou numa perseguição a pé: verdadeiro se era assunto deste chamado.
func on_escaped(_p: PersonFile) -> bool:
	return false


## É por este carro que o chamado procura?
func wants_car(_c: TrafficCar) -> bool:
	return false


## Terminou a parada de um carro (TrafficStop).
func on_stop_ended(_stop: TrafficStop, _outcome: String) -> void:
	pass


## A viatura bateu num carro que está parado na cena.
func on_car_struck(_c: TrafficCar) -> void:
	pass


## O que se diz no rádio ao encerrar: [[quem, texto], ...].
func goodbye(_outcome: String) -> Array:
	return [["ventura", CallBook.radio("encerrar", words)], ["central", CallBook.radio("encerrado")]]


## Motivo que este chamado dá para parar alguém ({} = nenhum).
func reason_for(_npc: NPC, _person: PersonFile) -> Dictionary:
	return {}


# ------------------------------------------------------------------ lugar

## O lugar da variante `v` da cena: um dos pontos marcados ("em") da quadra dela ("lugar"), no que fica à distância de
## sempre, ou uma calçada qualquer. INF se não houver.
func find_place(center: Vector3, v: Dictionary, ok: Callable = Callable()) -> Vector3:
	if not v.has("em"):
		return find_spot(center, ok)
	var yard := layout.yard(String(v.lugar))
	var home := layout.ped.nearest(center, 60.0)
	var spots: Array = v.em
	var first := rng.randi() % spots.size()
	for i in spots.size():
		var at: Array = spots[(first + i) % spots.size()]
		var p := yard.to_world(float(at[0]), float(at[1]))
		if _within(p, center, reach) and _walkable(home, layout.ped.nearest(p, 16.0), reach.y):
			return p
	return Vector3.INF


func _within(p: Vector3, center: Vector3, span: Vector2) -> bool:
	var d := p.distance_to(center)
	return d >= span.x and d <= span.y and not crowd.alerts.has(police.world.district_at(p))


## Dá para ir a pé de um nó ao outro sem uma volta enorme? (sem calçada perto de quem ouve, vale)
func _walkable(from: int, to: int, far: float) -> bool:
	if from < 0:
		return true
	var path := layout.ped.find_path(from, to)
	return not path.is_empty() and PedGraph.length_of(path) <= far * 1.9


## Ponto de calçada, largo ou beco plano e alcançável, a uma distância de `center` (`within`: de, até); INF se não houver.
func find_spot(center: Vector3, ok: Callable = Callable(), within: Vector2 = reach) -> Vector3:
	var g := layout.ped
	var home := g.nearest(center, 60.0)
	for i in 48:
		var a := rng.randf() * TAU
		var r := rng.randf_range(within.x, within.y)
		var q := center + Vector3(cos(a) * r, 0.0, sin(a) * r)
		q.y = layout.surface_height(q.x, q.z)
		var id := g.nearest(q, 22.0)
		if id < 0 or g.kinds[id] == PedGraph.Kind.CROSS or not _flat(id):
			continue
		var p := g.position(id)
		if not _within(p, center, within) or p.distance_to(center) > ON_FOOT.y and not _near_road(p, OFF_ROAD):
			continue
		var yard := layout.yard_at(p)
		if yard != null and yard.closed:
			continue
		if ok.is_valid() and not ok.call(p) or not _walkable(home, id, within.y):
			continue
		return p
	return Vector3.INF


## Loja aberta do tipo dado, a uma distância de `center` (`within`: de, até); {} se não houver.
func find_shop(center: Vector3, shop_kinds: Array, within: Vector2 = reach) -> Dictionary:
	var found: Array[Dictionary] = []
	for s: Dictionary in layout.shops:
		if not (String(s.kind) in shop_kinds) or not ShopLayout.is_open(s, police.hour()):
			continue
		var p := shop_front(s, 1.6)
		var d := p.distance_to(center)
		if d >= within.x and d <= within.y and not crowd.alerts.has(String(s.district)):
			found.append(s)
	return found[rng.randi() % found.size()] if not found.is_empty() else {}


## Ponto na calçada em frente à porta da loja, a `dist` m dela e `aside` m para o lado.
func shop_front(s: Dictionary, dist: float, aside: float = 0.0) -> Vector3:
	var o: Vector2 = s.out
	var c: Vector2 = s.door_c
	var p := c + o * dist + Vector2(o.y, -o.x) * aside
	return Vector3(p.x, layout.surface_height(p.x, p.y), p.y)


## "na Padaria Estrela", "no Botequim do Zé".
static func at_shop(s: Dictionary) -> String:
	return ("na " if String(s.kind) in ["padaria", "farmacia"] else "no ") + String(s.title)


func _flat(id: int) -> bool:
	var g := layout.ped
	var y := g.position(id).y
	for nb in g.astar.get_point_connections(id):
		if g.kinds[nb] != PedGraph.Kind.ENTRANCE and absf(g.position(nb).y - y) > 0.45:
			return false
	return true


func _name_place() -> void:
	district = police.world.district_at(place)
	var street := PersonFile.street_near(layout, place)
	if district == "sabia" and not _near_road(place, 14.0):
		street = "Morro do Sabiá"
	words.merge({
		"rua": street, "na_rua": PersonFile.in_street(street), "da_rua": PersonFile.in_street(street, "d"),
		"ventura_tratamento": "policial", "ventura_nome": "o policial",
	}, true)


## Vetor do ponto até a borda da rua mais próxima (zero em cima dela).
func to_road(p: Vector3) -> Vector3:
	var q := Vector2(p.x, p.z)
	var best := Vector2.INF
	for rd: Dictionary in layout.roads:
		if rd.kind != "segment":
			continue
		var r: Rect2 = rd.rect
		var v := q.clamp(r.position, r.end) - q
		if v.length_squared() < best.length_squared():
			best = v
	return Vector3(best.x, 0.0, best.y)


func _near_road(p: Vector3, d: float) -> bool:
	return to_road(p).length() < d


## Direções da calçada no lugar da cena: `along` (ao longo) e `curb` (para a rua).
func orient() -> void:
	var g := layout.ped
	var id := g.nearest(place, 16.0)
	var best := 0.0
	if id >= 0:
		for nb in g.astar.get_point_connections(id):
			if g.kinds[nb] in [PedGraph.Kind.CROSS, PedGraph.Kind.ENTRANCE]:
				continue
			var d := g.position(nb) - g.position(id)
			d.y = 0.0
			if d.length() > best:
				best = d.length()
				along = d.normalized()
	curb = Vector3(-along.z, 0.0, along.x)
	if to_road(place).dot(curb) < 0.0:
		curb = -curb


## Ponto da calçada a `dist` m daqui, andando pela rede para o lado de `dir`.
func along_path(from: Vector3, dir: Vector3, dist: float) -> Vector3:
	var g := layout.ped
	var id := g.nearest(from, 16.0)
	var prev := -1
	var pos := from
	var heading := dir
	var left := dist
	while id >= 0 and left > 0.0:
		var next := -1
		var best := -INF
		for nb in g.astar.get_point_connections(id):
			if nb == prev or g.kinds[nb] in [PedGraph.Kind.CROSS, PedGraph.Kind.ENTRANCE]:
				continue
			var d := (g.position(nb) - g.position(id)).normalized()
			if d.dot(heading) > best:
				best = d.dot(heading)
				next = nb
		if next < 0:
			break
		var q := g.position(next)
		var seg := pos.distance_to(q)
		if seg >= left:
			return pos.lerp(q, left / maxf(seg, 0.001))
		left -= seg
		heading = (q - g.position(id)).normalized()
		pos = q
		prev = id
		id = next
	return pos


## Ponto livre (sem parede, carro ou objeto) mais perto de `p`, já na altura do chão. Se `p` cai num canto sem espaço
## (o prédio do lado avança mais), procura na direção do meio da cena, que fica na calçada.
func free_near(p: Vector3, reach: float = 2.4, on_road: bool = false) -> Vector3:
	for k: float in ([0.0, 0.35, 0.7, 1.0] if p.distance_to(place) < 30.0 else [0.0]):
		var q := _free_around(p.lerp(place, k), reach if k == 0.0 else maxf(reach, 1.8), on_road)
		if q.is_finite():
			return q
	return ground(p)


func _free_around(p: Vector3, reach: float, on_road: bool) -> Vector3:
	var r := 0.0
	while r <= reach:
		var n := 1 if r == 0.0 else 8
		for k in n:
			var a := TAU * k / n + 0.3
			var q := ground(p + Vector3(cos(a), 0.0, sin(a)) * r)
			if absf(q.y - p.y) < 0.6 and (on_road or not layout.is_carriageway(q.x, q.z)) and _fits(q):
				return q
		r += 0.6
	return Vector3.INF


func ground(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.4, 0), p + Vector3(0, -3.0, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit["position"] if not hit.is_empty() else Vector3(p.x, layout.surface_height(p.x, p.z), p.z)


func _fits(p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.4
	q.shape = cap
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 1.08, 0))
	q.collision_mask = 1 | 4 | 8 | 32
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Espaço livre do ponto para um lado, até `reach` m (parede, muro, carro).
func room_to(p: Vector3, dir: Vector3, reach: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.9, 0), p + Vector3(0, 0.9, 0) + dir * reach, 1 | 8 | 32)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return reach if hit.is_empty() else (hit["position"] as Vector3).distance_to(p + Vector3(0, 0.9, 0))


func mark(p: Vector3, options: Dictionary = {}) -> void:
	var o := {"label": CallBook.title(kind), "kind": "point", "color": UITheme.ACCENT}
	o.merge(options, true)
	WorldRegistry.set_marker("chamado", p, o)


# ------------------------------------------------------------------ pessoas

## Cria a ficha e a aparência de alguém da cena (todos adultos). `want`: gender, min_age, max_age,
## look (campos da aparência), group (jeito de vestir de um bairro), trade (está com a roupa do ofício: Trades).
func person(key: String, want: Dictionary = {}) -> PersonFile:
	var group := String(want.get("group", district))
	var lo := int(want.get("min_age", 19))
	var hi := int(want.get("max_age", 120))
	var f: PersonFile
	for i in 80:
		var a := Appearance.random(rng, group)
		if lo >= 57:
			a.hair_color = "#BEB8B0"
			if a.hair in ["wrap", "bald", "long"]:
				a.hair = "bun" if i % 2 == 0 else "short"
			(a.extras as Array).erase("hood")
		elif hi < 57 and String(a.hair_color) in ["#BEB8B0", "#9C978F"]:
			a.hair_color = Appearance.HAIR_COLORS[i % 4]
		a = Trades.dress(a, String(want.get("trade", "")), rng.randi())
		a.merge(want.get("look", {}), true)
		f = PersonFile.passerby(int(rng.randi()), a, district, layout)
		if (not want.has("gender") or f.gender == String(want.gender)) and f.age >= lo and f.age <= hi:
			break
	f.issue = {}        # quem está num chamado não ganha uma pendência por acaso
	files[key] = f
	HumanoidMesh.request(f.appearance)
	refresh_words(key)
	return f


## Palavras da ficha para as falas: {chave.nome}, {chave.ele}, {chave.papel}...
func refresh_words(key: String) -> void:
	var f: PersonFile = files[key]
	var w := f.words(key + ".")
	if roles.has(key):
		var r := String(roles[key][f.gender])
		w[key + ".papel"] = r
		w[key + ".nome_curto"] = ("a " if f.gender == "f" else "o ") + r.left(1).to_lower() + r.substr(1)
	words.merge(w, true)


## Como a pessoa aparece na legenda: o papel na cena, ou "Moça", "Homem"...
func label(key: String) -> String:
	var f: PersonFile = files[key]
	if f.name_known:
		return f.first_name
	return String(roles[key][f.gender]) if roles.has(key) else f.label()


func spawn(key: String, at: Vector3, face: Vector3, pose: String = "idle", busy: bool = true) -> NPC:
	var f: PersonFile = files[key]
	var n := crowd.borrow(f.appearance, district if district in Crowd.GROUPS else "princesa")
	n.person_seed = f.seed
	n.person = f
	n.display_name = label(key)
	var d := face - at
	d.y = 0.0
	n.place(at, CityLayout.yaw_from_dir(d.normalized()) if d.length() > 0.05 else 0.0)
	n.set_pose(pose)
	if busy:
		n.take_over(self)
		n.hold()
	people[key] = n
	return n


func has(key: String) -> bool:
	return people.has(key) and is_instance_valid(people[key])


func key_of(n: NPC) -> String:
	for k: String in people:
		if people[k] == n:
			return k
	return ""


func dist_to(key: String) -> float:
	return player.global_position.distance_to((people[key] as NPC).global_position) if has(key) else INF


## Fala solta de alguém em cena (legenda).
func say(key: String, text: String) -> void:
	if has(key):
		(people[key] as NPC).comment(CallBook.fill(text, words), label(key))


## A pessoa sai de cena daqui a alguns segundos, andando pela cidade.
func leave(key: String, after: float = 1.0) -> void:
	if has(key):
		_leaving.append({"npc": people[key], "at": _close_t + after, "far": false})


## O que quem passa comenta desta cena.
func audience_lines() -> Array[String]:
	var out: Array[String] = []
	for t: Variant in def.get("plateia", []):
		out.append(CallBook.fill(String(t), words))
	return out


## A pessoa sai de cena agora, com o chamado ainda em andamento.
func release(key: String) -> void:
	if has(key):
		_send_off(people[key])
		people.erase(key)


func _send_off(n: NPC) -> void:
	n.display_name = DialogueManager.speaker_name("pedestre")
	crowd.reattach(n)


## Esta pessoa já pode sair de cena? (não, se alguém ainda vem buscá-la)
func can_leave(_n: NPC) -> bool:
	return true


## A pessoa fica onde está até Ventura se afastar.
func stay(key: String) -> void:
	if has(key):
		_leaving.append({"npc": people[key], "at": 0.0, "far": true})


## Em cena, olham para Ventura quando ele chega perto.
func _look_around() -> void:
	if DialogueManager.is_active():
		return
	for k: String in people:
		var n: NPC = people[k]
		if not is_instance_valid(n) or n.busy_by != self or n.rig.talking:
			continue
		var d := n.global_position.distance_to(player.global_position)
		n.rig.look_target = player.head_position() if d < 4.5 else null


# ------------------------------------------------------------------ interação (NPC)

func npc_prompt(n: NPC) -> String:
	return "" if over or DialogueManager.is_active() else prompt_for(key_of(n))


func npc_interacted(n: NPC, _by: Node) -> void:
	if not over and not DialogueManager.is_active():
		interact(key_of(n))


# ------------------------------------------------------------------ conversa

func talk(id: String, key: String) -> void:
	var raw: Dictionary = def.dialogos[id]
	var speakers := voices.duplicate()
	for k: String in files:
		speakers[k] = {"name": label(k), "color": "#C9CED6"}
	_talk = {"id": id, "raw": raw, "lines": {}, "with": key}
	_rebuild()
	var parts := {}
	if has(key):
		parts[key] = people[key]
	for k: String in people:
		if k != key and has(k) and (people[k] as NPC).busy_by == self \
				and (people[k] as NPC).global_position.distance_to(player.global_position) < 7.0:
			parts[k] = people[k]
	parts["ventura"] = player
	DialogueManager.start_inline(DIALOGUE, {"speakers": speakers, "start": raw.start, "lines": _talk.lines}, parts)


## Remonta as falas (as escolhas dependem das marcas). O dicionário é o mesmo que o
## DialogueManager está usando.
func _rebuild() -> void:
	var raw: Dictionary = _talk.raw.lines
	for id: String in raw:
		var l: Dictionary = (raw[id] as Dictionary).duplicate()
		l["text"] = CallBook.fill(String(l.get("text", "")), words)
		l["speaker"] = CallBook.fill(String(l.get("speaker", "")), words)
		if l.has("choices"):
			var list: Array = []
			for c: Dictionary in l.choices:
				if not _allowed(id, c):
					continue
				var k := c.duplicate()
				k["text"] = CallBook.fill(String(c.text), words)
				k["raw"] = String(c.text)
				list.append(k)
			l["choices"] = list
		_talk.lines[id] = l


func _allowed(line_id: String, c: Dictionary) -> bool:
	if bool(c.get("uma_vez", false)) and _used.has([_talk.id, line_id, c.text]):
		return false
	var cond := String(c.get("se", ""))
	if cond == "":
		return true
	return not marks.has(cond.substr(1)) if cond.begins_with("!") else marks.has(cond)


func _on_line(line: Dictionary) -> void:
	if DialogueManager.active_id != DIALOGUE or _talk.is_empty():
		return
	var raw: Dictionary = _talk.raw.lines.get(String(line.id), {})
	if raw.has("act") and not raw.has("choices"):
		_act(String(raw.act))
		_rebuild()
	elif raw.has("act"):
		_act(String(raw.act))
	var speaker := String(line.speaker)
	for k: String in people:
		var n: NPC = people[k]
		if not is_instance_valid(n) or not DialogueManager.participants.values().has(n):
			continue
		var at_speaker := speaker != k and speaker != "ventura" and has(speaker)
		n.rig.look_target = (people[speaker] as NPC).head_position() if at_speaker else player.head_position()
		if k == String(_talk.with) or k == speaker:
			if not n.is_seated():
				n.face_point(player.global_position)
	if String(line.stage) != "":
		on_stage(String(line.stage))


func _on_choice(dialogue_id: String, c: Dictionary) -> void:
	if dialogue_id != DIALOGUE or _talk.is_empty():
		return
	_used[[_talk.id, String(DialogueManager.current_line.get("id", "")), c.get("raw", "")]] = true
	if String(c.get("act", "")) != "":
		_act(String(c.act))
	_rebuild()


func _act(act: String) -> void:
	if act.begins_with("marca:"):
		marks[act.substr(6)] = true
	elif act.begins_with("fim:"):
		_pending = act.substr(4)
	else:
		on_act(act)


## Agenda o desfecho para quando a conversa em andamento terminar.
func finish_after_talk(outcome: String) -> void:
	_pending = outcome


func _on_dialogue_finished(id: String) -> void:
	if id != DIALOGUE or _talk.is_empty():
		return
	var talk_id := String(_talk.id)
	_talk = {}
	if _pending != "":
		var o := _pending
		_pending = ""
		finish(o)
	else:
		on_talk_end(talk_id)
