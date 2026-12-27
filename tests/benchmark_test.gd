extends "res://tests/game_test.gd"
## Teste de desempenho do jogo (Benchmark): as contas do relatório, o conselho que ele dá, e o jogo de verdade, do menu à
## volta, à tela de resultado e ao menu outra vez, deixando tudo como estava. Os números daqui não medem nada: sem janela
## não há desenho. Quem mede é `ucs avaliar`.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/benchmark_test.tscn [-- _digest _advice _stop_early _round]

const CASES := ["_digest", "_advice", "_stop_early", "_round"]

var main: Node


func _ready() -> void:
	tag = "avaliacao"
	SaveSystem.save_dir = "user://teste_%s_%d" % [tag, OS.get_process_id()]
	var only := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a.begins_with("_"))
	for test: String in CASES:
		if only.is_empty() or only.has(test):
			await call(test)
	_finish()


## Relatório inventado, com números compridos em todos os lugares: serve às telas (ui_test, ui_shots). `ms`: tempo de cada
## quadro; `gpu`: quanto dele é da placa.
static func sample(ms: float = 18.4, gpu: float = 13.27, quality: String = "alto", system: String = "Windows") -> Dictionary:
	var all := Benchmark.Take.new()
	var scenes: Array[Dictionary] = []
	for s: Dictionary in Util.load_json(Benchmark.PLAN).cenas:
		var take := Benchmark.Take.new()
		for i in 200:
			take.frame.append(ms + (110.0 if i == 7 else 0.0))
			take.logic.append(3.1)
			take.draw.append(1.4)
			take.gpu.append(gpu)
			for what: String in ["desenhos", "objetos", "triangulos", "gente", "figurantes", "carros", "celulas"]:
				take.count(what, 220.0 if what == "figurantes" else 1840.0)
		var line := {"id": s.id, "nome": s.nome, "montar_ms": 137.4, "memoria_mb": 1834, "video_mb": 1240, "nucleos": 1.6}
		line.merge(Benchmark.digest(take))
		scenes.append(line)
		all.add(take)
	return {"formato": Benchmark.FORMAT, "quando": "2026-01-01T00:00:00Z", "jogo": "0.0.0", "engine": "Godot", "abrir_s": 14.2,
		"aparelho": {"sistema": system, "plataforma": system, "modelo": "", "processador": "Processador de teste", "nucleos": 16,
			"memoria_mb": 32768, "placa": "NVIDIA GeForce RTX 4060 Laptop GPU", "api": "1.4.0", "por_software": false},
		"ajuste": {"perfil": quality, "renderizador": "forward_plus", "tela": [2560, 1440], "escala": 1.0, "hz": 144, "sem_vsync": true,
			"versao_exportada": true}, "cenas": scenes, "total": Benchmark.digest(all)}


# ------------------------------------------------------------------ as contas

func _digest() -> void:
	var take := Benchmark.Take.new()
	for i in 200:              # 190 quadros de 10 ms, 6 de 40 e 4 de 60
		take.frame.append(10.0 if i < 190 else (40.0 if i < 196 else 60.0))
		take.logic.append(4.0)
		take.draw.append(1.0)
		take.gpu.append(0.0)
		take.count("carros", 10.0 + i % 2)
	var d := Benchmark.digest(take)
	_check(d.quadros == 200 and is_equal_approx(d.segundos, 2.38), "200 quadros em 2,38 s (%s em %s)" % [d.quadros, d.segundos])
	_check(is_equal_approx(d.fps, 84.0), "a média é o total de quadros pelo tempo, não a média das taxas (%s)" % d.fps)
	_check(is_equal_approx(d.fps_piores_1, 16.7), "1%% piores: os 2 quadros mais lentos, de 60 ms (%s)" % d.fps_piores_1)
	_check(d.quadro_ms.p95 == 40.0 and d.quadro_ms.pior == 60.0, "95%% e pior (%s)" % str(d.quadro_ms))
	_check(d.acima_de_34_ms == 0.05 and d.acima_de_50_ms == 0.02, "quadros lentos: 5%% e 2%% (%s, %s)" % [d.acima_de_34_ms, d.acima_de_50_ms])
	_check(d.jogo_ms.media == 4.0 and d.placa_ms.pior == 0.0, "jogo e placa (%s, %s)" % [d.jogo_ms, d.placa_ms])
	_check(d.carros == {"media": 11, "maior": 11}, "contagem (%s)" % d.carros)
	var twice := Benchmark.Take.new()
	twice.add(take)
	twice.add(take)
	var both := Benchmark.digest(twice)
	_check(both.quadros == 400 and both.fps == d.fps and both.carros == d.carros, "a volta toda soma as cenas")
	_check(Benchmark.digest(Benchmark.Take.new()) == {"quadros": 0}, "cena parada antes do primeiro quadro não quebra a conta")
	_check(is_equal_approx(PerfMeter.task_memory_mb("\"System\",\"4\",\"Services\",\"0\",\"8 K\"\r\n\"jogo ucs.exe\",\"1234\",\"Console\",\"1\",\"1.234.944 K\"\r\n",
		1234), 1206.0), "a memória na lista de programas do Windows, em qualquer idioma")
	_check(PerfMeter.task_memory_mb("INFO: No tasks are running", 1234) == 0.0, "sem o programa na lista, não se sabe")


func _advice() -> void:
	var text := func(r: Dictionary) -> String: return "\n".join(Benchmark.advice(r))
	var slow: String = text.call(sample(25.0, 20.0, "alto"))
	_check("0 de 7" in slow and "placa de vídeo" in slow and "perfil Médio" in slow, "40 quadros no Alto: a placa segura; desça um perfil\n" + slow)
	var busy: String = text.call(sample(25.0, 2.0, "baixo"))
	_check("processador" in busy and not "experimente" in busy, "no perfil mais baixo não há para onde descer\n" + busy)
	var fast: String = text.call(sample(5.0, 4.0, "medio"))
	_check("7 de 7" in fast and "Sobra folga" in fast and "Alto" in fast, "200 quadros no Médio: dá para subir\n" + fast)
	_check(not "Sobra" in text.call(sample(5.0, 4.0, "ultra")), "acima do Ultra não há nada")
	_check("7 de 7" in text.call(sample(16.2, 5.0, "medio")), "numa tela travada em 60, os 59,7 medidos bastam")
	var phone: String = text.call(sample(32.0, 20.0, "baixo", "Android"))
	_check(": 30 quadros" in phone and "7 de 7" in phone, "celular no Baixo: a meta é 30\n" + phone)
	var soft := sample()
	soft.aparelho.por_software = true
	_check(Benchmark.advice(soft).size() == 1 and "sem placa" in text.call(soft), "sem placa de vídeo, não aconselha nada")
	_check(Benchmark.is_software(RenderingDevice.DEVICE_TYPE_CPU, "x") and Benchmark.is_software(RenderingDevice.DEVICE_TYPE_OTHER, "llvmpipe (LLVM)")
		and not Benchmark.is_software(RenderingDevice.DEVICE_TYPE_OTHER, "Mali-G52"), "sabe quando quem desenha é o processador")


# ------------------------------------------------------------------ o jogo inteiro

## Abre o jogo como quem o executa e espera o menu. No relógio de verdade: a cidade é montada em outras linhas de execução,
## e o tempo simulado passa voando enquanto isso.
func _open_game() -> bool:
	if main != null:
		return ui.at_main_menu()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var limit := Time.get_ticks_msec() + 90000
	while int(main.get("state")) != 1 and Time.get_ticks_msec() < limit:
		await get_tree().process_frame
	ui = main.get("ui")
	world = main.get("world")
	session = main.get("session")
	return _check(int(main.get("state")) == 1 and ui.at_main_menu(), "o jogo não chegou ao menu")


func _as_before(where: String) -> void:
	_check(int(main.get("state")) == 1 and not get_tree().paused, "%s: de volta ao menu" % where)
	_check(session.player.visible and session.player.process_mode == Node.PROCESS_MODE_INHERIT, "%s: Ventura voltou" % where)
	_check(session.player.global_position.distance_to(world.layout.player_spawn) < 1.0, "%s: Ventura no lugar de partida" % where)
	_check(not world.time_of_day.paused and absf(world.time_of_day.hour - 17.4) < 0.2, "%s: o relógio anda, na hora do menu" % where)
	_check(Engine.max_fps == int(Settings.profile.fps_cap), "%s: o limite de quadros é o das configurações" % where)
	_check(main.find_child("Avaliador", false, false) == null, "%s: o teste saiu da cena" % where)


## Pelo menu de configurações, e desistir no meio.
func _stop_early() -> void:
	if not await _open_game():
		return
	ui.push(ui.settings)
	var row := ui.settings.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "FAZER O TESTE")
	if not _check(row.size() == 1 and not (row[0] as Button).disabled, "a partir do menu principal, o teste está disponível"):
		return
	(row[0] as Button).pressed.emit()
	await _seconds(2.0)
	_check(int(main.get("state")) == 4 and ui.benchmark.visible, "o teste começou")
	_check("1 de 7" in ui.benchmark._where.text, "diz em que lugar está (%s)" % ui.benchmark._where.text)
	_check(not session.player.visible, "Ventura fica fora de cena")
	_check(ui.go_back(), "o gesto de voltar para o teste")
	await _until(func() -> bool: return int(main.get("state")) == 1, 5.0)
	await _seconds(0.5)
	_as_before("parado no meio")
	_check(ui.at_main_menu() and ui.main_menu.visible and not ui.benchmark.visible, "sem resultado para mostrar")


## Duas cenas curtas, do começo ao fim: o relatório completo, gravado e na tela.
func _round() -> void:
	if not await _open_game():
		return
	var folder := SaveSystem.save_dir.path_join("relatorios")
	main.set("_args", PackedStringArray(["--cenas=feira,travessia", "--segundos=1.5"]))
	main.call("_evaluate", folder)
	await _until(func() -> bool: return int(main.get("state")) == 1, 60.0)
	await _seconds(0.3)
	_as_before("teste completo")
	_check(ui.benchmark.visible and ui.benchmark._result.visible, "o resultado aparece")
	_check(ui.benchmark._table.get_child_count() == BenchmarkScreen.COLUMNS.size() * 4, "uma linha por lugar, mais o alto e a volta toda")
	var files := DirAccess.get_files_at(folder)
	if not _check(files.size() == 1, "um relatório gravado (%s)" % str(files)):
		return
	var text := FileAccess.get_file_as_string(folder.path_join(files[0]))
	var report: Dictionary = JSON.parse_string(text)
	DirAccess.remove_absolute(folder.path_join(files[0]))
	DirAccess.remove_absolute(folder)
	_check(not "nan" in text.to_lower().replace("nanci", "") and not "inf" in text, "nenhum número impossível")
	for who: String in ["USER", "USERNAME", "HOME", "USERPROFILE"]:
		var mine := OS.get_environment(who)
		_check(mine.length() < 5 or not mine in text, "o relatório não diz de quem é o aparelho (%s)" % who)
	for k: String in ["formato", "quando", "jogo", "engine", "aparelho", "ajuste", "abrir_s", "cenas", "total"]:
		_check(report.has(k), "falta '%s' no relatório" % k)
	_check(report.cenas.size() == 2 and report.cenas[0].id == "feira" and report.cenas[1].id == "travessia", "as cenas pedidas, na ordem")
	_check(report.abrir_s > 0.0, "quanto demorou para abrir")
	for s: Dictionary in report.cenas:
		_check(s.quadros >= 85 and s.quadros <= 95, "%s: 1,5 s a 60 quadros por segundo (%d)" % [s.id, s.quadros])
		_check(s.memoria_mb > 100, "%s: memória (%s MB)" % [s.id, s.memoria_mb])
		_check(s.jogo_ms.media > 0.0 and s.jogo_ms.media <= s.quadro_ms.media, "%s: a lógica cabe no quadro (%s de %s)" % [s.id, s.jogo_ms, s.quadro_ms])
		_check(s.gente.maior > 3 and s.carros.maior > 3 and s.celulas.maior > 3, "%s: a rua tem gente, carros e detalhe (%s, %s, %s)" % [s.id, s.gente, s.carros, s.celulas])
		_check(s.montar_ms > 0.0 and s.has("nucleos") == (OS.get_name() == "Linux"), "%s: montar o lugar e núcleos ocupados" % s.id)
	_check(report.cenas[0].figurantes.media > 10, "a feira das dez está cheia (%s)" % report.cenas[0].figurantes)
	ui.go_back()
	_check(ui.main_menu.visible and not ui.benchmark.visible, "sair do resultado leva ao menu")
