class_name UIRoot
extends CanvasLayer
## Raiz de toda a interface: HUD, diálogo, cinema/fade, carregamento, desempenho, toque e a
## pilha de menus. As telas pedem ações ao jogo por `request(action, data)` (sinal `action`).

signal action(action_name: String, data: Variant)

var root: Control
var hud: HUD
var dialogue_box: DialogueBox
var overlay: CinematicOverlay
var loading: LoadingScreen
var perf: PerfOverlay
var touch: TouchControls
var main_menu: MainMenu
var pause_menu: PauseMenu
var settings: SettingsMenu
var chapters: ChapterSelect
var credits: CreditsScreen
var mission_log: MissionLog
var map_screen: MapScreen
var summary: MissionSummary
var confirm_dialog: ConfirmDialog

var _stack: Array[MenuScreen] = []
var hud_hidden := false
var _hud_on := false


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.name = "Interface"
	root.theme = UITheme.get_theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UITheme.fill(root)
	add_child(root)
	hud = HUD.new()
	hud.name = "HUD"
	hud.process_mode = Node.PROCESS_MODE_PAUSABLE
	hud.visible = false
	root.add_child(hud)
	touch = TouchControls.new()
	touch.name = "Toque"
	touch.process_mode = Node.PROCESS_MODE_PAUSABLE
	root.add_child(touch)
	dialogue_box = DialogueBox.new()
	dialogue_box.name = "Dialogo"
	root.add_child(dialogue_box)
	touch.dialogue_box = dialogue_box
	main_menu = _screen(MainMenu.new(), "MenuPrincipal")
	pause_menu = _screen(PauseMenu.new(), "Pausa")
	settings = _screen(SettingsMenu.new(), "Configuracoes")
	chapters = _screen(ChapterSelect.new(), "Capitulos")
	credits = _screen(CreditsScreen.new(), "Creditos")
	mission_log = _screen(MissionLog.new(), "Caderno")
	map_screen = _screen(MapScreen.new(), "Mapa")
	summary = _screen(MissionSummary.new(), "Resumo")
	confirm_dialog = _screen(ConfirmDialog.new(), "Confirmacao")
	perf = PerfOverlay.new()
	perf.name = "Desempenho"
	root.add_child(perf)
	overlay = CinematicOverlay.new()
	overlay.name = "Cinema"
	root.add_child(overlay)
	loading = LoadingScreen.new()
	loading.name = "Carregando"
	root.add_child(loading)


func _screen(s: MenuScreen, n: String) -> MenuScreen:
	s.name = n
	s.ui = self
	root.add_child(s)
	return s


func request(action_name: String, data: Variant = null) -> void:
	action.emit(action_name, data)


# ------------------------------------------------------------------ pilha de menus
func push(s: MenuScreen) -> void:
	if not _stack.is_empty():
		_stack.back().visible = false
	_stack.append(s)
	s.open()


func pop() -> void:
	if _stack.is_empty():
		return
	var s: MenuScreen = _stack.pop_back()
	s.close()
	if not _stack.is_empty():
		_stack.back().open()
	else:
		request("menus_closed")


func clear_menus() -> void:
	while not _stack.is_empty():
		var s: MenuScreen = _stack.pop_back()
		s.close()


func top() -> MenuScreen:
	return null if _stack.is_empty() else _stack.back()


func has_menu() -> bool:
	return not _stack.is_empty()


func confirm(title: String, text: String, on_yes: Callable) -> void:
	confirm_dialog.setup(title, text, on_yes)
	push(confirm_dialog)


# ------------------------------------------------------------------ HUD
func show_hud(on: bool) -> void:
	_hud_on = on
	hud.visible = on and not hud_hidden
	touch.set_active(on)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_hud"):
		hud_hidden = not hud_hidden
		hud.visible = _hud_on and not hud_hidden
		get_viewport().set_input_as_handled()
