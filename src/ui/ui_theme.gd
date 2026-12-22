class_name UITheme
extends RefCounted
## Identidade visual da interface UCS: paleta, fontes (Barlow, OFL) e o Theme do Godot
## construído em código, além de fábricas de widgets usadas por todas as telas.

const BG := Color("#0E1116")
const PANEL := Color(0.055, 0.067, 0.086, 0.78)
const PANEL_SOLID := Color("#141920")
const PANEL_LIGHT := Color("#1C232C")
const LINE := Color(1, 1, 1, 0.08)
const ACCENT := Color("#F5B70A")
const TEAL := Color("#1FB5A8")
const DANGER := Color("#E5484D")
const POSITIVE := Color("#4CC38A")
const TEXT := Color("#F1F3F5")
const MUTED := Color("#9AA4AF")

const FONT_REGULAR := "res://assets/fonts/Barlow-Regular.woff2"
const FONT_SEMIBOLD := "res://assets/fonts/Barlow-SemiBold.woff2"
const FONT_TITLE := "res://assets/fonts/BarlowCondensed-Bold.woff2"
const FONT_CONDENSED := "res://assets/fonts/BarlowCondensed-Medium.woff2"

static var _theme: Theme
static var _fonts: Dictionary = {}


static func font(path: String) -> Font:
	if _fonts.has(path):
		return _fonts[path]
	var f: Font = load(path) if ResourceLoader.exists(path) else ThemeDB.fallback_font
	_fonts[path] = f
	return f


static func title_font() -> Font:
	return font(FONT_TITLE)


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font(FONT_REGULAR)
	t.default_font_size = 22
	# Rótulos
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.55))
	t.set_constant("shadow_offset_x", "Label", 0)
	t.set_constant("shadow_offset_y", "Label", 2)
	# Painéis
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 6, 18))
	t.set_stylebox("panel", "Panel", box(PANEL, 6, 0))
	# Botões
	t.set_font("font", "Button", font(FONT_TITLE))
	t.set_font_size("font_size", "Button", 26)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", BG)
	t.set_color("font_focus_color", "Button", BG)
	t.set_color("font_pressed_color", "Button", BG)
	t.set_color("font_disabled_color", "Button", Color(MUTED, 0.5))
	t.set_stylebox("normal", "Button", box(Color(1, 1, 1, 0.06), 4, 0, Vector2(22, 10)))
	t.set_stylebox("hover", "Button", box(ACCENT, 4, 0, Vector2(22, 10)))
	t.set_stylebox("focus", "Button", box(ACCENT, 4, 0, Vector2(22, 10)))
	t.set_stylebox("pressed", "Button", box(ACCENT.darkened(0.15), 4, 0, Vector2(22, 10)))
	t.set_stylebox("disabled", "Button", box(Color(1, 1, 1, 0.03), 4, 0, Vector2(22, 10)))
	t.set_constant("h_separation", "Button", 10)
	# Seletores, sliders, caixas
	for cls in ["OptionButton", "CheckButton", "CheckBox"]:
		t.set_font("font", cls, font(FONT_SEMIBOLD))
		t.set_font_size("font_size", cls, 21)
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, ACCENT)
		t.set_color("font_focus_color", cls, ACCENT)
		t.set_color("font_pressed_color", cls, TEXT)
		t.set_stylebox("normal", cls, box(Color(1, 1, 1, 0.05), 4, 0, Vector2(14, 8)))
		t.set_stylebox("hover", cls, box(Color(1, 1, 1, 0.1), 4, 0, Vector2(14, 8)))
		t.set_stylebox("focus", cls, outline(ACCENT, 4))
		t.set_stylebox("pressed", cls, box(Color(1, 1, 1, 0.12), 4, 0, Vector2(14, 8)))
	t.set_stylebox("slider", "HSlider", box(Color(1, 1, 1, 0.12), 3, 0, Vector2(0, 3)))
	t.set_stylebox("grabber_area", "HSlider", box(ACCENT, 3, 0, Vector2(0, 3)))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(ACCENT.lightened(0.2), 3, 0, Vector2(0, 3)))
	t.set_stylebox("focus", "HSlider", outline(ACCENT, 3))
	t.set_stylebox("background", "ProgressBar", box(Color(1, 1, 1, 0.1), 3, 0))
	t.set_stylebox("fill", "ProgressBar", box(ACCENT, 3, 0))
	t.set_color("font_color", "ProgressBar", TEXT)
	# Abas
	t.set_font("font", "TabBar", font(FONT_TITLE))
	t.set_font_size("font_size", "TabBar", 24)
	t.set_color("font_selected_color", "TabBar", ACCENT)
	t.set_color("font_unselected_color", "TabBar", MUTED)
	t.set_color("font_hovered_color", "TabBar", TEXT)
	t.set_stylebox("tab_selected", "TabBar", underline(ACCENT))
	t.set_stylebox("tab_unselected", "TabBar", box(Color(0, 0, 0, 0), 0, 0, Vector2(16, 8)))
	t.set_stylebox("tab_hovered", "TabBar", box(Color(1, 1, 1, 0.05), 0, 0, Vector2(16, 8)))
	t.set_stylebox("tab_focus", "TabBar", outline(ACCENT, 2))
	t.set_stylebox("panel", "TabContainer", box(Color(0, 0, 0, 0), 0, 0))
	t.set_font("font", "TabContainer", font(FONT_TITLE))
	t.set_font_size("font_size", "TabContainer", 24)
	t.set_color("font_selected_color", "TabContainer", ACCENT)
	t.set_color("font_unselected_color", "TabContainer", MUTED)
	t.set_color("font_hovered_color", "TabContainer", TEXT)
	t.set_stylebox("tab_selected", "TabContainer", underline(ACCENT))
	t.set_stylebox("tab_unselected", "TabContainer", box(Color(0, 0, 0, 0), 0, 0, Vector2(16, 8)))
	t.set_stylebox("tab_hovered", "TabContainer", box(Color(1, 1, 1, 0.05), 0, 0, Vector2(16, 8)))
	t.set_stylebox("tab_focus", "TabContainer", outline(ACCENT, 2))
	# Menus suspensos
	t.set_stylebox("panel", "PopupMenu", box(PANEL_SOLID, 4, 6))
	t.set_font("font", "PopupMenu", font(FONT_SEMIBOLD))
	t.set_font_size("font_size", "PopupMenu", 20)
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", BG)
	t.set_stylebox("hover", "PopupMenu", box(ACCENT, 3, 0))
	t.set_stylebox("panel", "TooltipPanel", box(PANEL_SOLID, 4, 8))
	t.set_stylebox("scroll", "VScrollBar", box(Color(1, 1, 1, 0.04), 3, 0, Vector2(4, 0)))
	t.set_stylebox("grabber", "VScrollBar", box(Color(1, 1, 1, 0.2), 3, 0, Vector2(4, 0)))
	t.set_stylebox("grabber_highlight", "VScrollBar", box(ACCENT, 3, 0, Vector2(4, 0)))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(ACCENT, 3, 0, Vector2(4, 0)))
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font("normal_font", "RichTextLabel", font(FONT_REGULAR))
	t.set_font("bold_font", "RichTextLabel", font(FONT_SEMIBOLD))
	t.set_font_size("normal_font_size", "RichTextLabel", 22)
	t.set_font_size("bold_font_size", "RichTextLabel", 22)
	_theme = t
	return t


## Letra inclinada, para o que foi escrito à mão (caderno, mural de anotações).
static func hand_font() -> Font:
	if not _fonts.has("hand"):
		var f := FontVariation.new()
		f.base_font = font(FONT_CONDENSED)
		f.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.2, 1), Vector2.ZERO)
		_fonts["hand"] = f
	return _fonts["hand"]


static func box(col: Color, radius: int = 4, pad: int = 0, pad_xy: Vector2 = Vector2(-1, -1)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	var px := pad if pad_xy.x < 0.0 else int(pad_xy.x)
	var py := pad if pad_xy.y < 0.0 else int(pad_xy.y)
	sb.content_margin_left = px
	sb.content_margin_right = px
	sb.content_margin_top = py
	sb.content_margin_bottom = py
	sb.anti_aliasing = true
	return sb


static func outline(col: Color, radius: int = 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	return sb


static func underline(col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = col
	sb.border_width_bottom = 3
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


# ------------------------------------------------------------------ fábricas
static func label(text: String, size: int = 22, col: Color = TEXT, font_path: String = FONT_REGULAR) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(font_path))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


## Texto solto por cima do mundo, sem painel atrás: um contorno o mantém legível até sobre calçada ao sol.
static func over_world(l: Label) -> Label:
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.8))
	return l


static func title(text: String, size: int = 40, col: Color = TEXT) -> Label:
	return label(text, size, col, FONT_TITLE)


static func button(text: String, callback: Callable = Callable(), min_width: float = 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	if min_width > 0.0:
		b.custom_minimum_size.x = min_width
	if callback.is_valid():
		b.pressed.connect(callback)
	b.mouse_entered.connect(func() -> void:
		if not b.disabled:
			b.grab_focus())
	b.focus_entered.connect(func() -> void: AudioManager.play_ui("hover", -8.0))
	b.pressed.connect(func() -> void: AudioManager.play_ui("confirm", -4.0))
	return b


static func panel(min_size: Vector2 = Vector2.ZERO, col: Color = PANEL, pad: int = 18) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(col, 6, pad))
	p.custom_minimum_size = min_size
	return p


static func vbox(sep: int = 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep: int = 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func accent_bar(width: float = 64.0, height: float = 5.0, col: Color = ACCENT) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.custom_minimum_size = Vector2(width, height)
	r.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return r


## Logotipo "UCS / RIO UNDERWORLD" composto com tipografia (identidade original da franquia).
static func logo(scale: float = 1.0) -> VBoxContainer:
	var v := vbox(int(-6 * scale))
	var top := hbox(int(14 * scale))
	var ucs := title("UCS", int(118 * scale), ACCENT)
	top.add_child(ucs)
	var tag := vbox(int(-8 * scale))
	tag.alignment = BoxContainer.ALIGNMENT_CENTER
	tag.add_child(label("URBAN", int(26 * scale), TEXT, FONT_TITLE))
	tag.add_child(label("CRIME", int(26 * scale), TEXT, FONT_TITLE))
	tag.add_child(label("STORIES", int(26 * scale), TEXT, FONT_TITLE))
	top.add_child(tag)
	v.add_child(top)
	var sub := title("RIO UNDERWORLD", int(54 * scale), TEXT)
	v.add_child(sub)
	var bar := hbox(0)
	bar.add_child(accent_bar(150 * scale, 6 * scale, ACCENT))
	bar.add_child(accent_bar(60 * scale, 6 * scale, TEAL))
	v.add_child(bar)
	return v


static func fill(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


## Prende o controle a um ponto da tela (canto, borda ou centro) a uma distância `margin` desse
## ponto. O controle fica do tamanho mínimo e cresce para dentro da tela a partir dali (no canto
## inferior direito, para cima e para a esquerda; no centro, para os dois lados). Ao contrário de
## ajustar `position`, funciona igual dentro ou fora da árvore e acompanha mudanças de resolução.
static func anchor(c: Control, preset: Control.LayoutPreset, margin: Vector2 = Vector2.ZERO) -> Control:
	c.set_anchors_preset(preset)
	var gh := Control.GROW_DIRECTION_END
	var gv := Control.GROW_DIRECTION_END
	if preset in [Control.PRESET_TOP_RIGHT, Control.PRESET_CENTER_RIGHT, Control.PRESET_BOTTOM_RIGHT]:
		gh = Control.GROW_DIRECTION_BEGIN
	elif preset in [Control.PRESET_CENTER_TOP, Control.PRESET_CENTER_BOTTOM, Control.PRESET_CENTER]:
		gh = Control.GROW_DIRECTION_BOTH
	if preset in [Control.PRESET_BOTTOM_LEFT, Control.PRESET_BOTTOM_RIGHT, Control.PRESET_CENTER_BOTTOM]:
		gv = Control.GROW_DIRECTION_BEGIN
	elif preset in [Control.PRESET_CENTER_LEFT, Control.PRESET_CENTER_RIGHT, Control.PRESET_CENTER]:
		gv = Control.GROW_DIRECTION_BOTH
	c.grow_horizontal = gh
	c.grow_vertical = gv
	c.offset_left = margin.x
	c.offset_right = margin.x
	c.offset_top = margin.y
	c.offset_bottom = margin.y
	return c
