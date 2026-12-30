class_name GarageMenu
extends ShowroomMenu
## O quadro de chaves da base: os veículos à esquerda, o escolhido girando no prato, a ficha dele e o botão de pegar as
## chaves. Mostra as fichas que recebe (Garage.sheets) e pede "take_keys"; quem põe o veículo na vaga é a garagem.

const ROW := 100.0
const CARD := 236.0                      # altura da ficha
## De onde a onde vai cada barra: [vazia, cheia].
const TOP := [60.0, 175.0]               # velocidade máxima (km/h)
const PICKUP := [5.6, 2.2]               # de 0 a 50 km/h (s)
const BRAKE := [13.0, 8.6]               # de 50 km/h até parar (m)

var _sheets: Array[Dictionary] = []
var _base: Dictionary = {}
var _name: Label
var _model: Label
var _text: Label
var _bars := {}                          # "top", "to_50", "stop_50" → [Label, ColorRect]
var _facts := {}                         # "seats", "prisoner", "lanes", "state" → Label


func build() -> void:
	super()
	_title.text = "QUADRO DE CHAVES"
	_take.text = "PEGAR AS CHAVES"


## A ficha: nome e texto, as três medidas da pista e o que muda no trabalho.
func card() -> Control:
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
	_corner.text = "%s · %d XP" % [GameState.rank_name().to_upper(), GameState.xp]
	clear_rows()
	var first := ""
	for s in _sheets:
		var box := UITheme.vbox(0)
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		add_row(s.id, ROW, box, UITheme.title(str(s.name).to_upper(), 30), UITheme.label(_status(s), 19))
		if first == "" or s.chosen:
			first = s.id
	if first != "":
		set_first_focus(_rows[first])
		show_item(first)


func confirm() -> void:
	ui.request("take_keys", {"id": shown, "base": _base})


func is_locked(id: String) -> bool:
	return _sheets.any(func(s: Dictionary) -> bool: return s.id == id and s.rank != "")


static func _status(s: Dictionary) -> String:
	return "A partir de %s" % s.rank if s.rank != "" else str(s.place)


func fill_card(id: String) -> void:
	var s: Dictionary = _sheets.filter(func(it: Dictionary) -> bool: return it.id == id)[0]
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
	say(s.why_not, s.note)


func _measure(key: String, scale_of: Array, value: float, text: String) -> void:
	(_bars[key][0] as Label).text = text
	(_bars[key][1] as ColorRect).anchor_right = clampf(inverse_lerp(scale_of[0], scale_of[1], value), 0.04, 1.0)


static func _comma(v: float) -> String:
	return ("%.1f" % v).replace(".", ",")
