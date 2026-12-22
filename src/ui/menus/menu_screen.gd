class_name MenuScreen
extends Control
## Base das telas de menu: fundo escurecido opcional, foco inicial para teclado/controle,
## "voltar" com Esc/B (ui_cancel) e acesso ao UIRoot para navegação e ações do jogo.

signal closed()

var ui: UIRoot
var dim := true
var dim_alpha := 0.62
## Espaço mínimo que a tela pede, em unidades da interface, além do que o conteúdo já ocupa.
var room := Vector2.ZERO
var _column: MarginContainer
var _first_focus: Control


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _ready() -> void:
	UITheme.fill(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if dim:
		var bg := ColorRect.new()
		bg.color = Color(UITheme.BG, dim_alpha)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UITheme.fill(bg)
		add_child(bg)
	build()
	get_viewport().size_changed.connect(_fit)
	_fit()


## Quando falta espaço (escala da interface no alto, janela estreita, resumo comprido), a tela encolhe só o
## bastante para caber inteira.
func _fit() -> void:
	var space := get_parent_area_size()
	var need := room.max(_column.get_combined_minimum_size() if _column != null else Vector2.ZERO).max(Vector2.ONE)
	var k := clampf(minf(space.x / need.x, space.y / need.y), 0.3, 1.0)
	scale = Vector2(k, k)
	offset_right = space.x / k - space.x
	offset_bottom = space.y / k - space.y


## Sobrescrever: monta os widgets da tela.
func build() -> void:
	pass


## Sobrescrever: chamado sempre que a tela é exibida (atualiza dados).
func refresh() -> void:
	pass


func open() -> void:
	visible = true
	refresh()
	if _first_focus != null and _first_focus.is_visible_in_tree():
		_first_focus.grab_focus.call_deferred()


func close() -> void:
	visible = false
	closed.emit()


## Sobrescrever para impedir/alterar o "voltar".
func back() -> void:
	if ui != null:
		ui.pop()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		back()
		get_viewport().set_input_as_handled()


func set_first_focus(c: Control) -> void:
	_first_focus = c


## Cabeçalho padrão: barra de destaque + título + subtítulo opcional.
func header(text: String, sub: String = "") -> VBoxContainer:
	var v := UITheme.vbox(2)
	v.add_child(UITheme.accent_bar(72, 5))
	v.add_child(UITheme.title(text, 56))
	if sub != "":
		v.add_child(UITheme.label(sub, 21, UITheme.MUTED))
	return v


## Coluna central com margens, usada pela maioria das telas.
func content_column(width: float = 1100.0) -> VBoxContainer:
	var margin := MarginContainer.new()
	UITheme.fill(margin)
	margin.add_theme_constant_override("margin_left", 110)
	margin.add_theme_constant_override("margin_right", 110)
	margin.add_theme_constant_override("margin_top", 80)
	margin.add_theme_constant_override("margin_bottom", 70)
	add_child(margin)
	_column = margin
	margin.minimum_size_changed.connect(_fit)
	var v := UITheme.vbox(22)
	v.custom_minimum_size.x = width
	v.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	margin.add_child(v)
	return v
