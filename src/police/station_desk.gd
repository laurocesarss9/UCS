class_name StationDesk
extends Node
## O balcão da Delegacia Distrital. A escrivã Telma ouve o relato e registra; dizer a verdade é uma escolha: que a revista
## não tinha motivo, que a pessoa se machucou na viatura, que não há acusação nenhuma. O inspetor Cássio leva quem fica
## pela porta da custódia. Dias depois, Telma conta no que deu.
##
## Quem traz é a Custody: open(custódia) conduz a conversa e `received` diz o desfecho.

signal received(outcome: String)       # "conducao_justa", "soltura"...: chave de distrital.json/consequencias

const PLACE := "delegacia"             # prefixo dos lugares em layout.anchors (StationBuilder)
const CLERK := "npc_telma"
const GUARD := "npc_cassio"
const DOOR := "porta_custodia"
const TALK := "distrital"
const NEWS := "distrital_noticia"
const FLAG := "casos_distrital"        # quem já passou por aqui, guardado com a carreira
const RANGE := 4.6                     # a pessoa está diante do balcão (m)
const LATER := 100.0                   # tempo de jogo até haver notícia de um caso (s)
const KEEP := 8
const PACE := 1.35
const LOOK := 0.2
const FAR := 70.0                      # ninguém vendo: o que falta acaba na hora

enum Step { IDLE, OPENING, LEADING, INSIDE, SHUT, BACK }


## Alguém indo por um caminho, no passo da cena.
class Walker:
	var npc: NPC
	var path: PackedVector3Array
	var i := 0
	var pace := PACE

	func _init(n: NPC, points: PackedVector3Array, speed: float = PACE) -> void:
		npc = n
		path = points
		pace = speed

	## Um passo. Verdadeiro quando chegou.
	func step(delta: float) -> bool:
		if i < path.size() and npc.drive(path[i], pace, delta) < 0.1:
			i += 1
		return i >= path.size()


var director: PoliceDirector
var step := Step.IDLE

var _layout: CityLayout
var _case: Custody
var _outcome := ""
var _led: Walker                       # quem vai para a custódia...
var _lead: Walker                      # ... e o inspetor
var _leaving: Array[Walker] = []       # quem foi solto no balcão, a caminho da rua
var _t := 0.0
var _look := 0.0
var _told := false
var _news := {}


func setup(d: PoliceDirector) -> void:
	name = "Distrital"
	director = d
	_layout = d.layout
	DialogueManager.choice_made.connect(_on_choice)
	DialogueManager.finished.connect(_on_talked)


func at(spot: String) -> Vector3:
	return (_layout.anchors["%s:%s" % [PLACE, spot]] as Transform3D).origin


## Diante do corredor, na linha do balcão: por ali se dobra sem raspar na quina.
func _corner() -> Vector3:
	var desk: Transform3D = _layout.anchors[PLACE + ":atendimento"]
	var side := desk.basis.x.normalized()
	return desk.origin + side * (at("corredor") - desk.origin).dot(side)


func clerk() -> NPC:
	return WorldRegistry.get_entity(CLERK) as NPC


func guard() -> NPC:
	return WorldRegistry.get_entity(GUARD) as NPC


func door() -> Door:
	return WorldRegistry.get_entity(DOOR) as Door


## A pessoa está diante do balcão, a pé, e há quem a receba?
func can_receive(c: Custody) -> bool:
	var who := clerk()
	return c.ride.step == CustodyRide.Step.ON_FOOT and who != null and who.visible and (who.busy_by == null or who.busy_by == self) \
		and c.npc.global_position.distance_to(at("atendimento")) < RANGE


# ------------------------------------------------------------------ conversa no balcão

func npc_prompt(n: NPC) -> String:
	if n != clerk() or DialogueManager.is_active() or director.player.ride != null:
		return ""
	var c := director.custody
	if c != null:
		return "Apresentar %s no balcão" % c.person.first_name if can_receive(c) else ""
	return "Perguntar a %s sobre um caso" % n.display_name


func npc_interacted(n: NPC, _by: Node) -> void:
	if npc_prompt(n) == "":
		return
	director.player.face_towards(n.global_position)
	if director.custody != null:
		open(director.custody)
	elif not _news.is_empty():
		_tell_news()


## O registro da condução.
func open(c: Custody) -> void:
	_case = c
	c.on_desk(true)
	var standing := c.standing()
	_outcome = {"justa": "conducao_justa", "fraca": "conducao_achado_fraco", "abuso": "conducao_abusiva"}[standing]
	c.npc.face_point(clerk().global_position)
	var after := "calor" if c.extras.has("largou_no_carro") else "relato"
	var lines := {
		"a": _line("telma", "chegada", "ferida" if c.hurt else after),
		"ferida": _ask("telma", "ferida_pergunta", [["“Bati a viatura no caminho. Foi culpa minha.”", "ferida_assumiu", "ferida_a"],
			["“Já estava assim quando eu peguei.”", "ferida_escondeu", "ferida_b"]]),
		"ferida_a": _line("telma", "ferida_obrigada", after),
		"ferida_b": _line("pessoa", "ferida_mentira", "ferida_c"),
		"ferida_c": _line("telma", "ferida_versoes", after),
		"calor": _line("pessoa", "calor", "calor_b"),
		"calor_b": _line("telma", "calor_anota", "relato"),
		"relato": _line("ventura", "relato_" + standing, "registro"),
	}
	match standing:
		"justa":
			lines["registro"] = _ask("telma", "registro_justo", [["“Avisa a família %s, por favor.”" % c.person.words().dele, "familia", "familia_a"], ["“Obrigado, Telma.”", "", "end"]])
			lines["familia_a"] = _line("telma", "familia_ok", "familia_b")
			lines["familia_b"] = _line("pessoa", "familia_pessoa", "end")
		"fraca":
			lines["registro"] = _ask("telma", "pergunta_fraca", [["“Revistei sem motivo. Escreve assim.”", "conducao_achado_honesto", "honesto"], ["“Atitude suspeita.”", "", "cobre"]])
			lines["honesto"] = _line("telma", "fraca_honesta", "end")
			lines["cobre"] = _line("telma", "fraca_coberta", "end")
		"abuso":
			lines["registro"] = _ask("telma", "pergunta_abuso", [["“Não tem acusação. Eu errei.”", "soltura", "errei"], ["“Desacato.”", "", "insiste"]])
			lines["errei"] = _line("telma", "abuso_errei", "errei_b")
			lines["errei_b"] = _line("pessoa", "abuso_livre", "end")
			lines["errei_b"]["sfx"] = "algema"
			lines["insiste"] = _line("telma", "abuso_insiste", "end")
	DialogueManager.start_inline(TALK, {"speakers": {"pessoa": {"name": c.person.first_name, "color": "#C9CED6"}}, "start": "a", "lines": lines},
		{"telma": clerk(), "ventura": director.player, "pessoa": c.npc})


func _line(who: String, key: String, next: String) -> Dictionary:
	return {"speaker": who, "text": PoliceText.line("distrital/mesa/" + key, _case.person, {"motivo_conducao": _case.ground}), "next": next}


## Uma pergunta: cada resposta é [texto, o que ela faz ao caso, próxima fala].
func _ask(who: String, key: String, answers: Array) -> Dictionary:
	var out := _line(who, key, "end")
	out["choices"] = answers.map(func(a: Array) -> Dictionary: return {"text": a[0], "act": a[1], "next": a[2]})
	return out


func _on_choice(id: String, c: Dictionary) -> void:
	var act := String(c.get("act", ""))
	if id != TALK or act == "" or not is_instance_valid(_case):
		return
	if act in ["soltura", "conducao_achado_honesto"]:
		_outcome = act
		if act == "soltura":
			_case.npc.rig.pose = "idle"
	else:
		_case.note(act)


func _on_talked(id: String) -> void:
	if id == TALK and is_instance_valid(_case):
		var c := _case
		_case = null
		_remember(c)
		if _outcome == "soltura":
			see_out(c.npc)
		else:
			take(c.npc)
		received.emit(_outcome)


# ------------------------------------------------------------------ até a custódia

## Cássio abre a porta de ferro, a pessoa passa, os dois somem lá dentro e ele volta sozinho.
func take(npc: NPC) -> void:
	_settle()
	var g := guard()
	npc.busy_by = self
	npc.held = false
	npc.rig.look_target = null
	npc.rig.pose = "cuffed"
	if g == null or door() == null:
		director.crowd.dismiss(npc, true)
		return
	g.busy_by = self
	_led = Walker.new(npc, PackedVector3Array([_corner(), at("corredor")]))
	_lead = Walker.new(g, PackedVector3Array([at("custodia") + Vector3(0.85, 0, 0.1)]), 1.6)
	_told = false
	_enter(Step.OPENING)
	g.comment(PoliceText.line("distrital/mesa/conduz", npc.person), g.display_name)


## Solto ali mesmo: sai pela porta da frente e segue a vida.
func see_out(npc: NPC) -> void:
	npc.busy_by = self
	npc.held = false
	npc.rig.look_target = null
	npc.rig.pose = "idle"
	var out := at("entrada")
	_leaving.append(Walker.new(npc, PackedVector3Array([out, out + Vector3(0.6, 0, 3.1)]), 1.4))


func _enter(s: Step) -> void:
	step = s
	_t = 0.0


func _physics_process(delta: float) -> void:
	_look -= delta
	if _look <= 0.0:
		_look = LOOK
		_attend()
	for w: Walker in _leaving.duplicate():
		if not is_instance_valid(w.npc) or w.npc.busy_by != self:
			_leaving.erase(w)
		elif w.step(delta):
			_leaving.erase(w)
			director.crowd.reattach(w.npc)
	if step == Step.IDLE:
		return
	_t += delta
	if director.player.global_position.distance_to(at("custodia")) > FAR:
		_settle()
		return
	var d := door()
	match step:
		Step.OPENING:
			var there := _lead.step(delta)
			var here := _led.step(delta)
			if there and not d.is_open:
				d.locked = false
				d.set_open(true)
				_t = 0.0
			if there and here and _t > 0.7:
				_led = Walker.new(_led.npc, PackedVector3Array([at("custodia"), at("custodia_dentro")]))
				_lead = Walker.new(_lead.npc, PackedVector3Array([at("custodia"), at("custodia_dentro") + Vector3(0, 0, 0.85)]))
				_enter(Step.LEADING)
		Step.LEADING:
			var past := _led.npc.global_position.z < at("custodia").z - 0.9
			var in_a := _led.step(delta)
			var in_b := past and _lead.step(delta)
			if in_a and in_b:
				_enter(Step.INSIDE)
		Step.INSIDE:
			if _blocks_door():
				if not _told and _t > 1.0:
					_told = true
					_lead.npc.comment(PoliceText.line("distrital/mesa/barra"), _lead.npc.display_name)
				return
			d.set_open(false)
			_enter(Step.SHUT)
		Step.SHUT:
			if _t > 1.0 and _led != null:
				director.crowd.dismiss(_led.npc, true)       # do outro lado da porta, já fechada
				_led = null
			if _t > 3.0:
				d.set_open(true)
				_lead = Walker.new(_lead.npc, PackedVector3Array([at("custodia"), at("inspetor")]), 1.5)
				_enter(Step.BACK)
		Step.BACK:
			if _t > 0.6 and _lead.step(delta):
				_settle()
			elif d.is_open and _lead.i > 0 and not _blocks_door():
				d.set_open(false)


## Ventura está no vão ou do lado de dentro? A porta espera.
func _blocks_door() -> bool:
	var p := director.player.global_position
	var c := at("custodia")
	return absf(p.x - c.x) < 1.2 and p.z < c.z + 0.2


## Acaba já com o que estiver em andamento: cada um no seu lugar.
func _settle() -> void:
	if _led != null and is_instance_valid(_led.npc) and _led.npc.busy_by == self:
		director.crowd.dismiss(_led.npc, true)
	_led = null
	if _lead != null and is_instance_valid(_lead.npc):
		var g := _lead.npc
		var spot: Transform3D = _layout.anchors["%s:inspetor" % PLACE]
		g.busy_by = null
		if g.global_position.distance_to(spot.origin) > 0.3:
			g.place(spot.origin, spot.basis.get_euler().y)
		else:
			g.face_point(spot.origin - spot.basis.z * 3.0)
	_lead = null
	step = Step.IDLE


## Fora de uma entrega, a porta fica trancada; e Telma atende quem tem o que tratar com ela.
func _attend() -> void:
	var who := clerk()
	if who == null:
		return
	var d := door()
	if step == Step.IDLE and d != null and (d.is_open or not d.locked) and not _blocks_door():
		d.set_locked(true)
	_news = _find_news() if director.is_idle() and step == Step.IDLE else {}
	var busy := director.custody != null and can_receive(director.custody) or not _news.is_empty() and MissionManager.get_dialogue_for(CLERK) == ""
	who.scene = self if busy else null


func reset() -> void:
	if DialogueManager.active_id in [TALK, NEWS]:
		DialogueManager.stop()
	_case = null
	_settle()
	for w in _leaving:
		if is_instance_valid(w.npc) and w.npc.busy_by == self:
			director.crowd.dismiss(w.npc, false)
	_leaving.clear()


# ------------------------------------------------------------------ no que deu

func _remember(c: Custody) -> void:
	var kind := _outcome
	for hurt: String in ["ferida_assumiu", "ferida_escondeu"]:
		if c.extras.has(hurt):
			kind = hurt
	var all: Array = _cases().duplicate()
	all.append({"nome": c.person.first_name, "genero": c.person.gender, "tipo": kind, "quando": GameState.play_time})
	GameState.set_flag(FLAG, all.slice(maxi(0, all.size() - KEEP)))


func _cases() -> Array:
	var list: Variant = GameState.flags.get(FLAG, [])
	return list if list is Array else []


func _find_news() -> Dictionary:
	for c: Dictionary in _cases():
		if GameState.play_time - float(c.quando) > LATER and PoliceText.node("distrital/noticia/" + String(c.tipo)) != null:
			return c
	return {}


func _tell_news() -> void:
	var c := _news
	_news = {}
	GameState.set_flag(FLAG, _cases().filter(func(o: Dictionary) -> bool: return o != c))
	var words := PersonFile.gender_words(String(c.genero))
	words["nome"] = c.nome
	var good := not String(c.tipo) in ["conducao_abusiva", "conducao_achado_fraco", "ferida_escondeu"]
	DialogueManager.start_inline(NEWS, {"start": "a", "lines": {
		"a": {"speaker": "telma", "text": PoliceText.line("distrital/noticia/" + String(c.tipo), null, words), "next": "b"},
		"b": {"speaker": "ventura", "text": PoliceText.line("distrital/noticia_ventura/" + ("boa" if good else "ruim"), null, words), "next": "end"},
	}}, {"telma": clerk(), "ventura": director.player})
