class_name PauseMenu
extends MenuScreen
## Pausa: retomar, mapa, caderno, configurações, salvar, menu principal e sair.

var _status: Label
var _first: Button


func build() -> void:
	var col := content_column(600)
	col.add_child(header("PAUSA", ""))
	_status = UITheme.label("", 20, UITheme.MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 600
	col.add_child(_status)
	var b := UITheme.vbox(8)
	col.add_child(b)
	_first = UITheme.button("CONTINUAR", func() -> void: ui.request("resume"), 420)
	b.add_child(_first)
	b.add_child(UITheme.button("MAPA DA CIDADE", func() -> void: ui.push(ui.map_screen), 420))
	b.add_child(UITheme.button("CADERNO DE OCORRÊNCIAS", func() -> void: ui.push(ui.mission_log), 420))
	b.add_child(UITheme.button("CONFIGURAÇÕES", func() -> void: ui.push(ui.settings), 420))
	b.add_child(UITheme.button("SALVAR JOGO", _save, 420))
	b.add_child(UITheme.button("MENU PRINCIPAL", _ask_menu, 420))
	if not OS.has_feature("web") and not OS.has_feature("mobile"):
		b.add_child(UITheme.button("SAIR DO JOGO", _ask_quit, 420))
	set_first_focus(_first)


func _ask_menu() -> void:
	ui.confirm("Voltar ao menu principal?", "O progresso desde o último salvamento automático será perdido.",
		func() -> void: ui.request("quit_to_menu"))


func _ask_quit() -> void:
	ui.confirm("Sair do jogo?", "O progresso desde o último salvamento automático será perdido.",
		func() -> void: ui.request("quit_game"))


func refresh() -> void:
	var m := MissionManager.active_mission()
	var parts: Array[String] = []
	if not m.is_empty():
		parts.append("%s — %s" % [str(m.get("title", "")), MissionManager.objective_text()])
	else:
		parts.append("Exploração livre")
	parts.append("Tempo de jogo: %s" % Util.format_duration(GameState.play_time))
	_status.text = "\n".join(parts)


func _save() -> void:
	if SaveSystem.save_game():
		EventBus.notify("Jogo salvo.", "positive")
		_status.text += "\nJogo salvo."


func back() -> void:
	ui.request("resume")
