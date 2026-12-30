extends "res://tests/road_test.gd"
## Teste da parada de um carro do trânsito (RoadWatch, PullOver, TrafficStop, StopTalk): quem Ventura vê errar, a ordem,
## onde o carro encosta, a conversa pela janela e na calçada, cada desfecho, e o carro de volta à rua.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/stop_test.tscn [-- _encosta _conversa ... detalhes]

const CASES := ["_ficha", "_olhar", "_costumes", "_encosta", "_vermelho", "_conversa", "_desfechos", "_suborno", "_desce",
	"_queixa", "_retem", "_largado", "_interrompe", "_tunel", "_motociclista", "_moto_fica", "_moto_interrompe", "_borda"]


func _ready() -> void:
	tag = "parada"
	await _run_cases(CASES)


# ------------------------------------------------------------------ casos

## Costume, papéis e queixa dependem só do carro: nem do bairro, nem de quem dirige.
func _ficha() -> void:
	var seen := {}
	var total := 0
	var by_habit := {}
	for plate in VehicleCatalog.PLATES:
		for paint in VehicleCatalog.PAINTS.size():
			var f := CarFile.make("hatch", paint, plate, "princesa", world.layout)
			var g := CarFile.make("hatch", paint, plate, "sabia", world.layout)
			total += 1
			_check([f.late, f.licence, f.complaint, f.owner, f.offers, f.slow] == [g.late, g.licence, g.complaint, g.owner, g.offers, g.slow]
				and f.driver.first_name == g.driver.first_name, "o bairro mudou a ficha da placa %s" % f.plate)
			for k: String in ["late", "offers", "slow"]:
				seen[k] = int(seen.get(k, 0)) + int(bool(f.get(k)))
			for k: String in ["licence", "complaint", "owner"]:
				var v := "%s=%s" % [k, f.get(k)]
				seen[v] = int(seen.get(v, 0)) + 1
			var h := Motorist.habit_of("hatch", paint, plate)
			by_habit[h] = int(by_habit.get(h, 0)) + 1
	if verbose:
		print("    %d carros: %s; costumes %s" % [total, seen, by_habit])
	for h: int in Motorist.PER_THOUSAND:
		var share := 1000.0 * float(by_habit.get(h, 0)) / total
		_check(absf(share - float(Motorist.PER_THOUSAND[h])) < 16.0, "costume %d: %.0f por mil" % [h, share])
	_check(float(seen["complaint="]) / total > 0.94 and int(seen.get("complaint=engano", 0)) > 0 and int(seen.get("complaint=furto", 0)) > 0, "queixas: %s" % str(seen))
	# a aparência de quem dirige não pesa: entre as peles, a parte com algum costume é parecida
	var tones := {}
	for plate in VehicleCatalog.PLATES:
		var skin := String(Motorist.look(plate).skin)
		for paint in VehicleCatalog.PAINTS.size():
			for kind: String in ["hatch", "sedan", "suv", "picape", "van", "taxi"]:
				var row: Array = tones.get(skin, [0, 0])
				row[0] += 1
				row[1] += int(Motorist.habit_of(kind, paint, plate) != Motorist.Habit.NONE)
				tones[skin] = row
	for skin: String in tones:
		var share := float(tones[skin][1]) / float(tones[skin][0])
		_check(share > 0.12 and share < 0.21, "tom %s: %.2f com algum costume" % [skin, share])


## Ao volante, o alvo é quem está à frente; quem erra é notado depois de um instante, e só à vista.
func _olhar() -> void:
	var c := await _stage(AVENUE, {}, Motorist.Habit.NO_LIGHTS)
	if c == null:
		return
	var watch := police.road.watch
	await _drive_on(1.5)
	_check(watch.target == c, "o carro à frente não é o alvo")
	_check(watch.fault_of(c) == Motorist.Habit.NONE, "farol apagado de dia não é infração")
	_check(police.road.verb() == "Mandar encostar", "verbo: '%s'" % police.road.verb())
	world.time_of_day.set_hour(22.0)
	await _drive_on(2.5)
	_check(watch.fault_of(c) == Motorist.Habit.NO_LIGHTS, "não notou o farol apagado à noite")
	_check(c.body.lights & Vehicle.Light.HEAD == 0, "o farol está aceso")
	session.driving.abandon()
	await _seconds(0.4)
	_check(watch.target == null and police.road.verb() == "", "a pé, ainda tem alvo")


## Cada costume aparece no jeito de dirigir, e some depois da conversa.
func _costumes() -> void:
	traffic.enabled = false
	traffic.restart()
	var l: RoadNetwork.Lane = null
	for o in traffic.net.lanes:
		if o.junction == null and o.open and o.edge == 0 and o.length < 200.0 and (l == null or o.length > l.length):
			l = o                                  # (a via do túnel é comprida demais: o carro nasceria longe do jogador)
	player.teleport(l.at(l.length * 0.5) + Vector3(0, 0.2, 8.0), 0.0)
	traffic.restart()
	await _seconds(0.2)
	for h: Motorist.Habit in [Motorist.Habit.NONE, Motorist.Habit.SPEEDING, Motorist.Habit.PHONE, Motorist.Habit.DEAD_LAMP]:
		var c := traffic.spawn("sedan", l, 8.0)
		if not _check(c != null, "não surgiu carro na faixa %d" % l.id):
			return
		c.habit = Motorist.Habit.NONE
		c.pace = 1.0
		c.take_habit(h)
		var top := 0.0
		var most := 0.0
		var shown := false
		var t := 0.0
		while t < 6.0 and c.lane == l:
			await get_tree().physics_frame
			t += STEP
			top = maxf(top, c.v / l.speed)
			if t > 1.5 and c.lane == l:
				most = maxf(most, absf(c.side))
			shown = shown or c.offence() == h and h != Motorist.Habit.NONE
		if verbose:
			print("    costume %d: até %.2f do limite, %.2f m para o lado, à vista %s" % [h, top, most, shown])
		_check((top > TrafficCar.FAST) == (h == Motorist.Habit.SPEEDING), "costume %d: foi a %.2f do limite" % [h, top])
		_check((most > 0.2) == (h == Motorist.Habit.PHONE), "costume %d: balançou %.2f m" % [h, most])
		_check(shown == (h in [Motorist.Habit.SPEEDING, Motorist.Habit.PHONE]), "costume %d: à vista %s" % [h, shown])
		_check(c.body.lights & FleetCar.DEAD_LAMP == 0 or h == Motorist.Habit.DEAD_LAMP, "lanterna queimada sem ser o caso")
		c.mend_ways()
		_check(c.habit == (Motorist.Habit.DEAD_LAMP if h == Motorist.Habit.DEAD_LAMP else Motorist.Habit.NONE), "o costume %d não mudou" % h)
		traffic.drop(c)


## Em cada tipo de rua, com o trânsito em volta: encosta perto do meio-fio, fora do cruzamento, e ninguém bate.
func _encosta() -> void:
	for where: Vector3 in [AVENUE, STREET, NARROW]:
		var before: int = traffic.stats.batidas
		var c := await _stage(where, {}, Motorist.Habit.NONE, 25.0, true)
		if c == null:
			continue
		if await _pull_over(c, 80.0):
			_check(c.lane.junction == null, "parou no cruzamento")
			_check(c.s > c.half.y and c.to_line() > 2.0, "parou em cima da esquina (%.1f m)" % c.to_line())
			var room := traffic.room_of(c.lane).y - c.half.x
			_check(c.side > minf(room, 0.5) - 0.35, "ficou no meio da rua (%.2f m, cabiam %.2f)" % [c.side, room])
			_check(c.body.awake != null and not c.body.awake.manned and police.road.stop.npc.ride == c.body.awake, "não há ninguém no carro para conversar")
			await _seconds(5.0)
			_check(police.road.stop != null and c.v == 0.0, "não esperou")
		_check(traffic.stats.batidas == before, "bateram %d vezes" % (traffic.stats.batidas - before))
		await _clean()


## Mandado encostar quando está parado no vermelho, na faixa da esquerda, com gente atravessando na frente: não para ali
## mesmo. Repetida a ordem, ou com a sirene tocando atrás, olha, avança o sinal e encosta junto ao meio-fio.
func _vermelho() -> void:
	var l: RoadNetwork.Lane = null
	for o: RoadNetwork.Lane in traffic.net.lanes:
		if o.open and o.junction == null and o.left == null and o.right != null and o.length > 60.0 and _red_for(o, 20.0) >= 0.0 \
				and o.next.any(func(t: RoadNetwork.Lane) -> bool: return t.open and t.next[0].open and not t.next[0].blind) and _walk_ahead(o) != null \
				and (l == null or o.pts[0].distance_to(AVENUE) < l.pts[0].distance_to(AVENUE)):
			l = o
	if not _check(l != null, "nenhuma faixa da esquerda acaba num sinal"):
		return
	var id := _find(func(x: CarFile) -> bool: return not x.slow, ["sedan"])      # nem foge nem demora a entender
	for siren: bool in [false, true]:
		traffic.enabled = false
		traffic.restart()
		world.fleet.reset()
		await _at_wheel(l.at(l.length * 0.5))
		traffic.plan.time = _red_for(l, 20.0)
		var c := traffic.spawn(id.kind, l, l.length - 3.0)
		if not _check(c != null, "não surgiu carro na faixa %d" % l.id):
			return
		c.body.paint = id.paint
		c.body.plate = id.plate
		c.v = 0.0
		c.s = l.length - c.half.y - 0.6
		c.settle()
		await _seconds(0.1)
		car.place(l.at(c.s - 9.0) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.dir))
		car.release()
		_cross(_walk_ahead(l))
		var stop := police.road.pull_over(c)
		if not _check(stop != null, "a ordem não foi dada"):
			return
		bot.tail(c, 7.0)
		var before: int = traffic.stats.batidas
		var met := false
		var t := 0.0
		while t < 13.0 and c.lane == l and stop.phase == TrafficStop.Phase.ORDERED:
			await get_tree().physics_frame
			t += STEP
			met = met or c.why == "gente"
			bot.tick(STEP)
		_check(met, "ninguém passou na frente dele")
		_check(c.lane == l and stop.phase == TrafficStop.Phase.ORDERED, "não esperou no vermelho: fase %d na faixa %d aos %.1f s" % [stop.phase, c.lane.id, t])
		_check(stop.is_held_by_light() and stop.status_text().contains("sinal"), "a HUD não diz que ele está preso no sinal: '%s'" % stop.status_text())
		_check(police.road.verb() == "Repetir a ordem", "não dá para repetir a ordem: '%s'" % police.road.verb())
		if siren:
			car.set_siren_mode(Vehicle.Siren.SOUND)
		else:
			police.road.give_order()
		var out := -1.0
		while t < 60.0 and stop.phase == TrafficStop.Phase.ORDERED:
			await get_tree().physics_frame
			t += STEP
			bot.tick(STEP)
			if out < 0.0 and c.lane != l:
				out = t - 13.0
				_check(traffic.plan.red_left(l.to, l.group) > 0.0, "só saiu quando o sinal abriu (%.1f s)" % out)
		print("  no vermelho, %s: avançou em %.1f s e encostou aos %.0f s" % ["com a sirene" if siren else "com a ordem repetida", out, t])
		_check(out > 0.8 and out < 6.0, "saiu %.1f s depois" % out)
		_check(stop.phase == TrafficStop.Phase.WAITING and c.lane.junction == null and c.lane == LanePath.curbside(c.lane),
			"não encostou no meio-fio: fase %d, faixa %d de %d" % [stop.phase, c.lane.index, c.lane.count])
		_check(car.siren != Vehicle.Siren.SOUND, "a sirene continuou tocando com ele parado")
		_check(traffic.stats.batidas == before, "bateram %d vezes" % (traffic.stats.batidas - before))
		await _clean()


## Faixa de pedestres logo depois do fim de `l`.
func _walk_ahead(l: RoadNetwork.Lane) -> Crosswalks.Walk:
	for w: Crosswalks.Walk in traffic.crosswalks.walks:
		var off := _middle(w) - l.at(l.length)
		if w.length > 6.0 and w.junction == l.to and w.along_z == (absf(l.dir.x) > 0.5) and off.dot(l.dir) > 0.0 and off.dot(l.dir) < 6.0 and off.length() < 14.0:
			return w
	return null


func _middle(w: Crosswalks.Walk) -> Vector3:
	return Vector3(w.rect.get_center().x, 0.0, w.rect.get_center().y)


## Alguém atravessa `w` de ponta a ponta, respeitando o sinal.
func _cross(w: Crosswalks.Walk) -> void:
	var up := Vector3(0, 0.16, 0)
	var out := (Vector3.BACK if w.along_z else Vector3.RIGHT) * (w.length * 0.5 + 1.2)
	var on := out * (1.0 - 1.2 / out.length())
	var n := session.crowd.borrow(session.crowd.appearance_of_row(3), "princesa")
	n.place(_middle(w) - out + up, 0.0, false)
	n.walk_path(PackedVector3Array([_middle(w) - on, _middle(w) + on, _middle(w) + out + up]), false, 1.3)


## A parada inteira: janela aberta, motivo, documentos, orientação, e o carro de volta à rua.
func _conversa() -> void:
	var id := _find(func(f: CarFile) -> bool: return f.complaint == "" and not f.late and f.licence == "em_dia" and not f.offers and not f.slow)
	var c := await _talk_to(id, Motorist.Habit.PHONE)
	if c == null:
		return
	police.road.stop.habit = Motorist.Habit.PHONE
	var stop := police.road.stop
	_check(stop.checked, "a Central ainda não respondeu")
	_check(stop.car.visual.is_window_down(CarShell.Part.DOOR_FL), "o vidro não desceu")
	_check(player.rig.pose == "window" and player.rig.reach.has("mao_d"), "Ventura não está na janela (%s)" % player.rig.pose)
	var gap := player.global_position.distance_to(stop.npc.global_position)
	_check(gap < 1.6, "está longe da janela (%.1f m)" % gap)
	_check(_acts().size() <= DialogueBox.MAX_CHOICES and _acts().has("motivo") and _acts().has("documentos"), "escolhas: %s" % str(_acts()))
	await _say("motivo")
	_check(not _acts().has("motivo"), "repete a pergunta")
	await _say("documentos")
	_check(stop.person.name_known, "viu os documentos e não sabe o nome")
	var xp := GameState.xp
	await _end_with("orientar")
	_check(police.last_outcome == "orientou" and GameState.xp > xp, "desfecho: %s" % police.last_outcome)
	await _check_gone(c)
	_check(police.road.memory.has(CarFile.of(c, "princesa", world.layout).seed), "não vai se lembrar deste carro")


## Cada fim possível mexe na reputação do jeito certo.
func _desfechos() -> void:
	var clean := _find(func(f: CarFile) -> bool: return f.complaint == "" and not f.late and f.licence == "em_dia" and not f.offers and not f.slow)
	for spec: Array in [[Motorist.Habit.SPEEDING, "orientar", "orientou", "comunidade", 1], [Motorist.Habit.SPEEDING, "multar", "multou", "corporacao", 1],
			[Motorist.Habit.NONE, "multar", "multou_sem_motivo", "comunidade", -1], [Motorist.Habit.SPEEDING, "liberar", "deixou_passar", "comunidade", 0]]:
		var c := await _stage(AVENUE, clean, spec[0])
		if c == null:
			continue
		police.road.watch.noted[c] = {"habit": spec[0], "until": INF} if spec[0] != Motorist.Habit.NONE else {"habit": Motorist.Habit.NONE, "until": INF}
		if await _pull_over(c) and await _to_window():
			var before := int(GameState.reputation[spec[3]])
			var fines := GameState.service_total("multas")
			await _end_with(spec[1])
			_check(police.last_outcome == spec[2], "%s: desfecho %s" % [spec[2], police.last_outcome])
			_check(signi(int(GameState.reputation[spec[3]]) - before) == int(spec[4]), "%s: %s mudou %d" % [spec[2], spec[3], int(GameState.reputation[spec[3]]) - before])
			_check(GameState.service_total("multas") - fines == int(String(spec[1]) == "multar"), "%s: multas na folha" % spec[2])
			await _check_gone(c)
		await _clean()


## Quem oferece dinheiro diz quanto: recusar, registrar ou aceitar. Só quem aceita leva, e exatamente aquilo.
func _suborno() -> void:
	var id := _find(func(f: CarFile) -> bool: return f.offers and f.late and f.complaint == "" and not f.slow)
	for spec: Array in [["recusar", "suborno_recusou", 1], ["registrar", "suborno_registrou", 1], ["aceitar", "suborno_aceitou", -1]]:
		if await _talk_to(id) != null:
			var before := int(GameState.reputation.corporacao)
			var offer := police.road.stop.file.bribe
			var had := GameState.money
			var heard: Array[String] = []
			var ear := func(l: Dictionary) -> void: heard.append(l.text)
			DialogueManager.line_started.connect(ear)
			await _say("documentos")
			await _end_with("multar")
			DialogueManager.line_started.disconnect(ear)
			_check(_acts() == ["recusar", "registrar", "aceitar"], "sem oferta: %s" % str(_acts()))
			_check(offer > 0 and heard.any(func(t: String) -> bool: return t.contains(Util.money(offer)))
				and String(DialogueManager.current_line.choices[2].text).contains(Util.money(offer)), "oferece %d, e se ouviu %s" % [offer, heard])
			await _say(spec[0])
			_check(GameState.money - had == (offer if spec[0] == "aceitar" else 0) and InternalAffairs.owed() == GameState.money - had,
				"%s: a carteira mudou %d, e a oferta era %d" % [spec[0], GameState.money - had, offer])
			_check(police.last_outcome == spec[1] and signi(int(GameState.reputation.corporacao) - before) == int(spec[2]),
				"%s: %s, corporação %d" % [spec[0], police.last_outcome, int(GameState.reputation.corporacao) - before])
		await _clean()


## Pede que desça: a pessoa contorna o carro, conversa na calçada como numa abordagem e volta para o volante.
func _desce() -> void:
	var id := _find(func(f: CarFile) -> bool: return f.complaint == "" and not f.late and f.driver.issue.is_empty() and not f.slow)
	for where: Vector3 in [AVENUE, STREET]:
		var c := await _talk_to(id, Motorist.Habit.NONE, where)
		if c == null:
			continue
		var stop := police.road.stop
		var npc := stop.npc
		await _say("descer")
		await _until(func() -> bool: return stop.phase == TrafficStop.Phase.ON_FOOT, 22.0)
		if not _check(stop.phase == TrafficStop.Phase.ON_FOOT and police.encounter != null, "a conversa não foi para a calçada (fase %d)" % stop.phase):
			await _clean()
			continue
		_check(npc.seating == null and not world.layout.is_carriageway(npc.global_position.x, npc.global_position.z), "ficou na pista (%s)" % npc.global_position)
		_check(npc.global_position.distance_to(stop.car.global_position) < 6.0, "foi longe demais do carro")
		_near(npc)
		await _seconds(0.4)
		police.encounter.talk()
		await _advance_to_choice()
		_check(_acts().has("liberar") and _acts().has("documento"), "escolhas na calçada: %s" % str(_acts()))
		await _say("liberar")
		await _say("liberar_gentil")
		await _until(func() -> bool: return police.road.stop == null, 22.0)
		_check(police.last_outcome.begins_with("conversa"), "desfecho da calçada: %s" % police.last_outcome)
		await _check_gone(c)
		await _clean()


## Queixa de furto: o dono de verdade segue com o carro; quem comprou enganado o perde; quem furtou vai detido.
func _queixa() -> void:
	for kind: String in ["engano", "parente", "comprou", "furto"]:
		var id := _find(func(f: CarFile) -> bool: return f.complaint == kind and f.driver.issue.is_empty() and not f.slow and not f.late and f.licence == "em_dia", ["sedan", "hatch", "suv"])
		if not _check(not id.is_empty(), "nenhum carro com queixa do tipo %s" % kind):
			continue
		var c := await _talk_to(id)
		if c == null:
			continue
		var stop := police.road.stop
		_check(stop.record_text() == "QUEIXA DE FURTO" and _acts()[0] == "queixa", "%s: %s, %s" % [kind, stop.record_text(), str(_acts())])
		if kind != "furto":
			await _say("queixa")
			_check(stop.talk.is_stolen() == (kind == "comprou"), "%s: furtado %s" % [kind, stop.talk.is_stolen()])
			await _say("encerrar")
			_check(_acts().has("reter") == (kind == "comprou"), "%s: %s" % [kind, str(_acts())])
			await _say("reter" if kind == "comprou" else "liberar")
			if kind != "comprou":
				_check(police.last_outcome == "liberou", "%s: %s" % [kind, police.last_outcome])
				await _check_gone(c)
			else:
				await _check_kept(c, "reteve_furto")
			await _clean()
			continue
		await _say("descer")
		await _until(func() -> bool: return stop.phase == TrafficStop.Phase.ON_FOOT, 22.0)
		if _check(police.encounter != null, "a conversa não foi para a calçada"):
			_near(police.encounter.npc)
			await _seconds(0.4)
			police.encounter.talk()
			await _advance_to_choice()
			await _say("queixa")
			_check(police.encounter.has_ground() and _acts().has("conduzir"), "a queixa confirmada não justifica a prisão: %s" % str(_acts()))
			await _choose("conduzir")
			await _advance_to_end(12.0)
			await _until(func() -> bool: return police.road.stop == null, 3.0)
			_check(police.custody != null and police.custody.justified, "não ficou sob custódia")
			_check(c.trip != null and not c.trip.needed and c.v == 0.0 and not c.body.awake.manned, "o carro furtado não ficou parado")
		await _clean()


## Licenciamento vencido: dá para reter o carro.
func _retem() -> void:
	var id := _find(func(f: CarFile) -> bool: return f.complaint == "" and f.late and not f.offers and not f.slow)
	var c := await _talk_to(id)
	if c == null:
		return
	_check(police.road.stop.record_text() == "Licenciamento atrasado", "a Central disse '%s'" % police.road.stop.record_text())
	await _say("documentos")
	await _end_with("reter")
	await _check_kept(c, "reteve")


## Mandou parar e ficou para trás: quem encostou espera por ele. Chegou e foi embora: aí o motorista segue, e Ventura
## responde por isso.
func _largado() -> void:
	var c := await _stage(AVENUE, _find(func(f: CarFile) -> bool: return not f.slow and f.flight == ""))
	if c == null or not _check(police.road.pull_over(c) != null, "a ordem não foi dada"):
		return
	var stop := police.road.stop
	bot.stop()
	car.place(car.global_position - c.forward() * 45.0, car.rotation.y)
	await _until(func() -> bool: return police.road.stop != stop or stop.phase == TrafficStop.Phase.WAITING, 40.0)
	var gap := player.global_position.distance_to(c.position())
	_check(gap > TrafficStop.LEFT_BEHIND + 5.0, "a viatura não ficou para trás: %.0f m" % gap)
	await _seconds(TrafficStop.LEFT_TIME + 3.0)
	if not _check(is_instance_valid(stop), "não esperou por quem ainda vinha, a %.0f m: %s" % [gap, police.last_outcome]):
		return
	car.place(c.position() - c.forward() * 12.0, car.rotation.y)
	await _seconds(0.5)
	var before := int(GameState.reputation.comunidade)
	car.place(car.global_position + c.forward() * 95.0, car.rotation.y)
	await _until(func() -> bool: return police.road.stop == null, 6.0)
	_check(police.last_outcome == "largou" and int(GameState.reputation.comunidade) < before, "largado: %s" % police.last_outcome)
	await _check_gone(c)


## Interrupções em cada momento: nada fica preso, nem Ventura, nem o carro, nem a pessoa.
func _interrompe() -> void:
	var guests := session.crowd.guests.size()
	for moment in 5:
		var c := await _stage(AVENUE, _find(func(f: CarFile) -> bool: return not f.slow and f.complaint == ""))
		if c == null:
			continue
		var ok := true
		if moment == 0:
			police.road.pull_over(c)
			await _drive_on(1.0)
		else:
			ok = await _pull_over(c)
		if ok and moment >= 2:
			ok = await _to_window()
		if ok and moment >= 3:
			await _say("descer")
			await _seconds(0.5 if moment == 3 else 4.0)
		police.reset()
		await _seconds(0.5)
		_check(police.is_idle() and police.road.stop == null and not DialogueManager.is_active(), "momento %d: a parada continua" % moment)
		_check(session.crowd.guests.size() == guests, "momento %d: sobrou gente da cena" % moment)
		_check(not c.tended and not c.trip.needed if c.trip != null else true, "momento %d: o carro ficou preso" % moment)
		_check(_is_free(), "momento %d: Ventura ficou preso" % moment)
		await _clean()


## No Túnel da Pedra, nos dois sentidos, e em cima do elevado: sem calçada ao lado, encosta na beirada da faixa da
## direita, e a conversa acontece ali mesmo.
func _tunel() -> void:
	for where: Vector3 in [Vector3(487, 4.4, -300), Vector3(481, 4.4, -300), Vector3(620, 7.6, -513)]:
		world.streamer.ensure_loaded(where)
		var c := await _stage(where, _find(func(_f: CarFile) -> bool: return true))
		if c == null or not await _pull_over(c, 100.0):
			return
		var p := c.position()
		var way := world.layout.way_at(p)
		_check(way != null and way.holds(p) and c.lane.right == null, "de %s: encostou em %s, fora da faixa da direita" % [where, p])
		_check(await _to_window(), "de %s: não deu para conversar em %s" % [where, p])
		_check(absf(player.global_position.y - world.layout.floor_at(player.global_position)) < 0.3, "Ventura não está no piso da via, em %s" % player.global_position)
		await _clean()


# ------------------------------------------------------------------ de moto

const CAR_WORDS := ["carro", "volante", "janela", "porta-luvas", "motorista", "cinto"]


## Uma moto cuja ficha não tem nada de errado.
func _good_rider() -> Dictionary:
	return _find(func(f: CarFile) -> bool: return f.complaint == "" and not f.late and f.licence == "em_dia" and not f.offers and not f.slow \
		and f.driver.issue.is_empty(), ["moto"])


## Quem pilota espera montado; com Ventura a pé por perto, desce para a calçada, deixa o capacete no banco e conversa de
## pé, cara a cara. No fim põe o capacete, monta e segue. Em nenhum momento se fala em carro com ele.
func _motociclista() -> void:
	var said: Array[String] = []
	var hear := func(_who: String, text: String, _s: float) -> void: said.append(text)
	EventBus.subtitle_bark.connect(hear)
	for where: Vector3 in [AVENUE, STREET, NARROW]:
		var c := await _stage(where, _good_rider(), Motorist.Habit.NO_LIGHTS)
		if c == null or not await _pull_over(c):
			await _clean()
			continue
		var stop := police.road.stop
		var npc := stop.npc
		var moto := stop.car as Motorcycle
		_check(moto != null and stop.rider != null, "não é uma moto")
		_check(npc.seating != null and npc.rig.has_helmet() and stop.npc_prompt(npc) == "", "não esperou montado e de capacete")
		_check(moto.stand < 0.01 and absf(moto.bank - Motorcycle.FOOT) < deg_to_rad(2.0), "montada: descanso %.2f, %.1f°" % [moto.stand, rad_to_deg(moto.bank)])
		said.append(stop.status_text())
		if not await _to_window():
			await _clean()
			continue
		said.append(stop.npc_prompt(npc) if stop.phase == TrafficStop.Phase.WAITING else "")
		_check(npc.seating == null and not npc.rig.has_helmet() and not npc.rig.is_holding_helmet(), "não desceu, ou ficou de capacete")
		_check(moto.stand > 0.99 and absf(moto.bank - Motorcycle.REST) < deg_to_rad(1.5), "não ficou no descanso: %.2f, %.1f°" % [moto.stand, rad_to_deg(moto.bank)])
		_check(moto._helmet != null and moto._helmet.visible, "o capacete não ficou no banco")
		var to := (player.global_position - npc.global_position) * Vector3(1, 0, 1)
		_check(to.length() > 0.8 and to.length() < 1.6, "conversam a %.2f m" % to.length())
		await _seconds(0.6)
		_check((-npc.global_transform.basis.z).angle_to(to) < 0.5 and (-player.global_transform.basis.z).angle_to(-to) < 0.5, "não estão de frente um para o outro")
		_check(not world.layout.is_carriageway(npc.global_position.x, npc.global_position.z), "conversa na pista (%s)" % npc.global_position)
		_check(player.rig.pose != "window" and not player.rig.reach.has("mao_d"), "Ventura se apoia numa janela que não existe (%s)" % player.rig.pose)
		_check(_acts().has("motivo") and _acts().has("documentos"), "escolhas: %s" % str(_acts()))
		await _choose("documentos")
		await _until(func() -> bool:
			DialogueManager.advance()
			return String(DialogueManager.current_line.get("stage", "")) == "papeis", 6.0)
		_check(npc.rig.has_prop("documento") and npc.rig.reach.has("mao_d") and player.rig.reach.has("mao_d"), "não estendeu os documentos")
		await _advance_to_choice()
		_check(not npc.rig.has_prop("documento") and player.rig.reach.is_empty(), "ficou com os documentos na mão")
		for l: Dictionary in stop.talk._lines.values():
			said.append(String(l.text))
			for o: Dictionary in l.get("choices", []):
				said.append(String(o.text))
		await _say("encerrar")
		for o: Dictionary in DialogueManager.current_line.choices:
			said.append(String(o.text))
		await _say("orientar" if _acts().has("orientar") else "liberar")
		await _until(func() -> bool: return stop.phase == TrafficStop.Phase.BACK and npc.seating != null, 8.0)
		_check(stop.phase == TrafficStop.Phase.BACK and npc.ride == moto, "não voltou para a moto")
		await _until(func() -> bool: return police.road.stop == null, 6.0)
		_check(moto.manned and not moto._helmet.visible, "saiu sem ninguém, ou deixou o capacete")
		await _check_gone(c)
		await _clean()
	EventBus.subtitle_bark.disconnect(hear)
	for t in said:
		for w: String in CAR_WORDS:
			_check(not t.to_lower().contains(w), "falou em %s com quem está de moto: '%s'" % [w, t])


## Retida, a moto fica no descanso e a pessoa vai a pé. E, a pedido, ela se afasta da moto: a conversa vira uma abordagem
## comum, alguns passos adiante, e depois ela volta e monta.
func _moto_fica() -> void:
	var late := _find(func(f: CarFile) -> bool: return f.complaint == "" and f.late and not f.offers and not f.slow, ["moto"])
	var c := await _talk_to(late)
	if c != null:
		var who := police.road.stop.npc
		await _say("documentos")
		await _end_with("reter")
		await _check_kept(c, "reteve", who)
		_check((c.body.awake as Motorcycle).stand > 0.99 if c.body.awake != null else true, "a moto retida não ficou no descanso")
	await _clean()
	c = await _talk_to(_good_rider(), Motorist.Habit.NONE, STREET)
	if c == null:
		return
	var stop := police.road.stop
	var npc := stop.npc
	await _say("descer")
	await _until(func() -> bool: return stop.phase == TrafficStop.Phase.ON_FOOT, 12.0)
	if not _check(stop.phase == TrafficStop.Phase.ON_FOOT and police.encounter != null, "a conversa não continuou na calçada (fase %d)" % stop.phase):
		return
	var off := npc.global_position.distance_to(stop.car.global_position)
	_check(off > 1.8 and off < 5.0 and not world.layout.is_carriageway(npc.global_position.x, npc.global_position.z), "afastou-se %.1f m, para %s" % [off, npc.global_position])
	_near(npc)
	await _seconds(0.4)
	police.encounter.talk()
	await _advance_to_choice()
	await _say("liberar")
	await _say("liberar_gentil")
	await _until(func() -> bool: return police.road.stop == null, 22.0)
	await _check_gone(c)


## Interrompida em cada momento: ninguém fica preso, e a moto segue com quem a pilota.
func _moto_interrompe() -> void:
	var guests := session.crowd.guests.size()
	for moment in 6:
		var c := await _stage(AVENUE, _good_rider())
		if c == null or not await _pull_over(c):
			continue
		var stop := police.road.stop
		if moment == 1:                        # descendo
			session.driving.leave()
			await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 8.0)
			player.global_position = stop.car.door_point(0) + stop.car.global_transform.basis.z * 3.0
			await _until(func() -> bool: return stop.npc.seating != null and stop.npc.seating.leaving, 3.0)
			await _seconds(0.5)
		elif moment >= 2 and not await _to_window():
			continue
		elif moment == 3:                      # os papéis na mão
			await _choose("documentos")
			await _until(func() -> bool:
				DialogueManager.advance()
				return String(DialogueManager.current_line.get("stage", "")) == "papeis", 6.0)
		elif moment == 4:                      # afastando-se
			await _say("descer")
			await _seconds(0.6)
		elif moment == 5:                      # montando de novo
			await _end_with("liberar")
			await _until(func() -> bool: return stop.npc != null and stop.npc.seating != null, 8.0)
			await _seconds(0.4)
		police.reset()
		await _seconds(0.5)
		_check(police.is_idle() and police.road.stop == null and not DialogueManager.is_active(), "momento %d: a parada continua" % moment)
		_check(session.crowd.guests.size() == guests, "momento %d: sobrou gente da cena" % moment)
		_check(not c.tended and (c.trip == null or not c.trip.needed) and (c.body.awake == null or c.body.awake.manned), "momento %d: a moto ficou presa, ou sem ninguém" % moment)
		_check(_is_free(), "momento %d: Ventura ficou preso (%s, %s)" % [moment, player.rig.pose, player.rig.reach])
		await _clean()


# ------------------------------------------------------------------ na borda do mapa

## Rua que sai do mapa, além de uma parede: quem já está nela não recebe a ordem. Quem ia para lá e a recebe antes muda
## de caminho; sem outro, encosta onde Ventura ainda alcança.
func _borda() -> void:
	var ends := traffic.net.lanes.filter(func(l: RoadNetwork.Lane) -> bool: return l.edge == 1 and l.right == null)
	_check(ends.size() >= 2, "só %d ruas saem do mapa" % ends.size())
	for l: RoadNetwork.Lane in ends:
		_check(_walkable(l.at(l.inside)) and (l.inside + 6.0 > l.length or not _walkable(l.at(l.inside + 6.0))), "a faixa %d não acaba na borda: %.0f de %.0f m" % [l.id, l.inside, l.length])
		world.streamer.ensure_loaded(l.at(0.0))
		for way: RoadNetwork.Lane in l.prev:
			await _leaving(way, l, false)
			if way.turn == RoadNetwork.Turn.STRAIGHT:
				await _leaving(way, l, true)
		traffic.enabled = false
		traffic.restart()
		var gone := traffic.spawn("sedan", l, 8.0)
		_check(gone == null or not police.road.watch.can_stop(gone), "quem já sai do mapa ainda recebe a ordem")
		await _clean()


## Um carro a caminho da saída `l` pela conversão `way` recebe a ordem na rua de antes ou, com `late`, já no cruzamento.
func _leaving(way: RoadNetwork.Lane, l: RoadNetwork.Lane, late: bool) -> void:
	var c := await _stage(way.prev[0].at(200.0), _find(func(_f: CarFile) -> bool: return true))
	if c == null:
		return
	_check(police.road.watch.can_stop(c), "não dá para mandar parar na faixa %d" % c.lane.id)
	c.route.assign([way, l])
	for i in 700:
		if not late or c.lane == way:
			break
		await _drive_on(0.1)
		if c.lane.junction == null and not c.route.has(l):
			c.route.assign([way, l])
	_check(not late or c.lane == way, "não chegou ao cruzamento (faixa %d, %s)" % [c.lane.id, c.why])
	if await _pull_over(c, 60.0):
		_check(_walkable(c.position() + c.forward() * (c.half.y + 0.5)), "parou fora do mapa: a %.1f de %.1f m, faixa %d" % [c.s, c.lane.inside, c.lane.id])
		_check((c.lane == l) == (late or not way.prev[0].goes_on), "parou na faixa %d, e a que sai do mapa é a %d" % [c.lane.id, l.id])
		_check(await _to_window(), "não dá para chegar à janela")
	await _clean()


## Dentro das paredes da borda do mapa.
func _walkable(p: Vector3) -> bool:
	return world.layout.regions.any(func(r: CityLayout.Region) -> bool: return r.bounds.has_point(Vector2(p.x, p.z)))
