extends "res://tests/game_test.gd"
## Salvamentos (src/core/save_system.gd):
##   1. os de versões anteriores (tests/saves/<versão>.json, gravados por elas jogando o prólogo) abrem
##      nesta: mesma missão, objetivo e lugar, mesmas escolhas, provas e carreira; salvar e abrir de novo
##      não muda nada;
##   2. com o prólogo concluído numa versão antiga, o Capítulo 1 é oferecido e parte daquelas escolhas; as
##      duas partes do Capítulo 1 abrem em qualquer objetivo, e a carreira do plantão continua;
##   3. a escolha do quadro de chaves vai e volta com a carreira; partida anterior a ela abre com a viatura, e partida
##      anterior ao dinheiro, com o saldo inicial;
##   4. um arquivo cortado ou de uma versão mais nova não derruba o jogo nem se perde.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/save_test.tscn

const VERSIONS := ["0.1.0", "0.2.0", "0.3.0", "0.4.0-dev"]
const CHAPTER := "m01_boa_mare"
## O que mais há de cada versão: um capítulo salvo a cada objetivo.
const CHAPTERS := {"0.3.0_capitulo1": "0.3.0, Capítulo 1", "0.4.0-dev_dois_pesos": "0.4.0-dev, Dois Pesos"}
## E plantões, com a carreira de quem já trabalhou um pouco.
const SHIFTS := ["0.3.0", "0.4.0-dev"]

var _errors := ErrorCounter.new()


func _ready() -> void:
	tag = "salvar"
	OS.add_logger(_errors)
	if not await _start_shift():
		return
	for v: String in VERSIONS:
		var saves: Dictionary = Util.load_json("res://tests/saves/%s.json" % v)
		_check(saves.size() > 10, "%s: há salvamentos" % v)
		for k: String in saves:
			await _opens("%s nº %s" % [v, k], saves[k])
		await _next_chapter(v, saves[saves.keys()[-2]])
	for file: String in CHAPTERS:
		var chapter: Dictionary = Util.load_json("res://tests/saves/%s.json" % file)
		_check(chapter.size() > 6, "%s: há salvamentos" % CHAPTERS[file])
		for k: String in chapter:
			await _opens("%s nº %s" % [CHAPTERS[file], k], chapter[k])
	for v: String in SHIFTS:
		await _shifts(v)
	_renumbered()
	_garage()
	_broken()
	OS.remove_logger(_errors)
	for e in _errors.errors:
		_fail("erro da engine: " + e)
	_finish()


func _put(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(SaveSystem.save_dir)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


## O objetivo em que a partida volta: cinemática não se repete, passa-se à seguinte.
func _objective_of(m: Dictionary) -> int:
	var objs: Array = MissionManager.missions.get(m.active_id, {}).get("objectives", [])
	var i := maxi(0, int(m.objective_index))
	while i < objs.size() and objs[i].type == "cinematic":
		i += 1
	return i


# 1. salvamentos antigos ----------------------------------------------------------------------------
func _opens(what: String, d: Dictionary) -> void:
	_put(SaveSystem.slot_path(SaveSystem.CAMPAIGN), JSON.stringify(d))
	_check(session.continue_game(), what + ": abre")
	await _seconds(0.6)
	var at := _objective_of(d.mission)
	var objs: Array = MissionManager.missions.get(d.mission.active_id, {}).get("objectives", [])
	if d.mission.active_id != "" and at >= objs.size():
		_check(MissionManager.active_id == "" and MissionManager.completed_missions.has(d.mission.active_id), what + ": só faltava a cena final, e a missão conclui")
		return
	if not objs.is_empty() and objs[at].type == "confront":
		_check(_objective() == String(objs[at].retry), what + ": operação interrompida recomeça em '%s'" % _objective())
		_check(GameState.xp == int(d.game_state.xp) and player.control_enabled, what + ": e com a mesma carreira")
		return
	_same(what, d, at)
	_check(SaveSystem.save_game(), what + ": salva por cima")
	var now := SaveSystem.read_save()
	_check(session.continue_game(), what + ": abre outra vez")
	await _seconds(0.3)
	_same(what + ", salvo de novo", d, _objective_of(d.mission))
	_check(str(now.mission.objective) == str(MissionManager.current_objective().get("id", "")), what + ": o objetivo vai pelo nome")


func _same(what: String, d: Dictionary, objective: int) -> void:
	var m: Dictionary = d.mission
	var g: Dictionary = d.game_state
	_check(MissionManager.active_id == str(m.active_id), "%s: missão '%s'" % [what, MissionManager.active_id])
	if m.active_id != "":
		_check(MissionManager.objective_index == objective, "%s: objetivo %d, esperado %d" % [what, MissionManager.objective_index, objective])
	_check(Array(MissionManager.completed_missions) == m.completed, "%s: missões concluídas" % what)
	_check(GameState.flags == g.flags, "%s: escolhas %s" % [what, GameState.flags])
	_check(Array(GameState.evidence) == g.evidence, "%s: provas" % what)
	_check(GameState.xp == int(g.xp), "%s: experiência" % what)
	_check(GameState.money == int(g.get("money", GameState.OPENING_MONEY)), "%s: carteira com %d" % [what, GameState.money])
	for k: String in g.reputation:
		_check(int(GameState.reputation[k]) == int(g.reputation[k]), "%s: reputação %s" % [what, k])
	_check(player.control_enabled and player.is_on_floor(), "%s: de pé e com o controle" % what)
	var o := MissionManager.current_objective()
	if m.active_id != "" and o.type == "chase":
		var start: Dictionary = PoliceText.node("fugas/%s/viatura" % o.chase)
		_check(player.ride != null and player.ride.vehicle_id == start.id and player.global_position.distance_to(Util.vec3(start.em)) < 30.0,
			"%s: a fuga recomeça na largada, ao volante" % what)
		return
	var p := _place(d, objective)
	var off := player.global_position.distance_to(p)
	_check(off < 1.0, "%s: a %.2f m de onde devia estar" % [what, off])


## Onde Ventura deve aparecer: onde foi salvo. Se foi numa cinemática, que não se repete, quem o põe no lugar é o objetivo
## seguinte, com a ação que só vale ao continuar.
func _place(d: Dictionary, objective: int) -> Vector3:
	var at := Util.vec3(d.player.pos)
	if d.mission.active_id == "" or objective == int(d.mission.objective_index):
		return at
	var o := MissionManager.current_objective()
	var setups: Dictionary = MissionManager.missions[d.mission.active_id].get("setups", {})
	for a: Dictionary in (setups.get(o.get("setup", ""), {}) as Dictionary).get("enter", []) + (o.get("on_start", []) as Array):
		if a.action == "teleport_player" and a.get("ao_continuar", false):
			at = Vector3(a.pos[0], at.y, a.pos[1])
	return at


# 2. dali para a frente -----------------------------------------------------------------------------
func _next_chapter(v: String, d: Dictionary) -> void:
	_put(SaveSystem.slot_path(SaveSystem.CAMPAIGN), JSON.stringify(d))
	session.continue_game()
	_check(StoryOffer.available() == CHAPTER, v + ": o capítulo seguinte é oferecido na rua")
	_check(Campaign.is_unlocked(Campaign.chapter_of(CHAPTER)), v + ": e aparece liberado na lista")
	session.play_chapter(CHAPTER)
	_check(MissionManager.active_id == CHAPTER, v + ": o Capítulo 1 começa")
	_check(GameState.get_flag("desfecho") == d.game_state.flags.desfecho, v + ": com o desfecho do prólogo")
	_check(GameState.xp == int(d.game_state.xp), v + ": e a carreira")
	await _seconds(0.5)
	session.cinematics.skip()
	await _seconds(0.8)
	_check(player.control_enabled and _objective() == "briefing", v + ": e segue depois da abertura (%s)" % _objective())


## O plantão guarda a carreira, não o lugar: cada um começa na calçada, com a viatura no meio-fio.
func _shifts(v: String) -> void:
	var saves: Dictionary = Util.load_json("res://tests/saves/%s_plantao.json" % v)
	_check(saves.size() >= 3, v + ": há plantões salvos")
	for k: String in saves:
		var g: Dictionary = saves[k].game_state
		_put(SaveSystem.slot_path(SaveSystem.SHIFT), JSON.stringify(saves[k]))
		session.new_shift()
		await _seconds(0.5)
		_check(GameState.xp == int(g.xp), "%s, plantão %s: experiência %d" % [v, k, GameState.xp])
		_check(GameState.money == int(g.get("money", GameState.OPENING_MONEY)), "%s, plantão %s: carteira com %d" % [v, k, GameState.money])
		_check(GameState.service_total("chamados") == int(g.service.contadores.chamados), "%s, plantão %s: folha de serviço" % [v, k])
		for r: String in g.reputation:
			_check(int(GameState.reputation[r]) == int(g.reputation[r]), "%s, plantão %s: reputação %s" % [v, k, r])
		_check(GameState.garagem == "" and session.entities.vehicle(GameSession.SHIFT_CAR).visible, "%s, plantão %s: a viatura espera na rua" % [v, k])
	SaveSystem.delete_save(SaveSystem.SHIFT)


## Uma versão nova pôs um objetivo no meio da missão: o número salvo aponta para outro, o nome não.
func _renumbered() -> void:
	var d: Dictionary = (Util.load_json("res://tests/saves/0.2.0.json") as Dictionary)["11"]
	d.mission.objective = "diego"
	d.mission.objective_index = 9.0
	_put(SaveSystem.slot_path(SaveSystem.CAMPAIGN), JSON.stringify(d))
	session.continue_game()
	_check(_objective() == "diego", "vale o nome do objetivo, não o número (%s)" % _objective())
	MissionManager.reset()


func _objective() -> String:
	return str(MissionManager.current_objective().get("id", ""))


# 3. a escolha do quadro de chaves -----------------------------------------------------------------
func _garage() -> void:
	GameState.reset()
	_check(GameState.garagem == "" and Garage.chosen().id == "viatura", "quem nunca escolheu sai com a viatura")
	for id: String in ["moto", "viatura"]:
		GameState.garagem = id
		SaveSystem.save_game(SaveSystem.SHIFT)
		GameState.reset()
		GameState.from_dict(SaveSystem.read_save(SaveSystem.SHIFT).game_state)
		_check(GameState.garagem == id and Garage.chosen().id == id, "a escolha '%s' voltou como '%s'" % [id, GameState.garagem])
	GameState.garagem = "carroca"
	_check(Garage.chosen().id == "viatura", "escolha que não existe mais: a viatura")
	GameState.reset()
	SaveSystem.delete_save(SaveSystem.SHIFT)


# 4. arquivos com problema --------------------------------------------------------------------------
func _broken() -> void:
	var slot := SaveSystem.CAMPAIGN
	var main := SaveSystem.slot_path(slot)
	SaveSystem.delete_save(slot)
	_check(not SaveSystem.has_save(slot), "sem arquivo, não há o que continuar")
	SaveSystem.save_game(slot)
	GameState.set_flag("teste_salvar", 1)
	SaveSystem.save_game(slot)
	var whole := FileAccess.get_file_as_string(main)
	_check(not FileAccess.file_exists(main + ".tmp"), "o arquivo temporário não fica para trás")
	_check(int(SaveSystem.read_save(slot).game_state.flags.get("teste_salvar", 0)) == 1, "vale o último salvamento")
	# cortado no meio: abre a cópia de segurança, que é o anterior
	_put(main, whole.left(whole.length() / 2))
	_check(SaveSystem.has_save(slot) and not SaveSystem.read_save(slot).game_state.flags.has("teste_salvar"), "cortado, abre o penúltimo")
	_check(SaveSystem.save_summary(slot) != "", "e o menu sabe dizer qual é")
	_check(session.continue_game(), "e dá para continuar")
	SaveSystem.save_game(slot)
	_check(FileAccess.get_file_as_string(SaveSystem.aside_path(slot)).length() == whole.length() / 2, "o arquivo cortado fica guardado à parte")
	_check(not FileAccess.file_exists(main + ".tmp") and SaveSystem.has_save(slot), "e o jogo volta a salvar no lugar dele")
	# de uma versão mais nova, sem cópia: não abre e não se perde
	SaveSystem.delete_save(slot)
	_put(main, whole.replace("\"version\": %d" % SaveSystem.SAVE_VERSION, "\"version\": 99"))
	_check(not SaveSystem.has_save(slot) and not session.continue_game(), "de uma versão mais nova, não abre")
	SaveSystem.save_game(slot)
	_check(FileAccess.get_file_as_string(SaveSystem.aside_path(slot)).contains("\"version\": 99"), "mas não é apagado por um jogo novo")
	SaveSystem.delete_save(slot)
	_check(DirAccess.get_files_at(SaveSystem.save_dir).size() == 0, "apagar leva tudo daquele espaço")
