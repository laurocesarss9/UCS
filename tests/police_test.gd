extends "res://tests/game_test.gd"
## Teste do trabalho policial (src/police):
##   1. ficha e reação: temperamento e pendência saem só da semente (trocar roupa, cor da pele ou
##      bairro não muda nada), a pendência é rara, e toda fala fica sem marcador sobrando;
##   2. abordagem com educação: a pessoa para, conversa, mostra o documento e é liberada;
##   3. revista sem motivo custa reputação; objeto irregular pode ser apreendido;
##   4. algemas → custódia → a viatura chega → entrega ao policial de apoio (com e sem motivo);
##   5. quem está sentado levanta; quem atende no balcão não é revistado; soltar no caminho;
##      quem resiste à algema é contido no ritmo certo ou se solta e corre (Struggle);
##   6. teletransporte e fim de partida desfazem tudo sem deixar ninguém preso;
##   7. folha de serviço e memória de quem foi abordado vão e voltam do salvamento;
##   8. a viatura para na rua mais perto a pé, sempre em pista de verdade; no morro, o policial sobe.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/police_test.tscn
## (--fixed-fps 60: o tempo do jogo corre tão rápido quanto a máquina aguentar)
## Sai com código 0 se tudo estiver certo e 1 se houver falha.

const WEST_END := Vector3(-620, 0, 225)      # ponta do calçadão: a avenida ali nasce na beira do mapa


func _ready() -> void:
	tag = "policia"
	_test_profiles()
	_test_reactions()
	_test_texts()
	if not await _start_shift():
		return
	session.entities.vehicle(GameSession.SHIFT_CAR).set_present(false)       # a pé: quem leva os detidos é o apoio
	_check(police.active and MissionManager.active_id == "", "plantão livre sem missão ativa")
	_check(session.crowd.people_near(player.global_position, 40.0).size() > 4, "gente na rua no começo do plantão")
	await _test_polite()
	await _test_search()
	await _test_seizure()
	await _test_custody()
	await _test_release_on_the_way()
	await _test_seated_and_counter()
	await _test_struggle_odds()
	await _test_struggle_held()
	await _test_struggle_lost()
	await _test_cancel()
	_test_save()
	_test_stops()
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
	var ext := {"motivo": "camisa vermelha", "motivo_conducao": "Há um mandado", "rua": "Rua A", "periodo": "Bom dia", "periodo_min": "bom dia",
		"na_rua": "na Rua A", "Na_rua": "Na Rua A", "rumo": "praia", "destino": "Distrital", "Descricao": "Um homem de camisa azul", "valor": Util.money(150)}
	ext.merge(CarFile.make("sedan", 0, 0, "princesa", null).words("lanterna queimada"))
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
	if not await _support_here(police.custody):
		police.reset()
		return
	var s := police.custody.support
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
	await _until(func() -> bool: return n.ride != null, 15.0)
	_check(n.ride != null and n.ride == s.vehicle, "a pessoa entrou na viatura")
	var sid := s.get_instance_id()
	var who := n.person_seed
	await _until(func() -> bool: return not is_instance_id_valid(sid), 40.0)
	_check(not is_instance_id_valid(sid) and _is_gone(n, who), "a viatura foi embora, com ela dentro")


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
	await _choose("soltar")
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
func _test_struggle_odds() -> void:
	# resistir depende do temperamento e do motivo, e quem já se soltou uma vez não tenta de novo
	var just := 0.0
	var abuse := 0.0
	var differ := 0
	for i in 400:
		var s := hash([i, "resiste"])
		var p := PersonFile.passerby(s, Appearance.DEFAULT, "princesa")
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		var q := PersonFile.passerby(s, Appearance.random(rng, "sabia"), "sabia")
		just += Struggle.chance(p, true) / 400.0
		abuse += Struggle.chance(p, false) / 400.0
		if not is_equal_approx(Struggle.chance(p, true), Struggle.chance(q, true)):
			differ += 1
	_check(just > 0.05 and just < 0.3 and abuse > just + 0.15, "resistência: %.2f com motivo, %.2f sem motivo" % [just, abuse])
	_check(differ == 0, "aparência ou bairro mudaram a chance de resistir em %d casos" % differ)
	var f := PersonFile.passerby(7, Appearance.DEFAULT, "princesa")
	f.broke_free = true
	_check(Struggle.chance(f, false) == 0.0, "quem já se soltou não resiste de novo")


## Leva uma pessoa com mandado até a hora da algema, resistindo.
func _begin_struggle() -> NPC:
	Struggle.forced = 1
	var n := await _someone("mandado")
	await _stop(n)
	await _choose("documento")
	await _advance_to_choice()
	await _choose("conduzir")
	for i in 60:
		if police.struggle != null:
			break
		DialogueManager.advance()
		await _seconds(0.1)
	Struggle.forced = 0
	_check(police.struggle != null, "a pessoa resiste à algema")
	return n


func _test_struggle_held() -> void:
	var n := await _begin_struggle()
	var s := police.struggle
	if s == null:
		return
	_check(n.rig.pose == "resist", "pose de quem resiste (%s)" % n.rig.pose)
	await _seconds(3.4)
	_check(police.struggle == s and DialogueManager.is_active(), "a cena espera a disputa acabar")
	var w := s.width
	var v := s.speed
	s.calm()
	_check(s.width > w and s.speed < v, "falar com calma alarga a faixa e desacelera")
	w = s.width
	s.calm()
	_check(s.width == w, "falar tem intervalo")
	var got := [0, 0]
	s.touched.connect(func(hit: bool) -> void: got[0 if hit else 1] += 1)
	for i in 900:
		if police.struggle == null:
			break
		if s.in_zone():
			s.attempt()
		await get_tree().process_frame
	_check(police.struggle == null and got == [Struggle.NEED, 0], "contida com %d acertos e %d erros" % got)
	await _until(func() -> bool: return police.custody != null, 6.0)
	_check(police.custody != null and n.rig.pose == "cuffed", "a algema fecha e a custódia começa (%s)" % n.rig.pose)
	police.reset()
	await _seconds(0.5)


func _test_struggle_lost() -> void:
	var n := await _begin_struggle()
	var s := police.struggle
	if s == null:
		return
	for i in 900:
		if police.struggle == null:
			break
		if not s.in_zone() and s.flash <= 0.0:
			s.attempt()
		await get_tree().process_frame
	_check(police.struggle == null and n.person.broke_free, "dois trancos: a pessoa se solta")
	_check(player._stagger > 0.5, "Ventura perde o equilíbrio por um instante")
	await _seconds(0.3)
	_check(not DialogueManager.is_active() and player.control_enabled, "o jogador volta ao controle")
	_check(police.pursuit != null and police.custody == null, "e começa a perseguição")
	if police.pursuit == null:
		police.reset()
		return
	# alcançada: conta o que houve e o motivo da prisão continua valendo
	_near(n)
	police.pursuit._catch("segurada")
	await _until(func() -> bool: return police.encounter != null, 5.0)
	var e := police.encounter
	_check(e != null, "alcançada, a abordagem recomeça")
	if e != null:
		if e.phase == Encounter.Phase.HELD:
			e.talk()
		await _advance_to_choice(12.0)
		_check(e.has_ground(), "o mandado continua valendo")
		await _choose("conduzir")
		await _advance_to_end(12.0)
		await _seconds(0.3)
		_check(police.custody != null and police.custody.justified, "e desta vez vai sem resistir")
	police.reset()
	await _seconds(0.5)


func _test_cancel() -> void:
	var n := await _someone("nada")
	await _stop(n)
	player.teleport(player.global_position + Vector3(0.5, 0, 0), player.rotation.y)
	await _seconds(0.3)
	_check(police.is_idle() and n.busy_by == null and not DialogueManager.is_active(), "teletransporte desfaz a abordagem")
	_check(player.control_enabled and not ui.dialogue_box.is_open(), "conversa interrompida devolve o controle e fecha a caixa")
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
# 8. onde a viatura para -----------------------------------------------------------------------------
func _test_stops() -> void:
	var g := world.layout.ped
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var far := 0
	var off := 0
	var beach := 0
	var on_beach := 0
	var hill := 0
	# quem escolhe é a posição de cada lugar, não a ordem dele: loja nova do outro lado da cidade não troca a amostra
	var places := range(g.node_count()).map(func(i: int) -> Vector3: return g.position(i))
	places.sort_custom(func(a: Vector3, b: Vector3) -> bool: return hash(a) < hash(b))
	places = places.slice(0, 500) + [WEST_END]
	var n := places.size()
	var cam := get_viewport().get_camera_3d()
	var before := cam.global_transform
	for p: Vector3 in places:
		# como no jogo: a câmera está ao lado de quem chamou, olhando para qualquer lado
		cam.global_transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p + Vector3(0, 2.2, 0))
		var u := SupportUnit.new()
		u.request(world.layout, police.crowd, p)
		if not world.layout.is_road(u.stop_point):                 # a rampa do elevado também é rua
			off += 1
		var path := u._on_foot(p, u.meeting_point())
		var walk := p.distance_to(path[0]) + PedGraph.length_of(path)
		u.fetch_if_far(p)
		if world.district_at(p) == "sabia":
			hill += 1 if u.attend != null else 0
		elif walk > _to_nearest_road(p) * 1.5 + 45.0 and not _is_cut_off(p) and walk > _to_nearest_road(p, true) * 1.5 + 45.0:
			far += 1          # deu a volta no quarteirão com uma rua ali do lado
			print("    a %.0f m a pé: de %s até %s" % [walk, p.round(), u.stop_point.round()])
		if absf(p.z - 225.0) < 4.0 and absf(p.x) < 500.0:
			beach += 1
			on_beach += 1 if u.street == String(world.layout.coast.avenue_name) else 0
		u.free()
	cam.global_transform = before
	_check(off == 0, "a viatura parou fora da pista em %d de %d lugares" % [off, n])
	_check(far == 0, "a viatura parou do outro lado do quarteirão em %d de %d lugares do asfalto" % [far, n])
	_check(beach > 5 and on_beach == beach, "no calçadão, a viatura vem pela avenida (%d de %d)" % [on_beach, beach])
	_check(hill > 20, "no morro, o policial sobe para buscar (%d lugares)" % hill)


## Está numa rua a que não se chega de carro (começa no pé do morro, com a mão para fora)?
func _is_cut_off(p: Vector3) -> bool:
	var best: RoadNetwork.Lane = null
	var gap := INF
	for l in world.layout.streets.lanes:
		var d := p.distance_to(l.at(RoadNetwork.project(l, p)))
		if l.junction == null and d < gap:
			gap = d
			best = l
	return not best.open and not best.blind


## Até a rua mais perto em que se pode parar. `way_in`: e a que a viatura chega (na beira do mapa, a faixa que vem de
## fora não serve: não há de onde sair).
func _to_nearest_road(p: Vector3, way_in: bool = false) -> float:
	var best := INF
	var way := world.layout.way_at(p)
	for l in world.layout.streets.lanes_near(p, 200.0, true):
		if l.road.has("way") and l.road.way != way or l.length < 20.0:      # o túnel ou o viaduto que passa por ali, ou
			continue                                                       # um trecho curto demais para parar
		if way_in and not ServiceTrip.has_way_in(world.layout.streets, l, RoadNetwork.project(l, p)):
			continue
		var d := p.distance_to(l.at(RoadNetwork.project(l, p)))
		best = minf(best, maxf(d - RoadNetwork.width_of(l.road) * 0.5, 0.0))
	return best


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
