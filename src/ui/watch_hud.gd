class_name WatchHud
extends Control
## HUD da vigia (StoryWatch): as horas, um ponto por fato (cheio = anotado, risco = passou), a atenção de quem é
## observado e, com o olhar em cima do que interessa, as cantoneiras e o anel que se completa.

const PANEL := Vector2(330.0, 74.0)
const TOP := 34.0
const DOT := 7.0
const RING := 46.0

var director: MissionDirector

var _clock: Label
var _tag: Label
var _alert: Label
var _tip: Label


func setup(d: MissionDirector) -> void:
	director = d


func _ready() -> void:
	name = "Vigia"
	UITheme.fill(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag = UITheme.label("VIGIA", 19, UITheme.ACCENT, UITheme.FONT_TITLE)
	add_child(_tag)
	_clock = UITheme.label("", 34, UITheme.TEXT, UITheme.FONT_TITLE)
	add_child(_clock)
	_alert = UITheme.label("", 17, UITheme.MUTED, UITheme.FONT_SEMIBOLD)
	_alert.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_alert)
	_tip = UITheme.over_world(UITheme.label("", 22, UITheme.TEXT, UITheme.FONT_SEMIBOLD))
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_tip)
	visible = false


func _watch() -> StoryWatch:
	return director.watch if director != null and is_instance_valid(director.watch) else null


## Ventura está com o olhar no lugar vigiado? A HUD cala o resto: quem passa na frente e com quem dá para falar.
func is_looking() -> bool:
	var w := _watch()
	return visible and w != null and director.police.aiming and w.in_place()


func _process(_delta: float) -> void:
	var w := _watch()
	visible = w != null and w.is_running() and not DialogueManager.is_active()
	if not visible:
		return
	var r := _panel()
	_tag.position = r.position + Vector2(18, 10)
	_clock.text = w.clock()
	_clock.position = r.position + Vector2(18, 28)
	_alert.visible = w.noticed or w.wary > 0.02
	_alert.text = "PERCEBERAM VOCÊ" if w.noticed else "ATENÇÃO DELES"
	_alert.add_theme_color_override("font_color", UITheme.DANGER if w.noticed or w.wary > StoryWatch.WHISPER else UITheme.MUTED)
	_alert.position = Vector2(r.position.x, r.end.y + 16.0)
	_alert.size.x = r.size.x
	var open := w.facts().any(w.is_open)
	_tip.visible = w.in_place() and open and not director.police.aiming
	_tip.text = "Segure %s para observar" % InputConfig.glyph("aim") if InputConfig.last_device != "touch" else "Toque em OLHAR para observar"
	_tip.size.x = size.x
	_tip.position = Vector2(0, size.y - 236.0)
	queue_redraw()


func _panel() -> Rect2:
	return Rect2(Vector2((size.x - PANEL.x) * 0.5, TOP), PANEL)


func _draw() -> void:
	var w := _watch()
	if w == null:
		return
	var r := _panel()
	draw_style_box(UITheme.box(UITheme.PANEL, 6), r)
	var all := w.facts()
	for i in all.size():
		var f: Dictionary = all[i]
		var c := Vector2(r.end.x - 24.0 - (all.size() - 1 - i) * 30.0, r.get_center().y)
		if w.is_noted(f.id):
			draw_circle(c, DOT + 1.0, UITheme.POSITIVE)
		elif w.is_lost(f.id):
			draw_line(c - Vector2(DOT, 0), c + Vector2(DOT, 0), UITheme.MUTED, 3.0)
		else:
			draw_arc(c, DOT, 0.0, TAU, 24, UITheme.ACCENT if w.is_open(f) else Color(1, 1, 1, 0.35), 2.5, true)
	if _alert.visible:
		var bar := Rect2(r.position.x, r.end.y + 8.0, r.size.x, 5.0)
		draw_rect(bar, Color(0, 0, 0, 0.5))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * (1.0 if w.noticed else w.wary), bar.size.y)),
			UITheme.DANGER if w.noticed or w.wary > StoryWatch.WHISPER else UITheme.TEXT)
	if is_looking():
		_draw_subjects(w)


## O que há para observar agora, na tela.
func _draw_subjects(w: StoryWatch) -> void:
	var cam := WorldRegistry.camera
	if cam == null:
		return
	var inv := get_global_transform_with_canvas().affine_inverse()
	for f: Dictionary in w.facts():
		if not w.is_open(f):
			continue
		var p := w.point_of(f)
		if cam.is_position_behind(p):
			continue
		var c := inv * cam.unproject_position(p)
		var on: bool = w.focus == f.id
		var col := UITheme.ACCENT if on else Color(1, 1, 1, 0.7)
		for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			var k := c + q * RING * 1.15
			for s: Array in [[4.0, Color(0, 0, 0, 0.4)], [2.0, col]]:
				draw_line(k, k - Vector2(q.x * 14.0, 0), s[1], s[0])
				draw_line(k, k - Vector2(0, q.y * 14.0), s[1], s[0])
		var part := w.progress(f)
		if part > 0.0:
			draw_arc(c, RING, -PI * 0.5, -PI * 0.5 + TAU * part, 48, Color(0, 0, 0, 0.45), 8.0, true)
			draw_arc(c, RING, -PI * 0.5, -PI * 0.5 + TAU * part, 48, col, 5.0, true)
