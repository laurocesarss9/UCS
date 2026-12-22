class_name MapScreen
extends MenuScreen
## Mapa da cidade em tela cheia: arrastar/rolar (mouse), analógicos ou WASD/+/- e dois dedos para mover
## e aproximar. Mostra bairros, ruas, pontos de interesse, objetivo e a posição do jogador.

const MARGIN_TL := Vector2(280, 170)    # quanto o mapa pode ceder ao título e à legenda, em pixels
const MARGIN_BR := Vector2(330, 90)
const TIPS := {"keyboard": "Arraste para mover · roda do mouse aproxima · Esc ou M fecha",
	"gamepad": "Analógicos movem · gatilhos aproximam · B fecha", "touch": "Arraste para mover · dois dedos aproximam"}

var world: World
var _canvas: Control
var _texture: Texture2D
var _origin := Vector2.ZERO
var _center := Vector2.ZERO     # mundo (x, z) no centro da tela
var _zoom := 0.9                # pixels de tela por metro
var _dragging := false
var _pinch := Pinch.new()
var _legend: VBoxContainer
var _tip: Label


func _init() -> void:
	super()
	dim_alpha = 0.94


func build() -> void:
	_canvas = Control.new()
	UITheme.fill(_canvas)
	_canvas.mouse_filter = Control.MOUSE_FILTER_PASS
	_canvas.draw.connect(_draw_map)
	_canvas.gui_input.connect(_on_canvas_input)
	add_child(_canvas)
	# título, legenda e dica têm fundo próprio: o mapa passa por baixo deles quando se aproxima ou arrasta
	var head := header("MAPA DA CIDADE")
	var places := UITheme.label("Rio de Janeiro (ficcional): Princesa, Centro Velho, Arcos e Morro do Sabiá", 19, UITheme.MUTED)
	places.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	places.custom_minimum_size.x = 300.0
	head.add_child(places)
	var hp := UITheme.panel(Vector2.ZERO, UITheme.PANEL, 16)
	hp.position = Vector2(50, 50)
	hp.add_child(head)
	add_child(hp)
	_legend = UITheme.vbox(6)
	var lp := UITheme.panel(Vector2(250, 0), UITheme.PANEL, 16)
	UITheme.anchor(lp, Control.PRESET_TOP_RIGHT, Vector2(-50, 60))
	lp.add_child(_legend)
	add_child(lp)
	_legend.add_child(UITheme.label("LEGENDA", 18, UITheme.ACCENT, UITheme.FONT_TITLE))
	for row: Array in MapIcons.LEGEND:
		var h := UITheme.hbox(10)
		var icon := Control.new()
		icon.custom_minimum_size = Vector2(26, 26)
		var kind := str(row[0])
		icon.draw.connect(func() -> void: MapIcons.draw_icon(icon, Vector2(13, 13), kind, 10.0, UITheme.font(UITheme.FONT_TITLE)))
		h.add_child(icon)
		h.add_child(UITheme.label(str(row[1]), 19))
		_legend.add_child(h)
	_tip = UITheme.label("", 18, UITheme.MUTED)
	var tip := UITheme.panel(Vector2.ZERO, UITheme.PANEL, 10)
	UITheme.anchor(tip, Control.PRESET_BOTTOM_LEFT, Vector2(50, -36))
	tip.add_child(_tip)
	add_child(tip)
	var leave := UITheme.button("VOLTAR", back, 180)
	UITheme.anchor(leave, Control.PRESET_BOTTOM_RIGHT, Vector2(-50, -30))
	add_child(leave)


func setup(w: World) -> void:
	world = w
	_texture = ImageTexture.create_from_image(w.map_image)
	_origin = w.layout.bounds.position


func refresh() -> void:
	_pinch.clear()
	_dragging = false
	_tip.text = TIPS.get(InputConfig.last_device, TIPS.keyboard)
	var p := WorldRegistry.player
	if p != null:
		_center = Vector2(p.global_position.x, p.global_position.z)
	_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	var move := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	var pan := move + look
	if pan.length() > 0.05:
		_center += pan * delta * 420.0 / _zoom
		_redraw()
	if Input.is_action_pressed("map_zoom_in"):
		_set_zoom(_zoom * (1.0 + delta * 1.5))
	elif Input.is_action_pressed("map_zoom_out"):
		_set_zoom(_zoom / (1.0 + delta * 1.5))


## Aproxima em volta de um ponto da tela (o cursor, os dedos); sem ele, em volta do centro.
func _set_zoom(z: float, around: Vector2 = _canvas.size * 0.5) -> void:
	var before := _zoom
	_zoom = clampf(z, 0.35, 4.0)
	_center += (around - _canvas.size * 0.5) * (1.0 / before - 1.0 / _zoom)
	_redraw()


## Redesenha sem deixar a tela mostrar mais vazio do que mapa: na beirada da cidade, a vista para.
func _redraw() -> void:
	if _texture != null:
		var half := _canvas.size * 0.5 / _zoom
		var lo := _origin + half - MARGIN_TL / _zoom
		var hi := _origin + Vector2(_texture.get_size()) - half + MARGIN_BR / _zoom
		for axis in 2:
			_center[axis] = (lo[axis] + hi[axis]) * 0.5 if lo[axis] > hi[axis] else clampf(_center[axis], lo[axis], hi[axis])
	_canvas.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("map"):
		back()
		get_viewport().set_input_as_handled()
		return
	super(event)


func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_zoom(_zoom * 1.15, mb.position)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_zoom(_zoom / 1.15, mb.position)
	elif event is InputEventMouseMotion and _dragging and _pinch.fingers() < 2:
		# um dedo só também chega aqui, como movimento de mouse
		_center -= (event as InputEventMouseMotion).relative / _zoom
		_redraw()
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		var p := _pinch.feed(event)
		if not p.is_empty():
			_set_zoom(_zoom * float(p.factor), p.center)
	elif event is InputEventMagnifyGesture:
		_set_zoom(_zoom * (event as InputEventMagnifyGesture).factor, (event as InputEventMagnifyGesture).position)


func _w2s(x: float, z: float) -> Vector2:
	return _canvas.size * 0.5 + (Vector2(x, z) - _center) * _zoom


func _draw_map() -> void:
	if _texture == null:
		return
	var tl := _w2s(_origin.x, _origin.y)
	_canvas.draw_texture_rect(_texture, Rect2(tl, Vector2(_texture.get_size()) * _zoom), false)
	var f_title := UITheme.font(UITheme.FONT_TITLE)
	var f_semi := UITheme.font(UITheme.FONT_SEMIBOLD)
	# Rótulos de bairros, ruas e escadarias
	if world != null:
		for lab: Dictionary in world.layout.map_labels:
			var p: Vector2 = lab["pos"]
			var sp := _w2s(p.x, p.y)
			var kind := str(lab.get("kind", ""))
			var text := str(lab.get("text", ""))
			if kind == "district":
				var fs := int(clampf(30.0 * _zoom, 18.0, 46.0))
				_shadow_text(f_title, sp, text.to_upper(), fs, Color(1, 1, 1, 0.9), true)
			elif _zoom >= 1.2:
				var fs2 := int(clampf(11.0 * _zoom, 12.0, 20.0))
				if kind == "street" and float(lab.get("angle", 0.0)) != 0.0:
					_canvas.draw_set_transform(sp, -PI * 0.5, Vector2.ONE)
					_shadow_text(f_semi, Vector2.ZERO, text, fs2, Color(1, 1, 1, 0.75), true)
					_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				else:
					_shadow_text(f_semi, sp, text, fs2, Color(1, 1, 1, 0.75), true)
	# Pontos de interesse com nome
	for id: String in WorldRegistry.pois:
		var poi: Dictionary = WorldRegistry.pois[id]
		if not poi.get("show_on_map", true) or str(poi.get("icon", "")) == "":
			continue
		var wp: Vector3 = poi["position"]
		var sp := _w2s(wp.x, wp.z)
		MapIcons.draw_icon(_canvas, sp, str(poi["icon"]), 12.0, f_title)
		if _zoom >= 0.8:
			_shadow_text(f_semi, sp + Vector2(18, 7), str(poi.get("name", "")), 17, UITheme.TEXT, false)
	# Objetivo da missão e marcadores do trabalho policial (chamado, viatura, área de busca)
	for w: Dictionary in MissionManager.get_waypoints() + WorldRegistry.markers.values():
		var q: Vector3 = w["position"]
		var sp := _w2s(q.x, q.z)
		var col: Color = w.get("color", UITheme.ACCENT)
		if str(w.get("kind", "")) == "area":
			_canvas.draw_circle(sp, float(w.get("radius", 20.0)) * _zoom, Color(col, 0.2))
		MapIcons.draw_waypoint(_canvas, sp, 12.0, col)
		if str(w.get("label", "")) != "":
			_shadow_text(f_semi, sp + Vector2(20, 7), str(w["label"]), 18, col, false)
	# Jogador
	var player := WorldRegistry.player
	if player != null:
		var pp := _w2s(player.global_position.x, player.global_position.z)
		MapIcons.draw_player(_canvas, pp, -player.global_rotation.y, 13.0)


func _shadow_text(f: Font, p: Vector2, text: String, fs: int, col: Color, centered: bool) -> void:
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if centered else 0.0
	var at := p + Vector2(-w * 0.5, fs * 0.35)
	_canvas.draw_string(f, at + Vector2(1.5, 1.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.7))
	_canvas.draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
