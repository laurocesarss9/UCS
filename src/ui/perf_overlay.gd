class_name PerfOverlay
extends PanelContainer
## Painel de desempenho (F3): FPS, tempo de quadro, chamadas de desenho, primitivas,
## memória de vídeo, NPCs ativos, perfil de qualidade, renderizador e células do mapa carregadas.

var crowd: Crowd
var streamer: CellStreamer
var fleet: Fleet
var traffic: Traffic
var _label: Label
var _accum := 0.0


func _ready() -> void:
	add_theme_stylebox_override("panel", UITheme.box(Color(0, 0, 0, 0.7), 4, 10))
	position = Vector2(36, 300)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_label = UITheme.label("", 17, Color("#B8F5B0"), UITheme.FONT_SEMIBOLD)
	add_child(_label)
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_perf"):
		visible = not visible


func _process(delta: float) -> void:
	if not visible:
		return
	_accum += delta
	if _accum < 0.25:
		return
	_accum = 0.0
	var fps := Engine.get_frames_per_second()
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var objs := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	var vram := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
	var mem := OS.get_static_memory_usage() / 1048576.0
	var lines := [
		"FPS %d  (%.1f ms)" % [fps, 1000.0 / maxf(fps, 1.0)],
		"Draw calls %d · objetos %d" % [draws, objs],
		"Primitivas %.0fk" % (prims / 1000.0),
		"VRAM %.0f MB · RAM %.0f MB" % [vram, mem],
		"NPCs %d (%d com agenda) · figurantes %d · física %d Hz" % [
			(crowd.active.size() + crowd.routine_count()) if crowd != null else 0,
			crowd.routine_count() if crowd != null else 0,
			crowd.far.count if crowd != null and crowd.far != null else 0, Engine.physics_ticks_per_second],
		"Qualidade %s · %s" % [Settings.current_quality_name(), RenderingServer.get_current_rendering_method()],
	]
	if streamer != null and is_instance_valid(streamer):
		lines.append(streamer.summary())
	if fleet != null and is_instance_valid(fleet):
		lines.append(fleet.summary())
	if traffic != null and is_instance_valid(traffic):
		lines.append(traffic.summary())
	_label.text = "\n".join(lines)
