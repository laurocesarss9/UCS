extends "res://tests/game_test.gd"
## Teste da perseguição a pé (src/police/pursuit.gd, runner.gd, crowd_parter.gd): um robô corre atrás
## de quem foge, com os mesmos comandos do jogador, na Princesa, no Centro, na praia e no morro.
## Confere que a corrida acaba em tempo razoável, que quem foge não atravessa parede nem flutua, que
## a multidão abre caminho e volta à vida, e todos os finais: segurar, render, sumir, achar de novo.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/pursuit_test.tscn [-- _sabia _hide ...]
## ("vezes=N" repete, com pessoas e caminhos diferentes; "detalhes" conta a corrida passo a passo)

const CASES := ["_princesa", "_centro", "_praia", "_sabia", "_surrender", "_point_blank", "_hide", "_escape", "_warrant", "_theft", "_interrupted", "_curb", "_void"]
const PLACES := {
	"princesa": Vector3(-20, 0, 110), "centro": Vector3(-60, 0, -150), "praia": Vector3(60, 0, 205), "sabia": Vector3(238, 0, -20),
}

var _details := false


func _ready() -> void:
	tag = "perseguicao"
	var only: Array = []
	var times := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("vezes="):
			times = a.trim_prefix("vezes=").to_int()
		elif a == "detalhes":
			_details = true
		elif a.begins_with("_"):
			only.append(a)
	if not await _start_shift(17.0):
		return
	for k in times:
		for test: String in CASES:
			if not only.is_empty() and not only.has(test):
				continue
			var t0 := Time.get_ticks_msec()
			var f0 := Engine.get_physics_frames()
			await call(test)
			await _clean(test)
			print("· %s: %.1f s (%.0f s de jogo)" % [test, (Time.get_ticks_msec() - t0) / 1000.0, (Engine.get_physics_frames() - f0) / 60.0])
	_finish()


# ------------------------------------------------------------------ corridas

func _princesa() -> void:
	await _run_in("princesa")


func _centro() -> void:
	await _run_in("centro")


func _praia() -> void:
	await _run_in("praia")


func _sabia() -> void:
	await _run_in("sabia")


## Correndo entre um carro encostado e o meio-fio, Ventura sobe na calçada em vez de prender no canto.
func _curb() -> void:
	player.teleport(_ground(Vector3(-20, 0, 25)), 0.0)
	await _seconds(1.5)
	var space := player.get_world_3d().direct_space_state
	var z := INF
	for i in 160:
		var p := Vector3(-20, 0, 27.0 + i * 0.05)
		var y: Variant = WalkProbe.ground_y(space, p)
		if y != null and float(y) > 0.1:
			z = p.z
			break
	_check(is_finite(z), "há um meio-fio na rua do teste")
	if not is_finite(z):
		return
	var car := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.2, 1.42, 1.8)
	shape.shape = box
	car.add_child(shape)
	world.add_child(car)
	car.global_position = Vector3(-22.6, 0.71, z - 1.05)
	player.use_input_override = true
	var stuck := PackedStringArray()
	for deg in range(200, 272, 12):
		var from := Vector3(-20.19, 0.03, z - 0.27)
		player.input_override = Vector2.ZERO
		player.global_position = from
		player.velocity = Vector3.ZERO
		await _seconds(0.15)
		player.input_override = Vector2(sin(deg_to_rad(deg)), -cos(deg_to_rad(deg)))
		for k in 60:
			player.camera_rig.yaw = 0.0
			await get_tree().physics_frame
		if player.global_position.distance_to(from) < 1.0:
			stuck.append("%d°" % deg)
	player.input_override = Vector2.ZERO
	player.use_input_override = false
	car.queue_free()
	_check(stuck.is_empty(), "sai do canto entre o carro e o meio-fio em qualquer direção para a calçada (preso em %s)" % ", ".join(stuck))


## Uma fuga inteira num bairro: o robô alcança, conversa e libera.
func _run_in(id: String) -> void:
	var n := await _runner_at(PLACES[id])
	if n == null:
		return
	var caught := GameState.service_total("alcancados")
	var calm := _greetings()
	var p := await _flee(n)
	if p == null:
		return
	await get_tree().process_frame
	_check(_greetings() == 0, "%s: no meio da corrida, o jogo não oferece cumprimentar quem passa" % id)
	var runner := p.runner
	var r := await _chase(p, 110.0)
	print("  %s: %.0f s, %.0f m, %s, folga %.1f m, %d pessoas abriram caminho, fora do lugar %.1f%%" % [
		id, r.time, r.dist, r.outcome, r.gap, r.parted, r.bad * 100.0])
	_check(r.outcome == "alcancada", "%s: a corrida acaba com a pessoa alcançada (deu '%s' em %.0f s)" % [id, r.outcome, r.time])
	_check(r.time > 2.5 and r.time < 100.0, "%s: corrida de duração razoável (%.0f s)" % [id, r.time])
	_check(r.bad < 0.04, "%s: quem foge não atravessa parede (%.1f%% do tempo encostado em algo)" % [id, r.bad * 100.0])
	_check(r.float < 0.02, "%s: quem foge corre no chão (%.1f%% do tempo fora dele)" % [id, r.float * 100.0])
	_check(r.stuck < 1.5, "%s: quem foge não fica parado no meio da corrida (%.1f s)" % [id, r.stuck])
	if _details and r.dist < 4.0:
		print("      quase não correu: %s, cabe %s, caminho %d, saída %d, melhor %.0f, risco %.0f, encurralada %s, nó a %.1f m" % [str(n.global_position), n.fits_at(n.global_position),
			runner._path.size(), runner._from, runner._best_score, runner._best_danger, runner.cornered,
			world.layout.ped.position(world.layout.ped.nearest(n.global_position, 40.0)).distance_to(n.global_position)])
	if r.outcome != "alcancada":
		return
	_check(GameState.service_total("alcancados") == caught + 1, "%s: a folha de serviço conta quem foi alcançado" % id)
	await _after_capture(n, "liberar", "liberar_gentil", "fuga_conversa_gentil")
	if calm > 0:
		_check(_greetings() > 0, "%s: acabada a corrida, volta a oferecer" % id)


## Quantas pessoas por perto oferecem só um cumprimento.
func _greetings() -> int:
	return police.crowd.people_near(player.global_position, 80.0).filter(func(n: NPC) -> bool: return n._prompt() == "Cumprimentar").size()


## Depois de alcançar: a pessoa explica por que correu e é liberada; segue a pé dali mesmo.
func _after_capture(n: NPC, first: String, second: String, outcome: String) -> void:
	_effects_off("captura")
	var e := police.encounter
	_check(e != null and e.npc == n, "depois da corrida, a conversa é com quem correu")
	if e == null:
		return
	if e.phase == Encounter.Phase.HELD:
		_near(n)
		await _seconds(0.2)
		n._on_interacted(player)
	await _advance_to_choice(8.0)
	_check(player.control_enabled == false or DialogueManager.is_active(), "conversa aberta")
	_check(n.global_position.distance_to(player.global_position) < 3.0, "Ventura conversa de perto (%.1f m)" % n.global_position.distance_to(player.global_position))
	await _choose(first)
	if second != "":
		await _advance_to_choice()
		await _choose(second)
	await _advance_to_end(8.0)
	await _seconds(0.3)
	_check(police.last_outcome == outcome, "desfecho %s (veio %s)" % [outcome, police.last_outcome])
	_check(police.is_idle(), "nada pendente depois da conversa")
	_check(n.busy_by == null and not n.person.fled and n.person.reason.is_empty(), "a pessoa fica livre e sem ficha de fuga")
	var walked := 0.0
	var last := n.global_position
	var crosses := false                 # na beira da calçada, ela espera a vez de atravessar: isso também é seguir o caminho
	var i := 0
	while i < 10 or crosses and walked <= 1.0 and i < 160:
		crosses = crosses or n.is_waiting_to_cross()
		if _details:
			print("      solta: %s, Ventura a %.2f m, bloqueio %.2f, espera %.2f, velocidade %.1f, próximo ponto %s" % [str(n.global_position), n.global_position.distance_to(player.global_position),
				n._blocked, n._wait, n.current_speed(), str(n._path[n._path_i]) if not n._path.is_empty() else "-"])
		await _seconds(0.5)
		if i == 4 and walked < 0.6:
			_put(player.global_position + (player.global_position - n.global_position).normalized() * 3.0)     # pediu licença: Ventura sai da frente
		walked += n.global_position.distance_to(last)
		last = n.global_position
		i += 1
	_check(n.is_seated() or walked > 1.0, "a pessoa segue o caminho dela (andou %.1f m; morador %d, andando %s, parada %s, rota %s, velocidade %.1f)" % [
		walked, n.citizen_id, n.is_walking(), n.held, n.route_state(), n.current_speed()])


## Ordem de parar que funciona: a pessoa levanta as mãos e espera.
func _surrender() -> void:
	var n := await _runner_at(PLACES.princesa)
	if n == null:
		return
	var p := await _flee(n)
	if p == null:
		return
	p.forced_answer = 0
	_check(p.verb() in ["Mandar parar", "Segurar"], "de perto há um verbo para a ordem (%s)" % p.verb())
	# dá dianteira a quem foge e, correndo atrás, grita sempre que dá: a primeira vez não adianta, a segunda sim
	await _until(func() -> bool: return p.can_shout(), 3.0)
	var shouts := [0]
	var r := await _chase(p, 45.0, func() -> void:
		if not p.can_shout() or p.verb() != "Mandar parar":
			return
		police.give_order()
		shouts[0] += 1
		if shouts[0] == 1:
			_check(p.phase == Pursuit.Phase.RUN, "a primeira ordem não é atendida")
			_check(not p.can_shout(), "a ordem tem intervalo")
			p.forced_answer = 1)
	_check(shouts[0] == 2, "duas ordens bastam (%d)" % shouts[0])
	_check(r.outcome == "alcancada" and r.how == "rendeu", "a pessoa para quando ouve a ordem (%s/%s)" % [r.outcome, r.how])
	_check(police.encounter != null and police.encounter.phase == Encounter.Phase.HELD, "e espera Ventura chegar")
	_check(n.rig.pose == "hands_up", "com as mãos à vista (%s)" % n.rig.pose)
	await _after_capture(n, "liberar", "liberar_seco", "fuga_conversa_seca")


## Quem sai correndo do lado de Ventura (acabou de se soltar da algema) ganha uns passos, mesmo com o
## jogador já correndo e apertando o botão; depois é alcançado como qualquer um.
func _point_blank() -> void:
	var n := await _runner_at(PLACES.praia)
	if n == null:
		return
	var p := await _flee(n)
	if p == null:
		return
	p.forced_answer = 0
	police.crowd.clear_stage([n.global_position] as Array[Vector3], 6.0)      # sem ninguém em quem tropeçar na largada
	var back := (player.global_position - n.global_position) * Vector3(1, 0, 1)
	_put(n.global_position + back.normalized() * 0.75)
	player.stagger(Struggle.STAGGER)
	var bot := ChaseBot.new(player, n)
	while p.time < Pursuit.LEAP + 0.05 and p.phase == Pursuit.Phase.RUN:
		bot.tick(get_physics_process_delta_time())
		police.give_order()
		await get_tree().physics_frame
	bot.stop()
	_check(p.phase == Pursuit.Phase.RUN, "quem se solta não é segurado antes do primeiro passo (%s)" % ("corre" if p.phase == Pursuit.Phase.RUN else p.how))
	_check(p.distance() > Pursuit.GRAB, "e fica fora do alcance da mão (%.1f m)" % p.distance())
	var r := await _chase(p, 110.0)
	_check(r.outcome == "alcancada", "depois é alcançado como qualquer um (deu '%s')" % r.outcome)


## Some de vista, se mistura; quem viu aponta; chegando devagar por trás, Ventura segura.
func _hide() -> void:
	var n := await _runner_at(PLACES.princesa)
	if n == null:
		return
	var p := await _flee(n)
	if p == null:
		return
	await _until(func() -> bool: return p.phase != Pursuit.Phase.RUN, 40.0)
	_check(p.phase == Pursuit.Phase.SEARCH, "parado, Ventura perde a pessoa de vista")
	if p.phase != Pursuit.Phase.SEARCH:
		return
	await _seconds(6.0)
	_check(WorldRegistry.markers.has("fuga") and String(WorldRegistry.markers.fuga.kind) == "area", "o mapa mostra a área da busca")
	_check(n.current_speed() < 1.8 and p.runner.strolling, "quem fugiu passa a andar (%.1f m/s)" % n.current_speed())
	# pergunta a quem estava por perto
	var seen: NPC = null
	var before := 0.0
	GameState.reputation["comunidade"] = 100
	for q in police.crowd.people_near(n.global_position, 90.0):
		if q == n or q.is_busy() or q.scene != null or q.global_position.distance_to(n.global_position) < 22.0:
			continue
		p._saw[q.get_instance_id()] = false          # estava na calçada quando a corrida passou
		_put(q.global_position + Vector3(1.2, 0.0, 0.0))
		await _seconds(0.7)
		_check(q._prompt() == "Perguntar para onde foi", "quem viu passar pode ser perguntado (%s)" % q._prompt())
		seen = q
		before = p.search_time
		for i in 8:
			# mesmo com boa fama, alguém pode não querer se meter: tenta de novo com a mesma pessoa
			p._saw[q.get_instance_id()] = false
			q.scene = p
			q._on_interacted(player)
			if p.search_time < before - 0.5 or p.search_time == 0.0:
				break
		break
	_check(seen != null, "há alguém na rua para perguntar")
	if seen != null:
		_check(p.search_time < before, "a resposta dá mais tempo de busca")
	GameState.reputation["comunidade"] = 0
	# chega por trás, andando
	var back := n.global_transform.basis.z
	player.global_position = n.global_position + back * 2.0 + Vector3(0, 0.1, 0)
	player.velocity = Vector3.ZERO
	_look_at(n)
	await _seconds(0.3)
	if p.phase == Pursuit.Phase.SEARCH:
		_check(police.target == n, "a pessoa está na mira do olhar")
		_check(p.verb() == "Segurar", "de perto dá para segurar (%s)" % p.verb())
		police.give_order()
	await _until(func() -> bool: return police.pursuit == null, 6.0)
	if police.encounter == null and police.pursuit != null:
		await _chase(p, 60.0)
	_check(police.last_outcome == "alcancada", "segura quem estava no meio dos outros (%s)" % police.last_outcome)
	await _after_capture(n, "liberar", "liberar_gentil", "fuga_conversa_gentil")


## Ninguém acha: a busca acaba e fica registrado.
func _escape() -> void:
	var n := await _runner_at(PLACES.centro)
	if n == null:
		return
	var p := await _flee(n)
	if p == null:
		return
	await _until(func() -> bool: return p.phase == Pursuit.Phase.SEARCH, 40.0)
	p.search_time = Pursuit.SEARCH_TIME - 1.0
	var rep := int(GameState.reputation.corporacao)
	await _until(func() -> bool: return police.pursuit == null, 6.0)
	_check(police.pursuit == null and police.last_outcome == "escapou", "a busca acaba (%s)" % police.last_outcome)
	_check(int(GameState.reputation.corporacao) == rep - 1, "escapar pesa um pouco no Grupamento")
	_check(n.busy_by == null and not n.person.fled, "a pessoa volta a ser um pedestre")
	_effects_off("fuga")


## Quem tem mandado conta por que correu; conduzir é legítimo.
func _warrant() -> void:
	var n := await _runner_at(PLACES.princesa)
	if n == null:
		return
	police.person_for(n).issue = (PersonFile.data().pendencias as Array)[1]
	var p := await _flee(n)
	if p == null:
		return
	p.forced_answer = 1
	var r := await _chase(p, 40.0, func() -> void:
		if p.can_shout() and p.verb() == "Mandar parar":
			police.give_order())
	_check(r.outcome == "alcancada", "alcançada (%s)" % r.outcome)
	var e := police.encounter
	if e == null:
		return
	_near(n)
	await _seconds(0.2)
	n._on_interacted(player)
	await _advance_to_choice(8.0)
	_check(e.found and _acts() == ["conduzir", "vista_grossa"], "a pendência vem à tona e a decisão é do jogador (%s)" % str(_acts()))
	await _choose("vista_grossa")
	await _advance_to_end(8.0)
	await _seconds(0.3)
	_check(police.last_outcome == "pendencia_ignorada", "desfecho da vista grossa (%s)" % police.last_outcome)


## No furto, quem levou dispara quando vê Ventura correndo; alcançado, devolve.
func _theft() -> void:
	player.teleport(_ground(PLACES.princesa), 0.0)
	await _seconds(2.0)
	police.calls.enabled = false
	CallBook.forced = {}
	var ok := false
	for i in 5:
		if police.calls.offer("furto"):
			ok = true
			break
		await _seconds(0.2)
	_check(ok, "o furto é oferecido")
	if not ok:
		return
	police.calls.accept()
	var s := police.calls.scene as CallTheft
	player.teleport_keep(s.place) if player.has_method("teleport_keep") else _put(s.place + s.curb * 2.0)
	await _until(func() -> bool: return s.entered and s.has("vitima"), 5.0)
	s.interact("vitima")
	await _advance_to_choice(8.0)
	DialogueManager.choose(DialogueManager.current_line.choices.size() - 1)
	await _advance_to_end(8.0)
	await _until(func() -> bool: return s.has("suspeito"), 3.0)
	_check(s.has("suspeito"), "quem levou está na rua")
	if not s.has("suspeito"):
		return
	var n: NPC = s.people.suspeito
	(s.files.suspeito as PersonFile).fear = 1.0
	_put(n.global_position - Vector3(sin(n.rotation.y), 0, cos(n.rotation.y)) * -9.0)
	_look_at(n)
	await _seconds(0.2)
	var p := police.start_pursuit(n)
	_check(p != null, "a perseguição começa")
	if p == null:
		return
	await _seconds(0.5)
	_check(not WorldRegistry.markers.has("chamado"), "a marca da busca do chamado some durante a corrida")
	var r := await _chase(p, 110.0)
	_check(r.outcome == "alcancada", "quem levou é alcançado (%s em %.0f s)" % [r.outcome, r.time])
	var e := police.encounter
	if e == null:
		return
	if e.phase == Encounter.Phase.HELD:
		_near(n)
		await _seconds(0.2)
		n._on_interacted(player)
	await _advance_to_choice(8.0)
	_check(_acts().has("devolver") and _acts().has("conduzir"), "a conversa vai direto à decisão do furto (%s)" % str(_acts()))
	await _choose("devolver")
	await _advance_to_end(8.0)
	await _seconds(0.3)
	_check(s._result == "devolvido", "o objeto volta (%s)" % s._result)


## Teletransporte no meio da corrida: nada fica para trás.
func _interrupted() -> void:
	var n := await _runner_at(PLACES.princesa)
	if n == null:
		return
	var p := await _flee(n)
	if p == null:
		return
	await _chase(p, 3.0)
	player.teleport(_ground(PLACES.centro), 0.0)
	await _seconds(0.5)
	_check(police.is_idle(), "o teletransporte desfaz a perseguição")
	_check(n.busy_by == null and (n.person == null or not n.person.fled), "e solta a pessoa")
	_effects_off("interrupção")


# ------------------------------------------------------------------ comum

func _ground(p: Vector3) -> Vector3:
	var id := world.layout.ped.nearest(p, 80.0)
	var q := world.layout.ped.position(id) if id >= 0 else p
	q.y = world.layout.surface_height(q.x, q.z)
	return q


## Leva o jogador sem avisar ninguém (não desfaz o chamado).
func _put(p: Vector3) -> void:
	p.y = world.layout.surface_height(p.x, p.z) + 0.05
	player.global_position = p
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()


func _look_at(n: NPC) -> void:
	var d := n.global_position - player.global_position
	player.camera_rig.yaw = CityLayout.yaw_from_dir(d)
	player.camera_rig.pitch = -0.12


## Ventura no bairro e alguém da multidão (de pé, livre) a uns metros dele.
func _runner_at(at: Vector3) -> NPC:
	player.teleport(_ground(at), 0.0)
	await _seconds(2.4)
	var best: NPC = null
	for n in police.crowd.people_near(player.global_position, 40.0):
		if n.busy_by != null or n.scene != null or n.is_seated() or n.mode != NPC.Mode.AMBIENT:
			continue
		if police.person_for(n).behind_counter:
			continue
		if best == null or n.global_position.distance_to(player.global_position) < best.global_position.distance_to(player.global_position):
			best = n
	if best == null:
		_fail("ninguém na rua perto de %s" % at)
		return null
	best.person.issue = {}
	var g := world.layout.ped
	var id := g.nearest(best.global_position, 30.0)
	_check(id >= 0, "a pessoa está perto da rede de calçadas")
	# fica a uns 7 m, na calçada
	var dir := player.global_position - best.global_position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.1 else Vector3(0, 0, 1)
	var gap := best.global_position.distance_to(player.global_position)
	if gap > 8.0 or gap < 5.0:
		for k in 8:
			var q := best.global_position + dir.rotated(Vector3.UP, TAU * k / 8.0) * 7.0
			if WalkProbe.clear(player.get_world_3d().direct_space_state, best.global_position, q):
				_put(q)
				break
	_look_at(best)
	await _seconds(0.2)
	return best


func _flee(n: NPC) -> Pursuit:
	var e := police.start_encounter(n, true)
	if e == null:
		_fail("a abordagem não começou")
		return null
	_check(e.can_flee, "dá para fugir a pé daqui")
	e.forced_reaction = "foge"
	await _until(func() -> bool: return police.pursuit != null, 3.0)
	_check(police.pursuit != null, "a pessoa sai correndo")
	return police.pursuit


## O robô persegue pelo rastro de quem foge, com disparo. Devolve o que aconteceu.
func _chase(p: Pursuit, limit: float, each: Callable = Callable()) -> Dictionary:
	var n := p.npc
	var out := {"time": 0.0, "dist": 0.0, "outcome": "", "how": "", "gap": 0.0, "parted": 0, "bad": 0.0, "float": 0.0, "stuck": 0.0}
	var done := [false]
	p.ended.connect(func(o: String, how: String) -> void:
		done[0] = true
		out.outcome = o
		out.how = how, CONNECT_ONE_SHOT)
	var last := n.global_position
	var frames := 0
	var bad := 0
	var off := 0
	var stuck := 0.0
	var space := n.get_world_3d().direct_space_state
	var bot := ChaseBot.new(player, n)
	while out.time < limit and not done[0]:
		var dt := get_physics_process_delta_time()
		out.time += dt
		frames += 1
		var pos := n.global_position
		if p.phase == Pursuit.Phase.RUN:
			var step := Vector2(pos.x - last.x, pos.z - last.z).length()
			out.dist += step
			stuck = stuck + dt if step < 0.4 * dt else 0.0
			out.stuck = maxf(out.stuck, stuck)
			if frames % 6 == 0:
				bad += 0 if n.fits_at(pos) else 1
				var y: Variant = WalkProbe.ground_y(space, pos)
				off += 0 if y != null and absf(float(y) - pos.y) < 0.25 else 1
		last = pos
		bot.tick(dt)
		if p.phase == Pursuit.Phase.SEARCH and p.verb() == "Segurar":
			police.give_order()                          # no meio dos outros, segurar é com quem joga
		var me := player.global_position
		if each.is_valid():
			each.call()
		if _details and frames % 60 == 0 and player.velocity.length() < 1.0 and p.phase == Pursuit.Phase.RUN:
			for i in player.get_slide_collision_count():
				var c := player.get_slide_collision(i)
				print("      Ventura preso em %s: %s %s normal %s" % [str(me), c.get_collider(), (c.get_collider() as Node).get_path() if c.get_collider() is Node else "", str(c.get_normal())])
		if _details and frames % 150 == 0:
			print("    %4.0f s %s falta %.1f m, fôlego %.2f, disparo %.0f, quem foge %s a %.1f m/s, Ventura %s a %.1f m/s, rastro %d, visto há %.1f s, risco %.0f" % [
				out.time, Pursuit.Phase.keys()[p.phase], out.gap, p.runner.breath, player.stamina, str(pos.round()), n.current_speed(),
				str(me.round()), player.velocity.length(), bot.trail.size(), p.unseen, p.runner._danger(p.runner._path.slice(p.runner._i), me)])
		out.gap = me.distance_to(pos)
		out.parted = p.parter.moved
		await get_tree().physics_frame
	bot.stop()
	var samples := maxf(1.0, frames / 6.0)
	out.bad = bad / samples
	out["float"] = off / samples
	await get_tree().physics_frame
	return out


func _effects_off(when: String) -> void:
	_check(not player.camera_rig.chase and is_equal_approx(player.effort, 1.0), "%s: câmera e fôlego voltam ao normal" % when)
	_check(is_equal_approx(Engine.time_scale, 1.0), "%s: o tempo volta ao normal" % when)
	_check(not WorldRegistry.markers.has("fuga"), "%s: a marca some do mapa" % when)
	_check(police.crowd.people_near(player.global_position, 200.0).filter(func(n: NPC) -> bool: return n.busy_by is CrowdParter or n.scene is Pursuit).is_empty(),
		"%s: ninguém fica preso na calçada" % when)


func _clean(test: String) -> void:
	if DialogueManager.is_active():
		DialogueManager.stop()
	police.reset()
	await _seconds(0.3)
	_check(police.is_idle() and police.calls.scene == null, "%s: tudo encerrado" % test)
	_check(player.control_enabled, "%s: o jogador fica com o controle" % test)
	GameState.reputation["comunidade"] = 0


## Se algo empurrar Ventura para fora do mapa, ele volta para onde pisou firme por último.
func _void() -> void:
	player.teleport(PLACES.praia + Vector3(0, 0.2, 0), 0.0)
	await _seconds(1.0)
	var firm := player.global_position
	player.global_position = firm + Vector3(0.0, -60.0, 0.0)
	await _seconds(0.5)
	_check(player.global_position.distance_to(firm) < 0.3 and player.is_on_floor(), "caindo do mapa, Ventura deveria voltar ao chão (%s)" % player.global_position)
	_check(player.health >= Player.MAX_HEALTH - 0.1, "voltar ao chão não machuca (%.0f)" % player.health)
