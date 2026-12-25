class_name CaseFiles
extends RefCounted
## Análise das evidências: o que há para notar em cada uma (data/narrative/analise.json), o que já está
## anotado e as perguntas de cada caso, que se respondem ligando duas anotações. Aqui só há regra e dado;
## quem mostra é o caderno (src/ui/notebook) e quem guarda é o GameState (notes, deductions).
##
## Uma anotação é "evidência:ponto"; uma conclusão já tirada é "ded:pergunta" e também pode ser ligada.

const PATH := "res://data/narrative/analise.json"
const DEDUCTION := "ded:"

static var _data: Dictionary = {}
static var _miss := 0


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = Util.load_json(PATH)
		_data = d if d is Dictionary else {"casos": [], "exames": {}, "deducoes": [], "erros": []}
	return _data


# ------------------------------------------------------------------ exames

static func exam(evidence: String) -> Dictionary:
	return (data().exames as Dictionary).get(evidence, {})


## As frases de um relato que valem nesta partida: as que têm "se" dependem do que Ventura viu ou fez.
static func excerpts(evidence: String) -> Array:
	return (exam(evidence).get("trechos", []) as Array).filter(func(s: Dictionary) -> bool:
		return not s.has("se") or Util.check_condition(s.se, GameState.flags))


## O que dá para anotar numa evidência: pontos de um objeto ou gravação, trechos de um relato. `ever`: contando os trechos
## que não valem nesta partida.
static func points(evidence: String, ever: bool = false) -> Array:
	var told: Array = exam(evidence).get("trechos", []) if ever else excerpts(evidence)
	return (exam(evidence).get("pontos", []) as Array) + told.filter(func(s: Dictionary) -> bool: return s.has("id"))


static func has_note(evidence: String, point: String) -> bool:
	return GameState.notes.has("%s:%s" % [evidence, point])


## Anota um ponto. Devolve false se ele não existe, se já estava anotado ou se a evidência não foi recolhida.
static func take_note(evidence: String, point: String) -> bool:
	var known := points(evidence).any(func(p: Dictionary) -> bool: return p.id == point)
	if not known or has_note(evidence, point) or not GameState.has_evidence(evidence):
		return false
	GameState.notes.append("%s:%s" % [evidence, point])
	EventBus.note_taken.emit("%s:%s" % [evidence, point])
	return true


static func found(evidence: String) -> int:
	return points(evidence).filter(func(p: Dictionary) -> bool: return has_note(evidence, str(p.id))).size()


static func is_examined(evidence: String) -> bool:
	return found(evidence) == points(evidence).size()


# ------------------------------------------------------------------ casos e cartões

static func cases() -> Array:
	return data().casos


static func case_of(evidence: String) -> String:
	for c: Dictionary in cases():
		if evidence in c.evidencias:
			return str(c.id)
	return ""


## Caso investigado numa missão ("" se ela não tem um).
static func case_in(mission_id: String) -> String:
	for c: Dictionary in cases():
		if c.missao == mission_id:
			return str(c.id)
	return ""


## Casos de que já se recolheu alguma evidência, do mais recente para o mais antigo.
static func open_cases() -> Array:
	var out := cases().filter(func(c: Dictionary) -> bool: return (c.evidencias as Array).any(GameState.has_evidence))
	out.reverse()
	return out


## Tudo que se pode ligar num caso: anotações, na ordem das evidências, e depois as conclusões.
static func cards(case_id: String) -> Array[String]:
	var out: Array[String] = []
	for c: Dictionary in cases():
		if c.id == case_id:
			for ev: String in c.evidencias:
				for p: Dictionary in points(ev):
					if has_note(ev, str(p.id)):
						out.append("%s:%s" % [ev, p.id])
	for q in questions(case_id):
		if is_solved(str(q.id)):
			out.append(DEDUCTION + str(q.id))
	return out


## O que um cartão diz: {titulo, texto, fonte}.
static func card(key: String) -> Dictionary:
	if key.begins_with(DEDUCTION):
		var q := question(key.trim_prefix(DEDUCTION))
		return {"titulo": str(q.get("titulo", "")), "texto": str(q.get("conclusao", "")), "fonte": "Conclusão"}
	var ev := key.get_slice(":", 0)
	for p: Dictionary in points(ev):
		if p.id == key.get_slice(":", 1):
			return {"titulo": str(p.titulo), "texto": str(p.texto), "fonte": str(GameState.item_info(ev).get("name", ev))}
	return {"titulo": key, "texto": "", "fonte": ""}


# ------------------------------------------------------------------ perguntas

static func questions(case_id: String) -> Array:
	return (data().deducoes as Array).filter(func(q: Dictionary) -> bool: return q.caso == case_id)


static func question(id: String) -> Dictionary:
	for q: Dictionary in data().deducoes:
		if q.id == id:
			return q
	return {}


static func is_solved(id: String) -> bool:
	return GameState.deductions.has(id)


## Já se pode fazer a pergunta: as evidências (ou conclusões) de que ela depende estão no caderno.
static func is_open(q: Dictionary) -> bool:
	return (q.get("abre", []) as Array).all(func(k: String) -> bool:
		return is_solved(k.trim_prefix(DEDUCTION)) if k.begins_with(DEDUCTION) else GameState.has_evidence(k))


static func _has_card(key: String) -> bool:
	return is_solved(key.trim_prefix(DEDUCTION)) if key.begins_with(DEDUCTION) else GameState.notes.has(key)


## Perguntas em aberto que as anotações atuais já respondem (o aviso na aba de ligações), de um caso ou de todos.
static func answerable(case_id: String = "") -> int:
	var n := 0
	for q: Dictionary in data().deducoes:
		if case_id in ["", q.caso] and not is_solved(str(q.id)) and is_open(q) and (q.liga as Array).any(func(p: Array) -> bool: return p.all(_has_card)):
			n += 1
	return n


## Liga dois cartões. Se responderem a uma pergunta aberta do caso, devolve {ok: true, id, texto}; se não,
## {ok: false, texto} com um comentário. Errar não custa nada.
static func link(case_id: String, a: String, b: String) -> Dictionary:
	if a != b and _has_card(a) and _has_card(b):
		for q: Dictionary in questions(case_id):
			if not is_open(q):
				continue
			if not (q.liga as Array).any(func(p: Array) -> bool: return a in p and b in p):
				continue
			if is_solved(str(q.id)):
				return {"ok": false, "id": str(q.id), "texto": "Isso já está respondido: " + str(q.conclusao)}
			_solve(q)
			return {"ok": true, "id": str(q.id), "texto": str(q.conclusao)}
	var lines: Array = data().erros
	_miss += 1
	return {"ok": false, "id": "", "texto": str(lines[_miss % lines.size()]) if not lines.is_empty() else ""}


static func _solve(q: Dictionary) -> void:
	GameState.deductions.append(str(q.id))
	if str(q.get("flag", "")) != "":
		GameState.set_flag(str(q.flag), true)
	if int(q.get("xp", 0)) > 0:
		GameState.add_xp(int(q.xp))
	EventBus.deduction_made.emit(str(q.id))


## Cartões que respondem uma pergunta, para mostrar a ligação feita: o primeiro par que está no caderno.
static func answer_of(id: String) -> Array:
	for p: Array in question(id).get("liga", []):
		if p.all(_has_card):
			return p
	return []


## Balanço de uma missão: {evidencias, evidencias_total, ligacoes, ligacoes_total}; vazio se ela não tem caso.
static func tally(mission_id: String) -> Dictionary:
	for c: Dictionary in cases():
		if c.missao == mission_id:
			var qs := questions(str(c.id))
			return {
				"evidencias": (c.evidencias as Array).filter(GameState.has_evidence).size(), "evidencias_total": (c.evidencias as Array).size(),
				"ligacoes": qs.filter(func(q: Dictionary) -> bool: return is_solved(str(q.id))).size(), "ligacoes_total": qs.size(),
			}
	return {}


## Evidências que ainda têm o que notar, de um caso ou de todos.
static func unexamined(case_id: String = "") -> int:
	return GameState.evidence.filter(func(e: String) -> bool:
		return not exam(e).is_empty() and not is_examined(e) and case_id in ["", case_of(e)]).size()


## Algo para fazer no caderno: evidência por examinar ou pergunta que as anotações já respondem.
static func pending(case_id: String = "") -> int:
	return unexamined(case_id) + answerable(case_id)
