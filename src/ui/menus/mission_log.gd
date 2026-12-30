class_name MissionLog
extends MenuScreen
## Caderno de ocorrências: missão atual, evidências (exame de perto e anotações), ligações entre elas,
## inventário, carreira (patente, XP, carteira e reputação com Comunidade, Corporação e Imprensa) e folha de
## serviço (contadores e registros das abordagens, conduções e chamados).

const WIDTH := 1700.0
const TAB_EVIDENCE := 1
const TAB_LINKS := 2

var evidence: EvidenceTab
var links: LinksTab
var _latest := ""                    # evidência recolhida desde a última vez que o caderno foi aberto
var _tabs: TabContainer
var _shoulder: Label
var _mission: VBoxContainer
var _inventory: VBoxContainer
var _career: VBoxContainer
var _service: VBoxContainer

const TONES := {"positivo": UITheme.POSITIVE, "negativo": UITheme.DANGER, "neutro": UITheme.MUTED}


func _init() -> void:
	super()
	dim_alpha = 0.93


func build() -> void:
	room.y = 1000.0        # o exame de perto e o mural precisam de altura
	var col := content_column(WIDTH)
	(col.get_parent() as MarginContainer).add_theme_constant_override("margin_top", 48)
	(col.get_parent() as MarginContainer).add_theme_constant_override("margin_bottom", 40)
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 14)
	var top := UITheme.hbox(20)
	col.add_child(top)
	var head := header("CADERNO DE OCORRÊNCIAS", "Soldado Davi Ventura · Grupamento Carcará")
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(head)
	_shoulder = UITheme.label("LB / RB  troca de aba", 19, UITheme.MUTED, UITheme.FONT_SEMIBOLD)
	_shoulder.size_flags_vertical = Control.SIZE_SHRINK_END
	top.add_child(_shoulder)
	var b := UITheme.button("VOLTAR", back, 180)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.size_flags_vertical = Control.SIZE_SHRINK_END
	top.add_child(b)
	_tabs = TabContainer.new()
	_tabs.custom_minimum_size.x = WIDTH
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_tabs)
	_mission = _tab("MISSÃO")
	evidence = EvidenceTab.new()
	links = LinksTab.new()
	_pad(evidence, "EVIDÊNCIAS")
	_pad(links, "LIGAÇÕES")
	_inventory = _tab("INVENTÁRIO")
	_career = _tab("CARREIRA")
	_service = _tab("FOLHA DE SERVIÇO")
	evidence.changed.connect(_mark_tabs)
	links.changed.connect(_mark_tabs)
	evidence.links_requested.connect(func() -> void:
		links.case_id = CaseFiles.case_of(evidence.selected)
		show_tab(TAB_LINKS))
	_tabs.tab_changed.connect(_on_tab)
	EventBus.evidence_collected.connect(func(id: String) -> void: _latest = id)
	set_first_focus(_tabs.get_tab_bar())


## Aba de altura cheia, sem rolagem própria.
func _pad(content: Control, title: String) -> void:
	var pad := MarginContainer.new()
	pad.name = title
	pad.add_theme_constant_override("margin_top", 16)
	pad.add_child(content)
	_tabs.add_child(pad)


func show_tab(index: int) -> void:
	_tabs.current_tab = index


func _on_tab(index: int) -> void:
	if index == TAB_EVIDENCE:
		evidence.refresh(evidence.selected)
	elif index == TAB_LINKS:
		links.refresh()
	_mark_tabs()


## Um ponto ao lado do nome avisa que há o que examinar ou o que ligar.
func _mark_tabs() -> void:
	_tabs.set_tab_title(TAB_EVIDENCE, "EVIDÊNCIAS" + ("  •" if CaseFiles.unexamined() > 0 else ""))
	_tabs.set_tab_title(TAB_LINKS, "LIGAÇÕES" + ("  •" if CaseFiles.answerable() > 0 else ""))


func _process(_delta: float) -> void:
	if visible:
		_shoulder.visible = InputConfig.last_device == "gamepad"


func _unhandled_input(event: InputEvent) -> void:
	if visible:
		if event.is_action_pressed("tab_next") or event.is_action_pressed("tab_prev"):
			_tabs.current_tab = posmod(_tabs.current_tab + (1 if event.is_action_pressed("tab_next") else -1), _tabs.get_tab_count())
			_focus_tab()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("ui_cancel") and _tabs.current_tab == TAB_LINKS and links.let_go():
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("mission_log"):
			back()
			get_viewport().set_input_as_handled()
			return
	super(event)


func _focus_tab() -> void:
	if _tabs.current_tab == TAB_EVIDENCE and evidence.selected != "":
		evidence.focus_list()
	elif _tabs.current_tab == TAB_LINKS:
		links.focus_first()
	else:
		_tabs.get_tab_bar().grab_focus()


func _tab(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(scroll)
	var v := UITheme.vbox(12)
	v.custom_minimum_size.x = WIDTH - 30.0
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", 18)
	pad.add_child(v)
	scroll.add_child(pad)
	return v


func refresh() -> void:
	for box: VBoxContainer in [_mission, _inventory, _career, _service]:
		for c in box.get_children():
			c.queue_free()
	_fill_mission()
	# com prova nova no caderno, ele já abre nela
	evidence.refresh(_latest)
	links.refresh()
	if _latest != "" and evidence.selected == _latest:
		_tabs.current_tab = TAB_EVIDENCE
	_latest = ""
	_mark_tabs()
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
		var p := UITheme.panel(Vector2(1200, 0), Color(1, 1, 1, 0.05), 16)
		var v := UITheme.vbox(4)
		v.add_child(UITheme.title(str(info.get("name", id)), 28))
		v.add_child(_wrap(str(info.get("description", ""))))
		p.add_child(v)
		box.add_child(p)


func _fill_career() -> void:
	_career.add_child(UITheme.title(GameState.rank_name(), 40, UITheme.ACCENT))
	var nxt := GameState.next_rank_xp()
	_career.add_child(UITheme.label("%d XP%s" % [GameState.xp, (" · próxima patente em %d XP" % nxt) if nxt > GameState.xp else ""], 21, UITheme.MUTED))
	_career.add_child(UITheme.label("CARTEIRA", 18, UITheme.ACCENT, UITheme.FONT_TITLE))
	_career.add_child(UITheme.label(Util.money(GameState.money), 24, UITheme.TEXT, UITheme.FONT_SEMIBOLD))
	_career.add_child(_wrap("Soldo de %s: %s por turno de serviço. %s Ele depende só do tempo e da patente." % [
		GameState.rank_name(), Util.money(GameState.rank_pay()), _next_pay()]))
	if InternalAffairs.owed() > 0:
		var held := GameState.service_total(InternalAffairs.HELD)
		_career.add_child(_wrap("Dinheiro de motorista: %s. %sPara fechar a conta, conte à escrivã Telma, na Delegacia Distrital, e devolva." % [
			Util.money(InternalAffairs.owed()), "" if held == 0 else "A Corregedoria segura %s. " % ("o próximo soldo" if held == 1 else "os próximos %d soldos" % held)]))
	if GameState.spare_kits > 0:
		_career.add_child(_wrap("No bolso: %d %s da farmácia, além dos que a base entrega." % [GameState.spare_kits, "curativo" if GameState.spare_kits == 1 else "curativos"]))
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


func _next_pay() -> String:
	var left := ceili(Payroll.time_left() / 60.0)
	if left == 0:
		return "O próximo entra assim que você estiver livre."
	return "O próximo entra com mais %d %s de serviço%s." % [left, "minuto" if left == 1 else "minutos", ", e a folga não conta" if GameState.off_duty else ""]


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
