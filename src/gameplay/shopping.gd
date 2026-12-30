class_name Shopping
extends Node
## Comércio: comprar conversando com quem já está atendendo. No balcão das lojas, nos trailers e nas barracas do Porto, nas
## biroscas do Sabiá e com quem, na história, vive disso. Quem atende é gente da rotina (CityRoutine), no posto e no turno
## dela: loja sem ninguém no balcão não vende. O que há, por quanto e o que se diz está em data/economy/comercio.json.
##
## O que se come deixa o disparo mais leve por alguns minutos a pé (GameState.fed_time), e o curativo da farmácia vai no
## bolso, além dos que a base repõe (GameState.spare_kits). Ninguém vende fiado.

const TALK := "comercio"
const HELLO := "nada"              # a escolha de quem não quer nada: só cumprimentar
const REACH := 4.5                 # até onde quem atende responde como vendedor (m): um pouco além do alcance do botão
const LOOK := 0.2                  # de quanto em quanto tempo se procura quem atende por perto (s)
const FED_MAX := 1200.0            # o máximo que o que se comeu rende (s a pé)
const FULL := 60.0                 # faltando menos que isto para o máximo, Ventura não quer mais nada (s)
const FED_EFFORT := 0.7            # bem alimentado, o disparo cansa isto do que cansaria
const POCKET := 2                  # curativos que cabem no bolso
const NOTICED := 25                # reputação, para mais ou para menos, que muda a recepção no balcão e a manchete

var session: GameSession
var sellers: Array[NPC] = []       # quem atende, ao alcance

var _look := 0.0
var _who: NPC
var _said := ""                    # o que Ventura escolheu nesta conversa...
var _bought := {}                  # ... e o que ele pagou ({}: nada)
var _hand := ""                    # o que Ventura segura (HandProp), com que pose e por quanto tempo ainda (s)
var _pose := ""
var _left := 0.0
var _busy := false


func setup(s: GameSession) -> void:
	name = "Comercio"
	session = s
	DialogueManager.choice_made.connect(_on_choice)
	DialogueManager.finished.connect(_on_talked)
	DialogueManager.stopped.connect(_on_stopped)


func _physics_process(delta: float) -> void:
	if not session.playing:
		return
	_digest(delta)
	_consume(delta)
	_look -= delta
	if _look <= 0.0:
		_look = LOOK
		_meet()


## O que se comeu rende enquanto Ventura anda a pé: ao volante, em conversa e em cena, não se gasta.
func _digest(delta: float) -> void:
	var player := session.player
	if GameState.fed_time > 0.0 and player.control_enabled and player.ride == null:
		GameState.fed_time = maxf(0.0, GameState.fed_time - delta)
	player.breath = FED_EFFORT if GameState.fed_time > 0.0 else 1.0


# ------------------------------------------------------------------ quem vende

## Quem atende e está ao alcance responde pela interação como vendedor; longe, ou com Ventura ocupado, volta a ser só
## alguém que se cumprimenta (e que pode ter visto passar quem foge).
func _meet() -> void:
	var near: Array[NPC] = []
	if can_shop():
		var at := session.player.global_position
		for n in session.crowd.people_near(at, REACH):
			if stall_of(n) != "" and not near.has(n):
				near.append(n)
		for key: String in _data().balcoes:
			var n := WorldRegistry.get_entity(String(stall(key).get("npc", ""))) as NPC
			if n != null and n.visible and n.global_position.distance_to(at) < REACH and stall_of(n) != "":
				near.append(n)
	for n in sellers:
		if is_instance_valid(n) and n.scene == self and not near.has(n):
			n.scene = null
	sellers = near.filter(func(n: NPC) -> bool: return n.scene == null or n.scene == self)
	for n in sellers:
		n.scene = self


## Ventura está livre para comprar: a pé, sem ocorrência, sem pressa e de mãos vazias.
func can_shop() -> bool:
	return session.playing and not _busy and _hand == "" and session.police.can_act() and session.police.is_idle() \
		and not session.player.urgent and not session.cinematics.is_playing()


## O balcão (chave de comercio.json/balcoes) que esta pessoa atende agora; "" se não está atendendo nenhum.
func stall_of(n: NPC) -> String:
	if n.citizen_id < 0:
		for key: String in _data().balcoes:
			if String(stall(key).get("npc", "")) == n.npc_id and n.npc_id != "":
				return key if MissionManager.get_dialogue_for(n.npc_id) == "" else ""
		return ""
	var routine := session.crowd.routine
	if routine == null or not routine.agents.has(n.citizen_id):
		return ""
	var a: Dictionary = routine.agents[n.citizen_id]
	if a.npc != n or not a.arrived:
		return ""
	var place: Dictionary = routine.citizens.places[int(a.goal)]
	var key := ""
	match String(place.kind):
		"balcao":
			key = session.world.layout.shops[int(place.shop)].kind
		"posto":
			key = session.world.layout.work_posts[int(place.post)].trade
		"banco":
			var p: Dictionary = routine.citizens.people[n.citizen_id]
			if p.profile == "biroscas" and int(p.job) == int(a.goal):
				key = "birosca"
	return key if (_data().balcoes as Dictionary).has(key) else ""


func stall(key: String) -> Dictionary:
	return _data().balcoes[key]


func _data() -> Dictionary:
	return PoliceText.node("comercio")


## O que se vende ali agora: as fichas do catálogo com `id` e `preco`. A refeição, que toma tempo, só fora de missão e de
## chamado.
func offers(key: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for o: Dictionary in stall(key).itens:
		var item: Dictionary = (_data().itens[o.item] as Dictionary).duplicate()
		if item.has("pausa") and (MissionManager.is_active() or session.police.calls.state != CallDirector.State.QUIET):
			continue
		item.id = o.item
		item.preco = 0 if _on_the_house(key) else int(o.preco)
		out.append(item)
	return out


func _on_the_house(key: String) -> bool:
	return stall(key).has("gratis") and Util.check_condition(stall(key).gratis, GameState.flags)


# ------------------------------------------------------------------ a conversa

func npc_prompt(n: NPC) -> String:
	var key := stall_of(n) if can_shop() else ""
	return String(stall(key).pedir) if key != "" else ""


func npc_interacted(n: NPC, _by: Node) -> void:
	if npc_prompt(n) == "":
		return
	var key := stall_of(n)
	var story := stall(key).has("npc")
	var f: PersonFile = null if story else session.police.person_for(n)
	var who := n.character_key if story else "vendedor"
	_who = n
	_said = ""
	_bought = {}
	session.player.face_towards(n.global_position)
	var lines := {
		"a": {"speaker": who, "text": _welcome(key, f), "note": "Na carteira: " + Util.money(GameState.money), "choices": menu(key)},
		"vende": {"speaker": who, "text": PoliceText.line("comercio/balcoes/%s/vende" % key, f)},
		"caro": {"speaker": who, "text": PoliceText.line("comercio/falas/caro", f)},
		"cheio": {"speaker": "ventura", "text": PoliceText.line("comercio/falas/cheio")},
		"bolso": {"speaker": "ventura", "text": PoliceText.line("comercio/falas/bolso")},
	}
	var speakers := {} if story else {who: {"name": _title(key, f), "color": "#C9CED6"}}
	DialogueManager.start_inline(TALK, {"speakers": speakers, "start": "a", "lines": lines}, {who: n, "ventura": session.player})


## As escolhas da conversa: o que se vende e, no fim, só cumprimentar.
func menu(key: String) -> Array:
	var out: Array = []
	for item in offers(key):
		out.append({"text": _offer_text(item), "act": item.id, "offer": item, "next": _answer_to(item)})
	out.append({"text": "“Nada, não. Só um alô.”", "act": HELLO, "next": "end"})
	return out


## Como a conversa chama quem atende: pelo nome, se Ventura já o sabe, ou pelo que faz.
func _title(key: String, f: PersonFile) -> String:
	if f.name_known:
		return f.first_name
	return String(stall(key).quem[f.gender]) if stall(key).has("quem") else Trades.title(key, f.gender)


## A recepção: a de sempre do balcão ou, metade das vezes, a que a reputação de Ventura na comunidade merece.
func _welcome(key: String, f: PersonFile) -> String:
	if _on_the_house(key):
		return PoliceText.line("comercio/balcoes/%s/chega_gratis" % key, f)
	var rep := int(GameState.reputation.get("comunidade", 0))
	if f != null and absi(rep) >= NOTICED and randf() < 0.5:
		return PoliceText.line("comercio/falas/" + ("chega_bem" if rep > 0 else "chega_mal"), f)
	return PoliceText.line("comercio/balcoes/%s/chega" % key, f)


func _offer_text(item: Dictionary) -> String:
	var parts: Array[String] = [String(item.nome), Util.money(item.preco) if item.preco > 0 else "por conta da casa"]
	if item.has("folego"):
		parts.append("%d min de fôlego" % int(item.folego))
	elif item.has("kit"):
		parts.append("no bolso: %d de %d" % [GameState.spare_kits, POCKET])
	return " · ".join(parts)


## A fala que responde ao pedido: só "vende" fecha negócio.
func _answer_to(item: Dictionary) -> String:
	if item.has("kit") and GameState.spare_kits >= POCKET:
		return "bolso"
	if item.has("folego") and GameState.fed_time > FED_MAX - FULL:
		return "cheio"
	return "vende" if int(item.preco) <= GameState.money else "caro"


func _on_choice(id: String, c: Dictionary) -> void:
	if id != TALK:
		return
	_said = c.act
	if String(c.next) != "vende" or not GameState.spend(int(c.offer.preco)):
		return
	_bought = c.offer
	GameState.fed_time = minf(FED_MAX, GameState.fed_time + float(_bought.get("folego", 0)) * 60.0)
	GameState.spare_kits += int(_bought.get("kit", 0))


# ------------------------------------------------------------------ depois da compra

func _on_talked(id: String) -> void:
	if id != TALK:
		return
	if _bought.is_empty():
		if _said == HELLO and is_instance_valid(_who):
			_who.say_bark(session.player)
		return
	var item := _settle()
	await get_tree().process_frame             # o fim da conversa devolve o controle e a pose a Ventura
	if item.has("pausa"):
		_busy = true
		await session.pass_time(float(item.pausa))
		_busy = false
	elif item.has("le"):
		_hold("jornal", "read", float(item.segundos))
		DialogueManager.bark_as("Primeira página", headline())
	elif item.has("mao"):
		_hold(item.mao, "snack", float(item.segundos))


## Conversa cortada no meio: o que já foi pago está comprado.
func _on_stopped(id: String) -> void:
	if id == TALK and not _bought.is_empty():
		_settle()


## Fecha a conta: aviso na tela e carreira salva (numa missão, quem salva é ela). Devolve o que se comprou.
func _settle() -> Dictionary:
	var item := _bought
	_bought = {}
	EventBus.notify("%s: %s" % [item.nome, Util.money(-int(item.preco)) if item.preco > 0 else "por conta da casa"], "money")
	if not MissionManager.is_active():
		SaveSystem.save_game.call_deferred()
	return item


## A manchete do dia. A imprensa que gosta do grupamento, ou que desconfia dele, aparece na metade delas.
func headline() -> String:
	var press := int(GameState.reputation.get("imprensa", 0))
	var list := "sempre"
	if absi(press) >= NOTICED and randf() < 0.5:
		list = "bem" if press > 0 else "mal"
	return PoliceText.line("comercio/manchetes/" + list)


## O que se comprou vai na mão até acabar.
func _hold(kind: String, pose: String, seconds: float) -> void:
	_hand = kind
	_pose = pose
	_left = seconds
	session.player.rig.set_prop(kind, true)
	session.player.rig.pose = pose


## Correr, mirar, sacar a arma ou fazer outra coisa com o corpo acaba com o lanche na hora.
func _consume(delta: float) -> void:
	if _hand == "":
		return
	var player := session.player
	_left -= delta
	if _left > 0.0 and player.rig.pose == _pose and not player.sprinting and not player.aiming and not session.police.gunplay.drawn:
		return
	player.rig.set_prop(_hand, false)
	if player.rig.pose == _pose:
		player.rig.pose = "idle"
	_hand = ""
