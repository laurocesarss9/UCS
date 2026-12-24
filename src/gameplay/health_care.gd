class_name HealthCare
extends Node
## Onde se cuida de quem se machucou: a UPA e o Hospital do Porto. Quem está na porta atende Ventura e também a pessoa sob
## custódia que se feriu na viatura: levá-la ali antes da delegacia é uma escolha, e contar o que houve é outra. Ventura
## caído acorda no lugar mais perto. Os lugares vêm dos pontos do mapa com "care": {to, at, yaw, npc}.

const TALK := "emergencia"
const NOTE := "postos/socorreu_detido"  # o que fica na custódia (postos.json/consequencias)
const RANGE := 5.5                     # a pessoa sob custódia está junto de quem atende (m)
const HURT := 0.96                     # abaixo desta fração da saúde, Ventura tem o que tratar
const HOURS := 0.4                     # quanto o relógio anda num atendimento (h)
const DARK := 0.5
const REST := 0.9
const LOOK := 0.2

var session: GameSession
var places: Array[Dictionary] = []     # {id, name, to, at, yaw, npc}
var served := 0                        # quantos atendimentos já houve (testes)

var _look := 0.0
var _case: Custody                     # de quem se cuida (null: do próprio Ventura)
var _who: NPC
var _busy := false


func setup(s: GameSession) -> void:
	name = "Saude"
	session = s
	for poi in s.world.layout.pois:
		if poi.has("care"):
			var c: Dictionary = poi.care
			places.append({"id": poi.id, "name": poi.name, "to": c.to, "at": s.world.layout.on_ground(Util.vec2(c.at)), "yaw": deg_to_rad(float(c.yaw)), "npc": c.npc})
	DialogueManager.choice_made.connect(_on_choice)
	DialogueManager.finished.connect(_on_talked)


## O lugar de atendimento mais perto de `p`.
func nearest(p: Vector3) -> Dictionary:
	var best := {}
	var best_d := INF
	for place in places:
		var d := p.distance_to(place.at)
		if d < best_d:
			best_d = d
			best = place
	return best


## Para onde a ambulância leva quem está em `p`, e a quantos metros fica: {para: "pra UPA", gap}.
static func way_to(layout: CityLayout, p: Vector3) -> Dictionary:
	var best := {"para": "", "gap": INF}
	for poi in layout.pois:
		if poi.has("care"):
			var gap := Util.vec2(poi.care.at).distance_to(Vector2(p.x, p.z))
			if gap < float(best.gap):
				best = {"para": poi.care.para, "gap": gap}
	return best


func is_busy() -> bool:
	return _busy


# ------------------------------------------------------------------ quem atende

func _physics_process(delta: float) -> void:
	_look -= delta
	if _look > 0.0:
		return
	_look = LOOK
	for place in places:
		var n := WorldRegistry.get_entity(place.npc) as NPC
		if n != null:
			n.scene = self if _patient(n) != "" else null


## De quem `n` pode cuidar agora: "detido", "ventura" ou "" (ninguém).
func _patient(n: NPC) -> String:
	var player := session.player
	if _busy or not session.playing or player.ride != null or player.urgent or player.downed or n.global_position.distance_to(player.global_position) > 12.0:
		return ""
	var c := session.police.custody
	if c != null and c.hurt and c.ride.step == CustodyRide.Step.ON_FOOT and c.npc.global_position.distance_to(n.global_position) < RANGE:
		return "detido"
	return "ventura" if player.health < Player.MAX_HEALTH * HURT else ""


func npc_prompt(n: NPC) -> String:
	if DialogueManager.is_active():
		return ""
	match _patient(n):
		"detido":
			return "Pedir atendimento para %s" % session.police.custody.person.first_name
		"ventura":
			return "Pedir atendimento"
	return ""


func npc_interacted(n: NPC, _by: Node) -> void:
	if npc_prompt(n) == "":
		return
	_who = n
	session.player.face_towards(n.global_position)
	if _patient(n) == "detido":
		_ask_about(session.police.custody)
	else:
		_case = null
		_talk({"a": _line("ventura_chega", "b"), "b": _line("ventura_fala", "end", "ventura")}, {})


func _ask_about(c: Custody) -> void:
	_case = c
	c.on_desk(true)
	c.npc.face_point(_who.global_position)
	var ask := _line("pergunta", "end")
	ask["choices"] = [{"text": "“Bati a viatura com %s dentro. Foi culpa minha.”" % c.person.words().ele, "act": "ferida_assumiu", "next": "assumiu"},
		{"text": "“Já estava assim quando eu cheguei.”", "act": "ferida_escondeu", "next": "desmente"}]
	_talk({"a": ask, "assumiu": _line("assumiu", "end"), "desmente": _line("desmente", "escondeu", "pessoa"), "escondeu": _line("escondeu", "end")},
		{"pessoa": c.npc})


func _talk(lines: Dictionary, more: Dictionary) -> void:
	var parts := {_who.character_key: _who, "ventura": session.player}
	parts.merge(more)
	DialogueManager.start_inline(TALK, {"speakers": {"pessoa": {"name": _case.person.first_name if _case != null else "", "color": "#C9CED6"}},
		"start": "a", "lines": lines}, parts)


func _line(key: String, next: String, who: String = "") -> Dictionary:
	return {"speaker": who if who != "" else _who.character_key, "text": PoliceText.line("postos/emergencia/" + key, _case.person if _case != null else null), "next": next}


func _on_choice(id: String, c: Dictionary) -> void:
	if id == TALK and is_instance_valid(_case):
		_case.note(String(c.act))


## A conversa acabou: a tela escurece, o tempo passa e a pessoa volta cuidada.
func _on_talked(id: String) -> void:
	if id != TALK or _busy:
		return
	_busy = true
	var player := session.player
	var c := _case
	EventBus.fade_requested.emit(true, DARK)
	await get_tree().process_frame
	await get_tree().process_frame         # o fim da conversa devolve o controle: só depois ele fica parado
	player.set_control(false)
	await get_tree().create_timer(DARK + REST).timeout
	if session.playing and player.health > 0.0:
		var clock := session.world.time_of_day
		clock.set_hour(fposmod(clock.hour + HOURS, 24.0))
		served += 1
		if c == null:
			player.heal()
		elif is_instance_valid(c) and session.police.custody == c:
			c.treated()
		player.set_control(not DialogueManager.is_active() and not session.cinematics.is_playing())
	EventBus.fade_requested.emit(false, DARK * 1.6)
	_busy = false
	_goodbye(c)


func _goodbye(c: Custody) -> void:
	if not is_instance_valid(_who) or not session.playing:
		return
	_who.comment(PoliceText.line("postos/emergencia/" + ("ventura_pronto" if c == null else "pronto")), _who.display_name)
	await get_tree().create_timer(4.2).timeout
	if c != null and is_instance_valid(c) and session.police.custody == c and not DialogueManager.is_active():
		c.npc.comment(PoliceText.line("postos/emergencia/pessoa", c.person), c.person.first_name)
