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
	"furto": ["_theft_return", "_theft_paid", "_theft_arrest", "_theft_lost"],
	"perdida": ["_lost_home", "_lost_alone"],
	"mal_subito": ["_medical_good", "_medical_late"],
	"ronda": ["_patrol"],
	"denuncia": ["_report_observed", "_report_talk", "_report_search"],
	"central": ["_director"],
}

var calls: CallDirector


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

## Oferece, atende e leva Ventura até o lugar.
func _go(kind: String, forced: Dictionary = {}) -> CallScene:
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
	_check(s.place.distance_to(player.global_position) < 260.0, "%s longe demais: %.0f m" % [kind, s.place.distance_to(player.global_position)])
	_check(not world.layout.is_inside_building(s.place.x, s.place.z), "%s dentro de um prédio em %s" % [kind, s.place])
	calls.accept()
	_check(WorldRegistry.markers.has("chamado"), "sem marcador do chamado")
	_put(s.place + Vector3(0, 0, 0))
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


## Leva o jogador sem o aviso de teletransporte (que desfaz o chamado).
func _put(p: Vector3) -> void:
	world.streamer.ensure_loaded(p)
	player.global_position = Vector3(p.x, world.layout.surface_height(p.x, p.z) + 0.1, p.z)
	player.velocity = Vector3.ZERO


func _move_away() -> void:
	var g := world.layout.ped
	for i in 40:
		var p := g.position(randi() % 1500)
		if p.distance_to(player.global_position) > 130.0 and p.distance_to(player.global_position) < 400.0:
			_put(p)
			return


func _talk(s: CallScene, key: String) -> void:
	var n: NPC = s.people[key]
	_near(n)
	await _seconds(0.15)
	_check(n._prompt() != "", "sem aviso de interação com %s em %s" % [key, s.kind])
	n._on_interacted(player)
	_check(DialogueManager.is_active(), "a conversa com %s não abriu" % key)
	if DialogueManager.is_active():
		await _advance_to_choice(20.0)


func _ended(kind: String, outcome: String) -> void:
	_check(calls.last_kind == kind and calls.last_outcome == outcome, "%s terminou em '%s', esperado '%s'" % [calls.last_kind, calls.last_outcome, outcome])


## Depois do desfecho: longe dali, tudo se desfaz e ninguém fica preso.
func _clean(test: String) -> void:
	if calls.state != CallDirector.State.QUIET or not police.is_idle():
		_fail("%s não terminou" % test)
		police.reset()
	await _seconds(1.0)
	_move_away()
	await _until(func() -> bool: return calls._closing.is_empty() and get_tree().get_nodes_in_group("apoio").is_empty(), 60.0)
	_check(get_tree().get_nodes_in_group("apoio").is_empty(), "%s: a viatura não foi embora" % test)
	_check(calls._closing.is_empty(), "%s: a cena não se desfez" % test)
	for s in calls._closing.duplicate():
		print("    sobra: ", s._leaving, " filhos ", s.get_children())
	police.reset()
	await _seconds(0.3)
	_check(WorldRegistry.markers.is_empty(), "%s: marcadores sobrando %s" % [test, WorldRegistry.markers.keys()])
	_check(not DialogueManager.is_active() and player.control_enabled, "%s: controle preso" % test)
	var stuck := 0
	for n in session.crowd.active + session.crowd.guests:
		if n.busy_by != null or n.held:
			stuck += 1
	_check(stuck == 0, "%s: %d pessoas presas" % [test, stuck])
	_check(session.crowd.guests.is_empty(), "%s: %d figurantes de cena esquecidos" % [test, session.crowd.guests.size()])
	_check(player.rig.pose == "idle", "%s: pose do Ventura: %s" % [test, player.rig.pose])


# ------------------------------------------------------------------ som alto

func _noise_deal() -> void:
	var s: CallNoise = await _go("som_alto")
	if s == null:
		return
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
	_check(taken.has(a) and taken.has(b), "os dois não entraram na viatura (%d)" % taken.size())


func _dispute_alone() -> void:
	var s: CallDispute = await _go("discussao")
	if s == null:
		return
	_put(s.place + s.along * 9.0)
	for i in CallDispute.SHOVES:
		_check(calls.state == CallDirector.State.ACTIVE, "acabou antes da hora")
		var before := s._tension
		await _seconds(1.0)
		_check(s._tension > before or s._shoving > 0.0, "a tensão não sobe")
		s._tension = 0.98       # (de verdade, leva perto de um minuto)
		await _until(func() -> bool: return calls.scene == null or s._shoves > i, 6.0)
		await _seconds(2.0)
	_ended("discussao", "sozinhos")


# ------------------------------------------------------------------ furto

func _hunt(case_id: String) -> CallTheft:
	var s: CallTheft = await _go("furto", {"variantes": case_id})
	if s == null:
		return null
	await _talk(s, "vitima")
	_check(s.marks.has("descricao"), "a vítima não descreveu")
	_check(not _choice_text().contains("{"), "marcador sobrando: %s" % _choice_text())
	DialogueManager.choose(_acts().size() - 1)
	await _advance_to_end()
	await _seconds(0.5)
	_check(s._hunt >= 0.0 and s.has("suspeito"), "a busca não começou")
	if not s.has("suspeito"):
		return null
	var n: NPC = s.people.suspeito
	_check(n.is_walking() and n.busy_by == null, "quem levou deveria estar andando na rua")
	_check(n.global_position.distance_to(s.place) > 25.0, "quem levou está perto demais (%.0f m)" % n.global_position.distance_to(s.place))
	_check(String(WorldRegistry.markers.chamado.kind) == "area", "a busca é numa área")
	for k in CallTheft.LOOKALIKES:
		if s.has("parecido%d" % k):
			var m := Descriptor.match_score((s.files.suspeito as PersonFile).appearance, (s.files["parecido%d" % k] as PersonFile).appearance)
			_check(m >= CallTheft.MATCH and m < 0.99, "parecido%d bate %.2f com a descrição" % [k, m])
	return s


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
	await _until(func() -> bool: return police.custody.support != null and police.custody.support.is_ready(), 60.0)
	var u := police.custody.support
	if u == null or not u.is_ready():
		_fail("a viatura não chegou")
		return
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
			if d.length() < 0.3:
				break
			# no passo dela: não dispara na frente
			if player.global_position.distance_to(elder.global_position) < 3.2:
				var step := d.normalized() * minf(1.7 / 60.0, d.length())
				var q := player.global_position + step
				player.global_position = Vector3(q.x, s.ground(q).y + 0.02, q.z)
			worst = maxf(worst, player.global_position.distance_to(elder.global_position))
			await get_tree().physics_frame
			t += 1.0 / 60.0
		_check(t < 14.0, "o caminho travou em %s" % p)
		if DialogueManager.active_id == "chamado":
			break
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
	await _talk(s, "acomp")
	await _choose("bom:espaco")
	await _advance_to_choice()
	_check(player.rig.pose == "tend", "Ventura se ajoelha: %s" % player.rig.pose)
	await _choose("bom:conversa")
	await _advance_to_choice()
	await _choose("bom:mao")
	await _advance_to_end()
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


# ------------------------------------------------------------------ ronda

func _patrol() -> void:
	var s: CallPatrol = await _go("ronda")
	if s == null:
		return
	var notes := (GameState.service.registros as Array).size()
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
	_check((GameState.service.registros as Array).size() == notes + 2, "o rumor e a ronda foram para a folha de serviço")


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
