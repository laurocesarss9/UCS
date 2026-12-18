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

	_keys("dialogue_advance", [KEY_SPACE, KEY_ENTER, KEY_E])
	_buttons("dialogue_advance", [JOY_BUTTON_A])
	_mouse("dialogue_advance", MOUSE_BUTTON_LEFT)
	_keys("choice_1", [KEY_1, KEY_KP_1])
	_keys("choice_2", [KEY_2, KEY_KP_2])
	_keys("choice_3", [KEY_3, KEY_KP_3])
	_keys("skip", [KEY_ESCAPE, KEY_SPACE, KEY_ENTER])
	_buttons("skip", [JOY_BUTTON_START, JOY_BUTTON_A])

	_mouse("zoom_in", MOUSE_BUTTON_WHEEL_UP)
	_mouse("zoom_out", MOUSE_BUTTON_WHEEL_DOWN)
	_axis("zoom_in", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_axis("zoom_out", JOY_AXIS_TRIGGER_LEFT, 1.0)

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
	match last_device:
		"gamepad":
			return "X"
		"touch":
			return "TOQUE"
	return "E"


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
