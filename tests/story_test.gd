extends "res://tests/road_test.gd"
## Teste do motor da história com viatura (MissionManager, MissionDirector, Partner, PartnerTalk), numa missão de mentira:
## o destino a que se vai dirigindo, o parceiro que entra em cena e conversa pelo caminho, e a partida continuada no meio.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/story_test.tscn [-- _viatura _viagem ... vezes=N]

const CASES := ["_viatura", "_viagem", "_parceiro", "_continua"]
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

var partner: Partner:
	get:
		return police.partner


func _ready() -> void:
	tag = "historia"
	MissionManager.missions[PLOT.id] = PLOT
	DialogueManager.dialogues[TALK] = {"start": "a", "lines": {"a": {"speaker": "pacheco", "text": "É aqui.", "next": "end"}}}
	WorldRegistry.register_poi("teste_longe", Vector3(66.0, 0.16, 12.0))
	await _run_cases(CASES)


func _clean() -> void:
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
