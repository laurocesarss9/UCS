class_name CinematicOverlay
extends Control
## Camadas de apresentação acima de tudo: faixas de cinema (letterbox), cartela de título,
## indicador "segure para pular" e o fade para preto usado por cinemáticas e respawn.

var _top: ColorRect
var _bottom: ColorRect
var _fade: ColorRect
var _title_box: VBoxContainer
var _title: Label
var _subtitle: Label
var _skip_box: HBoxContainer
var _skip_bar: ProgressBar
var _bars := 0.0
var _bars_target := 0.0
var _title_timer := 0.0
var _title_total := 1.0
var _fade_tween: Tween

## Altura de cada faixa de cinema, como fração da altura da tela.
const BAR_FRACTION := 0.11


func _ready() -> void:
	UITheme.fill(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_top = _bar()
	_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_bottom = _bar()
	_bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_title_box = UITheme.vbox(4)
	_title_box.set_anchors_preset(Control.PRESET_CENTER)
	_title_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_title_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	_title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_title_box.modulate.a = 0.0
	_title_box.visible = false
	_title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE     # esta camada fica acima dos menus: não pode segurar cliques
	add_child(_title_box)
	_title = UITheme.title("", 92, UITheme.TEXT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle = UITheme.label("", 30, UITheme.ACCENT, UITheme.FONT_TITLE)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_box.add_child(_title)
	_title_box.add_child(_subtitle)
	_skip_box = UITheme.hbox(10)
	UITheme.anchor(_skip_box, Control.PRESET_BOTTOM_RIGHT, Vector2(-40, -40))
	_skip_box.visible = false
	_skip_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_skip_box)
	_skip_box.add_child(UITheme.label("Segure para pular", 18, UITheme.MUTED, UITheme.FONT_SEMIBOLD))
	_skip_bar = ProgressBar.new()
	_skip_bar.show_percentage = false
	_skip_bar.custom_minimum_size = Vector2(120, 6)
	_skip_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_skip_bar.max_value = 1.0
	_skip_box.add_child(_skip_bar)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UITheme.fill(_fade)
	add_child(_fade)
	EventBus.letterbox_requested.connect(func(on: bool) -> void: _bars_target = 1.0 if on else 0.0)
	EventBus.title_card_requested.connect(show_title)
	EventBus.fade_requested.connect(fade)
	EventBus.skip_progress.connect(func(f: float) -> void:
		_skip_box.visible = f > 0.0
		_skip_bar.value = f)


func _bar() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color.BLACK
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r


func _process(delta: float) -> void:
	_bars = move_toward(_bars, _bars_target, delta * 2.2)
	var h := size.y * BAR_FRACTION * (_bars * _bars * (3.0 - 2.0 * _bars))
	_top.size = Vector2(size.x, h)
	_top.position = Vector2.ZERO
	_bottom.size = Vector2(size.x, h)
	_bottom.position = Vector2(0, size.y - h)
	if _title_timer > 0.0:
		_title_timer -= delta
		var t := _title_total - _title_timer
		_title_box.modulate.a = clampf(minf(t / 1.2, _title_timer / 1.0), 0.0, 1.0)
		_title_box.visible = _title_timer > 0.0


func show_title(title: String, subtitle: String, duration: float) -> void:
	if title == "" and subtitle == "":
		_title_timer = 0.0
		_title_box.visible = false
		return
	_title.text = title
	_subtitle.text = subtitle.to_upper()
	_title_total = maxf(duration, 1.5)
	_title_timer = _title_total


## Fade para preto (to_black) ou de volta (false).
func fade(to_black: bool, duration: float) -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_fade_tween.tween_property(_fade, "color:a", 1.0 if to_black else 0.0, maxf(duration, 0.01))


func set_black(on: bool) -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade.color.a = 1.0 if on else 0.0


func letterbox_active() -> bool:
	return _bars_target > 0.0
