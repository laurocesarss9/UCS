extends Node
## Ponto de entrada do jogo e máquina de estados de alto nível:
## CARREGANDO → MENU (cidade viva ao fundo) → JOGANDO ⇄ PAUSADO (pausa, mapa, caderno, resumo).
## Também centraliza o modo do mouse (capturado só durante o jogo) e a pausa automática.
##
## Argumentos de linha de comando (depois de `--`):
##   --novo-jogo      começa um jogo novo direto, sem passar pelo menu
##   --missao=ID      começa direto numa missão da campanha (capítulo)
##   --plantao        começa um plantão livre (patrulha a pé, sem missão)
##   --continuar      carrega o salvamento automático
##   --pular-intro    pula a cinemática de abertura
##   --qualidade=Q    baixo | medio | alto | ultra, só desta vez (não muda as configurações salvas)
##   --avaliar        faz o teste de desempenho (Benchmark), grava o relatório e sai; --avaliar=/pasta escolhe onde.
##                    --cenas=orla,feira: só essas; --segundos=N: outra duração para cada uma
##   --bot            roda o teste de jogabilidade automatizado (ver src/debug/playthrough_bot.gd)

enum State { LOADING, MENU, PLAYING, PAUSED, TESTING }

const SHIFT := "plantao"         # "missão" de _start() que abre o plantão livre

var state := State.LOADING
var world: World
var ui: UIRoot
var session: GameSession
var _args: PackedStringArray
var _loaded_s := 0.0             # do começo do programa até a cidade pronta
var _benchmark: Benchmark
var _mouse_visible := true
var _transition := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_args = OS.get_cmdline_user_args()
	if QualityProfiles.PROFILES.has(_arg("qualidade")):
		Settings.values["video/quality"] = _arg("qualidade")
		Settings.apply()
	ui = UIRoot.new()
	ui.name = "UI"
	add_child(ui)
	ui.action.connect(_on_ui_action)
	ui.loading.visible = true
	world = World.new()
	world.name = "Mundo"
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	world.progress.connect(ui.loading.set_progress)
	var ok := await world.build_async()
	if not ok:
		ui.loading.set_progress(0.0, "Erro ao carregar o mapa. Verifique data/world/rio_fase1.json.")
		push_error("[Main] Falha ao montar o mundo.")
		return
	session = GameSession.new()
	session.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(session)
	session.setup(world, ui)
	await HumanoidMesh.prebuild(session.crowd.looks(), get_tree())
	session.mission_summary.connect(_on_mission_summary)
	session.garage.opened.connect(_on_garage_opened)
	session.wardrobe.opened.connect(_on_wardrobe_opened)
	ui.overlay.set_black(true)
	ui.loading.visible = false
	_loaded_s = Time.get_ticks_msec() / 1000.0
	if _args.has("--bot"):
		var bot: Node = load("res://src/debug/playthrough_bot.gd").new()
		bot.name = "Bot"
		add_child(bot)
		bot.call("run", self)
		return
	if _args.has("--avaliar") or _arg("avaliar") != "":
		_enter_menu()
		await _evaluate(_arg("avaliar"))
		get_tree().quit()
	elif _args.has("--continuar") and SaveSystem.has_save():
		_start(true)
	elif _args.has("--novo-jogo"):
		_start(false)
	elif _args.has("--plantao"):
		_start(false, SHIFT)
	elif _arg("missao") != "":
		_start(false, _arg("missao"))
	else:
		_enter_menu()
		ui.overlay.fade(false, 1.4)


func _arg(key: String) -> String:
	for a in _args:
		if a.begins_with("--%s=" % key):
			return a.get_slice("=", 1)
	return ""


# ------------------------------------------------------------------ estados
func _enter_menu() -> void:
	state = State.MENU
	get_tree().paused = false
	ui.clear_menus()
	ui.show_hud(false)
	session.start_menu_camera()
	world.time_of_day.set_hour(17.4)
	world.weather.set_weather("limpo", 0.0)
	ui.push(ui.main_menu)
	AudioManager.play_music("tema_menu", 2.0)


func _start(load_save: bool, mission_id: String = "") -> void:
	if _transition:
		return
	_transition = true
	ui.overlay.fade(true, 0.45)
	await get_tree().create_timer(0.5, true, false, true).timeout
	get_tree().paused = false
	ui.clear_menus()
	AudioManager.stop_music(1.0)
	var ok := false
	if load_save:
		ok = session.continue_game()
	elif mission_id == SHIFT:
		session.new_shift()
		ok = true
	elif mission_id != "":
		session.play_chapter(mission_id)
		ok = true
	if not ok:
		session.new_game()
	state = State.PLAYING
	ui.overlay.fade(false, 0.9)
	_transition = false
	if _args.has("--pular-intro"):
		await get_tree().process_frame
		if session.cinematics.is_playing():
			session.cinematics.skip()


func _pause(screen: MenuScreen) -> void:
	if state != State.PLAYING:
		return
	state = State.PAUSED
	get_tree().paused = true
	ui.push(screen)
	AudioManager.play_ui("confirm")


func _resume() -> void:
	if state != State.PAUSED:
		return
	if ui.summary.visible:
		AudioManager.stop_music(6.0)   # o tema do fim de missão dá lugar ao ambiente
	ui.clear_menus()
	get_tree().paused = false
	state = State.PLAYING
	ui.show_hud(true)


func _quit_to_menu() -> void:
	if _transition:
		return
	_transition = true
	ui.overlay.fade(true, 0.45)
	await get_tree().create_timer(0.5, true, false, true).timeout
	ui.clear_menus()
	get_tree().paused = false
	session.end_session()
	_enter_menu()
	ui.overlay.fade(false, 1.0)
	_transition = false


# ------------------------------------------------------------------ teste de desempenho
## Do menu principal: a volta, o relatório gravado (em `folder` ou na pasta do jogo) e o resultado na tela.
func _evaluate(folder: String = "") -> void:
	if state != State.MENU or _transition:
		return
	state = State.TESTING
	ui.clear_menus()
	ui.benchmark.start()
	ui.push(ui.benchmark)
	ui.overlay.set_black(false)
	AudioManager.stop_music(1.0)
	_benchmark = Benchmark.new()
	_benchmark.arrived.connect(ui.benchmark.at)
	add_child(_benchmark)
	var report := await _benchmark.run(session, _loaded_s, _arg("cenas").split(",", false), _arg("segundos").to_float())
	_benchmark.queue_free()
	_benchmark = null
	_enter_menu()
	if report.is_empty():
		return
	var reading := Benchmark.advice(report)
	var path := Benchmark.save(report, folder) if folder != "" else Benchmark.save(report)
	print("[avaliar] %s\n[avaliar] relatório: %s" % ["\n[avaliar] ".join(reading), path])
	ui.benchmark.show_report(report, reading, path)
	ui.push(ui.benchmark)


func _on_ui_action(action_name: String, data: Variant) -> void:
	match action_name:
		"new_game":
			_start(false)
		"continue":
			_start(true)
		"free_shift":
			_start(false, SHIFT)
		"play_chapter":
			_start(false, str(data))
		"resume", "menus_closed":
			_resume()
		"quit_to_menu":
			_quit_to_menu()
		"take_keys":
			_resume()
			session.garage.take(data.id, data.base)
		"take_look":
			_resume()
			session.wardrobe.take(data.kind, data.id, data.place)
		"benchmark":
			_evaluate()
		"benchmark_stop":
			if _benchmark != null:
				_benchmark.stop()
		"quit_game":
			get_tree().quit()


func _on_mission_summary(summary: Dictionary) -> void:
	if state != State.PLAYING:
		return
	ui.summary.show_summary(summary)
	_pause(ui.summary)


func _on_garage_opened(base: Dictionary) -> void:
	ui.garage.show_board(base, session.garage.sheets(base))
	_pause(ui.garage)


func _on_wardrobe_opened(place: Dictionary) -> void:
	ui.look.show_place(place, session.wardrobe.sheets(place))
	_pause(ui.look)


# ------------------------------------------------------------------ entrada
func _unhandled_input(event: InputEvent) -> void:
	if state != State.PLAYING or _transition or ui.has_menu():
		return
	if event.is_action_pressed("pause"):
		# Durante cinemáticas, Esc/Start servem para "segurar e pular".
		if session.cinematics.is_playing() and event.is_action("skip"):
			return
		_pause(ui.pause_menu)
		get_viewport().set_input_as_handled()
	elif session.cinematics.is_playing():
		return
	elif event.is_action_pressed("map"):
		_pause(ui.map_screen)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("mission_log"):
		_pause(ui.mission_log)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and not _mouse_visible:
		_update_mouse(true)


func _process(_delta: float) -> void:
	_update_mouse(false)


func _update_mouse(force: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var touch := InputConfig.last_device == "touch" or OS.has_feature("mobile")
	var want_visible := state != State.PLAYING or ui.has_menu() or touch \
		or DialogueManager.is_awaiting_choice() or not get_window().has_focus()
	if want_visible == _mouse_visible and not force:
		return
	_mouse_visible = want_visible
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if want_visible else Input.MOUSE_MODE_CAPTURED


## "Voltar" do celular: fecha o menu aberto, pausa a partida e, no menu principal, pergunta se é para sair.
func _go_back() -> void:
	if state == State.LOADING or ui.go_back() or _transition:
		return
	if state == State.MENU:
		ui.confirm("Sair do jogo?", "", func() -> void: _on_ui_action("quit_game", null))
	elif state == State.PLAYING and not session.cinematics.is_playing():
		_pause(ui.pause_menu)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			_go_back()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			if state == State.PLAYING and not _args.has("--bot") and not OS.has_feature("editor"):
				_pause(ui.pause_menu)
		NOTIFICATION_APPLICATION_PAUSED:
			# Celular: o sistema pode encerrar o app em segundo plano.
			if state == State.PLAYING or state == State.PAUSED:
				SaveSystem.save_game()
			elif state == State.TESTING:
				_on_ui_action("benchmark_stop", null)      # com o jogo fora da tela, a medida não vale
