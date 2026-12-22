class_name CreditsScreen
extends MenuScreen
## Créditos e avisos de licença.

func build() -> void:
	var col := content_column(1000)
	col.add_child(header("CRÉDITOS", "UCS: Rio Underworld · versão %s" % ProjectSettings.get_setting("application/config/version")))
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.custom_minimum_size = Vector2(1000, 0)
	t.text = "\n".join([
		"[b]Urban Crime Stories (UCS)[/b] é uma franquia fictícia. Todos os personagens, empresas, grupos e acontecimentos são inventados; qualquer semelhança é coincidência.",
		"",
		"[color=#F5B70A][b]Direção, design, programação, mundo, narrativa e áudio procedural[/b][/color]",
		"Equipe UCS (desenvolvimento assistido por IA)",
		"",
		"[color=#F5B70A][b]Tecnologia[/b][/color]",
		"Godot Engine 4.8 — licença MIT (godotengine.org)",
		"Jolt Physics — licença MIT",
		"",
		"[color=#F5B70A][b]Tipografia[/b][/color]",
		"Barlow e Barlow Condensed, de Jeremy Tribby — SIL Open Font License 1.1",
		"",
		"[color=#F5B70A][b]Agradecimentos[/b][/color]",
		"A todos que vivem, trabalham e constroem o Rio de Janeiro de verdade — no asfalto e no morro.",
	])
	col.add_child(t)
	var b := UITheme.button("VOLTAR", func() -> void: ui.pop(), 260)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(b)
	set_first_focus(b)
