class_name CallTheft
extends CallScene
## Furto a pé. A vítima descreve roupa e direção; quem levou anda no meio de gente parecida. Achar a
## pessoa certa é olhar, comparar e perguntar antes de revistar. Em duas das histórias o que foi
## levado é comida ou remédio, e o que fazer com isso é decisão do jogador. No fim, a vítima espera
## uma resposta.

const HEAD_START := 46.0              # metros de vantagem de quem levou, pelo caminho
const AWAY := 32.0                    # e em linha reta: o caminho pode dar a volta no quarteirão
const LIMIT_TIME := 230.0
const LIMIT_DIST := 190.0
const LOOKALIKES := 3
const STARTLE := 13.0                 # vindo correndo mais perto que isso, quem levou pode disparar
const MATCH := 0.4                    # quanto da descrição precisa bater para haver motivo

var _case: Dictionary = {}
var _shop: Dictionary = {}
var _route := PackedVector3Array()
var _hunt := -1.0                     # segundos de busca (−1: a vítima ainda não contou)
var _mark_t := 0.0
var _result := ""                     # o que contar à vítima
var _next_result := ""                # escolhido na conversa com quem levou
var _startled := false                # já viu Ventura vindo correndo (só se assusta uma vez)
var _aboard := false                  # quem levou está no banco de trás da viatura


func choose_place(center: Vector3) -> bool:
	for v: Dictionary in CallBook.deal(def.variantes, "variantes", police.hour()):
		if v.has("em") or String(v.lugar) == "calcada":
			place = find_place(center, v)
		else:
			_shop = find_shop(center, [String(v.lugar)])
			if _shop.is_empty():
				continue
			place = shop_front(_shop, 1.7, 1.9)
		if place.is_finite() and _plan_route():
			_case = v
			return true
	return false


## Caminho de quem levou: pela calçada, para longe.
func _plan_route(from: Vector3 = place) -> bool:
	var g := layout.ped
	var a := g.nearest(from, 25.0)
	for i in 14:
		var ang := rng.randf() * TAU
		var q := from + Vector3(cos(ang), 0.0, sin(ang)) * rng.randf_range(150.0, 260.0)
		q.y = layout.surface_height(q.x, q.z)
		var b := g.nearest(q, 40.0)
		if a < 0 or b < 0 or g.kinds[b] == PedGraph.Kind.CROSS:
			continue
		var path := g.find_path(a, b)
		if path.size() > 4 and PedGraph.length_of(path) > 130.0:
			_route = path
			return true
	return false


func compose() -> void:
	if String(_case.vitima) == "balcao":
		roles["vitima"] = {"f": "Balconista", "m": "Balconista"}
	elif String(_case.vitima) == "turista":
		roles["vitima"] = {"f": "Turista", "m": "Turista"}
	elif _case.has("papel"):
		roles["vitima"] = _case.papel
	person("vitima", {"max_age": 60, "group": "praia" if String(_case.vitima) == "turista" else district, "trade": _case.get("oficio", "")})
	var thief := person("suspeito", {"max_age": 50})
	thief.issue = {"id": "chamado", "tipo": "objeto", "titulo": _case.titulo, "texto": _case.texto,
		"onde": String(_case.get("onde", "No bolso")), "fala": CallBook.fill(_case.fala, words)}
	# gente parecida: os mesmos acessórios e a mesma peça de cima ou de baixo; o resto, diferente
	var a := thief.appearance
	for i in LOOKALIKES:
		var look := {"outfit": a.outfit, "extras": a.get("extras", []), "facial_hair": a.get("facial_hair", "")}
		look["top" if i % 2 == 0 else "bottom"] = a["top" if i % 2 == 0 else "bottom"]
		if String(a.get("hair", "")) == "wrap":
			look["hair"] = "wrap"
		for attempt in 6:
			var f := person("parecido%d" % i, {"gender": thief.gender, "max_age": 56, "look": look})
			if Descriptor.match_score(a, f.appearance) < 0.99:
				break
	words.merge(police.toward(place, _point_at(_route, 45.0) - place), true)
	words.merge({
		"relato": _case.relato, "obrigado": _case.obrigado, "motivo": _case.get("motivo", ""), "objeto": _case.objeto,
		"descricao": Descriptor.person_text(thief.appearance, thief.gender), "peca": Descriptor.clothes(thief.appearance)[0],
	}, true)
	words["direcao"] = CallBook.fill(String(CallBook.pick(def.direcoes, "direcoes")), words)


static func _point_at(path: PackedVector3Array, dist: float) -> Vector3:
	for i in range(1, path.size()):
		var seg := path[i - 1].distance_to(path[i])
		if seg >= dist:
			return path[i - 1].lerp(path[i], dist / maxf(seg, 0.001))
		dist -= seg
	return path[path.size() - 1]


func enter() -> void:
	audience = 0
	spawn("vitima", free_near(place), place + curb, "palms")


func tick(delta: float) -> void:
	if _hunt < 0.0 or _result != "":
		return
	if _held():
		if _mark_t > 0.0:
			_mark_t = 0.0
			WorldRegistry.clear_marker("chamado")
		return
	_hunt += delta
	var s: NPC = people.suspeito
	if not s.is_walking() and s.busy_by == null and _plan_route(s.global_position):
		s.walk_path(_route, false, 1.3)
	_mark_t -= delta
	if _mark_t <= 0.0:
		# quem está na rua vai apontando a direção: uma área, nunca o ponto exato
		_mark_t = 15.0
		var off := Vector3(rng.randf_range(-13.0, 13.0), 0.0, rng.randf_range(-13.0, 13.0))
		mark(s.global_position + off, {"kind": "area", "radius": 34.0, "label": "Procurar"})
	if _hunt > LIMIT_TIME or dist_to("suspeito") > LIMIT_DIST:
		_lost()
	elif not _startled and dist_to("suspeito") < STARTLE and player.velocity.length() > 5.0:
		_startled = true
		if rng.randf() < 0.25 + 0.5 * (files.suspeito as PersonFile).fear and police.is_idle() and police.can_chase(s):
			s.comment(PoliceText.line("reacao/foge", files.suspeito))
			police.start_pursuit(s)


## Quem levou está numa abordagem ou sob custódia agora?
func _held() -> bool:
	return not has("suspeito") or (people.suspeito as NPC).busy_by != null and not ((people.suspeito as NPC).busy_by is Witnesses)


func _start_hunt() -> void:
	_hunt = 0.0
	audience = -1
	var at := HEAD_START
	if crowd._in_view(_point_at(_route, at)):
		at += 14.0
	while _point_at(_route, at).distance_to(place) < AWAY and at < 130.0:
		at += 6.0
	_walk_on("suspeito", at, true)
	for i in LOOKALIKES:
		_walk_on("parecido%d" % i, at + [-20.0, 16.0, 34.0][i], i != 1)


func _walk_on(key: String, at: float, forward: bool) -> void:
	var path := CityRoutine._cut(_route, clampf(at / maxf(PedGraph.length_of(_route), 1.0), 0.0, 0.85)) if forward \
		else _reverse_from(at)
	if path.size() < 2:
		return
	var n := spawn(key, path[0], path[1], "idle", false)
	n.walk_path(path, false, 1.3 if key == "suspeito" else rng.randf_range(1.1, 1.4))
	n.set_current_speed(1.2)


func _reverse_from(at: float) -> PackedVector3Array:
	var r := _route.duplicate()
	r.reverse()
	var total := PedGraph.length_of(_route)
	return CityRoutine._cut(r, clampf((total - at) / maxf(total, 1.0), 0.0, 0.95))


func _lost() -> void:
	_result = "sumiu"
	DialogueManager.bark("ventura", String(CallBook.pick(def.perdeu, "perdeu")))
	_back_to_victim()


func _back_to_victim() -> void:
	mark((people.vitima as NPC).global_position)
	(people.vitima as NPC).rig.pose = "arms_crossed"


func status_text() -> String:
	if _result != "":
		return "Volte e fale com %s" % words["vitima.nome_curto"]
	if _hunt >= 0.0:
		return "Procure: %s" % String(words.descricao)
	return String(def.objetivo)


func on_wheels() -> String:
	return status_text() if _result != "" and dist_to("vitima") > 25.0 else super.on_wheels()


func prompt_for(key: String) -> String:
	if key == "vitima" and (_hunt < 0.0 or _result != ""):
		return "Falar com %s" % words["vitima.nome_curto"]
	return ""


func interact(_key: String) -> void:
	if _result == "":
		(people.vitima as NPC).rig.pose = "idle"
		talk("vitima", "vitima")
	else:
		talk("volta_pago" if _result == "pago" else ("volta_sumiu" if _result in ["sumiu", "vista_grossa"] else "volta_achou"), "vitima")


func on_talk_end(id: String) -> void:
	if id == "vitima" and _hunt < 0.0 and marks.has("descricao"):
		_start_hunt()


func on_act(act: String) -> void:
	if act == "entregou":
		finish_after_talk(_result)


# ------------------------------------------------------------------ abordagem de quem se parece

func reason_for(n: NPC, _p: PersonFile) -> Dictionary:
	if _hunt < 0.0 or _result != "":
		return {}
	var wanted: Dictionary = (files.suspeito as PersonFile).appearance
	if has("suspeito") and n == people.suspeito:
		return {"kind": "chamado", "text": Descriptor.short_text(wanted), "guilty": true, "ground": _case.ground, "scene": self}
	if Descriptor.match_score(wanted, n.rig.appearance) >= MATCH:
		return {"kind": "chamado", "text": Descriptor.short_text(wanted), "scene": self}
	return {}


func encounter_choices(enc: Encounter) -> Array:
	if enc.has_meta("perguntou") or enc.found:
		return []
	return [{"text": "Perguntar sobre %s" % _case.objeto, "act": "pergunta"}]


func encounter_act(enc: Encounter, act: String) -> String:
	var them := {"suspeito.o": "a" if enc.person.gender == "f" else "o"}
	them.merge(enc.person.words("suspeito."), true)
	match act:
		"pergunta":
			enc.set_meta("perguntou", true)
			enc.add_line("resposta", "ventura", CallBook.fill(String(CallBook.pick(def.pergunta, "pergunta")), words), "r2")
			if enc.person != files.suspeito:
				enc.add_line("r2", "pessoa", enc.person.format(String(CallBook.pick(def.inocente, "inocente"))), "hub")
			elif bool(_case.fome) or enc.person.calm > 0.6:
				enc.found = true
				enc.add_line("r2", "pessoa", CallBook.fill(_case.fala, them), "r3")
				enc.add_choices("r3", enc.person.format("{Ele} mostra %s. A decisão é sua." % _case.objeto), encounter_found(enc))
			else:
				enc.add_line("r2", "pessoa", CallBook.fill(_case.nega, them), "hub")
			return "resposta"
		"devolver", "pagar":
			enc.polite = true
			enc.set_outcome(Encounter.BY_SCENE)
			_next_result = "devolvido" if act == "devolver" else "pago"
			enc.add_line("resposta", "ventura", CallBook.fill(def.opcoes[act + "_fala"], them), "r2")
			enc.add_line("r2", "pessoa", CallBook.fill(def.opcoes[act + "_resposta"], them), "end")
			return "resposta"
	return ""


## O que fazer com o que foi encontrado.
func encounter_found(_enc: Encounter) -> Array:
	var out: Array = [{"text": def.opcoes.devolver, "act": "devolver"}]
	if bool(_case.fome):
		out.append({"text": def.opcoes.pagar, "act": "pagar"})
	out.append({"text": "Algemar e conduzir", "act": "conduzir"})
	out.append({"text": "Fazer vista grossa", "act": "vista_grossa"})
	return out


func on_encounter_ended(enc: Encounter, outcome: String) -> void:
	if enc.person != files.suspeito or _result != "":
		return
	if outcome == Encounter.BY_SCENE:
		_resolve(_next_result)
	elif outcome == "pendencia_ignorada":
		_resolve("vista_grossa")


func on_custody_secured(p: PersonFile) -> void:
	if p == files.suspeito and _result == "":
		_aboard = true
		_taken()


## Foi na viatura: dá para contar à vítima antes de ir à delegacia.
func _taken() -> void:
	people.erase("suspeito")
	_resolve("conduzido_fome" if bool(_case.fome) else "conduzido")


func on_custody_ended(p: PersonFile, outcome: String) -> void:
	if p != files.suspeito or _result != "" and not _aboard:
		return
	if outcome.begins_with("conducao"):
		if not _aboard:
			_taken()
	elif outcome in ["soltura", "pendencia_ignorada"]:
		_resolve("vista_grossa")
	else:
		people.erase("suspeito")
		_resolve("sumiu")
	_aboard = false


func on_escaped(p: PersonFile) -> bool:
	if p != files.suspeito or _result != "":
		return false
	_lost()
	return true


func _resolve(result: String) -> void:
	_result = result
	if result == "pago":
		words["obrigado"] = _case.get("obrigado_pago", _case.obrigado)
	if has("suspeito"):
		(files.suspeito as PersonFile).issue = {}
	_back_to_victim()


func on_over(_outcome: String) -> void:
	audience = -1
	if has("vitima"):
		(people.vitima as NPC).rig.pose = "idle"
		leave("vitima", 5.0)
	for k: String in files:
		(files[k] as PersonFile).reason = {}
