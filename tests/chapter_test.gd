extends "res://tests/game_test.gd"
## Teste do Capítulo 1 (parte 1) e do motor de operações (StoryFight, objetivo "confront"): o cenário que
## entra e sai de cena, os três planos, a queda com nova tentativa, a desistência, o jogo salvo no meio,
## a conversa com quem foi preso, as provas e o fim. O caminho pela interface é do bot
## (--bot --missao=m01_boa_mare).
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/chapter_test.tscn [-- _talked _silent ... vezes=N]

const MISSION := "m01_boa_mare"
const CASES := ["_doors", "_story", "_talked", "_silent", "_rushed", "_falls", "_walks_away", "_saved", "_replayed", "_offered", "_stage"]

var summaries: Array[Dictionary] = []


func _ready() -> void:
	tag = "capitulo"
	var only: Array = []
	var times := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("vezes="):
			times = a.trim_prefix("vezes=").to_int()
		elif a.begins_with("_"):
			only.append(a)
	if not await _start_shift():
		return
	session.mission_summary.connect(func(s: Dictionary) -> void: summaries.append(s))
	for k in times:
		for test: String in CASES:
			if not only.is_empty() and not only.has(test):
				continue
			var t0 := Time.get_ticks_msec()
			var f0 := Engine.get_physics_frames()
			await call(test)
			await _leave()
			print("· %s: %.1f s (%.0f s de jogo)" % [test, (Time.get_ticks_msec() - t0) / 1000.0, (Engine.get_physics_frames() - f0) / 60.0])
	SaveSystem.delete_save(SaveSystem.CAMPAIGN)
	_finish()


# ------------------------------------------------------------------ gestos

func _objective() -> String:
	return str(MissionManager.current_objective().get("id", ""))


func _flag(f: String) -> bool:
	return bool(GameState.get_flag(f, false))


## Muda Ventura de lugar sem a cerimônia do teletransporte, que desfaria a operação.
func _put(p: Vector3, yaw: float = 0.0) -> void:
	player.global_position = p
	player.rotation.y = yaw
	player.velocity = Vector3.ZERO
	player.camera_rig.yaw = yaw


func _npc(id: String) -> NPC:
	return session.entities.npc(id)


func _in_yard(u: float, v: float) -> Vector3:
	return Vector3(u - 515.0, 0.16, v - 510.0)


func _operation() -> StoryFight:
	var o := session.mission_director.operation
	return o if o != null and is_instance_valid(o) else null


## Começa o capítulo e pula a abertura.
func _open(flags: Dictionary = {}) -> void:
	session.play_chapter(MISSION)
	police.calls.enabled = false
	for k: String in flags:
		GameState.set_flag(k, flags[k])
	await _skip("cin_m01_intro")
	_check(_objective() == "briefing", "depois da abertura vem a conversa com a Major")


func _skip(cinematic: String) -> void:
	await _until(func() -> bool: return session.cinematics.playing_id == cinematic, 4.0)
	_check(session.cinematics.playing_id == cinematic, "toca '%s' (tocando '%s', objetivo '%s')" % [cinematic, session.cinematics.playing_id, _objective()])
	await _seconds(0.4)
	session.cinematics.skip()
	await _seconds(0.4)


## Vai direto a um objetivo, com o cenário dele montado.
func _jump(objective: String) -> void:
	MissionManager._enter_objective(MissionManager._index_of(objective))
	await _seconds(0.4)


## Da base à esquina, com o plano já escolhido.
func _at_the_corner(plan: String, flags: Dictionary = {}) -> void:
	await _open(flags)
	GameState.set_flag("plano", plan)
	await _jump("chegada")
	await _skip("cin_m01_chegada")
	_check(_objective() == "esquina", "chega à esquina")


## Da esquina à operação montada e com a malha pronta.
func _into(plan: String, flags: Dictionary = {}) -> Confrontation:
	await _at_the_corner(plan, flags)
	await _jump("operacao")
	return await _operation_ready()


func _operation_ready() -> Confrontation:
	await _until(func() -> bool: return _operation() != null and _operation().fight != null and _operation().fight.grid.is_ready(), 12.0)
	var op := _operation()
	_check(op != null and op.fight != null, "a operação começa")
	return op.fight if op != null else null


## Fala com alguém da história pelo mesmo caminho do botão de interagir.
func _talk(id: String, dialogue: String, picks: Dictionary = {}) -> void:
	var n := _npc(id)
	_near(n)
	await _seconds(0.3)
	n._on_interacted(player)
	await _converse(dialogue, picks)


## Conversa até o fim. `picks`: que escolha fazer em cada fala (a primeira, se não disser).
func _converse(dialogue: String, picks: Dictionary = {}) -> void:
	_check(DialogueManager.active_id == dialogue, "abre '%s' (veio '%s', objetivo '%s')" % [dialogue, DialogueManager.active_id, _objective()])
	var t := 0.0
	while DialogueManager.active_id == dialogue and dialogue != "" and t < 90.0:
		if DialogueManager.is_awaiting_choice():
			DialogueManager.choose(int(picks.get(str(DialogueManager.current_line.get("id", "")), 0)))
		else:
			DialogueManager.advance()
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	_check(DialogueManager.active_id != dialogue, "'%s' termina" % dialogue)


## Algema e socorre quem espera, até a operação acabar.
func _wrap_up(f: Confrontation, limit: float = 60.0) -> void:
	var bot := FightBot.new(f, 5)
	var t := 0.0
	while is_instance_valid(f) and f.phase != Confrontation.Phase.OVER and t < limit:
		bot.tick(get_physics_process_delta_time())
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	bot.stop()
	Input.action_release("sprint")
	if is_instance_valid(f) and f.phase != Confrontation.Phase.OVER:
		_fail("a operação não termina: %s; Pacheco %s; Ventura %s" % [
			str(f.foes.map(func(o: Opponent) -> String: return "%s %s %s" % [o.key, Opponent.State.find_key(o.state), _uv(o.position())])),
			str(f.allies.map(func(a: Ally) -> String: return "%s %s" % [Ally.State.find_key(a.state), _uv(a.position())])), _uv(player.global_position)])


## Posição no pátio, em [u, v], para os recados de falha.
func _uv(p: Vector3) -> String:
	return "[%.1f, %.1f]" % [p.x + 515.0, p.z + 510.0]


func _leave() -> void:
	session.end_session()
	player.use_input_override = false
	player.input_override = Vector2.ZERO
	Input.action_release("sprint")
	await _seconds(0.5)
	_check(police.is_idle(), "nada pendente ao sair")
	_check(is_equal_approx(Engine.time_scale, 1.0), "o tempo volta ao normal")


# ------------------------------------------------------------------ casos

## Toda porta da história deixa passar quando está aberta e barra quando está fechada: Ventura anda de
## verdade, com colisão, de fora para dentro.
func _doors() -> void:
	session.play_chapter(MISSION)
	await _skip("cin_m01_intro")
	police.desk.set_physics_process(false)      # fora de uma entrega, o balcão tranca a porta da custódia
	for id: String in session.entities.doors:
		var d := session.entities.door(id)
		var out := d.global_transform.basis.z * d._sign
		var mid := d.global_position + d.global_transform.basis.x * d.width * 0.5
		for open: bool in [false, true]:
			d.locked = false
			d.set_open(open, true)
			player.teleport(mid + out * 1.3, CityLayout.yaw_from_dir(-out))
			await _seconds(0.4)
			player.camera_rig.yaw = CityLayout.yaw_from_dir(-out)
			player.use_input_override = true
			player.input_override = Vector2(0, -1)
			await _seconds(1.5)
			player.input_override = Vector2.ZERO
			player.use_input_override = false
			var inside := (player.global_position - mid).dot(-out)
			var hits: Array = range(player.get_slide_collision_count()).map(func(i: int) -> String: return str(player.get_slide_collision(i).get_collider()))
			_check(inside > 0.5 if open else inside < 0.0, "%s %s (%.2f m para dentro; encosta em %s)" % [id, "aberta deixa passar" if open else "fechada barra", inside, hits])
	police.desk.set_physics_process(true)


## Da base à esquina: quem está em cena, a conversa a três, o cenário do pátio e a dica de Dona Cida.
func _story() -> void:
	session.new_shift()          # larga o que estiver em andamento: o cenário da missão tem de ser desfeito
	await _seconds(0.5)
	_check(not _npc("npc_duarte").visible, "a Major não fica na base fora da história")
	await _open()
	var major := _npc("npc_duarte")
	var pacheco := _npc("npc_pacheco")
	_check(major.visible and pacheco.global_position.distance_to(major.global_position) < 3.0, "a Major e Pacheco esperam juntos")
	_check(player.global_position.distance_to(major.global_position) < 12.0, "Ventura começa perto deles")
	_check(GameState.get_flag("desfecho") == "conduzido", "quem não jogou o Prólogo parte de um desfecho suposto")
	_near(major)
	await _seconds(0.3)
	major._on_interacted(player)
	await get_tree().process_frame
	_check(DialogueManager.participants.get("pacheco") == pacheco, "Pacheco participa da conversa")
	await _converse("dlg_m01_duarte", {"m6": 1})
	_check(GameState.get_flag("plano") == "silencio", "o plano fica escolhido")
	await _skip("cin_m01_chegada")
	_check(not major.visible, "a Major não está no Centro")
	_check(player.global_position.distance_to(Vector3(-478, 0, -485)) < 3.0, "Ventura chega à esquina (%s)" % player.global_position)
	_check(pacheco.global_position.distance_to(Vector3(-476, 0, -486)) < 2.0, "Pacheco também")
	var gate := session.entities.door("portao_patio")
	var side := session.entities.door("porta_lateral_patio")
	_check(gate.is_open and not side.is_open and not side.locked, "o portão está aberto e a porta lateral, destrancada")
	_check(_npc("npc_jo").visible and _npc("npc_wesley").visible, "tem gente trabalhando no pátio")
	_check(session.entities.vehicle("viatura_boa_mare").visible, "a viatura está na Rua do Rosário")
	_check(absf(world.time_of_day.hour - 16.8) < 0.1 and world.time_of_day.paused, "são quase cinco da tarde, e a hora espera")
	await _talk("npc_cida", "dlg_m01_cida", {"c3": 1, "c5b": 0})
	_check(_flag("sabe_bira") and _flag("falou_cida"), "Dona Cida conta sobre Bira")
	var cida := _npc("npc_cida")
	var from := cida.global_position
	await _until(func() -> bool: return cida.global_position.distance_to(from) > 4.0, 10.0)
	_check(cida.global_position.distance_to(from) > 4.0, "e vai embora mais cedo, contornando quem está no caminho")
	_check(MissionManager.get_dialogue_for("npc_cida") == "", "a conversa dela não se repete")
	await _talk("npc_pacheco", "dlg_m01_esquina", {"es": 1})
	_check(GameState.get_flag("plano") == "cerco", "dá para mudar de plano na esquina")
	_check(_objective() == "operacao", "a operação começa depois da conversa")
	var f := await _operation_ready()
	_check(f.allies.size() == 1, "no plano de se anunciar, Pacheco vai junto")
	_check(f.extra_ways.has("filha"), "o que Dona Cida contou vira um jeito de falar com Bira")


## Numa conversa, quem só está de passagem não para na frente da câmera, e o rosto de quem fala recebe luz.
func _stage() -> void:
	await _at_the_corner("cerco")
	var pacheco := _npc("npc_pacheco")
	var light := player.camera_rig.face_light
	var walking := func() -> Array[NPC]: return session.crowd.active.filter(func(n: NPC) -> bool: return not n._path.is_empty() and n.scene == null)
	await _until(func() -> bool: return walking.call().size() >= 2, 10.0)
	_check(walking.call().size() >= 2, "tem gente passando na rua")
	_near(pacheco)
	await _seconds(0.3)
	var between := (player.global_position + pacheco.global_position) * 0.5
	for n: NPC in walking.call().slice(0, 2):
		n.global_position = between
	_check(not light.visible, "sem conversa, a luz de rosto fica apagada")
	pacheco._on_interacted(player)
	await get_tree().process_frame
	_check(DialogueManager.active_id == "dlg_m01_esquina", "a conversa começa")
	var close := session.crowd.people_near(between, DialogueDirector.STAGE)
	_check(close.is_empty(), "ninguém da multidão fica no quadro (%d por perto)" % close.size())
	_check(light.visible and light.global_position.distance_to(pacheco.head_position()) < 2.2, "o rosto de quem fala é iluminado")
	_check(light.light_energy >= FaceLight.SUNLIT and light.light_energy <= FaceLight.SHADE, "sem exagero (%.2f)" % light.light_energy)
	await _converse("dlg_m01_esquina", {"ec": 0})
	await _seconds(0.5)
	_check(not light.visible, "e a luz se apaga com o fim da conversa")
	await _framing(pacheco)
	player.face_towards(pacheco.global_position)
	var away := CityLayout.yaw_from_dir(player.global_position - pacheco.global_position)
	player.put(player.global_position, away)
	await _seconds(0.5)
	_check(absf(angle_difference(player.rotation.y, away)) < 0.05, "levado a outro lugar, Ventura não se vira de volta para quem olhava")


## Os planos de uma conversa: a câmera não troca de lado, e no plano fechado só há o rosto de quem fala.
func _framing(pacheco: NPC) -> void:
	var cam := player.camera_rig.camera
	var line := func(who: String, next: String, shot: String) -> Dictionary: return {"speaker": who, "text": "Uma fala qualquer, só para a câmera.", "vo": "", "next": next, "shot": shot}
	DialogueManager.start_inline("dlg_teste_planos", {"start": "a", "lines": {
		"a": line.call("pacheco", "b", ""), "b": line.call("ventura", "c", ""), "c": line.call("pacheco", "d", ""),
		"d": line.call("pacheco", "e", "close"), "e": line.call("ventura", "f", "close"), "f": line.call("ventura", "end", "wide"),
	}}, {"ventura": player, "pacheco": pacheco})
	var sides: Array[float] = []
	var quality: Dictionary = Settings.profile
	Settings.profile = quality.duplicate()
	Settings.profile["dof"] = true
	for id: String in ["a", "b", "c", "d", "e", "f"]:
		await _seconds(1.2 if id == "a" else 0.4)
		_check(str(DialogueManager.current_line.get("id", "")) == id, "fala %s em cena" % id)
		var pair := DialogueShots.Pair.new(player.head_position(), pacheco.head_position(), Vector3.FORWARD, id in ["b", "e", "f"])
		sides.append(pair.side_of(cam.global_position))
		if id in ["b", "c", "d", "e"]:
			var ray := PhysicsRayQueryParameters3D.create(cam.global_position, pair.subject, 1 | 2 | 4 | 32, [player.get_rid() if pair.ventura_speaks else pacheco.get_rid()])
			_check(player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(), "fala %s: nada tapa o rosto" % id)
			_check(cam.is_position_in_frustum(pair.subject), "fala %s: o rosto está no quadro" % id)
			var front := (cam.global_position - pair.subject).normalized().dot(-pair.fwd)
			_check(front > 0.6, "fala %s: visto de frente (%.2f)" % [id, front])
		var far := cam.global_position.distance_to(pair.subject)
		if id in ["d", "e"]:
			_check(far < DialogueShots.CLOSE + DialogueShots.PUSH + 0.1, "plano fechado chega perto (%.2f m)" % far)
			_check(cam.attributes != null, "e desfoca o fundo")
		else:
			_check(cam.attributes == null, "fala %s: tudo nítido" % id)
		DialogueManager.advance()
	_check(sides.min() == sides.max(), "a câmera fica sempre do mesmo lado da conversa %s" % str(sides))
	await _seconds(0.3)
	_check(not DialogueManager.is_active() and player.camera_rig.mode == "follow", "e volta para as costas de Ventura no fim")
	Settings.profile = quality


## Pelo portão, conversando: Bira cede, dá a entrevista, e o capítulo vai até o fim.
func _talked() -> void:
	var f := await _into("cerco", {"sabe_bira": true})
	if f == null:
		return
	_check(f.phase == Confrontation.Phase.SNEAK and f.foes.size() == 4, "quatro pessoas, e ninguém percebeu nada")
	_check(MissionManager.objective_text().begins_with("Vá até o portão"), "a HUD diz o que fazer (%s)" % MissionManager.objective_text())
	_check(MissionManager.get_waypoints().size() == 1, "e aponta o portão")
	var path := f.grid.path(player.global_position, _in_yard(-8, 20))
	_check(not path.is_empty(), "dá para ir a pé da esquina ao pátio")
	_check(f.grid.line_free(f.grid.cell_of(_in_yard(-8, 25)), f.grid.cell_of(_in_yard(-8, 20))), "pelo portão aberto")
	_check(not f.grid.line_free(f.grid.cell_of(_in_yard(40, -13)), f.grid.cell_of(_in_yard(36, -13))), "e a porta lateral, fechada, barra")
	_put(_in_yard(-8, 24.6), 0.0)
	await _until(func() -> bool: return f.phase == Confrontation.Phase.STANDOFF, 3.0)
	_check(f.phase == Confrontation.Phase.STANDOFF, "Ventura se anuncia ao chegar ao portão")
	_check(f.tension < 0.4, "quem se anuncia começa com pouca tensão (%.2f)" % f.tension)
	await _seconds(3.4)
	_check(f.can_talk(), "dá para conversar com Bira do portão (%.1f m)" % f.leader().position().distance_to(player.global_position))
	f.order()
	await _advance_to_choice()
	_check(_acts().has("filha") and _acts().has("diaria") and _acts().size() <= DialogueBox.MAX_CHOICES, "os argumentos desta história estão na lista %s" % str(_acts()))
	await _choose("filha")
	_check(_flag("prometeu_ligacao"), "a promessa fica anotada")
	await _talk_down(f)
	_check(f.active_foes().is_empty() and not f.fought, "largam as armas sem um tiro")
	await _wrap_up(f)
	_check(GameState.get_flag("patio_como") == "conversa", "a história lembra que foi na conversa (%s)" % GameState.get_flag("patio_como"))
	_check(_objective() == "recolher", "a missão segue para as provas (%s)" % _objective())
	await _interview()
	await _evidence()
	await _ending({"k6": 1})


## Bira espera a viatura sentado; dá para falar com ele uma vez, e a viatura não o leva antes disso.
func _interview() -> void:
	var bira: NPC = null
	for n in get_tree().get_nodes_in_group(Aftermath.GROUP)[0]._waiting:
		if n.display_name == "Bira" or n.person.first_name == "Bira":
			bira = n
	_check(bira != null, "Bira espera a viatura")
	if bira == null:
		return
	_check(bira._prompt() == "Falar com Bira", "e tem o que dizer (%s)" % bira._prompt())
	_near(bira)
	await _seconds(0.3)
	bira._on_interacted(player)
	await _converse("dlg_m01_bira")
	_check(GameState.get_flag("ligou_filha") == true, "Ventura cumpre a promessa")
	_check(_flag("dica_carimbo"), "Bira fala do carimbo")
	_check(bira._prompt() == "", "a conversa acontece uma vez só")
	await _until(func() -> bool: return get_tree().get_nodes_in_group(Aftermath.GROUP).is_empty(), 150.0)
	_check(get_tree().get_nodes_in_group(Aftermath.GROUP).is_empty(), "a viatura leva todo mundo e vai embora")


func _evidence() -> void:
	for id: String in ["ev_lote_celulares", "ev_caderno_entregas", "ev_radio_base", "ev_papel_carimbo"]:
		var e: EvidencePickup = session.entities.evidence.get(id)
		_check(e != null and e.is_active(), "%s pode ser examinada" % id)
		e.interactable.interact(player)
		await _seconds(0.2)
		_check(GameState.has_evidence(id), "%s vai para o caderno" % id)
	_check(_objective() == "recolher", "ainda falta ouvir quem trabalhava ali")
	var jo := _npc("npc_jo")
	_check(jo.busy_by == null and jo.rig.pose != "cower", "Jô está livre para falar (%s)" % jo.rig.pose)
	await _talk("npc_wesley", "dlg_m01_wesley")
	await _seconds(2.5)
	_check(_npc("npc_wesley").is_walking(), "Wesley corre para a prova")
	await _talk("npc_jo", "dlg_m01_jo")
	_check(GameState.has_evidence("ev_depoimento_patio"), "Jô presta depoimento")
	_check(_objective() == "carimbo", "com as cinco provas, falta mostrar a Pacheco (%s)" % _objective())


## Do carimbo ao resumo, e o Centro volta ao que era.
func _ending(picks: Dictionary) -> void:
	await _talk("npc_pacheco", "dlg_m01_carimbo", picks)
	await _skip("cin_m01_major")
	_check(_npc("npc_duarte").visible and _npc("npc_duarte").global_position.distance_to(player.global_position) < 4.0, "a Major chega")
	_check(session.entities.vehicle("viatura_major").visible, "de viatura")
	_check(DialogueManager.participants.get("pacheco") == _npc("npc_pacheco"), "a conversa é a três")
	await _converse("dlg_m01_relatorio")
	await _skip("cin_m01_fim")
	await _seconds(1.6)
	_check(not MissionManager.is_active() and MissionManager.completed_missions.has(MISSION), "o capítulo termina")
	_check(summaries.size() > 0 and str(summaries[-1].title).begins_with("Capítulo 1") and (summaries[-1].decisions as Array).size() >= 4, "e o resumo conta o que foi decidido")
	var gate := session.entities.door("portao_patio")
	_check(gate.locked and not gate.is_open and session.entities.door("porta_lateral_patio").locked, "o pátio fica fechado")
	_check(not _npc("npc_duarte").visible and not _npc("npc_jo").visible and not _npc("npc_wesley").visible, "quem era da história sai de cena")
	_check(not session.entities.vehicle("viatura_major").visible and not session.entities.vehicle("viatura_boa_mare").visible, "as viaturas também")
	_check(not world.time_of_day.paused, "o relógio volta a andar")
	await _seconds(0.3)
	_check(Campaign.completed().has(MISSION), "o fim fica salvo")


## Pela porta lateral: Pacheco espera no portão e cada um é rendido pelas costas.
func _silent() -> void:
	var f := await _into("silencio")
	if f == null:
		return
	_check(f.allies.is_empty(), "Pacheco fica do lado de fora")
	_check(MissionManager.objective_text().begins_with("Entre pela porta lateral"), "a HUD manda para a porta lateral")
	await _until(func() -> bool: return _npc("npc_pacheco").global_position.distance_to(_in_yard(-2.6, 24.4)) < 1.0, 40.0)
	_check(_npc("npc_pacheco").global_position.distance_to(_in_yard(-2.6, 24.4)) < 1.0, "e espera encostado no portão (%s)" % _npc("npc_pacheco").global_position)
	var before := f.grid.path(_in_yard(39.5, -13), _in_yard(34, -13))
	session.entities.door("porta_lateral_patio").set_open(true)
	await _seconds(1.2)
	var after := f.grid.path(_in_yard(39.5, -13), _in_yard(34, -13))
	_check(not after.is_empty() and (before.is_empty() or after.size() <= before.size()), "abrir a porta lateral abre caminho na malha")
	player.crouching = true
	_put(_in_yard(36, -13), PI * 0.5)
	await _seconds(0.6)
	_check(f.phase == Confrontation.Phase.SNEAK, "ninguém vê Ventura entrar")
	# de um em um, na ordem em que ninguém vê o companheiro cair: Nando, só quando a ronda o leva para longe
	for k: String in ["tito", "leo", "nando", "bira"]:
		var o: Opponent = _operation()._foes[k]
		if k == "nando":
			await _until(func() -> bool: return o.position().x < _in_yard(-15, 0).x and o._t > 0.0, 60.0)
		o._t = 30.0              # a ronda espera: aqui se testa a rendição, não a sorte
		player.crouching = true
		player.global_position = o.position() + o.npc.global_transform.basis.z * 1.5 + Vector3(0, 0.05, 0)
		await _seconds(0.12)
		_check(f.npc_prompt(o.npc) == "Render em silêncio", "%s pode ser rendido pelas costas ('%s', fase %d)" % [o.key, f.npc_prompt(o.npc), f.phase])
		f.npc_interacted(o.npc, player)
		await _until(func() -> bool: return o.state == Opponent.State.CUFFED, 6.0)
		_check(o.state == Opponent.State.CUFFED, "%s é algemado" % o.key)
	await _until(func() -> bool: return _objective() != "operacao", 20.0)
	_check(GameState.get_flag("patio_como") == "silencio", "a história lembra do silêncio (%s)" % GameState.get_flag("patio_como"))
	_check(_objective() == "recolher", "a missão segue (%s)" % _objective())
	_check(_npc("npc_pacheco").busy_by == null, "Pacheco fica livre")
	await _until(func() -> bool: return _npc("npc_pacheco").global_position.distance_to(_in_yard(1.6, -12.4)) < 1.0, 45.0)
	_check(_npc("npc_pacheco").global_position.distance_to(_in_yard(1.6, -12.4)) < 1.0, "e vai até o escritório (%s)" % _uv(_npc("npc_pacheco").global_position))


## Rápido, pelo portão: a tensão já começa alta e o robô resolve no tiro.
func _rushed() -> void:
	var f := await _into("frente")
	if f == null:
		return
	_check(f.allies.size() == 1, "Pacheco entra junto")
	_put(_in_yard(-8, 21), 0.0)
	await _until(func() -> bool: return f.phase != Confrontation.Phase.SNEAK, 4.0)
	_check(f.tension >= 0.6, "quem entra correndo encontra gente nervosa (%.2f)" % f.tension)
	f.open_fire(false)
	var bot := FightBot.new(f, 11)
	var t := 0.0
	while is_instance_valid(f) and f.phase != Confrontation.Phase.OVER and player.health > 0.0 and t < 240.0:
		bot.tick(get_physics_process_delta_time())
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	bot.stop()
	print("    tiroteio: %.0f s, atingido %d vezes, coberturas %d, vida %.0f, fim '%s'" % [t, bot.hits_taken, bot.covers, player.health, GameState.get_flag("patio_como")])
	if player.health > 0.0:
		_check(GameState.get_flag("patio_como") in ["rendicao", "feridos", "grave", "fugiram"], "o fim fica anotado")
		_check(_objective() == "recolher", "a missão segue (%s)" % _objective())
		await _seconds(1.0)
		_check(_npc("npc_jo").visible, "Jô continua lá")
	else:
		await _seconds(4.0)
		_check(_objective() == "esquina", "quem cai volta à esquina")


## Ventura cai de vez: Pacheco o tira de lá, e dá para tentar de novo.
func _falls() -> void:
	var f := await _into("frente")
	if f == null:
		return
	_put(_in_yard(-8, 20), 0.0)
	await _until(func() -> bool: return f.phase != Confrontation.Phase.SNEAK, 4.0)
	f.open_fire(false)
	await _seconds(1.0)
	player.damage(500.0, "tiro")
	await _seconds(0.5)
	_check(player.downed, "na primeira vez, o parceiro o levanta")
	await _until(func() -> bool: return not player.downed, 20.0)
	_check(not player.downed and is_instance_valid(f) and f.phase == Confrontation.Phase.SHOOTOUT, "e o tiroteio continua")
	player.damage(500.0, "tiro")
	await _seconds(4.0)
	_check(_objective() == "esquina", "na segunda, volta à esquina (%s)" % _objective())
	_check(_flag("patio_caiu"), "a história lembra da queda")
	_check(player.health >= Player.MAX_HEALTH and player.control_enabled, "Ventura está de pé (%.0f)" % player.health)
	_check(player.global_position.distance_to(Vector3(-477.6, 0, -484.9)) < 3.0, "na esquina (%s)" % player.global_position)
	_check(police.is_idle(), "e o confronto foi desfeito")
	_check(_npc("npc_pacheco").busy_by == null and _npc("npc_pacheco").global_position.distance_to(player.global_position) < 4.0, "Pacheco está ao lado")
	_check(_npc("npc_jo").global_position.distance_to(Vector3(-532, 0, -524.6)) < 1.5, "Jô voltou à bancada")
	await _talk("npc_pacheco", "dlg_m01_esquina", {"ef": 1})
	var again := await _operation_ready()
	_check(again != null and again != f and again.foes.size() == 4 and again.phase == Confrontation.Phase.SNEAK, "a operação recomeça do zero")
	_check(_operation().plan.has("aviso") and GameState.get_flag("plano") == "cerco", "com o plano novo")


## Quem se afasta antes de ser notado desiste e volta a combinar com Pacheco; depois do alarme, eles somem.
func _walks_away() -> void:
	var f := await _into("silencio")
	if f == null:
		return
	_put(Vector3(-340, 0.2, -478))
	await _seconds(1.0)
	_check(_objective() == "esquina", "afastar-se devolve à conversa (%s)" % _objective())
	_check(not _flag("patio_caiu"), "sem contar como queda")
	_check(player.global_position.distance_to(Vector3(-340, 0, -478)) < 3.0, "sem mudar Ventura de lugar")
	_check(police.is_idle(), "sem confronto pendente")


## Um jogo salvo no meio da operação recomeça da esquina, com o cenário montado.
func _saved() -> void:
	var f := await _into("cerco", {"sabe_bira": true})
	if f == null:
		return
	_put(_in_yard(-8, 30), 0.0)
	await _seconds(0.5)
	_check(SaveSystem.save_game(), "salva no meio da operação")
	session.end_session()
	await _seconds(0.5)
	_check(session.continue_game(), "continua")
	police.calls.enabled = false
	await _seconds(0.8)
	_check(_objective() == "esquina", "volta à esquina (%s)" % _objective())
	_check(GameState.get_flag("plano") == "cerco" and _flag("sabe_bira"), "com as escolhas feitas")
	_check(session.entities.door("portao_patio").is_open, "o portão está aberto")
	_check(_npc("npc_jo").visible and session.entities.vehicle("viatura_boa_mare").visible, "o cenário está montado")
	_check(player.control_enabled, "com o controle na mão")
	await _talk("npc_pacheco", "dlg_m01_esquina")
	var again := await _operation_ready()
	_check(again != null and again.phase == Confrontation.Phase.SNEAK, "e a operação recomeça")


## Rejogar o capítulo parte do estado de antes dele, sem o que foi decidido depois.
func _replayed() -> void:
	SaveSystem.delete_save(SaveSystem.CAMPAIGN)
	GameState.reset()
	GameState.set_flag("desfecho", "liberado")
	GameState.add_evidence("ev_mochila")
	MissionManager.reset()
	MissionManager.completed_missions.assign(["m00_primeiro_plantao"])
	GameState.keep_milestone("m00_primeiro_plantao")
	GameState.set_flag("carimbo", "guardado")
	GameState.add_evidence("ev_papel_carimbo")
	MissionManager.completed_missions.append(MISSION)
	GameState.keep_milestone(MISSION)
	SaveSystem.current_slot = SaveSystem.CAMPAIGN
	_check(SaveSystem.save_game(), "salva a campanha")
	_check(Campaign.is_unlocked(Campaign.chapter_of(MISSION)), "o Capítulo 1 está liberado")
	await _open()
	_check(GameState.get_flag("desfecho") == "liberado", "o desfecho do Prólogo vale")
	_check(not _flag("carimbo") and not GameState.has_evidence("ev_papel_carimbo") and GameState.has_evidence("ev_mochila"), "o que veio depois, não")
	_check(not (session.entities.evidence["ev_papel_carimbo"] as EvidencePickup).collected, "as provas do pátio voltam para o lugar")
	await _talk("npc_duarte", "dlg_m01_duarte", {"l1": 1, "m6": 2})
	_check(GameState.get_flag("contou_major") == false, "a conversa segue o caminho de quem soltou Diego")


## Quem segue na rua depois do Prólogo vê no mapa que a Major espera; chegando à base, o capítulo começa.
func _offered() -> void:
	await _open({"desfecho": "liberado"})
	MissionManager.reset()
	player.teleport(Vector3(-178, 0.2, 20), 0.0)
	await _seconds(5.0)
	_check(not WorldRegistry.markers.has(StoryOffer.MARKER), "o aviso não vem em cima do fim da missão")
	await _until(func() -> bool: return WorldRegistry.markers.has(StoryOffer.MARKER), 12.0)
	_check(WorldRegistry.markers.has(StoryOffer.MARKER), "depois de um tempo, o próximo capítulo aparece no mapa")
	_check(police.is_idle() and player.control_enabled, "e a rua continua livre")
	police.gunplay.weapon().loaded = 1
	player.teleport(WorldRegistry.get_target_position("base_patio") + Vector3(4, 0.1, 4), 0.0)
	await _skip("cin_m01_intro")
	_check(_objective() == "briefing", "chegar à base começa o capítulo (%s)" % _objective())
	_check(not WorldRegistry.markers.has(StoryOffer.MARKER), "e o marcador some")
	_check(GameState.get_flag("desfecho") == "liberado", "com as escolhas que o jogador tinha feito")
	_check(police.gunplay.weapon().is_full(), "e com o equipamento completo")
	for why: String in ["capítulo já feito", "plantão livre"]:
		MissionManager.reset()
		GameState.set_flag("cap1_parte1", why == "capítulo já feito")
		SaveSystem.current_slot = SaveSystem.SHIFT if why == "plantão livre" else SaveSystem.CAMPAIGN
		await _seconds(12.5)
		_check(not WorldRegistry.markers.has(StoryOffer.MARKER), "sem convite: %s" % why)
	SaveSystem.current_slot = SaveSystem.CAMPAIGN
