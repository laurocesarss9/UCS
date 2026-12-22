extends Node
## Teste de integridade dos dados do jogo: missões, diálogos, cinemáticas, itens, personagens,
## capítulos e o mapa. Usa os mesmos carregadores do jogo (autoloads) e monta o mundo para
## conferir se todo alvo, NPC, porta, viatura e âncora citados nos dados existe de verdade.
##
## Uso: godot --headless --path . res://tests/validate_data.tscn
## Sai com código 0 se tudo estiver certo e 1 se houver erro (avisos não reprovam).

const OBJECTIVE_TYPES := ["cinematic", "talk", "goto", "interact", "collect", "wait"]
## Ações tratadas pelo MissionManager (estado) e pelo MissionDirector (mundo/câmera/áudio).
const STATE_ACTIONS := ["set_flag", "rep", "xp", "item", "evidence", "notify", "set_chapter"]
const WORLD_ACTIONS := ["play_cinematic", "set_weather", "set_time", "teleport_player", "fade", "door",
	"npc", "siren", "music", "stop_music", "sfx", "crowd", "radio", "dialogue", "title_card",
	"player_pose", "player_control", "save", "alerta"]
const CINEMATIC_DIR := "res://data/cinematics"
const AUDIO_DIR := "res://assets/audio"
const MAX_LINE := 240                     # acima disso a fala pode não caber na caixa

var errors: PackedStringArray = []
var warnings: PackedStringArray = []
var checks := 0
var flags_set: Dictionary = {}     # flags que algum diálogo/ação define (para conferir "requires"/"if")
var cinematics: Dictionary = {}


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	print("[validação] carregando dados…")
	_load_cinematics()
	_collect_flags()
	_check_characters()
	_check_items()
	_check_dialogues()
	_check_chapters()
	_check_police()
	_check_calls()
	print("[validação] montando o mundo para conferir alvos…")
	var world := World.new()
	add_child(world)
	await world.build_async()
	var entities := WorldEntities.new()
	world.entities_root.add_child(entities)
	entities.spawn(world.layout)
	await get_tree().process_frame
	_check_layout(world.layout)
	_check_missions()
	_check_cinematics()
	for w in warnings:
		print("  aviso: " + w)
	for e in errors:
		printerr("  ERRO: " + e)
	print("[validação] %d verificações, %d erro(s), %d aviso(s) em %.1f s" % [
		checks, errors.size(), warnings.size(), (Time.get_ticks_msec() - t0) / 1000.0])
	get_tree().quit(1 if not errors.is_empty() else 0)


# ------------------------------------------------------------------ utilidades
func _expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		errors.append(message)
	return ok


func _warn_if(bad: bool, message: String) -> void:
	checks += 1
	if bad:
		warnings.append(message)


func _audio_exists(file_name: String) -> bool:
	return ResourceLoader.exists("%s/%s.ogg" % [AUDIO_DIR, file_name])


func _load_cinematics() -> void:
	for path in Util.list_json_files(CINEMATIC_DIR):
		var d: Variant = Util.load_json(path)
		if not _expect(d is Dictionary and (d as Dictionary).has("cinematics"), "%s: JSON inválido ou sem 'cinematics'" % path):
			continue
		for id: String in (d["cinematics"] as Dictionary).keys():
			_expect(not cinematics.has(id), "cinemática duplicada: %s" % id)
			cinematics[id] = d["cinematics"][id]


## Junta as flags que os dados conseguem definir: escolhas ("set"), efeitos de fala e ações set_flag.
func _collect_flags() -> void:
	for did: String in DialogueManager.dialogues.keys():
		var lines: Dictionary = DialogueManager.dialogues[did].get("lines", {})
		for lid: String in lines.keys():
			var line: Dictionary = lines[lid]
			_add_flags(line.get("effects", {}))
			for c: Dictionary in line.get("choices", []):
				_add_flags(c)
	var all_actions: Array = []
	for mid: String in MissionManager.missions.keys():
		for obj: Dictionary in MissionManager.missions[mid].get("objectives", []):
			all_actions.append_array(obj.get("on_start", []))
			all_actions.append_array(obj.get("on_complete", []))
	for cid: String in cinematics.keys():
		all_actions.append_array(cinematics[cid].get("on_start", []))
		all_actions.append_array(cinematics[cid].get("on_end", []))
		for shot: Dictionary in cinematics[cid].get("shots", []):
			all_actions.append_array(shot.get("actions", []))
	for a: Dictionary in all_actions:
		if str(a.get("action", "")) == "set_flag":
			flags_set[str(a.get("flag", a.get("id", "")))] = true


func _add_flags(src: Variant) -> void:
	if src is Dictionary and (src as Dictionary).get("set") is Dictionary:
		for f: String in (src["set"] as Dictionary).keys():
			flags_set[f] = true


## Condições (Util.check_condition): {"flag", "equals"?}, {"not_flag"} ou uma lista (todas valem).
func _check_condition_flags(cond: Variant, where: String) -> void:
	if cond is Array:
		for sub: Variant in cond:
			_check_condition_flags(sub, where)
		return
	if not (cond is Dictionary):
		return
	for key: String in ["flag", "not_flag"]:
		if (cond as Dictionary).has(key):
			_expect(flags_set.has(str(cond[key])), "%s: condição usa a flag '%s', que nenhum dado define" % [where, cond[key]])


# ------------------------------------------------------------------ personagens e itens
func _check_characters() -> void:
	_expect(not DialogueManager.characters.is_empty(), "characters.json vazio ou não carregado")
	for key: String in DialogueManager.characters.keys():
		var c: Dictionary = DialogueManager.characters[key]
		_expect(str(c.get("name", "")) != "", "personagem '%s' sem nome" % key)
		_warn_if(not c.has("color"), "personagem '%s' sem cor própria (usa a cor padrão nas falas)" % key)


func _check_items() -> void:
	_expect(not GameState.items_db.is_empty(), "items.json vazio ou não carregado")
	for key: String in GameState.items_db.keys():
		var it: Dictionary = GameState.items_db[key]
		_expect(str(it.get("name", "")) != "", "item '%s' sem nome" % key)
		_expect(str(it.get("description", "")) != "", "item '%s' sem descrição" % key)


# ------------------------------------------------------------------ diálogos
func _check_dialogues() -> void:
	var vo_keys: Dictionary = {}
	_expect(not DialogueManager.dialogues.is_empty(), "nenhum diálogo carregado")
	for did: String in DialogueManager.dialogues.keys():
		var dd: Dictionary = DialogueManager.dialogues[did]
		var lines: Dictionary = dd.get("lines", {})
		var start := str(dd.get("start", ""))
		if not _expect(lines.has(start), "%s: fala inicial '%s' não existe" % [did, start]):
			continue
		for lid: String in lines.keys():
			var line: Dictionary = lines[lid]
			var where := "%s:%s" % [did, lid]
			if line.has("branch"):
				var has_fallback := false
				for b: Dictionary in line["branch"]:
					_expect(_valid_next(lines, b.get("next", "")), "%s: desvio aponta para fala inexistente '%s'" % [where, b.get("next", "")])
					if b.has("if"):
						_check_condition_flags(b["if"], where)
					else:
						has_fallback = true
				_expect(has_fallback, "%s: desvio sem caminho padrão (sem 'if')" % where)
				continue
			var speaker := str(line.get("speaker", ""))
			_expect(DialogueManager.characters.has(speaker), "%s: personagem '%s' não existe em characters.json" % [where, speaker])
			_expect(str(line.get("text", "")).strip_edges() != "", "%s: fala sem texto" % where)
			_warn_if(str(line.get("text", "")).length() > MAX_LINE, "%s: fala longa (%d caracteres) — pode não caber na caixa" % [where, str(line.get("text", "")).length()])
			var vo := str(line.get("vo", ""))
			if _expect(vo != "", "%s: fala sem chave de dublagem ('vo')" % where):
				_expect(not vo_keys.has(vo), "%s: chave de dublagem '%s' repetida (também em %s)" % [where, vo, vo_keys.get(vo, "")])
				vo_keys[vo] = where
			var choices: Array = line.get("choices", [])
			if choices.is_empty():
				_expect(_valid_next(lines, line.get("next", "end")), "%s: 'next' aponta para fala inexistente '%s'" % [where, line.get("next", "")])
			else:
				_expect(choices.size() <= 3, "%s: %d escolhas (a interface aceita no máximo 3)" % [where, choices.size()])
				for c: Dictionary in choices:
					_expect(str(c.get("text", "")) != "", "%s: escolha sem texto" % where)
					_expect(_valid_next(lines, c.get("next", "end")), "%s: escolha aponta para fala inexistente '%s'" % [where, c.get("next", "")])
					_check_effects(c, where)
			_check_effects(line.get("effects", {}), where)
		# toda fala precisa ser alcançável a partir do início
		var seen := {}
		var queue: Array[String] = [start]
		while not queue.is_empty():
			var cur: String = queue.pop_back()
			if seen.has(cur) or not lines.has(cur):
				continue
			seen[cur] = true
			var line: Dictionary = lines[cur]
			for b: Dictionary in line.get("branch", []):
				queue.append(str(b.get("next", "end")))
			for c: Dictionary in line.get("choices", []):
				queue.append(str(c.get("next", "end")))
			if line.has("next"):
				queue.append(str(line["next"]))
		for lid: String in lines.keys():
			_expect(seen.has(lid), "%s:%s: fala inalcançável a partir de '%s'" % [did, lid, start])


func _valid_next(lines: Dictionary, nxt: Variant) -> bool:
	var n := str(nxt)
	return n == "end" or n == "" or lines.has(n)


func _check_effects(e: Variant, where: String) -> void:
	if not (e is Dictionary):
		return
	var d: Dictionary = e
	for key: String in ["evidence", "item"]:
		if d.has(key):
			_expect(GameState.items_db.has(str(d[key])), "%s: item/evidência '%s' não existe em items.json" % [where, d[key]])
	if d.get("rep") is Dictionary:
		for f: String in (d["rep"] as Dictionary).keys():
			_expect(GameState.FACTIONS.has(f), "%s: facção de reputação desconhecida '%s'" % [where, f])


# ------------------------------------------------------------------ capítulos
## Trabalho policial (data/police): falas presentes, dentro do tamanho e com marcadores conhecidos;
## consequências só com facções que existem; nomes e lugares completos.
func _check_police() -> void:
	var people: Dictionary = PersonFile.data()
	var talk: Dictionary = PoliceText.data()
	if not _expect(not people.is_empty() and not talk.is_empty(), "data/police: arquivo ausente ou inválido"):
		return
	for g: String in ["f", "m"]:
		for age: String in (people.nomes[g] as Dictionary):
			_expect((people.nomes[g][age] as Array).size() >= 8, "pessoas.json: poucos nomes (%s/%s)" % [g, age])
	for place: String in people.lugares:
		for form: String in ["de", "para", "em"]:
			_expect((people.lugares[place] as Dictionary).has(form), "pessoas.json: lugar '%s' sem '%s'" % [place, form])
	for o: Dictionary in people.ocupacoes:
		_expect(o.has("f") and o.has("m"), "pessoas.json: ocupação sem feminino/masculino: %s" % str(o))
	for q: Dictionary in people.pendencias:
		_expect(String(q.get("tipo", "")) in ["mandado", "objeto"] and String(q.get("fala", "")) != "" and String(q.get("texto", "")) != "",
			"pessoas.json: pendência incompleta: %s" % str(q.get("id", "?")))
	for path: String in ["ordem/calma", "ordem/firme", "ventura/liberar_gentil", "ventura/liberar_seco", "central/limpo", "central/mandado",
			"plateia/tensa", "plateia/calma", "apoio/oficiais", "apoio/chamado", "apoio/a_caminho", "conducao"]:
		var list: Variant = PoliceText.node(path)
		_expect(list is Array and not (list as Array).is_empty(), "abordagem.json: sem '%s'" % path)
	for r: String in PoliceReaction.OUTCOMES:
		_expect(PoliceText.node("reacao/" + r) is Array, "abordagem.json: reação '%s' sem fala" % r)
	for key: String in (talk.consequencias as Dictionary):
		if key == "_doc":
			continue
		var c: Dictionary = talk.consequencias[key]
		_expect(c.has("rep") and c.has("xp") and String(c.get("registro", "")) != "", "abordagem.json: consequência '%s' incompleta" % key)
		for part: String in ["rep", "plateia", "filmado"]:
			for f: String in (c.get(part, {}) as Dictionary):
				_expect(GameState.FACTIONS.has(f), "abordagem.json: facção desconhecida em '%s': %s" % [key, f])


## Chamados da Central: cada tipo com cena própria, horário, falas, conversas que fecham e desfechos.
func _check_calls() -> void:
	var data: Dictionary = CallBook.data()
	if not _expect(data.has("radio") and data.has("tipos"), "chamados.json ausente ou inválido"):
		return
	for key: String in ["aceite", "resposta_recusa", "sem_resposta", "pedir", "nada", "encerrar", "encerrado", "expirou", "desistir"]:
		_expect(not (data.radio.get(key, []) as Array).is_empty(), "chamados.json: rádio sem '%s'" % key)
	for kind: String in (data.tipos as Dictionary):
		var t: Dictionary = data.tipos[kind]
		var where := "chamado '%s'" % kind
		var scene := CallDirector.make(kind)
		if _expect(scene != null, "%s sem cena (CallDirector.make)" % where):
			scene.free()
		_expect(String(t.get("titulo", "")) != "" and String(t.get("objetivo", "")) != "", "%s sem título ou objetivo" % where)
		_expect((t.get("horas", []) as Array).size() == 2 and (t.get("central", []) as Array).size() >= 2, "%s sem horário ou falas da Central" % where)
		var outcomes: Dictionary = t.get("desfechos", {})
		_expect(outcomes.size() >= 2, "%s com menos de dois desfechos" % where)
		for o: String in outcomes:
			var c: Dictionary = outcomes[o]
			_expect(c.has("rep") and c.has("xp") and String(c.get("registro", "")) != "", "%s: desfecho '%s' incompleto" % [where, o])
			for f: String in (c.get("rep", {}) as Dictionary):
				_expect(GameState.FACTIONS.has(f), "%s: facção desconhecida em '%s': %s" % [where, o, f])
		for did: String in (t.get("dialogos", {}) as Dictionary):
			_check_call_talk("%s, conversa '%s'" % [where, did], t.dialogos[did], outcomes)


func _check_call_talk(where: String, talk: Dictionary, outcomes: Dictionary) -> void:
	var lines: Dictionary = talk.get("lines", {})
	if not _expect(lines.has(String(talk.get("start", ""))), "%s: começa numa fala que não existe" % where):
		return
	var reached := {String(talk.start): true}
	for id: String in lines:
		var l: Dictionary = lines[id]
		var steps: Array = [l]
		steps.append_array(l.get("choices", []))
		for s: Dictionary in steps:
			var text := String(s.get("text", ""))
			_expect(text != "" and text.length() <= MAX_LINE, "%s: fala '%s' vazia ou longa demais (%d)" % [where, id, text.length()])
			var next := String(s.get("next", ""))
			if next != "" and next != "end":
				_expect(lines.has(next), "%s: '%s' aponta para '%s', que não existe" % [where, id, next])
				reached[next] = true
			var act := String(s.get("act", ""))
			if act.begins_with("fim:"):
				_expect(outcomes.has(act.trim_prefix("fim:")), "%s: desfecho '%s' não existe" % [where, act])
	for id: String in lines:
		_expect(reached.has(id), "%s: ninguém chega à fala '%s'" % [where, id])


func _check_chapters() -> void:
	var d: Variant = Util.load_json("res://data/narrative/chapters.json")
	if not _expect(d is Dictionary and (d as Dictionary).get("chapters") is Array, "chapters.json inválido"):
		return
	for ch: Dictionary in d["chapters"]:
		var m := str(ch.get("mission", ""))
		_expect(str(ch.get("title", "")) != "", "capítulo '%s' sem título" % ch.get("id", "?"))
		if m != "":
			_expect(MissionManager.missions.has(m), "capítulo '%s' aponta para missão inexistente '%s'" % [ch.get("id", "?"), m])


# ------------------------------------------------------------------ mapa
func _check_layout(layout: CityLayout) -> void:
	var ids := {}
	for def: Dictionary in layout.npcs:
		var id := str(def.get("id", ""))
		_expect(id != "" and not ids.has(id), "NPC sem id ou repetido: '%s'" % id)
		ids[id] = true
		_expect(DialogueManager.characters.has(str(def.get("character", ""))), "NPC '%s' usa personagem inexistente '%s'" % [id, def.get("character", "")])
		_expect(WorldRegistry.get_entity(id) != null, "NPC '%s' não foi criado no mundo" % id)
	for ev: Dictionary in layout.evidence:
		var item := str(ev.get("id", ""))
		_expect(GameState.items_db.has(item), "evidência do mapa '%s' não existe em items.json" % item)
		var anchor := str(ev.get("anchor", ""))
		if anchor != "":
			_expect(layout.anchors.get(anchor) is Transform3D, "evidência '%s' usa âncora inexistente '%s'" % [item, anchor])
	for poi: Dictionary in layout.pois:
		_expect(str(poi.get("name", "")) != "", "ponto de interesse '%s' sem nome" % poi.get("id", "?"))
	_expect(layout.player_spawn != Vector3.ZERO, "mapa sem ponto de partida do jogador")


# ------------------------------------------------------------------ missões
func _check_missions() -> void:
	_expect(not MissionManager.missions.is_empty(), "nenhuma missão carregada")
	for mid: String in MissionManager.missions.keys():
		var m: Dictionary = MissionManager.missions[mid]
		_expect(str(m.get("title", "")) != "", "%s: missão sem título" % mid)
		var obj_ids := {}
		for obj: Dictionary in m.get("objectives", []):
			var oid := str(obj.get("id", ""))
			var where := "%s/%s" % [mid, oid]
			_expect(oid != "" and not obj_ids.has(oid), "%s: objetivo sem id ou repetido" % where)
			obj_ids[oid] = true
			var kind := str(obj.get("type", ""))
			_expect(kind in OBJECTIVE_TYPES, "%s: tipo de objetivo desconhecido '%s'" % [where, kind])
			if kind != "cinematic":
				_expect(str(obj.get("text", "")) != "" or not obj.get("announce", true), "%s: objetivo sem texto para o jogador" % where)
			match kind:
				"cinematic":
					_expect(cinematics.has(str(obj.get("cinematic", ""))), "%s: cinemática inexistente '%s'" % [where, obj.get("cinematic", "")])
				"talk":
					_expect(DialogueManager.has_dialogue(str(obj.get("dialogue", ""))), "%s: diálogo inexistente '%s'" % [where, obj.get("dialogue", "")])
					_expect(WorldRegistry.get_entity(str(obj.get("target", ""))) != null, "%s: personagem-alvo '%s' não existe no mundo" % [where, obj.get("target", "")])
				"goto", "interact":
					_expect(WorldRegistry.has_target(str(obj.get("target", ""))), "%s: alvo '%s' não existe no mundo" % [where, obj.get("target", "")])
				"collect":
					for t: Variant in obj.get("targets", []):
						_expect(GameState.items_db.has(str(t)), "%s: evidência '%s' não existe em items.json" % [where, t])
						_expect(WorldRegistry.get_entity(str(t)) != null or _given_by_dialogue(str(t)),
							"%s: evidência '%s' não está no mapa nem é dada por um diálogo" % [where, t])
					if obj.has("area"):
						_expect(WorldRegistry.has_target(str(obj["area"])), "%s: área '%s' não existe no mapa" % [where, obj["area"]])
			if obj.has("requires"):
				_check_condition_flags(obj["requires"], where)
			for key: String in ["on_start", "on_complete"]:
				_check_actions(obj.get(key, []), "%s.%s" % [where, key])
			for npc_id: String in (obj.get("npc_dialogues", {}) as Dictionary).keys():
				_expect(WorldRegistry.get_entity(npc_id) != null, "%s: npc_dialogues cita NPC inexistente '%s'" % [where, npc_id])
				var nd: Variant = obj["npc_dialogues"][npc_id]
				var did := str(nd.get("dialogue", "")) if nd is Dictionary else str(nd)
				_expect(DialogueManager.has_dialogue(did), "%s: npc_dialogues cita diálogo inexistente '%s'" % [where, did])
				if nd is Dictionary and (nd as Dictionary).has("evidence"):
					_expect(GameState.items_db.has(str(nd["evidence"])), "%s: npc_dialogues cita evidência inexistente '%s'" % [where, nd["evidence"]])
		for entry: Variant in m.get("summary_flags", []):
			if entry is Dictionary:
				_expect(flags_set.has(str(entry.get("flag", ""))), "%s: resumo usa a flag '%s', que nenhum dado define" % [mid, entry.get("flag", "")])


func _given_by_dialogue(item_id: String) -> bool:
	for did: String in DialogueManager.dialogues.keys():
		var lines: Dictionary = DialogueManager.dialogues[did].get("lines", {})
		for lid: String in lines.keys():
			var e: Variant = lines[lid].get("effects", {})
			if e is Dictionary and (str(e.get("evidence", "")) == item_id or str(e.get("item", "")) == item_id):
				return true
			for c: Dictionary in lines[lid].get("choices", []):
				if str(c.get("evidence", "")) == item_id or str(c.get("item", "")) == item_id:
					return true
	return false


func _check_actions(actions: Array, where: String) -> void:
	for a: Dictionary in actions:
		var kind := str(a.get("action", ""))
		if not _expect(kind in STATE_ACTIONS or kind in WORLD_ACTIONS, "%s: ação desconhecida '%s'" % [where, kind]):
			continue
		if a.has("if"):
			_check_condition_flags(a["if"], where)
		match kind:
			"npc", "door", "siren":
				_expect(WorldRegistry.get_entity(str(a.get("id", ""))) != null, "%s: '%s' cita entidade inexistente '%s'" % [where, kind, a.get("id", "")])
			"play_cinematic":
				_expect(cinematics.has(str(a.get("id", ""))), "%s: cinemática inexistente '%s'" % [where, a.get("id", "")])
			"dialogue", "radio":
				_expect(DialogueManager.has_dialogue(str(a.get("dialogue", ""))), "%s: diálogo inexistente '%s'" % [where, a.get("dialogue", "")])
			"music":
				_expect(_audio_exists("music_" + str(a.get("name", ""))), "%s: música inexistente '%s'" % [where, a.get("name", "")])
			"sfx":
				_expect(_audio_exists(str(a.get("name", ""))), "%s: efeito sonoro inexistente '%s'" % [where, a.get("name", "")])
			"set_weather":
				_expect(Weather.PRESETS.has(str(a.get("id", ""))), "%s: clima desconhecido '%s'" % [where, a.get("id", "")])
			"item", "evidence":
				_expect(GameState.items_db.has(str(a.get("id", ""))), "%s: item inexistente '%s'" % [where, a.get("id", "")])


# ------------------------------------------------------------------ cinemáticas
func _check_cinematics() -> void:
	for cid: String in cinematics.keys():
		var c: Dictionary = cinematics[cid]
		var shots: Array = c.get("shots", [])
		_expect(not shots.is_empty(), "%s: cinemática sem planos" % cid)
		for i in shots.size():
			var s: Dictionary = shots[i]
			var where := "%s[plano %d]" % [cid, i]
			_expect(float(s.get("duration", 0.0)) > 0.0, "%s: plano sem duração" % where)
			for key: String in ["from", "to", "look", "look_to"]:
				if s.has(key):
					_check_point(s[key], "%s.%s" % [where, key])
			_check_actions(s.get("actions", []), where)
			if s.get("subtitle") is Dictionary:
				var sp := str(s["subtitle"].get("speaker", ""))
				_expect(sp == "" or DialogueManager.characters.has(sp), "%s: legenda com personagem inexistente '%s'" % [where, sp])
				_expect(str(s["subtitle"].get("text", "")) != "", "%s: legenda sem texto" % where)
		_check_actions(c.get("on_start", []), cid + ".on_start")
		_check_actions(c.get("on_end", []), cid + ".on_end")


func _check_point(v: Variant, where: String) -> void:
	if v is Array:
		_expect((v as Array).size() == 3, "%s: posição deve ter 3 números" % where)
	elif v is Dictionary:
		var id := str(v.get("entity", ""))
		_expect(id == "player" or WorldRegistry.get_entity(id) != null, "%s: entidade inexistente '%s'" % [where, id])
	else:
		_expect(false, "%s: posição em formato desconhecido" % where)
