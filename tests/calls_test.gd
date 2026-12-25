extends "res://tests/game_test.gd"
## Teste dos chamados da Central (src/police/calls): cada tipo é oferecido, atendido e jogado até o
## fim, por mais de um caminho. Confere o lugar, as pessoas, as conversas (sem marcador sobrando),
## o desfecho, a reputação e que ninguém fica preso nem objeto fica para trás.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/calls_test.tscn [-- som_alto furto ...]
## (sem nomes, todos os tipos; "_theft_paid" roda só aquele caminho; "vezes=N" repete N vezes, em
## lugares diferentes)

const CASES := {
	"som_alto": ["_noise_deal", "_noise_seizure"],
	"discussao": ["_dispute_fair", "_dispute_taken", "_dispute_alone"],
	"furto": ["_theft_return", "_theft_paid", "_theft_arrest", "_theft_aboard", "_theft_lost"],
	"perdida": ["_lost_home", "_lost_alone"],
	"mal_subito": ["_medical_good", "_medical_late", "_medical_left"],
	"ronda": ["_patrol"],
	"denuncia": ["_report_observed", "_report_talk", "_report_search", "_report_aboard"],
	"assalto": ["_robbery_talk", "_robbery_silent", "_robbery_ignored", "_robbery_fight", "_robbery_mistake"],
	"porto": ["_port_words", "_port_disputes", "_port_theft", "_port_lunch", "_port_noise", "_port_reports", "_port_medical", "_port_patrol"],
	"promessa": ["_promise"],
	"central": ["_director"],
}


var calls: CallDirector
var patrol: Vehicle


func _ready() -> void:
	tag = "chamados"
	var kinds: Array = []
	var only: Array = []
	var times := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("vezes="):
			times = a.trim_prefix("vezes=").to_int()
		elif CASES.has(a):
			kinds.append(a)
		elif a.begins_with("_"):
			only.append(a)
	if kinds.is_empty():
		kinds = CASES.keys()
	if not await _start_shift(19.0):
		return
	calls = police.calls
	patrol = session.entities.vehicle(GameSession.SHIFT_CAR)
	patrol.set_present(false)            # a pé: quem leva os detidos é o apoio (ver _aboard)
	for k in times:
		for kind: String in kinds:
			for test: String in CASES[kind]:
				if not only.is_empty() and not only.has(test):
					continue
				var t0 := Time.get_ticks_msec()
				var f0 := Engine.get_physics_frames()
				await call(test)
				await _clean(test)
				print("· %s %s: %.1f s (%.0f s de jogo)" % [kind, test, (Time.get_ticks_msec() - t0) / 1000.0, (Engine.get_physics_frames() - f0) / 60.0])
	_finish()


# ------------------------------------------------------------------ comum

## Oferece, atende e leva Ventura até o lugar (ou, com `away`, até uma calçada a mais ou menos essa
## distância dele).
func _go(kind: String, forced: Dictionary = {}, away: float = 0.0) -> CallScene:
	CallBook.forced = forced
	for i in 5:
		if calls.offer(kind):
			break
		_move_away()
		await _seconds(0.5)
	CallBook.forced = {}
	_check(calls.state == CallDirector.State.OFFER, "%s não foi oferecido" % kind)
	if calls.scene == null:
		return null
	var s := calls.scene
	_check(s.place.distance_to(player.global_position) < s.reach.y + 30.0, "%s longe demais: %.0f m" % [kind, s.place.distance_to(player.global_position)])
	_check(not world.layout.is_inside_building(s.place.x, s.place.z), "%s dentro de um prédio em %s" % [kind, s.place])
	calls.accept()
	_check(WorldRegistry.markers.has("chamado"), "sem marcador do chamado")
	var at := s.place
	if away > 0.0:
		# a tantos metros de caminhada, pela calçada: em linha reta poderia ser um beco atrás de um muro
		var ped := world.layout.ped
		var best := INF
		for id in ped.nodes_near(s.place, away + 14.0):
			if ped.kinds[id] != PedGraph.Kind.WALK or ped.position(id).distance_to(s.place) > CallScene.SPAWN_RANGE - 4.0:
				continue
			var off := absf(PedGraph.length_of(ped.route(ped.position(id), s.place)) - away)
			if off < best:
				best = off
				at = ped.position(id)
	_put(at)
	await _until(func() -> bool: return s.entered, 6.0)
	_check(s.entered, "a cena não começou")
	await _seconds(0.4)
	for k: String in s.people:
		var n: NPC = s.people[k]
		var p := n.global_position
		_check(absf(p.y - s.ground(p).y) < 0.35, "%s fora do chão (%.2f m) em %s" % [k, p.y - s.ground(p).y, kind])
		_check(not world.layout.is_inside_building(p.x, p.z), "%s dentro de um prédio em %s" % [k, kind])
	for t: String in [s.status_text(), String(s.words.rua)] + s.audience_lines():
		_check(t != "" and not t.contains("{"), "texto do HUD: '%s'" % t)
	return s


## Leva o jogador sem o aviso de teletransporte (que desfaz o chamado). Se o ponto cair dentro de uma
## parede ou de um carro, vale o lugar livre mais perto.
func _put(p: Vector3) -> void:
	world.streamer.ensure_loaded(p)
	if calls.scene != null and not calls.scene._fits(calls.scene.ground(p)):
		p = calls.scene.free_near(p, 14.0, true)
	player.global_position = Vector3(p.x, world.layout.surface_height(p.x, p.z) + 0.1, p.z)
	player.velocity = Vector3.ZERO


func _move_away() -> void:
	var g := world.layout.ped
	var far := g.nodes_near(player.global_position, 390.0)
	for i in 40:
		var p := g.position(far[randi() % far.size()])
		# fora da pista: parado numa faixa de pedestres, seguraria a viatura que vai embora
		if p.distance_to(player.global_position) > 130.0 and p.distance_to(player.global_position) < 400.0 and not world.layout.is_carriageway(p.x, p.z):
			_put(p)
			return


func _talk(s: CallScene, key: String) -> void:
	var n: NPC = s.people[key]
	_near(n)
	await _seconds(0.15)
	_check(n._prompt() != "", "sem aviso de interação com %s em %s" % [key, s.kind])
	n._on_interacted(player)
	_check(DialogueManager.is_active(), "a conversa com %s não abriu" % key)
	# até a primeira escolha, ou até o fim da conversa que não tem nenhuma
	await _advance(20.0, func() -> bool: return not DialogueManager.is_active() or DialogueManager.is_awaiting_choice())


func _ended(kind: String, outcome: String) -> void:
	_check(calls.last_kind == kind and calls.last_outcome == outcome, "%s terminou em '%s', esperado '%s'" % [calls.last_kind, calls.last_outcome, outcome])


## Depois do desfecho: longe dali, tudo se desfaz e ninguém fica preso.
func _clean(test: String) -> void:
	if calls.state != CallDirector.State.QUIET or not police.is_idle():
		_fail("%s não terminou" % test)
		police.reset()
	await _seconds(1.0)
	_move_away()
	# a viatura pode ter dois sinais no caminho antes de chegar e levar quem foi detido
	await _until(func() -> bool: return calls._closing.is_empty() and get_tree().get_nodes_in_group("apoio").is_empty(), SUPPORT)
	var units := ""
	for u: SupportUnit in get_tree().get_nodes_in_group("apoio"):
		units += " %s: %s, espera %.1f, policial em %s, passo %d/%d, %d a bordo" % [u.kind, SupportUnit.Phase.keys()[u.phase], u._timer,
			str(u.officer.global_position) if u.officer != null else "-", u._walk_i, u._officer_path.size(), u._passengers.size()]
		if u.vehicle != null:
			units += ", faltam %.1f m, a %.1f m/s em %s, parada por '%s' (%s)" % [u.distance_left(), u.trip.car.v, u.vehicle.global_position, u.trip.car.why, u.trip.car.held_by]
	_check(units == "", "%s: a viatura não foi embora%s" % [test, units])
	_check(calls._closing.is_empty(), "%s: a cena não se desfez" % test)
	for s in calls._closing.duplicate():
		print("    sobra: ", s._leaving, " filhos ", s.get_children())
	police.reset()
	await _seconds(0.3)
	# quem se encolheu leva alguns segundos para se levantar; quem correu, para chegar aonde ia
	await _until(func() -> bool: return get_tree().get_nodes_in_group(Panic.GROUP).is_empty(), 28.0)
	_check(WorldRegistry.markers.is_empty(), "%s: marcadores sobrando %s" % [test, WorldRegistry.markers.keys()])
	_check(not DialogueManager.is_active() and player.control_enabled, "%s: controle preso" % test)
	# quem está subindo ou descendo de um ônibus é assunto da linha, não da cena
	var bus := session.traffic.buses
	var stuck := (session.crowd.active + session.crowd.guests).filter(func(n: NPC) -> bool: return (n.busy_by != null or n.held) and n.busy_by != bus)
	_check(stuck.is_empty(), "%s: %d pessoas presas: %s" % [test, stuck.size(), "; ".join(stuck.map(func(n: NPC) -> String:
		var by: Object = n.busy_by
		return "%s em %s, %s, por %s%s" % [n.name, n.global_position, n.rig.pose, by.name if by is Node else str(by),
			" (ativo: %s)" % by.active if by is Panic else ""]))])
	var left := session.crowd.guests.filter(func(n: NPC) -> bool: return n.busy_by != bus)
	_check(left.is_empty(), "%s: %d figurantes de cena esquecidos" % [test, left.size()])
	_check(player.rig.pose == "idle", "%s: pose do Ventura: %s" % [test, player.rig.pose])


# ------------------------------------------------------------------ som alto

func _noise_deal() -> void:
	var s: CallNoise = await _go("som_alto")
	if s == null:
		return
	for back: float in [2.5, 4.0, 5.5]:
		var q := s.free_near(s.place - s.curb * back, 0.6)
		_check(not world.layout.is_inside_building(q.x, q.z), "lugar livre dentro de um prédio, a %.1f m da calçada de %s" % [back, s.place])
	var rep := int(GameState.reputation.comunidade)
	_check(s._music.playing or s._music.stream == null, "a música não está tocando")
	_check(s.people.size() >= 5, "festa com %d pessoas" % s.people.size())
	await _talk(s, "vizinho")
	_check(not _choice_text().contains("{"), "marcador sobrando: %s" % _choice_text())
	await _choose("marca:ouviu")
	await _advance_to_end()
	await _talk(s, "dono")
	_check(_acts().has("fim:acordo"), "quem ouviu a vizinha pode explicar: %s" % str(_acts()))
	await _choose("fim:acordo")
	await _advance_to_end()
	_ended("som_alto", "acordo")
	_check(s._loud < 0.5, "o som não baixou")
	_check(int(GameState.reputation.comunidade) == rep + 3, "o acordo melhora a relação")


func _noise_seizure() -> void:
	var s: CallNoise = await _go("som_alto")
	if s == null:
		return
	await _talk(s, "dono")
	_check(not _acts().has("fim:acordo"), "sem ouvir a vizinha não há acordo")
	await _choose("marca:pediu")
	await _advance_to_choice()
	_check(_acts().has("fim:combinado") and not _acts().has("marca:pediu"), "pedir com jeito abre o combinado: %s" % str(_acts()))
	await _choose("fim:apreensao")
	await _advance_to_end()
	_ended("som_alto", "apreensao")
	await _until(func() -> bool: return s._speaker == null, 60.0)
	_check(s._speaker == null, "a caixa de som não foi recolhida")


# ------------------------------------------------------------------ discussão

func _dispute_fair() -> void:
	for id: String in ["conta", "retrovisor", "ponto"]:
		var s: CallDispute = await _go("discussao", {"pretextos": id})
		if s == null:
			return
		if id == "retrovisor":
			_check(s.get_child_count() >= 1, "sem a bicicleta em cena")
		await _talk(s, "a")
		_check(not _acts().has("fim:justo"), "sem ouvir os dois não há saída justa")
		await _choose("")
		await _advance_to_end()
		await _talk(s, "b")
		await _choose("fim:justo")
		await _advance_to_end(14.0)
		_ended("discussao", "justo")
		if id != "ponto":
			await _clean("_dispute_fair " + id)


func _dispute_taken() -> void:
	var s: CallDispute = await _go("discussao")
	if s == null:
		return
	await _talk(s, "b")
	await _choose("fim:conduzidos")
	await _advance_to_end()
	_ended("discussao", "conduzidos")
	_check(s._unit != null, "nenhuma viatura foi chamada")
	if s._unit == null:
		return
	var taken: Array[NPC] = []
	var a: NPC = s.people.a          # (a cena se desfaz assim que a viatura leva os dois)
	var b: NPC = s.people.b
	s._unit.handed_over.connect(func(n: NPC) -> void: taken.append(n))
	await _until(func() -> bool: return taken.size() == 2, 70.0)
	if taken.size() < 2:
		_move_away()          # no alto do morro a descida é longa: sem ninguém para ver, acaba na hora
		await _until(func() -> bool: return taken.size() == 2, 25.0)
	_check(taken.has(a) and taken.has(b), "os dois não entraram na viatura (%d)" % taken.size())


func _dispute_alone() -> void:
	var s: CallDispute = await _go("discussao")
	if s == null:
		return
	_put(s.place + s.along * 9.0)
	for i in Quarrel.SHOVES:
		_check(calls.state == CallDirector.State.ACTIVE, "acabou antes da hora")
		var before := s.quarrel.tension
		await _seconds(1.0)
		_check(s.quarrel.tension > before or s.quarrel.shoving > 0.0, "a tensão não sobe")
		s.quarrel.tension = 0.98       # (de verdade, leva perto de um minuto)
		await _until(func() -> bool: return calls.scene == null or s.quarrel.shoves > i, 6.0)
		await _seconds(2.0)
	_ended("discussao", "sozinhos")


# ------------------------------------------------------------------ furto

func _hunt(case_id: String) -> CallTheft:
	var s: CallTheft = await _go("furto", {"variantes": case_id})
	return s if s != null and await _start_hunt(s) else null


## Ouve a vítima e confere que quem levou e quem se parece com ele estão na rua.
func _start_hunt(s: CallTheft) -> bool:
	await _talk(s, "vitima")
	_check(s.marks.has("descricao"), "a vítima não descreveu")
	_check(not _choice_text().contains("{"), "marcador sobrando: %s" % _choice_text())
	DialogueManager.choose(_acts().size() - 1)
	await _advance_to_end()
	await _seconds(0.5)
	_check(s._hunt >= 0.0 and s.has("suspeito"), "a busca não começou")
	if not s.has("suspeito"):
		return false
	var n: NPC = s.people.suspeito
	_check(n.is_walking() and n.busy_by == null, "quem levou deveria estar andando na rua")
	_check(n.global_position.distance_to(s.place) > 25.0, "quem levou está perto demais (%.0f m)" % n.global_position.distance_to(s.place))
	_check(String(WorldRegistry.markers.chamado.kind) == "area", "a busca é numa área")
	for k in CallTheft.LOOKALIKES:
		if s.has("parecido%d" % k):
			var m := Descriptor.match_score((s.files.suspeito as PersonFile).appearance, (s.files["parecido%d" % k] as PersonFile).appearance)
			_check(m >= CallTheft.MATCH and m < 0.99, "parecido%d bate %.2f com a descrição" % [k, m])
	return true


func _theft_return() -> void:
	var s := await _hunt("celular")
	if s == null:
		return
	# primeiro, alguém parecido: há motivo para parar, mas não é a pessoa
	if s.has("parecido0"):
		var wrong: NPC = s.people.parecido0
		_put(wrong.global_position + Vector3(1.5, 0, 0))
		var e := await _stop(wrong)
		if e != null:
			_check(e.has_reason(), "a descrição dá motivo para parar quem se parece")
			await _choose("pergunta")
			await _advance_to_choice()
			_check(not e.found, "o parecido não tem nada")
			await _choose("liberar")
			await _advance_to_choice()
			await _choose("liberar_gentil")
			await _advance_to_end()
			await _seconds(0.2)
			_check(calls.state == CallDirector.State.ACTIVE and s._result == "", "o chamado continua depois do engano")
	var n: NPC = s.people.suspeito
	_put(n.global_position + Vector3(1.5, 0, 0))
	var e := await _stop(n)
	if e == null:
		return
	if e.found or not _acts().has("revistar"):
		await _choose("pergunta")
	else:
		await _choose("revistar")
	await _advance_to_choice(14.0)
	_check(e.found, "o objeto apareceu")
	_check(not _acts().has("pagar"), "celular não se paga")
	await _choose("devolver")
	await _advance_to_end()
	await _seconds(0.2)
	_check(s._result == "devolvido" and calls.state == CallDirector.State.ACTIVE, "falta devolver à vítima: '%s'" % s._result)
	await _back(s)
	_ended("furto", "devolvido")


func _theft_paid() -> void:
	var s := await _hunt("leite")
	if s == null:
		return
	_check(s._shop.kind == "padaria", "o leite é da padaria")
	var n: NPC = s.people.suspeito
	_put(n.global_position + Vector3(1.5, 0, 0))
	var rep := int(GameState.reputation.comunidade)
	var e := await _stop(n)
	if e == null:
		return
	await _choose("pergunta")
	await _advance_to_choice()
	_check(e.found and _acts().has("pagar"), "quem tem fome conta, e dá para pagar: %s" % str(_acts()))
	await _choose("pagar")
	await _advance_to_end()
	await _seconds(0.2)
	_check(n.busy_by == null and n.visible, "a pessoa foi embora")
	await _back(s)
	_ended("furto", "pago")
	_check(int(GameState.reputation.comunidade) == rep + 5, "pagar a conta melhora a relação")


func _theft_arrest() -> void:
	var s := await _hunt("bolsa")
	if s == null:
		return
	var n: NPC = s.people.suspeito
	_put(n.global_position + Vector3(1.5, 0, 0))
	var e := await _stop(n)
	if e == null:
		return
	await _choose("conduzir")
	await _advance_to_end(12.0)
	await _seconds(0.3)
	_check(police.custody != null and police.custody.justified, "a vítima apontou: condução com motivo")
	if police.custody == null:
		return
	if not await _support_here(police.custody):
		return
	var u := police.custody.support
	_put(u.meeting_point() + Vector3(1.2, 0, 0.6))
	n.global_position = player.global_position + Vector3(0.6, 0, 0.6)
	police.custody.follower.reset()
	await _until(func() -> bool: return u.npc_prompt(u.officer) != "", 12.0)
	u.npc_interacted(u.officer, player)
	await _advance_to_end()
	await _seconds(0.3)
	_check(s._result == "conduzido", "depois da viatura, voltar à vítima: '%s'" % s._result)
	await _back(s)
	_ended("furto", "conduzido")


## De viatura: com quem levou já no banco de trás, Ventura passa na vítima antes de ir à delegacia.
func _theft_aboard() -> void:
	var s := await _hunt("bolsa")
	if s == null:
		return
	var n: NPC = s.people.suspeito
	_put(n.global_position + Vector3(1.5, 0, 0))
	if await _stop(n) == null:
		return
	await _choose("conduzir")
	await _advance_to_end(12.0)
	if not await _aboard(n):
		return
	_check(s._result == "conduzido" and not s.has("suspeito"), "no carro, o chamado não seguiu adiante: '%s'" % s._result)
	_check(calls.state == CallDirector.State.ACTIVE and WorldRegistry.markers.has("chamado"), "sem o caminho de volta à vítima")
	await _back(s)
	_ended("furto", "conduzido")
	_check(police.custody != null and police.custody.ride.is_aboard() and police.custody.npc == n, "o fim do chamado desfez a custódia")
	police.reset()
	patrol.set_present(false)
	_check(not n.visible and police.is_idle(), "a pessoa ficou na viatura")


## Encosta a viatura ao lado de Ventura e põe no banco de trás quem ele acabou de algemar.
func _aboard(n: NPC) -> bool:
	if not _check(police.custody != null, "a custódia não começou"):
		return false
	var near := world.layout.streets.nearest(player.global_position)
	patrol.repair()
	patrol.set_present(true)
	patrol.place((near.lane as RoadNetwork.Lane).at(near.s) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir((near.lane as RoadNetwork.Lane).dir))
	patrol.release()
	await _seconds(0.4)
	player.global_position = patrol.door_point(Vehicle.REAR_RIGHT) + patrol.global_transform.basis * Vector3(0.7, 0.1, 0.3)
	n.global_position = patrol.door_point(Vehicle.REAR_RIGHT) + patrol.global_transform.basis * Vector3(0.9, 0.0, 1.6)
	police.custody.follower.reset()
	await _seconds(2.0)
	_check(police.custody.support == null, "com a viatura ao lado, pediu apoio")
	police.use_rear_door(patrol, Vehicle.REAR_RIGHT)
	await _until(func() -> bool: return police.custody == null or police.custody.ride.is_aboard(), 10.0)
	return _check(police.custody != null and police.custody.ride.is_aboard(), "não sentou no banco de trás")


func _theft_lost() -> void:
	var s := await _hunt("remedio")
	if s == null:
		return
	s._hunt = CallTheft.LIMIT_TIME
	await _seconds(0.3)
	_check(s._result == "sumiu", "quem levou sumiu")
	await _back(s)
	_ended("furto", "sumiu")


func _back(s: CallScene) -> void:
	_put((s.people.vitima as NPC).global_position + Vector3(1.4, 0, 0))
	await _seconds(0.3)
	var n: NPC = s.people.vitima
	_near(n)
	_check(n._prompt() != "", "a vítima espera a resposta")
	n._on_interacted(player)
	await _advance_to_end(12.0)
	await _seconds(0.2)


# ------------------------------------------------------------------ pessoa perdida

func _lost_home() -> void:
	var s: CallLost = await _go("perdida")
	if s == null:
		return
	_check((s.files.idoso as PersonFile).age >= 60, "a pessoa perdida é idosa")
	await _talk(s, "idoso")
	DialogueManager.choose(0)
	await _advance_to_end(20.0)
	_check(s._follow != null, "a pessoa não veio junto")
	if s._follow == null:
		return
	var g := world.layout.ped
	var path := g.find_path(g.nearest(player.global_position, 30.0), g.nearest(s.door(), 30.0))
	_check(PedGraph.length_of(path) < 420.0, "caminho longo demais: %.0f m" % PedGraph.length_of(path))
	path.append(s.door())
	var elder: NPC = s.people.idoso
	var worst := 0.0
	# um trecho do começo e o fim do caminho (andar tudo levaria minutos)
	var total := PedGraph.length_of(path)
	var last := CityRoutine._cut(path, clampf(1.0 - 14.0 / maxf(total, 1.0), 0.0, 1.0))
	var jumped := total < 40.0
	var stick := BotStick.new(player)
	player.walking = true
	for p in (path if jumped else path.slice(0, 3) + last):
		if not jumped and last.size() > 0 and p == last[0]:
			jumped = true
			_put(p)
			elder.global_position = player.global_position + Vector3(0.8, 0, 0.4)
			s._follow.reset()
			await _seconds(0.2)
		var t := 0.0
		while t < 14.0 and DialogueManager.active_id != "chamado":
			var d := p - player.global_position
			d.y = 0.0
			if d.length() < 0.4:
				break
			# no passo dela: não dispara na frente
			if player.global_position.distance_to(elder.global_position) < 3.2:
				stick.push(d, 1.0 / 60.0)
			else:
				stick.rest()
			worst = maxf(worst, player.global_position.distance_to(elder.global_position))
			await get_tree().physics_frame
			t += 1.0 / 60.0
		_check(t < 14.0, "o caminho travou em %s: Ventura em %s, a pessoa em %s, a %.1f m (rastro %d, parada %s, conversa '%s')" % [p, player.global_position,
			elder.global_position, player.global_position.distance_to(elder.global_position), s._follow._trail.size(), s._follow.stopped, DialogueManager.active_id])
		if DialogueManager.active_id == "chamado":
			break
	stick.drop()
	player.walking = false
	_check(worst < 6.0, "ela ficou para trás: %.1f m" % worst)
	_check(DialogueManager.active_id == "chamado", "a chegada não começou (faltam %.1f m)" % elder.global_position.distance_to(s.door()))
	if DialogueManager.active_id != "chamado":
		calls.give_up()
		return
	await _advance_to_choice(20.0)
	await _choose("fim:entregue")
	await _advance_to_end()
	_ended("perdida", "entregue")


func _lost_alone() -> void:
	var s: CallLost = await _go("perdida")
	if s == null:
		return
	await _talk(s, "idoso")
	DialogueManager.choose(1)
	await _advance_to_end(20.0)
	_put(s.place + s.along * 60.0)
	await _seconds(0.5)
	_ended("perdida", "sozinha")


# ------------------------------------------------------------------ mal súbito

func _medical_good() -> void:
	var s: CallMedical = await _go("mal_subito")
	if s == null:
		return
	_check((s.people.vitima as NPC).rig.pose == "sit_floor", "a vítima está sentada no chão")
	DialogueManager.line_started.connect(_watch_camera)
	await _talk(s, "acomp")
	await _choose("bom:espaco")
	await _advance_to_choice()
	_check(player.rig.pose == "tend", "Ventura se ajoelha: %s" % player.rig.pose)
	await _choose("bom:conversa")
	await _advance_to_choice()
	await _choose("bom:mao")
	await _advance_to_end()
	DialogueManager.line_started.disconnect(_watch_camera)
	_check(s._waiting and s._unit != null, "a ambulância foi chamada")
	await _until(func() -> bool: return DialogueManager.active_id == "chamado", 60.0)
	_check(DialogueManager.active_id == "chamado", "o socorrista não falou")
	if DialogueManager.active_id != "chamado":
		return
	_check(s._unit.officer.global_position.distance_to((s.people.vitima as NPC).global_position) < 2.2, "o socorrista foi até a vítima")
	var taken: Array[NPC] = []
	s._unit.handed_over.connect(func(n: NPC) -> void: taken.append(n))
	await _advance_to_end(14.0)
	_ended("mal_subito", "bom")
	await _until(func() -> bool: return taken.size() == 1, 40.0)
	_check(taken.size() == 1, "a vítima não embarcou")


## Numa roda de gente, a câmera da conversa não cai dentro de ninguém.
func _watch_camera(line: Dictionary) -> void:
	await get_tree().process_frame
	var eye: Vector3 = session.camera_rig._shot_from
	for n: Node3D in session.crowd.people_near(eye, 2.0):
		var d := Vector2(n.global_position.x - eye.x, n.global_position.z - eye.z).length()
		_check(d > 0.36, "a câmera está a %.2f m do corpo de alguém em \"%s\"" % [d, String(line.get("text", "")).left(40)])


func _medical_late() -> void:
	calls.offer("mal_subito")
	if calls.scene == null:
		_fail("mal súbito não foi oferecido")
		return
	var s: CallMedical = calls.scene
	calls.accept()
	s._eta = 6.0
	_put(s.place + Vector3(12, 0, 0))
	await _until(func() -> bool: return calls.state == CallDirector.State.QUIET, 20.0)
	_ended("mal_subito", "tarde")
	var taken: Array[NPC] = []
	s._unit.handed_over.connect(func(n: NPC) -> void: taken.append(n))
	await _until(func() -> bool: return taken.size() == 1, 90.0)
	_check(taken.size() == 1, "a ambulância não levou a pessoa")


## Ventura vai embora com a ambulância a caminho: o paciente espera e ela o leva do mesmo jeito.
func _medical_left() -> void:
	calls.offer("mal_subito")
	if calls.scene == null:
		_fail("mal súbito não foi oferecido")
		return
	var s: CallMedical = calls.scene
	calls.accept()
	s._eta = 6.0
	_put(s.place + Vector3(12, 0, 0))
	await _until(func() -> bool: return calls.state == CallDirector.State.QUIET, 20.0)
	var v: NPC = s.people.vitima
	var at := v.global_position
	var taken: Array[NPC] = []
	s._unit.handed_over.connect(func(n: NPC) -> void: taken.append(n))
	_move_away()
	await _seconds(2.0)
	_check(player.global_position.distance_to(at) > 60.0, "Ventura deveria estar longe")
	_check(v.visible and v.global_position.distance_to(at) < 0.5, "o paciente sumiu antes de a ambulância chegar")
	await _until(func() -> bool: return taken.size() == 1, 90.0)
	_check(taken.size() == 1 and taken[0] == v, "com Ventura longe, a ambulância não levou o paciente")


# ------------------------------------------------------------------ ronda

func _patrol() -> void:
	var s: CallPatrol = await _go("ronda")
	if s == null:
		return
	(GameState.service.registros as Array).clear()          # a lista guarda só os últimos: repetindo o caso, encheria
	for i in CallPatrol.POINTS:
		_put(s._points[i].pos)
		await _seconds(0.5)
		_check(s.has("local%d" % i), "ninguém no ponto %d" % i)
		if not s.has("local%d" % i):
			return
		await _talk(s, "local%d" % i)
		if i == 0:
			await _choose("rumor")
		else:
			DialogueManager.choose(1)
		await _advance_to_end()
		await _seconds(0.1)
	_ended("ronda", "feita")
	_check((GameState.service.registros as Array).size() == 2, "o rumor e a ronda não foram para a folha de serviço")


# ------------------------------------------------------------------ assalto

func _begin_robbery(id: String, away: float = 21.0) -> CallRobbery:
	var s: CallRobbery = await _go("assalto", {"variantes": id}, away)
	if s == null:
		return null
	_check(s.fight != null and s.fight.phase == Confrontation.Phase.SNEAK, "%s: o confronto começa sem ninguém perceber" % id)
	if s.fight == null:
		return null
	var l := s.fight.foes[0]
	_check(l.has_gun_out() and l.threatens == s.people.vitima, "%s: a arma está apontada para quem atende" % id)
	_check(police.is_threat(l.npc), "%s: quem ameaça alguém é ameaça" % id)
	return s


## Espera a situação se resolver com um robô que termina o serviço (algemar, socorrer).
func _wrap_up(s: CallRobbery, limit: float = 60.0) -> void:
	var bot := FightBot.new(s.fight)
	var t := 0.0
	while t < limit and s.how == "" and s.fight != null:
		bot.tick(1.0 / 60.0)
		await get_tree().physics_frame
		t += 1.0 / 60.0
	bot.stop()
	_check(s.how != "", "o assalto se resolve (%.0f s, loja em %s, Ventura em %s, outros: %s)" % [t, s.place, player.global_position,
		s.fight.foes.map(func(o: Opponent) -> String: return "%s em %s" % [Opponent.State.keys()[o.state], o.npc.global_position]) if s.fight != null else []])


## Conversando, nas três histórias.
func _robbery_talk() -> void:
	for id: String in ["nervoso", "dupla", "cobrador"]:
		GameState.flags.erase("pista_cobranca")
		var s := await _begin_robbery(id)
		if s == null:
			return
		await _seconds(6.0)
		if not await _settle_by_talking(s, id):
			return
		_check(s.how == ("brinquedo" if id == "nervoso" else "conversa"), "%s: terminou em '%s'" % [id, s.how])
		await _seconds(0.3)
		await _talk(s, "vitima")
		match id:
			"nervoso":
				DialogueManager.choose(0)
				await _advance_to_end()
				_ended("assalto", "relatorio_inteiro")
			"dupla":
				DialogueManager.choose(1)
				await _advance_to_end()
				_ended("assalto", "registrado")
			"cobrador":
				DialogueManager.choose(0)
				await _advance_to_end()
				_ended("assalto", "pista_cobranca")
				_check(GameState.get_flag("pista_cobranca") == true, "a pista fica guardada")
		if id != "cobrador":
			await _clean("_robbery_talk " + id)


func _settle_by_talking(s: CallRobbery, id: String) -> bool:
	_check(s.fight.phase in [Confrontation.Phase.SNEAK, Confrontation.Phase.STANDOFF], "%s: ninguém dispara sozinho" % id)
	s.fight.alarm(s.fight.foes[0])
	await _seconds(0.6)
	_check(s.people.vitima.rig.pose == "cower", "%s: quem atende se abaixa" % id)
	# chega mais perto, andando, para conversar
	var l := s.fight.leader()
	await _walk_player(l.position().lerp(player.global_position, 11.0 / maxf(l.position().distance_to(player.global_position), 11.0)), 12.0)
	_check(s.fight != null and s.fight.can_talk(), "%s: dá para conversar" % id)
	if s.fight == null or not s.fight.can_talk():
		return false
	police.give_order()
	await _seconds(0.2)
	await _talk_down(s.fight)
	await _seconds(0.5)
	_check(l.state == Opponent.State.SURRENDER, "%s: larga a arma conversando" % id)
	await _wrap_up(s)
	return s.how != ""


## Chega abaixado pelas costas de quem aponta a arma, por um lado em que Ventura caiba.
func _sneak_behind(s: CallScene, o: Opponent) -> bool:
	player.crouching = true
	for r: float in [1.7, 1.4, 2.0]:
		for deg: float in [0.0, 25.0, -25.0, 50.0, -50.0, 70.0, -70.0]:
			var p := s.ground(o.position() + o.npc.global_transform.basis.z.rotated(Vector3.UP, deg_to_rad(deg)) * r)
			if not s._fits(p):
				continue
			_put(p)
			await _seconds(0.2)
			if o.npc._prompt() == "Render em silêncio":
				return true
	return false


## Por trás, sem ninguém perceber.
func _robbery_silent() -> void:
	var s := await _begin_robbery("cobrador")
	if s == null:
		return
	var o := s.fight.foes[0]
	if not _check(await _sneak_behind(s, o), "pelas costas: '%s' (percebeu %.2f, a %.2f m, fase %d, abaixado %s, em %s)" % [o.npc._prompt(), o.aware,
			o.position().distance_to(player.global_position), s.fight.phase, player.is_low(), str(o.position())]):
		return
	o.npc._on_interacted(player)
	await _until(func() -> bool: return s.how != "", 14.0)
	_check(s.how == "silencio", "rendição silenciosa: '%s'" % s.how)
	await _talk(s, "vitima")
	DialogueManager.choose(1)
	await _advance_to_end()
	_ended("assalto", "calou")


## Ninguém aparece: vão embora com o dinheiro, correndo pela rua até sumir.
func _robbery_ignored() -> void:
	var s := await _begin_robbery("dupla", 60.0)
	if s == null:
		return
	s._left = 2.0
	await _until(func() -> bool: return s.how != "" or calls.state == CallDirector.State.QUIET, 30.0)
	_check(s.how == "fugiram", "sem polícia, fogem: '%s'" % s.how)
	_check(session.crowd._running.size() >= 1, "e saem correndo pela rua (%d)" % session.crowd._running.size())
	if calls.state == CallDirector.State.ACTIVE:
		await _talk(s, "vitima")
		await _advance_to_end()
	_ended("assalto", "fugiram")
	_move_away()
	await _until(func() -> bool: return session.crowd._running.is_empty(), 20.0)
	_check(session.crowd._running.is_empty(), "e somem quando ninguém vê")


## O apoio chega a pé e ajuda no confronto.
func _robbery_fight() -> void:
	var s := await _begin_robbery("dupla", 24.0)
	if s == null:
		return
	s._backup_t = 1.0
	await _until(func() -> bool: return s._officer != null, 6.0)
	_check(s._officer != null, "o apoio surge na esquina")
	if s._officer == null:
		return
	_check(s._officer.global_position.distance_to(player.global_position) > 30.0, "longe da vista (%.0f m)" % s._officer.global_position.distance_to(player.global_position))
	await _until(func() -> bool: return s._joined, 45.0)
	_check(s._joined and s.fight != null and s.fight.allies.size() == 1, "e entra na situação (loja em %s, Ventura em %s, apoio em %s, ponto %d de %d: %s)" % [s.place, player.global_position,
		s._officer.global_position if s._officer != null else Vector3.INF, s._i, s._path.size(), s._path[s._i] if s._i < s._path.size() else Vector3.INF])
	if s.fight == null:
		return
	player.use_input_override = true
	s.fight.open_fire(false)
	await _wrap_up(s, 120.0)
	player.use_input_override = false
	_check(s.how in ["rendicao", "feridos", "fugiram"], "com disparos: '%s'" % s.how)
	if s.how == "" or calls.state != CallDirector.State.ACTIVE:
		return
	await _seconds(0.4)
	_near(s.people.vitima)
	await _seconds(0.2)
	(s.people.vitima as NPC)._on_interacted(player)
	await _advance(20.0, func() -> bool: return not DialogueManager.is_active() or DialogueManager.is_awaiting_choice())
	if DialogueManager.is_awaiting_choice():
		DialogueManager.choose(1)
	await _advance_to_end()
	_check(calls.last_kind == "assalto" and calls.last_outcome in ["com_feridos", "registrado", "fugiram"], "fim: '%s'" % calls.last_outcome)


## Atirar em quem segurava um brinquedo.
func _robbery_mistake() -> void:
	var s := await _begin_robbery("nervoso")
	if s == null:
		return
	var rep := int(GameState.reputation.comunidade)
	var o := s.fight.foes[0]
	s.fight.shots += 1
	s.fight.open_fire(true)
	if o.is_active():
		o.fall()
	else:
		o.state = Opponent.State.WOUNDED          # já tinha largado
	await _wrap_up(s)
	_check(s.how == "engano", "brinquedo: '%s'" % s.how)
	_check(int(GameState.reputation.comunidade) <= rep - 7, "pesa na reputação (%d → %d)" % [rep, int(GameState.reputation.comunidade)])
	await _seconds(0.3)
	_near(s.people.vitima)
	await _seconds(0.2)
	(s.people.vitima as NPC)._on_interacted(player)
	await _advance_to_end(10.0)
	_ended("assalto", "com_feridos")


## Prometer voltar no fim da tarde: cumprir e não cumprir.
func _promise() -> void:
	var s := await _begin_robbery("dupla")
	if s == null:
		return
	world.time_of_day.set_hour(14.0)
	if not await _settle_by_talking(s, "dupla"):
		return
	await _seconds(0.3)
	var owner_file: PersonFile = s.files.vitima
	await _talk(s, "vitima")
	await _choose_text("Palavra")
	await _advance_to_end()
	_ended("assalto", "ronda_prometida")
	_check(Promises.list().size() == 1, "a promessa fica anotada")
	var door := police.promises._door(Promises.list()[0])
	await _clean("_promise (fim do chamado)")
	_check(police.promises._npc == null, "antes da hora, ninguém espera")
	world.time_of_day.set_hour(17.0)
	_put(door + Vector3(6, 0, 6))
	await _seconds(1.5)
	var n := police.promises._npc
	_check(n != null and WorldRegistry.markers.has("promessa"), "no fim da tarde, a pessoa espera na porta")
	if n != null:
		var rep := int(GameState.reputation.comunidade)
		_near(n)
		await _seconds(0.3)
		_check(n._prompt().begins_with("Cumprimentar"), "aviso: '%s'" % n._prompt())
		n._on_interacted(player)
		await _seconds(0.3)
		_check(Promises.list().is_empty() and int(GameState.reputation.comunidade) == rep + 3, "cumprida: rende confiança")
	_move_away()
	await _seconds(8.0)
	# agora sem aparecer
	world.time_of_day.set_hour(12.0)
	police.promises.make(world.layout.shops[0], owner_file, "Dona do comércio")
	await _seconds(1.2)
	world.time_of_day.set_hour(17.0)
	await _seconds(1.2)
	var before := int(GameState.reputation.comunidade)
	world.time_of_day.set_hour(20.0)
	await _seconds(1.5)
	_check(Promises.list().is_empty() and int(GameState.reputation.comunidade) == before - 3, "não cumprida: custa confiança")
	_check(not WorldRegistry.markers.has("promessa"), "e o marcador some")
	world.time_of_day.set_hour(19.0)


func _choose_text(part: String) -> void:
	var list: Array = DialogueManager.current_line.get("choices", [])
	for i in list.size():
		if String(list[i].text).contains(part):
			DialogueManager.choose(i)
			await get_tree().physics_frame
			return
	_fail("nenhuma escolha com '%s' em %s" % [part, _choice_text()])


# ------------------------------------------------------------------ denúncia

func _report_observed() -> void:
	var s: CallReport = await _go("denuncia", {"situacoes": "fotos"})
	if s == null:
		return
	var n: NPC = s.people.pessoa
	_check(n.busy_by == null and n.rig.has_prop("celular"), "a pessoa segue a vida dela")
	s._watched = CallReport.OBSERVE_TIME
	await _seconds(0.1)
	_check(s.radio_text() != "", "quem observou pode avisar a Central")
	s.radio_pressed()
	_ended("denuncia", "observada")
	_check(n.visible and n.busy_by == null and n.rig.pose == "film", "ninguém foi incomodado (%s)" % n.rig.pose)


func _report_talk() -> void:
	for id: String in ["espera", "carro", "descanso"]:
		var s: CallReport = await _go("denuncia", {"situacoes": id})
		if s == null:
			return
		var n: NPC = s.people.pessoa
		_near(n)
		await _seconds(0.1)
		_check(n._prompt().begins_with("Falar com"), "aviso: '%s'" % n._prompt())
		n._on_interacted(player)
		_check(DialogueManager.active_id == "abordagem", "a conversa não abriu")
		if DialogueManager.active_id != "abordagem":
			return
		await _advance_to_choice()
		_check(not _acts().has("vir"), "ela já explicou: %s" % str(_acts()))
		await _choose("liberar")
		await _advance_to_choice()
		await _choose("liberar_gentil" if id != "carro" else "liberar_seco")
		await _advance_to_end()
		await _seconds(0.2)
		_ended("denuncia", "esclarecida" if id != "carro" else "seca")
		if id != "descanso":
			await _clean("_report_talk " + id)


func _report_search() -> void:
	var s: CallReport = await _go("denuncia", {"situacoes": "espera"})
	if s == null:
		return
	var before := GameState.service_total("sem_motivo")
	var n: NPC = s.people.pessoa
	_near(n)
	await _seconds(0.1)
	n._on_interacted(player)
	await _advance_to_choice()
	_check(not police.encounter.has_reason(), "ligação vaga não é motivo para revistar")
	await _choose("revistar")
	await _advance_to_choice(12.0)
	await _choose("liberar")
	await _advance_to_choice()
	await _choose("liberar_seco")
	await _advance_to_end()
	await _seconds(0.2)
	_ended("denuncia", "excesso")
	_check(GameState.service_total("sem_motivo") == before + 1, "a revista conta como sem motivo")


## Conduzir alguém por causa de um telefonema vago: o chamado acaba quando a porta da viatura fecha.
func _report_aboard() -> void:
	var s: CallReport = await _go("denuncia", {"situacoes": "espera"})
	if s == null:
		return
	var n: NPC = s.people.pessoa
	_near(n)
	await _seconds(0.1)
	n._on_interacted(player)
	await _advance_to_choice()
	await _choose("conduzir")
	await _advance_to_end(12.0)
	if not await _aboard(n):
		return
	_ended("denuncia", "excesso")
	_check(police.custody.standing() == "abuso", "conduzir sem motivo virou outra coisa: %s" % police.custody.standing())
	police.reset()
	patrol.set_present(false)


# ------------------------------------------------------------------ Porto Novo

## Oferece o caso `id` com Ventura a uns cem metros do lugar dele, na hora em que ele acontece, e confere que a cena é essa.
func _go_port(kind: String, list: String, id: String, hour: float) -> CallScene:
	world.time_of_day.set_hour(hour)
	var v: Dictionary = (CallBook.type(kind)[list] as Array).filter(func(x: Dictionary) -> bool: return x.id == id)[0]
	var yard := world.layout.yard(String(v.lugar))
	var ped := world.layout.ped
	var at := yard.to_world(float(v.em[0][0]), float(v.em[0][1]))
	for i in 60:
		var n := ped.nodes_near(at, 130.0)[-1 - i]
		if ped.kinds[n] == PedGraph.Kind.WALK and world.layout.district_at(ped.position(n).x, ped.position(n).z).id == "porto":
			_put(ped.position(n))
			break
	await _seconds(0.3)
	var s := await _go(kind, {list: id})
	if s == null:
		return null
	_check(String(s.get("_case" if kind != "som_alto" else "_party").id) == id, "%s: veio outro caso no lugar de '%s'" % [kind, id])
	_check(yard.area.has_point(Vector2(s.place.x, s.place.z)), "%s '%s' fora de %s: %s" % [kind, id, yard.name, s.place])
	_check(String(s.words.rua) == yard.name and s.district == "porto", "%s '%s' em '%s', %s" % [kind, id, s.words.rua, s.district])
	return s


func _wears(s: CallScene, key: String, trade: String) -> void:
	_check(String((s.files[key] as PersonFile).appearance.get("trade", "")) == trade, "%s deveria estar com a roupa de %s" % [key, trade])


## No porto, os rumos, a ambulância e o rádio falam do que existe lá. Na cidade velha, tudo como antes.
func _port_words() -> void:
	var port := Vector3(700, 0.2, -362)
	var old := Vector3(20, 0.2, 26)
	for e: Array in [[port, Vector3.FORWARD, "dos trilhos"], [port, Vector3.BACK, "da Estiva"], [port, Vector3.RIGHT, "do cais"], [port, Vector3.LEFT, "do Centro"],
			[old, Vector3.FORWARD, "do Centro"], [old, Vector3.BACK, "da praia"], [old, Vector3.RIGHT, "do morro"], [old, Vector3.LEFT, "da UPA"]]:
		_check(police.toward(e[0], e[1]).de_sentido == e[2], "rumo em %s: '%s', esperado '%s'" % [e[0], police.toward(e[0], e[1]).de_sentido, e[2]])
	_check(HealthCare.way_to(world.layout, port).para == "pro Hospital do Porto" and HealthCare.way_to(world.layout, old).para == "pra UPA", "a ambulância vai para o lugar errado")
	_check(police.where(Vector3(750, 0.2, -502)) == "na Feira do Elevado" and police.where(Vector3(967, 0.2, -412)) == "nos Armazéns do Cais"
		and police.where(Vector3(550, 0.2, -440)) == "no Largo da Estiva", "nomes dos lugares: %s, %s, %s" % [police.where(Vector3(750, 0.2, -502)),
		police.where(Vector3(967, 0.2, -412)), police.where(Vector3(550, 0.2, -440))])
	_check(police.where(old).begins_with("na Rua") or police.where(old).begins_with("na Avenida"), "na cidade velha: '%s'" % police.where(old))
	# onde só entra quem trabalha, a cidade não faz festa
	_check(world.layout.yard("base_porto").closed and world.layout.yard("terminal_conteineres").closed, "a base e o terminal deveriam ser fechados aos chamados da rua")
	_put(Vector3(890, 0.2, -420))
	for i in 25:
		if calls.offer("som_alto"):
			var yard := world.layout.yard_at(calls.scene.place)
			_check(yard == null or not yard.closed, "festa dentro de %s" % (yard.name if yard != null else ""))
			calls.cancel()
	# longe dali, nenhum caso do porto é sorteado
	_put(old)
	for i in 12:
		if calls.offer("discussao"):
			_check(not (calls.scene as CallDispute)._case.has("em"), "caso do porto na cidade velha")
			calls.cancel()


func _port_disputes() -> void:
	for id: String in ["fila", "descarga", "quadra"]:
		var s: CallDispute = await _go_port("discussao", "pretextos", id, 10.0)
		if s == null:
			return
		for k: String in s._case.get("oficios", {}):
			_wears(s, k, String(s._case.oficios[k]))
		await _talk(s, "a")
		await _choose("")
		await _advance_to_end()
		await _talk(s, "b")
		_check(not _choice_text().contains("{"), "marcador sobrando: %s" % _choice_text())
		await _choose("fim:justo" if id != "quadra" else "fim:torto")
		await _advance_to_end(14.0)
		_ended("discussao", "justo" if id != "quadra" else "torto")
		if id != "quadra":
			await _clean("_port_disputes " + id)


func _port_theft() -> void:
	var s: CallTheft = await _go_port("furto", "variantes", "furadeira", 11.0)
	if s == null:
		return
	_wears(s, "vitima", "aderecista")
	if not await _start_hunt(s):
		return
	_check(String(s.words.sentido) in ["trilhos", "Estiva", "cais", "Centro"], "sentido %s, no porto" % s.words.sentido)
	var n: NPC = s.people.suspeito
	_put(n.global_position + Vector3(1.5, 0, 0))
	var e := await _stop(n)
	if e == null:
		return
	if not e.found:
		await _choose("revistar" if _acts().has("revistar") else "pergunta")
		await _advance_to_choice(14.0)
	_check(e.found and not _acts().has("pagar"), "a furadeira não apareceu, ou deu para pagar por ela: %s" % str(_acts()))
	await _choose("devolver")
	await _advance_to_end()
	await _seconds(0.2)
	await _back(s)
	_ended("furto", "devolvido")


## A marmita: pagar por ela tem resposta própria de quem ficou sem almoço.
func _port_lunch() -> void:
	var s: CallTheft = await _go_port("furto", "variantes", "marmita", 12.0)
	if s == null:
		return
	_wears(s, "vitima", "estivador")
	if not await _start_hunt(s):
		return
	var n: NPC = s.people.suspeito
	_put(n.global_position + Vector3(1.5, 0, 0))
	var e := await _stop(n)
	if e == null:
		return
	if not e.found:
		await _choose("pergunta")
		await _advance_to_choice(14.0)
	await _choose("pagar")
	await _advance_to_end()
	await _seconds(0.2)
	_check(String(s.words.obrigado) == String(s._case.obrigado_pago), "a vítima agradece por outra coisa: %s" % s.words.obrigado)
	await _back(s)
	_ended("furto", "pago")


func _port_noise() -> void:
	var s: CallNoise = await _go_port("som_alto", "festa", "ala", 20.0)
	if s == null:
		return
	_check(s._speaker.global_position.distance_to(s.place) < 4.0, "a caixa de som ficou longe do ensaio")
	await _talk(s, "vizinho")
	await _choose("marca:ouviu")
	await _advance_to_end()
	await _talk(s, "dono")
	_check(_choice_text().contains("galpão"), "o ensaio fala da vitrine: %s" % _choice_text())
	await _choose("fim:acordo")
	await _advance_to_end()
	_ended("som_alto", "acordo")


func _port_reports() -> void:
	for id: String in ["despedida", "caixotes"]:
		var s: CallReport = await _go_port("denuncia", "situacoes", id, 11.0)
		if s == null:
			return
		var n: NPC = s.people.pessoa
		var to := world.layout.yard(String(s._case.lugar)).to_world(float(s._case.olha[0]), float(s._case.olha[1])) - n.global_position
		to.y = 0.0
		_check((-n.global_basis.z).dot(to.normalized()) > 0.95, "'%s': a pessoa olha para o lado errado" % id)
		if id == "despedida":
			_check((s.files.pessoa as PersonFile).age >= 42, "pai ou mãe de quem embarcou com %d anos" % (s.files.pessoa as PersonFile).age)
		s._watched = CallReport.OBSERVE_TIME
		await _seconds(0.1)
		s.radio_pressed()
		_ended("denuncia", "observada")
		if id == "despedida":
			await _clean("_port_reports " + id)


## No porto, a ambulância chega e leva a pessoa para o Hospital do Porto.
func _port_medical() -> void:
	world.time_of_day.set_hour(11.0)
	_put(Vector3(700, 0.2, -418))
	await _seconds(0.3)
	var s: CallMedical = await _go("mal_subito")
	if s == null:
		return
	_check(s.district == "porto" and String(s.words.pro_hospital) == "pro Hospital do Porto", "%s, em %s" % [s.words.pro_hospital, s.district])
	await _talk(s, "acomp")
	await _choose("bom:espaco")
	await _advance_to_choice()
	await _choose("bom:conversa")
	await _advance_to_choice()
	await _choose("bom:mao")
	await _advance_to_end()
	await _until(func() -> bool: return DialogueManager.active_id == "chamado", SUPPORT)
	_check(DialogueManager.active_id == "chamado", "o socorrista não falou")
	if DialogueManager.active_id != "chamado":
		return
	var taken: Array[NPC] = []
	s._unit.handed_over.connect(func(n: NPC) -> void: taken.append(n))
	await _advance_to_end(14.0)
	_ended("mal_subito", "bom")
	await _until(func() -> bool: return taken.size() == 1, 40.0)
	_check(taken.size() == 1, "a vítima não embarcou")


func _port_patrol() -> void:
	world.time_of_day.set_hour(11.0)
	_put(Vector3(700, 0.2, -418))
	await _seconds(0.3)
	var s: CallPatrol = await _go("ronda")
	if s == null:
		return
	var own: Dictionary = s.def.no_bairro.porto
	for i in CallPatrol.POINTS:
		_put(s._points[i].pos)
		await _seconds(0.5)
		if not s.has("local%d" % i):
			_fail("ninguém no ponto %d" % i)
			return
		await _talk(s, "local%d" % i)
		_check((own.conversas as Array).has(s.words.conversa) and (own.rumores as Array).has(s.words.rumor), "no porto, a conversa é de outro lugar: %s" % s.words.conversa)
		DialogueManager.choose(1)
		await _advance_to_end()
		await _seconds(0.1)
	_ended("ronda", "feita")
	world.time_of_day.set_hour(19.0)


# ------------------------------------------------------------------ Central

## Oferta automática, recusa por tempo, desistência e missão no meio.
func _director() -> void:
	calls.enabled = true
	calls.begin_shift()
	var lost := GameState.service_total("chamados_perdidos")
	await _until(func() -> bool: return calls.state == CallDirector.State.OFFER, 40.0)
	_check(calls.state == CallDirector.State.OFFER, "a Central não ofereceu nada")
	calls.enabled = false
	await _until(func() -> bool: return calls.state == CallDirector.State.QUIET, 40.0)
	_check(GameState.service_total("chamados_perdidos") == lost + 1, "chamado ignorado conta como perdido")
	var seen := {}
	for i in 60:
		var k := calls._draw([])
		seen[k] = true
		calls._recent.append(k)
		if calls._recent.size() > 2:
			calls._recent.pop_front()
	_check(seen.size() >= 6, "variedade de chamados às 19h: %s" % str(seen.keys()))
	calls._recent.clear()
	world.time_of_day.set_hour(3.0)
	seen.clear()
	for i in 40:
		seen[calls._draw([])] = true
	_check(not seen.has("furto") and not seen.has("perdida"), "de madrugada: %s" % str(seen.keys()))
	world.time_of_day.set_hour(19.0)
	calls.offer("ronda")
	if calls.scene == null:
		_fail("a ronda não foi oferecida")
		return
	calls.accept()
	var rep := int(GameState.reputation.corporacao)
	calls.give_up()
	_check(calls.state == CallDirector.State.QUIET and int(GameState.reputation.corporacao) == rep - 1, "desistir custa reputação na corporação")
	var s: CallDispute = await _go("discussao")
	if s == null:
		return
	await _talk(s, "a")
	player.teleport(player.global_position + Vector3(0.5, 0, 0), 0.0)
	_check(calls.state == CallDirector.State.QUIET, "teletransporte desfaz o chamado")
	await _seconds(0.3)
	_check(player.control_enabled and not ui.dialogue_box.is_open(), "conversa interrompida devolve o controle e fecha a caixa")


func _choice_text() -> String:
	var out: Array[String] = [String(DialogueManager.current_line.get("text", ""))]
	for c: Dictionary in DialogueManager.current_line.get("choices", []):
		out.append(String(c.text))
	return " | ".join(out)
