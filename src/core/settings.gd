extends Node
## Configurações do jogador (persistidas em user://settings.cfg) e aplicação do
## perfil de qualidade na janela, no viewport e no áudio.

const PATH := "user://settings.cfg"
const OVERRIDE_PATH := "user://override.cfg"
const AUDIO_BUSES: Array[String] = ["Music", "SFX", "Ambience", "Voice", "UI"]

const DEFAULTS := {
	"video/quality": "",            # "" = automático
	"video/window_mode": "fullscreen",
	"video/vsync": true,
	"video/fps_cap": -1,            # -1 = usa o perfil; 0 = ilimitado
	"video/render_scale": 0.0,      # 0 = usa o perfil
	"video/fov": 72.0,
	"video/renderer": "auto",       # auto | forward_plus | mobile | gl_compatibility (exige reinício)
	"audio/master": 0.9,
	"audio/music": 0.6,
	"audio/sfx": 0.9,
	"audio/ambience": 0.8,
	"audio/voice": 1.0,
	"audio/ui": 0.7,
	"controls/mouse_sensitivity": 1.0,
	"controls/stick_sensitivity": 1.0,
	"controls/invert_y": false,
	"controls/touch": "auto",       # auto | sempre | nunca
	"game/subtitles": true,
	"game/subtitle_size": 1.0,
	"game/auto_advance": true,
	"game/minimap": true,
	"game/ui_scale": 1.0,
	"game/day_length_min": 24.0,
}

var values: Dictionary = {}
var profile: Dictionary = {}
var quality_name := ""


func _ready() -> void:
	_setup_audio_buses()
	load_settings()
	if OS.has_feature("editor") and values["video/window_mode"] == "fullscreen":
		values["video/window_mode"] = "windowed"
	apply()


func get_value(key: String) -> Variant:
	return values.get(key, DEFAULTS.get(key))


func set_value(key: String, value: Variant, apply_now: bool = true) -> void:
	values[key] = value
	if key == "video/renderer":
		_write_renderer_override(str(value))
	if apply_now:
		apply()
	save_settings()


## Fim do programa: espera a fila de segundo plano da engine esvaziar (shaders em montagem, sobretudo). Se ela
## tiver mais de uma tarefa de baixa prioridade, a Godot 4.8 adormece as linhas de trabalho sem ninguém para
## acordá-las, e a janela trava ao fechar. A tarefa vazia entra no fim da fila: feita ela, a fila andou.
func _exit_tree() -> void:
	for i in 3:
		WorkerThreadPool.wait_for_task_completion(WorkerThreadPool.add_task(func() -> void: pass, false, "UCS: saída"))


func load_settings() -> void:
	values = DEFAULTS.duplicate(true)
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for key: String in DEFAULTS.keys():
		var parts := key.split("/")
		if cfg.has_section_key(parts[0], parts[1]):
			var v: Variant = cfg.get_value(parts[0], parts[1])
			if typeof(v) == typeof(DEFAULTS[key]) or (DEFAULTS[key] is float and v is int):
				values[key] = v


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for key: String in values.keys():
		var parts := key.split("/")
		cfg.set_value(parts[0], parts[1], values[key])
	cfg.save(PATH)


func reset_to_defaults() -> void:
	values = DEFAULTS.duplicate(true)
	_write_renderer_override("auto")
	apply()
	save_settings()


func current_quality_name() -> String:
	var q: String = values.get("video/quality", "")
	return q if QualityProfiles.PROFILES.has(q) else QualityProfiles.detect_default()


func apply() -> void:
	quality_name = current_quality_name()
	profile = QualityProfiles.profile(quality_name).duplicate(true)
	var rs: float = values.get("video/render_scale", 0.0)
	if rs > 0.0:
		profile["render_scale"] = clampf(rs, 0.5, 1.0)
	var cap: int = values.get("video/fps_cap", -1)
	if cap >= 0:
		profile["fps_cap"] = cap
	_apply_window()
	_apply_viewport()
	_apply_audio()
	EventBus.settings_changed.emit()


func touch_controls_enabled() -> bool:
	match str(values.get("controls/touch", "auto")):
		"sempre":
			return true
		"nunca":
			return false
	return DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")


func _apply_window() -> void:
	if OS.has_feature("mobile") or OS.has_feature("web") or DisplayServer.get_name() == "headless":
		return
	match str(values["video/window_mode"]):
		"fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		"exclusive":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		_:
			if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if values["video/vsync"] else DisplayServer.VSYNC_DISABLED)


func _apply_viewport() -> void:
	var vp := get_viewport()
	# Escala da interface (HUD, menus, legendas): só afeta a camada 2D (modo de stretch canvas_items)
	get_tree().root.content_scale_factor = clampf(float(values.get("game/ui_scale", 1.0)), 0.75, 1.5)
	var compat := QualityProfiles.is_compatibility_renderer()
	vp.scaling_3d_scale = float(profile["render_scale"])
	# FSR só existe no Forward+: com o renderizador do celular a engine avisa e usa o bilinear
	if RenderingServer.get_current_rendering_method() != "forward_plus" or float(profile["render_scale"]) >= 0.999:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
	match int(profile["msaa"]):
		2:
			vp.msaa_3d = Viewport.MSAA_2X
		4:
			vp.msaa_3d = Viewport.MSAA_4X
		_:
			vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if profile["fxaa"] else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_occlusion_culling = not compat
	Engine.max_fps = int(profile["fps_cap"])
	RenderingServer.directional_shadow_atlas_set_size(int(profile["shadow_size"]), true)


func _setup_audio_buses() -> void:
	for bus_name in AUDIO_BUSES:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")


func _apply_audio() -> void:
	_set_bus("Master", values["audio/master"])
	_set_bus("Music", values["audio/music"])
	_set_bus("SFX", values["audio/sfx"])
	_set_bus("Ambience", values["audio/ambience"])
	_set_bus("Voice", values["audio/voice"])
	_set_bus("UI", values["audio/ui"])


func _set_bus(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, linear <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.001)))


func _write_renderer_override(method: String) -> void:
	if method == "auto" or method == "":
		if FileAccess.file_exists(OVERRIDE_PATH):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(OVERRIDE_PATH))
		return
	var cfg := ConfigFile.new()
	cfg.set_value("rendering", "renderer/rendering_method", method)
	cfg.set_value("rendering", "renderer/rendering_method.mobile", method)
	cfg.save(OVERRIDE_PATH)
