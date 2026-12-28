class_name TouchControls
extends Control
## Controles de toque (Android/iOS e telas sensíveis ao toque): joystick virtual à esquerda,
## área de câmera à direita e botões de ação. Injeta as mesmas ações do InputMap usadas por
## teclado e controle, então o resto do jogo não distingue a origem do comando. Cada botão pertence a um modo
## (a pé, ao volante) ou aos dois; `set_mode` troca o conjunto.

const STICK_RADIUS := 110.0
const KNOB_RADIUS := 44.0
const STICK_IDLE := Vector2(200, -220)       # onde ele espera, a partir do canto de baixo à esquerda
const STICK_SIDE := 0.4       # parte da largura da tela em que ele nasce sob o dedo; o resto é da câmera
const CLUSTER := 480.0        # altura do conjunto de botões da direita, a partir de baixo
const TOGGLES: Array[String] = ["sprint", "aim"]       # um toque liga, outro desliga

var camera_rig: CameraRig
var interactor: Interactor
var dialogue_box: DialogueBox

var _stick_center := Vector2.ZERO
var _stick_vec := Vector2.ZERO
var _stick_index := -1
var _look_index := -1
var _look_last := Vector2.ZERO
var _stick_base: Control
var _buttons: Dictionary = {}
var _on: Dictionary = {}          # botões de TOGGLES ligados
var _cinematic := false
var _mode := "a_pe"
var active := false


func _ready() -> void:
	UITheme.fill(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stick_base = Control.new()
	_stick_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UITheme.fill(_stick_base)
	_stick_base.draw.connect(_draw_stick)
	add_child(_stick_base)
	_add_button("interact", "AGIR", Vector2(-170, -250), 62.0, UITheme.ACCENT, false, "")
	_add_button("jump", "PULAR", Vector2(-300, -150), 52.0, UITheme.TEXT)
	_add_button("crouch", "AGACHAR", Vector2(-150, -110), 52.0, UITheme.TEXT)
	_add_button("sprint", "CORRER", Vector2(-310, -300), 52.0, UITheme.TEAL)
	_add_button("order", "ABORDAR", Vector2(-82, -345), 50.0, UITheme.ACCENT)
	_add_button("aim", "OLHAR", Vector2(-190, -400), 44.0, UITheme.TEXT)
	# em coluna, ao lado do minimapa
	_add_button("pause", "II", Vector2(-354, 74), 40.0, UITheme.TEXT, true, "")
	_add_button("map", "MAPA", Vector2(-354, 166), 40.0, UITheme.TEXT, true, "")
	_add_button("mission_log", "CADERNO", Vector2(-354, 258), 40.0, UITheme.TEXT, true, "")
	_add_button("radio", "RÁDIO", Vector2(-354, 350), 40.0, UITheme.ACCENT, true, "")
	_add_button("weapon_toggle", "ARMA", Vector2(-320, -430), 40.0, UITheme.TEXT)
	_add_button("fire", "FOGO", Vector2(-300, -150), 60.0, UITheme.DANGER)
	_add_button("reload", "RECARGA", Vector2(-440, -110), 42.0, UITheme.TEXT)
	_add_button("weapon_swap", "TROCAR", Vector2(-450, -230), 42.0, UITheme.TEXT)
	_add_button("heal", "KIT", Vector2(-440, -340), 40.0, UITheme.TEAL)
	for a: String in ["fire", "reload", "weapon_swap", "heal"]:
		set_shown(a, false)        # aparecem quando servem para alguma coisa
	# ao volante: pedais no canto, o resto em volta ("interact", para descer, fica onde está)
	_add_button("drive_accel", "ACELERAR", Vector2(-116, -110), 74.0, UITheme.POSITIVE, false, "volante")
	_add_button("drive_brake", "FREIO", Vector2(-292, -106), 62.0, UITheme.DANGER, false, "volante")
	_add_button("drive_handbrake", "FREIO DE\nMÃO", Vector2(-424, -90), 46.0, UITheme.TEXT, false, "volante")
	_add_button("drive_siren", "SIRENE", Vector2(-318, -238), 46.0, UITheme.TEAL, false, "volante")
	_add_button("drive_horn", "BUZINA", Vector2(-78, -372), 44.0, UITheme.TEXT, false, "volante")
	_add_button("drive_camera", "CÂMERA", Vector2(-196, -392), 44.0, UITheme.TEXT, false, "volante")
	_add_button("drive_order", "ENCOSTAR", Vector2(-314, -358), 50.0, UITheme.ACCENT, false, "volante")
	set_shown("drive_order", false)
	_refresh_buttons()
	EventBus.settings_changed.connect(_update_visibility)
	EventBus.letterbox_requested.connect(_on_letterbox)
	_update_visibility()


## Em cinemáticas/conversas os botões somem; tocar avança a fala e segurar pula a cinemática.
func _on_letterbox(on: bool) -> void:
	_cinematic = on
	modulate.a = 0.0 if on else 1.0
	if on:
		_release_all()
	else:
		Input.action_release("skip")


## Liga/desliga os controles conforme o estado do jogo (só aparecem durante a partida).
func set_active(on: bool) -> void:
	active = on
	if not on:
		_release_all()
	_update_visibility()


func _update_visibility() -> void:
	visible = active and Settings.touch_controls_enabled()


func _release_all() -> void:
	_stick_index = -1
	_look_index = -1
	_stick_vec = Vector2.ZERO
	_apply_stick()
	for action: String in _buttons:
		var b: Dictionary = _buttons[action]
		b["down"] = false
		b["index"] = -1
		if action != "interact":
			Input.action_release(action)
	_on.clear()


## Botões na tela agora: {ação: {center, radius, text}}, em coordenadas da tela.
func shown_buttons() -> Dictionary:
	var out := {}
	for action: String in _buttons:
		var b: Dictionary = _buttons[action]
		if (b["node"] as Control).visible:
			var to := get_global_transform_with_canvas()
			out[action] = {"center": to * _center(b), "radius": float(b["radius"]) * to.get_scale().x, "text": str(b["text"])}
	return out


func _center(b: Dictionary) -> Vector2:
	return (b["node"] as Control).position + Vector2.ONE * float(b["radius"])


## O desenho dos botões, para as outras engines nascerem com a mesma tela (tools/export/controls_source.gd). `pos` é o centro, a
## partir do canto da direita, em cima ou embaixo.
func layout() -> Array:
	return _buttons.keys().map(func(action: String) -> Dictionary:
		var b: Dictionary = _buttons[action]
		return {"acao": action, "texto": b.text, "canto": "cima" if b.top else "baixo", "pos": [b.offset.x, b.offset.y], "raio": b.radius,
			"cor": (b.color as Color).to_html(false), "modo": b.mode, "escondido": not b.wanted})


## Troca o rótulo de um botão (o de ordem muda com a situação).
func set_label(action: String, text: String) -> void:
	var b: Dictionary = _buttons[action]
	if b.text != text:
		b.text = text
		(b.node as Control).queue_redraw()


## Mostra ou esconde um botão (os da arma só aparecem com ela na mão).
func set_shown(action: String, on: bool) -> void:
	var b: Dictionary = _buttons[action]
	if bool(b.wanted) != on:
		b.wanted = on
		_refresh(action)


## "a_pe" ou "volante": qual conjunto de botões está na tela.
func set_mode(mode: String) -> void:
	if mode != _mode:
		_mode = mode
		_refresh_buttons()


func _refresh_buttons() -> void:
	for action: String in _buttons:
		_refresh(action)


func _refresh(action: String) -> void:
	var b: Dictionary = _buttons[action]
	var n: Control = b["node"]
	var on: bool = b.wanted and (b.mode == "" or b.mode == _mode)
	if n.visible == on:
		return
	n.visible = on
	if not on and (bool(b["down"]) or _on.has(action)):
		b["down"] = false
		b["index"] = -1
		_on.erase(action)
		Input.action_release(action)


func _add_button(action: String, text: String, offset: Vector2, radius: float, col: Color, top: bool = false,
		mode: String = "a_pe") -> void:
	var b := Control.new()
	b.custom_minimum_size = Vector2(radius * 2.0, radius * 2.0)
	b.size = b.custom_minimum_size
	UITheme.anchor(b, Control.PRESET_TOP_RIGHT if top else Control.PRESET_BOTTOM_RIGHT,
		Vector2(offset.x + radius, offset.y - radius if top else offset.y + radius))
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f := UITheme.font(UITheme.FONT_TITLE)
	b.draw.connect(func() -> void:
		var pressed: bool = _buttons[action].get("down", false) or _on.has(action)
		b.draw_circle(Vector2(radius, radius), radius, Color(0, 0, 0, 0.42 if not pressed else 0.65))
		b.draw_arc(Vector2(radius, radius), radius - 2.0, 0, TAU, 40, Color(col, 0.85), 3.0, true)
		# uma linha no meio, ou o nome em cima e um número embaixo (munição, curativos)
		var lines := (_buttons[action].text as String).split("\n")
		var fs := label_size(radius, lines.size())
		for i in lines.size():
			var w := f.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var y := radius + fs * 0.35 + (i - (lines.size() - 1) * 0.5) * fs * 1.15
			b.draw_string(f, Vector2(radius - w * 0.5, y), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col))
	_buttons[action] = {"node": b, "radius": radius, "down": false, "index": -1, "text": text, "mode": mode, "wanted": true,
		"offset": offset, "top": top, "color": col}
	add_child(b)


static func label_size(radius: float, lines: int) -> int:
	return int(radius * (0.42 if lines == 1 else 0.38))


func _input(event: InputEvent) -> void:
	if not visible or get_tree().paused:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if _cinematic and not DialogueManager.is_active():
			if t.pressed:
				Input.action_press("skip")
			else:
				Input.action_release("skip")
			return
		if t.pressed:
			var at := _local(t.position)
			if not _cinematic and _press_button(at, t.index):
				get_viewport().set_input_as_handled()
				return
			if DialogueManager.is_active():
				return   # o toque vira clique (emulação de mouse) e avança a fala pela DialogueBox
			if at.x < size.x * STICK_SIDE and _stick_index == -1:
				_stick_index = t.index
				_stick_center = at
				_stick_vec = Vector2.ZERO
			elif _look_index == -1:
				_look_index = t.index
				_look_last = t.position
		else:
			_release_button(t.index)
			if t.index == _stick_index:
				_stick_index = -1
				_stick_vec = Vector2.ZERO
				_apply_stick()
			elif t.index == _look_index:
				_look_index = -1
		_stick_base.queue_redraw()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _stick_index:
			_stick_vec = ((_local(d.position) - _stick_center) / STICK_RADIUS).limit_length(1.0)
			_apply_stick()
			_stick_base.queue_redraw()
		elif d.index == _look_index and camera_rig != null:
			camera_rig.add_look_delta(d.position - _look_last)
			_look_last = d.position


## Da tela para dentro deste Control, que pode estar recuado (recorte de câmera) ou reduzido.
func _local(pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * pos


func _press_button(pos: Vector2, index: int) -> bool:
	for action: String in _buttons:
		var b: Dictionary = _buttons[action]
		var n: Control = b["node"]
		if not n.visible:
			continue
		if pos.distance_to(_center(b)) <= float(b["radius"]) * 1.15:
			b["down"] = true
			b["index"] = index
			match action:
				"interact":
					if interactor != null:
						interactor.try_interact()
				"sprint", "aim":
					if _on.has(action):
						_on.erase(action)
						Input.action_release(action)
					else:
						_on[action] = true
						Input.action_press(action)
				_:
					Input.action_press(action)
					var ev := InputEventAction.new()
					ev.action = action
					ev.pressed = true
					Input.parse_input_event(ev)
			n.queue_redraw()
			return true
	return false


func _release_button(index: int) -> void:
	for action: String in _buttons:
		var b: Dictionary = _buttons[action]
		if int(b["index"]) == index:
			b["down"] = false
			b["index"] = -1
			if action != "interact" and not TOGGLES.has(action):
				Input.action_release(action)
			(b["node"] as Control).queue_redraw()


func _apply_stick() -> void:
	var v := _stick_vec
	_set_axis("move_left", maxf(0.0, -v.x))
	_set_axis("move_right", maxf(0.0, v.x))
	_set_axis("move_forward", maxf(0.0, -v.y))
	_set_axis("move_back", maxf(0.0, v.y))


func _set_axis(action: String, strength: float) -> void:
	if strength > 0.05:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)


## Onde o joystick espera pelo dedo (ele nasce onde se toca, no lado esquerdo da tela).
func idle_stick() -> Vector2:
	return Vector2(0.0, size.y) + STICK_IDLE


func _draw_stick() -> void:
	if _stick_index == -1:
		var idle := idle_stick()
		_stick_base.draw_circle(idle, STICK_RADIUS, Color(0, 0, 0, 0.25))
		_stick_base.draw_arc(idle, STICK_RADIUS, 0, TAU, 48, Color(1, 1, 1, 0.25), 2.0, true)
		return
	var c := _stick_center
	_stick_base.draw_circle(c, STICK_RADIUS, Color(0, 0, 0, 0.35))
	_stick_base.draw_arc(c, STICK_RADIUS, 0, TAU, 48, Color(1, 1, 1, 0.4), 2.0, true)
	_stick_base.draw_circle(c + _stick_vec * STICK_RADIUS, KNOB_RADIUS, Color(UITheme.ACCENT, 0.85))
