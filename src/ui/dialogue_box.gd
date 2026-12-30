class_name DialogueBox
extends Control
## Caixa de diálogo: nome de quem fala (na cor do personagem), texto com efeito de digitação
## e escolhas numeradas (teclas 1–5, controle ou clique/toque). Sem orador, o texto é narração (em
## itálico, sem a faixa do nome); nas cenas sem fala ("hold") a caixa some. Avança com a ação
## "dialogue_advance". Chamadas de rádio aparecem em uma faixa compacta.

const MAX_CHOICES := 5

var _panel: PanelContainer
var _head: HBoxContainer
var _speaker: Label
var _note: Label                 # ao lado do nome, o que se precisa saber para escolher ("note"): quanto há na carteira
var _text: RichTextLabel
var _choices: VBoxContainer
var _hint: Label
var _visible_chars := 0.0
var _choice_buttons: Array[Button] = []


func _ready() -> void:
	UITheme.fill(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = UITheme.panel(Vector2(1100, 0), Color(0.04, 0.05, 0.07, 0.9), 22)
	_panel.visible = false
	add_child(_panel)
	_relayout()
	var v := UITheme.vbox(10)
	_panel.add_child(v)
	_head = UITheme.hbox(10)
	_head.add_child(UITheme.accent_bar(5, 26))
	_speaker = UITheme.title("", 30, UITheme.ACCENT)
	_head.add_child(_speaker)
	_note = UITheme.label("", 21, UITheme.POSITIVE, UITheme.FONT_SEMIBOLD)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head.add_child(_note)
	v.add_child(_head)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = false
	_text.fit_content = true
	_text.scroll_active = false
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(1050, 0)
	_text.add_theme_font_size_override("normal_font_size", 27)
	v.add_child(_text)
	_choices = UITheme.vbox(6)
	v.add_child(_choices)
	_hint = UITheme.label("", 17, UITheme.MUTED, UITheme.FONT_SEMIBOLD)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(_hint)
	DialogueManager.line_started.connect(_on_line)
	DialogueManager.choices_presented.connect(_on_choices)
	DialogueManager.finished.connect(func(_id: String) -> void: _close())
	DialogueManager.stopped.connect(func(_id: String) -> void: _close())
	process_mode = Node.PROCESS_MODE_PAUSABLE


func _on_line(line: Dictionary) -> void:
	_panel.visible = float(line.get("hold", 0.0)) <= 0.0 or str(line.get("text", "")) != ""
	var narration := str(line.get("speaker", "")) == ""
	_head.visible = not narration
	_text.add_theme_color_override("default_color", UITheme.MUTED if narration else UITheme.TEXT)
	_speaker.text = str(line.get("speaker_name", "")).to_upper()
	_note.text = str(line.get("note", ""))
	_speaker.add_theme_color_override("font_color", Util.color(line.get("color", "#F5B70A"), UITheme.ACCENT))
	var scale := float(Settings.get_value("game/subtitle_size"))
	_text.add_theme_font_size_override("normal_font_size", int(27 * scale))
	_text.text = str(line.get("text", ""))
	_text.visible_characters = 0
	_visible_chars = 0.0
	_clear_choices()
	_hint.text = "%s  continuar" % _advance_glyph()
	_hint.visible = (line.get("choices", []) as Array).is_empty()
	_relayout()


func _on_choices(choices: Array) -> void:
	_clear_choices()
	_hint.visible = false
	for i in choices.size():
		var c: Dictionary = choices[i]
		var b := UITheme.button("%d   %s" % [i + 1, str(c.get("text", ""))], func() -> void: _pick(i))
		b.add_theme_font_override("font", UITheme.font(UITheme.FONT_SEMIBOLD))
		b.add_theme_font_size_override("font_size", 23)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(1050, 48)
		_choices.add_child(b)
		_choice_buttons.append(b)
	_text.visible_characters = -1
	if not _choice_buttons.is_empty():
		_choice_buttons[0].grab_focus.call_deferred()
	_relayout()


func _pick(i: int) -> void:
	_clear_choices()
	DialogueManager.choose(i)


## Toque na tela durante o diálogo (controles de toque) avança a fala.
func tap_advance() -> void:
	if not DialogueManager.is_active() or DialogueManager.is_awaiting_choice():
		return
	if _text.visible_characters >= 0:
		_text.visible_characters = -1
	else:
		DialogueManager.advance()


func _clear_choices() -> void:
	for b in _choice_buttons:
		b.queue_free()
	_choice_buttons.clear()


func is_open() -> bool:
	return _panel.visible


func _close() -> void:
	_panel.visible = false
	_clear_choices()


## A caixa fica logo acima da faixa de cinema inferior (diálogos sempre usam letterbox).
func _relayout() -> void:
	var bar := get_viewport_rect().size.y * CinematicOverlay.BAR_FRACTION
	UITheme.anchor(_panel, Control.PRESET_CENTER_BOTTOM, Vector2(0, -(bar + 18.0)))


func _process(delta: float) -> void:
	if not _panel.visible:
		return
	if _text.visible_characters >= 0 and _text.visible_characters < _text.get_total_character_count():
		_visible_chars += delta * 55.0
		_text.visible_characters = int(_visible_chars)
		if _text.visible_characters >= _text.get_total_character_count():
			_text.visible_characters = -1


func _unhandled_input(event: InputEvent) -> void:
	if not DialogueManager.is_active() or get_tree().paused:
		return
	if DialogueManager.is_awaiting_choice():
		for i in MAX_CHOICES:
			if event.is_action_pressed("choice_%d" % (i + 1)) and i < _choice_buttons.size():
				_pick(i)
				get_viewport().set_input_as_handled()
				return
		return
	if event.is_action_pressed("dialogue_advance") and not event.is_echo():
		if _text.visible_characters >= 0:
			_text.visible_characters = -1   # primeiro toque completa o texto
		else:
			DialogueManager.advance()
		get_viewport().set_input_as_handled()


func _advance_glyph() -> String:
	match InputConfig.last_device:
		"gamepad":
			return "A"
		"touch":
			return "Toque"
	return "Espaço"
