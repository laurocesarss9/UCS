class_name RoadHud
extends Control
## O trânsito visto pela polícia: cantoneiras em volta do carro que está na mira de uma ordem de encostar, com modelo,
## cor, placa e o que se sabe dele; e um aviso sobre quem Ventura viu errar. Só lê o RoadDuty; não decide nada.

const TAG_WIDTH := 250.0
const EDGE := 26.0
const FAR := 70.0                         # além disso, quem foi visto errando não leva aviso (m)
const FADE := 7.0

var road: RoadDuty
var touch: TouchControls
var cinematic := false

var _marks: Control
var _tag: PanelContainer
var _name: Label
var _plate: Label
var _fault: Label
var _record: Label
var _hint: HBoxContainer
var _key: Label
var _verb: Label
var _shown := 0.0                         # 0 a 1: aparece e some sem piscar


func setup(d: PoliceDirector) -> void:
	road = d.road
	road.watch.noticed.connect(func(_c: TrafficCar, _h: Motorist.Habit) -> void: AudioManager.play_ui("anotar"))


func _ready() -> void:
	name = "Transito"
	UITheme.fill(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks = Control.new()
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UITheme.fill(_marks)
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	_tag = UITheme.panel(Vector2(TAG_WIDTH, 0), Color(0.05, 0.06, 0.08, 0.8), 10)
	add_child(_tag)
	var v := UITheme.vbox(2)
	_tag.add_child(v)
	var head := UITheme.hbox(10)
	_name = UITheme.label("", 20, UITheme.TEXT, UITheme.FONT_TITLE)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_name)
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", UITheme.box(Color(0.92, 0.93, 0.95), 3, 0, Vector2(6, 0)))
	_plate = UITheme.label("", 17, Color(0.08, 0.09, 0.12), UITheme.FONT_TITLE)
	plate.add_child(_plate)
	head.add_child(plate)
	v.add_child(head)
	_fault = UITheme.label("", 18, UITheme.ACCENT, UITheme.FONT_SEMIBOLD)
	v.add_child(_fault)
	_record = UITheme.label("", 17, UITheme.MUTED, UITheme.FONT_SEMIBOLD)
	v.add_child(_record)
	_hint = UITheme.hbox(9)
	var key := PanelContainer.new()
	key.add_theme_stylebox_override("panel", UITheme.box(UITheme.ACCENT, 4, 0, Vector2(8, 1)))
	_key = UITheme.label("Q", 17, UITheme.BG, UITheme.FONT_TITLE)
	key.add_child(_key)
	_hint.add_child(key)
	_verb = UITheme.label("", 19, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	_hint.add_child(_verb)
	v.add_child(_hint)
	_tag.visible = false


## Quem leva as cantoneiras agora: o carro que está sendo parado ou o alvo de uma ordem.
func subject() -> TrafficCar:
	if road == null or cinematic or road.watch.patrol_car() == null:
		return null
	var chase := road.chase()
	if chase != null:
		return chase.other if chase.phase == CarChase.Phase.RUN and chase.is_seen() else null
	if road.stop != null:
		return road.stop.other if road.stop.phase == TrafficStop.Phase.ORDERED else null
	return road.watch.target if road.director.is_idle() else null


func _process(delta: float) -> void:
	if road == null:
		return
	_update_touch()
	var c := subject()
	_shown = move_toward(_shown, 1.0 if c != null else 0.0, delta * FADE)
	_marks.queue_redraw()
	_tag.visible = c != null
	if c == null:
		return
	_tag.modulate.a = _shown
	var stop := road.stop
	var words := VehicleCatalog.describe(c.kind, c.body.paint)
	_name.text = words.to_upper()
	_plate.text = VehicleCatalog.plate_text(c.body.plate)
	var habit := stop.habit if stop != null else road.watch.fault_of(c)
	var fled := stop != null and stop.fled
	_fault.visible = fled or habit != Motorist.Habit.NONE
	_fault.text = String(PoliceText.node("transito/fuga/titulo")) if fled else CarFile.habit_text(habit, "titulo")
	_fault.add_theme_color_override("font_color", UITheme.DANGER if fled else UITheme.ACCENT)
	var record := stop.record_text() if stop != null else ""
	_record.visible = record != ""
	_record.text = record
	_record.add_theme_color_override("font_color", UITheme.DANGER if stop != null and stop.file.complaint != "" else UITheme.MUTED)
	var verb := road.verb()
	_hint.visible = verb != "" and not _by_touch() and road.chase() == null      # na perseguição, a tecla fica no painel dela
	_key.text = InputConfig.glyph("drive_order")
	_verb.text = verb
	_place_tag(c)


func _by_touch() -> bool:
	return touch != null and touch.visible


func _update_touch() -> void:
	if touch == null:
		return
	var verb := road.verb() if road.watch.patrol_car() != null and not cinematic else ""
	touch.set_shown("drive_order", verb != "")
	touch.set_label("drive_order", "PARAR" if road.chase() != null else "ENCOSTAR")


## Acima do carro; sem espaço, encostada na borda da tela.
func _place_tag(c: TrafficCar) -> void:
	_tag.reset_size()
	var r := box_of(c)
	if not r.has_area():
		_tag.visible = false
		return
	var at := Vector2(r.get_center().x - _tag.size.x * 0.5, r.position.y - _tag.size.y - 16.0)
	_tag.position = at.clamp(Vector2(EDGE, 150.0), size - _tag.size - Vector2(EDGE, 280.0))


## O retângulo que o carro ocupa na tela (vazio se está atrás da câmera).
func box_of(c: TrafficCar) -> Rect2:
	var cam := WorldRegistry.camera
	if cam == null or cam.is_position_behind(c.position()):
		return Rect2()
	var inv := get_global_transform_with_canvas().affine_inverse()
	var tall := VehicleCatalog.half_size(c.kind).y * 2.0
	var out := Rect2()
	for i in 8:
		var p := c.transform() * Vector3(c.half.x * (1.0 if i & 1 else -1.0), tall if i & 2 else 0.1, c.half.y * (1.0 if i & 4 else -1.0))
		if cam.is_position_behind(p):
			return Rect2()
		var q := inv * cam.unproject_position(p)
		out = Rect2(q, Vector2.ZERO) if i == 0 else out.expand(q)
	return out


func _draw_marks() -> void:
	if road == null or cinematic:
		return
	var c := subject()
	if c != null:
		var col := UITheme.ACCENT if road.watch.fault_of(c) != Motorist.Habit.NONE or road.stop != null else Color(1, 1, 1, 0.8)
		_draw_corners(box_of(c).grow(7.0), UITheme.DANGER if road.chase() != null else col)
	if road.watch.patrol_car() == null or road.stop != null:
		return
	for o: TrafficCar in road.watch.noted:
		if o == c or o.position().distance_to(road.director.player.global_position) > FAR:
			continue
		var r := box_of(o)
		if r.has_area() and Rect2(Vector2.ZERO, size).has_point(r.get_center()):
			_draw_note(Vector2(r.get_center().x, r.position.y - 14.0), CarFile.habit_text(road.watch.fault_of(o), "titulo"))


func _draw_corners(r: Rect2, col: Color) -> void:
	if not r.has_area():
		return
	var l := clampf(minf(r.size.x, r.size.y) * 0.24, 8.0, 30.0)
	for q: Array in [[r.position, 1, 1], [Vector2(r.end.x, r.position.y), -1, 1], [Vector2(r.position.x, r.end.y), 1, -1], [r.end, -1, -1]]:
		var p: Vector2 = q[0]
		for w: Array in [[5.0, Color(0, 0, 0, 0.4 * _shown)], [2.5, Color(col, 0.95 * _shown)]]:
			_marks.draw_line(p, p + Vector2(l * float(q[1]), 0), w[1], w[0])
			_marks.draw_line(p, p + Vector2(0, l * float(q[2])), w[1], w[0])


func _draw_note(at: Vector2, text: String) -> void:
	var f := UITheme.font(UITheme.FONT_SEMIBOLD)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	_marks.draw_rect(Rect2(at.x - w * 0.5 - 9.0, at.y - 24.0, w + 18.0, 25.0), Color(0.05, 0.06, 0.08, 0.72))
	_marks.draw_string(f, Vector2(at.x - w * 0.5, at.y - 6.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UITheme.ACCENT)
	_marks.draw_colored_polygon(PackedVector2Array([at + Vector2(-7, 1), at + Vector2(7, 1), at + Vector2(0, 10)]), Color(UITheme.ACCENT, 0.9))
