class_name EvidenceTab
extends HBoxContainer
## Aba EVIDÊNCIAS do caderno: a lista por caso, o exame no meio (objeto, gravação ou relato) e as anotações à
## direita, com o que ainda falta notar.

signal links_requested()
signal changed()

const LIST_W := 340.0
const NOTES_W := 440.0
const HINTS := {
	"objeto": {"keyboard": "Arraste para girar · a roda aproxima · clique num círculo para anotar", "gamepad": "Analógico direito gira · gatilhos aproximam · A anota",
		"touch": "Arraste para girar · dois dedos aproximam · toque num círculo para anotar"},
	"video": {"keyboard": "Clique para parar e tocar · arraste a linha do tempo · clique num círculo para anotar", "gamepad": "Analógico direito volta e adianta · A para, toca e anota",
		"touch": "Toque para parar e tocar · arraste a linha do tempo · toque num círculo para anotar"},
	"relato": {"keyboard": "Leia com calma e escolha as frases que importam", "gamepad": "Leia com calma e escolha as frases que importam", "touch": "Leia com calma e toque nas frases que importam"},
}

var viewer: EvidenceViewer
var testimony: TestimonyView
var selected := ""
var _list: VBoxContainer
var _notes: VBoxContainer
var _stage: Control
var _hint: Label
var _empty: Label
var _buttons := {}                   # evidência → botão da lista
var _fresh := ""                     # anotação que acabou de entrar, para destacar


func _ready() -> void:
	add_theme_constant_override("separation", 20)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = LIST_W
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_list = UITheme.vbox(8)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	var mid := UITheme.vbox(10)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(mid)
	_stage = Control.new()
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_child(_stage)
	viewer = EvidenceViewer.new()
	UITheme.fill(viewer)
	_stage.add_child(viewer)
	testimony = TestimonyView.new()
	UITheme.fill(testimony)
	_stage.add_child(testimony)
	_empty = UITheme.label("Nenhuma evidência registrada ainda.\nExamine os lugares e converse com as testemunhas.", 24, UITheme.MUTED)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UITheme.fill(_empty)
	_stage.add_child(_empty)
	_hint = UITheme.label("", 19, UITheme.MUTED)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.add_child(_hint)
	var side := ScrollContainer.new()
	side.custom_minimum_size.x = NOTES_W
	side.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(side)
	_notes = UITheme.vbox(12)
	_notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_child(_notes)
	for v: Node in [viewer, testimony]:
		v.connect("picked", _on_picked)
		v.connect("left", focus_list)


func _process(_delta: float) -> void:
	if is_visible_in_tree() and selected != "":
		_hint.text = HINTS[str(CaseFiles.exam(selected).tipo)][InputConfig.last_device]


## Atualiza a lista. `prefer` escolhe a evidência que abre (a última recolhida, por exemplo).
func refresh(prefer: String = "") -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_buttons.clear()
	var order: Array[String] = []
	for c: Dictionary in CaseFiles.open_cases():
		var head := UITheme.label(str(c.titulo).to_upper(), 20, UITheme.ACCENT, UITheme.FONT_TITLE)
		_list.add_child(head)
		for ev: String in c.evidencias:
			if GameState.has_evidence(ev):
				_list.add_child(_list_button(ev))
				order.append(ev)
	if prefer in order:
		selected = prefer
	elif not (selected in order):
		selected = order[0] if not order.is_empty() else ""
	_empty.visible = selected == ""
	_hint.visible = selected != ""
	select(selected)


func select(ev: String) -> void:
	selected = ev
	_fresh = ""
	var kind := str(CaseFiles.exam(ev).get("tipo", ""))
	viewer.visible = kind in ["objeto", "video"]
	testimony.visible = kind == "relato"
	if viewer.visible:
		viewer.show_exam(ev)
	else:
		viewer.evidence = ""
		if testimony.visible:
			testimony.show_exam(ev)
	_mark_selected()
	_fill_notes()


func focus_list() -> void:
	if _buttons.has(selected):
		(_buttons[selected] as Button).grab_focus()


func focus_exam() -> void:
	if viewer.visible:
		viewer.grab_focus()
	else:
		testimony.focus_first()


func _list_button(ev: String) -> Button:
	var b := UITheme.button(str(GameState.item_info(ev).get("name", ev)), func() -> void:
		if selected != ev:
			select(ev)
		if InputConfig.last_device != "touch":
			focus_exam())
	b.add_theme_font_override("font", UITheme.font(UITheme.FONT_SEMIBOLD))
	b.add_theme_font_size_override("font_size", 21)
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.custom_minimum_size = Vector2(LIST_W - 14.0, 54)
	var count := UITheme.label("", 19, UITheme.MUTED, UITheme.FONT_SEMIBOLD)
	count.name = "Conta"
	count.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	count.offset_right = -14.0
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(count)
	b.focus_entered.connect(_mark_selected)
	b.focus_exited.connect(_mark_selected)
	_buttons[ev] = b
	return b


func _mark_selected() -> void:
	for ev: String in _buttons:
		var b: Button = _buttons[ev]
		var on := ev == selected
		var sb := UITheme.box(Color(1, 1, 1, 0.13 if on else 0.05), 4, 0, Vector2(18, 10))
		if on:
			sb.border_color = UITheme.ACCENT
			sb.border_width_left = 5
		b.add_theme_stylebox_override("normal", sb)
		var count: Label = b.get_node("Conta")
		var done := CaseFiles.is_examined(ev)
		count.text = "✓" if done else "%d/%d" % [CaseFiles.found(ev), CaseFiles.points(ev).size()]
		count.add_theme_color_override("font_color", UITheme.BG if b.has_focus() else (UITheme.POSITIVE if done else UITheme.ACCENT))
		count.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))


func _on_picked(point: String) -> void:
	if not CaseFiles.take_note(selected, point):
		return
	AudioManager.play_ui("anotar")
	_fresh = point
	_mark_selected()
	_fill_notes()
	changed.emit()


func _fill_notes() -> void:
	for c in _notes.get_children():
		_notes.remove_child(c)
		c.queue_free()
	if selected == "":
		return
	var info := GameState.item_info(selected)
	_notes.add_child(UITheme.title(str(info.get("name", selected)), 34))
	_notes.add_child(_wrap(str(info.get("description", "")), 19, UITheme.MUTED))
	var total := CaseFiles.points(selected).size()
	var found := CaseFiles.found(selected)
	_notes.add_child(UITheme.label("ANOTAÇÕES  %d de %d" % [found, total], 20, UITheme.ACCENT, UITheme.FONT_TITLE))
	for p: Dictionary in CaseFiles.points(selected):
		_notes.add_child(_note_card(p) if CaseFiles.has_note(selected, str(p.id)) else _blank_card())
	if CaseFiles.answerable() > 0:
		var b := UITheme.button("LIGAR ANOTAÇÕES", func() -> void: links_requested.emit(), NOTES_W - 16.0)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		_notes.add_child(b)


func _note_card(p: Dictionary) -> Control:
	var card := UITheme.panel(Vector2(NOTES_W - 16.0, 0), Color(1, 1, 1, 0.07), 14)
	var sb := card.get_theme_stylebox("panel") as StyleBoxFlat
	sb.border_color = UITheme.ACCENT
	sb.border_width_left = 4
	var v := UITheme.vbox(2)
	card.add_child(v)
	v.add_child(_wrap(str(p.titulo), 22, UITheme.TEXT, UITheme.FONT_SEMIBOLD))
	v.add_child(_wrap(str(p.texto), 19, UITheme.MUTED))
	if str(p.id) == _fresh:
		card.modulate = Color(1, 1, 1, 0)
		card.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).tween_property(card, "modulate", Color.WHITE, 0.35)
	return card


func _blank_card() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(NOTES_W - 16.0, 60)
	c.draw.connect(func() -> void:
		var r := Rect2(Vector2.ONE, c.size - Vector2(2, 2))
		var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for i in 4:
			c.draw_dashed_line(corners[i], corners[(i + 1) % 4], Color(1, 1, 1, 0.2), 1.5, 8.0)
		c.draw_string(UITheme.font(UITheme.FONT_SEMIBOLD), Vector2(0, c.size.y * 0.5 + 7.0), "ainda há o que notar", HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 18, Color(UITheme.MUTED, 0.75)))
	return c


func _wrap(text: String, font_size: int, col: Color, font_path: String = UITheme.FONT_REGULAR) -> Label:
	var l := UITheme.label(text, font_size, col, font_path)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = NOTES_W - 60.0
	return l
