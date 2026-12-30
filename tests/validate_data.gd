extends Node
## Teste de integridade dos dados do jogo: missões, diálogos, cinemáticas, itens, personagens,
## capítulos e o mapa. Usa os mesmos carregadores do jogo (autoloads) e monta o mundo para
## conferir se todo alvo, NPC, porta, viatura e âncora citados nos dados existe de verdade.
##
## Uso: godot --headless --path . res://tests/validate_data.tscn
## Sai com código 0 se tudo estiver certo e 1 se houver erro (avisos não reprovam).

const Economy := preload("res://tests/validate_economy.gd")
const OBJECTIVE_TYPES := ["cinematic", "talk", "goto", "interact", "collect", "wait", "confront", "watch", "chase"]
## Ações tratadas pelo MissionManager (estado) e pelo MissionDirector (mundo/câmera/áudio).
const STATE_ACTIONS := ["set_flag", "rep", "xp", "item", "evidence", "notify", "set_chapter"]
const WORLD_ACTIONS := ["play_cinematic", "set_weather", "set_time", "teleport_player", "fade", "door",
	"npc", "siren", "music", "stop_music", "sfx", "crowd", "radio", "dialogue", "title_card",
	"player_pose", "player_control", "save", "alerta", "vehicle", "confront", "partner", "conversa",
	"watch", "prensa", "chase"]
const CIVIL_POSES := ["idle", "arms_crossed", "phone", "radio", "talk", "sit", "search", "cower", "tired", "point"]
const WATCH_POSES := CIVIL_POSES + ["carry", "grab", "wristwatch"]
const SIDEWALK := 3.0            # da borda de dentro de uma quadra até o meio-fio (m)
const CINEMATIC_DIR := "res://data/cinematics"
const AUDIO_DIR := "res://assets/audio"
const MAX_LINE := 240                     # acima disso a fala pode não caber na caixa
const NO_COMMENT := ["derrota", "silencio", "batida_pagou", "batida_telefone"]      # desfechos em que o parceiro se cala, ou que ele não vê
const MAX_NOTE_TITLE := 32      # duas linhas da ficha no mural
const MAX_CARD := 130           # texto de um veículo na tela da garagem
const BOARD_TO_SLOT := 20.0     # do quadro de chaves até a vaga de saída (m)
const SLOT_CLEAR := 4.5         # nada fixo nem de missão a menos que isto do meio dela (m)
const DUTY_TALK := "(?i)viatura|farda|corporação|prefixo|carcará 14|sirene|plantão"      # não se diz de Ventura no carro dele
const CAR_TALK := "(?i)(?<![\\w{])(carros?|volante|janela|porta|porta-luvas|console|cinto|vidro|motorista|dirig\\w+)\\b"      # não se diz a um motociclista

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
	_check_analysis()
	_check_dialogues()
	_check_faces()
	_check_sounds()
	_check_place_words()
	_check_battery()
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
	_check_confronts()
	_check_driving()
	_check_traffic()
	_check_stops()
	_check_partner(world.layout)
	_check_station(world.layout)
	_check_posts(world.layout)
	_check_operations(world.layout)
	await _check_watches(world.layout)
	_check_story_chases(world.layout)
	_check_plans(world.layout)
	_check_trades()
	_check_work_posts(world)
	_check_call_places(world.layout)
	_check_buses(world.layout)
	_check_performance(world.layout)
	_check_garage(entities, world.layout)
	Economy.new(self).check(world.layout)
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
		var m: Dictionary = MissionManager.missions[mid]
		for f: String in (m.get("assume", {}) as Dictionary):
			flags_set[f] = true
		for s: String in (m.get("setups", {}) as Dictionary):
			all_actions.append_array(m.setups[s].get("enter", []))
			all_actions.append_array(m.setups[s].get("leave", []))
		for obj: Dictionary in m.get("objectives", []):
			all_actions.append_array(obj.get("on_start", []))
			all_actions.append_array(obj.get("on_complete", []))
			all_actions.append_array(obj.get("on_retry", []))
			if obj.has("lost_flag"):
				flags_set[str(obj.lost_flag)] = true
			for n: String in (obj.get("npc_dialogues", {}) as Dictionary):
				if obj.npc_dialogues[n] is Dictionary:
					all_actions.append_array(obj.npc_dialogues[n].get("then", []))
	for q: Dictionary in CaseFiles.data().deducoes:
		flags_set[str(q.flag)] = true
	flags_set[str(PoliceText.node("propina/flag"))] = true
	flags_set[str(PoliceText.node("propina/balcao/flag"))] = true
	for op: String in _operations():
		var o: Dictionary = StoryFight.data()[op]
		flags_set[str(o.flag)] = true
		flags_set[str(o.flag) + "_mentiu"] = true
		for e: Dictionary in o.envolvidos:
			flags_set["%s_%s" % [o.flag, e.chave]] = true
		for w: Dictionary in o.get("jeitos", {}).values() + o.get("perigo", {}).get("jeitos_depois", {}).values():
			if w.has("flag"):
				flags_set[str(w.flag)] = true
		if o.has("perigo"):
			for f: String in [o.perigo.flag, str(o.perigo.flag) + "_quem", str(o.perigo.maquina) + StoryDanger.ENTERED]:
				flags_set[f] = true
	for w: String in _watches():
		var o: Dictionary = StoryWatch.data()[w]
		flags_set[str(o.atencao.flag)] = true
		for fact: Dictionary in o.fatos:
			flags_set[str(fact.flag)] = true
		for beat: Dictionary in o.momentos + o.atencao.notado:
			all_actions.append_array(beat.get("acoes", []))
	for h: String in _story_chases():
		for part: String in ["", "_como", "_ferido"]:
			flags_set[str(PoliceText.node("fugas/%s/flag" % h)) + part] = true
	for cid: String in cinematics.keys():
		all_actions.append_array(cinematics[cid].get("on_start", []))
		all_actions.append_array(cinematics[cid].get("on_end", []))
		for shot: Dictionary in cinematics[cid].get("shots", []):
			all_actions.append_array(shot.get("actions", []))
	for a: Dictionary in all_actions:
		if str(a.get("action", "")) == "set_flag":
			flags_set[str(a.get("flag", a.get("id", "")))] = true


func _operations() -> Array:
	return StoryFight.data().keys().filter(func(k: String) -> bool: return not k.begins_with("_"))


func _watches() -> Array:
	return StoryWatch.data().keys().filter(func(k: String) -> bool: return not k.begins_with("_"))


func _story_chases() -> Array:
	return (PoliceText.node("fugas") as Dictionary).keys().filter(func(k: String) -> bool: return not k.begins_with("_"))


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
## Análise das evidências (data/narrative/analise.json): cada prova tem exame, cada detalhe existe no modelo (ou na
## gravação) e cada pergunta tem resposta com o que o caso oferece. Conclusão que ninguém comenta é conclusão inútil.
func _check_analysis() -> void:
	var data := CaseFiles.data()
	var in_case := {}
	for c: Dictionary in data.casos:
		_expect(MissionManager.missions.has(str(c.missao)), "caso %s: missão '%s' não existe" % [c.id, c.missao])
		_expect(str(c.get("titulo", "")) != "", "caso %s: sem título" % c.id)
		for ev: String in c.evidencias:
			_expect(GameState.items_db.has(ev), "caso %s: evidência '%s' não existe em items.json" % [c.id, ev])
			_expect(not in_case.has(ev), "evidência '%s' em dois casos" % ev)
			_expect((data.exames as Dictionary).has(ev), "evidência '%s' sem exame" % ev)
			in_case[ev] = str(c.id)
	for ev: String in data.exames:
		var e: Dictionary = data.exames[ev]
		_expect(in_case.has(ev), "exame de '%s', que não é de caso nenhum" % ev)
		var ids: Array[String] = []
		for p: Dictionary in CaseFiles.points(ev, true):
			var where := "%s:%s" % [ev, p.id]
			_expect(not ids.has(str(p.id)), "%s: detalhe repetido" % where)
			ids.append(str(p.id))
			_expect(str(p.get("titulo", "")) != "" and str(p.titulo).length() <= MAX_NOTE_TITLE, "%s: título vazio ou longo demais para a ficha" % where)
			_expect(str(p.get("texto", "")) != "" and str(p.texto).length() <= MAX_LINE, "%s: texto vazio ou longo demais" % where)
		_expect(ids.size() >= 2, "%s: exame com menos de dois detalhes" % ev)
		match str(e.get("tipo", "")):
			"objeto":
				if not _expect(EvidenceModels.VIEW.has(e.modelo), "%s: modelo '%s' sem enquadramento" % [ev, e.modelo]):
					continue
				var model := EvidenceModels.build_close(str(e.modelo))
				var marks: Dictionary = model.get_meta("pontos", {})
				_expect(_same_ids(marks.keys(), ids), "%s: detalhes do modelo %s, no texto %s" % [ev, str(marks.keys()), str(ids)])
				for id: String in marks:
					var m: Array = marks[id]
					_expect(m.size() == 4 and is_equal_approx((m[1] as Vector3).length(), 1.0) and (m[3] as Vector2).x > 0.0, "%s:%s: marca mal definida" % [ev, id])
				model.free()
			"video":
				_expect(_same_ids(RecordingScene.WINDOWS.keys(), ids), "%s: detalhes da gravação %s, no texto %s" % [ev, str(RecordingScene.WINDOWS.keys()), str(ids)])
			"relato":
				_expect(str(e.get("quem", "")) != "" and str(e.get("onde", "")) != "", "%s: relato sem quem ou onde" % ev)
				for s: Dictionary in e.trechos:
					_expect(str(s.get("fala", "")) != "" and (s.has("id") or str(s.get("comentario", "")) != ""), "%s: trecho sem fala ou sem o que dizer dela" % ev)
					_check_condition_flags(s.get("se"), ev)
			_:
				_expect(false, "%s: tipo de exame desconhecido '%s'" % [ev, e.get("tipo", "")])
	var read := _flags_read()
	var known := {}
	for q: Dictionary in data.deducoes:
		_expect(not known.has(q.id), "pergunta '%s' repetida" % q.id)
		known[q.id] = true
		_expect(str(q.pergunta).ends_with("?") and str(q.titulo).length() <= MAX_NOTE_TITLE and str(q.conclusao).length() <= MAX_LINE, "pergunta '%s': texto vazio ou longo demais" % q.id)
		_expect(int(q.get("xp", 0)) > 0 and not (q.liga as Array).is_empty(), "pergunta '%s': sem recompensa ou sem resposta" % q.id)
		_expect(read.has(str(q.flag)), "pergunta '%s': ninguém no jogo comenta a conclusão ('%s')" % [q.id, q.flag])
		var keys: Array = (q.abre as Array).duplicate()
		for p: Array in q.liga:
			_expect(p.size() == 2 and p[0] != p[1], "pergunta '%s': par inválido %s" % [q.id, str(p)])
			keys.append_array(p)
		for k: String in keys:
			if k.begins_with(CaseFiles.DEDUCTION):
				_expect(known.has(k.trim_prefix(CaseFiles.DEDUCTION)), "pergunta '%s' depende de '%s', que não vem antes" % [q.id, k])
			else:
				var ev := k.get_slice(":", 0)
				_expect(in_case.get(ev, "") == q.caso, "pergunta '%s': '%s' não é deste caso" % [q.id, k])
				_expect(not k.contains(":") or CaseFiles.points(ev, true).any(func(p: Dictionary) -> bool: return p.id == k.get_slice(":", 1)), "pergunta '%s': '%s' não existe" % [q.id, k])
	_expect((data.erros as Array).size() >= 2, "faltam comentários para quando a ligação não encaixa")


func _same_ids(a: Array, b: Array) -> bool:
	var x := a.duplicate()
	var y := b.duplicate()
	x.sort()
	y.sort()
	return str(x) == str(y)


## Flags que alguma fala consulta.
func _flags_read() -> Dictionary:
	var out := {}
	for did: String in DialogueManager.dialogues.keys():
		var lines: Dictionary = DialogueManager.dialogues[did].get("lines", {})
		for lid: String in lines:
			for b: Dictionary in (lines[lid] as Dictionary).get("branch", []):
				for c: Dictionary in (b["if"] if b.get("if") is Array else [b.get("if", {})]):
					out[str(c.get("flag", ""))] = true
	return out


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
			for who: String in line.get("moods", {}):
				_expect(DialogueManager.characters.has(who), "%s: expressão para '%s', que não existe em characters.json" % [where, who])
				_expect(FaceRig.has_mood(str(line.moods[who])), "%s: expressão '%s' não existe em expressoes.json" % [where, line.moods[who]])
			_expect(str(line.get("shot", "")) in ["", "wide", "close"], "%s: plano desconhecido '%s'" % [where, line.get("shot", "")])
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


## Todo som citado pelo nome no código tem arquivo (música, interface e efeitos).
func _check_sounds() -> void:
	var rx := RegEx.create_from_string("play_(ui|sfx|sfx_3d|music)\\(\"([a-z0-9_]+)\"\\s*[,)]")
	var found := {}
	var dirs: Array[String] = ["res://src"]
	while not dirs.is_empty():
		var dir: String = dirs.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			dirs.append(dir.path_join(sub))
		for file in DirAccess.get_files_at(dir):
			if file.ends_with(".gd"):
				for m in rx.search_all(FileAccess.get_file_as_string(dir.path_join(file))):
					found[{"ui": "ui_", "music": "music_"}.get(m.get_string(1), "") + m.get_string(2)] = file
	_expect(found.size() > 15, "só %d sons citados no código: a busca quebrou?" % found.size())
	for s: String in found:
		_expect(_audio_exists(s), "%s: som inexistente '%s'" % [found[s], s])
	for d: Dictionary in Util.load_json(SpotSounds.FILE).sons:
		var where := "sons.json, %s" % d.get("id", "?")
		for s: String in d.som:
			_expect(_audio_exists(s), "%s: som inexistente '%s'" % [where, s])
		for k: String in d:
			_expect(k in ["id", "som", "de", "cada", "horas", "entre", "altura", "db", "unidade", "tom", "chuva", "bairro"], "%s: chave desconhecida '%s'" % [where, k])
		_expect(float(d.cada[0]) > 0.0 and float(d.cada[0]) <= float(d.cada[1]) and float(d.entre[0]) < float(d.entre[1]), "%s: faixa trocada" % where)
		var from := String(d.de).split(":")
		match from[0]:
			"peca": _expect(PieceBuilder.FEET.has(from[1]), "%s: peça desconhecida '%s'" % [where, from[1]])
			"posto": _expect(Trades.data().oficios.has(from[1]), "%s: ofício desconhecido '%s'" % [where, from[1]])
			_: _expect(from[0] in ["largo", "agua"], "%s: origem desconhecida '%s'" % [where, from[0]])
	for id: String in Arsenal.data().equipamentos:
		for key: String in ["som", "som_recarga"]:
			var snd := String(Arsenal.item(id).get(key, ""))
			_expect(snd == "" or _audio_exists(snd), "equipamento %s: som inexistente '%s'" % [id, snd])


## Todo teste está em run_all.sh e, quando ele divide os casos em grupos, nenhum caso ficou de fora.
func _check_battery() -> void:
	var script := FileAccess.get_file_as_string("res://tests/run_all.sh")
	for file in DirAccess.get_files_at("res://tests"):
		if not file.ends_with("_test.tscn"):
			continue
		var name := file.trim_suffix("_test.tscn")
		var named := {}
		var whole := false
		var found := false
		for m in RegEx.create_from_string("(?m)^(?:LIMITE=\\d+ +)?teste +\\S+ +%s\\b *(.*)$" % name).search_all(script):
			found = true
			whole = whole or m.get_string(1) == ""
			for word in m.get_string(1).split(" ", false):
				named[word] = true
		_expect(found, "run_all.sh não roda %s" % file)
		var consts: Dictionary = (load("res://tests/%s_test.gd" % name) as GDScript).get_script_constant_map()
		if whole or not consts.has("CASES"):
			continue
		for c: String in consts.CASES:
			_expect(named.has(c), "run_all.sh: o caso '%s' de %s ficou de fora" % [c, file])


## Expressões do rosto (data/narrative/expressoes.json): só controles que o FaceRig conhece, valores
## entre −1 e 1, e toda pose com uma expressão que existe.
func _check_faces() -> void:
	var d := FaceRig.data()
	_expect((d.humores as Dictionary).has("neutro"), "expressoes.json: falta 'neutro'")
	for id: String in d.humores:
		for k: String in d.humores[id]:
			var v := float(d.humores[id][k])
			if k in ["pisca", "inquieto"]:
				_expect(v > 0.0 and v <= 3.0, "expressão %s: '%s' fora de 0..3 (%.2f)" % [id, k, v])
			else:
				_expect(k in FaceRig.CONTROLS, "expressão %s: controle desconhecido '%s'" % [id, k])
				_expect(absf(v) <= 1.0, "expressão %s: '%s' fora de −1..1 (%.2f)" % [id, k, v])
	for pose: String in d.poses:
		_expect(pose == "armado" or pose in HumanoidRig.UPPER_POSES + HumanoidRig.FULL_POSES, "expressoes.json: pose desconhecida '%s'" % pose)
		_expect(FaceRig.has_mood(str(d.poses[pose])), "expressoes.json: pose '%s' com expressão inexistente '%s'" % [pose, d.poses[pose]])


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
	for key: String in ["aceite", "aceite_a_pe", "resposta_recusa", "sem_resposta", "pedir", "nada", "encerrar", "encerrado", "expirou", "desistir"]:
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
	_check_stolen_car(data.tipos.carro_furtado)
	_check_crash(data.tipos.batida)


## O carro com queixa: cada história por trás dela tem um caso e um jeito de a Central contar, e cada desfecho, uma despedida.
func _check_stolen_car(t: Dictionary) -> void:
	var here := "chamado 'carro_furtado'"
	var told := {}
	for s: Dictionary in t.historias:
		for truth: String in s.serve:
			told[truth] = true
		_check_lines([s.texto], "%s: história '%s'" % [here, s.id])
	var cases := {}
	for c: Dictionary in t.casos:
		cases[c.queixa] = true
		_expect(told.has(c.queixa), "%s: ninguém conta o caso '%s'" % [here, c.id])
	for truth: String in ["engano", "parente", "comprou", "furto"]:
		_expect(cases.has(truth), "%s: sem caso para a queixa '%s'" % [here, truth])
	for d: Dictionary in t.donos:
		_check_lines([d.feliz, d.triste], "%s: quem deu a queixa, '%s'" % [here, d.id])
	for key: String in ["dicas", "achou", "achou_central", "perdeu", "outra_placa"]:
		_check_lines(t[key], "%s: %s" % [here, key])
	for o: String in t.desfechos:
		_expect(t.encerramento.has(o), "%s: ninguém se despede depois de '%s'" % [here, o])
	for key: String in t.encerramento:
		_expect((t.encerramento[key] as Dictionary).has("central"), "%s: a Central não responde a '%s'" % [here, key])
		for who: String in t.encerramento[key]:
			_check_lines(t.encerramento[key][who], "%s: despedida '%s'" % [here, key])


## A batida entre dois carros: em cada caso, o que os três contam, o que se vê e onde, e que nada do que Ventura diz fica
## comprido demais, quaisquer que sejam as pistas que ele olhou.
func _check_crash(t: Dictionary) -> void:
	var here := "chamado 'batida'"
	var by_day := 0
	for c: Dictionary in t.casos:
		var at := "%s, caso '%s'" % [here, c.id]
		by_day += int(not bool(c.get("noite", false)))
		_expect(c.culpa in ["a", "b", "ambos"] and c.frente in ["a", "b"], "%s: culpa '%s', na frente '%s'" % [at, c.culpa, c.frente])
		for k: String in ["a", "b"]:
			for id: String in c.carros[k]:
				_expect(not VehicleCatalog.model(id).is_empty(), "%s: não existe o carro '%s'" % [at, id])
			_expect((c.pose[k] as Array).size() == 2 and (c.amassado[k] as Array).size() == 2, "%s: falta dizer como ficou o carro %s" % [at, k])
			_check_lines([c.conta[k], c.pergunta[k], c.detalhe[k]], "%s: o que conta %s" % [at, k])
			_check_lines(c.gritos[k], "%s: o que grita %s" % [at, k])
		_check_lines([c.conta.testemunha, c.admite], at)
		var ids := {}
		for p: Dictionary in c.pistas:
			ids[p.id] = true
			_check_lines([p.olhar, p.ve, p.prova], "%s: pista '%s'" % [at, p.id])
			var where := String(p.onde)
			_expect(where == "asfalto" or where.get_slice(":", 0) in ["a", "b"] and CallCrash.ANCHORS.has(where.get_slice(":", 1)), "%s: pista em '%s'" % [at, where])
			for q: Dictionary in c.pistas:
				for who: String in t.acusa:
					var said := "%s, e %s. %s" % [p.prova, q.prova, t.acusa[who]]
					_expect(p == q or said.length() <= MAX_LINE, "%s: com '%s' e '%s' a fala tem %d letras" % [at, p.id, q.id, said.length()])
		_expect(ids.size() == (c.pistas as Array).size() and ids.size() > CallCrash.PROOF, "%s: %d pistas" % [at, ids.size()])
	_expect(by_day >= 3, "%s: só %d casos de dia" % [here, by_day])
	for key: String in ["ferido_fala", "socorrista", "duvida", "revolta", "revolta_meio", "so_eu", "recado", "empurrao", "acabou_mal", "ninguem_perguntou", "guincho", "bateu_de_novo"]:
		_check_lines(t[key], "%s: %s" % [here, key])
	_check_lines([t.silencio, t.silencio_so, t.so_de_ouvir, t.pericia.fala, t.pericia.fecho] + t.pericia.reacao, "%s: a decisão" % here)
	for o: String in ["justa", "chute", "errada"]:
		_check_lines(t.fecho[o], "%s: fecho '%s'" % [here, o])
	for who: String in ["bem", "a", "b"]:
		_check_lines([t.corpo[who].a, t.corpo[who].b], "%s: quem se machucou, '%s'" % [here, who])
	for extra: String in ["socorro", "descaso", "bateu_de_novo"]:
		_expect((t.extras as Dictionary).has(extra) and String(t.extras[extra].registro) != "", "%s: sem a consequência '%s'" % [here, extra])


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
		if ch.has("requires"):
			_expect(MissionManager.missions.has(str(ch.requires)), "capítulo '%s' exige missão inexistente '%s'" % [ch.get("id", "?"), ch.requires])


# ------------------------------------------------------------------ mapa
func _check_layout(layout: CityLayout) -> void:
	var ids := {}
	for def: Dictionary in layout.npcs:
		var id := str(def.get("id", ""))
		_expect(id != "" and not ids.has(id), "NPC sem id ou repetido: '%s'" % id)
		ids[id] = true
		_expect(DialogueManager.characters.has(str(def.get("character", ""))), "NPC '%s' usa personagem inexistente '%s'" % [id, def.get("character", "")])
		_expect(WorldRegistry.get_entity(id) != null, "NPC '%s' não foi criado no mundo" % id)
		var hours: Array = def.get("hours", [0, 24])
		_expect(hours.size() == 2 and float(hours[0]) >= 0.0 and float(hours[0]) < float(hours[1]) and float(hours[1]) <= 24.0, "NPC '%s': horário %s" % [id, hours])
		var says: Array = def.get("barks", [])
		_check_lines(says.map(func(b: Variant) -> String: return str(b[0]) if b is Array else str(b)), "falas de '%s'" % id)
		for b: Variant in says:
			_check_condition_flags(b[1] if b is Array else null, "falas de '%s'" % id)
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
		for link: String in ["after", "next_mission"]:
			if m.has(link):
				_expect(MissionManager.missions.has(str(m[link])), "%s: '%s' cita missão inexistente '%s'" % [mid, link, m[link]])
		if m.has("offer"):
			_expect(WorldRegistry.has_target(str(m.offer.get("target", ""))) and str(m.offer.get("text", "")) != "", "%s: 'offer' sem lugar ou texto" % mid)
			_expect(m.offer.has("if"), "%s: 'offer' sem condição apareceria para sempre" % mid)
			_check_condition_flags(m.offer.get("if"), "%s/offer" % mid)
			_expect(str(m.objectives[0].get("type", "")) == "cinematic", "%s: missão oferecida na rua precisa abrir com uma cinemática" % mid)
		for s: String in (m.get("setups", {}) as Dictionary):
			for part: String in ["enter", "leave"]:
				_check_actions(m.setups[s].get(part, []), "%s/cenário %s.%s" % [mid, s, part])
		for c: String in (m.get("conversas", {}) as Dictionary):
			_check_trip_talk(m.conversas[c], "%s/conversa %s" % [mid, c])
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
					if obj.has("car"):
						var car := WorldRegistry.get_entity(str(obj.car)) as Vehicle
						_expect(car != null and car.drivable, "%s: 'car' precisa ser uma viatura que dá para dirigir ('%s')" % [where, obj.car])
				"collect":
					for t: Variant in obj.get("targets", []):
						_expect(GameState.items_db.has(str(t)), "%s: evidência '%s' não existe em items.json" % [where, t])
						_expect(WorldRegistry.get_entity(str(t)) != null or _given_by_dialogue(str(t)),
							"%s: evidência '%s' não está no mapa nem é dada por um diálogo" % [where, t])
					if obj.has("area"):
						_expect(WorldRegistry.has_target(str(obj["area"])), "%s: área '%s' não existe no mapa" % [where, obj["area"]])
				"watch":
					_expect(str(obj.get("watch", "")) in _watches(), "%s: vigia inexistente '%s'" % [where, obj.get("watch", "")])
				"chase":
					_expect(str(obj.get("chase", "")) in _story_chases(), "%s: perseguição inexistente '%s'" % [where, obj.get("chase", "")])
				"confront":
					_expect(str(obj.get("operation", "")) in _operations(), "%s: operação inexistente '%s'" % [where, obj.get("operation", "")])
					_expect(obj_ids.has(str(obj.get("retry", ""))), "%s: 'retry' precisa ser um objetivo anterior ('%s')" % [where, obj.get("retry", "")])
					_check_actions([obj.get("retry_at", {})], where + ".retry_at")
			if obj.has("setup"):
				_expect((m.get("setups", {}) as Dictionary).has(str(obj.setup)), "%s: cenário inexistente '%s'" % [where, obj.setup])
			if obj.has("requires"):
				_check_condition_flags(obj["requires"], where)
			for key: String in ["on_start", "on_complete", "on_retry"]:
				_check_actions(obj.get(key, []), "%s.%s" % [where, key])
			for npc_id: String in (obj.get("npc_dialogues", {}) as Dictionary).keys():
				_expect(WorldRegistry.get_entity(npc_id) != null, "%s: npc_dialogues cita NPC inexistente '%s'" % [where, npc_id])
				var nd: Variant = obj["npc_dialogues"][npc_id]
				var did := str(nd.get("dialogue", "")) if nd is Dictionary else str(nd)
				_expect(DialogueManager.has_dialogue(did), "%s: npc_dialogues cita diálogo inexistente '%s'" % [where, did])
				if nd is Dictionary:
					_check_condition_flags(nd.get("if"), where)
					_check_actions(nd.get("then", []), "%s.npc_dialogues.%s" % [where, npc_id])
				if nd is Dictionary and (nd as Dictionary).has("evidence"):
					_expect(GameState.items_db.has(str(nd["evidence"])), "%s: npc_dialogues cita evidência inexistente '%s'" % [where, nd["evidence"]])
		for entry: Variant in m.get("summary_flags", []):
			if entry is Dictionary:
				_expect(flags_set.has(str(entry.get("flag", ""))), "%s: resumo usa a flag '%s', que nenhum dado define" % [mid, entry.get("flag", "")])


## Conversa que o parceiro puxa pelo caminho: [[quem, fala, condição (opcional)], …]. Sem a parte que depende de escolha
## ainda sobra conversa.
func _check_trip_talk(lines: Array, where: String) -> void:
	_expect(lines.any(func(l: Array) -> bool: return l.size() < 3), "%s: toda ela depende de condição" % where)
	for l: Array in lines:
		_expect(DialogueManager.characters.has(str(l[0])), "%s: personagem inexistente '%s'" % [where, l[0]])
		_check_lines([l[1]], where)
		if l.size() > 2:
			_check_condition_flags(l[2], where)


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


func _trip_talks() -> Dictionary:
	var all := {}
	for mid: String in MissionManager.missions:
		all.merge(MissionManager.missions[mid].get("conversas", {}))
	return all


func _check_actions(actions: Array, where: String) -> void:
	for a: Dictionary in actions:
		var kind := str(a.get("action", ""))
		if not _expect(kind in STATE_ACTIONS or kind in WORLD_ACTIONS, "%s: ação desconhecida '%s'" % [where, kind]):
			continue
		if a.has("if"):
			_check_condition_flags(a["if"], where)
		match kind:
			"confront":
				_expect(str(a.get("id", "")) in _operations(), "%s: operação inexistente '%s'" % [where, a.get("id", "")])
			"watch":
				_expect(str(a.get("id", "")) in _watches(), "%s: vigia inexistente '%s'" % [where, a.get("id", "")])
			"chase":
				_expect(str(a.get("id", "")) in _story_chases(), "%s: perseguição inexistente '%s'" % [where, a.get("id", "")])
			"prensa":
				_expect(WorldRegistry.get_entity(str(a.get("id", ""))) is PressLine and str(a.get("modo", "")) in ["tampa", "fila", "parada", "abrir", "nova"],
					"%s: máquina ou modo inexistente (%s, %s)" % [where, a.get("id", ""), a.get("modo", "")])
				_expect(not a.has("quem") or WorldRegistry.get_entity(str(a.quem)) is NPC, "%s: '%s' não é ninguém" % [where, a.get("quem", "")])
			"teleport_player":
				_expect(a.has("pos") or WorldRegistry.has_target(str(a.get("target", ""))), "%s: teletransporte para lugar inexistente '%s'" % [where, a.get("target", "")])
				_check_ground(a, where)
			"partner":
				_expect(not a.has("id") or WorldRegistry.get_entity(str(a.id)) is NPC, "%s: parceiro inexistente '%s'" % [where, a.get("id", "")])
			"conversa":
				_expect(not a.has("id") or _trip_talks().has(str(a.id)), "%s: conversa inexistente '%s'" % [where, a.get("id", "")])
			"npc", "door", "siren", "vehicle":
				_check_ground(a, where)
				for k: String in ["pose", "arrive_pose"]:
					_expect(str(a.get(k, "idle")) in ["", "idle"] + HumanoidRig.UPPER_POSES + HumanoidRig.FULL_POSES, "%s: pose desconhecida '%s'" % [where, a.get(k, "")])
				for k: String in ["leva", "solta"]:
					_expect(not a.has(k) or str(a[k]) in HandProp.HELD + HandProp.LOADS, "%s: objeto desconhecido '%s'" % [where, a.get(k, "")])
				_expect(not a.has("mood") or str(a.mood) == "" or FaceRig.has_mood(str(a.mood)), "%s: expressão inexistente '%s'" % [where, a.get("mood", "")])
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


## Lugares de uma ação: [x, z], ou ao lado de alguém que existe ({"entity", "offset"}).
func _check_ground(a: Dictionary, where: String) -> void:
	for v: Variant in [a.get("place"), a.get("pos"), a.get("face")] + a.get("walk", []):
		if v is Array:
			_expect((v as Array).size() == 2, "%s: lugar no chão deve ter 2 números %s" % [where, str(v)])
		elif v is Dictionary:
			_check_point(v, where)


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
			_check_condition_flags(s.get("if"), where)
			_expect(not (s.get("actions", []) as Array).any(func(a: Dictionary) -> bool: return a.has("ao_continuar")), "%s: 'ao_continuar' só vale em missão" % where)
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


# ------------------------------------------------------------------ confrontos e operações
## Confrontos (data/police/confronto.json e equipamentos.json): perfis com arma que existe e números
## completos, falas dentro do tamanho, jeitos de conversar com efeito para cada temperamento.
func _check_confronts() -> void:
	var c: Dictionary = PoliceText.node("confronto")
	var guns: Dictionary = Arsenal.data().equipamentos
	for role: String in (c.perfis as Dictionary):
		var p: Dictionary = c.perfis[role]
		for g: String in p.arma:
			_expect(guns.has(g), "confronto.json: perfil '%s' usa equipamento inexistente '%s'" % [role, g])
		for k: String in ["coragem", "vida", "pontaria", "rajada", "pausa", "reacao"]:
			_expect(p.has(k), "confronto.json: perfil '%s' sem '%s'" % [role, k])
	for id: String in guns:
		var g: Dictionary = guns[id]
		for k: String in ["som", "som_recarga"]:
			_expect(str(g[k]) == "" or _audio_exists(str(g[k])), "equipamentos.json: '%s' usa som inexistente '%s'" % [id, g[k]])
	for group: String in ["falas", "parceiro", "ventura"]:
		for key: String in (c[group] as Dictionary):
			_check_lines(c[group][key], "confronto.json: %s/%s" % [group, key], 90)
	var talk: Dictionary = c.impasse
	_check_lines(talk.abertura, "confronto.json: impasse/abertura")
	_check_lines(talk.explode, "confronto.json: impasse/explode")
	for part: String in ["sinais", "cede", "resiste", "piora", "aceita"]:
		for temper: String in ["medo", "orgulho", "calmo"]:
			_check_lines((talk[part] as Dictionary).get(temper, []), "confronto.json: impasse/%s/%s" % [part, temper])
	for way: String in (talk.jeitos as Dictionary):
		_check_way(talk.jeitos[way], "confronto.json: jeito '%s'" % way)
	for temper: String in ["medo", "orgulho", "calmo"]:
		var best := (talk.jeitos as Dictionary).values().reduce(func(m: float, w: Dictionary) -> float: return maxf(m, float(w.efeito[temper][0])), 0.0) as float
		_expect(best >= 0.36, "confronto.json: nenhum jeito funciona bem com temperamento '%s'" % temper)
	for key: String in (c.consequencias as Dictionary):
		if key != "_doc":
			_check_outcome(c.consequencias[key], "confronto.json: consequência '%s'" % key)


## Ao volante (data/police/direcao.json): falas de quem está a pé, do rádio e os desfechos.
func _check_driving() -> void:
	for path: String in ["quase", "esbarrao", "queda", "plateia", "ventura/socorro", "ventura/radio", "central/socorro", "central/fuga",
			"vitima", "vitima_f", "plateia_batida", "ventura/batida_chamado", "central/batida_chamado", "central/batida_fuga",
			"apoio/viatura", "apoio/ambulancia", "fuga/plateia", "fuga/ventura/socorro", "fuga/ventura/radio", "fuga/central/socorro",
			"fuga/central/fuga", "caiu/plateia", "caiu/ventura/socorro", "caiu/ventura/radio", "caiu/central/socorro", "caiu/central/fuga"]:
		_check_lines(PoliceText.node("direcao/" + path), "direcao.json: %s" % path)
	for key: String in ["desce", "desce_parado", "desce_sirene", "tonto", "fala", "fala_parado", "fala_sirene", "gesto", "perguntar",
			"tonto_responde", "assumir", "registrar", "empurrar", "empurrar_sirene", "guincho"]:
		_check_lines(PoliceText.node("direcao/batida/" + key), "direcao.json: batida/%s" % key)
	for key: String in ["perguntar", "assumir", "registrar", "empurrar", "empurrar_sirene"]:
		_check_lines(PoliceText.node("direcao/ventura/batida_" + key), "direcao.json: ventura/batida_%s" % key)
	for key: String in ["perigosa", "socorreu", "socorreu_grave", "fugiu", "socorreu_fuga", "seguiu_fuga", "socorreu_caiu", "deixou_caiu", "batida_assumiu",
			"batida_pagou", "batida_telefone", "batida_registrou", "batida_empurrou", "batida_chamado", "batida_fugiu", "imprudente", "bateu_viatura", "bateu_ambulancia"]:
		var c: Variant = PoliceText.node("direcao/consequencias/" + key)
		if _expect(c is Dictionary, "direcao.json: sem consequência '%s'" % key):
			_check_outcome(c, "direcao.json: consequência '%s'" % key)
	for cause: Accident.Cause in Accident.Cause.values():
		_expect(PoliceText.node("direcao/consequencias/" + String(Accident.HELPED[cause])) != null
			and PoliceText.node("direcao/consequencias/" + String(Accident.LEFT[cause])) != null, "Accident: desfecho sem consequência para a causa %d" % cause)
	var words := RegEx.create_from_string(CAR_TALK)
	for part: String in ["esbarrao", "queda", "plateia", "ventura", "central", "vitima", "vitima_f", "fuga", "caiu", "batida", "consequencias"]:
		_check_both(PoliceText.node("direcao/" + part), "direcao.json: " + part, words)
	_check_leave()


## De folga, ao volante do carro dele, há o que dizer em cada situação, e ninguém fala de viatura, farda nem corporação.
func _check_leave() -> void:
	var rx := RegEx.create_from_string(DUTY_TALK)
	GameState.off_duty = true
	for path: String in ["quase", "esbarrao", "queda", "plateia", "plateia_batida", "ventura/socorro", "ventura/radio", "ventura/batida_perguntar",
			"ventura/batida_assumir", "ventura/batida_registrar", "ventura/batida_empurrar", "central/socorro", "central/fuga", "central/batida_fuga",
			"vitima", "vitima_f", "batida/desce", "batida/desce_parado", "batida/tonto", "batida/fala", "batida/fala_parado", "batida/gesto",
			"batida/perguntar", "batida/tonto_responde", "batida/assumir", "batida/registrar", "batida/empurrar", "batida/guincho"]:
		for what: String in [PoliceText.CAR, PoliceText.MOTO]:
			var lines := PoliceText.fitting(PoliceText.node("direcao/" + path), what)
			_expect(not lines.is_empty(), "direcao.json: %s: nada a dizer na folga (%s)" % [path, what])
			for t in lines:
				_expect(rx.search(t) == null, "direcao.json: %s: de folga, diz '%s'" % [path, t])
	for key: String in ["perigosa", "socorreu", "socorreu_grave", "fugiu", "batida_pagou", "batida_telefone", "batida_registrou", "batida_empurrou",
			"batida_fugiu", "imprudente"]:
		for what: String in [PoliceText.CAR, PoliceText.MOTO]:
			var note := PoliceText.version(PoliceText.node("direcao/consequencias/%s/registro" % key), what)
			_expect(note != "" and rx.search(note) == null, "direcao.json: '%s' na folga: '%s'" % [key, note])
	GameState.off_duty = false


## O quadro de chaves (data/vehicles/garagem.json): cada veículo existe, guardado no meio-fio do plantão, e a patente que o
## libera também. O padrão é livre para todos: quem nunca escolheu sai com ele.
func _check_garage(entities: WorldEntities, layout: CityLayout) -> void:
	var ranks := GameState.RANKS.map(func(r: Dictionary) -> String: return r.name)
	var ids := Garage.fleet().map(func(it: Dictionary) -> String: return it.id)
	var first := entities.vehicle(str(Garage.item(str(Garage.data().padrao)).get("veiculo", "")))
	if not _expect(first != null and Garage.item(Garage.data().padrao).patente == "", "garagem.json: o padrão não existe ou pede patente"):
		return
	for it: Dictionary in Garage.fleet():
		var where := "garagem.json: '%s'" % it.id
		_expect(ids.count(it.id) == 1, "%s: repetido" % where)
		_expect(it.patente == "" or it.patente in ranks, "%s: patente '%s' não existe" % [where, it.patente])
		_expect(str(it.nome) != "" and it.artigo in ["o", "a"] and str(it.texto) != "" and str(it.texto).length() <= MAX_CARD, "%s: nome, artigo ou texto" % where)
		var v := entities.vehicle(it.veiculo)
		if _expect(v != null, "%s: veículo '%s' não está no mapa" % [where, it.veiculo]):
			_expect(v.drivable and not v.visible and v.has_siren(), "%s: '%s' tem de ser da polícia, de dirigir e começar guardado" % [where, it.veiculo])
			_expect(v.position.distance_to(first.position) < 0.5, "%s: '%s' não espera no meio-fio do plantão" % [where, it.veiculo])
	_expect(Garage.yards(layout).size() == Garage.bases().size(), "garagem.json: há base com 'patio' que não está no mapa")
	for base: Dictionary in Garage.bases():
		var where := "garagem.json: base '%s'" % base.id
		_expect(Garage.bases().filter(func(b: Dictionary) -> bool: return b.id == base.id).size() == 1 and str(base.nome) != "", "%s: repetida ou sem nome" % where)
		if not _expect(layout.anchors.has(base.quadro) and layout.anchors.has(base.saida), "%s: quadro ou vaga de saída não está no mapa" % where):
			continue
		var slot: Vector3 = (layout.anchors[base.saida] as Transform3D).origin
		_expect(slot.distance_to((layout.anchors[base.quadro] as Transform3D).origin) < BOARD_TO_SLOT, "%s: a vaga de saída fica longe do quadro" % where)
		for id: String in entities.vehicles:
			_expect(entities.vehicle(id).home().distance_to(slot) > SLOT_CLEAR, "%s: '%s' mora na vaga de saída" % [where, id])
		for place: Array in _story_places():
			_expect(Vector2(slot.x, slot.z).distance_to(place[1]) > SLOT_CLEAR, "%s: %s põe algo na vaga de saída" % [where, place[0]])


## Tudo o que missões e cinemáticas põem no chão: [[onde está escrito, Vector2(x, z)], …].
func _story_places() -> Array:
	var out: Array = []
	for source: Dictionary in [MissionManager.missions, cinematics]:
		for id: String in source:
			_gather_places(source[id], id, out)
	return out


func _gather_places(v: Variant, where: String, out: Array) -> void:
	if v is Array:
		for x: Variant in v:
			_gather_places(x, where, out)
	elif v is Dictionary:
		for k: String in v:
			if k in ["place", "pos"] and v[k] is Array:
				out.append([where, Vector2(float(v[k][0]), float((v[k] as Array).back()))])
			else:
				_gather_places(v[k], where, out)


## Quantos carros há na rua em cada hora, e quais (data/world/transito.json).
func _check_traffic() -> void:
	var d: Dictionary = Util.load_json(Traffic.DATA)
	for key: String in ["movimento", "motos"]:
		var hours: Array = d.get(key, [])
		_expect(hours.size() == 24, "transito.json: '%s' tem %d horas" % [key, hours.size()])
		_expect(hours.all(func(x: float) -> bool: return x > 0.0 and x <= 2.0), "transito.json: '%s' com valor fora de 0 a 2" % key)
	for when: String in ["dia", "noite"]:
		var mix: Dictionary = d.mistura[when]
		for kind: String in mix:
			_expect(VehicleCatalog.has_model(kind) and float(mix[kind]) > 0.0, "transito.json: mistura/%s: '%s'" % [when, kind])
		_expect(mix.keys() == (d.mistura.dia as Dictionary).keys(), "transito.json: mistura/%s não tem os mesmos modelos que a do dia" % when)
		_expect(mix.keys().any(VehicleCatalog.is_moto), "transito.json: mistura/%s sem motos" % when)


## Mandar um carro encostar (data/police/transito.json) e o que identifica cada carro da rua: placa, cor, quem dirige.
func _check_stops() -> void:
	var drawn: Array = Util.load_json("res://data/vehicles/placas.json")
	var seen := {}
	for t: String in drawn:
		seen[t] = true
	_expect(seen.size() == VehicleCatalog.PLATES and drawn.size() == VehicleCatalog.PLATES,
		"placas.json: %d placas diferentes em %d; rode tools/vehicles/gen_liveries.py placas" % [seen.size(), drawn.size()])
	_expect(VehicleCatalog.PAINT_NAMES.size() == VehicleCatalog.PAINTS.size() and VehicleCatalog.PAINTS.size() <= VehicleCatalog.PAINT_SLOTS,
		"VehicleCatalog: %d nomes para %d cores" % [VehicleCatalog.PAINT_NAMES.size(), VehicleCatalog.PAINTS.size()])
	for kind: String in VehicleCatalog.models():
		var m: Dictionary = VehicleCatalog.model(kind)
		_expect(str(m.get("type", "")) != "" and str(m.get("ending", "")) in ["o", "a"], "modelos.json: '%s' sem 'type' ou 'ending'" % kind)
	for pair: Array in [["viatura", "oficiais"], ["ambulancia", "socorristas"]]:
		var list: Array = PoliceText.node("apoio/" + String(pair[1]))
		_expect(list.map(func(d: Dictionary) -> String: return str(d.genero)) == Motorist.CREWS[pair[0]], "Motorist.CREWS não bate com apoio/%s" % pair[1])
	for h: int in Motorist.PER_THOUSAND:
		for what: String in ["titulo", "nota"]:
			_expect(CarFile.habit_text(h as Motorist.Habit, what) != "", "transito.json: costume %d sem '%s'" % [h, what])
	for path: String in ["ordem", "ordem_de_novo", "consulta", "gestos", "largado", "plateia", "a_pe/abertura", "a_pe/abertura_queixa", "a_pe/resposta",
			"a_pe/resposta_orgulho"]:
		_check_lines(PoliceText.node("transito/" + path), "transito.json: %s" % path)
	for outcome: String in ["orientou", "multou", "multou_sem_motivo", "liberou", "deixou_passar", "reteve", "reteve_furto", "suborno_recusou",
			"suborno_registrou", "suborno_aceitou", "largou", "nao_parou"]:
		var c: Variant = PoliceText.node("transito/consequencias/" + outcome)
		if _expect(c is Dictionary, "transito.json: sem consequência '%s'" % outcome):
			_check_outcome(c, "transito.json: consequência '%s'" % outcome)
	_check_both(PoliceText.node("transito"), "transito.json: ", RegEx.create_from_string(CAR_TALK))
	_check_chases()


## Cada lista de falas da parada serve a quem está de carro e a quem está de moto, e nada do que se diz a um motociclista
## fala em volante ou janela.
func _check_both(v: Variant, path: String, car_talk: RegEx) -> void:
	if v is Dictionary and (v as Dictionary).has(PoliceText.MOTO):
		_expect(car_talk.search(str(v[PoliceText.MOTO])) == null, "%s: fala em carro com quem está de moto: '%s'" % [path, v[PoliceText.MOTO]])
	elif v is Dictionary:
		for k: String in v:
			if not k in ["_doc", "chances", CarFile.HABITS[Motorist.Habit.PHONE]]:      # de moto, ninguém mexe no celular
				_check_both(v[k], path + "/" + k, car_talk)
	elif v is Array:
		for off: bool in [true, false]:
			GameState.off_duty = off
			for what: String in [PoliceText.CAR, PoliceText.MOTO]:
				_expect(not PoliceText.fitting(v, what).is_empty(), "%s: nada a dizer a quem está de %s" % [path, what])
			for t in PoliceText.fitting(v, PoliceText.MOTO):
				_expect(car_talk.search(t.replace("o carro do lado", "")) == null, "%s: fala em carro com quem está de moto: '%s'" % [path, t])
	elif v is String:
		_expect(car_talk.search(v) == null, "%s: fala em carro com quem está de moto: '%s'" % [path, v])


## A fuga de carro (transito.json/fuga): cada motivo tem chance, jeito de correr a pé e o que a pessoa conta depois.
func _check_chases() -> void:
	var here := "transito/fuga/"
	var chances: Dictionary = PoliceText.node(here + "chances")
	var whys: Array = chances.keys()
	for path: String in ["a_pe", "motivos"]:
		var d: Dictionary = PoliceText.node(here + path)
		_expect(d.keys().size() == whys.size() and d.has_all(whys), "transito.json: fuga/%s não tem os mesmos motivos que as chances" % path)
	for why: String in whys:
		_expect(float(chances[why]) > 0.0 and float(chances[why]) < 1.0, "transito.json: chance de fugir por '%s'" % why)
		_expect(float(PoliceText.node(here + "a_pe/" + why)) >= 0.0 and float(PoliceText.node(here + "a_pe/" + why)) < 1.0, "transito.json: fuga/a_pe/%s" % why)
		_check_lines(PoliceText.node(here + "motivos/" + why), "transito.json: fuga/motivos/%s" % why)
	for why: String in StopTalk.COMFORT:
		_expect(whys.has(why), "StopTalk.COMFORT: motivo '%s' não existe" % why)
		_check_lines(PoliceText.node(here + "ventura/acolher_" + why), "transito.json: fuga/ventura/acolher_%s" % why)
		_check_lines(PoliceText.node(here + "resposta/acolher_" + why), "transito.json: fuga/resposta/acolher_%s" % why)
	for key: String in ["ordem", "povo", "abertura", "abertura_bateu", "abertura_atropelou", "atropelou", "ventura/atropelou", "ventura/orientar", "rendeu", "cercado", "bateu", "achado", "central_dica"]:
		_check_lines(PoliceText.node(here + key), "transito.json: fuga/%s" % key)
	for key: String in ["inicio", "rumo", "perdeu", "de_novo", "vazio", "escapou", "desistiu", "fim", "a_pe"]:
		for who: String in ["radio", "central"]:
			_check_lines(PoliceText.node(here + "%s_%s" % [who, key]), "transito.json: fuga/%s_%s" % [who, key])
	for outcome: String in ["alcancou", "alcancou_batendo", "carro_escapou", "carro_vazio", "desistiu", "desistiu_risco"] \
			+ StopTalk.COMFORT.keys().map(func(w: String) -> String: return "acolheu_" + w):
		var c: Variant = PoliceText.node("transito/consequencias/fuga_" + outcome)
		if _expect(c is Dictionary, "transito.json: sem consequência 'fuga_%s'" % outcome):
			_check_outcome(c, "transito.json: consequência 'fuga_%s'" % outcome)


## O parceiro: todas as falas dentro do tamanho, uma opinião para cada desfecho, um conselho para cada chamado e conversas
## que dá para começar.
func _check_partner(layout: CityLayout) -> void:
	var p: Variant = PoliceText.node("parceiro")
	if not _expect(p is Dictionary, "parceiro.json ausente ou inválido"):
		return
	for part: String in ["menu", "carro", "pe", "direcao", "lugar", "clima", "chamado", "perseguicao", "dica"]:
		for key: String in (p[part] as Dictionary):
			_check_lines(p[part][key], "parceiro.json: %s/%s" % [part, key])
	_check_lines(p.corta, "parceiro.json: corta")
	_check_lines(p.retoma, "parceiro.json: retoma")
	for what: String in RideWatch.HOLD.keys() + ["batida", "batida_forte", "sinal", "susto"]:
		_expect((p.direcao as Dictionary).has(what), "parceiro.json: nada a dizer sobre '%s' ao volante" % what)
	var districts := {}
	for d: Dictionary in layout.districts:
		districts[String(d.id)] = true
	for id: String in (p.lugar as Dictionary):
		_expect(districts.has(id), "parceiro.json: bairro desconhecido '%s'" % id)
	_check_lines(p.desfecho.get(Partner.WALKS_OUT), "parceiro.json: desfecho/" + Partner.WALKS_OUT)
	for file: String in ["", "transito/", "direcao/", "confronto/", "distrital/", "postos/", "propina/"]:
		var all: Dictionary = PoliceText.node(file + "consequencias")
		for key: String in all:
			if all[key] is Dictionary and not key in NO_COMMENT:
				_check_lines(p.desfecho.get(key), "parceiro.json: opinião sobre '%s%s'" % [file, key])
	var kinds: Dictionary = CallBook.data().tipos
	for kind: String in kinds:
		_expect((p.dica as Dictionary).has(kind), "parceiro.json: sem conselho para o chamado '%s'" % kind)
		for outcome: String in (kinds[kind].desfechos as Dictionary):
			_check_lines((p.desfecho.chamados.get(kind, {}) as Dictionary).get(outcome), "parceiro.json: opinião sobre o chamado '%s', '%s'" % [kind, outcome])
	var ids := {}
	for t: Dictionary in p.conversas:
		var where := "parceiro.json: conversa '%s'" % t.id
		_expect(not ids.has(t.id), "%s repetida" % where)
		_expect(not t.has("depois") or ids.has(t.depois), "%s vem depois de uma que não existe antes dela" % where)
		_expect(not t.has("onde") or districts.has(t.onde), "%s num bairro desconhecido" % where)
		_expect(String(t.get("quando", "noite")) in ["noite", "chuva"], "%s com hora desconhecida" % where)
		_expect((t.falas as Array).size() >= 4, "%s curta demais" % where)
		for l: Array in t.falas:
			_expect(l.size() == 2 and DialogueManager.characters.has(String(l[0])), "%s: quem é '%s'?" % [where, l[0]])
			_check_lines([l[1]], where)
		ids[t.id] = true


## A delegacia (distrital.json): o que se diz no banco de trás, no balcão e depois; quem atende e a porta da custódia
## existem; e toda condução tem desfecho.
func _check_station(layout: CityLayout) -> void:
	var d: Variant = PoliceText.node("distrital")
	if not _expect(d is Dictionary, "distrital.json ausente ou inválido"):
		return
	for key: String in ["a_caminho/ventura", "a_caminho/central", "cancela_apoio/ventura", "cancela_apoio/central", "porta/poe", "porta/tira",
			"sozinho", "batida/leve", "batida/forte", "batida/ventura", "noticia_ventura/boa", "noticia_ventura/ruim"]:
		_check_lines(PoliceText.node("distrital/" + key), "distrital.json: %s" % key)
	for key: String in ["chegada", "relato_justa", "relato_fraca", "relato_abuso", "ferida_pergunta", "ferida_obrigada", "ferida_mentira", "ferida_versoes",
			"calor", "calor_anota", "registro_justo", "familia_ok", "familia_pessoa", "pergunta_fraca", "fraca_honesta", "fraca_coberta", "pergunta_abuso",
			"abuso_errei", "abuso_livre", "abuso_insiste", "conduz", "barra"]:
		_check_lines(PoliceText.node("distrital/mesa/" + key), "distrital.json: mesa/%s" % key)
	var ids := {}
	var always := 0
	for t: Dictionary in d.viagem:
		var where := "distrital.json: conversa '%s'" % t.id
		_expect(not ids.has(t.id), "%s repetida" % where)
		ids[t.id] = true
		_expect(String(t.get("se", "justa")) in ["justa", "fraca", "abuso"], "%s: condução desconhecida '%s'" % [where, t.get("se")])
		_expect(String(t.get("quando", "noite")) in ["noite", "chuva", "ferida"], "%s com hora desconhecida" % where)
		always += int(not t.has("se") and not t.has("quando"))
		for l: Array in t.falas:
			_expect(l.size() == 2 and String(l[0]) in ["pessoa", "ventura", "parceiro"], "%s: quem é '%s'?" % [where, l[0]])
			_check_lines([l[1]], where)
	_expect(always >= 5, "distrital.json: só %d conversas cabem em qualquer viagem" % always)
	for key: String in d.consequencias:
		if d.consequencias[key] is Dictionary:
			_check_outcome(d.consequencias[key], "distrital.json: consequência '%s'" % key)
	for key: String in ["conducao_justa", "conducao_achado_fraco", "conducao_achado_honesto", "conducao_abusiva", "soltura", "esqueceu_no_carro",
			"ferida_assumiu", "ferida_escondeu", "largou_no_carro", "familia"]:
		_expect((d.consequencias as Dictionary).has(key), "distrital.json: sem consequência '%s'" % key)
	for key: String in ["conducao_justa", "conducao_achado_fraco", "conducao_achado_honesto", "conducao_abusiva", "soltura", "ferida_assumiu", "ferida_escondeu"]:
		_check_lines(PoliceText.node("distrital/noticia/" + key), "distrital.json: noticia/%s" % key)
	for spot: String in ["entrada", "atendimento", "corredor", "custodia", "custodia_dentro", "inspetor"]:
		_expect(layout.anchors.get("%s:%s" % [StationDesk.PLACE, spot]) is Transform3D, "delegacia sem o lugar '%s'" % spot)
	for id: String in [StationDesk.CLERK, StationDesk.GUARD]:
		_expect(WorldRegistry.get_entity(id) is NPC, "delegacia sem '%s'" % id)
	_expect(WorldRegistry.get_entity(StationDesk.DOOR) is Door, "delegacia sem a porta da custódia")


## Quem recebe Ventura fora da delegacia (postos.json): as falas, quem atende no lugar dele e a porta livre à sua frente.
func _check_posts(layout: CityLayout) -> void:
	var d: Variant = PoliceText.node("postos")
	if not _expect(d is Dictionary, "postos.json ausente ou inválido"):
		return
	for part: String in ["emergencia", "base"]:
		for key: String in (d[part] as Dictionary):
			_check_lines(d[part][key], "postos.json: %s/%s" % [part, key])
	for key: String in ["pergunta", "assumiu", "desmente", "escondeu", "pronto", "pessoa", "ventura_chega", "ventura_fala", "ventura_pronto"]:
		_expect((d.emergencia as Dictionary).has(key), "postos.json: sem a fala emergencia/%s" % key)
	for key: String in ["relato_justa", "relato_fraca", "relato_abuso", "ferida", "ferida_ventura", "entrega_justa", "entrega_fraca", "entrega_abuso", "conduz"]:
		_expect((d.base as Dictionary).has(key), "postos.json: sem a fala base/%s" % key)
	_expect((d.consequencias as Dictionary).has(HealthCare.NOTE.get_file()), "postos.json: sem consequência para quem foi socorrido")
	for key: String in d.consequencias:
		if d.consequencias[key] is Dictionary:
			_check_outcome(d.consequencias[key], "postos.json: consequência '%s'" % key)
	var cares := 0
	for poi in layout.pois:
		var where := "ponto '%s'" % poi.id
		var spots := {}
		if poi.has("care"):
			cares += 1
			_expect(String(poi.care.to) != "", "%s sem o 'to' do atendimento" % where)
			spots["at"] = poi.care.at
		if poi.has("custody"):
			for key: String in ["front", "door"]:
				spots[key] = poi.custody[key]
			_expect(String(poi.custody.name) != "" and String(poi.custody.stop) != "", "%s sem o nome da base" % where)
		for key: String in spots:
			var p := Util.vec2(spots[key])
			_expect(not layout.is_inside_building(p.x, p.y), "%s: '%s' fica dentro de um prédio" % [where, key])
			var who := WorldRegistry.get_entity(String(poi.get("care", poi.get("custody", {})).npc)) as NPC
			if _expect(who != null, "%s sem quem atenda" % where):
				_expect(Vector2(who.global_position.x, who.global_position.z).distance_to(p) < 9.0, "%s: quem atende está longe da porta" % where)
	_expect(cares >= 2, "só %d lugares de atendimento no mapa" % cares)


## Linhas de ônibus (data/world/onibus.json): cada uma achou caminho e pontos na malha, e os letreiros
## desenhados são os de agora.
func _check_buses(layout: CityLayout) -> void:
	var d: Dictionary = Util.load_json(BusNetwork.DATA)
	var defs: Array = d.get("linhas", [])
	var drawn: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tools/vehicles/letreiros.json"))
	_expect(str(d.get("empresa", "")) != "", "onibus.json: sem empresa")
	_expect(defs.size() >= 1 and defs.size() <= 8, "onibus.json: %d linhas (a arte dos letreiros tem 8 fileiras)" % defs.size())
	var seen := {}
	for i in defs.size():
		var def: Dictionary = defs[i]
		var where := "onibus.json: linha %s" % str(def.get("id", "?"))
		_expect(str(def.get("id", "")).is_valid_int() and not seen.has(def.id), "%s: número repetido ou inválido" % where)
		seen[def.id] = true
		_expect(str(def.get("nome", "")).contains("×"), "%s: o nome diz as duas pontas (A × B)" % where)
		_expect(i < drawn.size() and drawn[i] == "%s %s" % [def.id, def.letreiro],
			"%s: o letreiro mudou; rode tools/vehicles/gen_liveries.py letreiros" % where)
		var cars: Array = def.get("carros", [])
		_expect(cars.size() == 2 and int(cars[0]) >= int(cars[1]) and int(cars[1]) >= 1, "%s: carros de dia e de noite" % where)
		var l := layout.bus.line(str(def.id))
		if _expect(l != null, "%s: sem caminho pelas ruas" % where):
			_expect(l.length > 600.0, "%s: só %.0f m" % [where, l.length])
			_expect(l.stops.size() >= 3, "%s: só %d pontos" % [where, l.stops.size()])
	for at: Array in d.get("pontos", []):
		_expect(layout.bus.stop_near(Vector3(at[0], 0, at[1]), 30.0) != null, "onibus.json: o ponto %s não coube na calçada" % str(at))


func _check_lines(list: Variant, where: String, limit: int = MAX_LINE) -> void:
	if not _expect(list is Array and not (list as Array).is_empty(), "%s: sem falas" % where):
		return
	for l: Variant in list:
		for t in _versions(l, where):
			_expect(t != "" and t.length() <= limit, "%s: fala vazia ou longa demais (%d)" % [where, t.length()])
			_expect(not t.contains(", {nome_curto}") and not t.begins_with("{nome_curto},"), "%s: chama alguém de \"o Fulano\": '%s'" % [where, t])


## Os textos de uma fala: um só, ou o de quem está de carro e o de quem está de moto; e cada um, de serviço e de folga
## (PoliceText).
func _versions(line: Variant, where: String) -> Array[String]:
	var out: Array[String] = []
	if line is Dictionary and (line as Dictionary).has(PoliceText.LEAVE):
		_expect((line as Dictionary).keys() == [PoliceText.DUTY, PoliceText.LEAVE], "%s: versões %s" % [where, str((line as Dictionary).keys())])
		for side: Variant in (line as Dictionary).values():
			out.append_array(_versions(side, where))
	elif line is Dictionary:
		var d: Dictionary = line
		_expect(not d.is_empty() and d.keys().all(func(k: String) -> bool: return k in [PoliceText.CAR, PoliceText.MOTO]), "%s: versões %s" % [where, str(d.keys())])
		out.assign(d.values())
	else:
		out.append(str(line))
	return out


## Palavras de lugar que já trazem a preposição ({na_rua} é "na Rua do Café"): outra antes delas sai "ligou de na Rua…".
func _check_place_words() -> void:
	var rx := RegEx.create_from_string("(?i)(?<![\\w-])(de|da|do|em|na|no|para|pra|pro|pela|pelo|até|desde|saindo|vindo) \\{(na_rua|da_rua|na_loja|pro_hospital|de_onde|de_sentido)\\}[^\"]{0,20}")
	var dirs: Array[String] = ["res://data"]
	var seen := 0
	while not dirs.is_empty():
		var dir: String = dirs.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			dirs.append(dir.path_join(sub))
		for file in DirAccess.get_files_at(dir):
			if file.ends_with(".json"):
				seen += 1
				for m in rx.search_all(FileAccess.get_file_as_string(dir.path_join(file))):
					_expect(false, "%s: preposição em dobro: '%s'" % [file, m.get_string()])
	_expect(seen > 20, "as falas não foram lidas (%d arquivos)" % seen)


func _check_way(w: Dictionary, where: String) -> void:
	_expect(str(w.get("escolha", "")) != "" and str(w.get("escolha", "")).length() <= 60, "%s: escolha vazia ou longa demais" % where)
	_check_lines(w.get("fala", []) + w.get("resposta", []), where)
	for temper: String in ["medo", "orgulho", "calmo"]:
		_expect((w.get("efeito", {}) as Dictionary).get(temper, []).size() == 2, "%s: sem efeito para '%s'" % [where, temper])


func _check_outcome(c: Dictionary, where: String) -> void:
	_expect(c.has("rep") and c.has("xp"), "%s incompleta" % where)
	_check_lines([c.get("registro", "")], where)
	for part: String in ["rep", "plateia", "filmado"]:
		for f: String in (c.get(part, {}) as Dictionary):
			_expect(GameState.FACTIONS.has(f), "%s: facção desconhecida '%s'" % [where, f])


## Operações de missão: lugar, gente, planos e conversas existem; ninguém começa dentro de uma parede.
func _check_operations(layout: CityLayout) -> void:
	for id: String in _operations():
		var o: Dictionary = StoryFight.data()[id]
		var where := "operação '%s'" % id
		var yard: YardLayout = null
		for y in layout.yards:
			if y.id == str(o.patio):
				yard = y
		if not _expect(yard != null, "%s: pátio inexistente '%s'" % [where, o.patio]):
			continue
		for a: String in [o.acesso] + o.saidas:
			_expect(layout.anchors.get(a) is Transform3D, "%s: âncora inexistente '%s'" % [where, a])
		for d: String in o.portas:
			_expect(WorldRegistry.get_entity(d) is Door, "%s: porta inexistente '%s'" % [where, d])
		for d: String in o.get("abre_depois", []):
			_expect(d in o.portas, "%s: abre no fim uma porta que não é da operação ('%s')" % [where, d])
		for n: String in [o.parceiro.npc] + o.civis.keys() + o.depois.keys():
			_expect(WorldRegistry.get_entity(n) is NPC, "%s: personagem inexistente '%s'" % [where, n])
		var keys: Array = o.envolvidos.map(func(e: Dictionary) -> String: return e.chave)
		_expect(str(o.lider) in keys, "%s: líder '%s' não está entre os envolvidos" % [where, o.lider])
		for e: Dictionary in o.envolvidos:
			_expect(PoliceText.node("confronto/perfis/" + str(e.papel)) is Dictionary, "%s: papel inexistente '%s'" % [where, e.papel])
			_expect(DialogueManager.characters.has(str(e.personagem)), "%s: personagem inexistente '%s'" % [where, e.personagem])
			_expect(int(e.idade) >= 18, "%s: '%s' precisa ser adulto" % [where, e.chave])
			_check_spot(yard, e, "%s, %s" % [where, e.chave])
		for n: String in o.depois:
			_check_spot(yard, o.depois[n], "%s, depois de %s" % [where, n])
			_expect(str(o.depois[n].get("pose", "idle")) in CIVIL_POSES, "%s: pose estranha para %s" % [where, n])
		for w: String in o.jeitos:
			_check_way(o.jeitos[w], "%s, jeito '%s'" % [where, w])
			_check_condition_flags(o.jeitos[w].get("se"), where)
		for k: String in o.conversas:
			_expect(k in keys and DialogueManager.has_dialogue(str(o.conversas[k].dialogo)), "%s: conversa de '%s' sem pessoa ou diálogo" % [where, k])
		for k: String in ["espreita", "impasse", "tiros", "depois"]:
			_expect(str(o.avisos.get(k, "")) != "", "%s: sem aviso '%s'" % [where, k])
		_expect(flags_set.has(str(o.variante)), "%s: nenhum dado define o plano ('%s')" % [where, o.variante])
		for v: String in o.variantes:
			var plan: Dictionary = o.variantes[v]
			_expect(str(plan.get("aviso", "")) != "" and WorldRegistry.has_target(str(plan.get("alvo", ""))), "%s/%s: sem aviso ou alvo" % [where, v])
			_expect(bool(plan.get("junto", false)) or plan.has("espera") and plan.has("espera_olhar"), "%s/%s: o parceiro não tem onde esperar" % [where, v])
			for k: String in (plan.get("lugares", {}) as Dictionary):
				_expect(k in keys, "%s/%s: lugar para '%s', que não participa" % [where, v, k])
				_check_spot(yard, plan.lugares[k], "%s/%s, %s" % [where, v, k])
			for n: String in (plan.get("civis", {}) as Dictionary):
				_expect(WorldRegistry.get_entity(n) is NPC, "%s/%s: personagem inexistente '%s'" % [where, v, n])
			for n: String in (plan.get("correm", {}) as Dictionary):
				_expect(plan.get("civis", {}).has(n) and (plan.correm[n].por as Array).size() >= 2, "%s/%s: corre alguém que não está ali, ou para lugar nenhum ('%s')" % [where, v, n])
			var cue: Dictionary = plan.get("anuncio", {})
			if not cue.is_empty():
				_check_lines([cue.fala, cue.resposta], "%s/%s" % [where, v])
				_expect(str(cue.get("responde", o.lider)) in keys, "%s/%s: responde alguém que não participa" % [where, v])
				_expect(not cue.has("abre") or str(cue.abre) in o.portas, "%s/%s: abre uma porta que não é da operação" % [where, v])
		if o.has("perigo"):
			_check_danger(o, keys, where)
		_check_doors(id, o)


## A porta por onde cada plano manda entrar não pode estar trancada quando a operação começa, a não ser que se abra com o
## anúncio dele.
func _check_doors(id: String, o: Dictionary) -> void:
	for m: String in MissionManager.missions:
		var def: Dictionary = MissionManager.missions[m]
		for obj: Dictionary in def.objectives:
			if str(obj.get("operation", "")) != id:
				continue
			for v: String in o.variantes:
				var plan: Dictionary = o.variantes[v]
				var door := WorldRegistry.get_entity(str(plan.alvo)) as Door
				if door == null or str(plan.get("anuncio", {}).get("abre", "")) == str(plan.alvo):
					continue
				var locked: bool = door.locked
				for a: Dictionary in (def.setups[obj.setup].enter as Array) + (obj.get("on_start", []) as Array):
					if a.action == "door" and a.id == plan.alvo and a.has("locked") and Util.check_condition(a.get("if"), {str(o.variante): v}):
						locked = a.locked
				_expect(not locked, "%s, operação '%s': o plano '%s' manda entrar por '%s', que está trancada" % [m, id, v, plan.alvo])


## O que corre por fora de uma operação: a máquina existe, tem o que dizer a cada momento e um jeito de ser parada.
func _check_danger(o: Dictionary, keys: Array, where: String) -> void:
	var d: Dictionary = o.perigo
	var line := WorldRegistry.get_entity(str(d.maquina)) as PressLine
	if not _expect(line != null, "%s: máquina inexistente '%s'" % [where, d.maquina]):
		return
	_expect(o.jeitos.has(str(d.jeito)) and not (o.jeitos[d.jeito] as Dictionary).has("se"), "%s: o jeito '%s' precisa valer sempre" % [where, d.jeito])
	_expect("{n}" in str(d.avisos.falta) and ["vez", "conte", "desligue"].all(func(k: String) -> bool: return str(d.avisos.get(k, "")) != ""),
		"%s: avisos do perigo incompletos" % where)
	_expect(float(d.primeiro) >= 20.0 and float(d.intervalo) >= 8.0, "%s: a máquina não dá tempo" % where)
	for moment: String in (d.falas as Dictionary):
		_expect(moment in ["rendidos", "ventura", "conversa", "susto"] or moment.begins_with("faltam_") and moment.trim_prefix("faltam_").to_int() < line.cars.size() - 1,
			"%s: momento desconhecido '%s'" % [where, moment])
		for l: Array in d.falas[moment]:
			_expect(str(l[0]) in keys or DialogueManager.characters.has(str(l[0])), "%s: '%s' não é ninguém" % [where, l[0]])
			_check_lines([l[1]], where)
	for w: String in d.jeitos_depois:
		_expect(not o.jeitos.has(w), "%s: jeito repetido '%s'" % [where, w])
		_check_way(d.jeitos_depois[w], "%s, jeito '%s'" % [where, w])


## Vigias de missão: o ponto de onde se olha, o relógio, quem aparece e por onde anda (com o portão aberto, sem nada no
## caminho), e fatos que dá tempo de ver.
func _check_watches(layout: CityLayout) -> void:
	for id: String in _watches():
		var o: Dictionary = StoryWatch.data()[id]
		var where := "vigia '%s'" % id
		var yard := layout.yard(str(o.patio))
		var gate := WorldRegistry.get_entity(str(o.portao)) as Door
		if not _expect(yard != null and gate != null and WorldRegistry.has_target(str(o.lugar.alvo)), "%s: sem pátio, portão ou lugar de onde olhar" % where):
			continue
		_check_lines([o.lugar.texto, o.lugar.volta, o.atencao.aviso[1], o.atencao.dentro[1]], where)
		_expect(float(o.atencao.perto) < float(o.atencao.longe), "%s: distâncias da atenção trocadas" % where)
		_check_rising(o.relogio.map(func(m: Array) -> float: return float(m[0])), "%s: relógio" % where)
		_check_rising(o.relogio.map(func(m: Array) -> float: return float(m[1])), "%s: horas" % where)
		_check_rising(o.momentos.map(func(m: Dictionary) -> float: return float(m.em)), "%s: momentos" % where)
		_expect(float(o.momentos[-1].em) < float(o.fim) and float(o.fim) <= float(o.relogio[-1][0]), "%s: a cena termina antes do último momento, ou depois do relógio" % where)
		gate.set_locked(false)
		gate.set_open(true, true)
		for i in 3:
			await get_tree().physics_frame     # a folha só sai do vão no passo seguinte da física
		var at := {}                      # onde cada um está
		for k: String in o.elenco:
			var e: Dictionary = o.elenco[k]
			_expect(WorldRegistry.get_entity(str(e.get("npc", ""))) is NPC or DialogueManager.characters.has(str(e.get("personagem", ""))), "%s: '%s' não é ninguém" % [where, k])
			if e.has("posto"):
				at[k] = e.posto
		var seen_at := at.duplicate()
		for m: Dictionary in o.momentos:
			_check_beat(yard, m, o.elenco, at, "%s, %s s" % [where, m.em])
		for m: Dictionary in o.atencao.notado:
			_check_beat(yard, m, o.elenco, seen_at, "%s, notada" % where)
		gate.set_locked(true)
		var last := 0.0
		for f: Dictionary in o.fatos:
			var w := "%s, fato '%s'" % [where, f.id]
			_expect(o.elenco.has(f.get("quem", "")) or (f.get("onde", []) as Array).size() == 3, "%s: não diz para onde olhar" % w)
			_expect(float(f.de) >= last and float(f.ate) <= float(o.fim), "%s: fora de ordem ou depois do fim" % w)
			_expect(float(f.segundos) <= (float(f.ate) - float(f.de)) * 0.35, "%s: não dá tempo de ver" % w)
			_expect(str(f.nota).length() in range(8, 60), "%s: nota vazia ou longa demais" % w)
			for l: Array in f.get("ao_notar", []) + f.get("contado", []):
				_expect(DialogueManager.characters.has(str(l[0])), "%s: personagem inexistente '%s'" % [w, l[0]])
				_check_lines([l[1]], w)
			last = float(f.de)


## Perseguições de missão: quem foge e o carro dele, os dois na mesma rua, um atrás do outro, o bairro de que ele não sai e
## o que se diz, do começo ao fim.
func _check_story_chases(layout: CityLayout) -> void:
	for id: String in _story_chases():
		var o: Dictionary = PoliceText.node("fugas/" + id)
		var where := "perseguição '%s'" % id
		var patrol := WorldRegistry.get_entity(str(o.viatura.id)) as Vehicle
		_expect(DialogueManager.characters.has(str(o.quem)) and WorldRegistry.get_entity(str(o.parceiro)) is NPC, "%s: quem foge ou o parceiro não existe" % where)
		_expect(patrol != null and patrol.drivable, "%s: '%s' não é uma viatura que dá para dirigir" % [where, o.viatura.id])
		_expect(VehicleCatalog.models().has(str(o.carro.modelo)) and VehicleCatalog.PAINT_NAMES.has(str(o.carro.cor)) and VehicleCatalog.plate_index(str(o.carro.placa)) >= 0,
			"%s: modelo, cor ou placa que não existe" % where)
		_expect(float(o.calma) >= 0.0 and float(o.calma) <= 1.0 and float(o.folego) >= 1.0, "%s: calma ou fôlego fora do lugar" % where)
		var spots: Array[Vector2] = []
		for part: String in ["viatura", "largada"]:
			var at := Util.vec2(o[part].em)
			var way := Util.vec2(o[part].rumo)
			var on := layout.streets.nearest(Vector3(at.x, 0.0, at.y), Vector3(way.x, 0.0, way.y), 12.0)
			if not _expect(not on.is_empty() and float(on.gap) < 6.0 and (on.lane as RoadNetwork.Lane).heading(on.s).dot(Vector3(way.x, 0.0, way.y)) > 0.8,
					"%s: '%s' fora da rua, ou na contramão" % [where, part]):
				return
			var p: Vector3 = on.lane.at(on.s)
			spots.append(Vector2(p.x, p.z))
			_expect(str(layout.district_at(p.x, p.z).id) == str(o.bairro), "%s: '%s' fica fora do bairro '%s'" % [where, part, o.bairro])
		var ahead := (spots[1] - spots[0]).dot(Util.vec2(o.viatura.rumo).normalized())
		_expect(ahead > 20.0 and ahead < 60.0, "%s: ele larga %.0f m à frente da viatura" % [where, ahead])
		var leash := Util.vec2(o.casa.guia)
		_expect(leash.x < leash.y and spots[1].distance_to(Util.vec2(o.casa.em)) < leash.y, "%s: larga longe de casa" % where)
		for key: String in ["fuga", "busca", "parado"]:
			_check_lines([o.avisos.get(key, "")], "%s, aviso '%s'" % [where, key], 60)
		for key: String in o.falas:
			_expect(PoliceText.node("transito/fuga/" + key) is Array, "%s: a fala '%s' não troca nenhuma de transito.json/fuga" % [where, key])
			_check_lines(o.falas[key], "%s, fala '%s'" % [where, key])
		for m: Dictionary in o.conversa:
			_expect(int(m.has("em")) + int(m.has("aperto")) + int(m.has("quando")) == 1 and str(m.get("quando", "busca")) in ["busca", "tranco", "risco"],
				"%s: momento da conversa sem hora, ou com duas" % where)
			_expect(float(m.get("aperto", 0.5)) > 0.0 and float(m.get("aperto", 0.5)) < 1.0, "%s: aperto fora de 0 a 1" % where)
			_check_said(m.falas, where)
		for key: String in ["parou", "bateu"]:
			_check_said(o.fim[key], where + ", fim")
			_expect((o.fim[key] as Array).any(func(l: Array) -> bool: return str(l[0]) == str(o.quem)), "%s: parado, ele não diz nada" % where)


## Falas em [[quem, texto], …].
func _check_said(lines: Array, where: String) -> void:
	for l: Array in lines:
		_expect(DialogueManager.characters.has(str(l[0])), "%s: personagem inexistente '%s'" % [where, l[0]])
		_expect(l.size() < 3 or l[2] == "luzes", "%s: gesto desconhecido '%s'" % [where, l[-1]])
	_check_lines(lines.map(func(l: Array) -> String: return str(l[1])), where)


func _check_rising(list: Array, where: String) -> void:
	for i in range(1, list.size()):
		_expect(float(list[i]) > float(list[i - 1]), "%s fora de ordem (%s depois de %s)" % [where, list[i], list[i - 1]])


## Um momento da cena (StoryWatch._beat). `at`: onde está cada um, que ele atualiza.
func _check_beat(yard: YardLayout, m: Dictionary, cast: Dictionary, at: Dictionary, where: String) -> void:
	if m.has("quem"):
		var who: String = m.quem
		if not _expect(cast.has(who), "%s: '%s' não está no elenco" % [where, who]):
			return
		if m.has("posto"):
			at[who] = m.posto
		if at.has(who):
			for uv: Array in [at[who]] + m.get("anda", []):
				_check_step(yard, at[who], uv, "%s, %s" % [where, who])
				at[who] = uv
		_expect(str(m.get("pose", "idle")) in WATCH_POSES and str(m.get("andando", "idle")) in WATCH_POSES, "%s: pose estranha para %s" % [where, who])
		_expect(not m.has("leva") or HandProp.mesh_for(str(m.leva)) != null, "%s: não há '%s' para levar" % [where, m.get("leva", "")])
	for l: Array in m.get("falas", []):
		_expect(DialogueManager.characters.has(str(l[0])), "%s: personagem inexistente '%s'" % [where, l[0]])
		_check_lines([l[1]], where)
	_expect(not m.has("som") or _audio_exists(str(m.som)) and (m.onde as Array).size() == 3, "%s: som '%s' inexistente ou sem lugar" % [where, m.get("som", "")])
	_check_actions(m.get("acoes", []), where)


## De um ponto a outro do pátio (ou da calçada dele), a pé: cabe uma pessoa no fim, e nada no meio.
func _check_step(yard: YardLayout, a: Array, b: Array, where: String) -> void:
	var p := yard.to_world(float(a[0]), float(a[1]))
	var q := yard.to_world(float(b[0]), float(b[1]))
	var space := get_viewport().get_world_3d().direct_space_state
	_expect(yard.inner.grow(SIDEWALK).has_point(Vector2(q.x, q.z)), "%s: ponto %s longe do pátio" % [where, b])
	_expect(a == b or WalkProbe.clear(space, p, q), "%s: não passa de %s para %s" % [where, a, b])


## Um lugar [u, v] do pátio onde cabe uma pessoa em pé (e a ronda, se houver, sem nada no caminho).
## Quadras com plano: só peças, pisos, fachadas e carros que existem; prédio dentro da quadra e sem outro por cima; nada
## plantado dentro de prédio; e todo caminho ligado às calçadas da cidade.
## Os casos dos chamados que têm lugar certo: a quadra existe, cada ponto fica dentro dela, livre e a poucos passos de um
## caminho, e quem está em cena tem um ofício conhecido. E as falas que são só de um bairro.
func _check_call_places(layout: CityLayout) -> void:
	var main := {}
	for id: int in layout.ped.components()[0]:
		main[id] = true
	var local := 0
	for list: Array in [["discussao", "pretextos"], ["furto", "variantes"], ["som_alto", "festa"], ["denuncia", "situacoes"], ["assalto", "variantes"]]:
		for v: Dictionary in CallBook.type(list[0])[list[1]]:
			var where := "chamado '%s', caso '%s'" % [list[0], v.id]
			for key: String in v:
				if v[key] is String and key not in ["id", "lugar", "vitima", "oficio", "pose", "objeto", "cede", "perde"]:
					_check_lines([v[key]], "%s: %s" % [where, key])
			for trade: String in [v.get("oficio", "")] + (v.get("oficios", {}) as Dictionary).values():
				_expect(trade == "" or not Trades.of(trade).is_empty(), "%s: ofício desconhecido '%s'" % [where, trade])
			var hours: Array = v.get("horas", [0, 24])
			_expect(hours.size() == 2 and float(hours[0]) >= 0.0 and float(hours[1]) <= 24.0 and hours[0] != hours[1], "%s: horário %s" % [where, hours])
			_expect(v.has("em") or not v.has("olha"), "%s: 'olha' sem 'em'" % where)
			if not v.has("em"):
				continue
			local += 1
			var yard := layout.yard(String(v.lugar))
			if not _expect(yard != null and not (v.em as Array).is_empty(), "%s: quadra sem planta '%s'" % [where, v.lugar]):
				continue
			for at: Array in v.em:
				var p := yard.to_world(float(at[0]), float(at[1]))
				var q := Vector2(p.x, p.z)
				_expect(yard.area.has_point(q), "%s: ponto %s fora da quadra" % [where, at])
				_expect(not layout.is_inside_building(p.x, p.z, 0.3), "%s: ponto %s dentro de um prédio" % [where, at])
				for r in yard.solids:
					_expect(not r.grow(0.3).has_point(q), "%s: ponto %s em cima de alguma coisa" % [where, at])
				_expect(main.has(layout.ped.nearest(p, 10.0)), "%s: nenhum caminho perto do ponto %s" % [where, at])
	_expect(local >= 8, "só %d casos de chamado com lugar certo" % local)
	for kind: String in CallBook.types():
		var there: Dictionary = CallBook.type(kind).get("no_bairro", {})
		for district: String in there:
			_expect(layout.districts.any(func(x: Dictionary) -> bool: return x.id == district), "chamado '%s': bairro desconhecido '%s'" % [kind, district])
			for key: String in there[district]:
				_expect(CallBook.type(kind).has(key), "chamado '%s': '%s' só existe em '%s'" % [kind, key, district])
				_check_lines(there[district][key], "chamado '%s' em '%s': %s" % [kind, district, key])
	for d: Dictionary in layout.districts:
		var ways: Dictionary = d.get("rumos", layout.data.rumos)
		for side: String in ["n", "s", "e", "w"]:
			_expect(String(ways.get(side, "")).get_slice(" ", 0) in ["o", "a", "os", "as"], "bairro '%s': rumo '%s' sem artigo" % [d.id, side])


func _check_plans(layout: CityLayout) -> void:
	var main := {}
	for id: int in layout.ped.components()[0]:
		main[id] = true
	var things := layout.trees + layout.lamps + layout.props + layout.pieces + layout.cars
	for y in layout.yards:
		var where := "plano '%s'" % y.id
		for it: Dictionary in y.plan.get("pieces", []):
			_expect(PieceBuilder.knows(str(it.type)), "%s: peça desconhecida '%s'" % [where, it.type])
		for it: Dictionary in y.plan.get("floors", []):
			_expect(PlanBuilder.KINDS.has(str(it.kind)), "%s: piso desconhecido '%s'" % [where, it.kind])
			_expect(y.inner.grow(3.1).encloses(y.rect_of(it.rect)), "%s: piso %s fora da quadra" % [where, it.rect])
		var lots: Array[Rect2] = []
		for it: Dictionary in y.plan.get("lots", []):
			for style: Variant in (it.get("style", "sobrado") if it.get("style") is Array else [it.get("style", "sobrado")]):
				_expect(PlanLayout.STYLES.has(str(style)), "%s: fachada desconhecida '%s'" % [where, style])
			var r := y.rect_of(it.rect)
			_expect(y.inner.grow(0.1).encloses(r), "%s: prédio %s fora da quadra" % [where, it.rect])
			_expect(not lots.any(func(o: Rect2) -> bool: return o.grow(-0.05).intersects(r)), "%s: prédio %s por cima de outro" % [where, it.rect])
			lots.append(r)
		for it: Dictionary in y.plan.get("cars", []):
			for kind: Variant in (it.get("kind", "sedan") if it.get("kind") is Array else [it.get("kind", "sedan")]):
				_expect(VehicleCatalog.models().has(str(kind)), "%s: veículo desconhecido '%s'" % [where, kind])
		for it in things:
			var p: Vector3 = it.pos
			if y.inner.has_point(Vector2(p.x, p.z)) and p.y < y.ground + 1.0 and str(it.get("type", "")) != "hall":
				if str(it.get("type", "")) == "entry":            # encostada na fachada: a frente livre, a parede atrás
					var out := -Basis(Vector3.UP, float(it.yaw)).z * 0.3
					_expect(not layout.lot_at(p.x - out.x, p.z - out.z).is_empty(), "%s: portaria sem prédio atrás, em (%.1f, %.1f)" % [where, p.x - y.center.x, p.z - y.center.y])
					p += out
				var lot := layout.lot_at(p.x, p.z)
				_expect(lot.is_empty() or bool(lot.get("collision_only", false)), "%s: '%s' dentro de um prédio, em (%.1f, %.1f)" % [
					where, it.get("type", it.get("kind", "carro")), p.x - y.center.x, p.z - y.center.y])
		for it: Dictionary in y.plan.get("walks", []):
			for p: Array in it.points:
				var n := layout.ped.nearest(y.to_world(float(p[0]), float(p[1])), 3.0)
				_expect(n >= 0 and main.has(n), "%s: o caminho por %s não se liga às calçadas da cidade" % [where, p])


## A volta do teste de desempenho e as metas de cada aparelho: lugares, horas, climas e perfis que existem.
func _check_performance(layout: CityLayout) -> void:
	var seen: Array[String] = []
	for s: Dictionary in Util.load_json(Benchmark.PLAN).cenas:
		var where := "teste de desempenho, cena '%s'" % s.id
		_expect(not seen.has(s.id), "%s: repetida" % where)
		seen.append(s.id)
		_expect(float(s.hora) >= 0.0 and float(s.hora) < 24.0 and Weather.PRESETS.has(s.clima), "%s: hora ou clima que não existe" % where)
		_expect(float(s.segundos) >= 3.0 and float(s.altura) > 0.5 and str(s.nome).length() <= 26, "%s: curta, no chão ou de nome comprido" % where)
		for i in 2:
			var at := Util.vec2(s.camera[i])
			_expect(TerrainBuilder.EXTENT.has_point(at) and layout.lot_at(at.x, at.y).is_empty(), "%s: câmera fora do mapa ou dentro de um prédio" % where)
			_expect(at.distance_to(Vector2(s.olhar[i][0], s.olhar[i][2])) > 5.0, "%s: não olha para lugar nenhum" % where)
	_expect(seen.size() >= 5, "teste de desempenho com poucas cenas")
	var last := {}          # a primeira classe de cada sistema é a mais modesta: é com ela que se compara quem não tem a sua
	for c: Dictionary in Util.load_json(Benchmark.CLASSES).classes:
		var where := "classe de aparelho '%s'" % c.id
		_expect(c.sistema in ["android", "pc"] and QualityProfiles.PROFILES.has(c.perfil), "%s: sistema ou perfil que não existe" % where)
		_expect(QualityProfiles.ORDER.find(c.perfil) > int(last.get(c.sistema, -1)), "%s: fora de ordem, ou outra com o mesmo perfil" % where)
		last[c.sistema] = QualityProfiles.ORDER.find(c.perfil)
		_expect(int(c.quadros) in [30, 60, 120] and float(c.folga) > 0.4 and float(c.folga) < 1.0, "%s: meta estranha" % where)
		_expect(int(c.video_mb) < int(c.memoria_mb) and float(c.abrir_s) > 0.0 and int(c.tela[0]) > int(c.tela[1]), "%s: memória, abertura ou tela" % where)
	_expect(last.size() == 2, "faltam as classes de celular ou de PC")


## Ofícios de quem trabalha na rua (Trades): roupa que existe, cores válidas, palavras para homem e mulher e falas curtas.
func _check_trades() -> void:
	var d := Trades.data()
	for id: String in d.oficios:
		var t: Dictionary = d.oficios[id]
		var where := "ofício '%s'" % id
		for g: String in ["f", "m"]:
			_expect(str(t.titulo.get(g, "")) != "", "%s: sem o nome (%s)" % [where, g])
		_expect((t.falas as Array).size() >= 3 and not (t.parado as Array).is_empty(), "%s: poucas falas" % where)
		for line: String in t.falas:
			_expect(line.length() <= 90, "%s: fala comprida demais: %s" % [where, line])
		for outfit: String in t.traje:
			_expect(outfit in ["casual", "hoodie", "beach", "social", "dress"], "%s: traje desconhecido '%s'" % [where, outfit])
		var colors: Array = t.cima + t.baixo + t.calcado
		for part: String in ["colete", "capacete", "avental"]:
			if t.has(part):
				colors = colors + t[part].cores
		for c: String in colors:
			_expect(Color.html_is_valid(c), "%s: cor inválida '%s'" % [where, c])
	for district: String in d.de_passagem:
		var p: Dictionary = d.de_passagem[district]
		_expect(district in Crowd.GROUPS and float(p.parte) < 0.6, "gente de serviço em '%s': bairro sem aparências próprias, ou gente demais" % district)
		for id: String in p.oficios:
			_expect(d.oficios.has(id), "gente de serviço em '%s': ofício desconhecido '%s'" % [district, id])


## Postos de trabalho dos planos: quem os ocupa em cada turno, o lugar livre e o caminho da carga sem nada na frente.
func _check_work_posts(world: World) -> void:
	var layout := world.layout
	var staff := {}
	for p: Dictionary in layout.citizens.people:
		if p.has("trade"):
			var post := int(layout.citizens.places[int(p.job)].post)
			staff[post] = int(staff.get(post, 0)) + 1
	_expect(layout.work_posts.size() > 0, "nenhum posto de trabalho no mapa")
	var space := get_viewport().get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.24
	cap.height = 1.5
	for i in layout.work_posts.size():
		var post: Dictionary = layout.work_posts[i]
		var yard: YardLayout = layout.yards.filter(func(y: YardLayout) -> bool: return y.id == post.yard)[0]
		var at: Vector3 = post.pos
		var where := "plano '%s', posto de '%s' em (%.1f, %.1f)" % [post.yard, post.trade, at.x - yard.center.x, at.z - yard.center.y]
		_expect(not Trades.of(str(post.trade)).is_empty(), "%s: ofício desconhecido" % where)
		_expect(post.pose == "idle" or str(post.pose) in HumanoidRig.UPPER_POSES, "%s: pose desconhecida '%s'" % [where, post.pose])
		_expect(str(post.load) == "" or str(post.load) in HandProp.LOADS, "%s: carga desconhecida '%s'" % [where, post.load])
		_expect((post.beat as PackedVector3Array).is_empty() == (str(post.load) == ""), "%s: percurso sem carga, ou carga sem percurso" % where)
		_expect(str(post.tool) in ["", "prancheta"], "%s: ferramenta desconhecida '%s'" % [where, post.tool])
		_expect(int(staff.get(i, 0)) == (post.shifts as Array).size(), "%s: %d pessoa(s) para %d turno(s)" % [where, staff.get(i, 0), post.shifts.size()])
		for sh: Vector2 in post.shifts:
			_expect(sh.x >= Citizens.DAY0 and sh.y > sh.x and sh.y - sh.x <= 10.0, "%s: turno estranho %s" % [where, sh])
		world.streamer.ensure_loaded(at)
		var path: PackedVector3Array = PackedVector3Array([at]) + (post.beat as PackedVector3Array)
		for k in path.size():
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = cap
			q.transform = Transform3D(Basis.IDENTITY, path[k] + Vector3(0, 0.95, 0))
			q.collision_mask = 1 | 8 | 32
			_expect(space.intersect_shape(q, 1).is_empty(), "%s: (%.1f, %.1f) ocupado por um objeto" % [where, path[k].x - yard.center.x, path[k].z - yard.center.y])
			if k > 0:
				_expect(space.intersect_ray(PhysicsRayQueryParameters3D.create(path[k - 1] + Vector3(0, 0.6, 0), path[k] + Vector3(0, 0.6, 0), 1 | 8 | 32)).is_empty(),
					"%s: leva a carga por dentro de um objeto" % where)


func _check_spot(yard: YardLayout, d: Dictionary, where: String) -> void:
	if not d.has("posto"):
		return
	var pts: Array = [d.posto] + d.get("ronda", [])
	var space := get_viewport().get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.6
	for uv: Array in pts:
		var p := yard.to_world(float(uv[0]), float(uv[1]))
		_expect(yard.inner.grow(SIDEWALK).has_point(Vector2(p.x, p.z)), "%s: ponto %s fora do pátio" % [where, uv])
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cap
		q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 0.95, 0))
		q.collision_mask = 1 | 8 | 32
		_expect(space.intersect_shape(q, 1).is_empty(), "%s: ponto %s ocupado por um objeto" % [where, uv])
	var beat: Array = d.get("ronda", [])
	for i in range(1, beat.size()):
		var a := yard.to_world(float(beat[i - 1][0]), float(beat[i - 1][1])) + Vector3(0, 0.6, 0)
		var b := yard.to_world(float(beat[i][0]), float(beat[i][1])) + Vector3(0, 0.6, 0)
		_expect(space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1 | 8 | 32)).is_empty(), "%s: a ronda passa por dentro de um objeto" % where)
