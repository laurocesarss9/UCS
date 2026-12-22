class_name StruggleHud
extends Control
## A barra da disputa (Struggle): marcador, faixa, acertos e trancos, e os dois comandos. Aparece
## também durante a conversa, por cima da faixa de cinema. Na tela de toque, tocar em qualquer lugar
## segura; o botão redondo fala com calma.

const BAR := Vector2(560, 20)
const TALK_RADIUS := 74.0
const ABOVE_CAPTION := 300.0       # a barra fica acima da legenda da fala, mesmo com duas linhas

var director: PoliceDirector

var _title: Label
var _hold_key: Label
var _talk_key: Label
var _talk_box: HBoxContainer
var _hold_box: HBoxContainer
var _touch_label: Label


func setup(d: PoliceDirector) -> void:
	director = d


func _ready() -> void:
	name = "Disputa"
	UITheme.fill(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = UITheme.title("", 30, UITheme.TEXT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_title)
	_hold_box = _hint("Segurar na faixa")
	_hold_key = _hold_box.get_child(0).get_child(0)
	_talk_box = _hint("Falar com calma")
	_talk_key = _talk_box.get_child(0).get_child(0)
	_touch_label = UITheme.label("FALAR", 22, UITheme.TEXT, UITheme.FONT_TITLE)
	_touch_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_touch_label)
	visible = false


func _hint(text: String) -> HBoxContainer:
	var h := UITheme.hbox(10)
	var key := PanelContainer.new()
	key.add_theme_stylebox_override("panel", UITheme.box(UITheme.ACCENT, 4, 0, Vector2(8, 1)))
	key.add_child(UITheme.label("E", 19, UITheme.BG, UITheme.FONT_TITLE))
	h.add_child(key)
	h.add_child(UITheme.label(text, 20, UITheme.TEXT, UITheme.FONT_SEMIBOLD))
	add_child(h)
	return h


func _process(_delta: float) -> void:
	var s := director.struggle if director != null else null
	visible = s != null and not s.over
	if not visible:
		return
	var c := _center()
	var touch := InputConfig.last_device == "touch"
	_title.text = "ELA RESISTE" if s.person.gender == "f" else "ELE RESISTE"
	_title.size.x = BAR.x
	_title.position = c + Vector2(-BAR.x * 0.5, -86)
	_hold_key.text = InputConfig.glyph("interact")
	_talk_key.text = InputConfig.glyph("order")
	_hold_box.visible = not touch
	_talk_box.visible = not touch
	_hold_box.position = c + Vector2(-BAR.x * 0.5, 34)
	_talk_box.position = c + Vector2(BAR.x * 0.5 - _talk_box.size.x, 34)
	_talk_box.modulate.a = 1.0 if s.calm_wait <= 0.0 else 0.4
	_touch_label.visible = touch
	if touch:
		var t := _talk_center()
		_touch_label.size = Vector2(TALK_RADIUS * 2.0, 30)
		_touch_label.position = t - Vector2(TALK_RADIUS, 15)
		_touch_label.modulate.a = 1.0 if s.calm_wait <= 0.0 else 0.4
		var xf := get_global_transform_with_canvas()
		s.talk_rect = Rect2(xf * (t - Vector2.ONE * TALK_RADIUS), xf.basis_xform(Vector2.ONE * TALK_RADIUS * 2.0))
	else:
		s.talk_rect = Rect2()
	queue_redraw()


func _center() -> Vector2:
	return Vector2(size.x * 0.5, size.y - ABOVE_CAPTION)


func _talk_center() -> Vector2:
	return Vector2(size.x - 190.0, size.y - 220.0)


func _draw() -> void:
	var s := director.struggle if director != null else null
	if s == null:
		return
	var c := _center()
	var r := Rect2(c - BAR * 0.5, BAR)
	draw_rect(r.grow(10.0), Color(0.05, 0.06, 0.08, 0.82))
	draw_rect(r, Color(1, 1, 1, 0.12))
	var zone := Rect2(r.position + Vector2((s.zone - s.width * 0.5) * BAR.x, 0), Vector2(s.width * BAR.x, BAR.y))
	draw_rect(zone, Color(UITheme.POSITIVE, 0.85 if s.in_zone() else 0.5))
	var x := r.position.x + s.marker * BAR.x
	draw_rect(Rect2(x - 3.0, r.position.y - 7.0, 6.0, BAR.y + 14.0), UITheme.TEXT)
	if s.flash > 0.0:
		draw_rect(r.grow(10.0), Color(UITheme.POSITIVE if s.last_hit else UITheme.DANGER, 0.35 * s.flash))
	# acertos à esquerda, trancos à direita
	for i in Struggle.NEED:
		var p := r.position + Vector2(8.0 + i * 24.0, -24.0)
		draw_circle(p, 7.0, UITheme.POSITIVE if i < s.hits else Color(1, 1, 1, 0.22))
	for i in Struggle.MISSES:
		var p := Vector2(r.end.x - 8.0 - i * 24.0, r.position.y - 24.0)
		draw_circle(p, 7.0, UITheme.DANGER if i < s.misses else Color(1, 1, 1, 0.22))
	if InputConfig.last_device == "touch":
		draw_circle(_talk_center(), TALK_RADIUS, Color(0.05, 0.06, 0.08, 0.7))
		draw_arc(_talk_center(), TALK_RADIUS, 0.0, TAU, 48, Color(UITheme.ACCENT, 0.9 if s.calm_wait <= 0.0 else 0.35), 3.0, true)
