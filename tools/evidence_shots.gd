extends Node
## Fotos da análise das evidências (validação visual), sem precisar do mundo.
##   xvfb-run -s "-screen 0 1920x1080x24" godot --path . res://tools/evidence_shots.tscn -- <pasta> provas [evidência]
##       cada prova como abre no exame e com cada detalhe de frente, de longe e aproximado
##   ... -- <pasta> caderno
##       as abas de evidências e de ligações do caderno, do começo ao caso resolvido

var out_dir := "user://fotos"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else out_dir
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_window().size = Vector2i(1920, 1080)
	RenderingServer.set_default_clear_color(UITheme.BG)
	if args.size() > 1 and args[1] == "caderno":
		await _notebook()
	else:
		await _exams(args[2] if args.size() > 2 else "")
	get_tree().quit(0)


func _exams(only: String) -> void:
	var viewer := EvidenceViewer.new()
	viewer.theme = UITheme.get_theme()
	viewer.position = Vector2(40, 40)
	viewer.size = Vector2(880, 660)
	add_child(viewer)
	for c: Dictionary in CaseFiles.cases():
		for ev: String in c.evidencias:
			var e := CaseFiles.exam(ev)
			if str(e.tipo) == "relato" or (only != "" and only != ev):
				continue
			viewer.show_exam(ev)
			if str(e.tipo) == "video":
				viewer.set_playing(false)
				for t: float in [0.9, 2.0, 3.4, 5.0, 6.6, 8.4, 9.6, 10.8, 11.7, 13.0]:
					viewer.seek(t)
					viewer._jump = 0.0
					await _shoot(viewer, "%s_t%04.1f" % [ev, t])
				continue
			await _shoot(viewer, ev + "_0abre")
			for p: Dictionary in e.pontos:
				viewer.zoom = 1.0
				viewer.aim_at(str(p.id))
				await _shoot(viewer, "%s_%s" % [ev, p.id])
				var at: Dictionary = viewer.visible_points()
				if not at.has(p.id):
					print("[fotos] ERRO: ", ev, " ", p.id, " não aparece de frente")
					continue
				viewer.zoom_by(2.4, at[p.id])
				await _shoot(viewer, "%s_%s_perto" % [ev, p.id])
				if p == e.pontos[0]:
					viewer.zoom_by(0.1, viewer.size * 0.5)
					viewer.turn_by(Vector2(70, 18))
					await _shoot(viewer, ev + "_9lado")


func _notebook() -> void:
	GameState.reset()
	var book := MissionLog.new()
	book.theme = UITheme.get_theme()
	add_child(book)
	book.open()
	book.show_tab(MissionLog.TAB_EVIDENCE)
	await _shoot(null, "caderno_00_vazio")
	for ev: String in ["ev_gravacao", "ev_mochila", "ev_depoimento"]:
		GameState.evidence.append(ev)
	book.open()
	await _shoot(null, "caderno_01_relato")
	book.evidence.testimony.choose("rota")
	(book.evidence.testimony.find_children("*", "Button", true, false)[2] as Button).pressed.emit()
	await _wait(0.5)
	await _shoot(null, "caderno_02_relato_anotado")
	book.evidence.select("ev_gravacao")
	book.evidence.viewer.aim_at("escudo")
	book.evidence.viewer._pick("escudo")
	await _wait(0.6)
	await _shoot(null, "caderno_03_gravacao")
	book.evidence.select("ev_mochila")
	book.evidence.focus_exam()
	book.evidence.viewer.aim_at("bilhete")
	book.evidence.viewer._pick("bilhete")
	await _wait(0.6)
	await _shoot(null, "caderno_04_mochila")
	_note_all("conecta")
	book.show_tab(MissionLog.TAB_LINKS)
	await _shoot(null, "caderno_05_mural")
	book.links.choose("ev_gravacao:olhar")
	(book.links._cards["ev_depoimento:rota"] as Button).grab_focus()
	await _shoot(null, "caderno_06_primeira_ponta")
	book.links.choose("ev_depoimento:rota")
	await _shoot(null, "caderno_07_nao_encaixa")
	book.links.choose("ev_gravacao:escudo")
	book.links.choose("ev_mochila:cracha")
	await _wait(0.5)
	await _shoot(null, "caderno_08_ligou")
	_solve("conecta")
	book.links.refresh()
	await _shoot(null, "caderno_09_resolvido")
	for ev: String in ["ev_lote_celulares", "ev_caderno_entregas", "ev_radio_base", "ev_papel_carimbo", "ev_depoimento_patio"]:
		GameState.evidence.append(ev)
	book.open()
	book.show_tab(MissionLog.TAB_EVIDENCE)
	book.evidence.select("ev_caderno_entregas")
	await _shoot(null, "caderno_10_dois_casos")
	_note_all("boa_mare")
	book.links.case_id = "boa_mare"
	book.show_tab(MissionLog.TAB_LINKS)
	await _shoot(null, "caderno_11_boa_mare")
	_solve("boa_mare")
	book.links.refresh()
	await _shoot(null, "caderno_12_boa_mare_resolvido")
	for i in [0, 3, 4, 5]:
		book.show_tab(i)
		await _shoot(null, "caderno_13_aba_%d" % i)


func _note_all(case_id: String) -> void:
	for c: Dictionary in CaseFiles.cases():
		if c.id == case_id:
			for ev: String in c.evidencias:
				for p: Dictionary in CaseFiles.points(ev):
					CaseFiles.take_note(ev, str(p.id))


func _solve(case_id: String) -> void:
	for q: Dictionary in CaseFiles.questions(case_id):
		var pair: Array = q.liga[0]
		CaseFiles.link(case_id, pair[0], pair[1])


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _shoot(c: Control, shot: String) -> void:
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if c != null:
		var k := Vector2(get_window().size) / get_viewport().get_visible_rect().size
		img = img.get_region(Rect2i(Vector2i(c.global_position * k), Vector2i(c.size * k)))
	img.save_png("%s/%s.png" % [out_dir, shot])
	print("[fotos] ", shot)
