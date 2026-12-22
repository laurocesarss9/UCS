class_name TestimonyView
extends PanelContainer
## Relato de uma testemunha, na folha do bloco: uma frase por linha. Escolher uma frase passa o marca-texto no que
## ela tem de importante (`picked`) ou deixa um comentário do Ventura embaixo.

signal picked(point: String)
signal left()

const PAPER := Color("#E9E3D2")
const RULE := Color(0.35, 0.5, 0.68, 0.28)
const MARGIN_LINE := Color(0.78, 0.25, 0.22, 0.45)
const INK := Color("#26325E")
const MARKER := Color(0.98, 0.83, 0.2, 0.62)
const LINE := 42.0

var evidence := ""
var _who: Label
var _where: Label
var _lines: VBoxContainer
var _first: Button


func _init() -> void:
	var sb := UITheme.box(PAPER, 4)
	sb.content_margin_left = 96
	sb.content_margin_right = 44
	sb.content_margin_top = 34
	sb.content_margin_bottom = 24
	add_theme_stylebox_override("panel", sb)
	var v := UITheme.vbox(4)
	add_child(v)
	_who = _ink("", 40, UITheme.FONT_TITLE)
	v.add_child(_who)
	_where = _ink("", 21, UITheme.FONT_SEMIBOLD, Color(INK, 0.65))
	v.add_child(_where)
	var gap := Control.new()
	gap.custom_minimum_size.y = 16
	v.add_child(gap)
	_lines = UITheme.vbox(0)
	_lines.resized.connect(queue_redraw)
	v.add_child(_lines)


func _draw() -> void:
	var y := fposmod(_lines.global_position.y - global_position.y, LINE) + LINE * 3.0 - 3.0
	while y < size.y - 18.0:
		draw_line(Vector2(0, y), Vector2(size.x, y), RULE, 1.5)
		y += LINE
	draw_line(Vector2(74, 0), Vector2(74, size.y), MARGIN_LINE, 2.0)
	for k in 9:
		draw_circle(Vector2(34, 60 + k * (size.y - 120.0) / 8.0), 9.0, Color(UITheme.BG, 0.9))


func show_exam(id: String) -> void:
	evidence = id
	var e := CaseFiles.exam(id)
	_who.text = str(e.get("quem", ""))
	_where.text = str(e.get("onde", ""))
	for c in _lines.get_children():
		_lines.remove_child(c)
		c.queue_free()
	_first = null
	for s: Dictionary in e.get("trechos", []):
		var row := UITheme.vbox(0)
		var b := _sentence("— " + str(s.fala))
		var note := _ink("", 20, UITheme.FONT_REGULAR, Color(0.62, 0.2, 0.16))
		note.add_theme_font_override("font", UITheme.hand_font())
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.custom_minimum_size = Vector2(600, LINE)
		note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		note.visible = false
		b.pressed.connect(_choose.bind(s, b, note))
		row.add_child(b)
		row.add_child(note)
		_lines.add_child(row)
		if s.has("id") and CaseFiles.has_note(id, str(s.id)):
			_mark(b)
		if _first == null:
			_first = b


func focus_first() -> void:
	if _first != null:
		_first.grab_focus()


## Escolhe a frase de um ponto, como se tivesse sido clicada (robô e testes).
func choose(point: String) -> void:
	var list: Array = CaseFiles.exam(evidence).get("trechos", [])
	for i in list.size():
		if str((list[i] as Dictionary).get("id", "")) == point:
			(_lines.get_child(i).get_child(0) as Button).pressed.emit()


func _choose(s: Dictionary, b: Button, note: Label) -> void:
	if s.has("id"):
		_mark(b)
		picked.emit(str(s.id))
		return
	note.text = "   " + str(s.get("comentario", ""))
	note.visible = not note.visible


func _sentence(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(700, LINE)
	b.resized.connect(func() -> void: _seat(b))
	b.add_theme_font_override("font", UITheme.hand_font())
	b.add_theme_font_size_override("font_size", 28)
	for c: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, INK)
	b.add_theme_stylebox_override("normal", UITheme.box(Color(0, 0, 0, 0), 3, 0, Vector2(12, 0)))
	b.add_theme_stylebox_override("hover", UITheme.box(Color(0, 0, 0, 0.06), 3, 0, Vector2(12, 0)))
	b.add_theme_stylebox_override("pressed", UITheme.box(Color(0, 0, 0, 0.1), 3, 0, Vector2(12, 0)))
	b.add_theme_stylebox_override("focus", UITheme.outline(Color("#B07A00"), 3))
	b.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed("ui_cancel") and InputConfig.last_device == "gamepad":
			left.emit()
			b.accept_event())
	return b


## Altura em linhas inteiras da pauta, para a frase seguinte também cair na linha.
func _seat(b: Button) -> void:
	var rows := ceilf((b.get_minimum_size().y - 1.0) / LINE)
	b.custom_minimum_size.y = maxf(LINE, rows * LINE)


func _mark(b: Button) -> void:
	for s: String in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(s, UITheme.box(MARKER, 3, 0, Vector2(12, 0)))


func _ink(text: String, font_size: int, font_path: String, col: Color = INK) -> Label:
	var l := UITheme.label(text, font_size, col, font_path)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	return l
