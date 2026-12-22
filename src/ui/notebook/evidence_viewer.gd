class_name EvidenceViewer
extends Control
## Exame de perto no caderno. Um objeto gira (arrastar, analógico direito ou setas) e aproxima; a gravação da
## câmera toca, para, volta e adianta. O que chama a atenção aparece num círculo quando está à vista: tocar
## nele anota (`picked`). A imagem só é redesenhada quando algo muda.
##
## Teclado e controle: com o foco aqui, as setas giram (ou voltam/adiantam), confirmar anota o círculo mais
## perto do centro e voltar devolve o foco (`left`).

signal picked(point: String)
signal left()

const FOV := 30.0
const FACING := 0.35                 # quanto a face precisa estar virada para nós para o detalhe contar
const REACH := 46.0                  # distância do toque ao centro do círculo, em pixels da interface
const PITCH := 86.0
const ZOOM_MAX := 3.4
const TIMELINE := 64.0               # faixa da linha do tempo, embaixo da gravação

var evidence := ""
var yaw := 0.0
var pitch := 0.0
var zoom := 1.0
var playing := false
var recording: RecordingScene        # nula quando se examina um objeto

var _vp: SubViewport
var _image: TextureRect
var _marks: Control
var _camera: Camera3D
var _studio: Node3D                  # luzes dos objetos (a gravação tem as dela)
var _pivot: Node3D
var _radius := 0.3
var _pan := Vector2.ZERO             # deslocamento do olhar quando aproximado, em raios do objeto
var _bar: HBoxContainer
var _play: Button
var _slider: HSlider
var _clock: Label
var _dirty := 0                      # quadros que ainda faltam redesenhar
var _drag := false
var _moved := 0.0
var _hover := Vector2(-1, -1)
var _touches := {}
var _time := 0.0
var _jump := 0.0
var _circled := {}                   # ponto → instante em que foi anotado, para desenhar o círculo aos poucos


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


func _ready() -> void:
	var back := ColorRect.new()
	back.color = Color("#0B0E12")
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UITheme.fill(back)
	add_child(back)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_build_studio()
	_image = TextureRect.new()
	_image.texture = _vp.get_texture()
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UITheme.fill(_image)
	add_child(_image)
	_marks = Control.new()
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UITheme.fill(_marks)
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	_build_timeline()
	resized.connect(_fit)
	visibility_changed.connect(redraw)
	mouse_exited.connect(func() -> void: _hover = Vector2(-1, -1))
	focus_entered.connect(_marks.queue_redraw)
	focus_exited.connect(_marks.queue_redraw)


# ------------------------------------------------------------------ montagem

func _build_studio() -> void:
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.78, 0.83, 0.92)
	sky.sky_horizon_color = Color(0.5, 0.5, 0.5)
	sky.ground_horizon_color = Color(0.32, 0.3, 0.27)
	sky.ground_bottom_color = Color(0.09, 0.085, 0.08)
	sky.sun_angle_max = 0.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.075, 0.09, 0.115)
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	_studio = Node3D.new()
	_vp.add_child(_studio)
	for l: Array in [[Vector3(-42, -34, 0), 1.15, Color(1.0, 0.96, 0.9), true], [Vector3(-12, 58, 0), 0.32, Color(0.72, 0.84, 1.0), false],
			[Vector3(-28, 168, 0), 0.5, Color(1.0, 0.86, 0.66), false]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = l[0]
		light.light_energy = l[1]
		light.light_color = l[2]
		light.shadow_enabled = l[3]
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		light.directional_shadow_max_distance = 6.0
		light.shadow_bias = 0.02
		light.shadow_normal_bias = 0.6
		light.shadow_opacity = 0.75
		_studio.add_child(light)
	_camera = Camera3D.new()
	_camera.near = 0.02
	_camera.far = 30.0
	_vp.add_child(_camera)


func _build_timeline() -> void:
	_bar = UITheme.hbox(16)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bar.offset_top = -TIMELINE + 8.0
	_bar.offset_bottom = -8.0
	_bar.offset_left = 18.0
	_bar.offset_right = -18.0
	add_child(_bar)
	_play = UITheme.button("PAUSAR", func() -> void: set_playing(not playing), 150)
	_play.focus_mode = Control.FOCUS_NONE        # no teclado, quem toca e para é o próprio visor
	_bar.add_child(_play)
	_slider = HSlider.new()
	_slider.min_value = 0.0
	_slider.max_value = RecordingScene.LENGTH
	_slider.step = 0.05
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.value_changed.connect(func(v: float) -> void: seek(v))
	_slider.drag_started.connect(func() -> void: set_playing(false))
	_bar.add_child(_slider)
	_clock = UITheme.label("", 20, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	_clock.custom_minimum_size.x = 118
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bar.add_child(_clock)


## Põe uma evidência no visor (objeto ou gravação).
func show_exam(id: String) -> void:
	evidence = id
	if _pivot != null:
		_pivot.queue_free()
		_pivot = null
	recording = null
	_circled.clear()
	_touches.clear()
	_drag = false
	zoom = 1.0
	_pan = Vector2.ZERO
	var e := CaseFiles.exam(id)
	var video := str(e.get("tipo", "")) == "video"
	_studio.visible = not video
	_bar.visible = video
	_image.material = null
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	if video:
		recording = RecordingScene.new()
		_pivot.add_child(recording)
		_camera.look_at_from_position(RecordingScene.CAMERA_FROM, RecordingScene.CAMERA_LOOK)
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/cctv.gdshader")
		_image.material = m
		set_playing(true)
	else:
		playing = false
		var model := EvidenceModels.build_close(str(e.get("modelo", "")))
		if model == null:
			return
		_pivot.add_child(model)
		var view: Dictionary = EvidenceModels.VIEW[str(e.modelo)]
		model.position = -(view.center as Vector3)
		_radius = float(view.radius)
		yaw = float(view.yaw)
		pitch = float(view.pitch)
		_camera.fov = FOV
	_fit()


func set_playing(on: bool) -> void:
	if recording == null:
		return
	if on and recording.t >= RecordingScene.LENGTH:
		seek(0.0)
	playing = on
	_play.text = "PAUSAR" if on else "TOCAR"
	redraw()


## Pula para um instante da gravação.
func seek(at: float) -> void:
	if recording == null:
		return
	if absf(at - recording.t) > 0.3:
		_jump = 1.0
	recording.seek(at)
	redraw()


## Gira o objeto para que um detalhe fique de frente (usado pelo robô e pelas fotos).
func aim_at(point: String) -> void:
	if recording != null:
		set_playing(false)
		var w: Array = RecordingScene.WINDOWS.get(point, [0.0, 0.0])
		seek((float(w[0]) + float(w[1])) * 0.5)
		return
	var p: Array = _model_points().get(point, [])
	if p.is_empty():
		return
	var n: Vector3 = p[1]
	yaw = -rad_to_deg(atan2(n.x, n.z))
	pitch = clampf(rad_to_deg(asin(n.y)), -PITCH, PITCH)
	redraw()


func redraw() -> void:
	_dirty = 3


# ------------------------------------------------------------------ câmera

## Tamanho da imagem em pixels de verdade: o texto do objeto precisa continuar legível em qualquer janela.
func _fit() -> void:
	if _vp == null or size.x < 8.0 or size.y < 8.0:
		return
	var px := size * Vector2(get_window().size) / get_viewport_rect().size
	_vp.size = Vector2i(px.clamp(Vector2(64, 64), Vector2(1920, 1440)).round())
	if recording != null:
		_camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(RecordingScene.CAMERA_WIDE * 0.5)) * size.y / size.x))
	redraw()


func _place_camera() -> void:
	if recording != null:
		return
	# o objeto gira; a câmera e as luzes ficam paradas, como numa bancada
	_pivot.basis = Basis(Vector3.RIGHT, deg_to_rad(pitch)) * Basis(Vector3.UP, deg_to_rad(yaw))
	var aspect := minf(1.0, size.x / maxf(size.y, 1.0))
	var dist := _radius / (sin(deg_to_rad(FOV * 0.5)) * aspect)
	var free := _radius * (1.0 - 1.0 / zoom)
	_pan = _pan.limit_length(free)
	_camera.position = Vector3(_pan.x, _pan.y, dist / zoom + _radius * 0.25 * (1.0 - 1.0 / zoom))
	_camera.basis = Basis.IDENTITY


## Aproxima mantendo parado o que está sob `at` (cursor, dedos ou o centro).
func zoom_by(factor: float, at: Vector2) -> void:
	if recording != null:
		return
	var before := _plane_point(at)
	zoom = clampf(zoom * factor, 1.0, ZOOM_MAX)
	_place_camera()
	_pan += before - _plane_point(at)
	_place_camera()
	redraw()


## Ponto do plano do centro do objeto que aparece em `at`.
func _plane_point(at: Vector2) -> Vector2:
	var h := tan(deg_to_rad(FOV * 0.5)) * _camera.position.z
	var k := (at / size.max(Vector2.ONE) - Vector2(0.5, 0.5)) * 2.0
	return Vector2(_camera.position.x + k.x * h * size.x / maxf(size.y, 1.0), _camera.position.y - k.y * h)


func turn_by(d: Vector2) -> void:
	if recording != null:
		if absf(d.x) > 0.01:
			set_playing(false)
			seek(clampf(recording.t + d.x * 0.02, 0.0, RecordingScene.LENGTH))
		return
	yaw = wrapf(yaw + d.x, -180.0, 180.0)
	pitch = clampf(pitch + d.y, -PITCH, PITCH)
	redraw()


# ------------------------------------------------------------------ detalhes à vista

func _model_points() -> Dictionary:
	if _pivot == null or _pivot.get_child_count() == 0:
		return {}
	return _pivot.get_child(0).get_meta("pontos", {})


## Detalhes que estão à vista agora: id → posição da marca na tela (coordenadas deste controle).
func visible_points() -> Dictionary:
	var out := {}
	var marks := _visible_marks()
	for id: String in marks:
		out[id] = (marks[id] as Rect2).position
	return out


## id → Rect2(posição da marca, tamanho 0) para o que falta notar; o contorno do detalhe, para o que já se anotou.
func _visible_marks() -> Dictionary:
	var out := {}
	if _pivot == null:
		return out
	var src := recording.points() if recording != null else _model_points()
	for id: String in src:
		var noted := CaseFiles.has_note(evidence, id)
		var at: Vector3 = src[id][2 if noted else 0]
		var n: Vector3 = src[id][1]
		if recording == null:
			var model: Node3D = _pivot.get_child(0)
			at = _pivot.basis * (model.position + at)
			n = _pivot.basis * n
			if n.dot((_camera.position - at).normalized()) < FACING:
				continue
		var s := _project(at)
		if not Rect2(Vector2.ZERO, size).grow(-6.0).has_point(s):
			continue
		out[id] = Rect2(s, Vector2.ZERO)
		if noted:
			var depth := -(_camera.transform.affine_inverse() * at).z
			var scale_px := size.y * 0.5 / (tan(deg_to_rad(_camera.fov * 0.5)) * maxf(depth, 0.05))
			out[id] = Rect2(s, (src[id][3] as Vector2) * scale_px)
	return out


func _project(at: Vector3) -> Vector2:
	var v := _camera.transform.affine_inverse() * at
	if v.z > -0.01:
		return Vector2(-999, -999)
	var f := 1.0 / tan(deg_to_rad(_camera.fov * 0.5))
	var aspect := size.x / maxf(size.y, 1.0)
	return Vector2((v.x * f / aspect / -v.z + 1.0) * 0.5 * size.x, (1.0 - v.y * f / -v.z) * 0.5 * size.y)


## O círculo que está sendo apontado: sob o cursor, no mouse; o mais perto do centro, no teclado e no controle.
func aimed() -> String:
	var mouse := _hover.x >= 0.0
	var from := _hover if mouse else size * 0.5
	var limit := REACH if mouse else minf(size.x, size.y) * 0.42
	return _nearest(from, limit if mouse or has_focus() else 0.0)


func _nearest(from: Vector2, limit: float) -> String:
	var best := ""
	var pts := visible_points()
	for id: String in pts:
		if CaseFiles.has_note(evidence, id):
			continue
		var d := from.distance_to(pts[id])
		if d < limit:
			limit = d
			best = id
	return best


func _pick(id: String) -> void:
	if id == "":
		return
	if recording != null:
		set_playing(false)
	_circled[id] = _time
	picked.emit(id)
	_marks.queue_redraw()


# ------------------------------------------------------------------ entrada

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_drag = true
				_moved = 0.0
				grab_focus()
			else:
				if _drag and _moved < 10.0 and _touches.size() < 2:
					_click(mb.position)
				_drag = false
			accept_event()
		elif mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_by(1.14 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.14, mb.position)
			accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_hover = mm.position if InputConfig.last_device != "touch" else Vector2(-1, -1)
		if _drag and _touches.size() < 2:
			_moved += mm.relative.length()
			if _moved >= 10.0 and recording == null:
				turn_by(mm.relative * 0.42 / sqrt(zoom))
		_marks.queue_redraw()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
		else:
			_touches.erase(st.index)
	elif event is InputEventScreenDrag:
		_pinch(event as InputEventScreenDrag)
	elif event is InputEventMagnifyGesture:
		zoom_by((event as InputEventMagnifyGesture).factor, (event as InputEventMagnifyGesture).position)
		accept_event()
	elif event.is_action_pressed("ui_accept"):
		_hover = Vector2(-1, -1)
		var id := aimed()
		if id != "":
			_pick(id)
		else:
			set_playing(not playing)
		accept_event()
	elif event.is_action_pressed("ui_cancel") and InputConfig.last_device == "gamepad":
		left.emit()                    # no controle, B volta para a lista; no teclado, Esc fecha o caderno
		accept_event()
	elif event.is_action("ui_left") or event.is_action("ui_right") or event.is_action("ui_up") or event.is_action("ui_down"):
		_hover = Vector2(-1, -1)
		accept_event()                 # o giro acontece em _process, enquanto a tecla estiver apertada


func _click(at: Vector2) -> void:
	var id := _nearest(at, REACH)
	if id != "":
		_pick(id)
	elif recording != null:
		set_playing(not playing)


## Dois dedos: aproximar e afastar.
func _pinch(event: InputEventScreenDrag) -> void:
	if not _touches.has(event.index):
		return
	if _touches.size() == 2:
		var other: Vector2 = Vector2.ZERO
		for i: int in _touches:
			if i != event.index:
				other = _touches[i]
		var before := (_touches[event.index] as Vector2).distance_to(other)
		var now := event.position.distance_to(other)
		if before > 8.0:
			zoom_by(now / before, (event.position + other) * 0.5)
		_moved = 99.0
	_touches[event.index] = event.position


func _process(delta: float) -> void:
	if not is_visible_in_tree() or evidence == "":
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_time += delta
	var turn := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if has_focus():
		turn += Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if turn.length() > 0.05:
		turn_by(turn * delta * 110.0)
	if Input.is_action_pressed("map_zoom_in"):
		zoom_by(1.0 + delta * 1.6, size * 0.5)
	elif Input.is_action_pressed("map_zoom_out"):
		zoom_by(1.0 / (1.0 + delta * 1.6), size * 0.5)
	if recording != null:
		_run_recording(delta)
	if _dirty > 0:
		_dirty -= 1
		_place_camera()
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_marks.queue_redraw()


func _run_recording(delta: float) -> void:
	_jump = move_toward(_jump, 0.0, delta * 3.5)
	if playing:
		if not recording.advance(delta):
			set_playing(false)
		redraw()
	_slider.set_value_no_signal(recording.t)
	_clock.text = "%s / %s" % [_mmss(recording.t), _mmss(RecordingScene.LENGTH)]
	var m := _image.material as ShaderMaterial
	m.set_shader_parameter("time", _time)
	m.set_shader_parameter("jump", _jump)


static func _mmss(s: float) -> String:
	return "%02d:%02d" % [int(s) / 60, int(s) % 60]


# ------------------------------------------------------------------ desenho

func _draw_marks() -> void:
	var c := _marks
	if evidence == "":
		return
	if recording != null:
		_draw_osd(c)
	var target := aimed()
	var marks := _visible_marks()
	for id: String in marks:
		var at: Vector2 = (marks[id] as Rect2).position
		if CaseFiles.has_note(evidence, id):
			var k := clampf((_time - float(_circled.get(id, -9.0))) / 0.45, 0.0, 1.0)
			_scribble(c, at, (marks[id] as Rect2).size, UITheme.ACCENT, absi(hash(id)), k)
			continue
		var on := id == target
		var pulse := fposmod(_time * 0.7 + float(hash(id) % 10) * 0.1, 1.0)
		var r := (18.0 if on else 14.0) + (12.0 if recording != null else 0.0)     # no vídeo, em volta de quem está na cena
		c.draw_arc(at, r + 20.0 * pulse, 0.0, TAU, 40, Color(UITheme.ACCENT, 0.7 * (1.0 - pulse)), 2.0, true)
		c.draw_arc(at, r, 0.0, TAU, 40, Color(0, 0, 0, 0.55), 8.0 if on else 6.5, true)
		c.draw_arc(at, r, 0.0, TAU, 40, Color.WHITE if on else UITheme.ACCENT, 4.0 if on else 3.0, true)
		if on:
			_draw_verb(c, at)
	if has_focus():
		c.draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), UITheme.ACCENT, false, 2.0)
		if _hover.x < 0.0 and recording == null:
			for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
				c.draw_line(size * 0.5 + d * 7.0, size * 0.5 + d * 15.0, Color(1, 1, 1, 0.45), 2.0, true)


func _draw_verb(c: Control, at: Vector2) -> void:
	var key := ""
	if InputConfig.last_device == "gamepad":
		key = "A · "
	elif InputConfig.last_device == "keyboard" and _hover.x < 0.0:
		key = "Enter · "
	var text := key + "anotar"
	var f := UITheme.font(UITheme.FONT_SEMIBOLD)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	var side := 1.0 if at.x + 40.0 + w < size.x else -1.0
	var x := at.x + 28.0 if side > 0.0 else at.x - 28.0 - w
	c.draw_rect(Rect2(x - 9.0, at.y - 17.0, w + 18.0, 34.0), Color(UITheme.BG, 0.85))
	c.draw_string(f, Vector2(x, at.y + 7.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UITheme.TEXT)


## Contorno à mão, como quem marca com lápis: quase duas voltas, um pouco tortas. `half` = meia largura e meia
## altura do detalhe; `k` = quanto já foi desenhado.
static func _scribble(c: Control, at: Vector2, half: Vector2, col: Color, seed_value: int, k: float) -> void:
	var r := half.max(Vector2(22, 18))
	var pts := PackedVector2Array()
	var n := 72
	var start := -1.9 + float(seed_value % 7) * 0.12
	for i in int(n * k) + 1:
		var t := float(i) / n
		var a := start + t * TAU * 1.85
		var wob := 1.0 + 0.025 * sin(a * 2.0 + float(seed_value % 13)) + 0.06 * (t - 0.5)
		pts.append(at + Vector2(cos(a) * r.x, sin(a) * r.y) * wob)
	if pts.size() > 1:
		c.draw_polyline(pts, Color(0, 0, 0, 0.35), 5.0, true)
		c.draw_polyline(pts, Color(col, 0.95), 2.6, true)


func _draw_osd(c: Control) -> void:
	var f := UITheme.font(UITheme.FONT_SEMIBOLD)
	var h := size.y - TIMELINE
	c.draw_rect(Rect2(0, h, size.x, TIMELINE), Color(UITheme.BG, 0.82))
	c.draw_string(f, Vector2(25, 45), "CAM 02 · VITRINE", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0, 0, 0, 0.7))
	c.draw_string(f, Vector2(24, 44), "CAM 02 · VITRINE", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0.92, 0.97, 0.94, 0.9))
	var state := "▶" if playing else "❚❚"
	c.draw_string(f, Vector2(size.x - 56, 44), state, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.92, 0.97, 0.94, 0.8))
	# marcas amarelas na linha do tempo: trechos já anotados
	var x0 := _slider.global_position.x - global_position.x
	for id: String in RecordingScene.WINDOWS:
		if CaseFiles.has_note(evidence, id):
			var w: Array = RecordingScene.WINDOWS[id]
			var a := x0 + _slider.size.x * float(w[0]) / RecordingScene.LENGTH
			var b := x0 + _slider.size.x * float(w[1]) / RecordingScene.LENGTH
			c.draw_rect(Rect2(a, h + 12.0, b - a, 4.0), UITheme.ACCENT)
