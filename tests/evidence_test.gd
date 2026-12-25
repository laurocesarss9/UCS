extends "res://tests/game_test.gd"
## Teste da análise de evidências: as regras (anotar, ligar, guardar), o exame de perto (todo detalhe pode ser
## visto e clicado em qualquer formato de tela), a gravação da câmera e o caderno por mouse, teclado, controle
## e toque. Também confere que nenhuma camada invisível segura cliques nos menus. Não monta o mundo.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/evidence_test.tscn [-- _links _objects ...]

const CASES := ["_notes", "_links", "_saved", "_objects", "_recording", "_flow", "_devices", "_menus_get_clicks"]
const SIZES := [Vector2i(1920, 1080), Vector2i(1920, 1440), Vector2i(2400, 1080), Vector2i(1477, 831)]     # monitor, tela 4:3, celular comprido e monitor com a interface a 130%

var vp: SubViewport


func _ready() -> void:
	tag = "evidencias"
	SaveSystem.save_dir = "user://teste_%s_%d" % [tag, OS.get_process_id()]
	vp = SubViewport.new()
	vp.size = SIZES[0]
	vp.handle_input_locally = true
	add_child(vp)
	ui = UIRoot.new()
	vp.add_child(ui)
	ui.loading.visible = false
	await _frames(3)
	var only := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a.begins_with("_"))
	for test: String in CASES:
		if not only.is_empty() and not only.has(test):
			continue
		var t0 := Time.get_ticks_msec()
		GameState.reset()
		InputConfig.last_device = "keyboard"
		await call(test)
		ui.clear_menus()
		print("· %s: %.1f s" % [test, (Time.get_ticks_msec() - t0) / 1000.0])
	_finish()


# ------------------------------------------------------------------ gestos

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _collect(case_id: String) -> void:
	for c: Dictionary in CaseFiles.cases():
		if c.id == case_id:
			for ev: String in c.evidencias:
				GameState.add_evidence(ev)


func _note_all(case_id: String) -> void:
	_collect(case_id)
	for c: Dictionary in CaseFiles.cases():
		if c.id == case_id:
			for ev: String in c.evidencias:
				for p: Dictionary in CaseFiles.points(ev):
					CaseFiles.take_note(ev, str(p.id))


func _mouse(at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	vp.push_input(e, true)


func _click(at: Vector2) -> void:
	_mouse(at)
	for pressed: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		e.pressed = pressed
		e.position = at
		e.global_position = at
		vp.push_input(e, true)
		await _frames(1)


func _click_on(c: Control) -> void:
	await _click(c.get_global_transform_with_canvas() * (c.size * 0.5))


func _act(action: String) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = pressed
		vp.push_input(e, true)
		await _frames(1)


func _finger(index: int, at: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = at
	e.pressed = pressed
	vp.push_input(e, true)


func _slide(index: int, from: Vector2, to: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = to
	e.relative = to - from
	vp.push_input(e, true)


# ------------------------------------------------------------------ regras

func _notes() -> void:
	var heard: Array[String] = []
	var ear := func(key: String) -> void: heard.append(key)
	EventBus.note_taken.connect(ear)
	_check(not CaseFiles.take_note("ev_mochila", "cracha"), "anotou uma evidência que ninguém recolheu")
	GameState.add_evidence("ev_mochila")
	_check(CaseFiles.unexamined() == 1 and CaseFiles.pending("conecta") == 1, "evidência nova devia contar como pendente")
	_check(not CaseFiles.take_note("ev_mochila", "nada_disso"), "anotou um detalhe que não existe")
	_check(CaseFiles.take_note("ev_mochila", "cracha"), "não anotou o crachá")
	_check(not CaseFiles.take_note("ev_mochila", "cracha"), "anotou o mesmo detalhe duas vezes")
	_check(heard == ["ev_mochila:cracha"], "o aviso de anotação devia sair uma vez: %s" % str(heard))
	_check(CaseFiles.found("ev_mochila") == 1 and not CaseFiles.is_examined("ev_mochila"), "conta errada de detalhes")
	CaseFiles.take_note("ev_mochila", "bilhete")
	CaseFiles.take_note("ev_mochila", "receita")
	_check(CaseFiles.is_examined("ev_mochila") and CaseFiles.unexamined() == 0, "com tudo anotado, a mochila devia estar examinada")
	EventBus.note_taken.disconnect(ear)


func _links() -> void:
	var made: Array[String] = []
	var ear := func(id: String) -> void: made.append(id)
	EventBus.deduction_made.connect(ear)
	for c: Dictionary in CaseFiles.cases():
		var id := str(c.id)
		GameState.reset()
		_collect(id)
		var qs := CaseFiles.questions(id)
		_check(CaseFiles.answerable() == 0, "%s: sem anotação não há o que ligar" % id)
		var first: Array = qs[0].liga[0]
		_check(not CaseFiles.link(id, first[0], first[1]).ok, "%s: ligou fichas que não estão no caderno" % id)
		_note_all(id)
		_check(CaseFiles.answerable() > 0, "%s: com tudo anotado, devia haver ligação possível" % id)
		# pares errados não custam nada
		var keys := CaseFiles.cards(id)
		var right := {}
		for q: Dictionary in qs:
			for p: Array in q.liga:
				right["|".join(_sorted(p))] = true
		var before := [GameState.xp, GameState.flags.duplicate(), GameState.deductions.duplicate(), GameState.reputation.duplicate()]
		var wrong := 0
		for i in keys.size():
			for j in keys.size():
				if not right.has("|".join(_sorted([keys[i], keys[j]]))):
					wrong += 1
					var r := CaseFiles.link(id, keys[i], keys[j])
					if r.ok or str(r.texto) == "":
						_fail("%s: '%s' com '%s' não devia encaixar" % [id, keys[i], keys[j]])
		_check(wrong > 20 and before == [GameState.xp, GameState.flags, GameState.deductions, GameState.reputation], "%s: errar mudou alguma coisa" % id)
		# cada resposta aceita, uma por vez, com as perguntas anteriores já resolvidas
		for n in qs.size():
			var q: Dictionary = qs[n]
			for p: Array in q.liga:
				GameState.reset()
				_note_all(id)
				for k in n:
					CaseFiles.link(id, qs[k].liga[0][0], qs[k].liga[0][1])
				_check(CaseFiles.is_open(q), "%s: a pergunta devia estar aberta" % q.id)
				made.clear()
				var xp := GameState.xp
				var r := CaseFiles.link(id, p[1], p[0])
				_check(r.ok and r.id == q.id, "%s: %s devia responder" % [q.id, str(p)])
				_check(GameState.xp - xp == int(q.xp) and bool(GameState.get_flag(q.flag, false)) and made == [str(q.id)], "%s: recompensa errada" % q.id)
				_check(CaseFiles.answer_of(q.id).size() == 2, "%s: falta o par para desenhar a linha" % q.id)
				var again := CaseFiles.link(id, p[0], p[1])
				_check(not again.ok and again.id == q.id and GameState.xp - xp == int(q.xp), "%s: respondeu duas vezes" % q.id)
		# tudo resolvido, nada pendente
		GameState.reset()
		_note_all(id)
		for q: Dictionary in qs:
			CaseFiles.link(id, q.liga[0][0], q.liga[0][1])
		_check(CaseFiles.pending() == 0, "%s: resolvido e ainda há pendência" % id)
		var t := CaseFiles.tally(str(c.missao))
		_check(t.ligacoes == t.ligacoes_total and t.evidencias == t.evidencias_total and t.ligacoes_total == qs.size(), "%s: balanço errado: %s" % [id, str(t)])
	# a última pergunta do capítulo só aparece depois das duas de que depende
	GameState.reset()
	_note_all("boa_mare")
	_check(not CaseFiles.is_open(CaseFiles.question("dentro")), "'dentro' apareceu cedo demais")
	CaseFiles.link("boa_mare", "ev_lote_celulares:etiqueta", "ev_papel_carimbo:lote14")
	_check(not CaseFiles.is_open(CaseFiles.question("dentro")), "'dentro' apareceu com uma resposta só")
	CaseFiles.link("boa_mare", "ev_radio_base:fita", "ev_depoimento_patio:uma_hora")
	_check(CaseFiles.is_open(CaseFiles.question("dentro")) and CaseFiles.link("boa_mare", "ded:deposito", "ded:aviso").ok, "as conclusões deviam se ligar entre si")
	EventBus.deduction_made.disconnect(ear)


func _sorted(p: Array) -> Array:
	var out := p.duplicate()
	out.sort()
	return out


func _saved() -> void:
	_note_all("conecta")
	CaseFiles.link("conecta", "ev_gravacao:escudo", "ev_mochila:cracha")
	var d: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	var notes := GameState.notes.duplicate()
	GameState.reset()
	_check(GameState.notes.is_empty() and GameState.deductions.is_empty(), "o caderno não zerou no jogo novo")
	GameState.from_dict(d)
	_check(GameState.notes == notes and GameState.deductions == (["quem"] as Array[String]) and CaseFiles.is_solved("quem"), "o caderno não voltou do salvamento")
	d.erase("notes")
	d.erase("deductions")
	GameState.from_dict(d)
	_check(GameState.notes.is_empty() and GameState.deductions.is_empty() and GameState.evidence.size() == 3, "salvamento antigo, sem anotações, devia abrir")


# ------------------------------------------------------------------ exame de perto

func _objects() -> void:
	for s: Vector2i in SIZES:
		GameState.reset()
		for c: Dictionary in CaseFiles.cases():
			_collect(c.id)
		vp.size = s
		ui.push(ui.mission_log)
		ui.mission_log.show_tab(MissionLog.TAB_EVIDENCE)
		await _frames(3)
		var tab := ui.mission_log.evidence
		var viewer := tab.viewer
		for ev: String in CaseFiles.data().exames:
			var e := CaseFiles.exam(ev)
			if e.tipo != "objeto":
				continue
			tab.select(ev)
			await _frames(3)
			_check(not viewer.visible_points().is_empty(), "%s em %s: nenhum detalhe à vista ao abrir" % [ev, s])
			for p: Dictionary in e.pontos:
				var id := str(p.id)
				viewer.aim_at(id)
				await _frames(3)
				var at: Vector2 = viewer.visible_points().get(id, Vector2.INF)
				if at == Vector2.INF or not Rect2(Vector2.ZERO, viewer.size).grow(-20.0).has_point(at):
					_fail("%s:%s em %s: o detalhe não cabe na tela (%s)" % [ev, id, s, str(at)])
					continue
				checks += 1
				# de costas, não dá para ver
				viewer.yaw += 180.0
				viewer.pitch = -viewer.pitch
				viewer.redraw()
				await _frames(3)
				_check(not viewer.visible_points().has(id), "%s:%s: visível pelo lado de trás" % [ev, id])
				viewer.aim_at(id)
				await _frames(3)
				await _click(viewer.get_global_transform_with_canvas() * at)
				_check(CaseFiles.has_note(ev, id), "%s:%s em %s: o clique não anotou" % [ev, id, s])
			_check(CaseFiles.is_examined(ev), "%s em %s: sobrou detalhe" % [ev, s])
		# aproximar mantém o que está sob o cursor
		tab.select("ev_papel_carimbo")
		await _frames(3)
		var spot := viewer.size * Vector2(0.62, 0.4)
		var before := viewer._plane_point(spot)
		for i in 4:
			viewer.zoom_by(1.2, spot)
		_check(viewer.zoom > 1.9 and viewer._plane_point(spot).distance_to(before) < 0.012, "a aproximação saiu do lugar")
		viewer.zoom_by(0.01, spot)
		_check(is_equal_approx(viewer.zoom, 1.0), "afastar devia parar na vista inteira")
		ui.clear_menus()
	vp.size = SIZES[0]


func _recording() -> void:
	GameState.add_evidence("ev_gravacao")
	ui.push(ui.mission_log)
	ui.mission_log.show_tab(MissionLog.TAB_EVIDENCE)
	await _frames(3)
	var viewer := ui.mission_log.evidence.viewer
	_check(viewer.recording != null and viewer.playing, "a gravação devia abrir tocando")
	await _seconds(1.0)
	_check(viewer.recording.t > 0.7, "a gravação não anda (%.2f s)" % viewer.recording.t)
	viewer.set_playing(false)
	var t0 := viewer.recording.t
	await _seconds(0.5)
	_check(is_equal_approx(viewer.recording.t, t0), "parada, a gravação continuou andando")
	_check(RecordingScene.taken_at(0.0) == 0 and RecordingScene.taken_at(RecordingScene.LENGTH) == 6, "ele devia sair com seis caixas")
	for id: String in RecordingScene.WINDOWS:
		var w: Array = RecordingScene.WINDOWS[id]
		for at: float in [float(w[0]) + 0.1, (float(w[0]) + float(w[1])) * 0.5, float(w[1]) - 0.1]:
			viewer.seek(at)
			await _frames(3)
			var where: Vector2 = viewer.visible_points().get(id, Vector2.INF)
			_check(where != Vector2.INF and where.y < viewer.size.y - EvidenceViewer.TIMELINE, "'%s' devia aparecer em %.1f s (%s)" % [id, at, str(where)])
		if float(w[0]) > 0.6:
			viewer.seek(float(w[0]) - 0.5)
			await _frames(3)
			_check(not viewer.visible_points().has(id), "'%s' aparece antes da hora" % id)
	# até o fim ela para; tocar de novo recomeça
	viewer.seek(RecordingScene.LENGTH - 0.2)
	viewer.set_playing(true)
	await _seconds(0.6)
	_check(not viewer.playing, "no fim, a gravação devia parar")
	viewer.set_playing(true)
	await _seconds(0.3)
	_check(viewer.playing and viewer.recording.t < 1.0, "tocar no fim devia recomeçar")


# ------------------------------------------------------------------ caderno

func _flow() -> void:
	var book := ui.mission_log
	book.show_tab(0)
	ui.push(book)
	await _frames(2)
	_check(book._tabs.current_tab == 0, "sem prova nova, o caderno devia ficar na aba em que estava")
	_check(book.evidence._empty.visible, "caderno vazio devia dizer o que fazer")
	ui.pop()
	for ev: String in ["ev_gravacao", "ev_mochila", "ev_depoimento"]:
		GameState.add_evidence(ev)
	ui.push(book)
	await _frames(3)
	_check(book._tabs.current_tab == MissionLog.TAB_EVIDENCE and book.evidence.selected == "ev_depoimento", "devia abrir na prova mais nova")
	_check(book._tabs.get_tab_title(MissionLog.TAB_EVIDENCE).contains("•"), "falta o aviso de prova por examinar")
	# relato: a frase certa anota, a outra deixa um comentário
	var lines := book.evidence.testimony._lines
	await _click_on(lines.get_child(2).get_child(0) as Button)
	_check((lines.get_child(2).get_child(1) as Label).visible and GameState.notes.is_empty(), "frase sem detalhe devia só comentar")
	await _click_on(lines.get_child(1).get_child(0) as Button)
	await _click_on(lines.get_child(3).get_child(0) as Button)
	_check(CaseFiles.is_examined("ev_depoimento"), "as frases do relato não foram anotadas: %s" % str(GameState.notes))
	# a lista troca de prova
	await _click_on(book.evidence._buttons["ev_mochila"])
	_check(book.evidence.selected == "ev_mochila" and book.evidence.viewer.visible, "a lista não trocou de evidência")
	_note_all("conecta")
	book.evidence.refresh("ev_mochila")
	await _frames(2)
	var go: Button = null
	for b in book.evidence._notes.find_children("*", "Button", true, false):
		go = b as Button
	_check(go != null, "falta o atalho para as ligações")
	if go != null:
		await _click_on(go)
	_check(book._tabs.current_tab == MissionLog.TAB_LINKS and book.links.case_id == "conecta", "o atalho não abriu as ligações do caso")
	_check(book._tabs.get_tab_title(MissionLog.TAB_LINKS).contains("•"), "falta o aviso de ligação possível")
	# errar, soltar e acertar
	await _click_on(book.links.card_button("ev_gravacao:olhar"))
	_check(book.links.picked == "ev_gravacao:olhar", "a primeira ficha não ficou presa na linha")
	await _act("ui_cancel")
	_check(book.links.picked == "" and book.visible, "voltar devia soltar a ficha antes de fechar o caderno")
	await _click_on(book.links.card_button("ev_gravacao:olhar"))
	await _click_on(book.links.card_button("ev_depoimento:rota"))
	_check(GameState.deductions.is_empty() and book.links._strip_title.text == "Não encaixa", "ligação errada devia só comentar")
	await _click_on(book.links.card_button("ev_gravacao:escudo"))
	await _click_on(book.links.card_button("ev_mochila:cracha"))
	_check(CaseFiles.is_solved("quem") and book.links.card_button("ded:quem") != null, "a ligação certa devia virar conclusão no mural")
	_check(book.links._strip_title.text.contains("+15 XP"), "falta dizer o que se ganhou: %s" % book.links._strip_title.text)
	for pair: Array in [["ev_gravacao:seis", "ev_mochila:bilhete"], ["ev_mochila:receita", "ev_depoimento:algo"]]:
		await _seconds(0.4)
		for key: String in pair:
			await _click_on(book.links.card_button(key))
	_check(CaseFiles.pending() == 0, "sobrou pergunta aberta")
	_check(not book._tabs.get_tab_title(MissionLog.TAB_LINKS).contains("•"), "o aviso devia sumir com tudo resolvido")
	# todas as fichas cabem no mural, mesmo no caso maior
	GameState.reset()
	_note_all("boa_mare")
	for q: Dictionary in CaseFiles.questions("boa_mare"):
		CaseFiles.link("boa_mare", q.liga[0][0], q.liga[0][1])
	book.links.show_case("boa_mare")
	await _frames(2)
	for key: String in book.links._cards:
		var b: Button = book.links._cards[key]
		if not Rect2(Vector2.ZERO, book.links._board.size).encloses(Rect2(b.position, b.size)):
			_fail("a ficha '%s' não cabe no mural" % key)
	_check(book.links._cards.size() == 18, "deviam ser 18 fichas, são %d" % book.links._cards.size())


## Teclado, controle e toque chegam a tudo que o mouse alcança.
func _devices() -> void:
	var book := ui.mission_log
	_collect("conecta")
	ui.push(book)
	await _frames(3)
	var tab := book._tabs.current_tab
	await _act("tab_next")
	_check(book._tabs.current_tab == tab + 1, "o atalho não trocou de aba")
	await _act("tab_prev")
	_check(book._tabs.current_tab == tab, "o atalho não voltou de aba")
	InputConfig.last_device = "gamepad"
	book.evidence.select("ev_mochila")
	book.evidence.focus_exam()
	book.evidence.viewer.aim_at("bilhete")
	await _frames(3)
	_check(book.evidence.viewer.aimed() == "bilhete", "o detalhe no centro devia ficar apontado")
	await _act("ui_accept")
	_check(CaseFiles.has_note("ev_mochila", "bilhete"), "confirmar não anotou o detalhe")
	await _act("ui_cancel")
	_check(book.visible and (book.evidence._buttons["ev_mochila"] as Button).has_focus(), "B devia voltar do exame para a lista")
	await _act("ui_cancel")
	_check(not book.visible, "B na lista devia fechar o caderno")
	# toque: dois dedos aproximam sem anotar nada
	InputConfig.last_device = "touch"
	ui.push(book)
	book.show_tab(MissionLog.TAB_EVIDENCE)
	book.evidence.select("ev_mochila")
	await _frames(3)
	var viewer := book.evidence.viewer
	var mid := viewer.get_global_transform_with_canvas() * (viewer.size * 0.5)
	var notes := GameState.notes.size()
	_finger(0, mid - Vector2(60, 0), true)
	_finger(1, mid + Vector2(60, 0), true)
	_slide(1, mid + Vector2(60, 0), mid + Vector2(150, 0))
	_finger(1, mid + Vector2(150, 0), false)
	_finger(0, mid - Vector2(60, 0), false)
	await _frames(2)
	_check(viewer.zoom > 1.3, "dois dedos não aproximaram (%.2f)" % viewer.zoom)
	_check(GameState.notes.size() == notes, "aproximar anotou sem querer")
	InputConfig.last_device = "keyboard"
	await _act("mission_log")
	_check(not book.visible, "a tecla do caderno devia fechá-lo")


## Nenhuma camada por cima dos menus pode segurar cliques: nem o letreiro de título enquanto aparece, nem depois.
func _menus_get_clicks() -> void:
	for wait: float in [1.5, 4.0]:
		ui.overlay.show_title("PRIMEIRO PLANTÃO DE UM NOME BEM COMPRIDO", "Um título largo", 3.0)
		await _seconds(wait)
		for menu: MenuScreen in [ui.main_menu, ui.pause_menu, ui.settings, ui.chapters, ui.mission_log, ui.map_screen, ui.summary]:
			ui.push(menu)
			await _frames(2)
			for y in range(40, vp.size.y, 100):
				for x in range(40, vp.size.x, 160):
					_mouse(Vector2(x, y))
					var over := vp.gui_get_hovered_control()
					if over == null or not (over == menu or menu.is_ancestor_of(over)):
						_fail("%s: em (%d, %d) o clique vai para %s" % [menu.name, x, y, str(over.get_path()) if over != null else "nada"])
						break
			checks += 1
			ui.clear_menus()
