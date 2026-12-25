class_name LinksTab
extends HBoxContainer
## Aba LIGAÇÕES do caderno: à esquerda, as perguntas do caso; à direita, o mural com as anotações. Escolher duas
## que se respondem estica uma linha entre elas e traz a conclusão, que também vira ficha do mural.

signal changed()

const SIDE_W := 450.0
const COLUMNS := 4
const CARD := Vector2(276, 102)
const GAP := Vector2(28, 20)
const GAP_MIN := 10.0                # com muitas filas, o espaço entre elas aperta até aqui; depois, tudo encolhe
const EDGE := Vector2(12, 20)
const PAPER := Color("#EAE4D4")
const NOTE_YELLOW := Color("#F2C84B")
const INK := Color("#1D2129")
const STRING := Color("#D2402F")

var case_id := ""
var picked := ""                     # primeira ficha escolhida
var _cases: HBoxContainer
var _questions: VBoxContainer
var _board: Control
var _strings: Control
var _strip_title: Label
var _strip_text: Label
var _cards := {}                     # chave da anotação → botão no mural
var _new := ""                       # conclusão que acabou de sair
var _held := false                   # a faixa de baixo mostra o resultado de uma ligação
var _fit := 1.0                      # tamanho das fichas, para caberem todas


func _ready() -> void:
	add_theme_constant_override("separation", 26)
	var side := ScrollContainer.new()
	side.custom_minimum_size.x = SIDE_W
	side.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(side)
	var sv := UITheme.vbox(12)
	sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_child(sv)
	_cases = UITheme.hbox(10)
	sv.add_child(_cases)
	_questions = UITheme.vbox(10)
	sv.add_child(_questions)
	var right := UITheme.vbox(12)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(right)
	_board = Control.new()
	_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_board.clip_contents = true
	_board.draw.connect(_draw_board)
	_board.resized.connect(_place_cards)
	right.add_child(_board)
	_strings = Control.new()
	_strings.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UITheme.fill(_strings)
	_strings.draw.connect(_draw_strings)
	_board.add_child(_strings)
	var strip := UITheme.panel(Vector2(0, 104), UITheme.PANEL_LIGHT, 16)
	right.add_child(strip)
	var v := UITheme.vbox(2)
	strip.add_child(v)
	_strip_title = UITheme.label("", 23, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	v.add_child(_strip_title)
	_strip_text = UITheme.label("", 20, UITheme.MUTED)
	_strip_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_strip_text)


func _process(_delta: float) -> void:
	if picked != "" and is_visible_in_tree():
		_strings.queue_redraw()


func refresh() -> void:
	picked = ""
	_new = ""
	_held = false
	var open := CaseFiles.open_cases()
	if not open.any(func(c: Dictionary) -> bool: return c.id == case_id):
		case_id = str(open[0].id) if not open.is_empty() else ""
	for c in _cases.get_children():
		_cases.remove_child(c)
		c.queue_free()
	for c: Dictionary in open:
		var b := UITheme.button(str(c.titulo).to_upper(), show_case.bind(str(c.id)))
		b.add_theme_font_size_override("font_size", 22)
		if c.id == case_id:
			var sb := UITheme.box(Color(1, 1, 1, 0.13), 4, 0, Vector2(18, 8))
			sb.border_color = UITheme.ACCENT
			sb.border_width_bottom = 4
			b.add_theme_stylebox_override("normal", sb)
		_cases.add_child(b)
	_fill_questions()
	_fill_cards()
	_default_strip()


func show_case(id: String) -> void:
	case_id = id
	refresh()


## Botão de uma ficha do mural (robô e testes), ou nulo.
func card_button(key: String) -> Button:
	return _cards.get(key)


## Solta a ficha escolhida. Devolve false se não havia nenhuma.
func let_go() -> bool:
	if picked == "":
		return false
	choose(picked)
	return true


func focus_first() -> void:
	if not _cards.is_empty():
		(_cards.values()[0] as Button).grab_focus()
	elif _cases.get_child_count() > 0:
		(_cases.get_child(0) as Button).grab_focus()


# ------------------------------------------------------------------ perguntas

func _fill_questions() -> void:
	for c in _questions.get_children():
		_questions.remove_child(c)
		c.queue_free()
	var open := 0
	for q: Dictionary in CaseFiles.questions(case_id):
		var solved := CaseFiles.is_solved(str(q.id))
		if not solved and not CaseFiles.is_open(q):
			continue
		open += 1
		_questions.add_child(_question_card(q, solved))
	if open == 0:
		_questions.add_child(_wrap("As perguntas do caso aparecem aqui conforme você recolhe evidências.", 21, UITheme.MUTED, UITheme.FONT_REGULAR))


func _question_card(q: Dictionary, solved: bool) -> Control:
	var card := UITheme.panel(Vector2(SIDE_W - 16.0, 0), Color(1, 1, 1, 0.09 if not solved else 0.04), 14)
	var sb := card.get_theme_stylebox("panel") as StyleBoxFlat
	sb.border_color = UITheme.POSITIVE if solved else UITheme.ACCENT
	sb.border_width_left = 4
	var h := UITheme.hbox(12)
	card.add_child(h)
	var mark := UITheme.title("✓" if solved else "?", 30, UITheme.POSITIVE if solved else UITheme.ACCENT)
	mark.custom_minimum_size.x = 24
	mark.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(mark)
	var v := UITheme.vbox(2)
	h.add_child(v)
	if solved:
		v.add_child(_wrap(str(q.pergunta), 17, UITheme.MUTED, UITheme.FONT_REGULAR))
		v.add_child(_wrap(str(q.titulo), 23, UITheme.TEXT, UITheme.FONT_SEMIBOLD))
	else:
		v.add_child(_wrap(str(q.pergunta), 23, UITheme.TEXT, UITheme.FONT_SEMIBOLD))
	return card


# ------------------------------------------------------------------ mural

func _fill_cards() -> void:
	for c in _board.get_children():
		_board.remove_child(c)
		if c != _strings:
			c.queue_free()
	_cards.clear()
	for key in CaseFiles.cards(case_id):
		var b := _card(key)
		_cards[key] = b
		_board.add_child(b)
	_board.add_child(_strings)       # por cima das fichas
	_place_cards()
	if _cards.has(CaseFiles.DEDUCTION + _new):
		_pin_up(_cards[CaseFiles.DEDUCTION + _new])


func _place_cards() -> void:
	var rows := maxi(1, ceili(float(_cards.size()) / COLUMNS))
	var room := _board.size - EDGE * 2.0
	var gap := Vector2(GAP.x, clampf((room.y - rows * CARD.y) / maxf(1.0, rows - 1.0), GAP_MIN, GAP.y))
	var need := Vector2(COLUMNS, rows) * (CARD + gap) - gap
	_fit = clampf(minf(room.x / need.x, room.y / need.y), 0.5, 1.0)
	var step := (CARD + gap) * _fit
	var first := Vector2((_board.size.x - need.x * _fit) * 0.5, EDGE.y) + CARD * 0.5 * _fit
	var i := 0
	for key: String in _cards:
		var b: Button = _cards[key]
		var seed_value := absi(hash(key))
		var stray := Vector2(float(seed_value % 9) - 4.0, float(seed_value / 9 % 7) - 3.0)
		b.size = CARD
		b.pivot_offset = CARD * 0.5
		b.scale = Vector2.ONE * _fit
		b.position = first + Vector2(i % COLUMNS, i / COLUMNS) * step + stray * _fit - CARD * 0.5
		b.rotation = (float(seed_value % 11) - 5.0) * 0.0035
		i += 1
	_board.queue_redraw()
	_strings.queue_redraw()


func _card(key: String) -> Button:
	var info := CaseFiles.card(key)
	var conclusion := key.begins_with(CaseFiles.DEDUCTION)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(choose.bind(key))
	b.mouse_entered.connect(b.grab_focus)
	b.focus_entered.connect(_on_card_focus.bind(key))
	b.focus_exited.connect(func() -> void: b.z_index = 0)
	_style_card(b, NOTE_YELLOW if conclusion else PAPER, false)
	var v := UITheme.vbox(0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 14.0
	v.offset_right = -12.0
	v.offset_top = 24.0
	v.offset_bottom = -8.0
	b.add_child(v)
	var t := UITheme.label(str(info.titulo), 22, INK, UITheme.FONT_SEMIBOLD)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.max_lines_visible = 2
	t.add_theme_constant_override("line_spacing", -4)
	t.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(t)
	var s := UITheme.label(str(info.fonte), 16, Color(INK, 0.62), UITheme.FONT_SEMIBOLD)
	v.add_child(s)
	for l: Label in [t, s]:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


## A conclusão que acabou de sair chega ao mural.
func _pin_up(b: Button) -> void:
	b.scale = Vector2.ONE * _fit * 1.35
	b.modulate.a = 0.0
	var tw := b.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
	tw.tween_property(b, "scale", Vector2.ONE * _fit, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "modulate:a", 1.0, 0.2)


func _style_card(b: Button, col: Color, on: bool) -> void:
	for s: String in ["normal", "hover", "pressed", "focus"]:
		var sb := UITheme.box(col, 3)
		sb.shadow_color = Color(0, 0, 0, 0.45)
		sb.shadow_size = 6
		sb.shadow_offset = Vector2(2, 4)
		if on:
			sb.set_border_width_all(4)
			sb.border_color = STRING
		elif s == "focus":
			sb.draw_center = false
			sb.shadow_size = 0
			sb.set_border_width_all(4)
			sb.border_color = UITheme.ACCENT if col != NOTE_YELLOW else Color.WHITE
		b.add_theme_stylebox_override(s, sb)


func _on_card_focus(key: String) -> void:
	AudioManager.play_ui("hover", -8.0)
	(_cards[key] as Button).z_index = 1
	if _held:
		_held = false
		return
	var info := CaseFiles.card(key)
	_set_strip(str(info.titulo), str(info.texto), UITheme.TEXT)


## Escolhe uma ficha: a primeira fica presa na linha; a segunda tenta a ligação.
func choose(key: String) -> void:
	if picked == "":
		picked = key
		_style_card(_cards[key], _color_of(key), true)
		AudioManager.play_ui("confirm", -6.0)
		var info := CaseFiles.card(key)
		_set_strip(str(info.titulo), str(info.texto) + "  Escolha a outra ponta.", UITheme.TEXT)
		_strings.queue_redraw()
		return
	var first := picked
	picked = ""
	_style_card(_cards[first], _color_of(first), false)
	_strings.queue_redraw()
	if first == key:
		_default_strip()
		return
	var r := CaseFiles.link(case_id, first, key)
	if not r.ok:
		AudioManager.play_ui("erro")
		_set_strip("Não encaixa" if str(r.id) == "" else "Já respondido", str(r.texto), UITheme.MUTED)
		return
	AudioManager.play_ui("ligar")
	_new = str(r.id)
	_fill_questions()
	_fill_cards()
	_held = true
	(_cards[CaseFiles.DEDUCTION + _new] as Button).grab_focus()
	var q := CaseFiles.question(_new)
	_set_strip("%s   +%d XP" % [str(q.titulo), int(q.get("xp", 0))], str(r.texto), UITheme.ACCENT)
	changed.emit()


func _color_of(key: String) -> Color:
	return NOTE_YELLOW if key.begins_with(CaseFiles.DEDUCTION) else PAPER


func _set_strip(title: String, text: String, col: Color) -> void:
	_strip_title.text = title
	_strip_title.add_theme_color_override("font_color", col)
	_strip_text.text = text


func _default_strip() -> void:
	if _cards.is_empty():
		_set_strip("O mural está vazio", "Examine as evidências: cada detalhe anotado vira uma ficha aqui.", UITheme.TEXT)
	elif CaseFiles.answerable() > 0:
		_set_strip("Duas dessas fichas respondem a uma pergunta", "Escolha a primeira, depois a outra ponta. Errar não custa nada.", UITheme.TEXT)
	else:
		_set_strip("Escolha duas fichas que se respondem", "Se nada encaixar, volte às evidências: pode faltar um detalhe.", UITheme.TEXT)


# ------------------------------------------------------------------ desenho

func _draw_board() -> void:
	_board.draw_rect(Rect2(Vector2.ZERO, _board.size), Color("#1A1713"))
	for y in range(0, int(_board.size.y / 26.0) + 1):
		for x in range(0, int(_board.size.x / 26.0) + 1):
			var h := absi(hash(Vector2i(x, y)))
			_board.draw_circle(Vector2(x * 26.0 + h % 17, y * 26.0 + h / 17 % 19), 1.0 + float(h % 3) * 0.5, Color(1.0, 0.86, 0.62, 0.05 + 0.015 * (h % 3)))
	_board.draw_rect(Rect2(Vector2.ZERO, _board.size), Color("#4A3522"), false, 8.0)


## Alfinete de uma ficha, no mural.
func _pin(key: String) -> Vector2:
	var b: Button = _cards[key]
	return b.position + CARD * 0.5 + Vector2(0, (9.0 - CARD.y * 0.5) * _fit).rotated(b.rotation)


func _draw_strings() -> void:
	var c := _strings
	for q: Dictionary in CaseFiles.questions(case_id):
		if not CaseFiles.is_solved(str(q.id)):
			continue
		var pair := CaseFiles.answer_of(str(q.id))
		if pair.size() == 2 and _cards.has(pair[0]) and _cards.has(pair[1]):
			_string(c, _pin(pair[0]), _pin(pair[1]), 1.0)
	for key: String in _cards:
		var p := _pin(key)
		c.draw_circle(p + Vector2(1.5, 2.5), 6.5, Color(0, 0, 0, 0.4), true, -1.0, true)
		c.draw_circle(p, 6.0, STRING if not key.begins_with(CaseFiles.DEDUCTION) else UITheme.TEAL, true, -1.0, true)
		c.draw_circle(p - Vector2(1.8, 1.8), 1.8, Color(1, 1, 1, 0.65), true, -1.0, true)
	if picked != "":
		var to := c.get_local_mouse_position()
		if InputConfig.last_device != "keyboard" or not Rect2(Vector2.ZERO, c.size).has_point(to):
			to = _pin(picked)
			for key: String in _cards:
				if (_cards[key] as Button).has_focus():
					to = _pin(key)
		if to.distance_to(_pin(picked)) > 8.0:
			_string(c, _pin(picked), to, 0.55)


## Linha esticada com uma barriga leve.
func _string(c: Control, a: Vector2, b: Vector2, alpha: float) -> void:
	var sag := Vector2(0, 3.0 + a.distance_to(b) * 0.012)
	var pts := PackedVector2Array()
	for i in 25:
		var t := i / 24.0
		pts.append(a.lerp(b, t) + sag * 4.0 * t * (1.0 - t))
	var shadow := PackedVector2Array()
	for p in pts:
		shadow.append(p + Vector2(2, 5))
	c.draw_polyline(shadow, Color(0, 0, 0, 0.35 * alpha), 4.0, true)
	c.draw_polyline(pts, Color(STRING, alpha), 3.0, true)


func _wrap(text: String, font_size: int, col: Color, font_path: String) -> Label:
	var l := UITheme.label(text, font_size, col, font_path)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = SIDE_W - 88.0
	return l
