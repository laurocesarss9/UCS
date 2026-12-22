class_name MissionSummary
extends MenuScreen
## Resumo ao concluir uma missão: tempo, evidências, decisões tomadas, variação de
## reputação, XP e patente, e o que vem a seguir (com atalho para o próximo capítulo, se houver).

var _title: Label
var _stats: Label
var _decisions: VBoxContainer
var _rep: VBoxContainer
var _next: Label
var _next_chapter: Button
var _continue: Button
var _next_mission := ""


func _init() -> void:
	super()
	dim_alpha = 0.86


func build() -> void:
	var col := content_column(1100)
	col.add_child(UITheme.label("MISSÃO CONCLUÍDA", 24, UITheme.ACCENT, UITheme.FONT_TITLE))
	_title = UITheme.title("", 60)
	col.add_child(_title)
	_stats = UITheme.label("", 22, UITheme.MUTED, UITheme.FONT_SEMIBOLD)
	col.add_child(_stats)
	col.add_child(UITheme.label("SUAS DECISÕES", 19, UITheme.ACCENT, UITheme.FONT_TITLE))
	_decisions = UITheme.vbox(6)
	col.add_child(_decisions)
	col.add_child(UITheme.label("REPUTAÇÃO", 19, UITheme.ACCENT, UITheme.FONT_TITLE))
	_rep = UITheme.vbox(4)
	col.add_child(_rep)
	_next = UITheme.label("", 21, UITheme.TEXT)
	_next.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_next.custom_minimum_size.x = 1000
	col.add_child(_next)
	var row := UITheme.hbox(16)
	col.add_child(row)
	_next_chapter = UITheme.button("", func() -> void: ui.request("play_chapter", _next_mission), 560)
	row.add_child(_next_chapter)
	_continue = UITheme.button("CONTINUAR EXPLORANDO", func() -> void: ui.request("resume"), 420)
	row.add_child(_continue)
	set_first_focus(_continue)


func show_summary(s: Dictionary) -> void:
	_title.text = str(s.get("title", ""))
	var stats: Array[String] = ["Tempo: " + Util.format_duration(float(s.get("time", 0.0)))]
	var tally: Dictionary = s.get("case", {})
	if not tally.is_empty():
		stats.append("Evidências: %d de %d" % [tally.evidencias, tally.evidencias_total])
		stats.append("Ligações: %d de %d" % [tally.ligacoes, tally.ligacoes_total])
	stats.append("+%d XP" % int(s.get("xp", 0)))
	stats.append("Patente: " + str(s.get("rank", "")))
	_stats.text = "   ·   ".join(stats)
	for c in _decisions.get_children():
		c.queue_free()
	for d: Variant in s.get("decisions", []):
		var l := UITheme.label("•  " + str(d), 21, UITheme.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 1000
		_decisions.add_child(l)
	for c in _rep.get_children():
		c.queue_free()
	var rep: Dictionary = s.get("reputation", {})
	for f: String in GameState.FACTIONS:
		var dv := int(rep.get(f, 0))
		var col := UITheme.POSITIVE if dv > 0 else (UITheme.DANGER if dv < 0 else UITheme.MUTED)
		_rep.add_child(UITheme.label("%s  %+d" % [str(GameState.FACTIONS[f]), dv], 21, col, UITheme.FONT_SEMIBOLD))
	_next.text = str(s.get("next", ""))
	_next_mission = str(s.get("next_mission", ""))
	var ch := Campaign.chapter_of(_next_mission)
	_next_chapter.visible = not ch.is_empty() and Campaign.is_playable(ch)
	_next_chapter.text = str(ch.get("title", "")).to_upper()
	set_first_focus(_next_chapter if _next_chapter.visible else _continue)


func back() -> void:
	ui.request("resume")
