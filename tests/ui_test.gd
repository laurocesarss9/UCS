extends "res://tests/game_test.gd"
## Teste das telas: em cada formato (monitor, 4:3 e celular comprido, com e sem recorte de câmera), nada
## sai da tela nem fica por cima de outra coisa, os botões de toque respondem e o HUD some atrás dos menus.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/ui_test.tscn [-- _buttons _panels ...]

const BenchmarkTest := preload("res://tests/benchmark_test.gd")

const CASES := ["_behind_menus", "_buttons", "_panels", "_cutout", "_touches", "_wheel", "_menus", "_board", "_ways_out", "_key_board", "_closet", "_counter", "_map", "_mark"]
## Em unidades da interface: monitor, 4:3, celular comprido, e os três com a escala no máximo (130%).
const SIZES := [Vector2i(1920, 1080), Vector2i(1920, 1440), Vector2i(2400, 1080), Vector2i(1477, 831), Vector2i(1477, 1108), Vector2i(1846, 831)]

var vp: SubViewport


func _ready() -> void:
	tag = "telas"
	vp = SubViewport.new()
	vp.size = SIZES[0]
	vp.handle_input_locally = true
	add_child(vp)
	ui_host = vp
	if not await _start_shift(12.0):
		return
	ui.loading.visible = false
	Settings.values["controls/touch"] = "sempre"
	ui.show_hud(true)
	var only := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a.begins_with("_"))
	for test: String in CASES:
		if only.is_empty() or only.has(test):
			var t0 := Time.get_ticks_msec()
			await call(test)
			await _resize(SIZES[0])
			print("· %s: %.1f s" % [test, (Time.get_ticks_msec() - t0) / 1000.0])
	_finish()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _resize(s: Vector2i) -> void:
	vp.size = s
	await _frames(3)


## Com a arma na mão, os botões mudam.
func _arm(on: bool) -> void:
	if police.gunplay.drawn != on:
		police.gunplay.toggle()
	player.health = 40.0 if on else Player.MAX_HEALTH      # ferido, aparece também o do curativo
	await _until(func() -> bool: return police.gunplay.drawn == on, 3.0)
	await _frames(3)


# ------------------------------------------------------------------ casos

func _behind_menus() -> void:
	_check(ui.hud.visible and ui.touch.visible, "jogando, o HUD e os botões aparecem")
	ui.push(ui.pause_menu)
	_check(not ui.hud.visible and not ui.touch.visible, "atrás da pausa, não")
	ui.push(ui.settings)
	ui.pop()
	_check(not ui.hud.visible and not ui.touch.visible, "de volta das configurações à pausa, também não")
	ui.pop()
	_check(ui.hud.visible and ui.touch.visible, "sem menu, voltam")
	ui.push(ui.map_screen)
	ui.clear_menus()
	_check(ui.hud.visible and ui.touch.visible, "e voltam quando tudo fecha de uma vez")
	ui.show_hud(false)
	ui.push(ui.main_menu)
	ui.clear_menus()
	_check(not ui.hud.visible, "fora da partida, fechar um menu não mostra o HUD")
	ui.show_hud(true)


func _buttons() -> void:
	for s: Vector2i in SIZES:
		await _resize(s)
		for armed: bool in [false, true]:
			await _arm(armed)
			_check_buttons("%s %s" % [s, "armado" if armed else "a pé"], Rect2(Vector2.ZERO, Vector2(s)))
	await _arm(false)
	# o desenho que as outras engines recebem é o que está na tela
	await _resize(SIZES[0])
	var all := ui.touch.shown_buttons()
	for b: Dictionary in ui.touch.layout():
		if all.has(b.acao):
			var corner := Vector2(vp.size.x, 0.0 if b.canto == "cima" else float(vp.size.y))
			_check((corner + Vector2(b.pos[0], b.pos[1])).distance_to(all[b.acao].center) < 0.5 and b.raio == all[b.acao].radius and b.texto == all[b.acao].text,
				"o botão %s sai para as outras engines diferente do que se vê" % b.acao)


func _check_buttons(where: String, screen: Rect2) -> void:
	var all := ui.touch.shown_buttons()
	var f := UITheme.font(UITheme.FONT_TITLE)
	_check(all.size() >= 9, "%s: poucos botões (%s)" % [where, str(all.keys())])
	for a: String in all:
		var c: Vector2 = all[a].center
		var r: float = all[a].radius
		_check(screen.grow(-r - 20.0).has_point(c), "%s: o botão %s está cortado ou na borda (%s)" % [where, a, str(c)])
		var lines := str(all[a].text).split("\n")
		for t in lines:
			var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, TouchControls.label_size(r, lines.size())).x
			_check(w < r * 1.86, "%s: '%s' não cabe no botão %s" % [where, t, a])
		for b: String in all:
			if b > a:
				_check(c.distance_to(all[b].center) > r + float(all[b].radius) + 4.0, "%s: os botões %s e %s se tocam" % [where, a, b])


## Os painéis do HUD, com tudo ligado de uma vez, cabem na tela, não se cobrem nem ficam debaixo de um botão.
func _panels() -> void:
	var hud := ui.hud
	for mode: String in ["sempre", "nunca"]:
		Settings.values["controls/touch"] = mode
		EventBus.settings_changed.emit()
		for i in 3:
			EventBus.notify("Uma notificação comprida o bastante para ocupar duas linhas do painel", "positive")
		for s: Vector2i in SIZES:
			await _resize(s)
			for armed: bool in [false, true]:
				await _arm(armed)
				_fill_panels(armed)
				await get_tree().process_frame
				_fill_panels(armed)
				var where := "%s %s, toque %s" % [s, "armado" if armed else "a pé", mode]
				hud._on_district("", "Morro do Sabiá", "Comunidade")
				await get_tree().process_frame
				_check(hud._district_box.modulate.a == 0.0, "%s: o nome do bairro aparece por cima do painel do alto" % where)
				_fill_panels(armed)
				var boxes := {"minimapa": hud.minimap, "relógio": hud._info_clock, "avisos": hud._notify_list, "objetivo": hud._objective_box,
					"vida": hud._left_bottom, "munição": hud.combat._ammo, "perseguição": hud.police._chase, "confronto": hud.combat._panel,
					"observado": hud.police._card, "custódia": hud.police._status, "pista": hud._evidence_card, "aviso de ação": hud._prompt_box,
					"legenda": hud._subtitle_box}
				var seen := {}
				for name: String in boxes:
					var box: Control = boxes[name]
					if not box.is_visible_in_tree():
						continue
					var r := box.get_global_rect()
					_check_box("%s: %s" % [where, name], r, Vector2(s))
					for other: String in seen:
						if name == "pista" and other == "custódia":
							continue        # prova achada enquanto se conduz alguém: raro, e o cartão some em segundos
						_check(not r.grow(-1.0).intersects(seen[other]), "%s: %s em cima de %s" % [where, name, other])
					seen[name] = r
	Settings.values["controls/touch"] = "sempre"
	EventBus.settings_changed.emit()
	for box: Control in [hud._objective_box, hud._evidence_card, hud._subtitle_box, hud.police._chase, hud.police._card, hud.police._status, hud.combat._panel]:
		box.visible = false
	hud.set_process(true)
	hud.police.set_process(true)
	hud.combat.set_process(true)
	await _arm(false)
	_check(not hud.combat._ammo.visible, "no toque, a munição vai escrita nos botões")
	hud._on_district("", "Morro do Sabiá", "Comunidade")
	await _seconds(1.0)
	_check(hud._district_box.modulate.a > 0.9, "andando à toa, o nome do bairro aparece")


## Liga os painéis que podem aparecer juntos, com os textos mais compridos. As atualizações param, para não
## desligá-los de novo.
func _fill_panels(armed: bool) -> void:
	var hud := ui.hud
	for part: Control in [hud.police, hud.combat]:
		part.set_process(false)
	hud._objective_box.visible = true
	hud._objective_text.text = "Recolha as provas: bancada, escritório e quem trabalhava ali (3/5)"
	hud._prompt_box.visible = true
	hud._prompt_text.text = "Perguntar para onde foi"
	hud._subtitle_box.visible = true
	hud._subtitle_timer = 9.0
	hud._subtitle.text = "[b]Ventura:[/b] Ventura na rede: perseguição a pé na Rua das Amendoeiras. Um homem de moletom azul-claro e calça azul, com capuz na cabeça e bolsa a tiracolo."
	hud._evidence_card.visible = true
	hud._evidence_timer = 9.0
	hud._evidence_title.text = "Depoimento de Seu Nonato"
	hud._evidence_desc.text = "O jornaleiro viu o rapaz correr pela Rua das Amendoeiras e subir a Escadaria do Sabiá. 'Esse menino eu conheço. Não é ruim, não.'"
	hud.police._status.visible = not armed
	hud.police._status_text.text = "Leve até o Cabo Nogueira, na Rua das Amendoeiras"
	hud.police.place_status()
	hud.police._chase.visible = not armed
	hud.police._chase_title.text = "PERDEU DE VISTA"
	hud.police._chase_text.visible = true
	hud.police._chase_text.text = "Procure um homem de moletom azul-claro e calça azul, com capuz na cabeça e bolsa a tiracolo"
	hud.police._chase_note.text = "Quem estava na rua pode ter visto. Chegando devagar, a pessoa não percebe."
	hud.police._card.visible = not armed
	hud.police._card_title.text = "HOMEM · 12 m"
	hud.police._card_text.visible = true
	hud.police._card_text.text = "Moletom azul-claro e calça azul, com capuz na cabeça e bolsa a tiracolo"
	hud.combat._panel.visible = armed
	hud.combat._title.text = "SITUAÇÃO CONTROLADA"
	hud.combat._text.visible = true
	hud.combat._text.text = "Socorra os 2 feridos e algeme os 3 que se renderam."


func _check_box(what: String, box: Rect2, screen: Vector2) -> void:
	_check(Rect2(Vector2.ZERO, screen).encloses(box), "%s sai da tela (%s)" % [what, str(box)])
	if not ui.touch.visible:
		return
	var all := ui.touch.shown_buttons()
	all["joystick"] = {"center": ui.touch.get_global_transform() * ui.touch.idle_stick(), "radius": TouchControls.STICK_RADIUS * ui.touch.scale.x}
	for a: String in all:
		var c: Vector2 = all[a].center
		var near := c.clamp(box.position, box.end)
		_check(c.distance_to(near) > float(all[a].radius), "%s fica debaixo de %s" % [what, a])


## Celular com recorte de um lado: nada do HUD debaixo dele, a mira no centro e a vinheta até a borda.
func _cutout() -> void:
	var s := SIZES[2] as Vector2i
	await _resize(s)
	ui.cutout = Vector2(100, 40) / Vector2(s)
	ui.place_hud()
	await _frames(2)
	var free := Rect2(Vector2.ZERO, Vector2(s)).grow_individual(-100, -40, -100, -40)
	_check_buttons("recorte", free)
	for box: Control in [ui.hud._objective_box, ui.hud.minimap, ui.hud._left_bottom]:
		_check(free.encloses(box.get_global_rect()), "%s debaixo do recorte" % box.get_class())
	var aim := ui.hud.combat._draw_area
	_check((aim.global_position + aim.size * 0.5).distance_to(Vector2(s) * 0.5) < 0.5, "a mira saiu do centro")
	_check(ui.hud.combat._vignette.get_global_rect().is_equal_approx(Rect2(Vector2.ZERO, Vector2(s))), "a vinheta não chega à borda")
	ui.cutout = Vector2.ZERO
	ui.place_hud()


## Um dedo em cada botão liga a ação, e tirar o dedo desliga (correr e olhar ficam ligados até outro toque).
func _touches() -> void:
	for s: Vector2i in [SIZES[0], SIZES[5]]:
		await _resize(s)
		for armed: bool in [false, true]:
			await _arm(armed)
			var all := ui.touch.shown_buttons()
			for a: String in all:
				if a in ["interact", "pause", "map", "weapon_toggle", "radio"]:
					continue
				var at: Vector2 = all[a].center + Vector2(0, float(all[a].radius) * 0.9)      # perto da borda do botão
				_finger(at, true)
				_check(Input.is_action_pressed(a), "%s: o toque em %s não funciona" % [s, a])
				_finger(at, false)
				if TouchControls.TOGGLES.has(a):
					_check(Input.is_action_pressed(a), "%s devia continuar ligado" % a)
					_finger(at, true)
					_finger(at, false)
				_check(not Input.is_action_pressed(a), "%s não desliga" % a)
				await _frames(1)
	await _arm(false)
	await _resize(SIZES[0])
	# abrir um menu com o dedo na tela solta tudo
	_finger(Vector2(260, 860), true)
	_drag(Vector2(260, 760))
	_check(Input.is_action_pressed("move_forward"), "o joystick não anda")
	ui.push(ui.pause_menu)
	_check(not Input.is_action_pressed("move_forward"), "abrir um menu devia parar o jogador")
	ui.clear_menus()


## Ao volante: pedais no lugar dos botões de andar, e o painel sem cobrir nem ser coberto por nada.
func _wheel() -> void:
	var car := session.entities.vehicle(GameSession.SHIFT_CAR)
	player.teleport(car.door_point(0) + Vector3(0, 0.05, -0.5), PI)
	await _seconds(0.4)
	session.driving.enter(car)
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 5.0)
	car.set_siren_mode(Vehicle.Siren.LIGHTS)
	car.headlights = true
	car.handbrake = true
	var hud := ui.hud
	for mode: String in ["sempre", "nunca"]:
		Settings.values["controls/touch"] = mode
		EventBus.settings_changed.emit()
		for s: Vector2i in SIZES:
			await _resize(s)
			session.driving.hint_t = 9.0
			session.driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": true}
			hud.police.set_process(false)
			hud.police._status.visible = true
			hud.police._status_title.text = "PARADA · GG69UB2"
			hud.police._status_text.text = "Licenciamento atrasado\nPare perto, desça e vá até a janela"
			hud.police.place_status()
			hud.road.set_process(false)
			ui.touch.set_shown("drive_order", ui.touch.visible)
			await _frames(3)
			var where := "%s ao volante, toque %s" % [s, mode]
			if ui.touch.visible:
				_check_buttons(where, Rect2(Vector2.ZERO, Vector2(s)))
			var boxes := {"mostrador": hud.drive._gauge, "luzes": hud.drive._chips, "comandos": hud.drive._hints, "minimapa": hud.minimap,
				"vida": hud._left_bottom, "custódia": hud.police._status, "avisos": hud._notify_list}
			_check(hud.drive._gauge.is_visible_in_tree(), "%s: sem o painel do carro" % where)
			var seen := {}
			for name: String in boxes:
				var box: Control = boxes[name]
				if not box.is_visible_in_tree() or minf(box.get_global_rect().size.x, box.get_global_rect().size.y) < 3.0:
					continue
				var r := box.get_global_rect()
				_check_box("%s: %s" % [where, name], r, Vector2(s))
				for other: String in seen:
					_check(not r.grow(-1.0).intersects(seen[other]), "%s: %s em cima de %s" % [where, name, other])
				seen[name] = r
	hud.police.set_process(true)
	hud.road.set_process(true)
	Settings.values["controls/touch"] = "sempre"
	EventBus.settings_changed.emit()
	await _resize(SIZES[0])
	session.driving.autopilot = {}
	for a: String in ["drive_accel", "drive_brake", "drive_handbrake", "drive_horn"]:
		var all := ui.touch.shown_buttons()
		if not _check(all.has(a), "ao volante, falta o botão %s (%s)" % [a, str(all.keys())]):
			continue
		_finger(all[a].center, true)
		_check(Input.is_action_pressed(a), "o toque em %s não funciona" % a)
		_finger(all[a].center, false)
		_check(not Input.is_action_pressed(a), "%s não solta" % a)
	session.driving.abandon()
	car.reset()
	await _frames(3)
	_check(ui.touch.shown_buttons().has("sprint") and not ui.touch.shown_buttons().has("drive_accel"), "a pé de novo, os pedais continuam na tela")


func _finger(at: Vector2, down: bool, index: int = 0) -> void:
	var t := InputEventScreenTouch.new()
	t.index = index
	t.position = at
	t.pressed = down
	vp.push_input(t)


func _drag(at: Vector2, index: int = 0) -> void:
	var d := InputEventScreenDrag.new()
	d.index = index
	d.position = at
	vp.push_input(d)


## Todas as telas, em cada formato: textos e botões inteiros dentro da tela.
func _menus() -> void:
	for ev: String in ["ev_gravacao", "ev_mochila", "ev_depoimento"]:
		GameState.add_evidence(ev)
	_fill_summary()
	_fill_benchmark()
	_fill_garage()
	_fill_closet()
	for s: Vector2i in SIZES:
		await _resize(s)
		for m: MenuScreen in [ui.main_menu, ui.pause_menu, ui.map_screen, ui.settings, ui.chapters, ui.credits, ui.mission_log, ui.summary, ui.benchmark, ui.garage,
				ui.look, ui.confirm_dialog]:
			ui.push(m)
			await _frames(3)
			var tabs := m.find_children("*", "TabContainer", true, false)
			for i in ((tabs[0] as TabContainer).get_tab_count() if not tabs.is_empty() else 1):
				if not tabs.is_empty():
					(tabs[0] as TabContainer).current_tab = i
					await _frames(2)
				_check_screen("%s %s%s" % [s, m.name, " aba %d" % (i + 1) if not tabs.is_empty() else ""], m, Vector2(s))
			ui.clear_menus()


## O resumo mais comprido: dez decisões, reputação e o próximo capítulo.
func _fill_summary() -> void:
	var done: Array[String] = []
	for i in 10:
		done.append("Uma decisão contada numa frase inteira, com o que ela mudou para quem estava ali e para a cidade (%d)" % i)
	ui.summary.show_summary({"title": "Capítulo 1 — Ferro-Velho", "time": 1234.0, "xp": 350, "rank": "Soldado", "decisions": done,
		"case": {"evidencias": 5, "evidencias_total": 5, "ligacoes": 5, "ligacoes_total": 5},
		"reputation": {"comunidade": 12, "corporacao": -4, "imprensa": 2}, "next": "A parte 2 depende do Porto Novo.", "next_mission": "m01_boa_mare"})
	ui.confirm_dialog.setup("Voltar ao menu principal?", "O progresso desde o último salvamento automático será perdido.", func() -> void: pass)


## O resultado mais comprido do teste de desempenho: nome de placa grande, meta não alcançada, pasta funda.
func _fill_benchmark() -> void:
	var report := BenchmarkTest.sample(25.0, 20.0)
	ui.benchmark.show_report(report, Benchmark.advice(report),
		"C:/Users/Nome Comprido/AppData/Roaming/Godot/app_userdata/UCS Rio Underworld/desempenho/desempenho_alto_2026-01-01T00-00-00.json")


## As fichas mais compridas do quadro de chaves: nome de rua longo, avaria, e o motivo de não dar para trocar.
func _fill_garage() -> void:
	var base: Dictionary = Garage.bases()[0]
	var sheets := session.garage.sheets(base)
	for s in sheets:
		s.text = "Uma ficha do tamanho máximo, com cento e trinta letras, para saber se tudo o que ela diz cabe na tela sem empurrar o resto dela."
		s.condition = 12.0
		s.place = "Na rua: Avenida Presidente Comprido de Oliveira, Centro Velho"
		s.why_not = "A missão em andamento conta com a viatura: a troca fica para depois dela"
	ui.garage.show_board(base, sheets)


## O armário a que só falta uma roupa, com o recado de onde comprar embaixo da lista, e fichas do tamanho máximo.
func _fill_closet() -> void:
	GameState.look.armario = Wardrobe.data().roupas.map(func(it: Dictionary) -> String: return it.id)
	_check(session.wardrobe.where_to_buy() == "", "com o armário cheio, ainda diz onde comprar")
	GameState.look.armario.pop_back()
	var place := {"title": "Vestiário", "where": Garage.bases()[0].nome, "hint": session.wardrobe.where_to_buy()}
	_check(ShopLayout.STYLE.all(func(k: String) -> bool: return str(place.hint).contains(ShopLayout.KINDS[k].label)), "falta loja no recado: %s" % place.hint)
	var sheets := session.wardrobe.sheets(place)
	GameState.look.armario = []
	for s in sheets:
		s.name = "Uma roupa de nome comprido"
		s.text = "Uma ficha do tamanho máximo, com cento e trinta letras, para saber se tudo o que ela diz cabe na tela sem empurrar o resto dela."
		s.why_not = "Há um chamado em andamento: a folga fica para depois dele, e isto aqui também tem de caber na linha."
	ui.look.show_place(place, sheets)


## O mural com o caso inteiro resolvido: em todo formato, nenhuma ficha sai cortada nem fica em cima de outra.
func _board() -> void:
	var links := ui.mission_log.links
	for c: Dictionary in CaseFiles.cases():
		GameState.reset()
		for ev: String in c.evidencias:
			GameState.add_evidence(ev)
			for p: Dictionary in CaseFiles.points(ev):
				CaseFiles.take_note(ev, str(p.id))
		for q: Dictionary in CaseFiles.questions(c.id):
			CaseFiles.link(c.id, q.liga[0][0], q.liga[0][1])
		ui.push(ui.mission_log)
		ui.mission_log._tabs.current_tab = MissionLog.TAB_LINKS
		links.show_case(c.id)
		for s: Vector2i in SIZES:
			await _resize(s)
			var seen := {}
			for key: String in links._cards:
				var b: Button = links._cards[key]
				var r := b.get_transform() * Rect2(Vector2.ZERO, b.size)
				_check(Rect2(Vector2.ZERO, links._board.size).encloses(r), "%s, mural de '%s': a ficha '%s' sai cortada" % [s, c.id, key])
				for other: String in seen:
					_check(not r.grow(-1.0).intersects(seen[other]), "%s, mural de '%s': '%s' em cima de '%s'" % [s, c.id, key, other])
				seen[key] = r
			_check(seen.size() >= 8, "mural de '%s' com poucas fichas: %d" % [c.id, seen.size()])
		ui.clear_menus()
	GameState.reset()


## De toda tela se sai com um toque, e também com o gesto de "voltar" do celular.
func _ways_out() -> void:
	var asked: Array[String] = []
	var watch := func(a: String, _d: Variant) -> void: asked.append(a)
	ui.action.connect(watch)
	_fill_summary()
	_fill_benchmark()
	_fill_garage()
	_fill_closet()
	for m: MenuScreen in [ui.pause_menu, ui.map_screen, ui.settings, ui.chapters, ui.credits, ui.mission_log, ui.summary, ui.benchmark, ui.garage,
			ui.look, ui.confirm_dialog]:
		for how: String in ["um toque", "o gesto", "o botão B do controle"]:
			asked.clear()
			ui.push(m)
			await _frames(3)
			if how == "o gesto":
				_check(ui.go_back(), "%s: o gesto de voltar não faz nada" % m.name)
			elif how != "um toque":
				InputConfig.last_device = "gamepad"
				await _button("gamepad", KEY_NONE, JOY_BUTTON_B)
				InputConfig.last_device = "keyboard"
			else:
				var exits := m.find_children("*", "Button", true, false).filter(func(b: Button) -> bool:
					return b.is_visible_in_tree() and b.text in ["VOLTAR", "CONTINUAR", "CONTINUAR EXPLORANDO", "CANCELAR"])
				if _check(not exits.is_empty(), "%s: não há botão para sair" % m.name):
					_tap((exits[0] as Button).get_global_rect().get_center())
			await _frames(2)
			_check(not ui.has_menu() or asked.has("resume"), "%s: não dá para sair com %s" % [m.name, how])
			ui.clear_menus()
	_check(not ui.go_back(), "sem menu aberto, o gesto fica para quem controla a partida")
	ui.push(ui.main_menu)
	_check(not ui.go_back(), "no menu principal, também")
	ui.clear_menus()
	# o A do controle confirma o que tem o foco: num menu e nas escolhas de uma conversa
	asked.clear()
	ui.push(ui.pause_menu)
	await _frames(3)
	await _button("gamepad", KEY_NONE, JOY_BUTTON_A)
	_check(asked.has("resume") or not ui.has_menu(), "o botão A do controle não confirma no menu de pausa")
	ui.clear_menus()
	ui.action.disconnect(watch)
	await _same_button()
	await _choice_by_pad()


## No controle, o B que fecha um menu também é o de agachar: fechado o menu, Ventura continua de pé.
func _same_button() -> void:
	var wake := func(_a: String, _d: Variant) -> void:      # como Main, ao continuar o jogo
		ui.clear_menus()
		get_tree().paused = false
	ui.action.connect(wake)
	for in_menu: bool in [true, false]:
		if in_menu:
			ui.push(ui.pause_menu)
			get_tree().paused = true
			await _frames(3)
		var e := InputEventJoypadButton.new()
		e.button_index = JOY_BUTTON_B
		e.pressed = true
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		vp.push_input(e)
		await get_tree().physics_frame
		await get_tree().physics_frame
		_check(not get_tree().paused and not ui.has_menu(), "o B não fechou o menu")
		_check(player.crouching != in_menu, "Ventura se agachou com o botão que fechou o menu" if in_menu else "jogando, o B não agacha mais")
		e = e.duplicate()
		e.pressed = false
		Input.parse_input_event(e)
		await _frames(2)
	player.crouching = false
	ui.action.disconnect(wake)


## Uma conversa de verdade, com escolhas: o direcional desce até a segunda e o A a escolhe.
func _choice_by_pad() -> void:
	var n: NPC = police.crowd.people_near(player.global_position, 60.0)[0]
	var e := await _stop(n)
	if e == null or not _check(DialogueManager.is_awaiting_choice() and _acts().size() > 1, "a abordagem não chegou às escolhas"):
		return
	await _frames(3)
	var second: String = _acts()[1]
	var chosen: Array[String] = []
	var note := func(_id: String, choice: Dictionary) -> void: chosen.append(str(choice.get("act", "")))
	DialogueManager.choice_made.connect(note)
	await _button("gamepad", KEY_NONE, JOY_BUTTON_DPAD_DOWN)
	await _button("gamepad", KEY_NONE, JOY_BUTTON_A)
	_check(chosen.size() == 1 and chosen[0] == second, "com o controle, a escolha '%s' da conversa virou %s" % [second, chosen])
	DialogueManager.choice_made.disconnect(note)
	DialogueManager.stop()
	e.cancel()


## O quadro de chaves por todos os controles: escolher uma linha troca o veículo do prato e a ficha, o que a patente não libera
## não sai, e as chaves pedidas são as do veículo que se vê.
func _key_board() -> void:
	var asked: Array = []
	var watch := func(a: String, d: Variant) -> void: asked.append([a, d])
	ui.action.connect(watch)
	GameState.xp = 400
	GameState.garagem = ""
	var base: Dictionary = Garage.bases()[1]
	var screen := ui.garage
	for device: String in ["keyboard", "gamepad", "touch"]:
		asked.clear()
		InputConfig.last_device = device
		screen.show_board(base, session.garage.sheets(base))
		ui.push(screen)
		await _frames(3)
		_check(screen.shown == "viatura", "%s: o quadro devia abrir no veículo do plantão, e abriu em '%s'" % [device, screen.shown])
		await _pick_row(screen, device, "picape")
		_check(screen._name.text == "PICAPE" and screen._note.text.contains("3º Sargento"), "%s: a ficha da picape não diz de que patente precisa ('%s', '%s')" % [
			device, screen._name.text, screen._note.text])
		await _take_row(screen, device)
		_check(asked.is_empty(), "%s: um Cabo pediu as chaves da picape: %s" % [device, asked])
		await _pick_row(screen, device, "descaracterizada")
		_check(screen._name.text == "DESCARACTERIZADA", "%s: a ficha não acompanhou a lista ('%s')" % [device, screen._name.text])
		await _take_row(screen, device)
		_check(asked == [["take_keys", {"id": "descaracterizada", "base": base}]], "%s: pedido errado: %s" % [device, asked])
		if device != "touch":
			await _button(device, KEY_LEFT, JOY_BUTTON_DPAD_LEFT)
			_check(screen.shown == "descaracterizada" and screen._rows.descaracterizada.has_focus(), "%s: do botão das chaves, a volta devia ser para a mesma linha" % device)
			await _button(device, KEY_ESCAPE, JOY_BUTTON_B)
			_check(not ui.has_menu(), "%s: não dá para sair do quadro" % device)
		ui.clear_menus()
	GameState.garagem = "descaracterizada"
	screen.show_board(base, session.garage.sheets(base))
	ui.push(screen)
	await _frames(3)
	_check(screen.shown == "descaracterizada" and screen._rows.descaracterizada.has_focus(), "o quadro não abre no veículo escolhido, e sim em '%s'" % screen.shown)
	GameState.garagem = ""
	# o prato: arrastar vira o veículo; largado, ele volta a girar sozinho
	var table := screen._table
	var at := table.get_global_rect().get_center()
	_press(at, true)
	var yaw := table.yaw
	for i in 6:
		var m := InputEventMouseMotion.new()
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		m.relative = Vector2(20, 0)
		m.position = at + Vector2(20.0 * i, 0)
		m.global_position = m.position
		vp.push_input(m)
	_press(at + Vector2(100, 0), false)
	_check(absf(angle_difference(deg_to_rad(yaw), deg_to_rad(table.yaw))) > 0.5, "arrastar não vira o veículo (%.0f° → %.0f°)" % [yaw, table.yaw])
	await _frames(2)
	yaw = table.yaw
	await _frames(20)
	_check(absf(table.yaw - yaw) < 0.01, "o prato voltou a girar com a mão ainda perto dele")
	await _seconds(Turntable.PATIENCE + 0.5)
	_check(absf(table.yaw - yaw) > 1.0, "largado, o prato não voltou a girar")
	InputConfig.last_device = "keyboard"
	ui.clear_menus()
	ui.action.disconnect(watch)


## O armário do vestiário: abre no que Ventura está vestindo, mostra cada roupa nele, e pede só o que dá para vestir. Com a
## tela fechada, ninguém fica no prato.
func _closet() -> void:
	var asked: Array = []
	var watch := func(a: String, d: Variant) -> void: asked.append([a, d])
	ui.action.connect(watch)
	GameState.reset()
	GameState.look.armario = ["moletom_cinza", "camisa_azul"]
	var place := {"title": "Vestiário", "where": Garage.bases()[0].nome}
	var screen := ui.look
	for device: String in ["keyboard", "gamepad", "touch"]:
		asked.clear()
		InputConfig.last_device = device
		screen.show_place(place, session.wardrobe.sheets(place))
		ui.push(screen)
		await _frames(3)
		_check(screen._rows.size() == 4 and screen.shown == "roupas/", "%s: o armário abriu em '%s', com %d linhas" % [device, screen.shown, screen._rows.size()])
		_check(screen._take.disabled, "%s: dá para vestir a farda por cima da farda" % device)
		await _take_row(screen, device)
		_check(asked.is_empty(), "%s: pediu a farda: %s" % [device, asked])
		for id: String in ["roupas/camiseta_jeans", "roupas/camisa_azul"]:
			await _pick_row(screen, device, id)
			var look: Dictionary = screen._sheets[id].look
			await _until(func() -> bool: return screen._table._next.is_empty(), 5.0)
			_check(screen._table._person != null and Appearance.key(screen._table._person.appearance) == Appearance.key(look), "%s: '%s' não aparece em Ventura" % [device, id])
			_check(screen._name.text == str(screen._sheets[id].name).to_upper() and not screen._take.disabled, "%s: a ficha de '%s' diz '%s'" % [device, id, screen._name.text])
		await _take_row(screen, device)
		_check(asked == [["take_look", {"kind": "roupas", "id": "camisa_azul", "place": place}]], "%s: pedido errado: %s" % [device, asked])
		if device != "touch":
			await _button(device, KEY_LEFT, JOY_BUTTON_DPAD_LEFT)
			_check((screen._rows["roupas/camisa_azul"] as Button).has_focus(), "%s: do botão, a volta devia ser para a mesma linha" % device)
			await _button(device, KEY_ESCAPE, JOY_BUTTON_B)
			_check(not ui.has_menu(), "%s: não dá para sair do armário" % device)
		ui.clear_menus()
		await _frames(3)
		_check(screen._table._person == null, "%s: com a tela fechada, Ventura continua no prato" % device)
	InputConfig.last_device = "keyboard"
	await _shop_windows(asked)
	GameState.reset()
	ui.action.disconnect(watch)


## A mesma tela numa loja: abre no corte de agora, ou na primeira roupa à venda, mostra o preço e apaga o botão do que é
## dele e do que ele não pode pagar.
func _shop_windows(asked: Array) -> void:
	GameState.look.armario = ["camiseta_verde"]
	GameState.money = 90
	for key in ShopLayout.STYLE:
		for show: Dictionary in PoliceText.node("comercio/balcoes/%s/mostra" % key):
			var place := {"title": "Loja", "where": "Princesa", "shop": key, "kind": show.o_que}
			var screen := ui.look
			asked.clear()
			screen.show_place(place, session.wardrobe.sheets(place))
			ui.push(screen)
			await _frames(3)
			var first: String = screen._rows.keys()[0]
			_check(screen.shown == first and screen._take.disabled == (screen._sheets[first].why_not != ""), "%s: abriu em '%s'" % [key, screen.shown])
			for id: String in screen._rows:
				await _pick_row(screen, "keyboard", id)
				var s: Dictionary = screen._sheets[id]
				var price := int(Wardrobe.item(s.kind, s.id).preco)
				_check((s.why_not == "") == (price <= 90 and s.status == Util.money(price)), "%s: '%s' custa %d, e a tela diz '%s' e '%s'" % [key, id, price, s.status, s.why_not])
				_check(screen._take.disabled == (s.why_not != "") and screen._note.text == (s.why_not if s.why_not != "" else s.note), "%s: '%s': o recado é '%s'" % [key, id, screen._note.text])
			await _pick_row(screen, "keyboard", first)
			for id: String in screen._rows:
				if screen._sheets[id].why_not == "":
					await _pick_row(screen, "keyboard", id)
					await _take_row(screen, "keyboard")
					_check(asked == [["take_look", {"kind": screen._sheets[id].kind, "id": screen._sheets[id].id, "place": place}]], "%s: pedido errado: %s" % [key, asked])
					break
			ui.clear_menus()
			await _frames(3)


## Vai até uma linha da lista: pelas setas, pelo direcional ou tocando nela.
func _pick_row(screen: ShowroomMenu, device: String, id: String) -> void:
	if device == "touch":
		_tap((screen._rows[id] as Button).get_global_rect().get_center())
		await _frames(2)
		return
	var order: Array = screen._rows.keys()
	for i in order.size():
		if screen.shown == id:
			return
		var down := order.find(id) > order.find(screen.shown)
		await _button(device, KEY_DOWN if down else KEY_UP, JOY_BUTTON_DPAD_DOWN if down else JOY_BUTTON_DPAD_UP)
	_check(screen.shown == id, "%s: não dá para chegar à linha de '%s'" % [device, id])


## Confirma na linha e no botão; no toque, só no botão.
func _take_row(screen: ShowroomMenu, device: String) -> void:
	if device == "touch":
		_tap(screen._take.get_global_rect().get_center())
		await _frames(2)
		return
	for i in 2:
		await _button(device, KEY_ENTER, JOY_BUTTON_A)


func _button(device: String, key: Key, pad: JoyButton) -> void:
	for down: bool in [true, false]:
		var e: InputEvent
		if device == "gamepad":
			e = InputEventJoypadButton.new()
			(e as InputEventJoypadButton).button_index = pad
		else:
			e = InputEventKey.new()
			(e as InputEventKey).keycode = key
			(e as InputEventKey).physical_keycode = key
		e.set("pressed", down)
		vp.push_input(e)
	await _frames(2)


## A conversa de compra: em cada balcão e formato de tela, a caixa cabe inteira, a carteira fica ao lado de quem fala sem o
## cobrir, e cada mercadoria ocupa uma linha.
func _counter() -> void:
	var box := ui.dialogue_box
	for key: String in PoliceText.node("comercio/balcoes"):
		var menu: Array = session.shopping.menu(key)
		DialogueManager.start_inline("teste_balcao", {"speakers": {"x": {"name": "Cozinheira de trailer", "color": "#C9CED6"}}, "start": "a", "lines": {
			"a": {"speaker": "x", "text": "Hoje tá tudo no capricho. O que vai querer?", "note": "Na carteira: " + Util.money(1234567), "choices": menu}}},
			{"x": WorldRegistry.get_entity("npc_nonato"), "ventura": player})
		await _advance_to_choice()
		for s: Vector2i in SIZES:
			await _resize(s)
			var where := "%s, balcão '%s'" % [s, key]
			_check(Rect2(Vector2.ZERO, Vector2(s)).encloses(box._panel.get_global_rect()), "%s: a conversa sai da tela (%s)" % [where, box._panel.get_global_rect()])
			_check(ui.touch.modulate.a == 0.0, "%s: os botões de toque aparecem por cima da conversa" % where)
			_check(box._note.is_visible_in_tree() and box._panel.get_global_rect().encloses(box._note.get_global_rect()) \
				and not box._note.get_global_rect().intersects(box._speaker.get_global_rect()), "%s: a carteira cobre quem fala ou sai da caixa" % where)
			_check(box._choice_buttons.size() == menu.size(), "%s: %d botões para %d escolhas" % [where, box._choice_buttons.size(), menu.size()])
			for b in box._choice_buttons:
				_check(b.size.y < 60.0 and box._panel.get_global_rect().encloses(b.get_global_rect()), "%s: '%s' quebrou a linha ou saiu da caixa" % [where, b.text])
		DialogueManager.stop()
		await _frames(2)


## Mapa no celular: um dedo arrasta, dois aproximam em volta do ponto entre eles.
func _map() -> void:
	InputConfig.last_device = "touch"
	ui.push(ui.map_screen)
	await _frames(2)
	var map := ui.map_screen
	_check(map._tip.text.contains("dois dedos"), "a dica do mapa fala do toque")
	var spot := Vector2(1100, 500)
	var under := func() -> Vector2: return map._center + (spot - map._canvas.size * 0.5) / map._zoom
	map._set_zoom(1.6)
	var z0: float = map._zoom
	var before: Vector2 = under.call()
	_finger(spot - Vector2(100, 0), true, 0)
	_finger(spot + Vector2(100, 0), true, 1)
	for i in 10:
		_drag(spot - Vector2(100 + i * 10, 0), 0)
		_drag(spot + Vector2(100 + i * 10, 0), 1)
	_check(absf(map._zoom / z0 - 1.9) < 0.05, "abrir os dedos quase ao dobro da distância aproxima o mapa na mesma medida (%.2f)" % (map._zoom / z0))
	_check(before.distance_to(under.call()) < 6.0, "o ponto entre os dedos fica no lugar (andou %.1f m)" % before.distance_to(under.call()))
	_finger(spot, false, 0)
	_finger(spot, false, 1)
	_check(map._pinch.fingers() == 0, "sem dedos na tela, nada fica preso")
	for d: Dictionary in world.layout.districts:
		_check(map._places.text.contains(d.name), "o mapa não cita %s" % d.name)
	for z: float in [MapScreen.NAMES_FROM, 0.9, 1.4, 4.0]:
		map._set_zoom(z)
		var places := map.shown_places()
		var names := map.name_boxes(places)
		for i in names.size():
			for k in i:
				_check(not (names[i].box as Rect2).intersects(names[k].box), "no mapa, \"%s\" em cima de \"%s\"" % [names[i].name, names[k].name])
			for b in map.district_boxes():
				_check(not (names[i].box as Rect2).intersects(b), "no mapa, \"%s\" em cima do nome do bairro" % names[i].name)
		print("  mapa a %.1f: %d de %d lugares com nome" % [z, names.size(), places.size()])
		_check(names.size() > places.size() / 2 and (z < 4.0 or names.size() == places.size()), "faltam nomes no mapa")
	ui.clear_menus()


## Marcar o destino: um toque marca, arrastar não, tocar na marca apaga, e a mira faz o mesmo no controle.
func _mark() -> void:
	InputConfig.last_device = "keyboard"
	ui.push(ui.map_screen)
	await _frames(2)
	var map := ui.map_screen
	var guide := session.guide
	map._set_zoom(1.0)
	await _frames(2)
	_check(not guide.marked().is_finite(), "o mapa já abriu com destino marcado")
	var spot: Vector2 = map._canvas.size * 0.5 + Vector2(120, -90)
	_tap(spot)
	await _frames(2)
	if _check(guide.marked().is_finite(), "clicou e não marcou"):
		_check(map._w2s(guide.marked().x, guide.marked().z).distance_to(spot) < 2.0, "marcou longe do clique")
		_check(guide.line.size() > 1, "marcou, mas sem rota")
	# arrastar move o mapa, sem marcar outro lugar
	var was := guide.marked()
	_press(Vector2(700, 500), true)
	for i in 8:
		var m := InputEventMouseMotion.new()
		m.position = Vector2(700 + i * 12, 500)
		m.global_position = m.position
		m.relative = Vector2(12, 0)
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		vp.push_input(m)
	_press(Vector2(790, 500), false)
	await _frames(2)
	_check(guide.marked().distance_to(was) < 0.1, "arrastar o mapa mudou o destino")
	_tap(map._w2s(was.x, was.z) + Vector2(6, 4))
	await _frames(2)
	_check(not guide.marked().is_finite() and guide.line.is_empty(), "clicar na marca não apagou")
	# no controle, a mira do centro
	InputConfig.last_device = "gamepad"
	ui.pop()
	ui.push(ui.map_screen)
	await _frames(2)
	var a := InputEventAction.new()
	a.action = "ui_accept"
	a.pressed = true
	vp.push_input(a)
	await _frames(2)
	_check(guide.marked().is_finite() and Vector2(guide.marked().x, guide.marked().z).distance_to(map._center) < 1.0, "a mira não marcou o centro do mapa")
	guide.unmark()
	InputConfig.last_device = "keyboard"
	ui.clear_menus()


func _press(at: Vector2, down: bool) -> void:
	var b := InputEventMouseButton.new()
	b.button_index = MOUSE_BUTTON_LEFT
	b.position = at
	b.global_position = at
	b.pressed = down
	vp.push_input(b)


func _tap(at: Vector2) -> void:
	for down: bool in [true, false]:
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_LEFT
		b.position = at
		b.global_position = at
		b.pressed = down
		vp.push_input(b)


func _check_screen(where: String, m: MenuScreen, screen: Vector2) -> void:
	var seen := 0
	for c: Control in m.find_children("*", "Control", true, false):
		if not c.is_visible_in_tree() or not (c is Label or c is Button or c is RichTextLabel) or c.size.x < 1.0:
			continue
		if c is Label and (c as Label).text == "" or c is Button and (c as Button).text == "":
			continue
		seen += 1
		var r := c.get_global_rect()
		_check(r.position.x >= 0.0 and r.end.x <= screen.x, "%s: '%s' sai da tela pelo lado" % [where, _text_of(c)])
		if not _scrolls(c):
			_check(r.position.y >= 0.0 and r.end.y <= screen.y, "%s: '%s' sai da tela por cima ou por baixo" % [where, _text_of(c)])
	_check(seen > 2, "%s: tela vazia" % where)


func _text_of(c: Control) -> String:
	return str(c.get("text")).left(40)


func _scrolls(c: Control) -> bool:
	var p := c.get_parent()
	while p is Control:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false
