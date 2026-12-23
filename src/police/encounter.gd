class_name Encounter
extends Node
## Uma abordagem, da ordem de parada ao desfecho.
##
##   ORDEM → a pessoa reage (PoliceReaction): para, hesita, reclama, congela, segue andando ou corre
##   PARADA → espera Ventura chegar perto e falar com ela; cansa de esperar e vai embora
##   CONVERSA → perguntar, pedir documento (a Central consulta), revistar, algemar ou liberar
##   FIM → liberada (volta à vida dela) ou algemada (Custody assume)
##
## A conversa é um diálogo ao vivo (DialogueManager.start_inline): as escolhas do "hub" são refeitas
## conforme o que já foi feito e o que apareceu. Revista e algemas são encenadas (poses e câmera),
## sem procedimento real.
##
## Um chamado (CallScene) participa pelo motivo que dá para a abordagem, person.reason:
##   opening, answer   primeira fala de Ventura e a resposta da pessoa (em vez das de costume)
##   why               por que correu, na voz dela, se fugiu antes da conversa
##   weak              dá para perguntar, mas não é motivo para revistar
##   scene             objeto com, se quiser:
##     encounter_choices(enc) -> Array[Dictionary]   escolhas a mais ({text, act})
##     encounter_act(enc, act) -> String             trata a escolha e devolve a próxima fala ("" = fim)
##     encounter_found(enc) -> Array                 o que fazer com o que a revista achou

signal finished(outcome: String)         # chave de abordagem.json/consequencias, ou "" (cancelada)
signal fled()                            # saiu correndo
signal custody_requested(justified: bool)

enum Phase { ORDERED, IGNORED, HELD, TALKING, OVER }

const DIALOGUE := "abordagem"
const BY_SCENE := "cena"                 # desfecho decidido pelo chamado: as consequências são dele
const LEAVE_RANGE := 17.0                # Ventura foi embora: a pessoa também vai...
const GUARD_RANGE := 90.0                # ... a não ser que o parceiro tenha ficado com ela
const PATIENCE := {"coopera": 24.0, "duvida": 7.0, "reclama": 15.0, "congela": 28.0}
## Expressão do rosto por reação (FaceRig). Mostra o que a pessoa sente, nunca se ela deve algo.
const FACES := {"coopera": "serio", "duvida": "surpresa", "reclama": "irritado", "congela": "medo", "ignora": "irritado", "foge": "medo"}
const SEARCH_TIME := 3.6
const CUFF_TIME := 3.0
const RESIST_AT := 0.9                   # segundo da cena da algema em que a pessoa resiste

var director: PoliceDirector
var npc: NPC
var person: PersonFile
var player: Player
var phase := Phase.ORDERED
var mood := "coopera"
var orders := 0
var can_flee := false
var forced_reaction := ""                # testes e cenas: reação garantida

# o que já aconteceu nesta abordagem
var asked := false
var checked := false
var searched := false
var found := false                       # algo irregular veio à tona
var seized := false
var cuffed := false
var polite := false

var _timer := 0.0
var _face_timer := 0.0
var _def: Dictionary = {}
var _lines: Dictionary = {}
var _outcome := ""
var _to_custody := false
var _staging := ""
var _stage_t := 0.0
var _will_resist := false                # vai resistir à algema (Struggle)


func begin(p_director: PoliceDirector, p_npc: NPC, p_person: PersonFile, firm: bool) -> void:
	_attach(p_director, p_npc, p_person)
	_give_order(firm)


func _attach(p_director: PoliceDirector, p_npc: NPC, p_person: PersonFile) -> void:
	name = "Abordagem"
	director = p_director
	npc = p_npc
	person = p_person
	player = director.player
	npc.take_over(self)
	if npc.rig.pose in ["film", "peek", "dance", "point"]:
		npc.rig.pose = "idle"
	DialogueManager.line_started.connect(_on_line)
	DialogueManager.choice_made.connect(_on_choice)
	DialogueManager.finished.connect(_on_dialogue_finished)


## Abordagem que já começa com a pessoa rendida (quem parou no fim de uma perseguição, um suspeito
## que largou a arma).
func begin_held(p_director: PoliceDirector, p_npc: NPC, p_person: PersonFile, p_mood: String) -> void:
	_attach(p_director, p_npc, p_person)
	orders = 1
	mood = p_mood
	_hold()
	if person.fled and mood != "congela":
		npc.rig.pose = "tired"


## Há motivo para revistar? Uma ligação vaga (reason.weak) justifica a conversa, não a revista.
func has_reason() -> bool:
	return not person.reason.is_empty() and not bool(person.reason.get("weak", false))


## Há base para conduzir: mandado, objeto encontrado ou flagrante de verdade.
func has_ground() -> bool:
	return found or bool(person.reason.get("guilty", false))


# ------------------------------------------------------------------ ordem e reação

func order_again() -> void:
	if phase == Phase.HELD and mood != "duvida":
		return
	if phase in [Phase.ORDERED, Phase.HELD, Phase.IGNORED]:
		_give_order(orders >= 1)


func _give_order(firm: bool) -> void:
	orders += 1
	phase = Phase.ORDERED
	var d := player.global_position.distance_to(npc.global_position)
	player.face_towards(npc.global_position)
	player.gesture("halt", 1.4)
	DialogueManager.bark("ventura", PoliceText.line("ordem/firme" if firm else "ordem/calma", person))
	_timer = 0.5 + clampf(d * 0.03, 0.0, 0.5)
	set_meta("firme", firm)


func context() -> Dictionary:
	var memory := GameState.person_memory(person.cid)
	return {
		"firme": bool(get_meta("firme", false)),
		"ordem": orders,
		"distancia": player.global_position.distance_to(npc.global_position),
		"apressado": npc.current_speed() > 1.7,
		"reputacao": int(GameState.reputation.get("comunidade", 0)),
		"vezes": int(memory.get("vezes", person.stops)),
		"gentil": bool(memory.get("gentil", person.last_polite)),
		"motivo": String(person.reason.get("kind", "")),
		"envolvido": bool(person.reason.get("guilty", false)),
		"fuga": can_flee and not npc.is_seated() and not person.behind_counter
			and player.global_position.distance_to(npc.global_position) > 3.0,
	}


func _react() -> void:
	var ctx := context()
	mood = forced_reaction if forced_reaction != "" else PoliceReaction.decide(person, ctx, randf())
	forced_reaction = ""
	npc.rig.look_target = player.head_position()
	npc.rig.mood = String(FACES.get(mood, ""))
	match mood:
		"foge":
			npc.comment(PoliceText.line("reacao/foge", person))
			phase = Phase.OVER
			fled.emit()
		"ignora":
			npc.comment(PoliceText.line("reacao/ignora", person))
			npc.walk_speed = maxf(npc.walk_speed, 1.75)
			phase = Phase.IGNORED
			_timer = 9.0
		_:
			var times := int(ctx.vezes)
			var path := "reacao/" + mood
			if times > 0 and orders == 1:
				path = "reacao/memoria_boa" if bool(ctx.gentil) and mood == "coopera" else "reacao/memoria"
			npc.comment(PoliceText.line(path, person))
			_hold()


func _hold() -> void:
	phase = Phase.HELD
	npc.hold(player.global_position)
	_timer = float(PATIENCE.get(mood, 20.0))
	match mood:
		"congela":
			if not npc.is_seated():
				npc.rig.pose = "hands_up"
		"reclama":
			if not npc.is_seated():
				npc.rig.pose = "arms_crossed"


# ------------------------------------------------------------------ interação

func npc_prompt(_n: NPC) -> String:
	if phase == Phase.HELD:
		return "Falar com %s" % _who()
	return ""


func npc_interacted(_n: NPC, _by: Node) -> void:
	if phase == Phase.HELD:
		talk()


func _who() -> String:
	if person.name_known:
		return person.first_name
	return "%s %s" % ["a" if person.gender == "f" else "o", person.label().to_lower()]


func _physics_process(delta: float) -> void:
	if npc == null or phase == Phase.OVER:
		return
	if not is_instance_valid(npc) or npc.busy_by != self:
		_finish("")
		return
	var d := player.global_position.distance_to(npc.global_position)
	match phase:
		Phase.ORDERED:
			_timer -= delta
			if _timer <= 0.0:
				_react()
		Phase.IGNORED:
			_timer -= delta
			if _timer <= 0.0 or d > 26.0:
				_finish("")
		Phase.HELD:
			_timer -= delta
			npc.rig.look_target = player.head_position()
			_face_timer -= delta
			if _face_timer <= 0.0 and not npc.is_seated():
				_face_timer = 0.4
				npc.face_point(player.global_position)
			if mood == "congela" and _timer < float(PATIENCE.congela) - 4.0 and npc.rig.pose == "hands_up":
				npc.rig.pose = "palms"
			# quem está sendo atendido não cansa enquanto Ventura vem chegando
			if d < 4.0 and mood != "duvida":
				_timer = maxf(_timer, 5.0)
			if d > GUARD_RANGE or (_timer <= 0.0 or d > LEAVE_RANGE) and not director.partner.covers(npc):
				npc.comment(PoliceText.line("reacao/cansou", person))
				_finish("abandono" if orders > 0 and mood != "duvida" else "")
		Phase.TALKING:
			if DialogueManager.active_id != DIALOGUE:
				_finish("")          # o diálogo foi interrompido por fora (missão, cinemática)
				return
			_step_stage(delta)


# ------------------------------------------------------------------ conversa

func talk() -> void:
	phase = Phase.TALKING
	npc.hold()
	if not npc.is_seated() and npc.rig.pose in ["hands_up", "palms", "tired"]:
		npc.rig.pose = "tired" if person.fled else "idle"
	_lines = {}
	_def = {
		"speakers": {"pessoa": {"name": person.label(), "color": "#C9CED6"}},
		"start": "abertura", "lines": _lines,
	}
	var kind := String(person.reason.get("kind", ""))
	_lines["abertura"] = {"speaker": "ventura", "next": "hub", "text": String(person.reason.opening) if person.reason.has("opening")
		else PoliceText.line("ventura/abertura/" + kind, person, {"motivo": String(person.reason.get("text", ""))})}
	if person.reason.has("answer"):
		asked = true
		_say("abertura", "ventura", String(_lines["abertura"].text), "explica")
		_say("explica", "pessoa", String(person.reason.answer), "hub")
	if person.fled:
		_ask_why_ran()
	_build_hub()
	player.face_towards(npc.global_position)
	director.set_level(0)
	DialogueManager.start_inline(DIALOGUE, _def, {"pessoa": npc, "ventura": player})


## Depois de uma perseguição: por que correu? Quem tem pendência conta (e a decisão vem logo); quem
## não tem estava com medo. Medo não é motivo para revista.
func _ask_why_ran() -> void:
	if person.broke_free:
		_say("abertura", "ventura", PoliceText.line("disputa/depois", person), "porque_correu", {"poses": {"pessoa": "tired"}})
		_say("porque_correu", "pessoa", PoliceText.line("disputa/explica", person), "hub", {"poses": {"pessoa": "tired"}})
		return
	_say("abertura", "ventura", String(person.reason.get("opening", PoliceText.line("ventura/abertura/fuga", person))), "porque_correu",
		{"poses": {"pessoa": "tired"}})
	if person.reason.has("why"):
		_say("porque_correu", "pessoa", String(person.reason.why), "hub", {"poses": {"pessoa": "tired"}})
		return
	if person.issue.is_empty():
		_say("porque_correu", "pessoa", PoliceText.line("resposta/fuga_inocente", person), "hub", {"poses": {"pessoa": "tired"}})
		return
	found = true
	_say("porque_correu", "pessoa", person.format(String(person.issue.get("fala", ""))), "decide", {"poses": {"pessoa": "tired"}})
	add_choices("decide", person.format("{Ele} ainda tá sem ar. %s. A decisão é sua." % _issue_text()), _found_choices())
	_lines["decide"]["poses"] = {"pessoa": "idle"}


## "No bolso, um celular..." ou "Há mandado em aberto..." (o que veio à tona, em uma frase).
func _issue_text() -> String:
	var t := String(person.issue.get("texto", ""))
	if String(person.issue.get("tipo", "")) == "objeto":
		return "%s, %s" % [String(person.issue.get("onde", "No bolso")), t]
	return t.left(1).to_upper() + t.substr(1)


## O que dá para fazer com o que veio à tona.
func _found_choices() -> Array:
	if String(person.issue.get("tipo", "")) == "mandado":
		return [
			{"text": "Cumprir o mandado: algemar e conduzir", "act": "conduzir"},
			{"text": "Fingir que não ouviu", "act": "vista_grossa"},
		]
	if _scene_has("encounter_found"):
		var list: Array = (person.reason.scene as Object).call("encounter_found", self)
		if not list.is_empty():
			return list
	return [
		{"text": "Apreender o aparelho e liberar", "act": "apreender"},
		{"text": "Algemar e conduzir", "act": "conduzir"},
		{"text": "Fazer vista grossa", "act": "vista_grossa"},
	]


## Refaz as escolhas conforme o que já foi feito.
func _build_hub() -> void:
	var choices: Array = []
	var no_reason := "" if has_reason() or found else "  (sem motivo)"
	if _scene_has("encounter_choices"):
		choices.append_array((person.reason.scene as Object).call("encounter_choices", self))
	if not asked and choices.is_empty():         # a pergunta do chamado vem antes desta
		choices.append({"text": "Perguntar de onde vem e pra onde vai", "act": "vir"})
	if not checked:
		choices.append({"text": "Pedir um documento", "act": "documento"})
	if not searched and not person.behind_counter:
		choices.append({"text": "Mandar pôr as mãos na cabeça e revistar" + no_reason, "act": "revistar"})
	if choices.size() < DialogueBox.MAX_CHOICES - 1 and not person.behind_counter:
		choices.append({"text": "Algemar e conduzir" + ("" if has_ground() else "  (sem motivo)"), "act": "conduzir"})
	choices.append({"text": "Liberar", "act": "liberar"})
	for c: Dictionary in choices:
		c["next"] = "resposta"
	var g := "revista" if searched else mood
	_lines["hub"] = {"speaker": "", "text": PoliceText.line("gestos/" + (g if PoliceText.node("gestos/" + g) != null else "coopera"), person),
		"choices": choices}
	if person.fled:
		_lines["hub"]["poses"] = {"pessoa": "idle"}


func _scene_has(method: String) -> bool:
	var scene: Variant = person.reason.get("scene")
	return is_instance_valid(scene) and (scene as Object).has_method(method)


func _say(id: String, speaker: String, text: String, next: String, extra: Dictionary = {}) -> void:
	var l := {"speaker": speaker, "text": text, "next": next}
	l.merge(extra, true)
	_lines[id] = l


func _on_choice(dialogue_id: String, c: Dictionary) -> void:
	if dialogue_id != DIALOGUE or phase != Phase.TALKING:
		return
	var act := String(c.get("act", ""))
	match act:
		"vir":
			asked = true
			var path := "resposta/vir"
			if mood == "congela" or person.fear > 0.8:
				path = "resposta/vir_medo"
			elif person.standing != "":
				path = "resposta/vir_parado"
			_say("resposta", "ventura", PoliceText.line("ventura/vir", person), "r2")
			_say("r2", "pessoa", PoliceText.line(path, person), "hub")
		"documento":
			_ask_document()
		"revistar":
			_start_search()
		"conduzir":
			_start_cuffs()
		"liberar":
			_ask_release()
		"liberar_gentil":
			polite = true
			var why := "ventura/liberar_gentil_motivo" if searched and has_reason() and not found else "ventura/liberar_gentil"
			var back := "resposta/liberado_gentil_revistado" if searched else "resposta/liberado_gentil"
			if person.fled and not searched:
				why = "ventura/liberar_gentil_fuga"
				back = "resposta/liberado_gentil_fuga"
			_say("resposta", "ventura", PoliceText.line(why, person), "r2")
			_say("r2", "pessoa", PoliceText.line(back, person), "end")
			_outcome = release_outcome()
		"liberar_seco":
			polite = false
			_say("resposta", "ventura", PoliceText.line("ventura/liberar_seco", person), "r2")
			_say("r2", "pessoa", PoliceText.line("resposta/liberado_seco", person), "end")
			_outcome = release_outcome()
		"apreender":
			seized = true
			polite = true
			_say("resposta", "ventura", PoliceText.line("ventura/apreender", person), "r2")
			_say("r2", "pessoa", PoliceText.line("resposta/apreendido", person), "end")
			_outcome = "apreensao"
		"vista_grossa":
			_say("resposta", "ventura", PoliceText.line("ventura/vista_grossa", person), "r2")
			_say("r2", "pessoa", PoliceText.line("resposta/vista_grossa", person), "end")
			_outcome = "pendencia_ignorada"
		"voltar":
			_lines["resposta"] = _lines["hub"]
		_:
			var next := String((person.reason.scene as Object).call("encounter_act", self, act)) if _scene_has("encounter_act") else ""
			c["next"] = next if next != "" else "end"
	_build_hub()


## Fala montada por uma cena (encounter_act): acrescenta ao grafo em andamento.
func add_line(id: String, speaker: String, text: String, next: String, extra: Dictionary = {}) -> void:
	_say(id, speaker, text, next, extra)


## Escolhas montadas por uma cena, tratadas como as do "hub".
func add_choices(id: String, text: String, choices: Array) -> void:
	for c: Dictionary in choices:
		c["next"] = "resposta"
	_lines[id] = {"speaker": "", "text": text, "choices": choices}


## Uma cena decidiu o desfecho (ex.: devolveu o que levou e foi liberado).
func set_outcome(outcome: String) -> void:
	_outcome = outcome


func release_outcome() -> String:
	if found:
		return "pendencia_ignorada"
	if searched:
		if has_reason():
			return "revista_motivo_gentil" if polite else "revista_motivo_seca"
		return "revista_gentil" if polite else "revista_seca"
	if person.fled:
		return "fuga_conversa_gentil" if polite else "fuga_conversa_seca"
	if has_reason():
		return "conversa_motivo"
	return "conversa_gentil" if polite else "conversa_seca"


func _ask_release() -> void:
	_lines["resposta"] = {"speaker": "", "text": "Como você encerra a conversa?", "choices": [
		{"text": _kind_goodbye(), "act": "liberar_gentil", "next": "resposta"},
		{"text": "“Tá liberad%s. Pode ir.”" % ("a" if person.gender == "f" else "o"), "act": "liberar_seco", "next": "resposta"},
		{"text": "Ainda não terminei", "act": "voltar", "next": "resposta"},
	]}


func _kind_goodbye() -> String:
	if person.fled and not searched:
		return "Dizer que entende o medo e desejar bom dia"
	return "Explicar o motivo e agradecer" if has_reason() else "Pedir desculpa pelo incômodo e agradecer"


func _ask_document() -> void:
	checked = true
	_say("resposta", "ventura", PoliceText.line("ventura/documento", person), "r2")
	_say("r2", "pessoa", PoliceText.line("resposta/documento", person), "r3", {"sfx": "papel"})
	_say("r3", "ventura", PoliceText.line("ventura/consulta", person), "r4", {"poses": {"ventura": "radio"}, "sfx": "radio_chiado"})
	person.name_known = true
	(_def.speakers as Dictionary)["pessoa"] = {"name": person.first_name, "color": "#C9CED6"}
	if String(person.issue.get("tipo", "")) == "mandado":
		found = true
		_say("r4", "central", PoliceText.line("central/mandado", person), "r5", {"sfx": "radio_chiado"})
		_say("r5", "pessoa", person.format(String(person.issue.fala)), "r6", {"poses": {"ventura": "idle"}})
		add_choices("r6", person.format("{Ele} olha pro chão. A decisão é sua."), _found_choices())
	else:
		_say("r4", "central", PoliceText.line("central/limpo", person), "hub", {"sfx": "radio_chiado"})


func _start_search() -> void:
	searched = true
	director.set_level(1)
	npc.stand_up()
	_say("resposta", "ventura", PoliceText.line("ventura/revistar/" + ("motivo" if has_reason() or found else ""), person), "r2")
	var before := "resposta/revista/" + (mood if PoliceText.node("resposta/revista/" + mood) != null else "coopera")
	_say("r2", "pessoa", PoliceText.line(before, person), "r3", {"stage": "maos"})
	_say("r3", "", "", "r4", {"hold": SEARCH_TIME, "shot": "wide", "stage": "revista"})
	if String(person.issue.get("tipo", "")) == "objeto":
		found = true
		_say("r4", "", _issue_text() + ".", "r5", {"stage": "fim", "shot": "wide", "sfx": "ui_evidencia"})
		_say("r5", "pessoa", person.format(String(person.issue.fala)), "r6")
		add_choices("r6", person.format("{Ele} espera pra ver o que você vai fazer."), _found_choices())
	else:
		var calm := has_reason() or mood == "coopera"
		_say("r4", "pessoa", PoliceText.line("resposta/revista_nada_calmo" if calm else "resposta/revista_nada", person), "hub",
			{"stage": "fim"})


func _start_cuffs() -> void:
	director.set_level(2)
	npc.stand_up()
	var just := has_ground()
	_say("resposta", "ventura", PoliceText.line("ventura/algemar/" + ("motivo" if just else ""), person,
		{"motivo_conducao": ground_text()}), "r2")
	_say("r2", "pessoa", PoliceText.line("resposta/conduzir_justo" if just else "resposta/conduzir_abuso", person), "r3")
	_will_resist = Struggle.resists(person, just, mood, director.partner.covers(npc))
	# numa disputa, quem decide quando a cena acaba é ela
	_say("r3", "", "", "end", {"hold": 600.0 if _will_resist else CUFF_TIME, "shot": "wide", "stage": "algemas"})
	_to_custody = true


## "Há mandado em aberto...", "Você estava com um celular furtado..." — motivo da condução em uma frase.
func ground_text() -> String:
	var t := String(person.reason.get("ground", ""))
	if t == "" and not person.issue.is_empty():
		t = String(person.issue.get("titulo", ""))
	return t if t != "" else "Precisamos conversar melhor lá"


# ------------------------------------------------------------------ encenação

func _on_line(line: Dictionary) -> void:
	if DialogueManager.active_id != DIALOGUE or phase != Phase.TALKING:
		return
	var stage := String(line.get("stage", ""))
	if stage == "":
		return
	_staging = stage
	_stage_t = 0.0
	match stage:
		"maos":
			npc.rig.pose = "hands_head"
		"revista", "algemas":
			# de costas para Ventura, que se aproxima por trás
			var dir := player.global_position - npc.global_position
			dir.y = 0.0
			dir = dir.normalized() if dir.length() > 0.05 else npc.global_transform.basis.z
			npc.rig.look_target = null
			npc.face_point(npc.global_position - dir * 2.0)
			npc.rig.pose = "hands_head" if stage == "revista" else "idle"
			player.glide_to(npc.global_position + dir * 0.68)
			player.face_towards(npc.global_position)
		"fim":
			_staging = ""
			player.rig.pose = "idle"
			npc.rig.pose = "idle"
			npc.face_point(player.global_position)


## Quem resistiu foi contido (a cena segue) ou se soltou (e corre, se houver para onde).
func _on_struggle(held: bool) -> void:
	if phase != Phase.TALKING:
		return
	if held:
		npc.rig.pose = "cuffed"
		return
	_to_custody = false
	DialogueManager.stop()
	player.glide_to(null)
	if not director.can_chase(npc):
		_finish("resistencia")      # sem ter para onde correr, só abre distância
		return
	if has_ground():
		# o motivo da prisão continua valendo quando Ventura alcançar a pessoa
		var why := ground_text()
		person.reason = person.reason.duplicate()
		person.reason.merge({"kind": "fuga", "ground": why})
		person.reason["guilty"] = true
	phase = Phase.OVER
	fled.emit()


func _step_stage(delta: float) -> void:
	if _will_resist and _staging == "algemas" and _stage_t >= RESIST_AT:
		_will_resist = false
		director.start_struggle(npc, person).ended.connect(_on_struggle)
		return
	if director.struggle != null:
		player.face_towards(npc.global_position)
		return
	if _staging in ["revista", "algemas"]:
		var before := _stage_t
		_stage_t += delta
		player.face_towards(npc.global_position)
		if _staging == "revista":
			if before < 0.7 and _stage_t >= 0.7:
				player.rig.pose = "search"
				AudioManager.play_sfx_3d("roupa", npc.global_position, -6.0)
			if before < 2.1 and _stage_t >= 2.1:
				AudioManager.play_sfx_3d("roupa", npc.global_position, -7.0, 1.15)
		else:
			if before < 0.6 and _stage_t >= 0.6:
				npc.rig.pose = "cuffed"
				player.rig.pose = "cuffing"
			if before < 1.5 and _stage_t >= 1.5:
				AudioManager.play_sfx_3d("algema", npc.global_position, 0.0)
				cuffed = true
			if before < 2.5 and _stage_t >= 2.5:
				player.rig.pose = "idle"
			if _stage_t >= CUFF_TIME:
				DialogueManager.end_hold()       # só faz diferença depois de uma disputa
		return
	if _staging == "maos":
		return
	# conversa comum: olha para quem fala com ela
	npc.rig.look_target = player.head_position()
	_face_timer -= delta
	if _face_timer <= 0.0 and not npc.is_seated():
		_face_timer = 0.5
		npc.face_point(player.global_position)


func _on_dialogue_finished(id: String) -> void:
	if id != DIALOGUE or phase != Phase.TALKING:
		return
	player.glide_to(null)
	if _to_custody:
		phase = Phase.OVER
		npc.rig.pose = "cuffed"
		custody_requested.emit(has_ground())
		return
	_finish(_outcome if _outcome != "" else release_outcome())


## Encerra. `outcome` vazio: nada a registrar (não chegou a acontecer uma abordagem).
func _finish(outcome: String) -> void:
	if phase == Phase.OVER:
		return
	phase = Phase.OVER
	if is_instance_valid(npc) and npc.busy_by == self:
		npc.hand_back()
	finished.emit(outcome)


## Interrompe sem consequências (teletransporte, cinemática, fim da partida).
func cancel() -> void:
	if phase == Phase.TALKING and DialogueManager.active_id == DIALOGUE:
		DialogueManager.stop()
	player.glide_to(null)
	_finish("")


func _exit_tree() -> void:
	for pair: Array in [[DialogueManager.line_started, _on_line], [DialogueManager.choice_made, _on_choice],
			[DialogueManager.finished, _on_dialogue_finished]]:
		var s: Signal = pair[0]
		if s.is_connected(pair[1]):
			s.disconnect(pair[1])
