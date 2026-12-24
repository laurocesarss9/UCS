extends "res://tests/road_test.gd"
## Teste do motor da história com viatura (MissionManager, MissionDirector, Partner, PartnerTalk), numa missão de mentira:
## o destino a que se vai dirigindo, o parceiro que entra em cena e conversa pelo caminho, e a partida continuada no meio;
## a vigia (StoryWatch) e a prensa do ferro-velho (PressLine).
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/story_test.tscn [-- _viatura _viagem ... vezes=N]

const CASES := ["_viatura", "_viagem", "_parceiro", "_continua", "_vigia", "_vigia_visto", "_prensa"]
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

## A pé e longe, a HUD manda entrar na viatura; ao volante, aponta o destino; na porta, manda descer; e só vale a pé.
func _viatura() -> void:
	await _begin_plot()
	_check(car.visible and partner.npc == session.entities.npc("npc_pacheco"), "o cenário não trouxe a viatura e o parceiro")
	_check(MissionManager.objective_text() == "Entre na viatura" and _aim_of(CAR), "longe e a pé, a HUD não aponta a viatura: %s" % MissionManager.objective_text())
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


## Quem fica no lugar e olha na hora certa vê tudo; o relógio só anda ali; e o objetivo termina com o portão fechado.
func _vigia() -> void:
	await _begin_watch()
	var gate := session.entities.door("portao_desmanche")
	_check(gate.is_open and watch.clock() == "08:36", "a vigia não começou com o portão aberto, às 8h36: %s" % watch.clock())
	_check(MissionManager.objective_text().begins_with("Observe"), "a HUD não diz o que fazer: %s" % MissionManager.objective_text())
	player.put(Vector3(757.0, 0.2, -526.0), 0.0)
	await _seconds(0.3)
	var at := watch.t
	await _seconds(1.5)
	_check(is_equal_approx(watch.t, at) and MissionManager.objective_text().begins_with("Volte") and _aim_of("vigia_feira"), "fora do lugar, a cena continuou ou a HUD não chama de volta")
	_go_to_table()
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
	_check(heard == ["tarde", "susto"] and m.left() == 0 and m.hatch.enabled, "ninguém desligou, e ela não parou no susto: %s" % [heard])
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
