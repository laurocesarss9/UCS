class_name ConfirmDialog
extends MenuScreen
## Caixa de confirmação modal (Sim / Cancelar).

var _title: Label
var _text: Label
var _yes: Button
var _on_yes: Callable


func build() -> void:
	var p := UITheme.panel(Vector2(640, 0), UITheme.PANEL_SOLID, 30)
	UITheme.anchor(p, Control.PRESET_CENTER)
	add_child(p)
	var v := UITheme.vbox(14)
	p.add_child(v)
	v.add_child(UITheme.accent_bar(56, 4))
	_title = UITheme.title("", 38)
	v.add_child(_title)
	_text = UITheme.label("", 21, UITheme.MUTED)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = 580
	v.add_child(_text)
	var h := UITheme.hbox(12)
	_yes = UITheme.button("CONFIRMAR", _confirm, 250)
	h.add_child(_yes)
	h.add_child(UITheme.button("CANCELAR", func() -> void: ui.pop(), 250))
	v.add_child(h)
	set_first_focus(_yes)


func _confirm() -> void:
	ui.pop()
	if _on_yes.is_valid():
		_on_yes.call()


func setup(title: String, text: String, on_yes: Callable) -> void:
	_title.text = title
	_text.text = text
	_on_yes = on_yes
