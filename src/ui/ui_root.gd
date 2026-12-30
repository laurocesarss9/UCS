class_name UIRoot
extends CanvasLayer
## Raiz de toda a interface: HUD, diálogo, cinema/fade, carregamento, desempenho, toque e a
## pilha de menus. As telas pedem ações ao jogo por `request(action, data)` (sinal `action`).

signal action(action_name: String, data: Variant)

## Espaço que o HUD pede, sozinho e dividindo a tela com os botões de toque. Com menos que isso (escala da
## interface no alto), ele encolhe até caber.
const HUD_ROOM := Vector2(1600, 900)
const TOUCH_ROOM := Vector2(1920, 940)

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
var benchmark: BenchmarkScreen
var garage: GarageMenu
var look: LookMenu
var confirm_dialog: ConfirmDialog

var _stack: Array[MenuScreen] = []
var hud_hidden := false
var cutout := Vector2.ZERO        # quanto da tela o recorte da câmera toma em cada eixo (0 a 1)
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
	benchmark = _screen(BenchmarkScreen.new(), "TesteDeDesempenho")
	garage = _screen(GarageMenu.new(), "Garagem")
	look = _screen(LookMenu.new(), "Vestiario")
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
	get_viewport().size_changed.connect(place_hud)
	EventBus.settings_changed.connect(place_hud)
	place_hud()


## HUD e botões de toque ficam na parte livre da tela: fora do recorte de câmera e dos cantos arredondados do
## celular. A margem é igual dos dois lados: a mira continua no centro, e virar o aparelho não muda nada.
func place_hud() -> void:
	if OS.has_feature("mobile"):
		_read_cutout()
	var margin := cutout * root.size
	var free := root.size - margin * 2.0
	var need := free / (TOUCH_ROOM if Settings.touch_controls_enabled() else HUD_ROOM)
	var k := clampf(minf(need.x, need.y), 0.3, 1.0)      # o piso é para janela minimizada
	for c: Control in [hud, touch]:
		c.scale = Vector2(k, k)
		c.offset_left = margin.x
		c.offset_top = margin.y
		c.offset_right = margin.x + free.x / k - root.size.x
		c.offset_bottom = margin.y + free.y / k - root.size.y


func _read_cutout() -> void:
	var screen := Vector2(DisplayServer.window_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if screen.x > 0.0 and screen.y > 0.0 and safe.has_area():
		cutout = safe.position.max(screen - safe.end).max(Vector2.ZERO) / screen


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
	_refresh_hud()


func pop() -> void:
	if _stack.is_empty():
		return
	var s: MenuScreen = _stack.pop_back()
	s.close()
	_refresh_hud()
	if not _stack.is_empty():
		_stack.back().open()
	else:
		request("menus_closed")


func clear_menus() -> void:
	while not _stack.is_empty():
		var s: MenuScreen = _stack.pop_back()
		s.close()
	_refresh_hud()


func top() -> MenuScreen:
	return null if _stack.is_empty() else _stack.back()


func has_menu() -> bool:
	return not _stack.is_empty()


## No menu principal ou numa tela aberta a partir dele: não há partida em andamento.
func at_main_menu() -> bool:
	return not _stack.is_empty() and _stack[0] == main_menu


func confirm(title: String, text: String, on_yes: Callable) -> void:
	confirm_dialog.setup(title, text, on_yes)
	push(confirm_dialog)


## O gesto de "voltar" do celular, quando há um menu aberto. Devolve false se não havia o que fechar.
func go_back() -> bool:
	if _stack.is_empty() or _stack.back() == main_menu:
		return false
	_stack.back().back()
	return true


# ------------------------------------------------------------------ HUD
func show_hud(on: bool) -> void:
	_hud_on = on
	_refresh_hud()


## Atrás de um menu, o HUD e os botões de toque só atrapalhariam a leitura.
func _refresh_hud() -> void:
	var on := _hud_on and _stack.is_empty()
	hud.visible = on and not hud_hidden
	touch.set_active(on)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_hud"):
		hud_hidden = not hud_hidden
		_refresh_hud()
		get_viewport().set_input_as_handled()
