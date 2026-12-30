class_name ShowroomMenu
extends MenuScreen
## Base das telas em que se escolhe uma coisa vendo-a no prato: a lista à esquerda, o escolhido girando, a ficha dele e
## dois botões, o que confirma e o de voltar. Quem herda põe as linhas (add_row), monta a ficha (card), enche-a com o que
## está no prato (fill_card) e diz o que pedir quando se confirma (confirm).
##
## Passar o foco de uma linha para outra (setas, direcional, clique ou toque) já troca o que está no prato; confirmar
## numa linha leva o foco ao botão.

const WIDTH := 1700.0
const LIST := 430.0

var shown := ""                          # a linha do que está no prato

var _rows := {}                          # id → a linha dele
var _title: Label
var _where: Label
var _corner: Label
var _list: VBoxContainer
var _table: Turntable
var _note: Label
var _take: Button
var _leave: Button


func _init() -> void:
	super()
	dim_alpha = 0.93


func build() -> void:
	room.y = 940.0
	var col := content_column(WIDTH)
	(col.get_parent() as MarginContainer).add_theme_constant_override("margin_top", 48)
	(col.get_parent() as MarginContainer).add_theme_constant_override("margin_bottom", 40)
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.size_flags_horizontal = Control.SIZE_FILL       # numa tela comprida, quem cresce é o prato
	col.add_theme_constant_override("separation", 18)
	var top := UITheme.hbox(20)
	col.add_child(top)
	var head := header("")
	_title = head.get_child(1)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_where = UITheme.label("", 21, UITheme.MUTED)
	head.add_child(_where)
	top.add_child(head)
	_corner = UITheme.label("", 24, UITheme.ACCENT, UITheme.FONT_TITLE)
	_corner.size_flags_vertical = Control.SIZE_SHRINK_END
	top.add_child(_corner)
	var body := UITheme.hbox(24)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)
	_list = UITheme.vbox(10)
	_list.custom_minimum_size.x = LIST
	body.add_child(_list)
	var side := UITheme.vbox(16)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(side)
	_table = Turntable.new()
	_table.custom_minimum_size.y = 330.0
	_table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(_table)
	side.add_child(card())
	var foot := UITheme.hbox(14)
	side.add_child(foot)
	_note = UITheme.label("", 21, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	foot.add_child(_note)
	_take = UITheme.button("", confirm, 290)
	_take.add_theme_stylebox_override("normal", UITheme.box(Color(UITheme.ACCENT, 0.26), 4, 0, Vector2(22, 10)))
	_leave = UITheme.button("VOLTAR", back, 170)
	for b: Button in [_take, _leave]:
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.custom_minimum_size.y = 60.0
		foot.add_child(b)


## Sobrescrever: a ficha do que está no prato.
func card() -> Control:
	return Control.new()


## Sobrescrever: põe `id` no prato e enche a ficha dele.
func fill_card(_id: String) -> void:
	pass


## Sobrescrever: o botão que confirma foi usado com `shown` no prato.
func confirm() -> void:
	pass


## Sobrescrever: a linha é de uma coisa que Ventura ainda não pode ter?
func is_locked(_id: String) -> bool:
	return false


# ------------------------------------------------------------------ a lista

func clear_rows() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_rows.clear()
	shown = ""


func row_count() -> int:
	return _rows.size()


## Mais uma linha na lista: o nome e a situação, arrumados em `box` (um embaixo do outro ou lado a lado).
func add_row(id: String, height: float, box: BoxContainer, title: Label, status: Label) -> void:
	var b := Button.new()
	b.custom_minimum_size = Vector2(LIST, height)
	b.focus_entered.connect(func() -> void:
		if shown != id:
			AudioManager.play_ui("hover", -8.0)
			show_item(id)
		_mark())
	b.focus_exited.connect(_mark)
	b.pressed.connect(_on_row_pressed)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 24.0
	box.offset_right = -16.0
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(box)
	for l: Label in [title, status]:
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.clip_text = true
		box.add_child(l)
	_rows[id] = b
	_list.add_child(b)


## Confirmar numa linha leva ao botão; no toque, quem escolhe já toca nele direto.
func _on_row_pressed() -> void:
	if _take.disabled:
		AudioManager.play_ui("erro", -4.0)
	elif InputConfig.last_device != "touch":
		_take.grab_focus()


## Põe o que é desta linha no prato e a ficha dele ao lado.
func show_item(id: String) -> void:
	shown = id
	fill_card(id)
	for b: Button in [_take, _leave]:             # a volta para a lista é sempre na linha do que está no prato
		b.focus_neighbor_top = b.get_path_to(_rows[id])
	_take.focus_neighbor_left = _take.get_path_to(_rows[id])
	for other: String in _rows:
		var row: Button = _rows[other]
		row.focus_neighbor_right = row.get_path_to(_leave if _take.disabled else _take)
	_mark()


## O recado ao lado dos botões. Com um motivo para não confirmar (`why_not`), é ele, e o botão se apaga.
func say(why_not: String, note: String) -> void:
	_take.disabled = why_not != ""
	_take.focus_mode = Control.FOCUS_NONE if _take.disabled else Control.FOCUS_ALL
	_note.text = why_not if _take.disabled else note
	_note.add_theme_color_override("font_color", UITheme.ACCENT if _take.disabled else UITheme.TEXT)


## A linha do que está no prato fica marcada mesmo com o foco no botão; a que tem o foco, acesa.
func _mark() -> void:
	for id: String in _rows:
		var b: Button = _rows[id]
		var locked := is_locked(id)
		var on := id == shown
		var sb := UITheme.box(Color(1, 1, 1, 0.13 if on else 0.05), 4, 0, Vector2(18, 10))
		if on:
			sb.border_color = UITheme.ACCENT
			sb.border_width_left = 5
		b.add_theme_stylebox_override("normal", sb)
		var words := b.get_child(0).get_children()
		var lit := b.has_focus()
		(words[0] as Label).add_theme_color_override("font_color", UITheme.BG if lit else (UITheme.MUTED if locked else UITheme.TEXT))
		(words[1] as Label).add_theme_color_override("font_color", UITheme.BG if lit else (UITheme.ACCENT if locked else UITheme.MUTED))
		for l: Label in words:
			l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.0 if lit else 0.55))
