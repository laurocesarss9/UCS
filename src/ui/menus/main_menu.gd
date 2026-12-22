class_name MainMenu
extends MenuScreen
## Menu principal sobre a cidade viva (a câmera passeia pelo Rio ao fundo).

var _continue: Button
var _save_info: Label
var _buttons: VBoxContainer


func _init() -> void:
	super()
	dim = false


func build() -> void:
	var shade := TextureRect.new()
	shade.texture = _gradient()
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UITheme.fill(shade)
	add_child(shade)
	var col := UITheme.vbox(34)
	UITheme.anchor(col, Control.PRESET_CENTER_LEFT, Vector2(120, -10))
	add_child(col)
	col.add_child(UITheme.logo(1.0))
	_buttons = UITheme.vbox(8)
	col.add_child(_buttons)
	_continue = UITheme.button("CONTINUAR", func() -> void: ui.request("continue"), 420)
	_buttons.add_child(_continue)
	_save_info = UITheme.label("", 18, UITheme.MUTED)
	_buttons.add_child(_save_info)
	_buttons.add_child(UITheme.button("NOVO JOGO", _new_game, 420))
	_buttons.add_child(UITheme.button("PLANTÃO LIVRE", func() -> void: ui.request("free_shift"), 420))
	_buttons.add_child(UITheme.button("CAPÍTULOS", func() -> void: ui.push(ui.chapters), 420))
	_buttons.add_child(UITheme.button("CONFIGURAÇÕES", func() -> void: ui.push(ui.settings), 420))
	_buttons.add_child(UITheme.button("CRÉDITOS", func() -> void: ui.push(ui.credits), 420))
	if not OS.has_feature("web") and not OS.has_feature("mobile"):
		_buttons.add_child(UITheme.button("SAIR", func() -> void: ui.request("quit_game"), 420))
	var foot := UITheme.label("v%s · Obra de ficção: personagens, empresas e fatos são inventados." %
		str(ProjectSettings.get_setting("application/config/version", "0.1")), 16, UITheme.MUTED)
	UITheme.anchor(foot, Control.PRESET_BOTTOM_LEFT, Vector2(120, -40))
	add_child(foot)


func refresh() -> void:
	var has := SaveSystem.has_save()
	_continue.visible = has
	_save_info.visible = has
	_save_info.text = SaveSystem.save_summary() if has else ""
	set_first_focus(_continue if has else _buttons.get_child(2))


func _new_game() -> void:
	if SaveSystem.has_save():
		ui.confirm("Começar um novo jogo?", "O progresso salvo será substituído quando o jogo salvar de novo.",
			func() -> void: ui.request("new_game"))
	else:
		ui.request("new_game")


func back() -> void:
	pass


static func _gradient() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(UITheme.BG, 0.92))
	g.set_color(1, Color(UITheme.BG, 0.0))
	g.add_point(0.45, Color(UITheme.BG, 0.55))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_from = Vector2(0, 0)
	t.fill_to = Vector2(1, 0)
	t.width = 256
	t.height = 4
	return t
