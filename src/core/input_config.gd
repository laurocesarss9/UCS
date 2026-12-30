extends Node
## Registra as ações de entrada em tempo de execução (teclado/mouse e controle).
## O toque emite estas mesmas ações (ver src/ui/touch_controls.gd).

const DEADZONE := 0.22

var last_device := "keyboard"   # keyboard | gamepad | touch


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	register_actions()


func register_actions() -> void:
	_keys("move_forward", [KEY_W, KEY_UP])
	_axis("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_keys("move_back", [KEY_S, KEY_DOWN])
	_axis("move_back", JOY_AXIS_LEFT_Y, 1.0)
	_keys("move_left", [KEY_A, KEY_LEFT])
	_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_keys("move_right", [KEY_D, KEY_RIGHT])
	_axis("move_right", JOY_AXIS_LEFT_X, 1.0)

	_axis("look_left", JOY_AXIS_RIGHT_X, -1.0)
	_axis("look_right", JOY_AXIS_RIGHT_X, 1.0)
	_axis("look_up", JOY_AXIS_RIGHT_Y, -1.0)
	_axis("look_down", JOY_AXIS_RIGHT_Y, 1.0)

	_keys("sprint", [KEY_SHIFT])
	_buttons("sprint", [JOY_BUTTON_LEFT_STICK, JOY_BUTTON_LEFT_SHOULDER])
	_keys("walk", [KEY_ALT])
	_keys("crouch", [KEY_C, KEY_CTRL])
	_buttons("crouch", [JOY_BUTTON_B])
	_keys("jump", [KEY_SPACE])
	_buttons("jump", [JOY_BUTTON_A])
	_keys("interact", [KEY_E, KEY_F])
	_buttons("interact", [JOY_BUTTON_X])

	_keys("pause", [KEY_ESCAPE, KEY_P])
	_buttons("pause", [JOY_BUTTON_START])
	_keys("map", [KEY_M])
	_buttons("map", [JOY_BUTTON_BACK])
	_keys("mission_log", [KEY_J, KEY_TAB])
	_buttons("mission_log", [JOY_BUTTON_Y])
	_keys("tab_prev", [KEY_PAGEUP])
	_buttons("tab_prev", [JOY_BUTTON_LEFT_SHOULDER])
	_keys("tab_next", [KEY_PAGEDOWN])
	_buttons("tab_next", [JOY_BUTTON_RIGHT_SHOULDER])

	_keys("dialogue_advance", [KEY_SPACE, KEY_ENTER, KEY_E])
	_buttons("dialogue_advance", [JOY_BUTTON_A])
	_mouse("dialogue_advance", MOUSE_BUTTON_LEFT)
	_keys("choice_1", [KEY_1, KEY_KP_1])
	_keys("choice_2", [KEY_2, KEY_KP_2])
	_keys("choice_3", [KEY_3, KEY_KP_3])
	_keys("choice_4", [KEY_4, KEY_KP_4])
	_keys("choice_5", [KEY_5, KEY_KP_5])
	_keys("skip", [KEY_ESCAPE, KEY_SPACE, KEY_ENTER])
	_buttons("skip", [JOY_BUTTON_START, JOY_BUTTON_A])

	_mouse("zoom_in", MOUSE_BUTTON_WHEEL_UP)
	_mouse("zoom_out", MOUSE_BUTTON_WHEEL_DOWN)
	_buttons("zoom_cycle", [JOY_BUTTON_RIGHT_STICK])
	_keys("map_zoom_in", [KEY_EQUAL, KEY_KP_ADD])
	_axis("map_zoom_in", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_keys("map_zoom_out", [KEY_MINUS, KEY_KP_SUBTRACT])
	_axis("map_zoom_out", JOY_AXIS_TRIGGER_LEFT, 1.0)

	# Trabalho policial: "order" é um verbo só, conforme a situação (pedir para parar, mandar parar
	# quem corre, mandar largar a arma); "aim" observa de perto (e, armado, mira).
	_keys("order", [KEY_Q])
	_buttons("order", [JOY_BUTTON_RIGHT_SHOULDER])
	_mouse("aim", MOUSE_BUTTON_RIGHT)
	_axis("aim", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_keys("radio", [KEY_T])
	_buttons("radio", [JOY_BUTTON_DPAD_UP])

	# Equipamento: sacar/guardar, trocar (Arara 9 ↔ Enguia), disparar, recarregar e kit
	_keys("weapon_toggle", [KEY_X])
	_buttons("weapon_toggle", [JOY_BUTTON_DPAD_DOWN])
	_keys("weapon_swap", [KEY_Z])
	_buttons("weapon_swap", [JOY_BUTTON_DPAD_RIGHT])
	_mouse("fire", MOUSE_BUTTON_LEFT)
	_axis("fire", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_keys("reload", [KEY_R])
	_buttons("reload", [JOY_BUTTON_X])      # o mesmo botão de interagir: só vale sem nada por perto
	_keys("heal", [KEY_H])
	_buttons("heal", [JOY_BUTTON_DPAD_LEFT])

	# Ao volante. As direções são as de andar (move_left/move_right); descer é "interact".
	_keys("drive_accel", [KEY_W, KEY_UP])
	_axis("drive_accel", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_keys("drive_brake", [KEY_S, KEY_DOWN])
	_axis("drive_brake", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_keys("drive_handbrake", [KEY_SPACE])
	_buttons("drive_handbrake", [JOY_BUTTON_A])
	_keys("drive_siren", [KEY_G])
	_buttons("drive_siren", [JOY_BUTTON_DPAD_LEFT])
	_keys("drive_horn", [KEY_H])
	_buttons("drive_horn", [JOY_BUTTON_LEFT_STICK])
	_keys("drive_look_back", [KEY_C])
	_buttons("drive_look_back", [JOY_BUTTON_RIGHT_STICK])
	_keys("drive_camera", [KEY_V])
	_buttons("drive_camera", [JOY_BUTTON_DPAD_RIGHT])
	_keys("drive_order", [KEY_Q])           # mandar um carro encostar: o mesmo botão da ordem a pé
	_buttons("drive_order", [JOY_BUTTON_RIGHT_SHOULDER])
	_keys("drive_lights", [KEY_L])
	_buttons("drive_lights", [JOY_BUTTON_DPAD_DOWN])

	# Nos menus, as direções do controle já vêm da engine. Confirmar e voltar, não: sem isto, nenhum botão fazia nada.
	_buttons("ui_accept", [JOY_BUTTON_A])
	_buttons("ui_cancel", [JOY_BUTTON_B])

	_keys("toggle_perf", [KEY_F3])
	_keys("toggle_hud", [KEY_F1])


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.4):
		last_device = "gamepad"
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		last_device = "touch"
	elif event is InputEventKey or event is InputEventMouseButton:
		# cliques emulados a partir do toque (emulate_mouse_from_touch) não mudam o dispositivo
		if event.device != InputEvent.DEVICE_ID_EMULATION:
			last_device = "keyboard"


## Texto do botão de interação conforme o dispositivo em uso.
func interact_glyph() -> String:
	return glyph("interact")


const GLYPHS := {
	"interact": ["E", "X", "TOQUE"], "order": ["Q", "RB", "ABORDAR"], "aim": ["Botão direito", "LT", "OLHAR"],
	"radio": ["T", "↑", "RÁDIO"], "map": ["M", "BACK", "MAPA"], "mission_log": ["J", "Y", "CADERNO"],
	"weapon_toggle": ["X", "↓", "ARMA"], "weapon_swap": ["Z", "→", "TROCAR"], "fire": ["Clique", "RT", "FOGO"],
	"reload": ["R", "X", "RECARGA"], "heal": ["H", "←", "KIT"], "crouch": ["C", "B", "AGACHAR"],
	"drive_accel": ["W", "RT", "ACELERA"], "drive_brake": ["S", "LT", "FREIO"], "drive_handbrake": ["Espaço", "A", "FREIO DE MÃO"],
	"drive_siren": ["G", "←", "SIRENE"], "drive_horn": ["H", "L3", "BUZINA"], "drive_look_back": ["C", "R3", "ATRÁS"],
	"drive_camera": ["V", "→", "CÂMERA"], "drive_lights": ["L", "↓", "FAROL"],
	"drive_order": ["Q", "RB", "ENCOSTAR"],
}


## Texto do botão de uma ação: [teclado, controle, toque].
func glyph(action: String) -> String:
	var g: Array = GLYPHS.get(action, ["?", "?", "?"])
	return g[1] if last_device == "gamepad" else (g[2] if last_device == "touch" else g[0])


func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, DEADZONE)


func _keys(action: String, keys: Array) -> void:
	_ensure(action)
	for k: int in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k as Key
		InputMap.action_add_event(action, ev)


func _buttons(action: String, buttons: Array) -> void:
	_ensure(action)
	for b: int in buttons:
		var ev := InputEventJoypadButton.new()
		ev.button_index = b as JoyButton
		InputMap.action_add_event(action, ev)


func _axis(action: String, axis: int, value: float) -> void:
	_ensure(action)
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis as JoyAxis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)


func _mouse(action: String, button: int) -> void:
	_ensure(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button as MouseButton
	InputMap.action_add_event(action, ev)
