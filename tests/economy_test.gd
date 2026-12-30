extends "res://tests/game_test.gd"
## Economia: a carteira que vai com a carreira, o soldo que só depende do tempo e da patente, e quando ele entra.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/economy_test.tscn [-- _carteira _turno ...]

const CASES := ["_carteira", "_turno", "_espera", "_honesto"]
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


## Carreira nova, ninguém na conversa nem no rádio, turno recém-começado.
func _fresh(xp: int = 0) -> void:
	police.reset()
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
