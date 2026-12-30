extends "res://tools/shot_stage.gd"
## Fotos de todas as telas (validação visual), em cada proporção de janela pedida:
##   xvfb-run -s "-screen 0 2400x1200x24" godot --fixed-fps 20 --path . res://tools/ui_shots.tscn -- <pasta>
##       [1600x900 2400x1080 1200x900 ...] [toque] [escala=1.3]
## Sem tamanho nenhum, faz 16:9, celular (20:9) e 4:3. "toque" mostra os botões de toque; "escala" é a da interface.

const SIZES := ["1600x900", "2400x1080", "1200x900"]
const BenchmarkTest := preload("res://tests/benchmark_test.gd")


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_open_dir(args)
	var sizes := Array(args.slice(1)).filter(func(a: String) -> bool: return "x" in a)
	await _start_shift(17.0)
	if "toque" in args:
		Settings.values["controls/touch"] = "sempre"
		ui.show_hud(true)
		InputConfig.last_device = "touch"
	for a in args:
		if a.begins_with("escala="):
			get_tree().root.content_scale_factor = a.trim_prefix("escala=").to_float()
	GameState.set_flag("desfecho", "conduzido")
	for ev: String in ["ev_gravacao", "ev_mochila", "ev_depoimento"]:
		GameState.add_evidence(ev)
	for s: String in (sizes if not sizes.is_empty() else SIZES):
		get_window().size = Vector2i(s.get_slice("x", 0).to_int(), s.get_slice("x", 1).to_int())
		await _seconds(0.4)
		await _shot(s + "_01_jogo")
		police.gunplay.draw()
		player.health = 40.0
		await _seconds(0.8)
		await _shot(s + "_01_jogo_armado")
		police.gunplay.holster()
		player.health = Player.MAX_HEALTH
		await _screen(s + "_02_pausa", ui.pause_menu)
		await _screen(s + "_03_mapa", ui.map_screen)
		await _tabs(s + "_04_caderno", ui.mission_log)
		await _tabs(s + "_05_config", ui.settings)
		await _screen(s + "_06_capitulos", ui.chapters)
		await _screen(s + "_07_creditos", ui.credits)
		await _screen(s + "_08_menu", ui.main_menu)
		ui.benchmark.start()
		ui.benchmark.at(2, 7, "Subida do morro")
		await _screen(s + "_09_teste", ui.benchmark)
		var report := BenchmarkTest.sample()
		ui.benchmark.show_report(report, Benchmark.advice(report), "")
		await _screen(s + "_10_resultado", ui.benchmark)
		var base: Dictionary = Garage.bases()[0]
		ui.garage.show_board(base, session.garage.sheets(base))
		await _screen(s + "_11_garagem", ui.garage)
	get_tree().quit(0)


func _screen(id: String, screen: MenuScreen) -> void:
	ui.push(screen)
	await _seconds(0.5)
	await _shot(id)
	ui.clear_menus()
	await _seconds(0.1)


## Uma foto por aba.
func _tabs(id: String, screen: MenuScreen) -> void:
	var tabs: TabContainer = screen.find_children("*", "TabContainer", true, false)[0]
	ui.push(screen)
	for i in tabs.get_tab_count():
		tabs.current_tab = i
		await _seconds(0.3)
		await _shot("%s_%d" % [id, i + 1])
	ui.clear_menus()
	await _seconds(0.1)
