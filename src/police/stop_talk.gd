class_name StopTalk
extends RefCounted
## A conversa com quem foi mandado encostar (TrafficStop): o que se pergunta, o que a pessoa responde e o que fica
## decidido. Pela janela, é um diálogo próprio; na calçada, a conversa é de uma abordagem comum (Encounter) e daqui saem
## só as escolhas que dizem respeito ao carro.

const ID := "parada"

var stop: TrafficStop
var file: CarFile
var person: PersonFile
var habit := Motorist.Habit.NONE          # o que Ventura o viu fazer
var explained := false
var papers := false                       # já viu os documentos
var asked_where := false
var asked_theft := false                  # já perguntou da queixa de furto e a Central conferiu
var outcome := ""                         # decidido: chave de transito.json/consequencias
var steps_out := false                    # ou a pessoa desce, e a conversa continua na calçada

var _offered := false
var _lines := {}
var _def := {}


func _init(p_stop: TrafficStop) -> void:
	stop = p_stop
	file = stop.file
	person = stop.person
	habit = stop.habit


func start(before: Dictionary) -> void:
	var how := "calma"
	if not before.is_empty():
		how = "memoria_boa" if bool(before.gentil) else "memoria"
	elif person.fear > 0.66:
		how = "medo"
	elif person.pride > 0.66:
		how = "orgulho"
	_lines = {}
	_def = {"start": "start", "speakers": {"pessoa": {"name": person.label(), "color": "#C9CED6"}}, "lines": _lines}
	_say("start", "ventura", _line("ventura/" + ("abertura_queixa" if _suspects() else "abertura")), "r1")
	_say("r1", "pessoa", _line("chegada/" + how), "hub")
	_build_hub()
	DialogueManager.start_inline(ID, _def, {"pessoa": stop.npc, "ventura": stop.player})


# ------------------------------------------------------------------ o que se sabe

## O que há para multar, em poucas palavras ("": nada).
func faults() -> String:
	var list: Array = []
	if habit != Motorist.Habit.NONE:
		list.append(CarFile.habit_text(habit, "nota"))
	if papers or stop.checked:
		list.append_array(file.missing(papers))
	return PersonFile.join_list(list) if not list.is_empty() else ""


## A Central falou em queixa de furto e ninguém perguntou dela ainda.
func _suspects() -> bool:
	return stop.checked and file.complaint != "" and not asked_theft


## O carro é mesmo furtado, conferido com a Central.
func is_stolen() -> bool:
	return asked_theft and file.complaint in ["comprou", "furto"]


## Por que o carro não pode seguir ("": pode).
func why_keep() -> String:
	if is_stolen():
		return "consta como furtado"
	return PersonFile.join_list(file.missing(true).filter(func(s: String) -> bool: return s != "sem a habilitação")) \
		if papers and file.is_unfit() else ""


# ------------------------------------------------------------------ escolhas

func _build_hub() -> void:
	var list: Array = []
	if _suspects():
		list.append({"text": "Perguntar da queixa de furto", "act": "queixa"})
	if not explained:
		list.append({"text": "Dizer que é só uma verificação" if habit == Motorist.Habit.NONE
			else "Explicar por que parou: " + CarFile.habit_text(habit, "nota"), "act": "motivo"})
	if not papers:
		list.append({"text": "Pedir os documentos", "act": "documentos"})
	if not asked_where and list.size() < 3:
		list.append({"text": "Perguntar de onde vem e pra onde vai", "act": "destino"})
	list.append({"text": "Pedir que desça do carro" + ("" if _suspects() or is_stolen() else "  (sem motivo)"), "act": "descer"})
	list.append({"text": "Encerrar a parada", "act": "encerrar"})
	_lines["hub"] = {"speaker": "", "text": _line("gestos"), "choices": _answered(list), "poses": {"ventura": "window"}}


func _build_ending() -> void:
	var known := faults()
	var list: Array = []
	if known != "":
		list.append({"text": "Orientar e liberar", "act": "orientar"})
	list.append({"text": "Multar" + (": " + known if known != "" else "  (sem motivo)"), "act": "multar"})
	if why_keep() != "":
		list.append({"text": "Reter o carro: " + why_keep(), "act": "reter"})
	list.append({"text": "Deixar passar, sem dizer nada" if known != "" else "Agradecer e liberar", "act": "liberar"})
	if list.size() < DialogueBox.MAX_CHOICES:
		list.append({"text": "Ainda não terminei", "act": "voltar"})
	_lines["resposta"] = {"speaker": "", "text": "Como termina esta parada?", "choices": _answered(list)}


static func _answered(list: Array) -> Array:
	for c: Dictionary in list:
		c["next"] = "resposta"
	return list


## Trata uma escolha da conversa pela janela.
func on_choice(c: Dictionary) -> void:
	match String(c.get("act", "")):
		"motivo":
			explained = true
			if habit == Motorist.Habit.NONE:
				_two("ventura/rotina", "resposta/rotina", "hub")
			else:
				var by := "costumes/%s/" % CarFile.HABITS[habit]
				_two(by + "motivo", by + _temper(), "hub")
		"documentos":
			papers = true
			person.name_known = true
			(_def.speakers as Dictionary)["pessoa"] = {"name": person.first_name, "color": "#C9CED6"}
			_two("ventura/documentos", _papers_line(), "hub", {"sfx": "papel", "stage": "papeis"})
		"destino":
			asked_where = true
			_two("ventura/destino", "resposta/destino", "hub")
		"queixa":
			_ask_theft(_say, "window")
			_lines["resposta"] = _lines["queixa"]
		"descer":
			steps_out = true
			_two("ventura/descer", "resposta/descer", "end")
		"encerrar":
			_build_ending()
		"voltar":
			_build_hub()
			_lines["resposta"] = _lines["hub"]
		var last:
			_conclude(last)
	_build_hub()


func _conclude(act: String) -> void:
	var known := faults()
	match act:
		"orientar":
			outcome = "orientou"
			var by := "costumes/%s/orientar" % CarFile.HABITS[habit] if habit != Motorist.Habit.NONE else "ventura/orientar_papeis"
			_two(by, "resposta/orientado", "end", {"moods": {"pessoa": "alivio"}})
		"multar":
			if known == "":
				outcome = "multou_sem_motivo"
				_two("ventura/multar_sem_motivo", "resposta/multado_sem_motivo", "end", {"moods": {"pessoa": "irritado"}})
			elif file.offers and not _offered:
				_offered = true
				_say("resposta", "ventura", _line("ventura/multar"), "oferta", {"sfx": "papel"})
				_say("oferta", "pessoa", _line("resposta/oferta"), "dinheiro")
				_lines["dinheiro"] = {"speaker": "", "text": person.format("{Ele} põe a mão no console e espera."), "choices": _answered([
					{"text": "Recusar o dinheiro e multar", "act": "recusar"},
					{"text": "Registrar a oferta junto com a multa", "act": "registrar"},
					{"text": "Aceitar o dinheiro", "act": "aceitar"},
				])}
			else:
				outcome = "multou"
				_two("ventura/multar", "resposta/" + ("multado_bravo" if person.pride > 0.55 else "multado"), "end", {"sfx": "papel"})
		"recusar", "registrar", "aceitar":
			outcome = {"recusar": "suborno_recusou", "registrar": "suborno_registrou", "aceitar": "suborno_aceitou"}[act]
			_two("ventura/" + act, "resposta/" + {"recusar": "recusado", "registrar": "registrado", "aceitar": "aceito"}[act], "end")
		"reter":
			outcome = "reteve_furto" if is_stolen() else "reteve"
			_two("ventura/reter", _kept_line(), "end", {"moods": {"pessoa": "triste"}})
		"liberar":
			outcome = "liberou" if known == "" else "deixou_passar"
			_two("ventura/" + ("liberar" if known == "" else "deixar_passar"), "resposta/" + ("liberado" if known == "" else "deixou_passar"), "end")


func _papers_line() -> String:
	if file.late and file.licence == "em_dia":
		return "resposta/licenciamento"
	if file.licence != "em_dia":
		return "resposta/" + file.licence
	return "resposta/" + {"proprio": "em_dia", "patrao": "do_patrao", "familia": "da_familia"}[file.owner]


## Como a pessoa recebe a bronca: admite, dá uma desculpa ou nega.
func _temper() -> String:
	return "nega" if person.pride > 0.66 else ("admite" if person.calm > 0.5 else "desculpa")


func _kept_line() -> String:
	return "resposta/retido" + ("_" + file.complaint if is_stolen() else "")


## A queixa de furto: a história da pessoa e o que a Central apura. `say` acrescenta uma fala ao diálogo em andamento;
## `pose`: a de Ventura, depois de guardar o rádio.
func _ask_theft(say: Callable, pose: String) -> void:
	asked_theft = true
	var kind := file.complaint
	say.call("queixa", "ventura", _line("ventura/queixa"), "q2", {})
	say.call("q2", "pessoa", _line("resposta/" + kind), "q3", {"moods": {"pessoa": "medo" if kind != "furto" else "serio"}})
	say.call("q3", "ventura", _line("ventura/queixa_consulta"), "q4", {"poses": {"ventura": "radio"}, "sfx": "radio_chiado"})
	say.call("q4", "central", _line("central/" + kind), "q5", {"sfx": "radio_chiado"})
	say.call("q5", "ventura", _line("ventura/queixa_ciente"), "q6" if kind == "engano" else "hub", {"poses": {"ventura": pose}})
	if kind == "engano":
		say.call("q6", "pessoa", _line("resposta/alivio"), "hub", {"moods": {"pessoa": "alivio"}})


# ------------------------------------------------------------------ na calçada (Encounter)

func choices_on_foot() -> Array:
	var list: Array = []
	if _suspects():
		list.append({"text": "Perguntar da queixa de furto", "act": "queixa"})
	elif why_keep() != "":
		list.append({"text": "Reter o carro: " + why_keep(), "act": "reter"})
	if faults() != "" and not is_stolen():
		list.append({"text": "Multar: " + faults(), "act": "multar"})
	return list


## Trata uma escolha feita na calçada. Devolve a próxima fala.
func act_on_foot(enc: Encounter, act: String) -> String:
	match act:
		"queixa":
			_ask_theft(enc.add_line, "idle")
			if file.complaint == "furto":
				person.reason.merge({"guilty": true, "ground": "O carro consta como furtado"}, true)
			elif file.complaint == "engano":
				person.reason["weak"] = true
			return "queixa"
		"multar":
			outcome = "multou"
			enc.add_line("m1", "ventura", _line("ventura/multar"), "m2", {"sfx": "papel"})
			enc.add_line("m2", "pessoa", _line("resposta/" + ("multado_bravo" if person.pride > 0.55 else "multado")), "end")
		"reter":
			outcome = "reteve_furto" if is_stolen() else "reteve"
			enc.add_line("m1", "ventura", _line("ventura/reter"), "m2")
			enc.add_line("m2", "pessoa", _line(_kept_line()), "end")
	enc.set_outcome(Encounter.BY_SCENE)
	return "m1"


# ------------------------------------------------------------------ texto

func _line(path: String) -> String:
	var keep := why_keep()
	return PoliceText.line("transito/" + path, person, file.words(keep if path == "ventura/reter" else faults()))


func _say(id: String, speaker: String, text: String, next: String, extra: Dictionary = {}) -> void:
	var l := {"speaker": speaker, "text": text, "next": next}
	if speaker == "ventura" and not extra.has("poses"):
		l["poses"] = {"ventura": "window"}
	l.merge(extra, true)
	_lines[id] = l


## Ventura fala, a pessoa responde.
func _two(mine: String, theirs: String, next: String, extra: Dictionary = {}) -> void:
	_say("resposta", "ventura", _line(mine), "r2")
	_say("r2", "pessoa", _line(theirs), next, extra)
