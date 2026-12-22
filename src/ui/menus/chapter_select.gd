class_name ChapterSelect
extends MenuScreen
## Seleção de capítulos (Campaign). Um capítulo se libera quando o anterior é concluído; os que ainda
## não têm missão aparecem como "em breve".

var _list: VBoxContainer


func build() -> void:
	var col := content_column(1100)
	col.add_child(header("CAPÍTULOS", "Urban Crime Stories · Rio Underworld — campanha"))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1100, 640)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_list = UITheme.vbox(12)
	_list.custom_minimum_size.x = 1080
	scroll.add_child(_list)
	var back := UITheme.button("VOLTAR", func() -> void: ui.pop(), 260)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(back)


func refresh() -> void:
	for c in _list.get_children():
		c.queue_free()
	var done := Campaign.completed()
	var first: Button = null
	for ch: Dictionary in Campaign.chapters():
		var p := UITheme.panel(Vector2(1080, 0), UITheme.PANEL, 20)
		var h := UITheme.hbox(24)
		p.add_child(h)
		var v := UITheme.vbox(6)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(UITheme.title(str(ch.get("title", "")), 34))
		var s := UITheme.label(str(ch.get("summary", "")), 20, UITheme.MUTED)
		s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		s.custom_minimum_size.x = 760
		v.add_child(s)
		h.add_child(v)
		var mission := str(ch.get("mission", ""))
		var playable := Campaign.is_playable(ch)
		var open := playable and Campaign.is_unlocked(ch)
		var b := UITheme.button("JOGAR" if open else ("BLOQUEADO" if playable else "EM BREVE"),
			func() -> void: ui.request("play_chapter", mission), 200)
		b.disabled = not open
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(b)
		if done.has(mission):
			v.add_child(UITheme.label("Concluído", 18, UITheme.POSITIVE, UITheme.FONT_TITLE))
		elif playable and not open:
			v.add_child(UITheme.label("Conclua o capítulo anterior para liberar", 18, UITheme.ACCENT, UITheme.FONT_TITLE))
		_list.add_child(p)
		if open and first == null:
			first = b
	set_first_focus(first)
