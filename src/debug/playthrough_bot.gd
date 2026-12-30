extends Node
## Bot de testes de jogabilidade: joga um capítulo do começo ao fim usando os sistemas reais
## (Interactor, NPCs, DialogueManager, cinemáticas, HUD e menus). Para chegar aos alvos ele se
## teletransporta para um ponto livre e com linha de visada; depois interage pelo mesmo caminho
## do botão "E". As operações ele joga a pé, sem atalho (OperationBot), e as viagens de viatura, a vigia e
## a perseguição também (StoryBot). Ao final testa salvamento/continuação e os menus, e sai com código 0
## (sucesso) ou 1 (falhas). Erros de script/engine capturados durante a execução também reprovam.
##
## Uso: godot --headless --path . -- --bot [--capturas=/caminho/absoluto]
##   Prólogo:    [--desfecho=algemado|conduzido|liberado] [--carona=sim|nao] [--conceicao=sim|nao]
##               [--abordagem=associacao|direta]
##   Capítulo 1: --missao=m01_boa_mare [--plano=cerco|silencio|frente] [--carimbo=relatorio|major|guardado]
##               [--cida=sim|nao]   (fala também com quem é opcional)
##               --missao=m02_dois_pesos [--plano=portao|lateral|feira] [--carimbo=…] [--recibo=entrega|nega]
##               [--entrega=algemado|sem_algema|sozinho] [--folha=contou|entregue|guardada] [--cida=sim|nao]
##   Plantão:    --missao=plantao assume a viatura, atravessa a cidade, atende uma ocorrência inteira e anda de moto
##               (ShiftBot)
##   Folga:      --missao=folga [--base=carcara|porto] troca de roupa no vestiário, sai no carro de Ventura e o conserta na
##               oficina do Pilha (LeaveBot)
##   Capítulos:  [--analise=sim|nao] examina as provas no caderno e liga as anotações, clicando nos detalhes
##   Jogo salvo: --salvo=<arquivo.json>#<chave> abre um dos salvamentos do arquivo (tests/saves) pelo menu
##               e joga o resto da missão
## Capturas só com renderização real, ex.: xvfb-run; com --planos=sim, uma de cada plano das cinemáticas
## e de cada fala, para conferir enquadramentos. --ate=<objetivo> para ao chegar nele; --desde=<objetivo> salva o jogo no
## começo da missão, põe o salvamento nesse objetivo e continua dali, como quem abre uma partida salva (sem provas: use
## com --analise=nao).

const PROLOGUE := "m00_primeiro_plantao"
const SHIFT := "plantao"
const LEAVE := "folga"
const DESFECHOS := {"algemado": 0, "conduzido": 1, "liberado": 2}
const PLANOS := {"cerco": 0, "silencio": 1, "frente": 2, "portao": 0, "lateral": 1, "feira": 2}
const CARIMBOS := {"relatorio": 0, "major": 1, "guardado": 2}
const ENTREGAS := {"algemado": 0, "sem_algema": 1, "sozinho": 2}
const FOLHAS := {"contou": 0, "entregue": 1, "guardada": 2}
## Falas que só quem investigou ouve.
const INSIGHTS := {
	"m00_primeiro_plantao": ["dlg_pacheco_pistas:q2x", "dlg_pacheco_pistas:q3a", "dlg_conceicao:c4x", "dlg_diego:d2x", "dlg_diego:d4x"],
	"m01_boa_mare": ["dlg_m01_carimbo:k2x", "dlg_m01_carimbo:k5x", "dlg_m01_relatorio:t6x", "dlg_m01_relatorio:t7x"],
	"m02_dois_pesos": ["dlg_m02_galego:p1", "dlg_m02_galego:q1", "dlg_m02_galego:x1"],
}


var main: Node
var session: GameSession
var player: Player
var ui: UIRoot
var failures: Array[String] = []
var notes: Array[String] = []
var shots_dir := ""
var plan: Dictionary = {}
var opts := {"desfecho": "conduzido", "carona": "sim", "conceicao": "sim", "abordagem": "associacao",
	"missao": PROLOGUE, "plano": "", "carimbo": "", "cida": "sim", "analise": "sim", "planos": "nao", "ate": "",
	"recibo": "entrega", "entrega": "algemado", "folha": "contou", "salvo": "", "desde": "", "base": "carcara"}
var _logger := ErrorCounter.new()
var _t0 := 0
var _shots_taken: Dictionary = {}
var _spoken: Array[String] = []        # "diálogo:fala" de tudo que já se ouviu
var _on_foot := false         # sem teletransporte, que desfaria a operação e o que vem depois dela


func run(m: Node) -> void:
	main = m
	session = m.get("session")
	ui = m.get("ui")
	player = session.player
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.add_logger(_logger)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--capturas="):
			shots_dir = a.trim_prefix("--capturas=")
		for k: String in opts.keys():
			if a.begins_with("--%s=" % k):
				opts[k] = a.split("=", true, 1)[1]
	if DisplayServer.get_name() == "headless":
		shots_dir = ""
	if shots_dir != "":
		DirAccess.make_dir_recursive_absolute(shots_dir)
		Photo.rest(get_viewport())
	plan = {
		"dlg_pacheco_briefing:p1": 0, "dlg_pacheco_briefing:p5": 1,
		"dlg_rosa:r1": 0, "dlg_nonato:n3": 1,
		"dlg_pacheco_pistas:q6": 0 if opts.abordagem == "associacao" else 1,
		"dlg_pacheco_pistas:q8": 0 if opts.carona == "sim" else 1,
		"dlg_conceicao:c6": 0 if opts.conceicao == "sim" else 1,
		"dlg_diego:d6": int(DESFECHOS.get(opts.desfecho, 1)),
		"dlg_m01_duarte:m6": int(PLANOS.get(opts.plano, 0)),
		"dlg_m01_carimbo:k6": int(CARIMBOS.get(opts.carimbo, 0)),
		"dlg_m02_duarte:g1": 0 if opts.recibo == "entrega" else 1,
		"dlg_m02_aguiar:a11": 0 if opts.cida == "sim" else 1,
		"dlg_m02_marlene:m6": 0 if opts.cida == "sim" else 1,
		"dlg_m02_plano:p9": int(PLANOS.get(opts.plano, 0)), "dlg_m02_de_novo:r3": int(PLANOS.get(opts.plano, 0)),
		"dlg_m02_galego:i1": 0 if opts.analise == "sim" else 1,
		"dlg_m02_cais:d1": int(ENTREGAS.get(opts.entrega, 0)),
		"dlg_m02_fim:f5": int(FOLHAS.get(opts.folha, 0)),
	}
	DialogueManager.line_started.connect(func(l: Dictionary) -> void: _spoken.append("%s:%s" % [DialogueManager.active_id, l.id]))
	_play.call_deferred()


func _log(text: String) -> void:
	print("[bot %6.1fs] %s" % [(Time.get_ticks_msec() - _t0) / 1000.0, text])


func _fail(text: String) -> void:
	failures.append(text)
	_log("FALHA: " + text)


# ------------------------------------------------------------------ roteiro
func _play() -> void:
	_t0 = Time.get_ticks_msec()
	_log("opções: %s" % JSON.stringify(opts))
	# pasta própria por processo: não toca no salvamento do jogador nem em outro bot rodando junto
	SaveSystem.save_dir = "user://saves_bot/%d" % OS.get_process_id()
	SaveSystem.delete_save()
	if opts.salvo != "" and not _place_save(opts.salvo):
		_finish()
		return
	main.call("_enter_menu")
	ui.overlay.set_black(false)
	await _wait(1.2)
	await _shot("01_menu_principal")
	if not ui.main_menu.visible:
		_fail("menu principal não apareceu")
	if opts.salvo != "":
		main.call("_on_ui_action", "continue", null)
	elif opts.missao == PROLOGUE:
		main.call("_on_ui_action", "new_game", null)
	elif opts.missao in [SHIFT, LEAVE]:
		main.call("_on_ui_action", "free_shift", null)
	else:
		main.call("_on_ui_action", "play_chapter", opts.missao)
	await _wait(1.4)
	if int(main.get("state")) != 2:
		_fail("o jogo não entrou no estado JOGANDO")
	if opts.missao == "m02_dois_pesos" and opts.salvo == "" and opts.carimbo != "":
		GameState.set_flag("carimbo", opts.carimbo)          # o que ficou decidido na parte 1
	if opts.missao in [SHIFT, LEAVE]:
		await _shift()
		_finish()
		return
	if opts.salvo == "":
		await _movement_test()
	if opts.desde != "":
		await _jump_to(opts.desde)
	await _mission_loop()
	if opts.ate != "":
		return                       # parou no meio, para fotos: _finish já foi chamado
	await _summary_test()
	await _menus_test()
	await _save_load_test()
	_finish()


## Continua a missão de um dos objetivos dela, como se a partida tivesse sido salva ali.
func _jump_to(oid: String) -> void:
	if opts.plano != "":
		GameState.set_flag("plano_porto", opts.plano)
	for o: Dictionary in MissionManager.missions[opts.missao].objectives:
		if o.id == oid:
			break
		for ev in _evidence_of(o):
			GameState.add_evidence(ev)
	SaveSystem.save_game()
	var d := SaveSystem.read_save()
	d.mission.objective = oid
	var f := FileAccess.open(SaveSystem.slot_path(SaveSystem.CAMPAIGN), FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	main.call("_quit_to_menu")
	await _wait(1.6)
	main.call("_on_ui_action", "continue", null)
	await _wait(1.6)
	var here := str(MissionManager.current_objective().get("id", ""))
	_log("continuou em '%s'" % here)
	var list: Array = MissionManager.missions[opts.missao].objectives
	for i in range(list.find_custom(func(o: Dictionary) -> bool: return o.id == here), list.size()):
		var at: Variant = _place_of(list[i])
		if at == null:
			continue                  # uma cinemática: vale o lugar do que vem depois dela
		if player.global_position.distance_to(at) > 60.0:
			player.teleport((at as Vector3) + Vector3(0, 0.1, 0), 0.0)
			await _wait(0.6)
		return


## As provas que um objetivo dá a quem passa por ele.
func _evidence_of(obj: Dictionary) -> Array:
	var out: Array = obj.targets.duplicate() if obj.type == "collect" else []
	for a: Dictionary in obj.get("on_complete", []):
		if a.action == "evidence":
			out.append(str(a.id))
	for l: Dictionary in DialogueManager.dialogues.get(str(obj.get("dialogue", "")), {}).get("lines", {}).values():
		if (l.get("effects", {}) as Dictionary).has("evidence"):
			out.append(str(l.effects.evidence))
	return out


## Onde Ventura começa um objetivo (nulo se ele não tem lugar).
func _place_of(obj: Dictionary) -> Variant:
	match str(obj.type):
		"watch":
			return WorldRegistry.get_target_position(str(StoryWatch.data()[obj.watch].lugar.alvo))
		"confront":
			return WorldRegistry.get_target_position(str(obj.retry_at.target))
	var at: Variant = WorldRegistry.get_target_position(str(obj.targets[0] if obj.has("targets") else obj.get("target", "")))
	return null if at == null else (at as Vector3) + Vector3(0, 0, 3.0)


## Põe no lugar do salvamento da campanha um dos que estão no arquivo: "res://tests/saves/0.1.0.json#04".
func _place_save(which: String) -> bool:
	var all: Variant = Util.load_json(which.get_slice("#", 0))
	var d: Dictionary = all.get(which.get_slice("#", 1), {}) if all is Dictionary else {}
	if d.is_empty():
		_fail("não há o salvamento " + which)
		return false
	DirAccess.make_dir_recursive_absolute(SaveSystem.save_dir)
	var f := FileAccess.open(SaveSystem.slot_path(SaveSystem.CAMPAIGN), FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	opts.missao = str(d.mission.active_id)
	return true


## O plantão livre: assumir a viatura, atravessar a cidade, parar um carro furtado e entregar quem dirigia na delegacia. Ou um
## dia de folga, no carro de Ventura.
func _shift() -> void:
	var shift := ShiftBot.new(session)
	var leave := LeaveBot.new(session)
	for told: Signal in [shift.moment, leave.moment]:
		told.connect(func(id: String) -> void: await _shot(id))
	if opts.missao == LEAVE:
		await leave.play(Garage.bases().filter(func(b: Dictionary) -> bool: return b.id == opts.base)[0])
	else:
		await shift.play()
	for f in shift.hands.failures + leave.hands.failures:
		_fail(f)
	notes.append_array(Array(shift.notes + shift.hands.notes + leave.notes + leave.hands.notes))


func _movement_test() -> void:
	# A cinemática de abertura está rodando: o controle deve estar travado.
	if not session.cinematics.is_playing():
		_fail("cinemática de abertura não começou")
		return
	if opts.planos == "sim" and shots_dir != "":
		await _every_shot(session.cinematics.playing_id)
	else:
		await _wait(2.5)
		await _shot("02_cinematica_abertura")
		session.cinematics.skip()
	await _wait(0.6)
	if not player.control_enabled:
		_fail("controle não voltou após pular a cinemática")
	player.camera_rig.yaw = _open_way()
	var start := player.global_position
	player.use_input_override = true
	player.input_override = Vector2(0, -1)   # para frente
	await _wait_physics(120)                 # 2 s de física, independente do FPS
	player.input_override = Vector2.ZERO
	player.use_input_override = false
	await _wait_physics(30)
	var moved := Vector2(player.global_position.x - start.x, player.global_position.z - start.z).length()
	_log("andou %.1f m em 2 s de física (y %.2f → %.2f)" % [moved, start.y, player.global_position.y])
	if moved < 3.0:
		_fail("o personagem não se moveu com a entrada (%.2f m)" % moved)
	if player.global_position.y < start.y - 1.0:
		_fail("o personagem caiu do chão")
	await _shot("03_jogo_base")


## Para que lado Ventura tem mais caminho livre, a começar por onde já está olhando.
func _open_way() -> float:
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = WalkProbe.shape(0.32)
	q.collision_mask = BotPath.MASK
	q.exclude = [player.get_rid()]
	q.transform = Transform3D(Basis.IDENTITY, player.global_position + Vector3(0, (WalkProbe.LOW + WalkProbe.HIGH) * 0.5 + 0.1, 0))
	var best := player.camera_rig.yaw
	var most := 0.0
	for k: int in [0, 1, -1, 2, -2, 3, -3, 4]:
		var yaw := player.camera_rig.yaw + k * PI * 0.25
		q.motion = Vector3.FORWARD.rotated(Vector3.UP, yaw) * 8.0
		var free := space.cast_motion(q)[0]
		if free > most + 0.1:
			most = free
			best = yaw
	return best


func _mission_loop() -> void:
	var guard := 0
	while MissionManager.is_active() and guard < 60 and failures.size() < 6:
		guard += 1
		var obj := MissionManager.current_objective()
		var idx := MissionManager.objective_index
		var oid := str(obj.get("id", ""))
		var kind := str(obj.get("type", ""))
		_log("objetivo %d '%s' (%s): %s" % [idx, oid, kind, MissionManager.objective_text()])
		if oid == opts.ate:
			_finish()
			return
		match kind:
			"cinematic":
				await _do_cinematic(obj)
			"talk":
				if bool(obj.get("analise", false)) and opts.analise == "sim":
					await _investigate()
				await _do_talk(obj)
			"goto":
				if obj.has("car"):
					await _on_the_street(func(b: StoryBot) -> void: await b.travel(obj))
				else:
					await _do_goto(obj)
			"watch":
				await _on_the_street(func(b: StoryBot) -> void: await b.keep_watch())
			"chase":
				await _on_the_street(func(b: StoryBot) -> void: await b.hunt())
			"interact":
				await _do_interact(obj)
			"collect":
				await _do_collect(obj)
			"wait":
				await _wait(float(obj.get("seconds", 1.0)) + 0.4)
			"confront":
				await _do_confront(obj)
			_:
				_fail("tipo de objetivo desconhecido: " + kind)
				return
		var moved_on := func() -> bool: return MissionManager.objective_index != idx or not MissionManager.is_active()
		var advanced := await _wait_until(moved_on, 10.0)
		if not advanced:
			_fail("objetivo '%s' não foi concluído" % oid)
			return
	if MissionManager.is_active():
		_fail("missão não terminou")
	elif not MissionManager.completed_missions.has(opts.missao):
		_fail("missão não registrada como concluída")
	else:
		_log("missão concluída. flags: %s" % JSON.stringify(GameState.flags))
		_check_insights()


## Abre o caderno e investiga pelo caminho da interface: clica em cada detalhe à vista, marca as frases dos
## relatos e liga as anotações até não sobrar pergunta.
func _investigate() -> void:
	await _wait_until(_can_act, 6.0)
	var book: MissionLog = ui.mission_log
	main.call("_pause", book)
	await _wait(0.3)
	if opts.salvo != "":          # recolhidas antes de abrir o jogo salvo: o caderno só marca a aba com um ponto
		book.show_tab(MissionLog.TAB_EVIDENCE)
		await _wait(0.1)
	if not book.visible or not book.evidence.is_visible_in_tree():
		_fail("com prova nova, o caderno devia abrir na aba de evidências")
	for ev: String in GameState.evidence.duplicate():
		if CaseFiles.exam(ev).is_empty() or CaseFiles.is_examined(ev):
			continue
		book.evidence.select(ev)
		for p: Dictionary in CaseFiles.points(ev):
			var point := str(p.id)
			if book.evidence.viewer.visible:
				var viewer := book.evidence.viewer
				viewer.aim_at(point)
				await _wait(0.12)
				var at: Vector2 = viewer.visible_points().get(point, Vector2.INF)
				if at == Vector2.INF:
					_fail("detalhe '%s:%s' não aparece no exame" % [ev, point])
					continue
				await _tap(viewer, at)
			else:
				book.evidence.testimony.choose(point)
			if not CaseFiles.has_note(ev, point):
				_fail("detalhe '%s:%s' não foi anotado" % [ev, point])
		await _wait(0.5 if shots_dir != "" else 0.05)
		await _shot("exame_" + ev)
	var case_id := CaseFiles.case_in(MissionManager.active_id)
	book.links.case_id = case_id
	book.show_tab(MissionLog.TAB_LINKS)
	await _wait(0.2)
	var guard := 0
	while CaseFiles.answerable(case_id) > 0 and guard < 12:
		guard += 1
		for q: Dictionary in CaseFiles.questions(case_id):
			var pair := CaseFiles.answer_of(str(q.id))
			if not CaseFiles.is_solved(str(q.id)) and CaseFiles.is_open(q) and pair.size() == 2:
				for key: String in pair:
					await _tap(book.links.card_button(key), LinksTab.CARD * 0.5)
				if not CaseFiles.is_solved(str(q.id)):
					_fail("a ligação '%s' não respondeu à pergunta" % str(q.id))
				await _wait(0.4 if shots_dir != "" else 0.05)
				break
	await _shot("ligacoes_" + case_id)
	var t := CaseFiles.tally(MissionManager.active_id)
	_log("  caderno: %d evidências, %d de %d ligações" % [t.evidencias, t.ligacoes, t.ligacoes_total])
	if t.ligacoes != t.ligacoes_total:
		_fail("sobrou pergunta sem resposta no caderno")
	book.back()
	await _wait(0.3)
	if get_tree().paused:
		_fail("o jogo continuou pausado depois de fechar o caderno")
		main.call("_on_ui_action", "resume", null)


## Clique de verdade, pela janela: se algo estiver por cima, o teste percebe.
func _tap(c: Control, at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		ev.pressed = pressed
		ev.position = c.get_global_transform_with_canvas() * at
		ev.global_position = ev.position
		get_viewport().push_input(ev, true)
		await get_tree().process_frame


## Quem investigou ouve as falas a mais; quem não investigou não ouve nenhuma.
func _check_insights() -> void:
	var want: Array = (INSIGHTS.get(opts.missao, []) as Array).duplicate()
	if opts.missao == "m01_boa_mare" and opts.carimbo != "guardado":
		want.append("dlg_m01_relatorio:t8x")
	for id: String in want:
		if _spoken.has(id) != (opts.analise == "sim"):
			_fail("fala '%s' %s" % [id, "não apareceu para quem investigou" if opts.analise == "sim" else "apareceu sem investigação"])


func _do_cinematic(obj: Dictionary) -> void:
	var cid := str(obj.get("cinematic", ""))
	var ok := await _wait_until(func() -> bool: return session.cinematics.playing_id == cid, 4.0)
	if not ok:
		_fail("cinemática '%s' não começou" % cid)
		return
	if opts.planos == "sim" and shots_dir != "":
		await _every_shot(cid)
		return
	await _wait(2.2)
	await _shot("cin_" + cid)
	session.cinematics.skip()


## Uma foto no meio de cada plano; entre uma e outra, o tempo corre.
func _every_shot(cid: String) -> void:
	for i in 40:
		var there := func() -> bool:
			var p := session.cinematics.progress()
			return session.cinematics.playing_id != cid or (not p.is_empty() and (int(p.i) > i or (int(p.i) == i and float(p.k) > 0.55)))
		Engine.time_scale = 5.0
		await _wait_until(there, 40.0)
		Engine.time_scale = 1.0
		if session.cinematics.playing_id != cid:
			return
		if int(session.cinematics.progress().i) == i:
			await _shot("cin_%s_%d" % [cid, i])


func _do_talk(obj: Dictionary) -> void:
	var dlg := str(obj.get("dialogue", ""))
	if opts.cida == "sim":
		await _do_extras(obj)
	if DialogueManager.active_id != dlg:
		await _wait_until(func() -> bool: return DialogueManager.active_id == dlg or _can_act(), 6.0)
	if DialogueManager.active_id != dlg:
		var npc := WorldRegistry.get_entity(str(obj.get("target", ""))) as NPC
		if npc == null:
			_fail("NPC '%s' não existe" % str(obj.get("target", "")))
			return
		if not await _interact_with(npc.interactable, npc.global_position.y, _npc_front(npc)):
			return
	await _run_dialogue(dlg)


## Uma parte que se joga na rua, com as mãos do StoryBot. O que ele não conseguir é falha.
func _on_the_street(part: Callable) -> void:
	await _wait_until(_can_act, 6.0)
	_on_foot = true
	var b := StoryBot.new(session)
	b.moment.connect(func(m: String) -> void: _shot(m))
	await part.call(b)
	for f in b.hands.failures:
		_fail(f)
	var told := b.notes + b.hands.notes
	for n in told:
		_log("  " + n)
	notes.append_array(Array(told))


## Conversas opcionais do objetivo, com quem está por perto (as que valem prova são da coleta). Quem tem uma prova à mão
## fica para depois dela: é nela que o jogador pousa os olhos primeiro.
func _do_extras(obj: Dictionary) -> void:
	var extra: Dictionary = obj.get("npc_dialogues", {})
	for id: String in extra:
		if extra[id] is Dictionary and extra[id].has("evidence"):
			continue
		await _wait_until(_can_act, 6.0)
		var dlg := MissionManager.get_dialogue_for(id)
		var npc := WorldRegistry.get_entity(id) as NPC
		if dlg == "" or npc == null or not npc.visible:
			continue                       # já disse o que tinha a dizer, ou fugiu
		if await _interact_with(npc.interactable, npc.global_position.y, _npc_front(npc)):
			await _run_dialogue(dlg)


## A operação inteira, a pé; depois, a conversa com quem foi preso e ainda tem o que dizer.
func _do_confront(obj: Dictionary) -> void:
	_on_foot = true
	var op := OperationBot.new(session)
	op.moment.connect(func(m: String) -> void: _shot("operacao_" + m))
	var ended := await op.play()
	var def: Dictionary = StoryFight.data()[str(obj.operation)]
	var flag := str(def.flag)
	_log("  operação: %.0f s, plano '%s', fim '%s', %d rendidos em silêncio, %d conversas, vida %.0f" % [
		op.clock, GameState.get_flag(str(def.variante), ""), GameState.get_flag(flag, ""), op.taken, op.spoke, player.health])
	_log("  passo a passo: " + ", ".join(op.diary))
	if not ended:
		_fail("a operação não acabou")
		return
	await _wait(1.0)
	for a: Aftermath in get_tree().get_nodes_in_group(Aftermath.GROUP):
		for n in a._waiting.duplicate():
			if a.npc_prompt(n) != "" and await _interact_with(n.interactable, n.global_position.y, _npc_front(n)):
				await _run_dialogue("")


func _do_goto(obj: Dictionary) -> void:
	await _wait_until(_can_act, 6.0)
	var target: Variant = WorldRegistry.get_target_position(str(obj.get("target", "")))
	if target == null:
		_fail("alvo de goto inexistente: " + str(obj.get("target", "")))
		return
	var p: Vector3 = target
	var spots := _spots(p, _floor_below(p + Vector3(0, 1.0, 0), p.y), Vector3.ZERO, [0.6, 1.1, 1.7])
	if spots.is_empty():
		_fail("nenhum ponto livre perto de " + str(obj.get("target", "")))
		player.teleport(p, player.rotation.y)
		return
	player.teleport(spots[0], player.rotation.y)
	await _wait(0.4)
	await _shot("goto_" + str(obj.get("id", "")))


func _do_interact(obj: Dictionary) -> void:
	await _wait_until(_can_act, 6.0)
	var id := str(obj.get("target", ""))
	var e := WorldRegistry.get_entity(id)
	var it: Interactable = null
	var prefer := Vector3.ZERO
	if e is Door:
		it = (e as Door).interactable
		prefer = _door_out(id)
	elif e is EvidencePickup:
		it = (e as EvidencePickup).interactable
	elif e != null:                  # peça de uma máquina: o que ela oferece com este nome
		await _wait_until(func() -> bool: return _handle(e, id) != null, 20.0)
		it = _handle(e, id)
	if it == null:
		_fail("alvo de interação inexistente: " + id)
		return
	var p := it.get_interaction_point()
	await _interact_with(it, _floor_below(p, p.y - 1.0), prefer)


func _handle(e: Node, id: String) -> Interactable:
	for n: Interactable in e.find_children("*", "Interactable", true, false):
		if n.interact_id == id and n.is_available():
			return n
	return null


func _do_collect(obj: Dictionary) -> void:
	var extra: Dictionary = obj.get("npc_dialogues", {})
	var targets: Array = obj.get("targets", [])
	for t: Variant in targets:
		if t == targets[-1] and opts.cida == "sim":
			await _do_extras(obj)              # antes da última: com ela, o objetivo acaba
		var id := str(t)
		if GameState.has_evidence(id) or MissionManager.collected.has(id):
			continue
		await _wait_until(_can_act, 6.0)
		var e := WorldRegistry.get_entity(id)
		if e is EvidencePickup:
			var it := (e as EvidencePickup).interactable
			var p := it.get_interaction_point()
			if await _interact_with(it, _floor_below(p, p.y - 1.0), Vector3.ZERO):
				_log("  evidência coletada: %s" % id)
				await _wait(0.6)
				await _shot("evidencia_" + id)
			continue
		# Evidência obtida em conversa (depoimento)
		for npc_id: String in extra.keys():
			var entry: Variant = extra[npc_id]
			if entry is Dictionary and str(entry.get("evidence", "")) == id:
				var npc := WorldRegistry.get_entity(npc_id) as NPC
				if npc != null and await _interact_with(npc.interactable, npc.global_position.y, _npc_front(npc)):
					await _run_dialogue(str(entry.get("dialogue", "")))
		if not GameState.has_evidence(id):
			_fail("evidência não obtida: " + id)
	await _wait(0.3)


# ------------------------------------------------------------------ diálogo
func _run_dialogue(expected: String) -> void:
	var started := await _wait_until(func() -> bool: return DialogueManager.is_active(), 4.0)
	if not started:
		_fail("diálogo '%s' não começou" % expected)
		return
	var did := DialogueManager.active_id
	if expected != "" and did != expected:
		_fail("diálogo errado: esperado %s, veio %s" % [expected, did])
	var lines := 0
	var guard := 0
	await _wait(0.7)
	await _shot("dlg_" + did)
	while DialogueManager.is_active() and DialogueManager.active_id == did and guard < 120:
		guard += 1
		if DialogueManager.is_awaiting_choice():
			await _wait(0.35)
			await _shot("escolha_" + did)
			var line_id := str(DialogueManager.current_line.get("id", ""))
			var i := _choice_index(did, line_id)
			_log("  escolha %s:%s → %d \"%s\"" % [did, line_id, i,
				str((DialogueManager.current_line.choices as Array)[i].get("text", "")).left(48)])
			ui.dialogue_box.call("_pick", i)
		else:
			lines += 1
			await _wait(0.28)
			if opts.planos == "sim":
				await _shot("fala_%s_%s" % [did, str(DialogueManager.current_line.get("id", ""))])
			DialogueManager.advance()
		await get_tree().process_frame
	_log("  diálogo %s: %d falas" % [did, lines])


func _choice_index(did: String, line_id: String) -> int:
	var visible: Array = DialogueManager.current_line.get("choices", [])
	var key := "%s:%s" % [did, line_id]
	if not plan.has(key):
		return 0
	var full: Array = DialogueManager.dialogues[did]["lines"][line_id].get("choices", [])
	var want := int(plan[key])
	if want < 0 or want >= full.size():
		return 0
	for i in visible.size():
		if str(visible[i].get("text", "")) == str(full[want].get("text", "")):
			return i
	notes.append("escolha planejada %s não visível; usando a primeira" % key)
	return 0


# ------------------------------------------------------------------ aproximação e interação
func _can_act() -> bool:
	return player.control_enabled and not DialogueManager.is_active() and not session.cinematics.is_playing()


func _npc_front(npc: NPC) -> Vector3:
	return Vector3(-sin(npc.rotation.y), 0, -cos(npc.rotation.y))


func _door_out(id: String) -> Vector3:
	for key: String in session.world.layout.anchors.keys():
		if key.ends_with(":door_info"):
			var info: Variant = session.world.layout.anchors[key]
			if info is Dictionary and str(info.get("id", "")) == id:
				return info.get("out", Vector3.ZERO)
	return Vector3.ZERO


## Teleporta para pontos livres perto do alvo até o Interactor focar nele; então interage.
func _interact_with(it: Interactable, base_y: float, prefer: Vector3) -> bool:
	var p := it.get_interaction_point()
	var spots := _spots(p, base_y, prefer, [1.0, 1.4, 1.9, 2.5])
	if spots.is_empty():          # em cima de um balcão alto: o chão é o da rua
		spots = _spots(p, session.world.layout.surface_height(p.x, p.z), prefer, [1.0, 1.4, 1.9, 2.5])
	var tries := 0
	for s: Vector3 in spots:
		tries += 1
		if tries > 10:
			break
		var dir := p - s
		dir.y = 0.0
		_place(s, CityLayout.yaw_from_dir(dir))
		await _wait(0.3)
		player.interactor.refresh()
		if player.interactor.current == it:
			if player.interactor.try_interact():
				return true
	_fail("o Interactor não focou '%s' (%d pontos testados)" % [it.interact_id, tries])
	if it.is_available():
		it.interact(player)
		return true
	return false


func _place(p: Vector3, yaw: float) -> void:
	if not _on_foot:
		player.teleport(p, yaw)
	else:
		player.put(p, yaw)


func _floor_below(p: Vector3, fallback: float) -> float:
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p, p - Vector3(0, 4.0, 0), 1)
	q.exclude = [player.get_rid()]
	var hit := space.intersect_ray(q)
	return (hit.position as Vector3).y if not hit.is_empty() else fallback


## Pontos de chão livres ao redor de p (no mesmo nível de base_y), com visada até p. Primeiro os do lado de `prefer`,
## dos mais perto aos mais longe: com um balcão no meio, fala-se da frente dele, não de cima nem de trás.
func _spots(p: Vector3, base_y: float, prefer: Vector3, radii: Array) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var aside: Array[Vector3] = []
	var space := player.get_world_3d().direct_space_state
	var base_angle := atan2(prefer.x, prefer.z) if prefer.length() > 0.01 else 0.0
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.7
	for r: float in radii:
		for k in 16:
			var step := int(ceil(k / 2.0)) * (1 if k % 2 == 0 else -1)
			var ang := base_angle + step * TAU / 16.0
			var x := p.x + sin(ang) * r
			var z := p.z + cos(ang) * r
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, base_y + 1.6, z), Vector3(x, base_y - 2.5, z), 1)
			q.exclude = [player.get_rid()]
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				continue
			var f: Vector3 = hit.position
			if absf(f.y - base_y) > 0.6:
				continue
			var sq := PhysicsShapeQueryParameters3D.new()
			sq.shape = cap
			sq.transform = Transform3D(Basis.IDENTITY, f + Vector3(0, 0.95, 0))
			sq.collision_mask = 1 | 4 | 8 | 32
			sq.exclude = [player.get_rid()]
			if not space.intersect_shape(sq, 1).is_empty():
				continue
			var los := PhysicsRayQueryParameters3D.create(f + Vector3(0, 1.0, 0), p, 1)
			los.exclude = [player.get_rid()]
			var h2 := space.intersect_ray(los)
			if not h2.is_empty() and (h2.position as Vector3).distance_to(p) > 0.6:
				continue
			(out if absi(step) <= 3 or prefer == Vector3.ZERO else aside).append(f)
	return out + aside


# ------------------------------------------------------------------ telas e persistência
func _summary_test() -> void:
	var shown := await _wait_until(func() -> bool: return ui.summary.visible, 6.0)
	if not shown:
		_fail("resumo da missão não apareceu")
		return
	await _wait(0.6)
	await _shot("resumo_missao")
	if not get_tree().paused:
		_fail("o jogo não pausou no resumo")
	main.call("_on_ui_action", "resume", null)
	await _wait(0.5)
	if get_tree().paused or int(main.get("state")) != 2:
		_fail("não voltou ao jogo depois do resumo")


func _menus_test() -> void:
	var screens := {"pausa": ui.pause_menu, "mapa": ui.map_screen, "caderno": ui.mission_log, "config": ui.settings}
	for n: String in screens.keys():
		main.call("_pause", screens[n])
		await _wait(0.6)
		if not (screens[n] as Control).visible or not get_tree().paused:
			_fail("tela '%s' não abriu" % n)
		await _shot("menu_" + n)
		(screens[n] as MenuScreen).back()
		await _wait(0.3)
		if get_tree().paused and ui.pause_menu.visible:
			main.call("_on_ui_action", "resume", null)
			await _wait(0.2)
		if get_tree().paused:
			_fail("o jogo continuou pausado depois de fechar '%s'" % n)
			main.call("_on_ui_action", "resume", null)


func _save_load_test() -> void:
	_on_foot = false
	player.teleport(Vector3(-40, 0.3, 240), 0.0)
	await _wait(0.6)
	var pos := player.global_position
	if not SaveSystem.save_game():
		_fail("falha ao salvar")
		return
	var data := SaveSystem.read_save()
	if not (data.get("mission", {}).get("completed", []) as Array).has(opts.missao):
		_fail("salvamento sem a missão concluída")
	var flags := GameState.flags.duplicate()
	var evidence := GameState.evidence.size()
	var book := [GameState.notes.duplicate(), GameState.deductions.duplicate()]
	main.call("_quit_to_menu")
	await _wait(1.6)
	if not ui.main_menu.visible:
		_fail("não voltou ao menu principal")
	main.call("_on_ui_action", "continue", null)
	await _wait(1.6)
	var d := player.global_position.distance_to(pos)
	var other := flags.keys().filter(func(k: Variant) -> bool: return not _same(flags[k], GameState.flags.get(k)))
	_log("continuar: jogador a %.2f m do ponto salvo; evidências %d; flags diferentes: %s" % [d, GameState.evidence.size(), other])
	if d > 1.5:
		_fail("posição não restaurada (%.2f m)" % d)
	if GameState.evidence.size() != evidence or not _same(GameState.flags, flags) or not _same(book, [GameState.notes, GameState.deductions]):
		_fail("estado do jogo não restaurado")
	if not MissionManager.completed_missions.has(opts.missao):
		_fail("missões concluídas não restauradas")
	await _shot("continuar_orla")


## O mesmo estado, antes e depois de passar pelo arquivo (no JSON, 1 volta como 1.0).
static func _same(a: Variant, b: Variant) -> bool:
	return JSON.parse_string(JSON.stringify(a, "", true)) == JSON.parse_string(JSON.stringify(b, "", true))


func _finish() -> void:
	await _wait(0.3)
	OS.remove_logger(_logger)
	var errs := _logger.errors.duplicate()
	_log("---------------------------------------------")
	_log("tempo total: %.1f s" % ((Time.get_ticks_msec() - _t0) / 1000.0))
	_log("XP %d · patente %s · reputação %s" % [GameState.xp, GameState.rank_name(), JSON.stringify(GameState.reputation)])
	for n in notes:
		_log("nota: " + n)
	for w: String in _logger.warnings.slice(0, 12):
		_log("aviso da engine: " + w)
	for e: String in errs.slice(0, 20):
		_log("ERRO da engine: " + e)
	if not errs.is_empty():
		failures.append("%d erros de engine/script durante o teste" % errs.size())
	if failures.is_empty():
		var what: String = {PROLOGUE: opts.desfecho, SHIFT: SHIFT, LEAVE: LEAVE}.get(opts.missao, "%s, %s" % [opts.missao, opts.plano])
		_log("RESULTADO: SUCESSO (%s)" % what)
	else:
		_log("RESULTADO: %d FALHA(S)" % failures.size())
		for f in failures:
			_log("  - " + f)
	SaveSystem.delete_save()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveSystem.save_dir))
	get_tree().quit(0 if failures.is_empty() else 1)


# ------------------------------------------------------------------ utilidades
func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _wait_physics(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


func _wait_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await get_tree().process_frame
		t += get_process_delta_time()
	return bool(cond.call())


func _shot(shot_name: String) -> void:
	if shots_dir == "" or _shots_taken.has(shot_name) or not Photo.wanted(shot_name):
		return
	_shots_taken[shot_name] = true
	var cam := session.camera_rig
	_log("  câmera %s modo=%s braço=%.2f | jogador %s malha=%s" % [
		str(cam.camera.global_position.snapped(Vector3.ONE * 0.01)), cam.mode, cam.arm_length(),
		str(player.global_position.snapped(Vector3.ONE * 0.01)), str(player.rig.mesh_instance.visible)])
	var path := shots_dir.path_join("%02d_%s.png" % [_shots_taken.size(), shot_name])
	if await Photo.take(get_viewport(), path):
		_log("captura: " + path)
