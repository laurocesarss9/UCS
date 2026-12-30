extends "res://tests/game_test.gd"
## Economia: a carteira que vai com a carreira, o soldo que só depende do tempo e da patente, quando ele entra, o que se
## compra conversando com quem atende, e a conta do dinheiro aceito numa parada (a oferta em si é do stop_test).
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/economy_test.tscn [-- _carteira _turno ...]

const CASES := ["_carteira", "_turno", "_espera", "_honesto", "_balcoes", "_vitrine", "_lanche", "_curativo", "_recusas", "_ocupado", "_recepcao",
	"_propina", "_retido", "_devolve", "_historia"]
const CHAPTER := "m01_boa_mare"

var notices: Array[String] = []


func _ready() -> void:
	tag = "economia"
	var only := OS.get_cmdline_user_args()
	if not await _start_shift(9.0):
		return
	session.traffic.set_physics_process(false)
	EventBus.notification_requested.connect(func(text: String, _kind: String) -> void: notices.append(text))
	for test: String in CASES:
		if only.is_empty() or only.has(test):
			var t0 := Time.get_ticks_msec()
			_fresh()
			await call(test)
			print("· %s: %.1f s" % [test, (Time.get_ticks_msec() - t0) / 1000.0])
	_finish()


## Carreira nova, ninguém na conversa nem no rádio, turno recém-começado e o relógio da cidade parado (new_shift o solta).
func _fresh(xp: int = 0) -> void:
	police.reset()
	world.time_of_day.paused = true
	GameState.reset()
	GameState.xp = xp
	notices.clear()


## Falta `left` segundos para fechar `shifts` turnos.
func _almost(left: float, shifts: int = 1) -> void:
	GameState.duty_time = Payroll.SHIFT * shifts - left


func _saved(slot: int) -> Dictionary:
	return SaveSystem.read_save(slot).get("game_state", {})


# ------------------------------------------------------------------ a carteira

## Quem começa, e quem abre uma partida de antes do dinheiro, tem o saldo inicial; depois ele vai e volta com a carreira.
func _carteira() -> void:
	_check(GameState.money == GameState.OPENING_MONEY and GameState.duty_time == 0.0, "carreira nova começa com %d" % GameState.money)
	GameState.from_dict({"xp": 900.0, "service": {}})
	_check(GameState.money == GameState.OPENING_MONEY, "partida de antes do dinheiro abre com %d" % GameState.money)
	_check(not GameState.spend(GameState.money + 1) and GameState.money == GameState.OPENING_MONEY, "gastou mais do que tinha")
	_check(not GameState.spend(-50) and GameState.money == GameState.OPENING_MONEY, "gastar um valor negativo deu dinheiro")
	GameState.earn(-50)
	_check(GameState.money == GameState.OPENING_MONEY, "receber um valor negativo tirou dinheiro")
	_check(GameState.spend(GameState.money) and GameState.money == 0, "não deixou gastar tudo")
	GameState.earn(1234)
	GameState.duty_time = 400.0
	SaveSystem.save_game(SaveSystem.SHIFT)
	session.new_shift()
	_check(GameState.money == 1234, "a carteira não voltou no plantão seguinte (%d)" % GameState.money)
	_check(absf(GameState.duty_time - 400.0) < 1.0, "o turno pela metade se perdeu (%.0f s)" % GameState.duty_time)
	GameState.money = 0
	GameState.from_dict(GameState.to_dict())
	_check(GameState.money == 0, "quem gastou tudo ganhou o saldo inicial de novo (%d)" % GameState.money)
	for pair: Array in [[0, "R$ 0"], [40, "R$ 40"], [1250, "R$ 1.250"], [1234567, "R$ 1.234.567"], [-40, "−R$ 40"]]:
		_check(Util.money(pair[0]).replace("\u00a0", " ") == pair[1], "%d se escreve '%s'" % [pair[0], Util.money(pair[0])])
	# rejogar um capítulo volta à carteira de antes dele, e uma campanha nova não herda a da anterior
	GameState.money = 77
	GameState.keep_milestone(session.MAIN_MISSION)
	GameState.money = 5000
	SaveSystem.save_game(SaveSystem.CAMPAIGN)
	session.play_chapter(CHAPTER)
	_check(GameState.money == 77, "rejogando o capítulo, a carteira é a de antes dele (%d)" % GameState.money)
	session.new_game()
	_check(GameState.money == GameState.OPENING_MONEY, "campanha nova começa com %d" % GameState.money)
	MissionManager.reset()
	session.new_shift()
	SaveSystem.delete_save(SaveSystem.CAMPAIGN)
	SaveSystem.delete_save(SaveSystem.SHIFT)
	await _seconds(1.0)


# ------------------------------------------------------------------ o turno

## Fechado o turno, entra o soldo da patente: nem antes, nem duas vezes, com aviso, registro e a carreira salva.
func _turno() -> void:
	for r: Dictionary in GameState.RANKS:
		_fresh(int(r.xp))
		var before := GameState.money
		_almost(2.0)
		await _seconds(1.0)
		_check(GameState.money == before, "%s: o soldo entrou antes da hora" % r.name)
		await _until(func() -> bool: return GameState.money != before, 3.0)
		_check(GameState.money == before + int(r.pay), "%s: recebeu %d, e o soldo é %d" % [r.name, GameState.money - before, r.pay])
		_check(GameState.duty_time < 5.0, "%s: o turno seguinte não começou do zero (%.0f s)" % [r.name, GameState.duty_time])
		_check(notices.any(func(n: String) -> bool: return n.begins_with("Soldo de %s: " % r.name) and n.contains(Util.money(int(r.pay)))),
			"%s: a tela não avisou (%s)" % [r.name, notices])
		_check(police.radio_net.is_busy(), "%s: a Central não falou nada" % r.name)
		_check(GameState.service_total("turnos") == 1, "%s: %d turnos na folha" % [r.name, GameState.service_total("turnos")])
		await _seconds(1.5)
		_check(GameState.money == before + int(r.pay), "%s: o mesmo turno foi pago duas vezes" % r.name)
		_check(int(_saved(SaveSystem.SHIFT).get("money", -1)) == GameState.money, "%s: a carteira não foi salva na hora" % r.name)
	# parado na pausa, ou fora de uma partida, o tempo não corre
	_fresh()
	get_tree().paused = true
	await get_tree().create_timer(2.0, true, false).timeout
	get_tree().paused = false
	_check(GameState.duty_time < 0.5, "o turno andou com o jogo em pausa (%.1f s)" % GameState.duty_time)
	session.playing = false
	await _seconds(1.0)
	session.playing = true
	_check(GameState.duty_time < 0.5, "o turno andou no menu principal (%.1f s)" % GameState.duty_time)


## O pagamento não fala por cima de nada: espera a conversa, a ocorrência, o chamado e a missão. O tempo segue contando, e
## os turnos fechados numa missão entram juntos no fim dela.
func _espera() -> void:
	var before := GameState.money
	var who: NPC = await _somebody()
	var e := await _stop(who)
	_almost(-1.0)
	await _seconds(1.5)
	_check(e != null and GameState.money == before, "o soldo entrou no meio de uma abordagem")
	police.encounter.cancel()
	DialogueManager.stop()
	who.set_present(false)
	await _until(func() -> bool: return GameState.money != before, 3.0)
	_check(GameState.money == before + GameState.rank_pay(), "encerrada a abordagem, o soldo não entrou")

	_fresh()
	before = GameState.money
	police.calls.enabled = true
	_check(police.calls.offer("som_alto") or police.calls.offer("discussao"), "a Central não achou chamado para oferecer")
	_almost(-1.0)
	await _seconds(1.5)
	_check(police.calls.state == CallDirector.State.OFFER and GameState.money == before, "o soldo falou por cima do chamado")
	police.calls.cancel()
	police.calls.enabled = false
	await _until(func() -> bool: return GameState.money != before, 12.0)
	_check(GameState.money == before + GameState.rank_pay(), "sem o chamado, o soldo não entrou")

	_fresh()
	session.play_chapter(CHAPTER)
	await _seconds(0.5)
	session.cinematics.skip()
	await _until(func() -> bool: return player.control_enabled, 4.0)
	before = GameState.money
	_almost(Payroll.SHIFT * 0.5, 3)
	var at := GameState.duty_time
	await _seconds(2.0)
	_check(MissionManager.is_active() and GameState.duty_time > at + 1.5, "na missão, o tempo de serviço parou")
	_check(GameState.money == before, "o soldo entrou no meio da missão")
	MissionManager.reset()
	notices.clear()
	await _until(func() -> bool: return GameState.money != before, 6.0)
	_check(GameState.money == before + 2 * GameState.rank_pay(), "os dois turnos da missão renderam %d" % (GameState.money - before))
	_check(GameState.service_total("turnos") == 2, "%d turnos na folha, e fechou 2" % GameState.service_total("turnos"))
	_check(absf(GameState.duty_time - Payroll.SHIFT * 0.5) < 8.0, "o meio turno que sobrou virou %.0f s" % GameState.duty_time)
	session.new_shift()
	SaveSystem.delete_save(SaveSystem.CAMPAIGN)
	SaveSystem.delete_save(SaveSystem.SHIFT)
	await _seconds(1.0)


func _somebody() -> NPC:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var f := PersonFile.passerby(int(rng.randi()), Appearance.random(rng, "centro"), "centro", world.layout)
	var n := police.crowd.borrow(f.appearance, "centro")
	n.person = f
	n.person_seed = f.seed
	n.place(player.global_position + Vector3(0, 0, 3.0), 0.0)
	await _seconds(0.3)
	return n


# ------------------------------------------------------------------ o comércio

## O primeiro ponto de venda deste tipo, com alguém atendendo.
func _open_stall(key: String) -> NPC:
	var n: NPC = await StallFinder.open(session, key)
	if n == null:
		_fail("ninguém atendendo em '%s'" % key)
	return n


## Pede `item` a quem atende e deixa a conversa acabar. Devolve a fala que respondeu: "vende", "caro", "cheio" ou "bolso".
func _buy(n: NPC, item: String) -> String:
	session.shopping.npc_interacted(n, player)
	await _advance_to_choice()
	var next := ""
	for c: Dictionary in DialogueManager.current_line.get("choices", []):
		if c.act == item:
			next = c.next
	await _choose(item)
	await _advance_to_end()
	await _seconds(0.1)
	return next


## O que está escrito na aba da carreira do caderno.
func _notebook() -> String:
	ui.mission_log.refresh()
	return "\n".join(ui.mission_log._career.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))


## Acaba logo com o que Ventura tem na mão: sai correndo, e volta para onde estava.
func _swallow() -> void:
	var at := player.global_position
	var yaw := player.rotation.y
	_run(true)
	await _until(func() -> bool: return player.sprinting, 1.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_run(false)
	player.put(at, yaw)


func _run(on: bool) -> void:
	player.use_input_override = on
	player.input_override = Vector2(0.0, -1.0) if on else Vector2.ZERO
	if on:
		Input.action_press("sprint")
	else:
		Input.action_release("sprint")


## Em cada tipo de balcão, tudo o que ele vende: o botão convida, a conversa mostra preço e carteira, sai exatamente o preço,
## a tela avisa, a carreira é salva e o que se comprou aparece na mão, rende o que promete e acaba.
func _balcoes() -> void:
	var sold: Dictionary = PoliceText.node("comercio/balcoes")
	var catalog: Dictionary = PoliceText.node("comercio/itens")
	for key: String in sold:
		_fresh()
		var n: NPC = await _open_stall(key)
		if n == null:
			continue
		var it := player.interactor.current
		_check(it != null and it.get_parent() == n and it.get_prompt() == sold[key].pedir, "%s: o botão diz '%s'" % [key, it.get_prompt() if it != null else ""])
		for o: Dictionary in sold[key].get("itens", []):
			var item: Dictionary = catalog[o.item]
			if item.has("servico"):                  # o que a oficina faz no carro é com o workshop_test
				continue
			var where := "%s, %s" % [key, o.item]
			GameState.money = 100
			GameState.fed_time = 0.0
			GameState.spare_kits = 0
			notices.clear()
			var carried := GameState.inventory.duplicate()
			_check(player.interactor.try_interact() and DialogueManager.active_id == Shopping.TALK, "%s: o botão não abriu a conversa" % where)
			await _advance_to_choice()
			var line := DialogueManager.current_line
			var price := Util.money(int(o.preco))
			_check(String(line.note).contains(Util.money(100)), "%s: a conversa não mostra a carteira ('%s')" % [where, line.note])
			_check((line.choices as Array).size() <= DialogueBox.MAX_CHOICES and line.choices.any(func(c: Dictionary) -> bool:
				return c.act == o.item and String(c.text).begins_with("%s · %s" % [item.nome, price])), "%s: sem o preço nas escolhas" % where)
			await _choose(o.item)
			_check(GameState.money == 100 - int(o.preco), "%s: saíram %d, e custa %d" % [where, 100 - GameState.money, o.preco])
			await _advance_to_end()
			await _seconds(0.15)
			_check(notices.size() == 1 and notices[0] == "%s: −%s" % [item.nome, price], "%s: a tela avisou %s" % [where, notices])
			_check(GameState.inventory == carried, "%s: foi parar entre os objetos da carreira: %s" % [where, GameState.inventory])
			_check(int(_saved(SaveSystem.SHIFT).get("money", -1)) == GameState.money, "%s: a compra não foi salva" % where)
			_check(absf(GameState.fed_time - 60.0 * float(item.get("folego", 0))) < 1.0, "%s: rende %.0f s" % [where, GameState.fed_time])
			_check(GameState.spare_kits == int(item.get("kit", 0)), "%s: %d no bolso" % [where, GameState.spare_kits])
			await _after(where, item)
			await _until(func() -> bool: return player.interactor.current == n.interactable and n._prompt() == sold[key].pedir, 2.0)


## O que se vê depois de comprar `item`: a refeição passa no escuro; o resto fica na mão até acabar.
func _after(where: String, item: Dictionary) -> void:
	if item.has("pausa"):
		var h := world.time_of_day.hour
		await _until(func() -> bool: return not player.control_enabled, 1.0)
		_check(not player.control_enabled, "%s: comeu de pé, andando" % where)
		await _until(func() -> bool: return player.control_enabled, 4.0)
		_check(player.control_enabled, "%s: a refeição não acabou" % where)
		_check(absf(world.time_of_day.hour - h - float(item.pausa)) < 0.001, "%s: o relógio andou %.3f h" % [where, world.time_of_day.hour - h])
		await _seconds(1.0)
		return
	var prop := "jornal" if item.has("le") else String(item.get("mao", ""))
	if prop == "":
		return
	_check(player.rig.has_prop(prop) and player.rig.pose == ("read" if item.has("le") else "snack"), "%s: nada na mão (%s)" % [where, player.rig.pose])
	_check(player.control_enabled, "%s: ficou preso no balcão" % where)
	await _swallow()
	_check(not player.rig.has_prop(prop) and player.rig.pose == "idle", "%s: correu com ele na mão" % where)


# ------------------------------------------------------------------ o que se escolhe vendo

## Roupa, corte e barba: a conversa diz de quanto a quanto custam e leva à tela, com o que aquela loja tem. Sem dinheiro
## não se leva nada. Paga, a roupa vai para o armário da base ou, de folga, no corpo; o corte e a barba, na hora. Quem
## atende se despede, e nada disso existe no meio de um chamado.
func _vitrine() -> void:
	var closet := session.wardrobe
	var opened: Array[Dictionary] = []
	var heard: Array[String] = []
	var note := func(place: Dictionary) -> void: opened.append(place)
	var ear := func(_who: String, text: String, _s: float) -> void: heard.append(text)
	closet.opened.connect(note)
	EventBus.subtitle_bark.connect(ear)
	for key in ShopLayout.STYLE:
		_fresh()
		closet.dress()
		var stall: Dictionary = PoliceText.node("comercio/balcoes/" + key)
		var n: NPC = await _open_stall(key)
		if n == null:
			continue
		for show: Dictionary in stall.mostra:
			var kind: String = show.o_que
			var where := "%s, %s" % [key, kind]
			var goods: Array = (Wardrobe.data()[kind] as Array).filter(func(it: Dictionary) -> bool: return it.get("loja", key) == key)
			opened.clear()
			_check(player.interactor.try_interact() and DialogueManager.active_id == Shopping.TALK, "%s: o botão não abriu a conversa" % where)
			await _advance_to_choice()
			var prices: Array = goods.map(func(it: Dictionary) -> int: return int(it.preco))
			var said: Array = DialogueManager.current_line.choices.filter(func(c: Dictionary) -> bool: return c.act == kind)
			_check(said.size() == 1 and str(said[0].text) == "%s · de %s a %s" % [show.texto, Util.money(prices.min()), Util.money(prices.max())], "%s: a escolha diz %s" % [where, said])
			await _choose(kind)
			await _advance_to_end()
			await _seconds(0.1)
			if not _check(opened.size() == 1 and opened[0].shop == key and opened[0].kind == kind and player.control_enabled, "%s: a tela não abriu (%s)" % [where, opened]):
				continue
			var place := opened[0]
			var sheets := closet.sheets(place)
			_check(sheets.map(func(s: Dictionary) -> String: return s.id) == goods.map(func(it: Dictionary) -> String: return it.id), "%s: na tela, %s" % [where, sheets.map(func(s: Dictionary) -> String: return s.id)])
			_check(sheets.all(func(s: Dictionary) -> bool: return s.close == (kind != Wardrobe.CLOTHES) and not (s.look.extras as Array).has("helmet") and s.look.outfit != "tactical"), "%s: a tela não deixa ver o que se compra" % where)
			# falta um real
			var want: Dictionary = goods.back()
			GameState.money = int(want.preco) - 1
			_check(str(closet.sheets(place).back().why_not).contains(Util.money(1)), "%s: com um real a menos, a tela diz '%s'" % [where, closet.sheets(place).back().why_not])
			await closet.take(kind, want.id, place)
			_check(GameState.money == int(want.preco) - 1 and Wardrobe.chosen(kind).id != want.id and not (GameState.look.armario as Array).has(want.id), "%s: levou sem pagar" % where)
			# de farda, com o dinheiro contado
			GameState.money = int(want.preco)
			notices.clear()
			heard.clear()
			var hour := world.time_of_day.hour
			await closet.take(kind, want.id, place)
			await _seconds(0.2)
			var spent := fposmod(world.time_of_day.hour - hour, 24.0)
			_check(GameState.money == 0 and notices.size() == 1 and notices[0].begins_with("%s: %s" % [want.nome, Util.money(-int(want.preco))]), "%s: ficou com %d, e a tela avisou %s" % [where, GameState.money, notices])
			_check(stall.vende.any(func(t: String) -> bool: return heard.any(func(h: String) -> bool: return h.begins_with(t.get_slice("{", 0)))), "%s: quem atende não se despediu (%s)" % [where, heard])
			_check(_saved(SaveSystem.SHIFT).get("look", {}) == GameState.look and int(_saved(SaveSystem.SHIFT).money) == 0, "%s: a compra não foi salva" % where)
			GameState.money = 1000
			_check(closet.sheets(place).back().why_not != "", "%s: dá para pagar de novo pela mesma coisa" % where)
			await closet.take(kind, want.id, place)
			_check(GameState.money == 1000, "%s: pagou de novo pela mesma coisa" % where)
			if kind == Wardrobe.CLOTHES:
				_check(GameState.look.armario == [want.id] and Wardrobe.worn() == Wardrobe.UNIFORM and spent == 0.0, "%s: de farda, saiu vestindo '%s' (%s, %.2f h)" % [where, Wardrobe.worn(), GameState.look, spent])
				_check(closet.sheets({}).any(func(s: Dictionary) -> bool: return s.id == want.id and s.why_not == ""), "%s: não apareceu no armário" % where)
				# de folga, sai com ela no corpo
				await closet.change(Wardrobe.data()[kind][0].id)
				hour = world.time_of_day.hour
				await closet.take(kind, goods[0].id, place)
				_check(Wardrobe.worn() == goods[0].id and player.rig.appearance.top == goods[0].veste.top, "%s: de folga, está vestindo '%s'" % [where, Wardrobe.worn()])
				_check(absf(world.time_of_day.hour - hour - Wardrobe.CHANGE) < 0.001 and GameState.money == 1000 - int(goods[0].preco), "%s: de folga, ficou com %d" % [where, GameState.money])
				await closet.change(Wardrobe.UNIFORM)
				police.radio_net.clear()
			else:
				var part := "hair" if kind == Wardrobe.HAIR else "facial_hair"
				_check(Wardrobe.chosen(kind).id == want.id and player.rig.appearance[part] == want.veste[part] and player.rig.appearance.outfit == "tactical", "%s: ficou como antes: %s" % [where, player.rig.appearance])
				_check(absf(spent - Wardrobe.CHAIR) < 0.001, "%s: o relógio andou %.2f h" % [where, spent])
				_check(police.partner.talk.is_about_to("visual/" + str(want.id)), "%s: Pacheco não vai reparar" % where)
			await _seconds(3.0)
			_check(player.interactor.current == n.interactable and n._prompt() == stall.pedir, "%s: depois da compra, o botão não voltou ('%s')" % [where, n._prompt()])
		# com um chamado aberto, é só alguém no balcão
		police.calls.offer()
		await _seconds(0.4)
		_check(police.calls.state != CallDirector.State.QUIET and session.shopping.stall_of(n) == "" and n._prompt() != stall.pedir, "%s: com um chamado tocando, o botão diz '%s'" % [key, n._prompt()])
		police.calls.cancel()
		police.radio_net.clear()
	closet.opened.disconnect(note)
	EventBus.subtitle_bark.disconnect(ear)
	_fresh()
	closet.dress()


# ------------------------------------------------------------------ o que se come

## Quem comeu corre mais: o disparo cansa menos por tantos minutos a pé, e só a pé. O que sobra volta com a carreira.
func _lanche() -> void:
	var n: NPC = await _open_stall("padaria")
	_check(await _buy(n, "pao_na_chapa") == "vende", "a padaria não vendeu o pão")
	var secs := float(PoliceText.node("comercio/itens/pao_na_chapa").segundos)
	await _seconds(secs - 1.0)
	_check(player.rig.has_prop("pao"), "o pão sumiu antes da hora")
	await _seconds(1.5)
	_check(not player.rig.has_prop("pao") and player.rig.pose == "idle", "o pão não acabou nunca")
	var tired: Array[float] = []
	for fed: bool in [false, true]:
		GameState.fed_time = 300.0 if fed else 0.0
		player.teleport(GameSession.SHIFT_START, PI * 0.5)
		player.stamina = Player.MAX_STAMINA
		_run(true)
		await _until(func() -> bool: return player.sprinting and Vector2(player.velocity.x, player.velocity.z).length() > 4.5, 2.0)
		var had := player.stamina
		await _seconds(1.5)
		tired.append(had - player.stamina)
		_run(false)
		await _seconds(0.5)
	_check(tired[0] > 15.0 and absf(tired[1] / tired[0] - Shopping.FED_EFFORT) < 0.05, "correndo, cansou %.1f sem comer e %.1f depois de comer" % [tired[0], tired[1]])
	# gasta-se a pé; parado numa conversa ou ao volante, não
	GameState.fed_time = 200.0
	await _seconds(2.0)
	_check(absf(GameState.fed_time - 198.0) < 0.3, "em 2 s a pé, foram %.1f s" % (200.0 - GameState.fed_time))
	var car := session.entities.vehicle(GameSession.SHIFT_CAR)
	player.teleport(car.door_point(0) + Vector3(0, 0.05, -0.6), PI)
	await _seconds(0.4)
	session.driving.enter(car)
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 5.0)
	var left := GameState.fed_time
	await _seconds(1.5)
	_check(session.driving.phase == Driving.Phase.DRIVING and GameState.fed_time == left, "ao volante, gastou %.1f s" % (left - GameState.fed_time))
	session.driving.abandon()
	await _seconds(0.5)
	# salvo com a carreira, e uma partida de antes disso abre em jejum
	GameState.fed_time = 432.0
	GameState.from_dict(GameState.to_dict())
	_check(GameState.fed_time == 432.0, "o que se comeu se perdeu ao salvar (%.0f)" % GameState.fed_time)
	GameState.from_dict({"xp": 10})
	_check(GameState.fed_time == 0.0 and GameState.spare_kits == 0, "partida antiga abriu com %.0f s e %d curativos" % [GameState.fed_time, GameState.spare_kits])
	GameState.fed_time = 1.0
	await _seconds(1.4)
	_check(GameState.fed_time == 0.0 and player.breath == 1.0, "acabou, e o fôlego continua melhor (%.2f)" % player.breath)


## O curativo da farmácia vai no bolso, é usado depois dos da base e a base não o repõe nem tira.
func _curativo() -> void:
	var g := police.gunplay
	var n: NPC = await _open_stall("farmacia")
	for k in Shopping.POCKET + 1:
		GameState.money = 100
		var said := await _buy(n, "curativo_de_bolso")
		_check(said == ("vende" if k < Shopping.POCKET else "bolso"), "%dº curativo: '%s'" % [k + 1, said])
		_check(GameState.money == (55 if k < Shopping.POCKET else 100), "%dº curativo: ficou com %d" % [k + 1, GameState.money])
	_check(GameState.spare_kits == Shopping.POCKET, "%d no bolso, e cabem %d" % [GameState.spare_kits, Shopping.POCKET])
	_check(_notebook().contains("No bolso: %d curativos" % Shopping.POCKET), "o caderno não mostra o que vai no bolso: %s" % _notebook())
	var base := int(Arsenal.kit().quantidade)
	g.kits = base
	for k in base + Shopping.POCKET:
		_check(g.kit_count() == base + Shopping.POCKET - k, "antes do %dº, restavam %d" % [k + 1, g.kit_count()])
		player.health = 20.0
		player._regen_delay = 99.0
		_check(g.heal(), "não deu para usar o %dº curativo" % (k + 1))
		await _until(func() -> bool: return g.healing <= 0.0, 5.0)
		_check(player.health > 60.0, "o %dº curativo não curou (%.0f)" % [k + 1, player.health])
		_check(g.kits == maxi(0, base - k - 1), "usou o do bolso com %d da base sobrando" % g.kits)
	player.health = 20.0
	_check(not g.heal() and GameState.spare_kits == 0, "sem nenhum, ainda curou")
	player.heal()
	GameState.spare_kits = 1
	g.restock()
	_check(g.kits == base and GameState.spare_kits == 1, "a base mexeu no bolso: %d e %d" % [g.kits, GameState.spare_kits])
	GameState.from_dict(GameState.to_dict())
	_check(GameState.spare_kits == 1, "o curativo comprado se perdeu ao salvar")


# ------------------------------------------------------------------ o que não vende

## Sem dinheiro, sem fome ou só passando para dar um alô: nada sai da carteira. E o que foi pago antes de a conversa ser
## cortada está comprado.
func _recusas() -> void:
	var n: NPC = await _open_stall("botequim")
	var heard: Array[String] = []
	var ear := func(_who: String, text: String, _s: float) -> void: heard.append(text)
	EventBus.subtitle_bark.connect(ear)
	GameState.money = 7
	_check(await _buy(n, "bolinho_de_bacalhau") == "caro" and GameState.money == 7 and GameState.fed_time == 0.0, "com 7, comprou o de 8 (ficou com %d)" % GameState.money)
	_check(heard.is_empty(), "recusou, e ainda puxou outro assunto: %s" % [heard])
	_check(player.rig.pose == "idle", "não comprou, e ficou com a pose de quem come")
	GameState.money = 8
	_check(await _buy(n, "bolinho_de_bacalhau") == "vende" and GameState.money == 0, "com 8, não levou o de 8 (ficou com %d)" % GameState.money)
	await _swallow()
	GameState.money = 50
	GameState.fed_time = Shopping.FED_MAX - 10.0
	_check(await _buy(n, "agua_mineral") == "cheio" and GameState.money == 50, "satisfeito, pagou assim mesmo (ficou com %d)" % GameState.money)
	GameState.fed_time = Shopping.FED_MAX - 200.0
	_check(await _buy(n, "caldo_de_feijao") == "vende" and GameState.fed_time <= Shopping.FED_MAX, "passou do máximo: %.0f s" % GameState.fed_time)
	await _swallow()
	GameState.money = 50
	GameState.fed_time = 0.0
	heard.clear()
	await _buy(n, Shopping.HELLO)
	_check(GameState.money == 50 and not heard.is_empty(), "um alô custou %d ou ficou sem resposta (%s)" % [50 - GameState.money, heard])
	EventBus.subtitle_bark.disconnect(ear)
	await _seconds(2.6)
	session.shopping.npc_interacted(n, player)
	await _advance_to_choice()
	DialogueManager.stop()
	await _seconds(0.2)
	_check(GameState.money == 50 and GameState.fed_time == 0.0, "conversa cortada antes de pedir, e pagou")
	notices.clear()
	session.shopping.npc_interacted(n, player)
	await _advance_to_choice()
	await _choose("caldo_de_feijao")
	DialogueManager.stop()
	await _seconds(0.2)
	_check(GameState.money == 38 and GameState.fed_time > 500.0 and notices.size() == 1, "pagou, a conversa caiu e ficou sem (%d, %.0f s, %s)" % [
		GameState.money, GameState.fed_time, notices])
	_check(player.rig.pose == "idle" and player.control_enabled, "conversa cortada, e Ventura ficou preso")


## Com Ventura ocupado, quem atende volta a ser só alguém no balcão: durante uma abordagem, de arma na mão e comendo. Numa
## missão se compra, mas ninguém senta para almoçar; e quem tem uma conversa da missão para ter, tem ela.
func _ocupado() -> void:
	var n: NPC = await _open_stall("botequim")
	var asks := func() -> bool: return n.scene == session.shopping and n._prompt() == String(session.shopping.stall("botequim").pedir)
	_check(asks.call(), "livre, o balcão não atende")
	police.gunplay.draw()
	await _seconds(0.6)
	_check(not asks.call() and n.scene == null, "de arma na mão, o balcão ainda chama")
	police.gunplay.holster()
	await _seconds(0.6)
	_check(asks.call(), "guardada a arma, o balcão não voltou")
	var who: NPC = await _somebody()
	police.start_encounter(who)
	await _seconds(0.4)
	_check(n.scene == null and police.encounter != null, "no meio de uma abordagem, o balcão segue como vendedor (não poderia dizer por onde alguém fugiu)")
	police.encounter.cancel()
	who.set_present(false)
	DialogueManager.stop()
	await _seconds(0.4)
	await _buy(n, "caldo_de_feijao")
	_check(player.rig.pose == "snack" and not session.shopping.can_shop() and n._prompt() != String(session.shopping.stall("botequim").pedir), "com a boca cheia, já pede outro")
	await _swallow()
	_check(session.shopping.offers("botequim").any(func(o: Dictionary) -> bool: return o.id == "prato_feito"), "no plantão, falta o prato feito")
	police.calls.enabled = true
	_check(police.calls.offer("som_alto") or police.calls.offer("discussao"), "a Central não achou chamado para oferecer")
	_check(not session.shopping.offers("botequim").any(func(o: Dictionary) -> bool: return o.id == "prato_feito"), "chamado na linha, e sentou para almoçar")
	police.calls.cancel()
	police.calls.enabled = false
	# a feira do Capítulo 1: Marlene tem a conversa da missão; sem ela, vende
	_fresh()
	var marlene := WorldRegistry.get_entity("npc_marlene") as NPC
	_check(session.shopping.stall_of(marlene) == "marlene", "Marlene não vende no plantão livre")
	session.play_chapter("m02_dois_pesos")
	await _seconds(0.5)
	session.cinematics.skip()
	await _until(func() -> bool: return player.control_enabled, 4.0)
	_check(MissionManager.is_active() and not session.shopping.offers("botequim").any(func(o: Dictionary) -> bool: return o.id == "prato_feito"), "na missão, sentou para almoçar")
	n = await _open_stall("padaria")
	GameState.money = 50
	_check(await _buy(n, "pao_na_chapa") == "vende" and GameState.money == 43, "no meio da missão, a padaria não vendeu (ficou com %d)" % GameState.money)
	_check(int(_saved(SaveSystem.CAMPAIGN).get("money", -1)) != 43, "a compra salvou a missão pela metade")
	await _swallow()
	MissionManager._enter_objective(MissionManager._index_of("marlene"))
	await _seconds(0.3)
	_check(MissionManager.get_dialogue_for("npc_marlene") != "" and session.shopping.stall_of(marlene) == "", "Marlene quis vender no meio da conversa da missão")
	MissionManager.reset()
	session.new_shift()
	SaveSystem.delete_save(SaveSystem.CAMPAIGN)
	await _seconds(1.0)


# ------------------------------------------------------------------ como o balcão recebe

## A reputação na comunidade muda a recepção, a da imprensa muda a manchete, e o pastel que a história deu de presente não
## se cobra.
func _recepcao() -> void:
	var talk: Dictionary = PoliceText.node("comercio/falas")
	var papers: Dictionary = PoliceText.node("comercio/manchetes")
	var n: NPC = await _open_stall("padaria")
	var f := police.person_for(n)
	for side: Array in [[0, ""], [Shopping.NOTICED, "bem"], [-Shopping.NOTICED, "mal"]]:
		GameState.reputation.comunidade = side[0]
		GameState.reputation.imprensa = side[0]
		var said := {"bem": 0, "mal": 0}
		var read := {"bem": 0, "mal": 0}
		for k in 60:
			var hello := session.shopping._welcome("padaria", f)
			var paper := session.shopping.headline()
			for mood: String in said:
				said[mood] += int((talk["chega_" + mood] as Array).any(func(t: String) -> bool: return f.format(t, PoliceText.clock_words()) == hello))
				read[mood] += int((papers[mood] as Array).has(paper))
		for mood: String in said:
			_check((said[mood] > 10) == (mood == side[1]), "reputação %d: %d recepções de '%s'" % [side[0], said[mood], mood])
			_check((read[mood] > 10) == (mood == side[1]), "imprensa %d: %d manchetes de '%s'" % [side[0], read[mood], mood])
	_check(not session.shopping._title("padaria", f).contains(f.first_name), "o nome aparece antes de se apresentar")
	GameState.set_flag("cap1_parte2", true)
	n = await _open_stall("marlene")
	GameState.money = 0
	_check(await _buy(n, "pastel_de_carne") == "vende" and GameState.money == 0 and GameState.fed_time > 400.0, "o pastel de presente não saiu (%.0f s)" % GameState.fed_time)
	_check(notices.has("Pastel de carne: por conta da casa"), "a tela avisou %s" % [notices])
	await _swallow()


# ------------------------------------------------------------------ dinheiro aceito numa parada

## Quanto cada carro oferece é dele: muda de placa para placa, e nunca com o bairro. Aceitar uma vez, sem ninguém vendo, só
## paga; com gente vendo, ou de novo, a Corregedoria segura um soldo, e a Central avisa.
func _propina() -> void:
	var range_of: Dictionary = PoliceText.node("propina/valor")
	var amounts := {}
	for k in 120:
		var f := CarFile.make("sedan", k % 5, k * 3, "centro", world.layout)
		_check(f.bribe >= int(range_of.de) and f.bribe <= int(range_of.ate) and f.bribe % int(range_of.passo) == 0, "a placa %s oferece %d" % [f.plate, f.bribe])
		_check(CarFile.make("sedan", k % 5, k * 3, "sabia", world.layout).bribe == f.bribe, "a placa %s oferece outro valor em outro bairro" % f.plate)
		amounts[f.bribe] = true
	_check(amounts.size() >= 10, "só %d valores diferentes em 120 carros" % amounts.size())
	var w := police.witnesses
	for spec: Array in [["ninguém vendo", 0, false, 0, 0], ["pouca gente vendo", Witnesses.AUDIENCE - 1, false, 0, 0],
			["plateia", Witnesses.AUDIENCE, false, 0, 1], ["filmado", 1, true, 0, 1], ["segunda vez", 0, false, 1, 1], ["terceira vez", 0, false, 2, 2]]:
		_fresh()
		w.begin()
		for k: int in spec[3]:
			session.affairs.take(130)
		w.peak = spec[1]
		w.filmed = spec[2]
		var before := GameState.money
		notices.clear()
		session.affairs.take(150)
		w.begin()
		_check(GameState.money == before + 150 and notices == ["Dinheiro da parada: " + Util.money(150)], "%s: a carteira mudou %d, e a tela avisou %s" % [spec[0], GameState.money - before, notices])
		_check(InternalAffairs.owed() == 130 * int(spec[3]) + 150 and GameState.xp == 0, "%s: deve %d, com %d XP" % [spec[0], InternalAffairs.owed(), GameState.xp])
		_check(GameState.service_total(InternalAffairs.HELD) == int(spec[4]), "%s: %d soldos retidos" % [spec[0], GameState.service_total(InternalAffairs.HELD)])
		_check(GameState.get_flag("propina") == true and not GameState.flags.has("propina_contou"), "%s: a história não lembra (%s)" % [spec[0], GameState.flags])
		await _seconds(1.0)
		_check(not police.radio_net.is_busy() and notices.size() == 1, "%s: a Corregedoria soube na mesma hora (%s)" % [spec[0], notices])
		session.affairs._known = 0.3
		await _seconds(1.0)
		_check(police.radio_net.is_busy() == (int(spec[4]) > 0) and (notices.size() > 1) == (int(spec[4]) > 0), "%s: no rádio e na tela, %s" % [spec[0], notices])
	_check(_notebook().contains(Util.money(410)) and _notebook().contains("os próximos 2 soldos"), "o caderno não mostra a conta: %s" % _notebook())
	GameState.from_dict(GameState.to_dict())
	_check(InternalAffairs.owed() == 410 and GameState.service_total(InternalAffairs.HELD) == 2, "a conta se perdeu ao salvar")


## O soldo retido: o turno fecha e conta na folha, mas não paga, e o seguinte volta a pagar. De três turnos fechados numa
## missão, com um retido, entram dois.
func _retido() -> void:
	GameState.service_count(InternalAffairs.HELD)
	var before := GameState.money
	_almost(-1.0)
	await _until(func() -> bool: return GameState.service_total("turnos") == 1, 4.0)
	_check(GameState.money == before and GameState.service_total(InternalAffairs.HELD) == 0, "retido, e entraram %d (faltam %d)" % [GameState.money - before, GameState.service_total(InternalAffairs.HELD)])
	_check(notices == ["Soldo retido pela Corregedoria: " + Util.money(GameState.rank_pay())], "a tela avisou %s" % [notices])
	_check(police.radio_net.is_busy(), "a Central não falou nada")
	_almost(-1.0)
	await _until(func() -> bool: return GameState.money != before, 20.0)
	_check(GameState.money == before + GameState.rank_pay(), "o turno seguinte pagou %d" % (GameState.money - before))
	_fresh()
	GameState.service_count(InternalAffairs.HELD)
	before = GameState.money
	_almost(-1.0, 3)
	await _until(func() -> bool: return GameState.service_total("turnos") == 3, 4.0)
	_check(GameState.money == before + 2 * GameState.rank_pay() and notices.size() == 2, "três turnos, um retido: entraram %d (%s)" % [GameState.money - before, notices])


## A escrivã da Distrital só pergunta a quem tem o que contar. Contando, Ventura devolve o que recebeu, o soldo volta a
## entrar e a história esquece; se já gastou, o que falta sai do próximo soldo. E dá para desistir no balcão.
func _devolve() -> void:
	var telma := police.desk.clerk()
	player.teleport(police.desk.at("atendimento") + Vector3(0, 0.1, 0), 0.0)
	await _seconds(1.0)
	var ask := String(PoliceText.node("propina/balcao/pedir"))
	_check(telma.scene == null and telma._prompt() != ask, "sem dever nada, Telma já espera (%s)" % telma._prompt())
	for spec: Array in [["tem tudo", 1, 500, "propina_contou", 350, 0], ["já gastou", 2, 100, "propina_contou", 0, 1], ["desistiu", 1, 500, "", 500, 0]]:
		_fresh()
		for k: int in spec[1]:
			session.affairs.take(150)
		await _seconds(0.6)
		_check(telma.scene == session.affairs and telma._prompt() == ask, "%s: no balcão, '%s'" % [spec[0], telma._prompt()])
		GameState.money = spec[2]
		var rep := int(GameState.reputation.corporacao)
		notices.clear()
		_near(telma)
		await _seconds(0.3)
		telma._on_interacted(player)
		await _advance_to_choice()
		var choices: Array = DialogueManager.current_line.choices
		_check(String(choices[0].text).contains(Util.money(150 * int(spec[1]))), "%s: a resposta não diz quanto: '%s'" % [spec[0], choices[0].text])
		DialogueManager.choose(1 if spec[3] == "" else 0)
		await _advance_to_end()
		await _seconds(0.6)
		_check(GameState.money == int(spec[4]), "%s: ficou com %d" % [spec[0], GameState.money])
		var told: bool = spec[3] != ""
		_check((InternalAffairs.owed() == 0) == told and GameState.flags.has("propina") != told and GameState.flags.has("propina_contou") == told,
			"%s: deve %d (%s)" % [spec[0], InternalAffairs.owed(), GameState.flags])
		_check(GameState.service_total(InternalAffairs.HELD) == int(spec[5]), "%s: %d soldos retidos" % [spec[0], GameState.service_total(InternalAffairs.HELD)])
		_check((int(GameState.reputation.corporacao) > rep) == told and (telma.scene == null) == told, "%s: corporação %+d, e Telma %s" % [
			spec[0], int(GameState.reputation.corporacao) - rep, "livre" if telma.scene == null else "ainda espera"])
		_check(notices.is_empty() != told, "%s: a tela avisou %s" % [spec[0], notices])
	# notícia de um caso vem antes, e depois dela Telma volta a esperar
	GameState.set_flag(StationDesk.FLAG, [{"nome": "Ana", "genero": "f", "tipo": "conducao_justa", "quando": GameState.play_time - StationDesk.LATER - 1.0}])
	await _seconds(0.5)
	_check(telma.scene == police.desk and telma._prompt().begins_with("Perguntar"), "com notícia para dar, no balcão: '%s'" % telma._prompt())
	telma._on_interacted(player)
	await _advance_to_end()
	await _seconds(0.6)
	_check(telma.scene == session.affairs and telma._prompt() == ask, "dada a notícia, no balcão: '%s'" % telma._prompt())


## A campanha lembra. No cais, Aguiar fala do dinheiro a quem aceitou, e do balcão a quem contou; no relatório, a Major
## pergunta. Quem conta a ela devolve ali; quem nega, continua devendo. Quem não deve nada não ouve nada disso.
func _historia() -> void:
	for spec: Array in [["", [], ["g1", "g4"], ""], ["propina", ["g1", "g2"], ["g3", "g4"], "Fui eu"], ["propina", ["g1", "g3"], ["g2", "g4"], "Não sei"],
			["propina_contou", ["g4"], ["g1", "g2", "g3"], ""]]:
		_fresh()
		if spec[0] == "propina":
			session.affairs.take(150)
		elif spec[0] != "":
			GameState.set_flag(spec[0])
		var pier := await _walk("dlg_m02_cais", "")
		var said: Array = {"": [], "propina": ["p1", "p2", "p3", "p4"], "propina_contou": ["p5"]}[spec[0]]
		_check(pier.filter(func(l: String) -> bool: return l.begins_with("p")) == said and pier.has("d1"), "'%s', no cais: %s" % [spec[0], pier])
		var had := GameState.money
		var report := await _walk("dlg_m02_fim", spec[3])
		_check(report.has("f4") and spec[1].all(func(l: String) -> bool: return report.has(l)) and not spec[2].any(func(l: String) -> bool: return report.has(l)),
			"'%s' (%s), no relatório: %s" % [spec[0], spec[3], report])
		var paid := had - GameState.money
		_check(paid == (150 if spec[3] == "Fui eu" else 0) and InternalAffairs.owed() == (150 if spec[3] == "Não sei" else 0), "'%s' (%s): devolveu %d e deve %d" % [
			spec[0], spec[3], paid, InternalAffairs.owed()])
	for left: String in ["propina_negou", "propina_contou"]:
		_check(MissionManager.missions.m02_dois_pesos.summary_flags.any(func(e: Dictionary) -> bool: return e.flag == left), "o resumo da missão não conta '%s'" % left)


## As falas por que passa a conversa `id` da campanha. Nas perguntas, responde o que começa por `answer`, ou a primeira coisa.
func _walk(id: String, answer: String) -> Array[String]:
	var out: Array[String] = []
	var note := func(l: Dictionary) -> void: out.append(l.id)
	DialogueManager.line_started.connect(note)
	DialogueManager.start(id, {"ventura": player})
	for k in 60:
		if not DialogueManager.is_active():
			break
		if DialogueManager.is_awaiting_choice():
			var options: Array = DialogueManager.current_line.choices
			var at := options.find_custom(func(c: Dictionary) -> bool: return answer != "" and String(c.text).begins_with(answer))
			DialogueManager.choose(maxi(0, at))
		else:
			DialogueManager._next()
	DialogueManager.line_started.disconnect(note)
	_check(not DialogueManager.is_active(), "%s não acabou: %s" % [id, out])
	return out


# ------------------------------------------------------------------ por caminhos honestos

## Nenhum desfecho do trabalho policial dá dinheiro nem apressa o soldo: aplicados todos os que existem, a carteira fica
## igual. E dois turnos iguais pagam o mesmo, um parado e o outro cheio de prisões, multas e disparos.
func _honesto() -> void:
	var before := GameState.money
	var outcomes := _outcomes()
	_check(outcomes.size() > 100, "só %d desfechos encontrados nos dados" % outcomes.size())
	for path: String in outcomes:
		var at := GameState.duty_time
		police.apply(outcomes[path], null)
		_check(GameState.money == before, "%s mudou a carteira em %d" % [path, GameState.money - before])
		_check(GameState.duty_time == at, "%s mexeu no tempo de serviço" % path)
		GameState.money = before
	var paid: Array[int] = []
	for busy: bool in [false, true]:
		_fresh()
		_almost(3.0)
		if busy:
			for k: String in ["conducoes", "multas", "disparos", "apreensoes", "abordagens", "chamados", "revistas", "alcancados"]:
				GameState.service_count(k, 40)
			for i in 10:
				police.apply_outcome("conducao_justa", null)
				police.apply_outcome("transito/multou", null)
				police.apply_outcome("confronto/disparo_sem_motivo", null)
			GameState.xp = 0                   # a patente é a mesma: só o que se fez no turno muda
		var had := GameState.money
		await _until(func() -> bool: return GameState.money != had, 6.0)
		paid.append(GameState.money - had)
	_check(paid[0] == paid[1] and paid[0] == int(GameState.RANKS[0].pay), "o turno parado pagou %d e o cheio de prisões, %d" % [paid[0], paid[1]])


## Tudo o que, nos dados do trabalho policial, tem consequência: o que muda na reputação, na experiência e na folha.
func _outcomes() -> Dictionary:
	var out := {}
	for f in Util.list_json_files("res://data/police"):
		_gather(Util.load_json(f), f.get_file(), out)
	return out


func _gather(v: Variant, path: String, out: Dictionary) -> void:
	if v is Dictionary:
		var d: Dictionary = v
		if d.has("rep") and d.has("xp") and d.has("registro"):
			out[path] = d
		for k: String in d:
			_gather(d[k], path + "/" + k, out)
	elif v is Array:
		for i in (v as Array).size():
			_gather(v[i], "%s/%d" % [path, i], out)
