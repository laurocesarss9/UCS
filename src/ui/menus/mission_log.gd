class_name MissionLog
extends MenuScreen
## Caderno de ocorrências: missão atual, evidências coletadas, inventário, carreira (patente, XP e
## reputação com Comunidade, Corporação e Imprensa) e folha de serviço (contadores e registros das
## abordagens, conduções e chamados).

var _tabs: TabContainer
var _mission: VBoxContainer
var _evidence: VBoxContainer
var _inventory: VBoxContainer
var _career: VBoxContainer
var _service: VBoxContainer

const TONES := {"positivo": UITheme.POSITIVE, "negativo": UITheme.DANGER, "neutro": UITheme.MUTED}


func build() -> void:
	var col := content_column(1180)
	col.add_child(header("CADERNO DE OCORRÊNCIAS", "Soldado Davi Ventura · Grupamento Carcará"))
	_tabs = TabContainer.new()
	_tabs.custom_minimum_size = Vector2(1180, 620)
	col.add_child(_tabs)
	_mission = _tab("MISSÃO")
	_evidence = _tab("EVIDÊNCIAS")
	_inventory = _tab("INVENTÁRIO")
	_career = _tab("CARREIRA")
	_service = _tab("FOLHA DE SERVIÇO")
	var b := UITheme.button("VOLTAR", func() -> void: ui.pop(), 260)
	col.add_child(b)
	set_first_focus(b)


func _tab(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(scroll)
	var v := UITheme.vbox(12)
	v.custom_minimum_size.x = 1150
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", 18)
	pad.add_child(v)
	scroll.add_child(pad)
	return v


func refresh() -> void:
	for box: VBoxContainer in [_mission, _evidence, _inventory, _career, _service]:
		for c in box.get_children():
			c.queue_free()
	_fill_mission()
	_fill_items(_evidence, GameState.evidence, "Nenhuma evidência registrada ainda. Examine locais e converse com testemunhas.")
	var inv: Array[String] = []
	for it in GameState.inventory:
		if str(GameState.item_info(it).get("category", "")) != "evidencia":
			inv.append(it)
	_fill_items(_inventory, inv, "Inventário vazio.")
	_fill_career()
	_fill_service()


func _fill_mission() -> void:
	var m := MissionManager.active_mission()
	if m.is_empty():
		_mission.add_child(UITheme.title("Exploração livre", 36))
		var done := MissionManager.completed_missions.size()
		_mission.add_child(_wrap("Nenhuma missão ativa. Missões concluídas: %d. Explore a cidade, converse com as pessoas e visite os pontos marcados no mapa." % done))
		return
	_mission.add_child(UITheme.title(str(m.get("title", "")), 36))
	_mission.add_child(_wrap(str(m.get("description", ""))))
	_mission.add_child(UITheme.label("OBJETIVO ATUAL", 18, UITheme.ACCENT, UITheme.FONT_TITLE))
	_mission.add_child(UITheme.label(MissionManager.objective_text(), 24, UITheme.TEXT, UITheme.FONT_SEMIBOLD))
	var objs: Array = m.get("objectives", [])
	_mission.add_child(UITheme.label("ETAPAS CONCLUÍDAS", 18, UITheme.MUTED, UITheme.FONT_TITLE))
	for i in mini(MissionManager.objective_index, objs.size()):
		var o: Dictionary = objs[i]
		var t := str(o.get("text", ""))
		if t == "" or not Util.check_condition(o.get("requires", null), GameState.flags):
			continue
		_mission.add_child(UITheme.label("✓  " + MissionManager.objective_text(o).replace("({count}/{total})", ""), 20, UITheme.MUTED))


func _fill_items(box: VBoxContainer, ids: Array, empty_text: String) -> void:
	if ids.is_empty():
		box.add_child(_wrap(empty_text))
		return
	for id: Variant in ids:
		var info := GameState.item_info(str(id))
		var p := UITheme.panel(Vector2(1120, 0), UITheme.PANEL, 16)
		var v := UITheme.vbox(4)
		v.add_child(UITheme.title(str(info.get("name", id)), 28))
		v.add_child(_wrap(str(info.get("description", ""))))
		p.add_child(v)
		box.add_child(p)


func _fill_career() -> void:
	_career.add_child(UITheme.title(GameState.rank_name(), 40, UITheme.ACCENT))
	var nxt := GameState.next_rank_xp()
	_career.add_child(UITheme.label("%d XP%s" % [GameState.xp, (" · próxima patente em %d XP" % nxt) if nxt > GameState.xp else ""], 21, UITheme.MUTED))
	_career.add_child(UITheme.label("REPUTAÇÃO", 18, UITheme.ACCENT, UITheme.FONT_TITLE))
	for f: String in GameState.FACTIONS:
		var value := int(GameState.reputation.get(f, 0))
		var h := UITheme.hbox(16)
		var l := UITheme.label(str(GameState.FACTIONS[f]), 22, UITheme.TEXT, UITheme.FONT_SEMIBOLD)
		l.custom_minimum_size.x = 220
		h.add_child(l)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.min_value = -100
		bar.max_value = 100
		bar.value = value
		bar.custom_minimum_size = Vector2(520, 12)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("fill", UITheme.box(UITheme.POSITIVE if value >= 0 else UITheme.DANGER, 2))
		h.add_child(bar)
		h.add_child(UITheme.label("%+d" % value, 21, UITheme.MUTED, UITheme.FONT_SEMIBOLD))
		_career.add_child(h)
	_career.add_child(_wrap("A reputação muda conforme suas decisões: como você aborda moradores, testemunhas e suspeitos, e se segue ou não o procedimento."))


## Folha de serviço: números em duas colunas e os últimos registros, com hora e lugar.
func _fill_service() -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 60)
	grid.add_theme_constant_override("v_separation", 6)
	for key: String in GameState.SERVICE_COUNTERS:
		var h := UITheme.hbox(14)
		h.custom_minimum_size.x = 500
		var n := UITheme.label(str(GameState.service_total(key)), 24, UITheme.ACCENT if GameState.service_total(key) > 0 else UITheme.MUTED, UITheme.FONT_TITLE)
		n.custom_minimum_size.x = 56
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(n)
		h.add_child(UITheme.label(str(GameState.SERVICE_COUNTERS[key]), 21, UITheme.TEXT))
		grid.add_child(h)
	_service.add_child(grid)
	_service.add_child(UITheme.label("ÚLTIMOS REGISTROS", 18, UITheme.ACCENT, UITheme.FONT_TITLE))
	var log: Array = GameState.service.registros
	if log.is_empty():
		_service.add_child(_wrap("Nenhum registro ainda. Cada abordagem, condução e chamado fica anotado aqui, com o que você decidiu."))
		return
	for r: Dictionary in log.slice(0, 20):
		var h := UITheme.hbox(14)
		h.add_child(UITheme.accent_bar(4, 24, TONES.get(str(r.get("tom", "neutro")), UITheme.MUTED)))
		var when := UITheme.label(str(r.get("hora", "")), 19, UITheme.MUTED, UITheme.FONT_SEMIBOLD)
		when.custom_minimum_size.x = 62
		h.add_child(when)
		var t := UITheme.label("%s — %s" % [str(r.get("texto", "")), str(r.get("lugar", ""))], 19, UITheme.TEXT)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size.x = 1010
		h.add_child(t)
		_service.add_child(h)


func _wrap(text: String) -> Label:
	var l := UITheme.label(text, 20, UITheme.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 1100
	return l
