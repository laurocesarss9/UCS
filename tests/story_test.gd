extends "res://tests/road_test.gd"
## Teste do motor da história com viatura (MissionManager, MissionDirector, Partner, PartnerTalk), numa missão de mentira:
## o destino a que se vai dirigindo, o parceiro que entra em cena e conversa pelo caminho, e a partida continuada no meio;
## a vigia (StoryWatch), a prensa do ferro-velho (PressLine), a operação com ela ligada (StoryFight, StoryDanger) e a
## perseguição de um personagem (StoryChase).
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/story_test.tscn [-- _viatura _viagem ... detalhes vezes=N]

const CASES := ["_viatura", "_viagem", "_parceiro", "_continua", "_vigia", "_vigia_visto", "_prensa", "_fala", "_botao", "_tarde",
	"_volta", "_alcanca", "_encurrala", "_deixa_ir", "_perde", "_no_meio"]
const CAR := "viatura_plantao"
const TALK := "dlg_teste_motor"
const PLOT := {
	"id": "teste_motor", "title": "Teste", "chapter": 1,
	"conversas": {"viagem": [["pacheco", "Primeira."], ["ventura", "Só se houver segredo.", {"flag": "teste_segredo"}],
		["ventura", "Segunda."], ["pacheco", "Terceira."]]},
	"setups": {"rua": {
		"enter": [{"action": "vehicle", "id": CAR, "place": [-171.5, 22.65], "yaw": 90, "repair": true}, {"action": "partner", "id": "npc_pacheco"}],
		"leave": [{"action": "partner"}, {"action": "vehicle", "id": CAR, "visible": false}]}},
	"objectives": [
		{"id": "ir", "type": "goto", "target": "teste_longe", "radius": 20.0, "car": CAR, "on_foot": true, "setup": "rua", "text": "Vá até lá",
			"car_text": "Entre na viatura", "dica": "Vai pela sombra.", "on_start": [{"action": "conversa", "id": "viagem"}],
			"on_complete": [{"action": "conversa"}]},
		{"id": "falar", "type": "talk", "target": "npc_pacheco", "dialogue": TALK, "setup": "rua", "text": "Fale com ele"},
		{"id": "fim", "type": "wait", "seconds": 9999.0, "text": "Espere"}],
}

const WATCH := {
	"id": "teste_vigia", "title": "Teste", "chapter": 1,
	"setups": {"feira": {"enter": [{"action": "partner", "id": "npc_pacheco"}],
		"leave": [{"action": "partner"}, {"action": "prensa", "id": PRESS, "modo": "nova"}]}},
	"objectives": [
		{"id": "vigiar", "type": "watch", "watch": "portao_galego", "setup": "feira", "text": "Vigie"},
		{"id": "fim", "type": "wait", "seconds": 9999.0, "text": "Espere"}],
}
const PRESS := "prensa_desmanche"
const RAID := {
	"id": "teste_desmanche", "title": "Teste", "chapter": 1,
	"setups": {"patio": {
		"enter": [{"action": "door", "id": "porta_desmanche", "locked": false}, {"action": "partner", "id": "npc_pacheco"}],
		"leave": [{"action": "partner"}, {"action": "door", "id": "porta_desmanche", "locked": true}, {"action": "door", "id": "portao_desmanche", "locked": true},
			{"action": "prensa", "id": PRESS, "modo": "nova"}]}},
	"objectives": [
		{"id": "mesa", "type": "wait", "seconds": 0.5, "setup": "patio", "text": "Espere"},
		{"id": "operacao", "type": "confront", "operation": "desmanche", "setup": "patio", "text": "Entre", "retry": "mesa",
			"retry_at": {"action": "teleport_player", "target": "vigia_feira"}, "on_retry": [{"action": "partner", "id": "npc_pacheco"}]},
		{"id": "abrir", "type": "interact", "target": "carro_azul", "setup": "patio", "text": "Abra",
			"on_start": [{"action": "partner", "id": "npc_pacheco"}, {"action": "prensa", "id": PRESS, "modo": "parada", "alguem": true}]},
		{"id": "fim", "type": "wait", "setup": "patio", "seconds": 9999.0, "text": "Espere"}],
}

const HUNT := {
	"id": "teste_fuga", "title": "Teste", "chapter": 1,
	"setups": {"rua": {"enter": [{"action": "partner", "id": "npc_pacheco"}],
		"leave": [{"action": "partner"}, {"action": "vehicle", "id": CAR, "visible": false}]}},
	"objectives": [
		{"id": "fugir", "type": "chase", "chase": "aguiar", "setup": "rua", "text": "Não perca o carro"},
		{"id": "fim", "type": "wait", "setup": "rua", "seconds": 9999.0, "text": "Espere"}],
}

var partner: Partner:
	get:
		return police.partner
var watch: StoryWatch:
	get:
		return session.mission_director.watch


func _ready() -> void:
	tag = "historia"
	MissionManager.missions[PLOT.id] = PLOT
	MissionManager.missions[WATCH.id] = WATCH
	MissionManager.missions[RAID.id] = RAID
	MissionManager.missions[HUNT.id] = HUNT
	DialogueManager.dialogues[TALK] = {"start": "a", "lines": {"a": {"speaker": "pacheco", "text": "É aqui.", "next": "end"}}}
	WorldRegistry.register_poi("teste_longe", Vector3(66.0, 0.16, 12.0))
	await _run_cases(CASES)


func _clean() -> void:
	Input.action_release("aim")
	session.mission_director.reset()
	MissionManager.reset()
	partner.leave()
	session.player.revive()
	await super()
	session.entities.vehicle(CAR).set_present(true)


func _begin_plot() -> void:
	WorldRegistry.register_poi("teste_longe", Vector3(66.0, 0.16, 12.0))
	player.teleport(Vector3(-171.0, 0.16, 19.6), PI)
	await _seconds(0.3)
	MissionManager.start_mission(PLOT.id)
	await _seconds(0.5)


func _objective() -> String:
	return str(MissionManager.current_objective().get("id", ""))


func _aim_of(id: String) -> bool:
	var w := MissionManager.get_waypoints()
	var at: Variant = WorldRegistry.get_target_position(id)
	return not w.is_empty() and at != null and (w[0].position as Vector3).distance_to(at) < 0.5


func _sit_down() -> void:
	player.teleport(car.door_point(0) + Vector3(0, 0.05, -0.6), PI)
	await _seconds(0.4)
	session.driving.enter(car)
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 5.0)
	await _until(partner.is_riding, 8.0)


# ------------------------------------------------------------------ casos

## A pé e longe, a HUD manda entrar na viatura, se ela não estiver bloqueada; ao volante, aponta o destino; na porta,
## manda descer; e só vale a pé.
func _viatura() -> void:
	await _begin_plot()
	_check(car.visible and partner.npc == session.entities.npc("npc_pacheco"), "o cenário não trouxe a viatura e o parceiro")
	_check(MissionManager.objective_text() == "Entre na viatura" and _aim_of(CAR), "longe e a pé, a HUD não aponta a viatura: %s" % MissionManager.objective_text())
	car.locked = "Bloqueada"
	await _seconds(0.5)
	_check(MissionManager.objective_text() == "Vá até lá" and _aim_of("teste_longe"), "a HUD manda entrar numa viatura bloqueada: %s" % MissionManager.objective_text())
	car.locked = ""
	await _seconds(0.5)
	await _sit_down()
	_check(partner.is_riding(), "o parceiro não entrou")
	_check(MissionManager.objective_text() == "Vá até lá" and _aim_of("teste_longe"), "ao volante, a HUD não aponta o destino")
	session.guide.update()
	_check(session.guide.line.size() > 1 and session.guide.driving_route, "não há rota até o destino")
	car.place(Vector3(60.0, 0.1, 5.0), PI * 0.5)
	await _seconds(0.5)
	_check(_objective() == "ir" and MissionManager.objective_text().begins_with("Pare a viatura"), "na porta, a HUD não manda descer: %s" % MissionManager.objective_text())
	session.driving.leave()
	await _until(func() -> bool: return player.ride == null, 6.0)
	await _seconds(0.6)
	_check(_objective() == "falar", "chegou a pé e o objetivo não passou: %s" % _objective())


## A conversa pedida pela missão começa logo, na ordem, sem a fala que não cabe; cortada, volta; e acaba com o objetivo.
func _viagem() -> void:
	var told: Array[String] = []
	var hear := func(_who: String, text: String, _s: float) -> void:
		if text != "":
			told.append(text)
	await _begin_plot()
	await _sit_down()
	EventBus.subtitle_bark.connect(hear)
	await _until(func() -> bool: return told.has("Primeira."), 14.0)
	_check(told.has("Primeira."), "a conversa não começou: %s" % [told])
	player.set_control(false)                    # uma cena corta a conversa
	DialogueManager.start_inline("corte", {"start": "a", "lines": {"a": {"speaker": "ventura", "text": "Um momento.", "next": "end"}}}, {"ventura": player})
	await _seconds(1.0)
	DialogueManager.stop()
	player.set_control(true)
	await _until(func() -> bool: return told.has("Terceira."), 50.0)
	_check(told.has("Segunda.") and told.has("Terceira.") and told.rfind("Segunda.") < told.find("Terceira."), "a conversa cortada não continuou: %s" % [told])
	_check(not told.has("Só se houver segredo."), "disse a fala que dependia de um segredo")
	_check(partner.talk.heard().is_empty(), "a conversa da missão contou como conversa de patrulha")
	await _seconds(70.0)
	_check(partner.talk.topic() == "", "puxou assunto por conta própria no meio da missão: %s" % partner.talk.topic())
	EventBus.subtitle_bark.disconnect(hear)
	partner.talk.tell_story("outra", [["pacheco", "Quarta."]])
	partner.talk.drop_story()
	await _seconds(6.0)
	_check(partner.talk.topic() == "", "a conversa encerrada pela missão continuou")


## Com a missão em andamento ele não vai embora nem fica para trás a pedido, dá a dica do objetivo e tem a vez de falar.
func _parceiro() -> void:
	await _begin_plot()
	partner.npc_interacted(partner.npc, player)
	await _advance_to_choice()
	var texts: Array = DialogueManager.current_line.get("choices", []).map(func(c: Dictionary) -> String: return String(c.text))
	_check(texts.size() == 2, "a conversa de patrulha ofereceu o que não devia: %s" % [texts])
	_check(partner.talk.advice() == "Vai pela sombra.", "a dica do objetivo não veio: %s" % partner.talk.advice())
	DialogueManager.stop()
	await _seconds(0.3)
	player.teleport(Vector3(66.0, 0.2, 12.0), 0.0)
	await _until(func() -> bool: return _objective() == "falar", 3.0)
	await _seconds(0.5)
	_check(partner.distance() < 6.0, "não veio junto no corte")
	partner.npc_interacted(partner.npc, player)
	await _seconds(0.3)
	_check(DialogueManager.active_id == TALK, "falar com ele não abriu a conversa da missão: '%s'" % DialogueManager.active_id)
	_check(DialogueManager.participants.get("pacheco") == partner.npc, "ele não participa da própria conversa")
	await _advance_to_end(20.0)
	await _until(func() -> bool: return _objective() == "fim", 3.0)
	_check(_objective() == "fim" and partner.npc == null and not car.visible, "o cenário não se desfez ao sair do trecho")


## Salvar no meio da viagem e continuar: a viatura onde estava, o parceiro ao lado, a HUD certa.
func _continua() -> void:
	await _begin_plot()
	await _sit_down()
	car.place(Vector3(-60.0, 0.1, 26.0), PI * 0.5)
	await _seconds(0.3)
	session.driving.leave()
	await _until(func() -> bool: return player.ride == null, 6.0)
	await _seconds(0.6)
	SaveSystem.current_slot = SaveSystem.CAMPAIGN
	SaveSystem.save_game()
	session.end_session()
	_check(partner.npc == null, "o parceiro ficou depois do fim da partida")
	_check(session.continue_game(), "a partida salva não abriu")
	await _seconds(0.8)
	_check(_objective() == "ir" and partner.npc != null and partner.distance() < 6.0, "a partida continuada não trouxe o parceiro")
	_check(car.global_position.distance_to(Vector3(-60.0, 0.1, 26.0)) < 3.0, "a viatura não está onde ficou: %s" % car.global_position)
	SaveSystem.delete_save(SaveSystem.CAMPAIGN)
	SaveSystem.current_slot = SaveSystem.SHIFT


# ------------------------------------------------------------------ vigia

func _begin_watch() -> void:
	for flag: String in GameState.flags.keys():
		if flag.begins_with("vigia_"):
			GameState.flags.erase(flag)
	_go_to_table()
	await _seconds(0.4)
	MissionManager.start_mission(WATCH.id)
	await _until(func() -> bool: return is_instance_valid(watch) and watch.is_running(), 4.0)


func _go_to_table() -> void:
	player.teleport(WorldRegistry.get_target_position("vigia_feira"), 0.17)


func _watch_over() -> bool:
	return not is_instance_valid(watch) or not watch.is_running()


## Olha para o que há para ver, como quem segura o botão de mirar.
func _keep_looking(limit: float, until: Callable) -> void:
	Input.action_press("aim")
	var t := 0.0
	while t < limit and not _watch_over() and not until.call():
		var open := watch.facts().filter(watch.is_open)
		if not open.is_empty():
			var d := (watch.point_of(open[0]) - (session.camera_rig.view_ray()[0] as Vector3)).normalized()
			session.camera_rig.yaw = atan2(-d.x, -d.z)
			session.camera_rig.pitch = asin(d.y)
		await get_tree().physics_frame
		t += 1.0 / 60.0
	Input.action_release("aim")


## Com o olhar no portão, quem passa na frente não vira assunto da HUD, nem quem está ao lado; sem ele, volta tudo.
func _check_quiet_hud() -> void:
	await _keep_looking(0.5, func() -> bool: return false)
	var ray := session.camera_rig.view_ray()
	var n := session.crowd.borrow(session.crowd.appearance_of_row(5), "porto")
	n.place(Vector3(ray[0].x + ray[1].x * 6.0, player.global_position.y, ray[0].z + ray[1].z * 6.0), 1.2)
	n.set_present(true)
	var seen := {"na_mira": false, "calada": false, "cartao": false, "aviso": false}
	await _keep_looking(1.5, func() -> bool:
		seen.na_mira = seen.na_mira or police.target == n
		if ui.hud.police.quiet:
			seen.calada = true
			seen.cartao = seen.cartao or ui.hud.police._card.visible
			seen.aviso = seen.aviso or ui.hud._prompt_box.visible
		return false)
	_check(seen.na_mira, "quem passou na frente não entrou na mira")
	_check(seen.calada and not seen.cartao and not seen.aviso, "olhando o portão, a HUD fala de quem passa ou de quem está ao lado: %s" % [seen])
	await _seconds(0.2)
	_check(not ui.hud.police.quiet, "sem olhar, a HUD continuou calada")
	session.crowd.dismiss(n, true)


## Quem fica no lugar e olha na hora certa vê tudo; o relógio só anda ali; e o objetivo termina com o portão fechado.
func _vigia() -> void:
	var marlene := session.entities.npc("npc_marlene")
	world.time_of_day.set_hour(3.0)
	await _until(func() -> bool: return not marlene.visible, 2.0)
	var at_night := marlene.visible
	await _begin_watch()
	_check(not at_night and marlene.visible, "de madrugada (%s) ou na missão (%s), a barraca da Marlene está errada" % [at_night, marlene.visible])
	var gate := session.entities.door("portao_desmanche")
	_check(gate.is_open and watch.clock() == "08:36", "a vigia não começou com o portão aberto, às 8h36: %s" % watch.clock())
	_check(MissionManager.objective_text().begins_with("Observe"), "a HUD não diz o que fazer: %s" % MissionManager.objective_text())
	player.put(Vector3(757.0, 0.2, -526.0), 0.0)
	await _seconds(0.3)
	var at := watch.t
	await _seconds(1.5)
	_check(is_equal_approx(watch.t, at) and MissionManager.objective_text().begins_with("Volte") and _aim_of("vigia_feira"), "fora do lugar, a cena continuou ou a HUD não chama de volta")
	_go_to_table()
	await _check_quiet_hud()
	var caught := {"mostrou": false}
	var phone := func(w: String, _p: String) -> void: caught[w] = watch.clock() if is_instance_valid(watch) else ""
	EventBus.notification_requested.connect(phone)
	await _keep_looking(120.0, func() -> bool: return watch.is_noted("placas"))
	_check(watch.is_noted("porteiro") and watch.is_noted("placas"), "olhando, não anotou o porteiro e as placas")
	_check(not watch.cast.dirceu.is_busy() or watch.cast.dirceu.busy_by == watch, "o porteiro não está com a vigia")
	await _keep_looking(120.0, func() -> bool: return watch.is_noted("telefone"))
	_check(watch.is_noted("caue") and watch.is_noted("telefone"), "olhando, não anotou o aprendiz e o telefone")
	_check(String(caught.get("Anotado: 9h em ponto, o telefone do porteiro", "")).begins_with("09:0"), "o telefone não tocou às nove: %s" % [caught])
	await _keep_looking(120.0, _watch_over)
	EventBus.notification_requested.disconnect(phone)
	await _seconds(0.3)
	for f: String in ["porteiro", "placas", "caue", "telefone", "prensa"]:
		_check(GameState.get_flag("vigia_" + f, false) is bool and GameState.get_flag("vigia_" + f, false), "ficou sem '%s'" % f)
	_check(not GameState.flags.has("vigia_visto") and _objective() == "fim", "a vigia não terminou o objetivo: %s" % _objective())
	_check(not gate.is_open and gate.locked, "o portão não ficou fechado")
	_check(not session.entities.npc("npc_caue").visible and session.entities.npc("npc_caue").busy_by == null, "o aprendiz não foi devolvido")


## Salva no meio, recomeça do início. Chegar perto demais chama atenção: o portão se fecha antes da hora, o que faltava ver
## se perde e o essencial o parceiro conta. Quem entra sem plano é tirado de lá.
func _vigia_visto() -> void:
	await _begin_watch()
	await _seconds(6.0)
	_check(watch.t > 5.0, "a cena não andou: %.1f" % watch.t)
	SaveSystem.current_slot = SaveSystem.CAMPAIGN
	SaveSystem.save_game()
	session.end_session()
	_check(session.continue_game(), "a partida salva não abriu")
	await _until(func() -> bool: return is_instance_valid(watch) and watch.is_running(), 4.0)
	_check(_objective() == "vigiar" and is_instance_valid(watch) and watch.t < 3.0, "a vigia não recomeçou do início")
	SaveSystem.delete_save(SaveSystem.CAMPAIGN)
	SaveSystem.current_slot = SaveSystem.SHIFT
	_go_to_table()
	await _seconds(5.0)
	player.put(Vector3(737.0, 0.2, -540.0), 0.0)
	await _until(func() -> bool: return watch.noticed, 5.0)
	_check(watch.noticed and GameState.flags.has("vigia_visto"), "do lado do portão, ninguém notou a polícia")
	await _seconds(3.5)
	_check(not session.entities.door("portao_desmanche").is_open, "notaram, e o portão ficou aberto")
	player.put(Vector3(738.0, 0.2, -556.0), 0.0)
	await _seconds(2.5)
	_check(player.global_position.distance_to(WorldRegistry.get_target_position("vigia_feira")) < 3.0, "entrou sem plano e ficou: %s" % player.global_position)
	await _until(_watch_over, 100.0)
	await _seconds(0.3)
	_check(_objective() == "fim", "depois de notada, a vigia não terminou")
	_check(str(GameState.get_flag("vigia_telefone", "")) == "contado" and str(GameState.get_flag("vigia_prensa", "")) == "contado", "o parceiro não contou o essencial")
	_check(not GameState.flags.has("vigia_caue") and not GameState.flags.has("vigia_placas"), "anotou o que não viu")


# ------------------------------------------------------------------ prensa

## A fila anda até a vez do carro azul; o botão para; esquecida, para no susto; o porta-malas abre só com ela parada.
func _prensa() -> void:
	var m := session.entities.machine(PRESS)
	player.teleport(Vector3(780.0, 0.2, -560.0), 0.0)
	await _seconds(0.4)
	var left: Array[int] = []
	var heard: Array[String] = []
	var on_move := func(n: int) -> void: left.append(n)
	var on_stop := func(by: String) -> void: heard.append(by)
	var on_late := func() -> void: heard.append("tarde")
	var on_boot := func() -> void: heard.append("porta-malas")
	m.advanced.connect(on_move)
	m.stopped.connect(on_stop)
	m.too_late.connect(on_late)
	m.boot_opened.connect(on_boot)
	m.run(1.0, 0.5)
	_check(m.is_running() and m.switch.enabled and not m.hatch.enabled and m.left() == 3, "a prensa não ligou direito")
	var promised := m.time_left()
	var clock := {"t": 0.0}
	await _until(func() -> bool:
		clock.t += 1.0 / 60.0
		return left.size() == 2, 40.0)
	_check(left == [2, 1] and m.entered() == 2, "a fila não andou na ordem: %s" % [left])
	_check(absf(promised - clock.t - m.time_left()) < 1.0, "o tempo que falta não confere: %.1f prometidos, %.1f depois, faltam %.1f" % [promised, clock.t, m.time_left()])
	m.held = true
	var rest := m.time_left()
	await _seconds(1.0)
	_check(is_equal_approx(m.time_left(), rest), "parada para uma conversa, ela continuou")
	m.held = false
	player.put(m.get_interaction_point() + Vector3(0.3, -1.05, -1.1), PI)
	await _seconds(0.5)
	player.interactor.refresh()
	_check(player.interactor.current == m.switch, "do lado da prensa, o botão não se oferece")
	player.interactor.try_interact()
	await _seconds(0.3)
	_check(not m.is_running() and heard == ["ventura"] and m.hatch.enabled, "o botão não desligou: %s" % [heard])
	var boot := m.rider_spot()
	player.put(boot.origin - boot.basis.z * 1.5 + Vector3(0, 0.1 - boot.origin.y, 0), atan2(boot.basis.z.x, boot.basis.z.z) + PI)
	await _seconds(0.5)
	player.interactor.refresh()
	_check(player.interactor.current == m.hatch, "atrás do carro azul, o porta-malas não se oferece")
	player.interactor.try_interact()
	await _seconds(1.2)
	_check(heard == ["ventura", "porta-malas"] and not m.rider and not m.hatch.enabled, "o porta-malas não abriu: %s" % [heard])
	heard.clear()
	player.put(Vector3(780.0, 0.2, -560.0), 0.0)
	m.leave_stopped(2, true)
	_check(m.left() == 1 and m.entered() == 2 and m.hatch.enabled and not m.is_running(), "a prensa do jogo salvo não ficou como estava")
	m.run(0.5, 0.2)
	await _until(func() -> bool: return heard.has("susto"), 60.0)
	_check(heard == ["tarde", "susto"] and m.left() == 0 and not m.hatch.enabled, "ninguém desligou, e ela não parou no susto: %s" % [heard])
	await _until(func() -> bool: return m.hatch.enabled, 12.0)
	_check(m.hatch.enabled and is_equal_approx(m.last.position.z, PressLine.FIRST), "parada no susto, a esteira não tirou o carro azul de baixo da tampa")
	m.run(0.2, 0.2, true)
	await _seconds(15.0)
	_check(m.left() == 3 and m.is_running() and not m.switch.enabled, "só com a tampa, a fila andou")
	m.run(0.2, 0.2)
	player.put(Vector3(768.0, 1.2, -568.0), 0.0)
	await _seconds(6.0)
	_check(m.left() == 3, "desceu a tampa com Ventura em cima da esteira")
	m.reset()
	_check(not m.is_running() and m.cars.all(func(c: Node3D) -> bool: return c.visible), "não voltou ao começo")
	m.advanced.disconnect(on_move)
	m.stopped.disconnect(on_stop)
	m.too_late.disconnect(on_late)
	m.boot_opened.disconnect(on_boot)


# ------------------------------------------------------------------ operação com a prensa ligada

var raid: StoryFight:
	get:
		return session.mission_director.operation
var press: PressLine:
	get:
		return session.entities.machine(PRESS)


## Da mesa da feira à operação montada, com o plano `plan` e, para não demorar, a máquina no passo pedido.
func _begin_raid(plan: String, first: float = 48.0, pause: float = 14.0) -> bool:
	var def: Dictionary = StoryFight.data().desmanche
	def.perigo.primeiro = first
	def.perigo.intervalo = pause
	for v: String in def.variantes:
		def.variantes[v].erase("primeiro")
	for k: String in GameState.flags.keys():
		if k.begins_with("desmanche_como") or k.begins_with("caue_como") or k.begins_with(PRESS):
			GameState.flags.erase(k)
	GameState.set_flag("plano_porto", plan)
	_go_to_table()
	await _seconds(0.4)
	MissionManager.start_mission(RAID.id)
	return await _raid_ready()


func _raid_ready() -> bool:
	await _until(func() -> bool: return is_instance_valid(raid) and raid.fight != null and raid.fight.grid.is_ready(), 12.0)
	return _check(is_instance_valid(raid) and raid.fight != null and press.is_running(), "a operação não começou com a prensa ligada")


func _foe(key: String) -> Opponent:
	return raid._foes[key]


## Ponto do pátio, em [u, v].
func _yard(u: float, v: float) -> Vector3:
	return raid.at([u, v])


## Fala com quem está no comando e escolhe o jeito `way`. Falso se ele não foi oferecido.
func _argue(way: String) -> bool:
	if not DialogueManager.is_active():
		raid.fight.talk()
	await _advance_to_choice(20.0)
	if not way in _acts():
		return false
	await _choose(way)
	await _seconds(0.1)
	return true


## Algema e socorre até a operação acabar.
func _wrap_up(limit: float = 90.0) -> void:
	var bot := FightBot.new(raid.fight, 5)
	var t := 0.0
	while is_instance_valid(raid) and is_instance_valid(raid.fight) and raid.fight.phase != Confrontation.Phase.OVER and t < limit:
		bot.tick(1.0 / 60.0)
		await get_tree().physics_frame
		t += 1.0 / 60.0
	bot.stop()
	Input.action_release("sprint")


## Pelo portão, anunciando: abrem; conversando, contar quem está no carro faz a prensa parar; depois, ninguém repete o que
## já se sabe; e, com todos rendidos, o porta-malas se abre.
func _fala() -> void:
	if not await _begin_raid("portao"):
		return
	var f := raid.fight
	var gate := session.entities.door("portao_desmanche")
	_check(f.phase == Confrontation.Phase.SNEAK and f.din > 0.0 and "PRENSA" in f.alert, "a operação não avisa da prensa: '%s'" % f.alert)
	_check(partner.npc == null and f.allies.size() == 1, "o parceiro não passou para a operação")
	_check(not gate.is_open and not press.hatch.enabled, "o portão ou o porta-malas já estava aberto")
	player.put(_yard(-14.0, 25.0), 0.0)
	await _until(func() -> bool: return f.phase == Confrontation.Phase.STANDOFF, 3.0)
	_check(f.phase == Confrontation.Phase.STANDOFF, "diante do portão, Ventura não se anunciou")
	await _until(func() -> bool: return gate.is_open and gate.is_physics_processing() == false, 6.0)
	_check(gate.is_open, "ninguém abriu o portão")
	player.put(_yard(6.0, 12.0), -PI * 0.5)
	await _seconds(0.5)
	_check(f.leader().key == "nilo" and f.can_talk(), "não dá para falar com quem está na prensa")
	var before := press.time_left()
	_check(await _argue("menino"), "contar do rapaz não foi oferecido")
	_check(not press.is_running() and GameState.get_flag("caue_como") == "salvo" and GameState.get_flag("caue_como_quem") == "conversa",
		"contou, e a prensa não parou (faltavam %.0f s)" % before)
	_check(f.alert == "" and f.din == 0.0 and not f.parley.ways().has("menino") and f.parley.ways().has("vivo"), "depois de parar, a conversa não mudou")
	f.parley.will = 0.05
	_check(await _argue("vivo"), "mostrar que ele está vivo não foi oferecido")
	await _advance_to_end(20.0)
	await _until(func() -> bool: return f.active_foes().is_empty(), 6.0)
	_check(f.active_foes().is_empty(), "convencido, alguém seguiu armado")
	await _wrap_up()
	await _until(func() -> bool: return _objective() == "abrir", 4.0)
	_check(_objective() == "abrir" and GameState.get_flag("desmanche_como") == "conversa", "a operação acabou em '%s', objetivo '%s'" % [GameState.get_flag("desmanche_como"), _objective()])
	_check(press.hatch.enabled and press.entered() == int(GameState.get_flag(PRESS + StoryDanger.ENTERED)), "acabou, e o porta-malas não se oferece")
	var boot := press.rider_spot()
	player.put(boot.origin - boot.basis.z * 1.5 + Vector3(0, 0.1 - boot.origin.y, 0), atan2(boot.basis.z.x, boot.basis.z.z) + PI)
	await _seconds(0.4)
	player.interactor.refresh()
	player.interactor.try_interact()
	await _seconds(0.5)
	_check(_objective() == "fim" and not press.rider, "o porta-malas não abriu: %s" % _objective())


## Pela porta lateral, em silêncio: quem está ao lado da prensa é rendido por trás, o botão a desliga, e os outros
## estranham o silêncio.
func _botao() -> void:
	if not await _begin_raid("lateral", 60.0):
		return
	var f := raid.fight
	var nilo := _foe("nilo")
	_check(f.allies.is_empty() and partner.npc == null, "o parceiro devia esperar do lado de fora")
	# quem ronda entre a porta e a prensa veria a rendição: aqui, ele está do outro lado do pátio
	var italo := _foe("italo")
	italo.beat.clear()
	italo.npc.place(_yard(-36.0, -4.0), PI * 0.5)
	player.crouching = true
	player.put(nilo.position() + nilo.npc.global_transform.basis.z * 1.1, nilo.npc.rotation.y)
	await _seconds(0.3)
	_check(f.npc_prompt(nilo.npc) == "Render em silêncio", "nas costas de Nilo, não dá para render: '%s'" % f.npc_prompt(nilo.npc))
	f.npc_interacted(nilo.npc, player)
	await _until(func() -> bool: return not f.is_staging(), 20.0)
	_check(nilo.state == Opponent.State.CUFFED and f.phase == Confrontation.Phase.SNEAK and press.is_running(), "rendido Nilo, a fase é %s e ele está %s" % [
		Confrontation.Phase.find_key(f.phase), Opponent.State.find_key(nilo.state)])
	player.crouching = true
	player.put(press.get_interaction_point() + Vector3(0.3, -1.05, -1.1), PI)
	await _seconds(0.4)
	player.interactor.refresh()
	_check(player.interactor.current == press.switch, "do lado da prensa, o botão não se oferece")
	player.interactor.try_interact()
	await _seconds(0.3)
	_check(not press.is_running() and GameState.get_flag("caue_como") == "salvo" and GameState.get_flag("caue_como_quem") == "ventura", "o botão não valeu para a história")
	_check(f.phase == Confrontation.Phase.SNEAK, "estranharam antes da hora")
	await _seconds(2.2)
	_check(f.phase == Confrontation.Phase.STANDOFF, "a prensa parou e ninguém estranhou")
	await _until(func() -> bool: return not f.allies.is_empty(), 6.0)
	_check(f.allies.size() == 1, "o parceiro não entrou")


## Ninguém chega a tempo: a tampa desce, param no susto, e ele sai ferido, mas sai.
func _tarde() -> void:
	if not await _begin_raid("lateral", 1.0, 0.5):
		return
	var f := raid.fight
	await _until(func() -> bool: return press.left() == 0, 60.0)
	_check("AZUL" in f.alert and f.phase == Confrontation.Phase.SNEAK, "na vez do azul, a HUD diz '%s'" % f.alert)
	await _until(func() -> bool: return not press.is_running(), 30.0)
	_check(GameState.get_flag("caue_como") == "ferido" and GameState.get_flag("caue_como_quem") == "susto", "tarde demais, e a história diz '%s'" % GameState.get_flag("caue_como"))
	await _seconds(2.2)
	_check(f.phase == Confrontation.Phase.STANDOFF, "depois do grito, continuam como se nada fosse")
	_check(not press.hatch.enabled, "o porta-malas se abre com gente armada em volta")
	for o in f.active_foes():
		o.surrender()
	await _wrap_up()
	await _until(func() -> bool: return _objective() == "abrir", 4.0)
	await _until(func() -> bool: return press.hatch.enabled, 12.0)
	_check(_objective() == "abrir" and press.hatch.enabled, "a operação acabou e o porta-malas não se oferece (%s)" % _objective())


## Foi embora antes de ser notado: a fila volta ao começo e tudo recomeça. Rendidos todos com a prensa ligada, falta
## desligar. E a partida continuada a encontra como ficou.
func _volta() -> void:
	if not await _begin_raid("lateral", 2.0, 1.0):
		return
	await _until(func() -> bool: return press.entered() >= 1, 20.0)
	player.put(Vector3(739.0, 0.2, -400.0), 0.0)
	await _until(func() -> bool: return _objective() == "mesa", 4.0)
	_check(_objective() == "mesa" and not press.is_running() and press.left() == 3, "foi embora, e a fila não voltou: '%s', faltam %d" % [_objective(), press.left()])
	_go_to_table()
	if not await _raid_ready():
		return
	var f := raid.fight
	player.put(_yard(-1.0, 13.0), 0.0)
	f.announce(0.3)
	for o in f.active_foes():
		o.surrender()
	await _wrap_up()
	await _seconds(0.3)
	_check(is_instance_valid(raid) and press.is_running() and "Desligue" in MissionManager.objective_text(), "com todos rendidos e a prensa ligada, a HUD diz '%s'" % MissionManager.objective_text())
	press.stop("ventura")
	await _until(func() -> bool: return _objective() == "abrir", 4.0)
	var gone := press.entered()
	_check(_objective() == "abrir" and gone > 0, "desligou, e a operação não acabou: %s" % _objective())
	SaveSystem.current_slot = SaveSystem.CAMPAIGN
	SaveSystem.save_game()
	session.end_session()
	_check(press.left() == 3 and not press.hatch.enabled, "a prensa ficou parada no meio depois do fim da partida")
	_check(session.continue_game(), "a partida salva não abriu")
	await _seconds(0.8)
	_check(_objective() == "abrir" and press.entered() == gone and press.hatch.enabled, "continuada, a prensa tem %d carros a menos (eram %d)" % [press.entered(), gone])
	SaveSystem.delete_save(SaveSystem.CAMPAIGN)
	SaveSystem.current_slot = SaveSystem.SHIFT


# ------------------------------------------------------------------ perseguição

var hunt: StoryChase:
	get:
		return session.mission_director.chase


## Corta para a rua com os dois carros andando. Devolve o carro que foge (nulo se a cena não começar).
func _begin_hunt() -> TrafficCar:
	for k: String in GameState.flags.keys():
		if k.begins_with("fuga_aguiar"):
			GameState.flags.erase(k)
	player.teleport(Vector3(736.0, 0.2, -529.0), 0.0)
	await _seconds(0.3)
	MissionManager.start_mission(HUNT.id)
	await _until(func() -> bool: return is_instance_valid(hunt) and hunt.is_running(), 4.0)
	if not _check(is_instance_valid(hunt) and hunt.chase != null, "a perseguição não começou"):
		return null
	return hunt.other


func _ways_out() -> String:
	return "%s/%s" % [GameState.get_flag("fuga_aguiar", ""), GameState.get_flag("fuga_aguiar_como", "")]


## Tudo o que a cena usou voltou ao lugar?
func _check_over(where: String) -> void:
	_check(police.road.stop == null and police.is_idle(), "%s: a perseguição ficou presa em Ventura" % where)
	_check(not session.camera_rig.chase and not WorldRegistry.markers.has(CarChase.MARKER), "%s: sobrou câmera ou marca de fuga" % where)
	_check(partner.npc == session.entities.npc("npc_pacheco"), "%s: o parceiro sumiu" % where)


## A cena já abre com Ventura ao volante, o parceiro no carona e o personagem no carro que foge; quem corre atrás o faz
## parar, os dois se falam, e a história segue com a rua livre.
func _alcanca() -> void:
	var c := await _begin_hunt()
	if c == null:
		return
	_check(session.driving.phase == Driving.Phase.DRIVING and player.ride == car and car.linear_velocity.length() > 4.0, "Ventura não está ao volante, andando (%.1f m/s)" % car.linear_velocity.length())
	_check(partner.is_riding() and partner.npc.is_visible_in_tree(), "o parceiro não está no carona")
	var ahead := (c.position() - car.global_position).dot(-car.global_transform.basis.z)
	_check(ahead > 15.0 and ahead < 60.0 and c.v > 6.0, "ele está a %.0f m, a %.1f m/s" % [ahead, c.v])
	_check(MissionManager.objective_text().begins_with("Não perca"), "a HUD diz '%s'" % MissionManager.objective_text())
	_check(hunt.person.label() == DialogueManager.speaker_name("aguiar") and VehicleCatalog.plate_text(c.body.plate) == hunt.def.carro.placa, "não é ele: %s" % hunt.person.label())
	var told: Array[String] = []
	var hear := func(who: String, text: String, _s: float) -> void:
		if text != "":
			told.append("%s: %s" % [who, text])
	EventBus.subtitle_bark.connect(hear)
	var stop := hunt
	var r := await _hunt(c, 200.0)
	if r.fim == "" and is_instance_valid(stop) and stop.chase != null:
		stop.chase.pressure = 1.0
		await _until(func() -> bool: return stop.chase == null, 4.0)
	bot.stop()
	print("  %s: %.0f s, %.1f km, %.0f s perto, %d buscas, %d trancos, %d sustos" % ["%s (%s)" % [r.fim, r.como], r.t, r.km / 1000.0, r.perto, r.buscas, r.trancos, r.sustos])
	if _ways_out().begins_with("/"):
		await _until(func() -> bool: return not is_instance_valid(hunt) or hunt.phase == TrafficStop.Phase.WAITING, 30.0)
		_check(is_instance_valid(stop) and stop.phase == TrafficStop.Phase.WAITING and stop.npc != null and stop.npc.character_key == "aguiar", "ele não encostou")
	await _until(func() -> bool: return _objective() == "fim", 45.0)
	EventBus.subtitle_bark.disconnect(hear)
	if verbose:
		for l: String in told:
			print("    | ", l)
	_check(_objective() == "fim", "a história parou em '%s' (%s)" % [_objective(), _ways_out()])
	_check(GameState.get_flag("fuga_aguiar", "") in ["alcancado", "escapou"], "desfecho: '%s'" % _ways_out())
	_check(told.any(func(l: String) -> bool: return "compadre" in l), "o parceiro não disse quem é")
	await _seconds(0.5)
	_check_over("alcançado")
	_check(not traffic.cars.has(c) and session.crowd.guests.is_empty(), "o carro ou a pessoa ficou na rua")


## Preso numa rua sem saída, ou com o carro quebrado: também para, e o que se diz é outro.
func _encurrala() -> void:
	for how: String in ["cercado", "bateu"]:
		var c := await _begin_hunt()
		if c == null:
			return
		var stop := hunt
		await _seconds(2.0)
		stop.chase._close_in(how)
		_check(_ways_out() == "/" + how and stop.phase == TrafficStop.Phase.ORDERED, "%s: ele não se entregou (%s)" % [how, _ways_out()])
		bot.tail(c, 8.0)
		var t := 0.0
		while t < 45.0 and _objective() != "fim":
			await get_tree().physics_frame
			t += STEP
			if session.driving.car != null:
				bot.tick(STEP)
		_check(_objective() == "fim" and _ways_out() == "alcancado/" + how, "%s: a história não seguiu (%s, %s)" % [how, _objective(), _ways_out()])
		await _seconds(0.5)
		_check_over(how)
		await _clean()


## Sirene desligada: ele vai embora, some fora da vista, e a história segue.
func _deixa_ir() -> void:
	var c := await _begin_hunt()
	if c == null:
		return
	await _seconds(2.0)
	car.set_siren_mode(Vehicle.Siren.OFF)
	await _until(func() -> bool: return _objective() == "fim", 8.0)
	_check(_objective() == "fim" and GameState.get_flag("fuga_aguiar", "") == "desistiu", "desligou a sirene, e deu '%s' (%s)" % [_ways_out(), _objective()])
	_check_over("deixou ir")
	_check(player.ride == car and _is_free(), "Ventura não ficou ao volante")
	await _until(func() -> bool: return not is_instance_valid(hunt), 60.0)
	_check(not is_instance_valid(hunt) and not traffic.cars.has(c), "o carro continuou na rua")


## Sumiu de vista e não foi achado: a história segue sem ele.
func _perde() -> void:
	var c := await _begin_hunt()
	if c == null:
		return
	var stop := hunt
	await _seconds(1.0)
	car.set_siren_mode(Vehicle.Siren.SOUND)
	_put_patrol(Vector3(560.0, 0.0, -400.0))
	await _until(func() -> bool: return _phase() == CarChase.Phase.SEARCH, 15.0)
	await _seconds(0.1)
	_check(_phase() == CarChase.Phase.SEARCH and MissionManager.objective_text().begins_with("Procure"), "longe, a HUD diz '%s'" % MissionManager.objective_text())
	stop.chase.search_time = CarChase.SEARCH_TIME - 1.0
	await _until(func() -> bool: return _objective() == "fim", 5.0)
	_check(_objective() == "fim" and GameState.get_flag("fuga_aguiar", "") == "escapou", "perdeu de vista, e deu '%s' (%s)" % [_ways_out(), _objective()])
	_check_over("perdeu")
	await _until(func() -> bool: return not is_instance_valid(hunt), 60.0)
	_check(not is_instance_valid(hunt) and not traffic.cars.has(c), "o carro continuou na rua")


## O que interrompe não prende a história: cair, uma cinemática, ser levado para longe, ter a viatura bloqueada. Fim da
## partida: ninguém fica sabendo de nada. Salva no meio, a partida recomeça a fuga.
func _no_meio() -> void:
	for how: String in ["queda", "longe", "parado", "bloqueada"]:
		var c := await _begin_hunt()
		if c == null:
			return
		var stop := hunt
		await _seconds(1.5)
		match how:
			"queda":
				player.damage(500.0, "teste")
			"longe":
				player.teleport(Vector3(-171.0, 0.16, 19.6), PI)
			"parado":
				stop.chase._close_in("rendeu")
				await _until(func() -> bool: return hunt.phase == TrafficStop.Phase.WAITING, 30.0)
				player.teleport(Vector3(-171.0, 0.16, 19.6), PI)
			"bloqueada":
				car.locked = "Bloqueada"
				await _until(func() -> bool: return player.ride == null and _phase() == CarChase.Phase.SEARCH, 30.0)
				if _check(player.ride == null and _phase() == CarChase.Phase.SEARCH, "bloqueada: Ventura não desceu, ou a busca não começou"):
					stop.chase.search_time = CarChase.SEARCH_TIME - 1.0
		await _until(func() -> bool: return _objective() == "fim", 4.0)
		var want := "alcancado" if how == "parado" else "escapou"
		_check(_objective() == "fim" and GameState.get_flag("fuga_aguiar", "") == want, "%s: deu '%s' (%s)" % [how, _ways_out(), _objective()])
		await _seconds(2.5)
		_check(police.road.stop == null and not session.camera_rig.chase and not traffic.cars.has(c) and session.crowd.guests.is_empty(), "%s: sobrou alguma coisa" % how)
		await _clean()
	if await _begin_hunt() == null:
		return
	SaveSystem.current_slot = SaveSystem.CAMPAIGN
	SaveSystem.save_game()
	session.end_session()
	await _seconds(0.3)
	_check(hunt == null and police.road.stop == null and _ways_out() == "/", "no fim da partida, a história ficou sabendo: '%s'" % _ways_out())
	_check(session.continue_game(), "a partida salva não abriu")
	await _until(func() -> bool: return is_instance_valid(hunt) and hunt.is_running(), 5.0)
	_check(is_instance_valid(hunt) and hunt.chase != null and player.ride == car and partner.is_riding(), "continuada, a fuga não recomeçou")
	SaveSystem.delete_save(SaveSystem.CAMPAIGN)
	SaveSystem.current_slot = SaveSystem.SHIFT
