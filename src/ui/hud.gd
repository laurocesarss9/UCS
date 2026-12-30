class_name HUD
extends Control
## Interface durante o jogo: objetivo atual, minimapa, relógio/clima/bairro, vida e fôlego,
## aviso de interação, legendas de falas curtas, notificações, nome do bairro ao entrar,
## marcador do objetivo no mundo e cartão de evidência.

const MAX_NOTICES := 3
const NOTIFY_COLORS := {
	"objective": UITheme.ACCENT, "positive": UITheme.POSITIVE, "negative": UITheme.DANGER,
	"xp": UITheme.TEAL, "rank": UITheme.ACCENT, "item": UITheme.TEAL, "info": UITheme.MUTED,
	"money": UITheme.POSITIVE,
}

var minimap: Minimap
var police: PoliceHud
var combat: CombatHud
var drive: DriveHud
var road: RoadHud
var struggle: StruggleHud
var watch: WatchHud
var world: World

var _objective_box: PanelContainer
var _mission_title: Label
var _objective_text: Label
var _objective_dist: Label
var _objective_note: Label           # há prova por examinar ou por ligar antes da próxima conversa
var _info_district: Label
var _info_clock: Label
var _health: ProgressBar
var _stamina: ProgressBar
var _rank: Label
var _prompt_box: PanelContainer
var _prompt_key: Label
var _prompt_text: Label
var _subtitle_box: PanelContainer
var _subtitle: RichTextLabel
var _subtitle_timer := 0.0
var _notify_list: VBoxContainer
var _district_box: VBoxContainer
var _district_title: Label
var _district_sub: Label
var _district_timer := 0.0
var _waypoint: Control
var _evidence_card: PanelContainer
var _evidence_title: Label
var _evidence_desc: Label
var _evidence_hint: Label
var _evidence_timer := 0.0
var _left_bottom: VBoxContainer
var _top_right: VBoxContainer
var _cinematic := false          # diálogo/cinemática: esconde os elementos de jogo
var _objective_wanted := false
var _prompt_wanted := false


func _ready() -> void:
	UITheme.fill(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_objective()
	_build_top_right()
	_build_vitals()
	_build_prompt()
	_build_subtitles()
	_build_district_toast()
	_build_evidence_card()
	_waypoint = Control.new()
	_waypoint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UITheme.fill(_waypoint)
	_waypoint.draw.connect(_draw_waypoint)
	add_child(_waypoint)
	move_child(_waypoint, 0)
	police = PoliceHud.new()
	add_child(police)
	move_child(police, 1)
	combat = CombatHud.new()
	add_child(combat)
	move_child(combat, 2)
	road = RoadHud.new()
	add_child(road)
	move_child(road, 3)
	drive = DriveHud.new()
	add_child(drive)
	move_child(drive, 4)
	watch = WatchHud.new()
	add_child(watch)
	move_child(watch, 5)
	struggle = StruggleHud.new()
	add_child(struggle)
	EventBus.notification_requested.connect(notify)
	EventBus.interaction_prompt_changed.connect(_on_prompt)
	EventBus.subtitle_bark.connect(show_subtitle)
	EventBus.district_entered.connect(_on_district)
	EventBus.evidence_card_requested.connect(_on_evidence)
	# missão concluída: o resumo assume a tela, então um cartão de pista ainda pendente é descartado
	MissionManager.mission_completed.connect(func(_id: String, _summary: Dictionary) -> void:
		_evidence_timer = 0.0
		_evidence_card.visible = false)
	EventBus.letterbox_requested.connect(_on_letterbox)
	DialogueManager.started.connect(func(_id: String) -> void: show_subtitle("", "", 0.0))
	MissionManager.objective_started.connect(func(_o: Dictionary) -> void: _refresh_objective())
	MissionManager.objective_updated.connect(func(_o: Dictionary) -> void: _refresh_objective())
	MissionManager.mission_completed.connect(func(_id: String, _s: Dictionary) -> void: _refresh_objective())
	EventBus.note_taken.connect(func(_key: String) -> void: _refresh_objective())
	EventBus.deduction_made.connect(func(_id: String) -> void: _refresh_objective())
	_refresh_objective()


func setup(w: World, player: Player) -> void:
	world = w
	minimap.setup(w.map_image, w.layout.bounds.position, 1.0)
	player.health_changed.connect(func(h: float, m: float) -> void: _health.value = h / m * 100.0)
	player.stamina_changed.connect(func(s: float) -> void:
		_stamina.value = s
		_stamina.modulate.a = 0.35 if s >= Player.MAX_STAMINA - 0.5 else 1.0)
	_health.value = player.health / Player.MAX_HEALTH * 100.0


# ------------------------------------------------------------------ construção
func _build_objective() -> void:
	_objective_box = UITheme.panel(Vector2(430, 0), UITheme.PANEL, 16)
	UITheme.anchor(_objective_box, Control.PRESET_TOP_LEFT, Vector2(36, 34))
	add_child(_objective_box)
	var v := UITheme.vbox(4)
	_objective_box.add_child(v)
	var head := UITheme.hbox(10)
	head.add_child(UITheme.accent_bar(5, 22))
	_mission_title = UITheme.label("", 19, UITheme.ACCENT, UITheme.FONT_TITLE)
	head.add_child(_mission_title)
	v.add_child(head)
	_objective_text = UITheme.label("", 23, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	_objective_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective_text.custom_minimum_size.x = 400
	v.add_child(_objective_text)
	_objective_dist = UITheme.label("", 18, UITheme.MUTED)
	v.add_child(_objective_dist)
	_objective_note = UITheme.label("", 18, UITheme.TEAL, UITheme.FONT_SEMIBOLD)
	_objective_note.visible = false
	v.add_child(_objective_note)


func _build_top_right() -> void:
	_top_right = UITheme.vbox(8)
	UITheme.anchor(_top_right, Control.PRESET_TOP_RIGHT, Vector2(-36, 30))
	_top_right.custom_minimum_size = Vector2(264, 0)
	_top_right.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(_top_right)
	minimap = Minimap.new()
	minimap.custom_minimum_size = Vector2(250, 250)
	minimap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_top_right.add_child(minimap)
	var info := UITheme.vbox(0)
	_info_district = UITheme.over_world(UITheme.label("", 22, UITheme.TEXT, UITheme.FONT_TITLE))
	_info_district.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_clock = UITheme.over_world(UITheme.label("", 18, UITheme.MUTED, UITheme.FONT_SEMIBOLD))
	_info_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_child(_info_district)
	info.add_child(_info_clock)
	_top_right.add_child(info)
	_notify_list = UITheme.vbox(8)
	_notify_list.custom_minimum_size = Vector2(264, 0)
	_top_right.add_child(_notify_list)


func _build_vitals() -> void:
	_left_bottom = UITheme.vbox(6)
	UITheme.anchor(_left_bottom, Control.PRESET_BOTTOM_LEFT, Vector2(40, -44))
	add_child(_left_bottom)
	_rank = UITheme.over_world(UITheme.label("", 18, UITheme.MUTED, UITheme.FONT_TITLE))
	_left_bottom.add_child(_rank)
	_health = _bar(Color("#E5484D"), 300, 12)
	_left_bottom.add_child(_health)
	_stamina = _bar(UITheme.TEAL, 300, 7)
	_stamina.value = 100.0
	_stamina.modulate.a = 0.35
	_left_bottom.add_child(_stamina)


func _bar(col: Color, w: float, h: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(w, h)
	b.max_value = 100.0
	b.value = 100.0
	b.add_theme_stylebox_override("background", UITheme.box(Color(0, 0, 0, 0.55), 2))
	b.add_theme_stylebox_override("fill", UITheme.box(col, 2))
	return b


func _build_prompt() -> void:
	_prompt_box = UITheme.panel(Vector2.ZERO, Color(0.05, 0.06, 0.08, 0.85), 10)
	UITheme.anchor(_prompt_box, Control.PRESET_CENTER_BOTTOM, Vector2(0, -215))
	_prompt_box.visible = false
	add_child(_prompt_box)
	var h := UITheme.hbox(12)
	_prompt_box.add_child(h)
	var key := PanelContainer.new()
	key.add_theme_stylebox_override("panel", UITheme.box(UITheme.ACCENT, 4, 0, Vector2(10, 2)))
	_prompt_key = UITheme.label("E", 22, UITheme.BG, UITheme.FONT_TITLE)
	key.add_child(_prompt_key)
	h.add_child(key)
	_prompt_text = UITheme.label("", 23, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	h.add_child(_prompt_text)


func _build_subtitles() -> void:
	_subtitle_box = UITheme.panel(Vector2(0, 0), Color(0, 0, 0, 0.55), 12)
	UITheme.anchor(_subtitle_box, Control.PRESET_CENTER_BOTTOM, Vector2(0, -128))
	_subtitle_box.visible = false
	add_child(_subtitle_box)
	_subtitle = RichTextLabel.new()
	_subtitle.bbcode_enabled = true
	_subtitle.fit_content = true
	_subtitle.scroll_active = false
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle.custom_minimum_size = Vector2(900, 0)
	_subtitle.add_theme_font_size_override("normal_font_size", 25)
	_subtitle.add_theme_font_size_override("bold_font_size", 25)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_box.add_child(_subtitle)


func _build_district_toast() -> void:
	_district_box = UITheme.vbox(0)
	UITheme.anchor(_district_box, Control.PRESET_CENTER_TOP, Vector2(0, 110))
	_district_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_district_box.modulate.a = 0.0
	add_child(_district_box)
	_district_title = UITheme.over_world(UITheme.title("", 64, UITheme.TEXT))
	_district_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_district_sub = UITheme.over_world(UITheme.label("", 24, UITheme.ACCENT, UITheme.FONT_TITLE))
	_district_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_district_box.add_child(_district_title)
	_district_box.add_child(_district_sub)


func _build_evidence_card() -> void:
	_evidence_card = UITheme.panel(Vector2(440, 0), Color(0.05, 0.06, 0.08, 0.92), 18)
	UITheme.anchor(_evidence_card, Control.PRESET_CENTER_LEFT, Vector2(36, 0))
	_evidence_card.visible = false
	add_child(_evidence_card)
	var v := UITheme.vbox(6)
	_evidence_card.add_child(v)
	v.add_child(UITheme.label("NOVA PISTA NO CADERNO", 18, UITheme.TEAL, UITheme.FONT_TITLE))
	_evidence_title = UITheme.title("", 32)
	v.add_child(_evidence_title)
	_evidence_desc = UITheme.label("", 20, UITheme.MUTED)
	_evidence_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_evidence_desc.custom_minimum_size.x = 400
	v.add_child(_evidence_desc)
	_evidence_hint = UITheme.label("", 19, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	v.add_child(_evidence_hint)


# ------------------------------------------------------------------ atualização
func _process(delta: float) -> void:
	# no toque, os avisos param antes dos botões: sai o mais antigo
	if _notify_list.get_child_count() > 1 and Settings.touch_controls_enabled() \
			and _top_right.position.y + _notify_list.position.y + _notify_list.get_combined_minimum_size().y > size.y - TouchControls.CLUSTER:
		_drop_oldest_notice()
	var player := WorldRegistry.player
	if world != null and world.time_of_day != null:
		var wlabel := ""
		if world.weather != null:
			wlabel = " · " + str(Weather.LABELS.get(world.weather.current_id, ""))
		_info_clock.text = world.time_of_day.clock_text() + wlabel
	if player != null and world != null:
		var info := world.district_info(world.district_at(player.global_position))
		_info_district.text = str(info.get("name", "")).to_upper()
	_rank.text = "%s · %d XP · %s" % [GameState.rank_name().to_upper(), GameState.xp, Util.money(GameState.money)]
	if GameState.fed_time > 0.0:
		_rank.text += " · FÔLEGO %d MIN" % ceili(GameState.fed_time / 60.0)
	if GameState.off_duty:
		_rank.text += " · DE FOLGA"
	minimap.visible = bool(Settings.get_value("game/minimap"))
	_update_objective_distance(player)
	_waypoint.queue_redraw()
	if _subtitle_timer > 0.0:
		_subtitle_timer -= delta
		if _subtitle_timer <= 0.0:
			_subtitle_box.visible = false
	if _district_timer > 0.0:
		_district_timer -= delta
		var t := _district_timer
		# o alto da tela é da perseguição e do confronto: neles, o bairro só aparece embaixo do minimapa
		_district_box.modulate.a = 0.0 if police.fills_top() or combat.fills_top() else clampf(minf(t, 4.2 - t) / 0.6, 0.0, 1.0)
	if _evidence_timer > 0.0 and not _cinematic:
		# o cartão espera a conversa/cinemática acabar para contar o tempo
		_evidence_timer -= delta
		_evidence_card.modulate.a = clampf(_evidence_timer / 0.5, 0.0, 1.0)
		if _evidence_timer <= 0.0:
			_evidence_card.visible = false
	_prompt_key.text = InputConfig.interact_glyph()
	if police.quiet != watch.is_looking():
		police.quiet = watch.is_looking()
		_apply_cinematic()
	if _objective_note.visible:
		_objective_note.text = "%s · há prova para analisar no caderno" % InputConfig.glyph("mission_log")
	if _evidence_card.visible:
		_evidence_hint.text = "%s · examinar de perto" % InputConfig.glyph("mission_log")


func _refresh_objective() -> void:
	var active := MissionManager.is_active()
	var obj := MissionManager.current_objective()
	var text := MissionManager.objective_text(obj) if not obj.is_empty() else ""
	_objective_wanted = active and text != "" and obj.get("type") != "cinematic"
	_apply_cinematic()
	_mission_title.text = str(MissionManager.active_mission().get("title", "")).to_upper()
	_objective_text.text = text
	_objective_note.visible = bool(obj.get("analise", false)) and CaseFiles.pending(CaseFiles.case_in(MissionManager.active_id)) > 0


func _update_objective_distance(player: Node3D) -> void:
	if player == null or not _objective_wanted:
		return
	var w := MissionManager.get_waypoints()
	if w.is_empty():
		_objective_dist.text = ""
		return
	var p: Vector3 = w[0]["position"]
	var d := Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length()
	if str(w[0].get("kind", "")) == "area" and d < float(w[0].get("radius", 20.0)):
		_objective_dist.text = "Você está na área da ocorrência"
	else:
		_objective_dist.text = "%d m" % int(d) if d < 1000.0 else "%.1f km" % (d / 1000.0)


func _draw_waypoint() -> void:
	var cam := WorldRegistry.camera
	if cam == null or _cinematic:
		return
	if MissionManager.is_active():
		var w := MissionManager.get_waypoints()
		if not w.is_empty():
			_draw_marker(cam, w[0], UITheme.ACCENT)
	var player := WorldRegistry.player
	for id: String in WorldRegistry.markers:
		var m: Dictionary = WorldRegistry.markers[id]
		if player == null or player.global_position.distance_to(m.position) < float(m.get("near", INF)):
			_draw_marker(cam, m, m.color, str(m.get("label", "")))


## Marcador no mundo (preso à borda da tela quando está fora dela), com a distância e o rótulo.
func _draw_marker(cam: Camera3D, w: Dictionary, col: Color, label: String = "") -> void:
	var player := WorldRegistry.player
	if player != null and str(w.get("kind", "")) == "area" \
			and player.global_position.distance_to(w["position"]) < float(w.get("radius", 20.0)):
		return      # já está dentro da área: o minimapa mostra o resto
	var p: Vector3 = w["position"] + Vector3(0, 1.4 if str(w.get("kind", "")) == "point" else 2.0, 0)
	var vp := get_viewport_rect().size
	var sp: Vector2
	var on_screen := false
	if not cam.is_position_behind(p):
		sp = cam.unproject_position(p)
		on_screen = Rect2(Vector2(40, 40), vp - Vector2(80, 80)).has_point(sp)
	if on_screen and bool(w.get("framed", false)):
		return      # já tem as cantoneiras (RoadHud); aqui, só a seta na borda quando sai da imagem
	if not on_screen:
		var local := cam.global_transform.affine_inverse() * p
		var dir := Vector2(local.x, -local.y)
		if local.z > 0.0:
			dir = Vector2(local.x, 0.0) if absf(local.x) > 0.01 else Vector2(0, 1)
		dir = dir.normalized()
		var c := vp * 0.5
		var half := vp * 0.5 - Vector2(56, 56)
		var k := minf(half.x / maxf(absf(dir.x), 0.0001), half.y / maxf(absf(dir.y), 0.0001))
		sp = c + dir * k
	# converte de pixels da janela para o espaço deste Control (stretch)
	sp = get_global_transform_with_canvas().affine_inverse() * sp
	MapIcons.draw_waypoint(_waypoint, sp, 10.0, col)
	if player == null:
		return
	var f := UITheme.font(UITheme.FONT_TITLE)
	var s := "%d m" % int(player.global_position.distance_to(w["position"]))
	if label != "":
		s = "%s · %s" % [label, s]
	var tw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	_waypoint.draw_string(f, sp + Vector2(-tw * 0.5 + 1, 36), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0, 0, 0, 0.7))
	_waypoint.draw_string(f, sp + Vector2(-tw * 0.5, 35), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UITheme.TEXT)


# ------------------------------------------------------------------ eventos
func _on_prompt(text: String, vis: bool) -> void:
	_prompt_text.text = text
	_prompt_wanted = vis
	_apply_cinematic()


func show_subtitle(speaker: String, text: String, duration: float) -> void:
	if text == "":
		_subtitle_box.visible = false
		_subtitle_timer = 0.0
		return
	if not bool(Settings.get_value("game/subtitles")):
		return
	var scale := float(Settings.get_value("game/subtitle_size"))
	_subtitle.add_theme_font_size_override("normal_font_size", int(25 * scale))
	_subtitle.add_theme_font_size_override("bold_font_size", int(25 * scale))
	var col := "#F5B70A"
	for key: String in DialogueManager.characters:
		if str(DialogueManager.characters[key].get("name", "")) == speaker:
			col = str(DialogueManager.characters[key].get("color", col))
	_subtitle.text = ("[b][color=%s]%s:[/color][/b] %s" % [col, speaker, text]) if speaker != "" else text
	_subtitle_box.visible = true
	_subtitle_timer = duration


func notify(text: String, kind: String = "info") -> void:
	if text == "":
		return
	var col: Color = NOTIFY_COLORS.get(kind, UITheme.MUTED)
	var p := UITheme.panel(Vector2(264, 0), Color(0.05, 0.06, 0.08, 0.86), 12)
	var h := UITheme.hbox(10)
	h.add_child(UITheme.accent_bar(4, 30, col))
	var l := UITheme.label(text, 19, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 220
	h.add_child(l)
	p.add_child(h)
	_notify_list.add_child(p)
	while _notify_list.get_child_count() > MAX_NOTICES:
		_drop_oldest_notice()
	p.modulate.a = 0.0
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.25)
	tw.tween_interval(5.0 if kind == "objective" else 3.6)
	tw.tween_property(p, "modulate:a", 0.0, 0.5)
	tw.tween_callback(p.queue_free)
	if kind == "objective":
		AudioManager.play_ui("objetivo", -2.0)


func _drop_oldest_notice() -> void:
	var first := _notify_list.get_child(0)
	_notify_list.remove_child(first)
	first.queue_free()


## Em cinemáticas e conversas (faixas de cinema), só legendas e avisos continuam na tela.
func _on_letterbox(on: bool) -> void:
	_cinematic = on
	_apply_cinematic()


func _apply_cinematic() -> void:
	_objective_box.visible = _objective_wanted and not _cinematic
	_prompt_box.visible = _prompt_wanted and not _cinematic and not police.quiet
	_top_right.visible = not _cinematic
	_left_bottom.visible = not _cinematic
	_district_box.visible = not _cinematic
	_evidence_card.visible = _evidence_timer > 0.0 and not _cinematic
	police.visible = not _cinematic
	combat.cinematic = _cinematic
	drive.cinematic = _cinematic
	road.cinematic = _cinematic


func _on_district(_id: String, title: String, subtitle: String) -> void:
	_district_title.text = title.to_upper()
	_district_sub.text = subtitle.to_upper()
	_district_timer = 4.2


func _on_evidence(item_id: String) -> void:
	var info := GameState.item_info(item_id)
	_evidence_title.text = str(info.get("name", item_id))
	_evidence_desc.text = str(info.get("description", ""))
	_evidence_card.modulate.a = 1.0
	_evidence_timer = 7.0
	_evidence_card.visible = not _cinematic
