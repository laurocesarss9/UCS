class_name Parley
extends Node
## A conversa de um impasse. Quem está armado tem um temperamento (medo, orgulho ou cabeça fria) que
## aparece nos gestos, e cada jeito de falar funciona de um jeito com cada um: a graça é olhar a
## pessoa antes de escolher. Cada fala mexe em quanto ela cede e em quanto a tensão sobe; repetir o
## mesmo argumento quase não adianta. Textos e números em confronto.json/impasse.

signal finished(how: String)       # "cedeu", "explodiu" ou "parou" (Ventura parou de falar)

const DIALOGUE := "impasse"
const SHOWN := 4                   # jeitos oferecidos por vez

var fight: Confrontation
var foe: Opponent
var temper := "calmo"
var will := 1.0                    # quanto ainda falta para largar a arma
var rounds := 0
var used: Array[String] = []

var _ways: Dictionary = {}
var _lines: Dictionary = {}
var _how := ""
var _rng := RandomNumberGenerator.new()


func setup(p_fight: Confrontation, p_foe: Opponent) -> void:
	name = "Conversa"
	fight = p_fight
	foe = p_foe
	temper = temper_of(foe.person)
	will = clampf(0.55 + foe.nerve * 0.5, 0.45, 1.0)
	_rng.randomize()
	DialogueManager.choice_made.connect(_on_choice)
	DialogueManager.finished.connect(_on_finished)
	DialogueManager.stopped.connect(_on_stopped)


## Quem falava saiu de cena: a conversa segue com outra pessoa, que ouviu tudo.
func turn_to(p_foe: Opponent) -> void:
	foe = p_foe
	temper = temper_of(foe.person)
	will = minf(clampf(0.55 + foe.nerve * 0.5, 0.45, 1.0), will + 0.2)


static func temper_of(p: PersonFile) -> String:
	if p.pride > 0.58 and p.pride >= p.fear:
		return "orgulho"
	return "medo" if p.fear > 0.5 else "calmo"


## Jeitos de falar desta conversa: os de sempre e os que só esta história tem (spec.ways).
func ways() -> Dictionary:
	if _ways.is_empty():
		_ways = (PoliceText.node("confronto/impasse/jeitos") as Dictionary).duplicate()
		_ways.merge(fight.extra_ways, true)
	return _ways


## Os jeitos desta história mudaram (Confrontation.set_way): a lista é refeita na próxima vez.
func forget_ways() -> void:
	_ways = {}


func is_talking() -> bool:
	return DialogueManager.active_id == DIALOGUE


func talk() -> void:
	_how = "parou"
	_lines = {}
	var first := rounds == 0
	_lines["abertura"] = {"speaker": "ventura", "text": _text("abertura"), "next": "hub"}
	_build_hub()
	DialogueManager.start_inline(DIALOGUE, {
		"speakers": {"pessoa": {"name": foe.person.label(), "color": "#F29D9D"}},
		"start": "abertura" if first else "hub", "lines": _lines,
	}, {"pessoa": foe.npc, "ventura": fight.player})


func _text(path: String) -> String:
	return PoliceText.line("confronto/impasse/" + path, foe.person)


## Escolhas da vez: sempre há uma boa entre elas, no meio de outras que podem não ser.
func options() -> Array[String]:
	var all := ways()
	var ids: Array[String] = []
	var out: Array[String] = []
	for k: String in all:
		if bool((all[k] as Dictionary).get("so_armado", false)) and not fight.gunplay.drawn:
			continue
		if fight.extra_ways.has(k):
			# o que Ventura descobriu sobre esta pessoa está sempre à mão
			if not k in used and String((all[k] as Dictionary).get("com", foe.key)) == foe.key:
				out.append(k)
			continue
		ids.append(k)
	ids.sort_custom(func(a: String, b: String) -> bool: return _gain(a) > _gain(b))
	out.append(ids[0])
	var rest := ids.slice(1)
	for i in range(rest.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var t: String = rest[i]
		rest[i] = rest[j]
		rest[j] = t
	for k: String in rest:
		if out.size() < SHOWN:
			out.append(k)
	for i in range(out.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var t := out[i]
		out[i] = out[j]
		out[j] = t
	return out


## Quanto este jeito convence agora (repetido, quase nada).
func _gain(way: String) -> float:
	var e: Array = ways()[way].efeito[temper]
	return float(e[0]) * (0.3 if way in used else 1.0)


func _build_hub() -> void:
	var choices: Array = []
	for k in options():
		choices.append({"text": String(ways()[k].escolha), "act": k, "next": "resposta"})
	choices.append({"text": "Parar de falar", "act": "parar", "next": "end"})
	_lines["hub"] = {"speaker": "", "text": _text("sinais/" + temper), "choices": choices}


func _on_choice(id: String, c: Dictionary) -> void:
	if id != DIALOGUE:
		return
	var way := String(c.get("act", ""))
	if way == "parar":
		return
	var used_way: Dictionary = ways()[way]      # quem ouve o sinal pode tirar o jeito da lista
	apply(way)
	fight.argued.emit(way)
	var speech: Array = used_way.fala
	_lines["resposta"] = {"speaker": "ventura", "text": foe.person.format(String(speech[_rng.randi() % speech.size()])), "next": "r2"}
	if way == "baixar":
		_lines["resposta"]["poses"] = {"ventura": "palms"}
	var back := "resiste/" + temper
	if _how == "cedeu":
		back = "aceita/" + temper
	elif _how == "explodiu":
		back = "explode"
	elif _last_gain > 0.23:
		back = "cede/" + temper
	elif _last_gain < 0.03:
		back = "piora/" + temper
	# um jeito que só esta história tem pode ter resposta própria
	var answer: Array = used_way.get("resposta", [])
	_lines["r2"] = {"speaker": "pessoa", "text": _text(back) if answer.is_empty() else String(answer[_rng.randi() % answer.size()]),
		"next": "hub" if _how == "parou" else "end"}
	_build_hub()


var _last_gain := 0.0

## Efeito de uma fala (também usado pelos testes): atualiza a vontade e a tensão.
func apply(way: String) -> void:
	rounds += 1
	var e: Array = ways()[way].efeito[temper]
	var rep := 1.0 + clampf(float(GameState.reputation.get("comunidade", 0)) / 100.0, -1.0, 1.0) * 0.25
	_last_gain = _gain(way) * (rep if float(e[0]) > 0.0 else 1.0)
	will -= _last_gain
	fight.tension = clampf(fight.tension + float(e[1]) + (0.07 if way in used else 0.0), 0.0, 1.0)
	if not way in used:
		used.append(way)
	if String(ways()[way].get("marca", "")) == "mentiu":
		fight.lied = true
	if ways()[way].has("flag"):
		GameState.set_flag(String(ways()[way].flag))      # uma promessa que a história cobra depois
	if way == "baixar":
		fight.gunplay.holster()
	if will <= 0.02:
		_how = "cedeu"
	elif fight.tension >= 1.0:
		_how = "explodiu"


func _on_finished(id: String) -> void:
	if id == DIALOGUE:
		finished.emit(_how)


func _on_stopped(id: String) -> void:
	if id == DIALOGUE:
		finished.emit("parou")


func _exit_tree() -> void:
	DialogueManager.choice_made.disconnect(_on_choice)
	DialogueManager.finished.disconnect(_on_finished)
	DialogueManager.stopped.disconnect(_on_stopped)
