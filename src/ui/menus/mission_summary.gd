class_name MissionSummary
extends MenuScreen
## Resumo ao concluir uma missão: tempo, evidências, decisões tomadas, variação de
## reputação, XP e patente, e o que vem a seguir.

var _title: Label
var _stats: Label
var _decisions: VBoxContainer
var _rep: VBoxContainer
var _next: Label
var _continue: Button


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
	_continue = UITheme.button("CONTINUAR EXPLORANDO", func() -> void: ui.request("resume"), 460)
	col.add_child(_continue)
	set_first_focus(_continue)


func show_summary(s: Dictionary) -> void:
	_title.text = str(s.get("title", ""))
	_stats.text = "Tempo: %s   ·   Evidências: %d   ·   +%d XP   ·   Patente: %s" % [
		Util.format_duration(float(s.get("time", 0.0))), int(s.get("evidence", 0)), int(s.get("xp", 0)), str(s.get("rank", ""))]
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


func back() -> void:
	ui.request("resume")
