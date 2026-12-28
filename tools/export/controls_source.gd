class_name ControlsSource
extends RefCounted
## Os comandos do jogo para as outras engines: as ações, com as teclas e os botões de cada uma (InputConfig), e o desenho da tela
## de toque (TouchControls). Os nomes são neutros: cada engine os troca pelos dela na entrada.

## Quando cada ação vale. Fora daqui, vale sempre, menos as que começam por `drive_`, que são do volante. A mesma tecla pode servir
## a duas ações se elas não valem ao mesmo tempo.
const MODES := {
	"a_pe": ["sprint", "walk", "crouch", "jump", "order", "aim", "weapon_toggle", "weapon_swap", "fire", "reload", "heal", "zoom_in", "zoom_out",
		"zoom_cycle"],
	"conversa": ["dialogue_advance", "choice_1", "choice_2", "choice_3", "choice_4", "choice_5", "skip"],
	"menu": ["tab_prev", "tab_next", "map_zoom_in", "map_zoom_out"],
}
const BUTTONS := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_BACK: "BACK", JOY_BUTTON_START: "START",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "DPAD_UP", JOY_BUTTON_DPAD_DOWN: "DPAD_DOWN", JOY_BUTTON_DPAD_LEFT: "DPAD_LEFT", JOY_BUTTON_DPAD_RIGHT: "DPAD_RIGHT",
}
const AXES := {
	JOY_AXIS_LEFT_X: "LX", JOY_AXIS_LEFT_Y: "LY", JOY_AXIS_RIGHT_X: "RX", JOY_AXIS_RIGHT_Y: "RY", JOY_AXIS_TRIGGER_LEFT: "LT", JOY_AXIS_TRIGGER_RIGHT: "RT",
}
const MOUSE := {MOUSE_BUTTON_LEFT: "LEFT", MOUSE_BUTTON_RIGHT: "RIGHT", MOUSE_BUTTON_WHEEL_UP: "WHEEL_UP", MOUSE_BUTTON_WHEEL_DOWN: "WHEEL_DOWN"}
## O que vale um toque em qualquer ponto da tela durante conversa e cinemática, quando os botões somem (TouchControls._input).
const ANYWHERE: Array[String] = ["dialogue_advance", "skip"]


static func all(parent: Node) -> Dictionary:
	var actions: Array = []
	for action: StringName in InputMap.get_actions():
		if not action.begins_with("ui_"):                # estas são do próprio Godot
			actions.append({"id": str(action), "modo": mode_of(action), "entradas": InputMap.action_get_events(action).map(input_name)})
	return {"acoes": actions, "toque": _touch(parent)}


static func mode_of(action: String) -> String:
	if action.begins_with("drive_"):
		return "volante"
	for mode: String in MODES:
		if action in (MODES[mode] as Array):
			return mode
	return ""


## `tecla:W`, `mouse:LEFT`, `controle:A` e `controle:LY-`, o eixo e o lado dele; no controle, para baixo é mais. "?" é entrada que
## ninguém previu, e o teste da esteira recusa.
static func input_name(event: InputEvent) -> String:
	if event is InputEventKey:
		return "tecla:" + OS.get_keycode_string((event as InputEventKey).physical_keycode)
	if event is InputEventMouseButton:
		return "mouse:" + str(MOUSE.get((event as InputEventMouseButton).button_index, "?"))
	if event is InputEventJoypadButton:
		return "controle:" + str(BUTTONS.get((event as InputEventJoypadButton).button_index, "?"))
	if event is InputEventJoypadMotion:
		var e := event as InputEventJoypadMotion
		var trigger := e.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]
		return "controle:" + str(AXES.get(e.axis, "?")) + ("" if trigger else "-" if e.axis_value < 0.0 else "+")
	return "?"


static func _touch(parent: Node) -> Dictionary:
	var t := TouchControls.new()
	parent.add_child(t)
	var out := {
		"tela": [ProjectSettings.get_setting("display/window/size/viewport_width"), ProjectSettings.get_setting("display/window/size/viewport_height")],
		"direcional": {"centro": [TouchControls.STICK_IDLE.x, TouchControls.STICK_IDLE.y], "raio": TouchControls.STICK_RADIUS,
			"manete": TouchControls.KNOB_RADIUS, "lado": TouchControls.STICK_SIDE},
		"ligam": TouchControls.TOGGLES, "qualquer_lugar": ANYWHERE, "botoes": t.layout(),
	}
	t.queue_free()
	return out
