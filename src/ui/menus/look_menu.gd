class_name LookMenu
extends ShowroomMenu
## Roupa, cabelo e barba de Ventura, no armário ou na loja: a lista do lugar em que ele está, ele no prato com o que está em
## foco e o botão que confirma. Mostra as fichas que recebe (Wardrobe.sheets) e pede "take_look"; quem cobra, guarda e veste é o Wardrobe.

const ROW := 62.0
const CARD := 122.0                      # altura da ficha
const STATUS := 128.0                    # largura do preço, ou da situação, no fim da linha

var _place: Dictionary = {}
var _sheets := {}                        # linha → ficha
var _name: Label
var _text: Label


func card() -> Control:
	var p := UITheme.panel(Vector2(0, CARD), Color(1, 1, 1, 0.05), 20)
	var v := UITheme.vbox(2)
	p.add_child(v)
	_name = UITheme.title("", 32)
	_text = UITheme.label("", 20, UITheme.MUTED)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for l: Label in [_name, _text]:
		v.add_child(l)
	return p


## O lugar e o que há nele. Chame antes de abrir a tela.
func show_place(place: Dictionary, sheets: Array[Dictionary]) -> void:
	_place = place
	_sheets.clear()
	for s in sheets:
		_sheets["%s/%s" % [s.kind, s.id]] = s


func refresh() -> void:
	_title.text = str(_place.title).to_upper()
	_where.text = _place.where
	_corner.text = "%s NA CARTEIRA" % Util.money(GameState.money)
	clear_rows()
	var first := ""
	for id: String in _sheets:
		var s: Dictionary = _sheets[id]
		var status := UITheme.label(s.status, 20, UITheme.MUTED, UITheme.FONT_SEMIBOLD)
		status.custom_minimum_size.x = STATUS
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var title := UITheme.label(s.name, 23, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_row(id, ROW, UITheme.hbox(12), title, status)
		if first == "" or s.chosen:
			first = id
	if _place.get("hint", "") != "":
		var hint := UITheme.label(_place.hint, 18, UITheme.MUTED)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.custom_minimum_size.x = LIST
		_list.add_child(hint)
	set_first_focus(_rows[first])
	show_item(first)
	for id: String in _sheets:                    # as outras já ficam prontas para quando chegar a vez delas
		HumanoidMesh.request(_sheets[id].look)


func fill_card(id: String) -> void:
	var s: Dictionary = _sheets[id]
	_table.show_person(s.look, s.close)
	_name.text = str(s.name).to_upper()
	_text.text = s.text
	_take.text = s.verb
	say(s.why_not, s.note)


func confirm() -> void:
	var s: Dictionary = _sheets[shown]
	ui.request("take_look", {"kind": s.kind, "id": s.id, "place": _place})
