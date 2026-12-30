extends "res://tests/game_test.gd"
## Teste de quem trabalha na rua: os postos dos planos do Porto Novo (CityLayout.work_posts), quem os ocupa (Citizens), o que
## faz neles (Labor) e a gente de serviço que passa pelo bairro (Trades).
##   _turnos      todo posto tem uma pessoa em cada turno; de madrugada só a guarita; com chuva, só quem está coberto
##   _feira       às 10 h a feira tem gente atrás das barracas, com a roupa e as falas do ofício; por volta das 13 h trocam, um a um;
##                às 3 h, ninguém
##   _carga       quem descarrega leva o peso nos braços até o fim do percurso, larga e volta; chamado no meio, larga e depois retoma
##   _chuva       quem está ao ar livre vai embora; quem está sob o elevado ou no barracão continua, sem guarda-chuva na mão
##   _ficha       a ficha de quem está no posto fala do ofício; a roupa não muda o temperamento nem a situação de ninguém
##   _passantes   de dia, parte de quem passa está de serviço; de noite, ninguém
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/workers_test.tscn [-- _turnos _feira ...]

const CASES := ["_turnos", "_feira", "_carga", "_chuva", "_ficha", "_passantes"]
const FAIR := Vector3(750, 0.2, -478.5)          # calçada ao sul da feira, a uns 30 m das barracas
const DOCK := Vector3(975, 0.3, -380)            # cais dos armazéns, longe do caminhão que descarrega
const FLOATS := Vector3(650, 0.2, -541)          # diante do barracão

var cit: Citizens
var crowd: Crowd


func _ready() -> void:
	tag = "trabalho"
	var only := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a.begins_with("_"))
	if not await _start_shift(10.0):
		return
	cit = world.layout.citizens
	crowd = session.crowd
	session.traffic.enabled = false
	session.traffic.restart()
	for test: String in CASES:
		if not only.is_empty() and not only.has(test):
			continue
		var t0 := Time.get_ticks_msec()
		await call(test)
		print("· %s: %.1f s" % [test, (Time.get_ticks_msec() - t0) / 1000.0])
	_finish()


## Ventura no lugar, de costas para `watch`, com a rua refeita para a hora e o tempo pedidos.
func _stand(at: Vector3, watch: Vector3, hour: float, sky: String = "limpo", wait: float = 7.0) -> void:
	world.time_of_day.set_hour(hour)
	world.weather.set_weather(sky, 0.0)
	crowd.clear()
	player.teleport(at, CityLayout.yaw_from_dir(at - watch))
	await _seconds(wait)


## Quem está em posto agora: índice do posto → {cid, npc, labor}.
func _manned() -> Dictionary:
	var out := {}
	for cid: int in crowd.routine.agents:
		var a: Dictionary = crowd.routine.agents[cid]
		var post := int(cit.places[int(a.goal)].post)
		if post >= 0 and a.arrived:
			out[post] = {"cid": cid, "npc": a.npc, "labor": a.get("labor")}
	return out


func _posts(yard: String, trade: String = "") -> Array:
	return range(world.layout.work_posts.size()).filter(func(i: int) -> bool:
		var p: Dictionary = world.layout.work_posts[i]
		return p.yard == yard and (trade == "" or p.trade == trade))


func _turnos() -> void:
	var by_post := {}
	for p: Dictionary in cit.people:
		if p.has("trade"):
			var post := int(cit.places[int(p.job)].post)
			by_post[post] = by_post.get(post, []) + [p]
	var posts := world.layout.work_posts
	for i in posts.size():
		for sh: Vector2 in posts[i].shifts:
			var h := fposmod((sh.x + sh.y) * 0.5, 24.0)
			for rain: bool in [false, true]:
				var there := 0
				for p: Dictionary in by_post.get(i, []):
					var st := cit.state_at(p, h, rain)
					there += 1 if not st.is_empty() and int(st.kind) == Citizens.EM and int(cit.places[int(st.place)].post) == i else 0
				var want := 1 if posts[i].covered or not rain else 0
				_check(there == want, "posto %d (%s, %s) às %.1f h%s: %d pessoa(s)" % [i, posts[i].yard, posts[i].trade, h, " com chuva" if rain else "", there])
	var late: Array = []
	for i in posts.size():
		for p: Dictionary in by_post.get(i, []):
			var st := cit.state_at(p, 3.0)
			if not st.is_empty() and int(st.kind) == Citizens.EM and int(cit.places[int(st.place)].post) >= 0:
				late.append(posts[i].trade)
			_check(cit.state_at(p, 12.0, false, {"porto": true}).is_empty(), "posto %d ocupado durante uma operação no bairro" % i)
	_check(late == ["vigia"], "de madrugada, nos postos: %s" % [late])
	print("[trabalho] %d postos (%d cobertos), %d pessoas" % [posts.size(), posts.filter(func(p: Dictionary) -> bool: return p.covered).size(),
		cit.people.filter(func(p: Dictionary) -> bool: return p.has("trade")).size()])


func _feira() -> void:
	var stalls := _posts("praca_elevado_3", "feirante")
	_check(stalls.size() == 11, "%d barracas com posto" % stalls.size())
	var marlene := session.entities.npc("npc_marlene")             # a décima segunda barraca é dela
	_check(marlene.visible, "de dia, a barraca da Marlene está sem ela")
	await _stand(FAIR, Vector3(750, 0, -510), 10.0)
	var first := _manned()
	var there := stalls.filter(func(i: int) -> bool: return first.has(i))
	_check(there.size() >= 9, "só %d de %d barracas com gente às 10 h" % [there.size(), stalls.size()])
	for i: int in there:
		var post: Dictionary = world.layout.work_posts[i]
		var n: NPC = first[i].npc
		_check(n.global_position.distance_to(post.pos) < 0.4, "feirante a %.1f m do posto" % n.global_position.distance_to(post.pos))
		_check(absf(angle_difference(n.rotation.y, float(post.yaw))) < 0.1 or n.is_noticing(), "feirante de lado para a barraca")
		_check(n.rig.appearance.get("trade", "") == "feirante" and n.rig.pose == "work", "feirante sem a roupa ou parado (%s)" % n.rig.pose)
		_check(n.barks == Trades.lines("feirante"), "feirante com as falas de outra pessoa")
	# a troca do turno, com o relógio andando: quem sai espera quem vem render, e a feira nunca fica às moscas
	world.time_of_day.set_hour(12.6)
	world.time_of_day.paused = false
	var fewest := there.size()
	while world.time_of_day.hour < 14.7:
		await _seconds(1.0)
		var now := _manned()
		fewest = mini(fewest, there.filter(func(i: int) -> bool: return now.has(i)).size())
	world.time_of_day.paused = true
	var second := _manned()
	var swapped := there.filter(func(i: int) -> bool: return second.has(i) and second[i].cid != first[i].cid)
	print("[trabalho] feira: %d barracas com gente às 10 h, no mínimo %d na troca, %d trocaram" % [there.size(), fewest, swapped.size()])
	_check(swapped.size() >= there.size() - 1, "das 12h36 às 14h42 só %d de %d trocaram" % [swapped.size(), there.size()])
	_check(fewest >= there.size() - 4, "na troca, só %d barracas com gente" % fewest)
	for i: int in swapped:
		var off: float = (second[i].npc as NPC).global_position.distance_to(world.layout.work_posts[i].pos)
		_check(off < 0.4, "quem entrou no segundo turno ficou a %.1f m do posto" % off)
	await _stand(FAIR, Vector3(750, 0, -510), 3.0, "limpo", 4.0)
	_check(_manned().is_empty() and not marlene.visible, "gente na feira às 3 h")
	await _stand(FAIR, Vector3(750, 0, -510), 10.0, "limpo", 2.0)
	_check(marlene.visible, "de manhã, a Marlene não voltou")


func _carga() -> void:
	var i: int = _posts("armazens", "estivador")[0]
	var post: Dictionary = world.layout.work_posts[i]
	await _stand(DOCK, post.pos, 10.0)
	var who := _manned()
	if not _check(who.has(i) and who[i].labor != null, "ninguém descarregando o caminhão às 10 h (%s)" % [who.keys()]):
		return
	var n: NPC = who[i].npc
	var job: Labor = who[i].labor
	var line: PackedVector3Array = PackedVector3Array([post.pos]) + (post.beat as PackedVector3Array)
	var away := 0.0
	var heavy := 0
	var empty_handed := 0
	var t := 0.0
	while t < 70.0 and not (job.loads >= 2 and job.step == Labor.Step.AT_POST and not n.is_walking()):
		await get_tree().physics_frame
		t += 1.0 / 60.0
		var near := INF
		for k in range(1, line.size()):
			near = minf(near, Geometry3D.get_closest_point_to_segment(n.global_position, line[k - 1], line[k]).distance_to(n.global_position))
		away = maxf(away, near)
		if job.step == Labor.Step.CARRYING and n.is_walking():
			heavy += 1
			empty_handed += 0 if n.rig.pose == "carry" and _in_arms(n) else 1
		elif job.step == Labor.Step.COMING_BACK:
			empty_handed += 1 if _in_arms(n) else 0
	_check(job.loads >= 2 and heavy > 120, "em %.0f s levou %d carga(s)" % [t, job.loads])
	_check(empty_handed == 0, "%d quadros com o saco sumido, ou com ele na volta" % empty_handed)
	_check(away < 1.3, "saiu %.1f m do percurso" % away)
	await _seconds(0.6)
	_check(n.global_position.distance_to(post.pos) < 0.45, "não voltou ao posto (%.1f m)" % n.global_position.distance_to(post.pos))
	print("[trabalho] duas cargas em %.0f s, no máximo a %.2f m do percurso" % [t, away])
	# chamado no meio do caminho: o saco fica, as mãos ficam livres; dispensado, volta ao serviço
	await _until(func() -> bool: return job.step == Labor.Step.CARRYING and n.global_position.distance_to(post.pos) > 1.5, 14.0)
	_check(_in_arms(n), "não saiu com outra carga")
	crowd.detach(n)
	n.hold()
	await _seconds(0.3)
	_check(not _in_arms(n) and n.rig.pose != "carry", "chamado, continuou com o saco (%s)" % n.rig.pose)
	crowd.reattach(n)
	await _until(func() -> bool: return _manned().has(i) and _manned()[i].labor != null, 25.0)
	var back := _manned()
	_check(back.has(i) and back[i].npc == n and n.global_position.distance_to(post.pos) < 0.5, "dispensado, não voltou ao posto")


func _in_arms(n: NPC) -> bool:
	return HandProp.LOADS.any(func(l: String) -> bool: return n.rig.has_prop(l))


func _chuva() -> void:
	await _stand(FLOATS, Vector3(650, 0, -570), 10.5)
	var dry := _manned()
	var inside := _posts("barracao")
	_check(inside.filter(func(i: int) -> bool: return dry.has(i)).size() >= inside.size() - 1, "barracão vazio às 10h30")
	world.weather.set_weather("chuva", 0.0)
	await _seconds(6.0)
	var wet := _manned()
	for i: int in wet:
		_check(world.layout.work_posts[i].covered, "posto de '%s' ao ar livre ocupado na chuva" % world.layout.work_posts[i].trade)
	_check(inside.filter(func(i: int) -> bool: return wet.has(i)).size() >= inside.size() - 1, "a chuva esvaziou o barracão")
	var carrier: Array = inside.filter(func(i: int) -> bool: return wet.has(i) and str(world.layout.work_posts[i].load) != "")
	if _check(carrier.size() == 1, "ninguém levando caixas no barracão"):
		var n: NPC = wet[carrier[0]].npc
		var both := 0
		for k in 60 * 12:
			await get_tree().physics_frame
			if k % 60 == 0:
				crowd._refresh_umbrellas()
			both += 1 if _in_arms(n) and n.has_umbrella() else 0
		_check(both == 0, "levou a caixa de guarda-chuva aberto (%d quadros)" % both)
	world.weather.set_weather("limpo", 0.0)


func _ficha() -> void:
	await _stand(FAIR, Vector3(750, 0, -510), 10.0)
	var there := _manned()
	if not _check(not there.is_empty(), "ninguém nos postos às 10 h"):
		return
	var i: int = there.keys()[0]
	var n: NPC = there[i].npc
	var trade := str(world.layout.work_posts[i].trade)
	var f := police.person_for(n)
	_check(f.job == Trades.title(trade, f.gender), "a ficha diz '%s'" % f.job)
	_check(f.standing != "" and not f.standing.contains("{"), "o que faz ali: '%s'" % f.standing)
	_check(f.coming.get("de", "") != "" and f.going.get("para", "") != "", "sem de onde veio ou para onde vai")
	var heard: Array[String] = []
	var ear := func(_who: String, text: String, _s: float) -> void: heard.append(text)
	EventBus.subtitle_bark.connect(ear)
	_near(n)
	await _seconds(0.2)
	n._on_interacted(player)
	if DialogueManager.active_id == Shopping.TALK:       # quem vende pergunta antes o que vai ser
		await _advance_to_choice()
		await _choose(Shopping.HELLO)
		await _advance_to_end()
	await _seconds(0.3)
	EventBus.subtitle_bark.disconnect(ear)
	_check(heard.any(func(l: String) -> bool: return Trades.lines(trade).has(l)), "falou %s" % [heard])
	player.teleport(FAIR, 0.0)
	await _seconds(5.0)
	_check(absf(angle_difference(n.rotation.y, float(world.layout.work_posts[i].yaw))) < 0.15, "depois da conversa não se virou para o serviço")
	# a mesma pessoa, com e sem a roupa do serviço
	for k in 60:
		var rng := RandomNumberGenerator.new()
		rng.seed = 900 + k
		var plain := Appearance.random(rng, "porto")
		var dressed := Trades.dress(plain, Trades.data().oficios.keys()[k % Trades.data().oficios.size()], 900 + k)
		var a := PersonFile.passerby(900 + k, plain, "porto", world.layout)
		var b := PersonFile.passerby(900 + k, dressed, "porto", world.layout)
		_check(a.calm == b.calm and a.fear == b.fear and a.pride == b.pride and a.issue == b.issue and a.belongings == b.belongings and a.full_name() == b.full_name() and a.age == b.age,
			"a roupa de serviço mudou a pessoa %d" % k)
		_check(b.job == Trades.title(str(dressed.trade), b.gender), "de serviço, diz que é '%s'" % b.job)


func _passantes() -> void:
	var gi := Crowd.GROUPS.find("porto")
	for c: Array in [[10.0, 0.2, 0.45], [23.0, 0.0, 0.0]]:
		world.time_of_day.set_hour(c[0])
		var at_work := 0
		for k in 600:
			var row := crowd.random_row("porto")
			if k % 100 == 0:
				_check(row / Crowd.APPEARANCES_PER_GROUP == gi, "aparência de outro bairro no porto")
			at_work += 1 if crowd.appearance_of_row(row).has("trade") else 0
		var part := at_work / 600.0
		_check(part >= float(c[1]) and part <= float(c[2]), "às %.0f h, %.0f%% de quem passa está de serviço" % [c[0], part * 100.0])
	for row in crowd.appearance_rows():
		if row / Crowd.APPEARANCES_PER_GROUP != gi:
			_check(not crowd.appearance_of_row(row).has("trade"), "gente de serviço em '%s'" % Crowd.GROUPS[row / Crowd.APPEARANCES_PER_GROUP])
	world.time_of_day.set_hour(10.0)
