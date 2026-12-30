class_name GarageMenu
extends MenuScreen
## O quadro de chaves da base: os veículos à esquerda, o escolhido girando no prato, a ficha dele e o botão de pegar as
## chaves. Mostra as fichas que recebe (Garage.sheets) e pede "take_keys"; quem põe o veículo na vaga é a garagem.
##
## Passar o foco de uma linha para outra (setas, direcional, clique ou toque) já troca o veículo em exibição; confirmar
## numa linha leva o foco ao botão das chaves.

const WIDTH := 1700.0
const LIST := 430.0
const ROW := 100.0
const CARD := 236.0                      # altura da ficha
## De onde a onde vai cada barra: [vazia, cheia].
const TOP := [60.0, 175.0]               # velocidade máxima (km/h)
const PICKUP := [5.6, 2.2]               # de 0 a 50 km/h (s)
const BRAKE := [13.0, 8.6]               # de 50 km/h até parar (m)

var shown := ""                          # veículo em exibição

var _sheets: Array[Dictionary] = []
var _rows := {}                          # veículo → a linha dele
var _base: Dictionary = {}
var _where: Label
var _rank: Label
var _list: VBoxContainer
var _table: Turntable
var _name: Label
var _model: Label
var _text: Label
var _bars := {}                          # "top", "to_50", "stop_50" → [Label, ColorRect]
var _facts := {}                         # "seats", "prisoner", "lanes", "state" → Label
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
	var head := header("QUADRO DE CHAVES")
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_where = UITheme.label("", 21, UITheme.MUTED)
	head.add_child(_where)
	top.add_child(head)
	_rank = UITheme.label("", 24, UITheme.ACCENT, UITheme.FONT_TITLE)
	_rank.size_flags_vertical = Control.SIZE_SHRINK_END
	top.add_child(_rank)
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
	side.add_child(_card())
	var foot := UITheme.hbox(14)
	side.add_child(foot)
	_note = UITheme.label("", 21, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	foot.add_child(_note)
	_take = UITheme.button("PEGAR AS CHAVES", func() -> void: ui.request("take_keys", {"id": shown, "base": _base}), 290)
	_take.add_theme_stylebox_override("normal", UITheme.box(Color(UITheme.ACCENT, 0.26), 4, 0, Vector2(22, 10)))
	_leave = UITheme.button("VOLTAR", back, 170)
	for b: Button in [_take, _leave]:
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.custom_minimum_size.y = 60.0
		foot.add_child(b)


## A ficha: nome e texto, as três medidas da pista e o que muda no trabalho.
func _card() -> Control:
	var p := UITheme.panel(Vector2(0, CARD), Color(1, 1, 1, 0.05), 22)
	var h := UITheme.hbox(44)
	p.add_child(h)
	var about := UITheme.vbox(4)
	about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(about)
	_name = UITheme.title("", 36)
	_model = UITheme.label("", 20, UITheme.ACCENT, UITheme.FONT_SEMIBOLD)
	_text = UITheme.label("", 20, UITheme.MUTED)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = 300.0
	for l: Label in [_name, _model, _text]:
		about.add_child(l)
	var track := UITheme.vbox(12)
	track.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(track)
	for pair: Array in [["top", "Velocidade"], ["to_50", "Arranque"], ["stop_50", "Freio"]]:
		_bars[pair[0]] = _bar(track, pair[1])
	var facts := GridContainer.new()
	facts.columns = 2
	facts.add_theme_constant_override("h_separation", 18)
	facts.add_theme_constant_override("v_separation", 12)
	facts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(facts)
	for pair: Array in [["seats", "Lugares"], ["prisoner", "Detido"], ["lanes", "Corredor"], ["state", "Estado"]]:
		facts.add_child(UITheme.label(pair[1], 20, UITheme.MUTED))
		var v := UITheme.label("", 20, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
		v.custom_minimum_size.x = 220.0
		facts.add_child(v)
		_facts[pair[0]] = v
	return p


func _bar(into: Control, title: String) -> Array:
	var v := UITheme.vbox(5)
	v.custom_minimum_size.x = 330.0
	into.add_child(v)
	var h := UITheme.hbox(10)
	v.add_child(h)
	var what := UITheme.label(title, 20, UITheme.MUTED)
	what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(what)
	var value := UITheme.label("", 20, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	h.add_child(value)
	var rail := ColorRect.new()
	rail.color = Color(1, 1, 1, 0.12)
	rail.custom_minimum_size.y = 6.0
	v.add_child(rail)
	var fill := ColorRect.new()
	fill.color = UITheme.ACCENT
	fill.anchor_bottom = 1.0
	rail.add_child(fill)
	return [value, fill]


# ------------------------------------------------------------------ o que há no quadro

## As fichas do quadro desta base (Garage.bases). Chame antes de abrir a tela.
func show_board(base: Dictionary, sheets: Array[Dictionary]) -> void:
	_base = base
	_sheets = sheets


func refresh() -> void:
	_where.text = _base.get("nome", "")
	_rank.text = "%s · %d XP" % [GameState.rank_name().to_upper(), GameState.xp]
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_rows.clear()
	shown = ""
	var first := ""
	for s in _sheets:
		_rows[s.id] = _row(s)
		_list.add_child(_rows[s.id])
		if first == "" or s.chosen:
			first = s.id
	if first != "":
		set_first_focus(_rows[first])
		show_vehicle(first)


func _row(s: Dictionary) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(LIST, ROW)
	b.focus_entered.connect(func() -> void:
		if shown != s.id:
			AudioManager.play_ui("hover", -8.0)
			show_vehicle(s.id)
		_mark())
	b.focus_exited.connect(_mark)
	b.pressed.connect(_on_row_pressed)
	var v := UITheme.vbox(0)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 24.0
	v.offset_right = -16.0
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	for l: Label in [UITheme.title(str(s.name).to_upper(), 30), UITheme.label(_status(s), 19)]:
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.clip_text = true
		v.add_child(l)
	return b


static func _status(s: Dictionary) -> String:
	return "A partir de %s" % s.rank if s.rank != "" else str(s.place)


## Confirmar numa linha leva ao botão das chaves; no toque, quem escolhe já toca nele direto.
func _on_row_pressed() -> void:
	if _take.disabled:
		AudioManager.play_ui("erro", -4.0)
	elif InputConfig.last_device != "touch":
		_take.grab_focus()


## Põe um veículo no prato e a ficha dele ao lado.
func show_vehicle(id: String) -> void:
	shown = id
	for s in _sheets:
		if s.id == id:
			_fill(s)
	for b: Button in [_take, _leave]:             # a volta para a lista é sempre na linha do que está no prato
		b.focus_neighbor_top = b.get_path_to(_rows[id])
	_take.focus_neighbor_left = _take.get_path_to(_rows[id])
	for other: String in _rows:
		var row: Button = _rows[other]
		row.focus_neighbor_right = row.get_path_to(_leave if _take.disabled else _take)
	_mark()


func _fill(s: Dictionary) -> void:
	var m := VehicleCatalog.model(s.kind)
	_table.show_model(s.kind, s.color, s.plate)
	_name.text = str(s.name).to_upper()
	_model.text = m.name
	_text.text = s.text
	_measure("top", TOP, m.tested.top, "%d km/h" % m.tested.top)
	_measure("to_50", PICKUP, m.tested.to_50, "0 a 50 em %s s" % _comma(m.tested.to_50))
	_measure("stop_50", BRAKE, m.tested.stop_50, "de 50 a 0 em %s m" % _comma(m.tested.stop_50))
	_facts.seats.text = "%d" % s.seats if s.seats > 1 else "só um"
	_facts.prisoner.text = "vai no banco de trás" if s.prisoner else "não leva"
	_facts.lanes.text = "passa entre os carros" if s.lanes else "não passa"
	_facts.state.text = "em ordem" if s.condition >= Garage.FINE else "%d%%, precisa de oficina" % roundi(s.condition)
	_facts.state.add_theme_color_override("font_color", UITheme.TEXT if s.condition >= Garage.FINE else UITheme.DANGER)
	_take.disabled = s.why_not != ""
	_take.focus_mode = Control.FOCUS_NONE if _take.disabled else Control.FOCUS_ALL
	_note.text = s.why_not if _take.disabled else s.note
	_note.add_theme_color_override("font_color", UITheme.ACCENT if _take.disabled else UITheme.TEXT)


func _measure(key: String, scale_of: Array, value: float, text: String) -> void:
	(_bars[key][0] as Label).text = text
	(_bars[key][1] as ColorRect).anchor_right = clampf(inverse_lerp(scale_of[0], scale_of[1], value), 0.04, 1.0)


static func _comma(v: float) -> String:
	return ("%.1f" % v).replace(".", ",")


## A linha do veículo em exibição fica marcada mesmo com o foco no botão das chaves; a que tem o foco, acesa.
func _mark() -> void:
	for id: String in _rows:
		var b: Button = _rows[id]
		var locked: bool = _sheets.any(func(s: Dictionary) -> bool: return s.id == id and s.rank != "")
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
