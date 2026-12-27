class_name BenchmarkScreen
extends MenuScreen
## Tela do teste de desempenho: durante a volta, um aviso no canto com o lugar e o botão de parar; no fim, o resultado de cada
## lugar, o que ele quer dizer e o relatório para copiar. Quem mede é o Benchmark; quem liga os dois é o Main.

const COLUMNS := ["LUGAR", "QUADROS/S", "1% PIORES", "PIOR QUADRO", "PROCESSADOR", "PLACA", "GENTE", "DESENHOS"]

var _running: PanelContainer
var _where: Label
var _result: MarginContainer
var _setting: Label
var _table: GridContainer
var _reading: Label
var _saved: Label
var _stop: Button
var _back: Button
var _report := ""


func _init() -> void:
	super()
	dim = false


func build() -> void:
	_running = UITheme.panel(Vector2(520, 0))
	UITheme.anchor(_running, Control.PRESET_TOP_LEFT, Vector2(60, 60))
	add_child(_running)
	var v := UITheme.vbox(10)
	_running.add_child(v)
	v.add_child(UITheme.label("TESTE DE DESEMPENHO", 22, UITheme.ACCENT, UITheme.FONT_TITLE))
	_where = UITheme.label("", 24, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	v.add_child(_where)
	v.add_child(UITheme.label("Leva uns dois minutos. Não troque de janela.", 18, UITheme.MUTED))
	_stop = UITheme.button("PARAR O TESTE", back, 260)
	v.add_child(_stop)

	var shade := ColorRect.new()
	shade.color = Color(UITheme.BG, 0.86)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UITheme.fill(shade)
	add_child(shade)
	var col := content_column(1240)
	_result = _column
	_result.visibility_changed.connect(func() -> void: shade.visible = _result.visible)
	var top := header("TESTE DE DESEMPENHO", " ")
	_setting = top.get_child(2)
	col.add_child(top)
	_table = GridContainer.new()
	_table.columns = COLUMNS.size()
	_table.add_theme_constant_override("h_separation", 34)
	_table.add_theme_constant_override("v_separation", 8)
	col.add_child(_table)
	_reading = UITheme.label("", 22, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	col.add_child(_reading)
	_saved = UITheme.label("", 18, UITheme.MUTED)
	col.add_child(_saved)
	var row := UITheme.hbox(16)
	col.add_child(row)
	_back = UITheme.button("VOLTAR", back, 260)
	row.add_child(_back)
	row.add_child(UITheme.button("COPIAR RELATÓRIO", _copy, 380))
	start()


## A volta vai começar.
func start() -> void:
	_running.visible = true
	_result.visible = false
	_where.text = "Preparando a cidade"
	set_first_focus(_stop)


func at(index: int, total: int, title: String) -> void:
	_where.text = "%d de %d · %s" % [index + 1, total, title]


## `reading`: o que o resultado quer dizer; `path`: onde o relatório ficou ("" se não deu para gravar).
func show_report(report: Dictionary, reading: PackedStringArray, path: String) -> void:
	_report = JSON.stringify(report, "\t", false)
	_running.visible = false
	_result.visible = true
	var a: Dictionary = report.ajuste
	_setting.text = "Perfil %s · %d × %d · %s" % [QualityProfiles.LABELS[a.perfil], a.tela[0], a.tela[1], report.aparelho.placa]
	for c in _table.get_children():
		c.queue_free()
	for title: String in COLUMNS:
		_table.add_child(UITheme.label(title, 17, UITheme.ACCENT, UITheme.FONT_TITLE))
	for s: Dictionary in report.cenas:
		_row(s.nome, s, UITheme.TEXT)
	_row("A volta toda", report.total, UITheme.ACCENT)
	var last: Dictionary = report.cenas[-1]
	_reading.text = "\n".join(reading)
	_saved.text = "Memória: %s MB · memória de vídeo: %s MB · abriu em %s s" % [last.memoria_mb, last.video_mb, _one(report.abrir_s)] \
		+ ("\nRelatório gravado em %s" % path if path != "" else "")
	set_first_focus(_back)


func _row(title: String, s: Dictionary, color: Color) -> void:
	var gpu: float = s.placa_ms.media
	for text: String in [title, "%.0f" % s.fps, "%.0f" % s.fps_piores_1, "%.0f ms" % s.quadro_ms.pior,
			_one(s.jogo_ms.media + s.desenho_ms.media) + " ms", _one(gpu) + " ms" if gpu > 0.0 else "—",
			str(s.gente.media + s.figurantes.media), str(s.desenhos.media)]:
		_table.add_child(UITheme.label(text, 20, color, UITheme.FONT_SEMIBOLD))


## Uma casa, com vírgula: 13.27 → 13,3.
func _one(n: float) -> String:
	return ("%.1f" % n).replace(".", ",")


func _copy() -> void:
	DisplayServer.clipboard_set(_report)
	_saved.text = "Relatório copiado: cole numa conversa ou num arquivo de texto."


func back() -> void:
	if _running.visible:
		ui.request("benchmark_stop")
	else:
		ui.pop()
