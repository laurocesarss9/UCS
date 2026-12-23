class_name PoliceHud
extends Control
## HUD do trabalho policial: o chamado da Central (oferta e andamento), quem está sendo observado
## (roupa, distância e o verbo do botão), a perseguição (distância, fôlego de quem foge, tempo de
## busca), a plateia em volta e quem está sob custódia. Só lê o PoliceDirector; não decide nada.

const ORDER_LABELS := {"Segurar": "SEGURAR", "Mandar parar": "PARAR", "Conversar": "CONVERSAR", "Se anunciar": "ANUNCIAR",
	"Larga a arma!": "LARGA!"}
const STATUS_LOW := -132.0
const STATUS_ABOVE_STICK := -350.0

var director: PoliceDirector
var touch: TouchControls               # o rótulo do botão de ordem acompanha a situação

var _card: PanelContainer
var _card_title: Label
var _card_text: Label
var _card_hint: HBoxContainer
var _card_key: Label
var _card_verb: Label
var _crowd_box: PanelContainer
var _crowd_text: Label
var _film_text: Label
var _call: PanelContainer
var _call_title: Label
var _call_text: Label
var _call_info: Label
var _call_hint: HBoxContainer
var _call_key: Label
var _call_verb: Label
var _call_bar: ProgressBar
var _status: PanelContainer
var _status_title: Label
var _status_text: Label
var _chase: PanelContainer
var _chase_title: Label
var _chase_text: Label
var _chase_bar: ProgressBar
var _chase_note: Label
var _chase_hint: HBoxContainer
var _chase_key: Label
var _chase_verb: Label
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
	_build_call()
	_build_card()
	_build_crowd()
	_build_status()
	_build_chase()


func _build_call() -> void:
	_call = UITheme.panel(Vector2(430, 0), UITheme.PANEL, 16)
	UITheme.anchor(_call, Control.PRESET_TOP_LEFT, Vector2(36, 34))
	add_child(_call)
	var v := UITheme.vbox(4)
	_call.add_child(v)
	var head := UITheme.hbox(10)
	head.add_child(UITheme.accent_bar(5, 22))
	_call_title = UITheme.label("", 19, UITheme.ACCENT, UITheme.FONT_TITLE)
	head.add_child(_call_title)
	v.add_child(head)
	_call_text = UITheme.label("", 22, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	_call_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_call_text.custom_minimum_size.x = 400
	v.add_child(_call_text)
	_call_info = UITheme.label("", 18, UITheme.MUTED)
	v.add_child(_call_info)
	_call_hint = UITheme.hbox(10)
	_call_hint.add_child(_key_box("T"))
	_call_key = _call_hint.get_child(0).get_child(0)
	_call_verb = UITheme.label("", 20, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	_call_hint.add_child(_call_verb)
	v.add_child(_call_hint)
	_call_bar = ProgressBar.new()
	_call_bar.show_percentage = false
	_call_bar.custom_minimum_size = Vector2(400, 5)
	_call_bar.max_value = 1.0
	_call_bar.step = 0.001
	_call_bar.add_theme_stylebox_override("background", UITheme.box(Color(0, 0, 0, 0.5), 2))
	_call_bar.add_theme_stylebox_override("fill", UITheme.box(UITheme.ACCENT, 2))
	v.add_child(_call_bar)
	_call.visible = false


func _key_box(text: String) -> PanelContainer:
	var key := PanelContainer.new()
	key.add_theme_stylebox_override("panel", UITheme.box(UITheme.ACCENT, 4, 0, Vector2(8, 1)))
	key.add_child(UITheme.label(text, 19, UITheme.BG, UITheme.FONT_TITLE))
	return key


func _build_card() -> void:
	_card = UITheme.panel(Vector2(330, 0), Color(0.05, 0.06, 0.08, 0.8), 12)
	add_child(_card)
	# à direita de quem é observado, sem encostar nos avisos quando a tela é estreita
	var place := func() -> void: UITheme.anchor(_card, Control.PRESET_CENTER, Vector2(minf(400.0, size.x * 0.5 - 480.0), 60))
	resized.connect(place)
	place.call()
	var v := UITheme.vbox(3)
	_card.add_child(v)
	_card_title = UITheme.label("", 22, UITheme.TEXT, UITheme.FONT_TITLE)
	v.add_child(_card_title)
	_card_text = UITheme.label("", 19, UITheme.TEXT.darkened(0.12))
	_card_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_text.custom_minimum_size.x = 306
	v.add_child(_card_text)
	_card_hint = UITheme.hbox(10)
	_card_hint.add_child(_key_box("Q"))
	_card_key = _card_hint.get_child(0).get_child(0)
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
	UITheme.anchor(_status, Control.PRESET_BOTTOM_LEFT, Vector2(36, STATUS_LOW))
	add_child(_status)
	var v := UITheme.vbox(2)
	_status.add_child(v)
	_status_title = UITheme.label("", 20, UITheme.ACCENT, UITheme.FONT_TITLE)
	v.add_child(_status_title)
	_status_text = UITheme.label("", 18, UITheme.TEXT)
	_status_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_text.custom_minimum_size.x = 276
	v.add_child(_status_text)
	_status.visible = false


func _build_chase() -> void:
	_chase = UITheme.panel(Vector2(460, 0), Color(0.05, 0.06, 0.08, 0.8), 14)
	UITheme.anchor(_chase, Control.PRESET_CENTER_TOP, Vector2(0, 34))
	add_child(_chase)
	var v := UITheme.vbox(5)
	_chase.add_child(v)
	var head := UITheme.hbox(10)
	head.add_child(UITheme.accent_bar(5, 22))
	_chase_title = UITheme.label("", 21, UITheme.DANGER, UITheme.FONT_TITLE)
	head.add_child(_chase_title)
	v.add_child(head)
	_chase_text = UITheme.label("", 20, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	_chase_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chase_text.custom_minimum_size.x = 430
	v.add_child(_chase_text)
	_chase_bar = ProgressBar.new()
	_chase_bar.show_percentage = false
	_chase_bar.custom_minimum_size = Vector2(430, 6)
	_chase_bar.max_value = 1.0
	_chase_bar.step = 0.001
	_chase_bar.add_theme_stylebox_override("background", UITheme.box(Color(0, 0, 0, 0.5), 2))
	_chase_bar.add_theme_stylebox_override("fill", UITheme.box(UITheme.DANGER, 2))
	v.add_child(_chase_bar)
	_chase_note = UITheme.label("", 17, UITheme.MUTED)
	v.add_child(_chase_note)
	_chase_hint = UITheme.hbox(10)
	_chase_hint.add_child(_key_box("Q"))
	_chase_key = _chase_hint.get_child(0).get_child(0)
	_chase_verb = UITheme.label("", 20, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	_chase_hint.add_child(_chase_verb)
	v.add_child(_chase_hint)
	_chase.visible = false


func _process(delta: float) -> void:
	if director == null or not is_visible_in_tree():
		return
	_time += delta
	_reticle.queue_redraw()
	_update_call()
	_update_card()
	_update_chase()
	_update_crowd()
	_update_status()
	if touch != null:
		var verb := director.order_verb()
		touch.set_label("order", ORDER_LABELS.get(verb, "ABORDAR"))


## Perseguição: quanto falta alcançar e quanto fôlego a pessoa ainda tem; na busca, quem procurar
## e o tempo que resta.
func _update_chase() -> void:
	var c := director.road.chase()
	if c != null:
		_show_car_chase(c)
		return
	var p := director.pursuit
	_chase.visible = p != null and p.phase in [Pursuit.Phase.RUN, Pursuit.Phase.SEARCH]
	if not _chase.visible:
		return
	var searching := p.phase == Pursuit.Phase.SEARCH
	var verb := p.verb()
	if searching:
		_chase_title.text = "PERDEU DE VISTA"
		_chase_text.text = "Procure %s" % p.description()
		_chase_bar.value = 1.0 - clampf(p.search_time / Pursuit.SEARCH_TIME, 0.0, 1.0)
		_chase_note.text = "Quem estava na rua pode ter visto. Chegando devagar, a pessoa não percebe."
	else:
		_chase_title.text = "PERSEGUIÇÃO · %d m" % int(p.distance())
		_chase_bar.value = p.runner.breath
		_chase_note.text = "Fôlego de quem foge" if not p.runner.is_spent() else "Sem fôlego"
	_chase_text.visible = searching
	_chase_hint.visible = verb != ""
	_chase_key.text = InputConfig.glyph("order")
	_chase_verb.text = verb
	_chase_verb.modulate.a = 1.0 if p.can_shout() or verb == "Segurar" else 0.5


## De carro: a que distância ele vai e o quanto o cerco já apertou; na busca, que carro procurar e o tempo que resta.
func _show_car_chase(c: CarChase) -> void:
	_chase.visible = c.phase in [CarChase.Phase.RUN, CarChase.Phase.SEARCH]
	if not _chase.visible:
		return
	var searching := c.phase == CarChase.Phase.SEARCH
	_chase_text.visible = searching
	if searching:
		_chase_title.text = "PERDEU DE VISTA"
		_chase_text.text = "Procure %s, placa %s" % [c.file.words().um_carro, c.file.plate]
		_chase_bar.value = 1.0 - clampf(c.search_time / CarChase.SEARCH_TIME, 0.0, 1.0)
		_chase_note.text = "De sirene ligada, quem se escondeu ouve você chegar"
	else:
		_chase_title.text = "PERSEGUIÇÃO · %d m" % int(c.gap())
		_chase_bar.value = c.pressure
		if c.quitting > 0.0:
			_chase_note.text = "Sirene desligada: desistindo em %d" % ceili(maxf(CarChase.QUIT - c.quitting, 0.0))
		else:
			_chase_note.text = "Cerco: fique perto e não perca de vista" if c.is_seen() else "Fora de vista"
	var verb := c.verb()
	_chase_hint.visible = verb != ""
	_chase_key.text = InputConfig.glyph("drive_order")
	_chase_verb.text = verb
	_chase_verb.modulate.a = 1.0 if c.can_shout() else 0.5


## Chamado oferecido (com o tempo que resta para atender) ou em andamento.
func _update_call() -> void:
	var c := director.calls
	var s := c.scene
	_call.visible = s != null and director.active and not MissionManager.is_active()
	if not _call.visible:
		return
	var offer := c.state == CallDirector.State.OFFER
	_call_title.text = "%s · %s" % ["CENTRAL" if offer else "CHAMADO", CallBook.title(s.kind).to_upper()]
	_call_text.text = String(s.words.rua) if offer else c.status_text()
	var target: Vector3 = WorldRegistry.markers.chamado.position if WorldRegistry.markers.has("chamado") else s.place
	var d := director.player.global_position.distance_to(target)
	if WorldRegistry.markers.has("chamado") and String(WorldRegistry.markers.chamado.kind) == "area" \
			and d < float(WorldRegistry.markers.chamado.radius):
		_call_info.text = "Você está na área da busca"
	else:
		_call_info.text = "%d m · %s" % [int(d), String(s.words.rua)] if not offer else "%d m daqui" % int(d)
	var verb := "Atender" if offer else s.radio_text()
	_call_hint.visible = true
	_call_key.text = InputConfig.glyph("radio")
	_call_verb.text = verb if verb != "" else "Segurar para desistir"
	_call_verb.modulate.a = 1.0 if verb != "" else 0.55
	_call_bar.visible = offer or c.hold > 0.0
	_call_bar.value = c.time_left / CallDirector.OFFER_TIME if offer else maxf(c.hold, 0.0)


func _update_card() -> void:
	var t := director.target
	var novice := GameState.service_total("abordagens") < PoliceDirector.HINTS
	var verb := director.order_verb()
	var on := t != null and is_instance_valid(t) and director.can_act() and (director.aiming or (novice and verb != ""))
	if director.gunplay.drawn or director.confrontation != null:
		on = false
	if director.encounter != null and verb == "" or director.pursuit != null and not director.aiming:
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
	_crowd_box.visible = w.count > 0 and not _chase.visible      # os dois ficam no mesmo lugar, e a perseguição tem a vez
	if not _crowd_box.visible:
		return
	_crowd_text.text = "1 pessoa olhando" if w.count == 1 else "%d pessoas olhando" % w.count
	_film_text.visible = w.filming > 0
	_film_text.text = "● %d filmando" % w.filming
	_film_text.modulate.a = 0.65 + 0.35 * sin(_time * 4.0)


func _update_status() -> void:
	var c := director.custody
	var a := director.road.accident
	var crash := director.road.crash.status_text() if director.road.crash != null else ""
	var stop := director.road.stop.status_text() if director.road.stop != null else ""
	_status.visible = c != null or a != null or crash != "" or stop != ""
	if not _status.visible:
		return
	place_status()
	if crash != "":
		_status_title.text = "BATIDA"
		_status_text.text = crash
		return
	if stop != "" and c == null:
		_status_title.text = "PARADA · " + director.road.stop.file.plate
		_status_text.text = stop
		return
	if a != null:
		_status_title.text = "ATROPELAMENTO"
		_status_text.text = a.status_text()
		return
	_status_title.text = "SOB CUSTÓDIA · %s" % c.person.first_name.to_upper()
	if c.support == null:
		_status_text.text = "Pedindo apoio pelo rádio..."
	elif c.support.is_ready():
		_status_text.text = "Leve até %s, na %s" % [c.support.officer_name, c.support.street]
	else:
		_status_text.text = "Viatura a caminho da %s" % c.support.street


func fills_top() -> bool:
	return _chase.visible


## No toque, o canto de baixo é do joystick: a custódia fica acima dele.
func place_status() -> void:
	var low := STATUS_LOW if touch == null or not touch.visible else STATUS_ABOVE_STICK
	if _status.offset_bottom != low:
		UITheme.anchor(_status, Control.PRESET_BOTTOM_LEFT, Vector2(36, low))


## Observando: ponto no centro e cantoneiras em volta de quem está na mira do olhar.
func _draw_reticle() -> void:
	if not director.aiming or director.gunplay.drawn:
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
