class_name PoliceHud
extends Control
## HUD do trabalho policial: quem está sendo observado (roupa, distância e o verbo do botão), a
## plateia em volta e quem está sob custódia. Só lê o PoliceDirector; não decide nada.

var director: PoliceDirector

var _card: PanelContainer
var _card_title: Label
var _card_text: Label
var _card_hint: HBoxContainer
var _card_key: Label
var _card_verb: Label
var _crowd_box: PanelContainer
var _crowd_text: Label
var _film_text: Label
var _status: PanelContainer
var _status_title: Label
var _status_text: Label
var _reticle: Control
var _time := 0.0


func setup(d: PoliceDirector) -> void:
	director = d


func _ready() -> void:
	name = "Policial"
	UITheme.fill(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reticle = Control.new()
	_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UITheme.fill(_reticle)
	_reticle.draw.connect(_draw_reticle)
	add_child(_reticle)
	_build_card()
	_build_crowd()
	_build_status()


func _build_card() -> void:
	_card = UITheme.panel(Vector2(330, 0), Color(0.05, 0.06, 0.08, 0.8), 12)
	UITheme.anchor(_card, Control.PRESET_CENTER, Vector2(400, 60))
	add_child(_card)
	var v := UITheme.vbox(3)
	_card.add_child(v)
	_card_title = UITheme.label("", 22, UITheme.TEXT, UITheme.FONT_TITLE)
	v.add_child(_card_title)
	_card_text = UITheme.label("", 19, UITheme.TEXT.darkened(0.12))
	_card_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_text.custom_minimum_size.x = 306
	v.add_child(_card_text)
	_card_hint = UITheme.hbox(10)
	var key := PanelContainer.new()
	key.add_theme_stylebox_override("panel", UITheme.box(UITheme.ACCENT, 4, 0, Vector2(8, 1)))
	_card_key = UITheme.label("Q", 19, UITheme.BG, UITheme.FONT_TITLE)
	key.add_child(_card_key)
	_card_hint.add_child(key)
	_card_verb = UITheme.label("", 20, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	_card_hint.add_child(_card_verb)
	v.add_child(_card_hint)
	_card.visible = false


func _build_crowd() -> void:
	_crowd_box = UITheme.panel(Vector2.ZERO, Color(0.05, 0.06, 0.08, 0.72), 10)
	UITheme.anchor(_crowd_box, Control.PRESET_CENTER_TOP, Vector2(0, 34))
	add_child(_crowd_box)
	var h := UITheme.hbox(14)
	_crowd_box.add_child(h)
	_crowd_text = UITheme.label("", 20, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	h.add_child(_crowd_text)
	_film_text = UITheme.label("", 20, UITheme.DANGER, UITheme.FONT_SEMIBOLD)
	h.add_child(_film_text)
	_crowd_box.visible = false


func _build_status() -> void:
	_status = UITheme.panel(Vector2(300, 0), Color(0.05, 0.06, 0.08, 0.78), 12)
	UITheme.anchor(_status, Control.PRESET_BOTTOM_LEFT, Vector2(36, -132))
	add_child(_status)
	var v := UITheme.vbox(2)
	_status.add_child(v)
	_status_title = UITheme.label("", 20, UITheme.ACCENT, UITheme.FONT_TITLE)
	v.add_child(_status_title)
	_status_text = UITheme.label("", 18, UITheme.TEXT)
	v.add_child(_status_text)
	_status.visible = false


func _process(delta: float) -> void:
	if director == null or not is_visible_in_tree():
		return
	_time += delta
	_reticle.queue_redraw()
	_update_card()
	_update_crowd()
	_update_status()


func _update_card() -> void:
	var t := director.target
	var novice := GameState.service_total("abordagens") < PoliceDirector.HINTS
	var verb := director.order_verb()
	var on := t != null and is_instance_valid(t) and director.can_act() and (director.aiming or (novice and verb != ""))
	if director.encounter != null and verb == "":
		on = false
	_card.visible = on
	if not on:
		return
	var a := t.rig.appearance
	var person := t.person
	var title := person.label() if person != null else ("Mulher" if Appearance.gender_of(a, t.person_seed) == "f" else "Homem")
	var d := director.player.global_position.distance_to(t.global_position)
	_card_title.text = "%s · %d m" % [title.to_upper(), int(d)]
	_card_text.text = Descriptor.short_text(a).left(1).to_upper() + Descriptor.short_text(a).substr(1)
	_card_text.visible = director.aiming
	_card_hint.visible = verb != ""
	_card_key.text = InputConfig.glyph("order")
	_card_verb.text = verb


func _update_crowd() -> void:
	var w := director.witnesses
	_crowd_box.visible = w.count > 0
	if w.count == 0:
		return
	_crowd_text.text = "1 pessoa olhando" if w.count == 1 else "%d pessoas olhando" % w.count
	_film_text.visible = w.filming > 0
	_film_text.text = "● %d filmando" % w.filming
	_film_text.modulate.a = 0.65 + 0.35 * sin(_time * 4.0)


func _update_status() -> void:
	var c := director.custody
	_status.visible = c != null
	if c == null:
		return
	_status_title.text = "SOB CUSTÓDIA · %s" % c.person.first_name.to_upper()
	if c.support == null:
		_status_text.text = "Pedindo apoio pelo rádio..."
	elif c.support.is_ready():
		_status_text.text = "Leve até %s, na %s" % [c.support.officer_name, c.support.street]
	else:
		_status_text.text = "Viatura a caminho da %s" % c.support.street


## Observando: ponto no centro e cantoneiras em volta de quem está na mira do olhar.
func _draw_reticle() -> void:
	if not director.aiming:
		return
	var c := _reticle.size * 0.5
	var col := UITheme.ACCENT if director.target != null else Color(1, 1, 1, 0.75)
	_reticle.draw_circle(c, 5.0, Color(0, 0, 0, 0.45))
	_reticle.draw_circle(c, 3.0, col)
	var t := director.target
	var cam := WorldRegistry.camera
	if t == null or not is_instance_valid(t) or cam == null or cam.is_position_behind(t.global_position):
		return
	var inv := _reticle.get_global_transform_with_canvas().affine_inverse()
	var top := inv * cam.unproject_position(t.head_position() + Vector3(0, 0.28, 0))
	var bottom := inv * cam.unproject_position(t.global_position)
	var h := maxf(bottom.y - top.y, 30.0)
	var hw := h * 0.24
	var x := (top.x + bottom.x) * 0.5
	var r := Rect2(x - hw, top.y, hw * 2.0, h)
	var l := minf(h * 0.12, 26.0)
	for q: Array in [[r.position, 1, 1], [Vector2(r.end.x, r.position.y), -1, 1], [Vector2(r.position.x, r.end.y), 1, -1], [r.end, -1, -1]]:
		var p: Vector2 = q[0]
		for w: Array in [[4.0, Color(0, 0, 0, 0.4)], [2.0, Color(col, 0.9)]]:
			_reticle.draw_line(p, p + Vector2(l * float(q[1]), 0), w[1], w[0])
			_reticle.draw_line(p, p + Vector2(0, l * float(q[2])), w[1], w[0])
