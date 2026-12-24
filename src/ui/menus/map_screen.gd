class_name MapScreen
extends MenuScreen
## Mapa da cidade em tela cheia: arrastar/rolar (mouse), analógicos ou WASD/+/- e dois dedos para mover
## e aproximar. Mostra bairros, ruas, pontos de interesse e de ônibus, objetivo, a rota e a posição do jogador.
## Um clique (ou toque) sem arrastar marca o destino; de novo em cima dele, desmarca. No controle e no teclado,
## quem marca é a mira do centro da tela.

const MARGIN_TL := Vector2(280, 170)    # quanto o mapa pode ceder ao título e à legenda, em pixels
const MARGIN_BR := Vector2(330, 90)
const TIPS := {"keyboard": "Clique marca o destino · arraste para mover · roda do mouse aproxima · Esc ou M fecha",
	"gamepad": "A marca o destino · analógicos movem · gatilhos aproximam · B fecha",
	"touch": "Toque marca o destino · arraste para mover · dois dedos aproximam"}
const CLICK := 9.0                      # andou menos que isto, foi um clique
const ON_MARK := 26.0                   # clicar a esta distância da marca a apaga
const LINES_FROM := 1.7                 # daqui para perto, os pontos dizem que linhas param neles
const NAMES_FROM := 0.8                 # e os lugares dizem o nome
const NAME_SIZE := 17

var world: World
var guide: RouteGuide
var _canvas: Control
var _texture: Texture2D
var _origin := Vector2.ZERO
var _center := Vector2.ZERO     # mundo (x, z) no centro da tela
var _zoom := 0.9                # pixels de tela por metro
var _dragging := false
var _moved := 0.0                       # quanto o cursor andou desde que o botão desceu
var _aim := false                       # movendo pelo controle ou teclado: mostra a mira do centro
var _pinch := Pinch.new()
var _legend: VBoxContainer
var _tip: Label
var _places: Label
var _panels: Array[Control] = []        # o que cobre o mapa: nome nenhum fica por baixo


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
	_places = UITheme.label("Rio de Janeiro (ficcional)", 19, UITheme.MUTED)
	_places.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_places.custom_minimum_size.x = 300.0
	head.add_child(_places)
	var hp := UITheme.panel(Vector2.ZERO, UITheme.PANEL, 16)
	hp.position = Vector2(50, 50)
	hp.add_child(head)
	add_child(hp)
	_panels.append(hp)
	_legend = UITheme.vbox(6)
	var lp := UITheme.panel(Vector2(250, 0), UITheme.PANEL, 16)
	UITheme.anchor(lp, Control.PRESET_TOP_RIGHT, Vector2(-50, 60))
	lp.add_child(_legend)
	add_child(lp)
	_panels.append(lp)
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
	var names := w.layout.districts.map(func(d: Dictionary) -> String: return str(d.name))
	_places.text = "Rio de Janeiro (ficcional): %s e %s" % [", ".join(names.slice(0, -1)), names[-1]]


func refresh() -> void:
	_pinch.clear()
	_dragging = false
	_aim = InputConfig.last_device == "gamepad"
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
		_aim = true
		_redraw()
	elif guide != null and not guide.line.is_empty():
		_canvas.queue_redraw()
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
	if visible and _aim and event.is_action_pressed("ui_accept") and get_viewport().gui_get_focus_owner() == null:
		mark_at(_canvas.size * 0.5)
		get_viewport().set_input_as_handled()
		return
	super(event)


## Marca o destino neste ponto da tela, ou apaga a marca se for em cima dela.
func mark_at(p: Vector2) -> void:
	if guide == null:
		return
	var old := guide.marked()
	if old.is_finite() and _w2s(old.x, old.z).distance_to(p) < ON_MARK:
		guide.unmark()
		AudioManager.play_ui("hover")
	else:
		var at := _center + (p - _canvas.size * 0.5) / _zoom
		if not world.layout.bounds.has_point(at):
			return
		guide.mark(at.x, at.y)
		AudioManager.play_ui("objetivo")
	guide.update()
	_redraw()


func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_moved = 0.0
				_aim = false
			elif _dragging and _moved < CLICK and _pinch.fingers() < 2:
				mark_at(mb.position)
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_zoom(_zoom * 1.15, mb.position)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_zoom(_zoom / 1.15, mb.position)
	elif event is InputEventMouseMotion and _dragging and _pinch.fingers() < 2:
		# um dedo só também chega aqui, como movimento de mouse
		_center -= (event as InputEventMouseMotion).relative / _zoom
		_moved += (event as InputEventMouseMotion).relative.length()
		_redraw()
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		var p := _pinch.feed(event)
		if not p.is_empty():
			_moved = INF                 # dois dedos: não é um toque no mapa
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
				_shadow_text(f_title, sp, text.to_upper(), _district_size(), Color(1, 1, 1, 0.9), true)
			elif _zoom >= 1.2:
				var fs2 := int(clampf(11.0 * _zoom, 12.0, 20.0))
				if kind == "street" and float(lab.get("angle", 0.0)) != 0.0:
					_canvas.draw_set_transform(sp, -PI * 0.5, Vector2.ONE)
					_shadow_text(f_semi, Vector2.ZERO, text, fs2, Color(1, 1, 1, 0.75), true)
					_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				else:
					_shadow_text(f_semi, sp, text, fs2, Color(1, 1, 1, 0.75), true)
	if guide != null and not guide.line.is_empty():
		var way := PackedVector2Array()
		for q in guide.line:
			way.append(_w2s(q.x, q.z))
		MapIcons.draw_route(_canvas, way, guide.color, clampf(4.0 * _zoom, 3.5, 8.0))
	_draw_stops(f_semi)
	_draw_places(f_title, f_semi)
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
	if _aim:
		var c := _canvas.size * 0.5
		for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			_canvas.draw_line(c + d * 7.0, c + d * 20.0, Color(0, 0, 0, 0.6), 5.0)
			_canvas.draw_line(c + d * 7.0, c + d * 20.0, Color.WHITE, 2.0)


func _district_size() -> int:
	return int(clampf(30.0 * _zoom, 18.0, 46.0))


## Onde está escrito o nome de cada bairro, na tela, com um respiro dos lados.
func district_boxes() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var f := UITheme.font(UITheme.FONT_TITLE)
	var fs := _district_size()
	for lab: Dictionary in world.layout.map_labels:
		if str(lab.get("kind", "")) == "district":
			var w := f.get_string_size(str(lab.text).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			out.append(Rect2(_w2s(lab.pos.x, lab.pos.y) - Vector2(w * 0.5 + 14.0, fs * 0.45), Vector2(w + 28.0, fs * 0.85)))
	return out


## Os pontos de interesse que o mapa mostra: {name, icon, at (na tela)}.
func shown_places() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in WorldRegistry.pois:
		var poi: Dictionary = WorldRegistry.pois[id]
		if poi.get("show_on_map", true) and str(poi.get("icon", "")) != "":
			out.append({"name": str(poi.get("name", "")), "icon": str(poi.icon), "at": _w2s(poi.position.x, poi.position.z)})
	return out


## Onde escrever o nome de cada um: do lado em que não cai em cima de outro nome ou ícone. Se não couber em nenhum, o
## nome espera o mapa se aproximar. A vez é de quem vem antes na legenda.
func name_boxes(places: Array[Dictionary]) -> Array[Dictionary]:
	var f := UITheme.font(UITheme.FONT_SEMIBOLD)
	var order := MapIcons.LEGEND.map(func(r: Array) -> String: return str(r[0]))
	var taken: Array[Rect2] = []
	taken.append_array(district_boxes())
	for p in _panels:
		taken.append(p.get_rect())
	for i in places.size():
		taken.append(Rect2(places[i].at - Vector2(13, 13), Vector2(26, 26)))
		places[i].turn = order.find(places[i].icon) * 100 + i
	var queue := places.duplicate()
	queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.turn < b.turn)
	var out: Array[Dictionary] = []
	for q: Dictionary in queue:
		var w := f.get_string_size(q.name, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x
		for side: Vector2 in [Vector2(18, 0), Vector2(-18 - w, 0), Vector2(-w * 0.5, 20), Vector2(-w * 0.5, -36)]:
			var box := Rect2(q.at + side, Vector2(w, NAME_SIZE))
			if not taken.any(func(o: Rect2) -> bool: return o.intersects(box)):
				taken.append(box)
				out.append({"name": q.name, "box": box})
				break
	return out


func _draw_places(f_icon: Font, f: Font) -> void:
	var places := shown_places()
	for q in places:
		MapIcons.draw_icon(_canvas, q.at, q.icon, 12.0, f_icon)
	if _zoom >= NAMES_FROM:
		for n in name_boxes(places):
			_shadow_text(f, n.box.position + Vector2(0, 7), n.name, NAME_SIZE, UITheme.TEXT, false)


func _draw_stops(f: Font) -> void:
	if world == null or _zoom < 0.7:
		return
	for st in world.layout.bus.stops:
		var q := _w2s(st.pos.x, st.pos.z)
		MapIcons.draw_bus(_canvas, q, clampf(5.0 * _zoom, 5.0, 9.0))
		if _zoom >= LINES_FROM:
			_shadow_text(f, q + Vector2(15, 6), " · ".join(st.lines.map(func(l: BusNetwork.Line) -> String: return str(l.id))), 14, Color("#9CC4FF"), false)


func _shadow_text(f: Font, p: Vector2, text: String, fs: int, col: Color, centered: bool) -> void:
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if centered else 0.0
	var at := p + Vector2(-w * 0.5, fs * 0.35)
	_canvas.draw_string(f, at + Vector2(1.5, 1.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.7))
	_canvas.draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
