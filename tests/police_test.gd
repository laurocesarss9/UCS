extends Node
## Teste do trabalho policial (src/police):
##   1. ficha e reação: temperamento e pendência saem só da semente (trocar roupa, cor da pele ou
##      bairro não muda nada), a pendência é rara, e toda fala fica sem marcador sobrando;
##   2. abordagem com educação: a pessoa para, conversa, mostra o documento e é liberada;
##   3. revista sem motivo custa reputação; objeto irregular pode ser apreendido;
##   4. algemas → custódia → a viatura chega → entrega ao policial de apoio (com e sem motivo);
##   5. quem está sentado levanta; quem atende no balcão não é revistado; soltar no caminho;
##   6. teletransporte e fim de partida desfazem tudo sem deixar ninguém preso;
##   7. folha de serviço e memória de quem foi abordado vão e voltam do salvamento.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/police_test.tscn
## (--fixed-fps 60: o tempo do jogo corre tão rápido quanto a máquina aguentar)
## Sai com código 0 se tudo estiver certo e 1 se houver falha.

var failures: PackedStringArray = []
var checks := 0
var ui: UIRoot
var world: World
var session: GameSession
var police: PoliceDirector
var player: Player


func _ready() -> void:
	SaveSystem.save_dir = "user://teste_policia"
	SaveSystem.delete_save(SaveSystem.SHIFT)
	_test_profiles()
	_test_reactions()
	_test_texts()
	ui = UIRoot.new()
	add_child(ui)
	world = World.new()
	add_child(world)
	if not await world.build_async():
		_fail("o mundo não montou")
		_finish()
		return
	session = GameSession.new()
	add_child(session)
	session.setup(world, ui)
	police = session.police
	player = session.player
	session.new_shift()
	world.time_of_day.paused = true
	await _seconds(2.5)
	_check(police.active and MissionManager.active_id == "", "plantão livre sem missão ativa")
	_check(session.crowd.people_near(player.global_position, 40.0).size() > 4, "gente na rua no começo do plantão")
	await _test_polite()
	await _test_search()
	await _test_seizure()
	await _test_custody()
	await _test_release_on_the_way()
	await _test_seated_and_counter()
	await _test_cancel()
	_test_save()
	_finish()


# 1. ficha, reação e textos -------------------------------------------------------------------------
func _test_profiles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var with_issue := 0
	var n := 4000
	var changed := 0
	for i in n:
		var s := hash([i, "ficha"])
		var a := Appearance.random(rng, "princesa")
		var f := PersonFile.passerby(s, a, "princesa")
		if not f.issue.is_empty():
			with_issue += 1
		if f.age < 19:
			_fail("pessoa menor de idade na abordagem")
		if i < 600:
			var b := Appearance.random(rng, "sabia")
			var g := PersonFile.passerby(s, b, "sabia")
			if g.calm != f.calm or g.fear != f.fear or g.pride != f.pride or g.issue != f.issue:
				changed += 1
	var rate := float(with_issue) / n
	_check(rate > 0.03 and rate < 0.06, "pendências em %.1f%% das pessoas" % (rate * 100.0))
	_check(changed == 0, "roupa, pele ou bairro mudaram a ficha em %d casos" % changed)


func _test_reactions() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var f := PersonFile.passerby(1234, Appearance.random(rng, "praia"), "praia")
	var g := PersonFile.passerby(1234, Appearance.random(rng, "sabia"), "sabia")
	var ctx := {"distancia": 5.0, "reputacao": 10, "fuga": true}
	_check(PoliceReaction.weights(f, ctx) == PoliceReaction.weights(g, ctx), "a reação mudou com a aparência ou o bairro")
	var counts := {}
	var low := {}
	for i in 3000:
		var p := PersonFile.passerby(hash([i, "r"]), Appearance.DEFAULT, "centro")
		var r := PoliceReaction.decide(p, {"distancia": 5.0, "reputacao": 40}, rng.randf())
		counts[r] = int(counts.get(r, 0)) + 1
		r = PoliceReaction.decide(p, {"distancia": 5.0, "reputacao": -60, "firme": true}, rng.randf())
		low[r] = int(low.get(r, 0)) + 1
	_check(int(counts.get("coopera", 0)) > 1500, "boa reputação: %s" % str(counts))
	_check(int(low.get("coopera", 0)) < int(counts.get("coopera", 0)), "má reputação deveria reduzir a cooperação: %s" % str(low))
	_check(not counts.has("foge"), "ninguém foge se a fuga não está liberada")


func _test_texts() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var people: Array[PersonFile] = []
	for i in 40:
		people.append(PersonFile.passerby(hash([i, "t"]), Appearance.random(rng, "princesa"), "princesa"))
	var ext := {"motivo": "camisa vermelha", "motivo_conducao": "Há um mandado", "rua": "Rua A", "periodo": "Bom dia", "periodo_min": "bom dia"}
	var lines: Array[String] = []
	_collect(PoliceText.data(), lines)
	var bad := 0
	for l in lines:
		for p in people:
			var t := p.format(l, ext)
			if t.contains("{") or t.contains("}") or t.contains("  ") or t.strip_edges() != t:
				bad += 1
				if bad < 5:
					print("  texto com sobra: ", t)
		if l.length() > 240:
			_fail("fala com mais de 240 caracteres: %s" % l.left(50))
	_check(lines.size() > 120, "só %d falas" % lines.size())
	_check(bad == 0, "%d falas com marcador sobrando" % bad)


func _collect(v: Variant, out: Array[String]) -> void:
	if v is Dictionary:
		for k: String in v:
			if k != "_doc":
				_collect(v[k], out)
	elif v is Array:
		for x: Variant in v:
			_collect(x, out)
	elif v is String:
		out.append(v)


# 2. conversa -----------------------------------------------------------------------------------------
func _test_polite() -> void:
	var n := await _someone()
	var rep := int(GameState.reputation.comunidade)
	var e := police.start_encounter(n)
	e.forced_reaction = "coopera"
	_check(e != null and n.busy_by == e, "a abordagem assumiu a pessoa")
	await _until(func() -> bool: return e.phase == Encounter.Phase.HELD, 3.0)
	_check(e.phase == Encounter.Phase.HELD, "a pessoa não parou")
	_near(n)
	await _seconds(0.4)
	_check(n._prompt().begins_with("Falar com"), "sem aviso para falar com a pessoa parada: '%s'" % n._prompt())
	n._on_interacted(player)
	_check(DialogueManager.active_id == "abordagem", "a conversa não abriu")
	await _advance_to_choice()
	await _choose("vir")
	await _advance_to_choice()
	await _choose("documento")
	_check(n.person.name_known, "depois do documento o nome é conhecido")
	await _advance_to_choice()
	if e.found:
		await _choose("vista_grossa")
	else:
		await _choose("liberar")
		await _advance_to_choice()
		await _choose("liberar_gentil")
	await _advance_to_end()
	await _seconds(0.3)
	_check(police.encounter == null and n.busy_by == null, "a pessoa foi liberada")
	_check(police.last_outcome in ["conversa_gentil", "pendencia_ignorada"], "desfecho: %s" % police.last_outcome)
	_check(int(GameState.reputation.comunidade) >= rep, "conversa educada não custa reputação")
	_check(GameState.service_total("abordagens") == 1, "folha de serviço contou a abordagem")
	_check((GameState.service.registros as Array).size() == 1, "folha de serviço registrou a abordagem")


# 3. revista ------------------------------------------------------------------------------------------
func _test_search() -> void:
	var n := await _someone("nada")
	var rep := int(GameState.reputation.comunidade)
	var e := await _stop(n)
	await _choose("revistar")
	await _advance_to_choice(12.0)
	_check(e.searched and n.rig.pose == "idle", "revista terminou com a pessoa em pose normal: %s" % n.rig.pose)
	_check(player.global_position.distance_to(n.global_position) < 1.1, "Ventura não chegou perto para a revista (%.2f m)" % player.global_position.distance_to(n.global_position))
	await _choose("liberar")
	await _advance_to_choice()
	await _choose("liberar_seco")
	await _advance_to_end()
	await _seconds(0.3)
	_check(police.last_outcome == "revista_seca", "desfecho da revista: %s" % police.last_outcome)
	_check(int(GameState.reputation.comunidade) <= rep - 3, "revista sem motivo custa reputação")
	_check(player.rig.pose == "idle", "pose do Ventura depois da revista: %s" % player.rig.pose)


func _test_seizure() -> void:
	var n := await _someone("objeto")
	var rep := int(GameState.reputation.comunidade)
	var e := await _stop(n)
	await _choose("revistar")
	await _advance_to_choice(12.0)
	_check(e.found, "o objeto apareceu na revista")
	await _choose("apreender")
	await _advance_to_end()
	await _seconds(0.3)
	_check(police.last_outcome == "apreensao", "desfecho: %s" % police.last_outcome)
	_check(int(GameState.reputation.comunidade) == rep + 3, "apreensão com orientação melhora a relação")
	_check(GameState.service_total("apreensoes") == 1, "apreensão na folha de serviço")


# 4. custódia ------------------------------------------------------------------------------------------
func _test_custody() -> void:
	# com mandado: condução com motivo
	var n := await _someone("mandado")
	await _stop(n)
	await _choose("documento")
	await _advance_to_choice()
	await _choose("conduzir")
	await _advance_to_end(12.0)
	await _seconds(0.3)
	_check(police.custody != null and n.rig.pose == "cuffed", "custódia depois das algemas")
	if police.custody == null:
		return
	_check(police.custody.justified, "mandado dá motivo para conduzir")
	_check(player.speed_cap < 3.0, "escoltando alguém não dá para correr")
	_check(not session.crowd.people_near(n.global_position, 5.0).has(n), "quem está sob custódia sai da multidão")
	await _until(func() -> bool: return police.custody.support != null and police.custody.support.is_ready(), 40.0)
	var s := police.custody.support
	_check(s != null and s.is_ready(), "a viatura não chegou")
	if s == null or not s.is_ready():
		police.reset()
		return
	_check(not world.layout.road_at(s.stop_point.x, s.stop_point.z).is_empty(), "a viatura parou fora da rua")
	await _walk_player(s.meeting_point() + Vector3(1.2, 0, 0.6), 60.0)
	_check(n.global_position.distance_to(player.global_position) < 3.5, "a pessoa conduzida acompanhou Ventura (%.1f m)" % n.global_position.distance_to(player.global_position))
	await _until(func() -> bool: return s.npc_prompt(s.officer) != "", 12.0)
	_check(s.npc_prompt(s.officer).begins_with("Entregar"), "aviso de entrega: '%s'" % s.npc_prompt(s.officer))
	s.npc_interacted(s.officer, player)
	_check(DialogueManager.active_id == "entrega", "conversa de entrega")
	await _advance_to_end()
	await _seconds(0.3)
	_check(police.custody == null and police.last_outcome == "conducao_justa", "entrega: %s" % police.last_outcome)
	_check(player.speed_cap == INF, "Ventura voltou a correr")
	await _until(func() -> bool: return not n.visible, 15.0)
	_check(not n.visible, "a pessoa entrou na viatura")
	var sid := s.get_instance_id()
	await _until(func() -> bool: return not is_instance_id_valid(sid), 40.0)
	_check(not is_instance_id_valid(sid), "a viatura foi embora")


func _test_release_on_the_way() -> void:
	# sem motivo: soltar no caminho
	var n := await _someone("nada")
	var rep := int(GameState.reputation.comunidade)
	await _stop(n)
	await _choose("conduzir")
	await _advance_to_end(12.0)
	await _seconds(0.3)
	_check(police.custody != null and not police.custody.justified, "condução sem motivo")
	n._on_interacted(player)
	await _advance_to_choice()
	DialogueManager.choose(1)
	await _advance_to_end()
	await _seconds(0.3)
	_check(police.custody == null and police.last_outcome == "soltura", "soltura: %s" % police.last_outcome)
	_check(n.visible and n.busy_by == null and n.rig.pose != "cuffed", "a pessoa voltou a andar")
	_check(int(GameState.reputation.comunidade) <= rep - 4, "algemar sem motivo custa reputação")
	await _seconds(1.5)


# 5. sentado e balcão -----------------------------------------------------------------------------------
func _test_seated_and_counter() -> void:
	var n := await _someone("nada")
	n.stop_walking()
	n.set_pose("sit")
	var seat := n.global_position
	var e := await _stop(n)
	_check(n.is_seated(), "sentado, a pessoa conversa sentada")
	await _choose("revistar")
	await _advance_to_choice(12.0)
	_check(not n.is_seated(), "para a revista, a pessoa levanta")
	await _choose("liberar")
	await _advance_to_choice()
	await _choose("liberar_gentil")
	await _advance_to_end()
	await _until(func() -> bool: return n.is_seated(), 8.0)
	_check(n.is_seated() and n.global_position.distance_to(seat) < 0.4, "liberada, volta a sentar")
	n = await _someone("nada")
	police.person_for(n).behind_counter = true
	e = await _stop(n)
	var acts := _acts()
	_check(not acts.has("revistar") and not acts.has("conduzir") and acts.has("liberar"), "atrás do balcão só há conversa: %s" % str(acts))
	e.cancel()
	await _seconds(0.3)


# 6. interrupções -------------------------------------------------------------------------------------
func _test_cancel() -> void:
	var n := await _someone("nada")
	await _stop(n)
	player.teleport(player.global_position + Vector3(0.5, 0, 0), player.rotation.y)
	await _seconds(0.3)
	_check(police.is_idle() and n.busy_by == null and not DialogueManager.is_active(), "teletransporte desfaz a abordagem")
	n = await _someone("nada")
	await _stop(n)
	await _choose("conduzir")
	await _advance_to_end(12.0)
	await _until(func() -> bool: return police.custody != null and police.custody.support != null, 6.0)
	await _seconds(1.0)
	police.reset()
	await _seconds(0.3)
	_check(police.is_idle() and player.speed_cap == INF, "reset desfaz a custódia")
	_check(WorldRegistry.markers.is_empty(), "marcadores sobrando: %s" % str(WorldRegistry.markers.keys()))
	_check(police.witnesses.count == 0, "plateia liberada")
	var stuck := 0
	for m in session.crowd.people_near(player.global_position, 60.0):
		if m.busy_by != null or m.held or m.rig.has_prop("celular"):
			stuck += 1
	_check(stuck == 0, "%d pessoas ficaram presas" % stuck)


# 7. salvamento ----------------------------------------------------------------------------------------
func _test_save() -> void:
	GameState.remember_person(12, false)
	var before := GameState.service.duplicate(true)
	SaveSystem.save_game()
	_check(SaveSystem.has_save(SaveSystem.SHIFT) and not SaveSystem.has_save(SaveSystem.CAMPAIGN), "o plantão livre salva à parte da campanha")
	GameState.reset()
	_check(GameState.service_total("abordagens") == 0, "carreira nova começa zerada")
	GameState.from_dict(SaveSystem.read_save(SaveSystem.SHIFT).game_state)
	_check(GameState.service_total("abordagens") == int(before.contadores.abordagens), "folha de serviço voltou do salvamento")
	_check(int(GameState.person_memory(12).vezes) == 1 and GameState.person_memory(12).gentil == false, "memória de quem foi abordado")
	GameState.from_dict({"flags": {}, "xp": 40})
	_check(GameState.service_total("abordagens") == 0 and GameState.xp == 40, "salvamento antigo, sem folha de serviço, carrega")


# apoio ------------------------------------------------------------------------------------------------

## Alguém de passagem por perto, com a ficha pedida ("" qualquer, "nada", "objeto", "mandado").
func _someone(issue: String = "") -> NPC:
	for attempt in 40:
		for n in session.crowd.active:
			if n.busy_by == null and n.visible and n.spot_index < 0 and not n.is_seated() \
					and n.global_position.distance_to(player.global_position) < 60.0:
				if issue != "":
					for k in 5000:
						n.person_seed = hash([attempt, k, issue])
						n.person = null
						var got := String(police.person_for(n).issue.get("tipo", "nada"))
						if got == issue:
							break
				# longe da plateia da vez anterior, a dois passos do Ventura
				return n
		await _seconds(0.5)
	_fail("ninguém na rua para abordar")
	return null


func _near(n: NPC) -> void:
	var dir := player.global_position - n.global_position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.1 else Vector3(0, 0, 1)
	player.global_position = n.global_position + dir * 1.7 + Vector3(0, 0.05, 0)
	player.velocity = Vector3.ZERO


## Aborda, chega perto e abre a conversa, até as escolhas.
func _stop(n: NPC) -> Encounter:
	_near(n)
	await _seconds(0.2)
	var e := police.start_encounter(n)
	if e == null:
		_fail("a abordagem não começou")
		return null
	e.forced_reaction = "coopera"
	await _until(func() -> bool: return e.phase == Encounter.Phase.HELD, 4.0)
	_near(n)
	await _seconds(0.3)
	n._on_interacted(player)
	await _advance_to_choice()
	return e


func _acts() -> Array:
	var out: Array = []
	for c: Dictionary in DialogueManager.current_line.get("choices", []):
		out.append(String(c.get("act", "")))
	return out


func _choose(act: String) -> void:
	var i := _acts().find(act)
	if i < 0:
		_fail("escolha '%s' não está entre %s" % [act, str(_acts())])
		return
	DialogueManager.choose(i)
	await get_tree().physics_frame


func _advance_to_choice(limit: float = 6.0) -> void:
	await _advance(limit, func() -> bool: return DialogueManager.is_awaiting_choice())


func _advance_to_end(limit: float = 6.0) -> void:
	await _advance(limit, func() -> bool: return not DialogueManager.is_active())


func _advance(limit: float, done: Callable) -> void:
	var t := 0.0
	while t < limit:
		if done.call():
			return
		DialogueManager.advance()
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	_fail("a conversa não avançou em %.0f s (fala '%s')" % [limit, DialogueManager.active_id])


## Anda com o jogador em linha reta (sem colisão com muros: só para a custódia acompanhar).
func _walk_player(to: Vector3, limit: float) -> void:
	var t := 0.0
	while t < limit:
		var d := to - player.global_position
		d.y = 0.0
		if d.length() < 0.3:
			return
		var step := d.normalized() * minf(2.4 * get_physics_process_delta_time(), d.length())
		var p := player.global_position + step
		p.y = world.layout.surface_height(p.x, p.z)
		player.global_position = p
		await get_tree().physics_frame
		t += get_physics_process_delta_time()


func _until(cond: Callable, limit: float) -> void:
	var t := 0.0
	while t < limit and not cond.call():
		await get_tree().physics_frame
		t += get_physics_process_delta_time()


func _seconds(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout


func _check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		_fail(msg)


func _fail(msg: String) -> void:
	failures.append(msg)
	print("  FALHA: ", msg)


func _finish() -> void:
	print("[policia] %d verificações, %d falhas" % [checks, failures.size()])
	SaveSystem.delete_save(SaveSystem.SHIFT)
	get_tree().quit(0 if failures.is_empty() else 1)
