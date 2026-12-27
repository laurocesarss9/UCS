class_name SettingsMenu
extends MenuScreen
## Configurações: Vídeo (qualidade escalável PC/celular), Áudio, Controles e Jogo.
## Cada alteração é aplicada e salva na hora (Settings.set_value).

const QUALITY_KEYS: Array[String] = ["", "baixo", "medio", "alto", "ultra"]
const WINDOW_KEYS: Array[String] = ["fullscreen", "exclusive", "windowed"]
const SCALE_VALUES: Array[float] = [0.0, 0.5, 0.67, 0.75, 0.85, 1.0]
const FPS_VALUES: Array[int] = [-1, 30, 60, 120, 0]
const RENDERER_KEYS: Array[String] = ["auto", "forward_plus", "mobile", "gl_compatibility"]
const TOUCH_KEYS: Array[String] = ["auto", "sempre", "nunca"]
const DAY_VALUES: Array[float] = [12.0, 24.0, 48.0, 96.0]

var _tabs: TabContainer
var _test: Button
var _rows: Dictionary = {}
var _building := false


func build() -> void:
	var col := content_column(1180)
	col.add_child(header("CONFIGURAÇÕES", ""))
	_tabs = TabContainer.new()
	_tabs.custom_minimum_size = Vector2(1180, 640)
	col.add_child(_tabs)
	_build_video(_tab("VÍDEO"))
	_build_audio(_tab("ÁUDIO"))
	_build_controls(_tab("CONTROLES"))
	_build_game(_tab("JOGO"))
	var h := UITheme.hbox(12)
	var back_btn := UITheme.button("VOLTAR", func() -> void: ui.pop(), 260)
	h.add_child(back_btn)
	h.add_child(UITheme.button("RESTAURAR PADRÕES", _reset, 360))
	col.add_child(h)
	set_first_focus(back_btn)


func _tab(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(scroll)
	var v := UITheme.vbox(12)
	v.custom_minimum_size.x = 1150
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", 18)
	pad.add_theme_constant_override("margin_left", 6)
	pad.add_child(v)
	scroll.add_child(pad)
	return v


# ------------------------------------------------------------------ abas
func _build_video(v: VBoxContainer) -> void:
	var labels: Array[String] = ["Automático (%s)" % QualityProfiles.LABELS.get(QualityProfiles.detect_default(), "")]
	for q in QUALITY_KEYS.slice(1):
		labels.append(str(QualityProfiles.LABELS[q]))
	_option(v, "video/quality", "Qualidade gráfica", labels, QUALITY_KEYS)
	if not OS.has_feature("mobile") and not OS.has_feature("web"):
		_option(v, "video/window_mode", "Modo de exibição", ["Tela cheia", "Tela cheia exclusiva", "Janela"], WINDOW_KEYS)
		_toggle(v, "video/vsync", "Sincronização vertical (VSync)")
	_option(v, "video/render_scale", "Resolução de renderização", ["Do perfil", "50%", "67%", "75%", "85%", "100%"], SCALE_VALUES)
	_option(v, "video/fps_cap", "Limite de quadros por segundo", ["Do perfil", "30", "60", "120", "Ilimitado"], FPS_VALUES)
	_slider(v, "video/fov", "Campo de visão", 60.0, 95.0, 1.0, "%d°")
	_option(v, "video/renderer", "Renderizador (exige reiniciar)", ["Automático", "Forward+ (PC)", "Mobile", "Compatibilidade"], RENDERER_KEYS)
	v.add_child(_note("Sombras, oclusão de ambiente, reflexos e brilho mudam na hora. Distância de detalhe, vegetação e iluminação pública seguem o perfil ao reiniciar."))
	_test = UITheme.button("FAZER O TESTE", func() -> void: ui.request("benchmark"), 440)
	_row(v, "Teste de desempenho").add_child(_test)
	v.add_child(_note("Uma volta de dois minutos pela cidade mede quadros, processador, placa de vídeo e memória neste aparelho, e compara com a meta do perfil. Só a partir do menu principal."))


func _build_audio(v: VBoxContainer) -> void:
	_slider(v, "audio/master", "Volume geral", 0.0, 1.0, 0.05, "%d%%", 100.0)
	_slider(v, "audio/music", "Música", 0.0, 1.0, 0.05, "%d%%", 100.0)
	_slider(v, "audio/sfx", "Efeitos", 0.0, 1.0, 0.05, "%d%%", 100.0)
	_slider(v, "audio/ambience", "Ambiente da cidade", 0.0, 1.0, 0.05, "%d%%", 100.0)
	_slider(v, "audio/voice", "Vozes", 0.0, 1.0, 0.05, "%d%%", 100.0)
	_slider(v, "audio/ui", "Interface", 0.0, 1.0, 0.05, "%d%%", 100.0)


func _build_controls(v: VBoxContainer) -> void:
	_slider(v, "controls/mouse_sensitivity", "Sensibilidade do mouse", 0.2, 3.0, 0.05, "%.2f")
	_slider(v, "controls/stick_sensitivity", "Sensibilidade do analógico", 0.2, 3.0, 0.05, "%.2f")
	_toggle(v, "controls/invert_y", "Inverter eixo vertical da câmera")
	_option(v, "controls/touch", "Controles de toque", ["Automático", "Sempre", "Nunca"], TOUCH_KEYS)
	var ref := RichTextLabel.new()
	ref.bbcode_enabled = true
	ref.fit_content = true
	ref.custom_minimum_size = Vector2(1100, 0)
	ref.add_theme_font_size_override("normal_font_size", 20)
	ref.add_theme_font_size_override("bold_font_size", 20)
	ref.text = "\n".join([
		"[b][color=#F5B70A]Teclado e mouse[/color][/b]  WASD mover · Mouse câmera · Shift correr · Alt andar · C/Ctrl agachar · Espaço pular · E/F interagir · Q abordar · Botão direito observar · X arma · Clique atirar · Z trocar · R recarregar · H kit de socorro · T rádio · M mapa · J/Tab caderno · Esc pausa · F3 desempenho · F1 ocultar HUD",
		"[b][color=#F5B70A]Ao volante[/color][/b]  W/S ou ↑/↓ acelerar e frear (parado, ré) · A/D virar · Espaço freio de mão (na moto, o de trás) · G sirene · H buzina · L farol · V câmera · C olhar para trás · E descer",
		"[b][color=#F5B70A]Controle[/color][/b]  Analógico esquerdo mover · Direito câmera · LB/L3 correr · B agachar · A pular · X interagir · RB abordar · LT observar · RT atirar · X recarregar · Direcional ↓ arma, → trocar, ← kit, ↑ rádio · Y caderno · Select mapa · Start pausa. Ao volante: RT acelerar · LT freio e ré · A freio de mão · X descer · Direcional ← sirene, → câmera, ↓ farol · L3 buzina · R3 olhar para trás",
		"[b][color=#F5B70A]Toque[/color][/b]  Joystick à esquerda · arrastar à direita gira a câmera · botões de ação à direita · dois dedos aproximam o mapa e as provas · ao volante, o joystick vira o volante e os pedais ficam à direita",
	])
	v.add_child(ref)


func _build_game(v: VBoxContainer) -> void:
	_toggle(v, "game/subtitles", "Legendas")
	_slider(v, "game/subtitle_size", "Tamanho das legendas", 0.8, 1.5, 0.05, "%d%%", 100.0)
	_toggle(v, "game/auto_advance", "Avançar diálogos automaticamente")
	_toggle(v, "game/minimap", "Minimapa")
	_slider(v, "game/ui_scale", "Escala da interface", 0.8, 1.3, 0.05, "%d%%", 100.0, false)
	_option(v, "game/day_length_min", "Duração de um dia no jogo", ["12 minutos", "24 minutos", "48 minutos", "96 minutos"], DAY_VALUES)


# ------------------------------------------------------------------ widgets
func _row(v: VBoxContainer, text: String) -> HBoxContainer:
	var h := UITheme.hbox(20)
	var l := UITheme.label(text, 22, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	l.custom_minimum_size.x = 470
	h.add_child(l)
	v.add_child(h)
	return h


func _option(v: VBoxContainer, key: String, text: String, labels: Array, values: Array) -> void:
	var h := _row(v, text)
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(440, 46)
	for l: Variant in labels:
		ob.add_item(str(l))
	ob.item_selected.connect(func(i: int) -> void:
		if not _building:
			Settings.set_value(key, values[i]))
	h.add_child(ob)
	_rows[key] = {"kind": "option", "node": ob, "values": values}


func _toggle(v: VBoxContainer, key: String, text: String) -> void:
	var h := _row(v, text)
	var cb := CheckButton.new()
	cb.text = ""
	cb.toggled.connect(func(on: bool) -> void:
		if not _building:
			Settings.set_value(key, on))
	h.add_child(cb)
	_rows[key] = {"kind": "toggle", "node": cb}


## live = false: o valor só é aplicado ao soltar o controle (usado na escala da interface,
## que redimensiona o próprio menu enquanto se arrasta).
func _slider(v: VBoxContainer, key: String, text: String, lo: float, hi: float, step: float,
		fmt: String, display_mul: float = 1.0, live: bool = true) -> void:
	var h := _row(v, text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size = Vector2(440, 32)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var val := UITheme.label("", 20, UITheme.MUTED, UITheme.FONT_SEMIBOLD)
	val.custom_minimum_size.x = 90
	var dragging := [false]
	s.drag_started.connect(func() -> void: dragging[0] = true)
	s.drag_ended.connect(func(_changed: bool) -> void:
		dragging[0] = false
		if not _building:
			Settings.set_value(key, s.value))
	s.value_changed.connect(func(x: float) -> void:
		val.text = fmt % (x * display_mul)
		if not _building and (live or not dragging[0]):
			Settings.set_value(key, x))
	h.add_child(s)
	h.add_child(val)
	_rows[key] = {"kind": "slider", "node": s, "label": val, "fmt": fmt, "mul": display_mul}


func _note(text: String) -> Label:
	var l := UITheme.label(text, 18, UITheme.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 1100
	return l


func refresh() -> void:
	_building = true
	_test.disabled = not ui.at_main_menu()
	for key: String in _rows:
		var r: Dictionary = _rows[key]
		var value: Variant = Settings.get_value(key)
		match str(r["kind"]):
			"option":
				var values: Array = r["values"]
				var idx := 0
				for i in values.size():
					if str(values[i]) == str(value) or (value is float and values[i] is float and is_equal_approx(float(values[i]), float(value))):
						idx = i
				(r["node"] as OptionButton).select(idx)
			"toggle":
				(r["node"] as CheckButton).button_pressed = bool(value)
			"slider":
				var s: HSlider = r["node"]
				s.value = float(value)
				(r["label"] as Label).text = str(r["fmt"]) % (float(value) * float(r["mul"]))
	_building = false


func _reset() -> void:
	Settings.reset_to_defaults()
	refresh()
	EventBus.notify("Configurações restauradas.", "info")
