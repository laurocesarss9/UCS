class_name DriveHud
extends Control
## Painel de quem dirige: velocidade, giro e marcha, sirene, farol, freio de mão e estado do carro; a próxima
## conversão da rota; e, nas primeiras vezes, os comandos. No toque, troca os botões de andar pelos pedais. Só lê o
## Driving e o RouteGuide.

const SIZE := Vector2(236, 214)
const RADIUS := 92.0
const START := deg_to_rad(150.0)         # o arco do giro abre para baixo
const SWEEP := deg_to_rad(240.0)

const TURN_SOON := 230.0                 # mais longe que isto, manda seguir em frente (m)

var driving: Driving
var guide: RouteGuide
var touch: TouchControls
var cinematic := false

var _gauge: Control
var _chips: HBoxContainer
var _siren: Label
var _siren_box: StyleBoxFlat
var _lights: Label
var _park: Label
var _hints: HBoxContainer
var _view: Label
var _turn_box: PanelContainer
var _arrow: Control
var _turn_dist: Label
var _turn_street: Label
var _side := 0                           # RoadNetwork.Turn da seta; 9 = chegada
var _view_t := 0.0
var _speed := 0.0                        # mostrada, já suavizada
var _rpm := 0.0
var _time := 0.0
var _device := ""
var _hints_kind := ""                  # os comandos à mostra são os deste modelo


func setup(d: Driving) -> void:
	driving = d
	d.view_changed.connect(func(label: String) -> void:
		_view.text = label.to_upper()
		_view_t = 1.6)


func _ready() -> void:
	name = "Painel"
	UITheme.fill(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gauge = Control.new()
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gauge.custom_minimum_size = SIZE
	_gauge.size = SIZE
	_gauge.draw.connect(_draw_gauge)
	add_child(_gauge)
	_chips = UITheme.hbox(8)
	_chips.alignment = BoxContainer.ALIGNMENT_END
	add_child(_chips)
	_park = _chip("FREIO DE MÃO", UITheme.DANGER)
	_lights = _chip("FAROL", UITheme.TEAL)
	_siren = _chip("SIRENE", UITheme.ACCENT)
	_siren_box = (_siren.get_parent() as PanelContainer).get_theme_stylebox("panel")
	_hints = UITheme.hbox(20)
	_hints.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_hints)
	_view = UITheme.over_world(UITheme.label("", 22, UITheme.TEXT, UITheme.FONT_TITLE))
	_view.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_view)
	_build_turn()
	visible = false


func _build_turn() -> void:
	_turn_box = PanelContainer.new()
	_turn_box.add_theme_stylebox_override("panel", UITheme.box(Color(0.05, 0.06, 0.08, 0.82), 8, 0, Vector2(14, 8)))
	var h := UITheme.hbox(14)
	_arrow = Control.new()
	_arrow.custom_minimum_size = Vector2(46, 46)
	_arrow.draw.connect(_draw_arrow)
	h.add_child(_arrow)
	var v := UITheme.vbox(0)
	_turn_dist = UITheme.label("", 27, UITheme.TEXT, UITheme.FONT_TITLE)
	_turn_street = UITheme.label("", 18, UITheme.MUTED, UITheme.FONT_SEMIBOLD)
	v.add_child(_turn_dist)
	v.add_child(_turn_street)
	h.add_child(v)
	_turn_box.add_child(h)
	add_child(_turn_box)


func _chip(text: String, col: Color) -> Label:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color(0.05, 0.06, 0.08, 0.72), 5, 0, Vector2(9, 2)))
	var l := UITheme.label(text, 16, col, UITheme.FONT_TITLE)
	p.add_child(l)
	_chips.add_child(p)
	return l


# ------------------------------------------------------------------ ciclo

func is_shown() -> bool:
	return visible


func _process(delta: float) -> void:
	if driving == null:
		return
	var car := driving.car
	visible = car != null and driving.is_driving() and not cinematic
	_update_touch()
	if not visible:
		return
	_time += delta
	_view_t = maxf(0.0, _view_t - delta)
	_speed = Util.damp(_speed, absf(car.speed) * 3.6, 14.0, delta)
	_rpm = Util.damp(_rpm, car.engine.rpm / car.engine.redline, 16.0, delta)
	_park.get_parent().visible = car.handbrake
	_park.text = "FREIO DE TRÁS" if car is Motorcycle else "FREIO DE MÃO"
	_lights.get_parent().visible = car.headlights
	_siren.get_parent().visible = car.siren_on
	if car.siren_on:
		var loud := car.siren == Vehicle.Siren.SOUND
		_siren.text = "SIRENE" if loud else "SÓ LUZES"
		var red := fmod(_time * 2.4, 1.0) < 0.5
		_siren_box.bg_color = Color(0.75, 0.08, 0.07, 0.85) if red else Color(0.07, 0.2, 0.75, 0.85)
		_siren.add_theme_color_override("font_color", Color.WHITE)
	_place()
	_update_turn()
	_update_hints()
	_view.visible = _view_t > 0.0
	_view.modulate.a = clampf(_view_t / 0.5, 0.0, 1.0)
	_gauge.queue_redraw()


func _by_touch() -> bool:
	return touch != null and touch.visible


## No canto direito; no toque, onde os pedais tomam o canto, no meio e menor.
func _place() -> void:
	var small := _by_touch()
	_gauge.scale = Vector2.ONE * (0.72 if small else 1.0)
	var room := SIZE * _gauge.scale
	_gauge.position = Vector2((size.x - room.x) * 0.5, size.y - room.y - 6.0) if small else size - room - Vector2(34, 26)
	_chips.reset_size()
	var right := _gauge.position.x + room.x
	_chips.position = Vector2(right - _chips.size.x - (room.x - _chips.size.x) * 0.5 if small else right - _chips.size.x, _gauge.position.y - 36.0)
	_view.reset_size()
	_view.position = Vector2((size.x - _view.size.x) * 0.5, size.y * 0.72)


## A próxima conversão, ao lado do minimapa.
func _update_turn() -> void:
	var t := guide.next_turn() if guide != null else {}
	_turn_box.visible = not t.is_empty()
	if t.is_empty():
		return
	var side := int(t.side)
	var d := float(t.dist)
	if side == RoadNetwork.Turn.STRAIGHT:
		_turn_street.text = "até o destino"
		side = 9 if d < TURN_SOON else side
	elif d > TURN_SOON:
		_turn_street.text = "em frente"
		side = RoadNetwork.Turn.STRAIGHT
	else:
		_turn_street.text = String(t.street)
	_turn_dist.text = "AGORA" if d < 12.0 and side != 9 else ("%d m" % (roundi(d / 10.0) * 10) if d < 995.0 else ("%.1f km" % (d / 1000.0)).replace(".", ","))
	if side != _side:
		_side = side
		_arrow.queue_redraw()
	_turn_box.reset_size()
	_turn_box.position = Vector2(size.x - 330.0 - _turn_box.size.x, 40.0)


func _draw_arrow() -> void:
	var col := guide.color if guide != null else UITheme.ACCENT
	var c := _arrow.custom_minimum_size * 0.5
	if _side == 9:
		_arrow.draw_line(c + Vector2(-9, 19), c + Vector2(-9, -19), Color.WHITE, 4.0, true)
		_arrow.draw_colored_polygon(PackedVector2Array([c + Vector2(-7, -19), c + Vector2(17, -10), c + Vector2(-7, -1)]), col)
		return
	var stem := PackedVector2Array([c + Vector2(0, 20), c + Vector2(0, -8)])
	var tip := c + Vector2(0, -21)
	var way := Vector2.UP
	if _side == RoadNetwork.Turn.BACK:
		stem = PackedVector2Array([c + Vector2(11, 20), c + Vector2(11, -8), c + Vector2(7, -15), c + Vector2(0, -17), c + Vector2(-7, -15), c + Vector2(-11, -8), c + Vector2(-11, 4)])
		tip = c + Vector2(-11, 18)
		way = Vector2.DOWN
	elif _side != RoadNetwork.Turn.STRAIGHT:
		var s := float(_side)
		stem = PackedVector2Array([c + Vector2(-8 * s, 20), c + Vector2(-8 * s, -2), c + Vector2(-5 * s, -8), c + Vector2(5 * s, -9)])
		tip = c + Vector2(20 * s, -9)
		way = Vector2(s, 0)
	_arrow.draw_polyline(stem, col, 7.0, true)
	var across := Vector2(-way.y, way.x)
	_arrow.draw_colored_polygon(PackedVector2Array([tip, tip - way * 15.0 + across * 12.0, tip - way * 15.0 - across * 12.0]), col)


func _update_hints() -> void:
	_hints.visible = driving.hint_t > 0.0 and not _by_touch()
	if not _hints.visible:
		return
	_hints.modulate.a = clampf(driving.hint_t / 0.8, 0.0, 1.0)
	var moto := driving.car is Motorcycle
	if _device != InputConfig.last_device or _hints_kind != driving.car.kind:
		_device = InputConfig.last_device
		_hints_kind = driving.car.kind
		for c in _hints.get_children():
			c.queue_free()
		for pair: Array in [["drive_handbrake", "freio de trás" if moto else "freio de mão"], ["drive_siren", "sirene"], ["drive_horn", "buzina"], ["drive_camera", "câmera"],
				["drive_look_back", "olhar para trás"], ["interact", "descer"]]:
			if pair[0] == "drive_siren" and not driving.car.has_siren():
				continue
			var h := UITheme.hbox(7)
			var key := PanelContainer.new()
			key.add_theme_stylebox_override("panel", UITheme.box(UITheme.ACCENT, 4, 0, Vector2(8, 1)))
			key.add_child(UITheme.label(InputConfig.glyph(pair[0]), 17, UITheme.BG, UITheme.FONT_TITLE))
			h.add_child(key)
			h.add_child(UITheme.over_world(UITheme.label(pair[1], 18, UITheme.TEXT, UITheme.FONT_SEMIBOLD)))
			_hints.add_child(h)
	_hints.reset_size()
	_hints.position = Vector2((size.x - _hints.size.x) * 0.5, size.y - 62.0)


func _update_touch() -> void:
	if touch == null:
		return
	var car := driving.car
	var on := car != null and driving.is_driving()
	touch.set_mode("volante" if on else "a_pe")
	touch.set_label("interact", "DESCER" if on else "AGIR")
	if on:
		touch.set_shown("drive_siren", car.has_siren())
		touch.set_label("drive_brake", "FREIO" if car.speed > 0.5 else "RÉ")


# ------------------------------------------------------------------ desenho

func _draw_gauge() -> void:
	var car := driving.car
	if car == null:
		return
	var c := Vector2(SIZE.x * 0.5, RADIUS + 10.0)
	_gauge.draw_circle(c, RADIUS + 6.0, Color(0.04, 0.05, 0.07, 0.62))
	_gauge.draw_arc(c, RADIUS + 6.0, 0, TAU, 72, Color(1, 1, 1, 0.08), 1.5, true)
	# giro: trilho, faixa vermelha, marcas e ponteiro
	var red_from := 0.86
	_gauge.draw_arc(c, RADIUS - 6.0, START, START + SWEEP, 64, Color(1, 1, 1, 0.13), 7.0, true)
	_gauge.draw_arc(c, RADIUS - 6.0, START + SWEEP * red_from, START + SWEEP, 16, Color(UITheme.DANGER, 0.55), 7.0, true)
	var k := clampf(_rpm, 0.0, 1.0)
	var col := UITheme.ACCENT if k < red_from else UITheme.DANGER
	if k > 0.01:
		_gauge.draw_arc(c, RADIUS - 6.0, START, START + SWEEP * k, 48, col, 7.0, true)
	for i in 8:
		var a := START + SWEEP * i / 7.0
		var d := Vector2(cos(a), sin(a))
		_gauge.draw_line(c + d * (RADIUS - 16.0), c + d * (RADIUS - 22.0), Color(1, 1, 1, 0.35), 2.0, true)
	var tip := Vector2(cos(START + SWEEP * k), sin(START + SWEEP * k))
	_gauge.draw_line(c + tip * (RADIUS - 24.0), c + tip * (RADIUS - 1.0), Color.WHITE, 3.0, true)
	# velocidade e marcha
	_text(c + Vector2(0, 12), str(roundi(_speed)), 62, UITheme.TEXT, UITheme.FONT_TITLE)
	_text(c + Vector2(0, 36), "KM/H", 16, UITheme.MUTED, UITheme.FONT_TITLE)
	var gear := "R" if car.engine.gear < 0 else ("P" if not car.engine_on else str(car.engine.gear))
	_gauge.draw_circle(c + Vector2(0, 68), 17.0, Color(0, 0, 0, 0.55))
	_gauge.draw_arc(c + Vector2(0, 68), 17.0, 0, TAU, 32, Color(UITheme.TEAL, 0.9), 2.0, true)
	_text(c + Vector2(0, 76), gear, 23, UITheme.TEXT, UITheme.FONT_TITLE)
	# lataria e motor: só quando já apanhou
	var cond := car.condition / Vehicle.MAX_CONDITION
	if cond < 0.97:
		var bar := Rect2(c.x - 52.0, c.y + RADIUS + 14.0, 104.0, 6.0)
		_gauge.draw_rect(bar.grow(2.0), Color(0, 0, 0, 0.5))
		var tone := UITheme.POSITIVE if cond > 0.6 else (UITheme.ACCENT if cond > 0.3 else UITheme.DANGER)
		if cond <= 0.3:
			tone.a = 0.65 + 0.35 * sin(_time * 7.0)
		_gauge.draw_rect(Rect2(bar.position, Vector2(bar.size.x * cond, bar.size.y)), tone)


func _text(at: Vector2, text: String, fs: int, col: Color, font_path: String) -> void:
	var f := UITheme.font(font_path)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_gauge.draw_string(f, at + Vector2(-w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
