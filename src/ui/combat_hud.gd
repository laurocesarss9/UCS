class_name CombatHud
extends Control
## HUD do confronto: mira que abre e fecha com a precisão, munição, de onde veio o tiro, vida baixa,
## a tensão do impasse (que continua na tela durante a conversa), quem ainda está de pé e quanto cada
## vigia já desconfia. Só lê o PoliceDirector; não decide nada.

const HIT_TIME := 1.3
const LOW_HEALTH := 38.0

var director: PoliceDirector
var touch: TouchControls
var cinematic := false                 # conversa ou cinemática: só a tensão fica

var _fight: Confrontation
var _draw_area: Control
var _vignette: TextureRect
var _panel: PanelContainer
var _title: Label
var _text: Label
var _alert: Label                      # o que corre por fora (Confrontation.alert)
var _bar: ProgressBar
var _pips: Control
var _hint: HBoxContainer
var _hint_key: Label
var _hint_verb: Label
var _ammo: PanelContainer
var _ammo_name: Label
var _ammo_count: Label
var _ammo_reserve: Label
var _kit: Label
var _fall: Label
var _heart: AudioStreamPlayer
var _hits: Array[Dictionary] = []      # {from, t}
var _spread_px := 14.0
var _time := 0.0
var _hurt_flash := 0.0
var _last_health := 100.0


func setup(d: PoliceDirector) -> void:
	director = d
	d.player.health_changed.connect(func(h: float, _m: float) -> void:
		if h < _last_health - 1.0:
			_hurt_flash = 1.0
		_last_health = h)


func _ready() -> void:
	name = "Confronto"
	UITheme.fill(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette = TextureRect.new()
	# vai até a borda da tela, mesmo com o HUD recuado por causa do recorte da câmera
	resized.connect(func() -> void:
		var inv := get_global_transform_with_canvas().affine_inverse()
		_vignette.position = inv * Vector2.ZERO
		_vignette.size = inv * get_viewport_rect().size - _vignette.position)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.texture = _vignette_texture()
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.modulate = Color(1, 1, 1, 0)
	add_child(_vignette)
	_draw_area = Control.new()
	_draw_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UITheme.fill(_draw_area)
	_draw_area.draw.connect(_draw_scene)
	add_child(_draw_area)
	_build_panel()
	_build_ammo()
	_fall = UITheme.title("", 40, UITheme.TEXT)
	_fall.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UITheme.anchor(_fall, Control.PRESET_CENTER_BOTTOM, Vector2(0, -300))
	_fall.visible = false
	add_child(_fall)
	_heart = AudioStreamPlayer.new()
	_heart.bus = "SFX"
	_heart.stream = AudioManager.get_stream("coracao", true)
	_heart.volume_db = -4.0
	add_child(_heart)


static func _vignette_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
	g.colors = PackedColorArray([Color(0.35, 0.0, 0.0, 0.0), Color(0.35, 0.0, 0.0, 0.0), Color(0.32, 0.01, 0.01, 0.85)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 256
	t.height = 144
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.08, 0.5)
	return t


func _build_panel() -> void:
	_panel = UITheme.panel(Vector2(460, 0), Color(0.05, 0.06, 0.08, 0.8), 14)
	UITheme.anchor(_panel, Control.PRESET_CENTER_TOP, Vector2(0, 34))
	add_child(_panel)
	var v := UITheme.vbox(5)
	_panel.add_child(v)
	var head := UITheme.hbox(10)
	head.add_child(UITheme.accent_bar(5, 22, UITheme.DANGER))
	_title = UITheme.label("", 21, UITheme.DANGER, UITheme.FONT_TITLE)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_pips = Control.new()
	_pips.custom_minimum_size = Vector2(130, 22)
	_pips.draw.connect(_draw_pips)
	head.add_child(_pips)
	v.add_child(head)
	_text = UITheme.label("", 19, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = 430
	v.add_child(_text)
	_alert = UITheme.label("", 20, UITheme.ACCENT, UITheme.FONT_TITLE)
	_alert.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_alert.custom_minimum_size.x = 430
	v.add_child(_alert)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(430, 8)
	_bar.max_value = 1.0
	_bar.step = 0.001
	_bar.add_theme_stylebox_override("background", UITheme.box(Color(0, 0, 0, 0.5), 2))
	_bar.add_theme_stylebox_override("fill", UITheme.box(UITheme.DANGER, 2))
	v.add_child(_bar)
	_hint = UITheme.hbox(10)
	var key := PanelContainer.new()
	key.add_theme_stylebox_override("panel", UITheme.box(UITheme.ACCENT, 4, 0, Vector2(8, 1)))
	_hint_key = UITheme.label("Q", 19, UITheme.BG, UITheme.FONT_TITLE)
	key.add_child(_hint_key)
	_hint.add_child(key)
	_hint_verb = UITheme.label("", 20, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	_hint.add_child(_hint_verb)
	v.add_child(_hint)
	_panel.visible = false


func _build_ammo() -> void:
	_ammo = UITheme.panel(Vector2(230, 0), Color(0.05, 0.06, 0.08, 0.72), 12)
	UITheme.anchor(_ammo, Control.PRESET_BOTTOM_RIGHT, Vector2(-40, -44))
	add_child(_ammo)
	var v := UITheme.vbox(0)
	_ammo.add_child(v)
	_ammo_name = UITheme.label("", 18, UITheme.MUTED, UITheme.FONT_TITLE)
	v.add_child(_ammo_name)
	var h := UITheme.hbox(8)
	_ammo_count = UITheme.title("", 40, UITheme.TEXT)
	h.add_child(_ammo_count)
	_ammo_reserve = UITheme.label("", 24, UITheme.MUTED, UITheme.FONT_SEMIBOLD)
	_ammo_reserve.size_flags_vertical = Control.SIZE_SHRINK_END
	h.add_child(_ammo_reserve)
	v.add_child(h)
	_kit = UITheme.label("", 17, UITheme.TEAL, UITheme.FONT_SEMIBOLD)
	v.add_child(_kit)
	_ammo.visible = false


# ------------------------------------------------------------------ ciclo

func _process(delta: float) -> void:
	if director == null:
		return
	_time += delta
	if director.confrontation != _fight:
		_fight = director.confrontation
		_hits.clear()
		if _fight != null:
			_fight.player_hit.connect(func(from: Vector3) -> void: _hits.append({"from": from, "t": 0.0}))
	for i in range(_hits.size() - 1, -1, -1):
		_hits[i].t = float(_hits[i].t) + delta
		if float(_hits[i].t) > HIT_TIME:
			_hits.remove_at(i)
	_update_panel()
	_update_ammo()
	_update_health(delta)
	_update_spread(delta)
	_update_touch()
	_draw_area.queue_redraw()
	_pips.queue_redraw()


func _update_panel() -> void:
	var f := _fight
	_panel.visible = f != null and is_instance_valid(f) and director.active \
		and (not cinematic or f.parley != null and f.parley.is_talking())
	if not _panel.visible:
		return
	# durante a conversa, a tensão continua à vista: no canto, abaixo da faixa de cinema, sem tapar
	# o rosto de ninguém
	_panel.reset_size()
	_panel.position = Vector2(36.0, size.y * CinematicOverlay.BAR_FRACTION + 14.0) if cinematic \
		else Vector2((size.x - _panel.size.x) * 0.5, 34.0)
	var verb := "" if cinematic else f.verb()
	_hint.visible = verb != ""
	_hint_key.text = InputConfig.glyph("order")
	_hint_verb.text = verb
	_bar.visible = f.phase == Confrontation.Phase.STANDOFF
	_alert.visible = f.alert != "" and not cinematic
	_alert.text = f.alert
	_text.visible = true
	match f.phase:
		Confrontation.Phase.SNEAK:
			_title.text = "ESPREITA"
			_text.text = "Ninguém percebeu você. Agachado e pelas costas, dá para render em silêncio."
		Confrontation.Phase.STANDOFF:
			_title.text = "IMPASSE"
			_text.text = "Tensão" if cinematic else ("A arma na mão aumenta a tensão." if director.gunplay.drawn else "Mantenha distância e converse.")
			_bar.value = f.tension
			_bar.modulate = Color(1, 1, 1, 0.75 + 0.25 * sin(_time * lerpf(3.0, 12.0, f.tension)))
		Confrontation.Phase.SHOOTOUT:
			var n := f.active_foes().size()
			_title.text = "CONFRONTO · %d DE PÉ" % n
			_text.text = "%s encosta na cobertura · mirar espia por cima ou pela quina" % InputConfig.glyph("crouch")
			_text.visible = GameState.service_total("disparos") < 40 and not director.player.cover.active
		Confrontation.Phase.AFTERMATH:
			_title.text = "SITUAÇÃO CONTROLADA"
			var cuff := f.count_state([Opponent.State.SURRENDER])
			var aid := f.count_state([Opponent.State.WOUNDED])
			var parts: Array[String] = []
			if aid > 0:
				parts.append("socorra %s" % ("quem está ferido" if aid == 1 else "os %d feridos" % aid))
			if cuff > 0:
				parts.append("algeme %s" % ("quem se rendeu" if cuff == 1 else "os %d que se renderam" % cuff))
			_text.text = _sentence(parts)
	if f.note != "" and f.phase in [Confrontation.Phase.SNEAK, Confrontation.Phase.STANDOFF]:
		_text.text += ("\n" if _text.text != "" else "") + f.note
	_title.add_theme_color_override("font_color", UITheme.POSITIVE if f.phase == Confrontation.Phase.AFTERMATH
		else (UITheme.ACCENT if f.phase == Confrontation.Phase.SNEAK else UITheme.DANGER))


static func _sentence(parts: Array[String]) -> String:
	if parts.is_empty():
		return "Tudo certo por aqui."
	var s := " e ".join(PackedStringArray(parts))
	return s.left(1).to_upper() + s.substr(1) + "."


## Um traço por pessoa envolvida: vermelho de pé, amarelo rendido, branco ferido, verde sob controle.
func _draw_pips() -> void:
	if _fight == null or not is_instance_valid(_fight):
		return
	var x := _pips.size.x - 12.0
	for i in range(_fight.foes.size() - 1, -1, -1):
		var o := _fight.foes[i]
		var col := UITheme.DANGER
		match o.state:
			Opponent.State.SURRENDER, Opponent.State.STUNNED:
				col = UITheme.ACCENT
			Opponent.State.WOUNDED:
				col = Color(1, 1, 1, 0.5 + 0.5 * absf(sin(_time * 4.0)))
			Opponent.State.CUFFED, Opponent.State.AIDED:
				col = UITheme.POSITIVE
			Opponent.State.FLEE, Opponent.State.GONE:
				col = UITheme.MUTED
		if not o.is_armed() and o.state == Opponent.State.POST:
			col = UITheme.MUTED
		_pips.draw_rect(Rect2(x, 2, 8, 18), col)
		x -= 14.0


func fills_top() -> bool:
	return _panel.visible


func _update_ammo() -> void:
	var g := director.gunplay
	_ammo.visible = g != null and g.drawn and not cinematic and not (touch != null and touch.visible)
	if not _ammo.visible:
		return
	var w := g.weapon()
	_ammo_name.text = String(w.def.nome).to_upper()
	_ammo_count.text = str(w.loaded)
	_ammo_count.add_theme_color_override("font_color", UITheme.DANGER if w.loaded <= int(w.def.carregador) / 4 else UITheme.TEXT)
	_ammo_reserve.text = "/ %d" % w.reserve if not w.is_reloading() else "recarregando"
	_kit.text = "%s · kit de socorro: %d" % [InputConfig.glyph("heal"), g.kit_count()]
	_kit.visible = director.player.health < Player.MAX_HEALTH - 1.0 or g.healing > 0.0


func _update_health(delta: float) -> void:
	var h := director.player.health
	_hurt_flash = maxf(0.0, _hurt_flash - delta * 2.2)
	var low := clampf(1.0 - h / LOW_HEALTH, 0.0, 1.0) if director.active and not cinematic else 0.0
	var a := maxf(_hurt_flash * 0.55, low * (0.7 + 0.15 * sin(_time * 7.0)))
	if director.player.downed:
		a = 1.0
	_vignette.modulate.a = a
	_vignette.visible = a > 0.01
	var beat := low > 0.15 or director.player.downed
	if beat != _heart.playing and _heart.stream != null:
		if beat:
			_heart.play()
		else:
			_heart.stop()
	_fall.visible = director.player.downed
	if _fall.visible and _fight != null and not _fight.allies.is_empty():
		_fall.text = "Aguenta. %s está vindo." % _fight.allies[0].display_name


## Abertura da mira em pixels, a partir do cone de disparo e do campo de visão.
func _update_spread(delta: float) -> void:
	var g := director.gunplay
	if not g.drawn:
		return
	var p := director.player
	var move := clampf(Vector2(p.velocity.x, p.velocity.z).length() / Player.WALK, 0.0, 1.5)
	var deg := g.weapon().spread(move, p.is_low())
	var cam := WorldRegistry.camera
	var fov := cam.fov if cam != null else 55.0
	var want := tan(deg_to_rad(deg)) / tan(deg_to_rad(fov * 0.5)) * _vignette.size.y * 0.5
	_spread_px = Util.damp(_spread_px, clampf(want, 5.0, 120.0), 20.0, delta)


func _update_touch() -> void:
	if touch == null:
		return
	var g := director.gunplay
	var on := g.drawn
	touch.set_shown("fire", on)
	touch.set_shown("reload", on)
	touch.set_shown("weapon_swap", on)
	touch.set_shown("jump", not on)
	touch.set_shown("heal", director.player.health < 75.0 and g.kit_count() > 0 and (on or director.confrontation != null))
	touch.set_label("weapon_toggle", "GUARDAR" if on else "ARMA")
	if on:
		# o canto do painel de munição é dos botões: aqui os números vão escritos neles
		var w := g.weapon()
		touch.set_label("fire", "FOGO\n%d" % w.loaded)
		touch.set_label("reload", "RECARGA\n%s" % ("..." if w.is_reloading() else str(w.reserve)))
		touch.set_label("weapon_swap", "TROCAR\n%s" % String(w.def.nome).to_upper())
	touch.set_label("heal", "KIT\n%d" % g.kit_count())


# ------------------------------------------------------------------ desenho

func _draw_scene() -> void:
	if director == null or cinematic or not director.active:
		return
	var c := _draw_area.size * 0.5
	if director.gunplay.drawn and not director.player.downed:
		_draw_crosshair(c)
	for h in _hits:
		_draw_hit(c, h)
	if _fight != null and is_instance_valid(_fight) and _fight.phase == Confrontation.Phase.SNEAK:
		_draw_awareness()


func _draw_crosshair(c: Vector2) -> void:
	var g := director.gunplay
	var w := g.weapon()
	var aiming := director.player.aiming
	var a := 1.0 if aiming else 0.35
	if w.is_reloading():
		_draw_area.draw_arc(c, 22.0, -PI * 0.5, TAU - PI * 0.5, 40, Color(0, 0, 0, 0.4), 5.0, true)
		_draw_area.draw_arc(c, 22.0, -PI * 0.5, -PI * 0.5 + TAU * w.reload_progress(), 40, UITheme.ACCENT, 3.0, true)
		return
	if aiming and not g.safe:
		# não dá para disparar aqui: a mira se apaga e diz por quê
		var col := Color(1, 1, 1, 0.75)
		_draw_area.draw_arc(c, 13.0, 0, TAU, 28, Color(0, 0, 0, 0.5), 4.0, true)
		_draw_area.draw_arc(c, 13.0, 0, TAU, 28, col, 2.0, true)
		_draw_area.draw_line(c + Vector2(-9, 9), c + Vector2(9, -9), col, 2.0, true)
		_centered(c + Vector2(0, 44), g.hint, 20, col)
		return
	var on := aiming and g.aim_node != null
	var col := UITheme.DANGER if on else Color(1, 1, 1, a)
	if w.is_stun():
		_draw_area.draw_arc(c, maxf(_spread_px, 12.0), 0, TAU, 32, Color(0, 0, 0, 0.45), 4.0, true)
		_draw_area.draw_arc(c, maxf(_spread_px, 12.0), 0, TAU, 32, col if on else Color(0.55, 0.8, 1.0, a), 2.0, true)
		var far := g.aim_point.distance_to(director.player.global_position) > float(w.def.alcance)
		if aiming and g.aim_node != null and far:
			_centered(c + Vector2(0, 44), "Longe demais", 20, Color(1, 1, 1, 0.8))
	else:
		for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var p := c + d * (_spread_px + 3.0)
			_draw_area.draw_line(p, p + d * 10.0, Color(0, 0, 0, 0.5 * a), 4.0)
			_draw_area.draw_line(p, p + d * 10.0, col, 2.0)
	_draw_area.draw_circle(c, 2.6, Color(0, 0, 0, 0.5 * a))
	_draw_area.draw_circle(c, 1.7, col)
	var m := g.hit_mark()
	if m > 0.0:
		for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_draw_area.draw_line(c + d * 7.0, c + d * 14.0, Color(1, 1, 1, m), 2.5, true)


## Arco na direção de onde veio o tiro, em relação à câmera.
func _draw_hit(c: Vector2, h: Dictionary) -> void:
	var to: Vector3 = (h.from as Vector3) - director.player.global_position
	var ang := atan2(to.x, -to.z) + director.camera_rig.yaw        # 0 = à frente, horário
	var k := 1.0 - float(h.t) / HIT_TIME
	var mid := ang - PI * 0.5
	_draw_area.draw_arc(c, 150.0, mid - 0.32, mid + 0.32, 20, Color(UITheme.DANGER, 0.85 * k), 9.0 * k + 3.0, true)


## Quanto cada vigia já desconfia: um arco que se enche em cima da cabeça.
func _draw_awareness() -> void:
	var cam := WorldRegistry.camera
	if cam == null:
		return
	var inv := _draw_area.get_global_transform_with_canvas().affine_inverse()
	for o in _fight.foes:
		if o.state != Opponent.State.POST or o.aware < 0.04:
			continue
		var head := o.npc.head_position() + Vector3(0, 0.45, 0)
		if cam.is_position_behind(head):
			continue
		var p := inv * cam.unproject_position(head)
		var col := UITheme.ACCENT.lerp(UITheme.DANGER, o.aware)
		_draw_area.draw_arc(p, 13.0, 0, TAU, 28, Color(0, 0, 0, 0.5), 6.0, true)
		_draw_area.draw_arc(p, 13.0, -PI * 0.5, -PI * 0.5 + TAU * o.aware, 28, col, 4.0, true)


func _centered(p: Vector2, text: String, fs: int, col: Color) -> void:
	var f := UITheme.font(UITheme.FONT_SEMIBOLD)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_draw_area.draw_string(f, p + Vector2(-w * 0.5 + 1, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.7))
	_draw_area.draw_string(f, p + Vector2(-w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
