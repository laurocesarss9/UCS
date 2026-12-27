class_name Benchmark
extends Node
## Teste de desempenho: a câmera passeia pelos lugares de data/performance/cenas.json, com a cidade viva em volta, e sai um
## relatório de quadros, processador, placa de vídeo, memória, carregamento e tamanho da cena. Quem abre é a tela de
## configurações ou a linha de comando (`-- --avaliar`, ver Main); quem compara com as metas é `ucs desempenho`.
##
## A volta é a mesma sempre, e em qualquer engine. O que anda na rua é sorteado: compare médias, não quadros. Ventura fica
## fora de cena, escondido e suspenso no ar, para ninguém parar por causa dele; mas acompanha a câmera, porque é em volta
## dele que a rua se enche.

signal arrived(index: int, total: int, title: String)

const PLAN := "res://data/performance/cenas.json"
const CLASSES := "res://data/performance/aparelhos.json"
const FORMAT := 1                      # muda quando um campo do relatório sai ou troca de sentido
const HOVER := 5.0                     # m do chão até Ventura
const PATIENCE := 20.0                 # s, além do aquecimento, à espera das células que faltam
const SLOW := [34.0, 50.0]             # ms: os dois limites com que o Google mede jogo lento no Android
const SPARE := 1.6                     # vezes a meta, no pior lugar, para valer a pena sugerir o perfil de cima
const CLOSE := 0.97                    # da meta já basta: tela travada em 60 mostra 59,9
const PER_FRAME := {
	"desenhos": RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME,
	"objetos": RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME,
	"triangulos": RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME,
}


## O que se anota enquanto uma cena é medida.
class Take:
	var frame: PackedFloat32Array = []
	var logic: PackedFloat32Array = []
	var draw: PackedFloat32Array = []
	var gpu: PackedFloat32Array = []
	var counts: Dictionary = {}        # nome → [soma, maior]

	func add(other: Take) -> void:
		frame.append_array(other.frame)
		logic.append_array(other.logic)
		draw.append_array(other.draw)
		gpu.append_array(other.gpu)
		for k: String in other.counts:
			var c: Array = counts.get(k, [0.0, 0.0])
			counts[k] = [c[0] + other.counts[k][0], maxf(c[1], other.counts[k][1])]

	func count(what: String, amount: float) -> void:
		var c: Array = counts.get(what, [0.0, 0.0])
		counts[what] = [c[0] + amount, maxf(c[1], amount)]


var _session: GameSession
var _meter: PerfMeter
var _take: Take
var _fov := 72.0
var _slow_drawing := false             # sem placa de vídeo, o aquecimento corre sem desenhar: senão a volta levaria uma hora
var _stopped := false


func _init() -> void:
	name = "Avaliador"


## Faz a volta e devolve o relatório; vazio, se alguém parou. `only`: só estas cenas; `seconds`: quanto medir em cada uma
## (0 = o que diz o plano). A sessão tem de estar no menu, sem partida.
func run(session: GameSession, load_seconds: float, only: PackedStringArray = [], seconds: float = 0.0) -> Dictionary:
	_session = session
	var plan: Dictionary = Util.load_json(PLAN)
	_fov = plan.campo_de_visao
	var scenes: Array = plan.cenas.filter(func(s: Dictionary) -> bool: return only.is_empty() or only.has(s.id))
	var clock := session.world.time_of_day.paused
	var vsync := DisplayServer.window_get_vsync_mode()
	session.prepare()
	session.world.time_of_day.paused = true
	session.player.visible = false
	session.player.process_mode = Node.PROCESS_MODE_DISABLED
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_slow_drawing = DisplayServer.get_name() != "headless" and device().por_software
	_meter = PerfMeter.new()
	add_child(_meter)
	_meter.measured.connect(_note)
	var all := Take.new()
	var done: Array[Dictionary] = []
	for i in scenes.size():
		if _stopped:
			break
		arrived.emit(i, scenes.size(), scenes[i].nome)
		done.append(await _film(scenes[i], plan.aquecer_s, seconds if seconds > 0.0 else float(scenes[i].segundos), all))
	var report := {"formato": FORMAT, "quando": Time.get_datetime_string_from_system(true) + "Z", "jogo": _version(),
		"engine": "Godot " + str(Engine.get_version_info().string), "aparelho": device(), "ajuste": setup(),
		"abrir_s": snappedf(load_seconds, 0.1), "cenas": done, "total": digest(all)}
	_meter.queue_free()
	Settings.apply()
	DisplayServer.window_set_vsync_mode(vsync)
	session.player.process_mode = Node.PROCESS_MODE_INHERIT
	session.player.visible = true
	session.player.teleport(session.world.layout.player_spawn, session.world.layout.player_spawn_yaw)
	session.world.time_of_day.paused = clock
	return {} if _stopped or done.is_empty() else report


func stop() -> void:
	_stopped = true


# ------------------------------------------------------------------ uma cena

func _film(s: Dictionary, warm: float, length: float, all: Take) -> Dictionary:
	var world := _session.world
	world.time_of_day.set_hour(s.hora)
	world.weather.set_weather(s.clima, 0.0)
	var t0 := Time.get_ticks_usec()
	_session.player.teleport(_place(s, 0.0), 0.0)      # monta o entorno na hora, como em qualquer teleporte
	_aim(s, 0.0, true)
	var jump := (Time.get_ticks_usec() - t0) / 1000.0
	_session.crowd.clear()
	_session.traffic.restart()
	if _slow_drawing:
		RenderingServer.render_loop_enabled = false
		get_viewport().disable_3d = true
	var waited := 0.0
	while not _stopped and (waited < warm or waited < warm + PATIENCE and world.streamer.pending_count() > 0):
		await get_tree().process_frame
		waited += get_process_delta_time()
	if _slow_drawing:
		RenderingServer.render_loop_enabled = true
		get_viewport().disable_3d = false
		await RenderingServer.frame_post_draw          # o primeiro desenho monta tudo e demora
	var spent := PerfMeter.cpu_seconds()
	t0 = Time.get_ticks_usec()
	await _meter.measured                              # o quadro em que se começou não conta
	_take = Take.new()
	var t := 0.0
	while not _stopped and t < length:
		_aim(s, t / length)
		await get_tree().process_frame
		t += get_process_delta_time()
	var take := _take
	_take = null
	var out := {"id": s.id, "nome": s.nome, "montar_ms": snappedf(jump, 0.1), "memoria_mb": roundi(PerfMeter.memory_mb(true)),
		"video_mb": roundi(PerfMeter.video_mb())}
	if spent >= 0.0:
		out["nucleos"] = snappedf((PerfMeter.cpu_seconds() - spent) / ((Time.get_ticks_usec() - t0) / 1e6), 0.01)
	out.merge(digest(take))
	all.add(take)
	return out


func _place(s: Dictionary, k: float) -> Vector3:
	var at := Util.vec2(s.camera[0]).lerp(Util.vec2(s.camera[1]), k)
	return Vector3(at.x, _session.world.layout.surface_height(at.x, at.y), at.y)


func _aim(s: Dictionary, k: float, cut: bool = false) -> void:
	var at := _place(s, k)
	_session.camera_rig.set_shot(at + Vector3.UP * float(s.altura), Util.vec3(s.olhar[0]).lerp(Util.vec3(s.olhar[1]), k), 0.0, cut, _fov)
	_session.player.global_position = at + Vector3.UP * HOVER


func _note() -> void:
	if _take == null:
		return
	_take.frame.append(_meter.frame_ms)
	_take.logic.append(_meter.logic_ms)
	_take.draw.append(_meter.draw_ms)
	_take.gpu.append(_meter.gpu_ms)
	for what: String in PER_FRAME:
		_take.count(what, RenderingServer.get_rendering_info(PER_FRAME[what]))
	var crowd := _session.crowd
	_take.count("gente", crowd.active.size() + crowd.routine_count())
	_take.count("figurantes", crowd.far.count if crowd.far != null else 0)
	_take.count("carros", _session.traffic.cars.size())
	_take.count("celulas", _session.world.streamer.loaded.size())


# ------------------------------------------------------------------ o relatório

## Resumo do que foi anotado: médias, o que passa em 95% dos quadros, o pior e quanto a cena tinha.
static func digest(take: Take) -> Dictionary:
	var n := take.frame.size()
	if n == 0:
		return {"quadros": 0}
	var frames := take.frame.duplicate()
	frames.sort()
	var total := 0.0
	for ms in frames:
		total += ms
	var worst := maxi(1, n / 100)
	var slowest := 0.0
	for i in worst:
		slowest += frames[n - 1 - i]
	var out := {"quadros": n, "segundos": snappedf(total / 1000.0, 0.01), "fps": snappedf(1000.0 * n / total, 0.1),
		"fps_piores_1": snappedf(1000.0 * worst / slowest, 0.1), "quadro_ms": _spread(take.frame),
		"jogo_ms": _spread(take.logic), "desenho_ms": _spread(take.draw), "placa_ms": _spread(take.gpu)}
	for limit: float in SLOW:
		out["acima_de_%d_ms" % limit] = snappedf(Array(frames).filter(func(ms: float) -> bool: return ms > limit).size() / float(n), 0.001)
	for what: String in take.counts:
		out[what] = {"media": roundi(take.counts[what][0] / n), "maior": roundi(take.counts[what][1])}
	return out


static func _spread(values: PackedFloat32Array) -> Dictionary:
	var sorted := values.duplicate()
	sorted.sort()
	var n := sorted.size()
	var total := 0.0
	for v in sorted:
		total += v
	return {"media": snappedf(total / n, 0.01), "p95": snappedf(sorted[mini(n - 1, int(n * 0.95))], 0.01), "pior": snappedf(sorted[n - 1], 0.01)}


## Em que aparelho foi. Nada que identifique quem joga: nem nome de usuário, nem pasta, nem número de série.
static func device() -> Dictionary:
	var kind := RenderingServer.get_video_adapter_type()
	var api := RenderingServer.get_video_adapter_api_version()
	return {"sistema": ("%s %s" % [OS.get_distribution_name(), OS.get_version()]).strip_edges(), "plataforma": OS.get_name(),
		"modelo": "" if OS.get_model_name() == "GenericDevice" else OS.get_model_name(),
		"processador": OS.get_processor_name(), "nucleos": OS.get_processor_count(),
		"memoria_mb": roundi(maxf(0.0, float(OS.get_memory_info().physical)) / PerfMeter.MB),
		"placa": RenderingServer.get_video_adapter_name(), "api": api, "por_software": is_software(kind, RenderingServer.get_video_adapter_name())}


## Desenho feito pelo processador: quadros e tempo da placa não dizem nada sobre um aparelho de verdade; as contagens, sim.
static func is_software(kind: RenderingDevice.DeviceType, adapter: String) -> bool:
	return kind == RenderingDevice.DEVICE_TYPE_CPU or adapter == "" or adapter.to_lower().contains("llvmpipe") \
		or adapter.to_lower().contains("swiftshader")


static func setup() -> Dictionary:
	var hz := DisplayServer.screen_get_refresh_rate()
	var size := DisplayServer.window_get_size()
	return {"perfil": Settings.quality_name, "renderizador": RenderingServer.get_current_rendering_method(), "tela": [size.x, size.y],
		"escala": snappedf(float(Settings.profile.render_scale), 0.01), "hz": 0 if is_nan(hz) or hz < 0.0 else roundi(hz),
		"sem_vsync": DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED, "versao_exportada": not OS.is_debug_build()}


## O que o relatório quer dizer para quem joga: a meta do perfil, onde pesou mais, quem segurou e o que experimentar.
static func advice(report: Dictionary) -> PackedStringArray:
	if report.aparelho.por_software:
		return ["Este aparelho desenha sem placa de vídeo: os quadros por segundo daqui não servem de medida."]
	var goal: int = goal_for(report).quadros
	var heavy: Dictionary = report.cenas[0]
	var least := INF
	var good := 0
	for s: Dictionary in report.cenas:
		good += int(s.fps >= goal * CLOSE)
		least = minf(least, s.fps)
		if s.fps < heavy.fps:
			heavy = s
	var name: String = QualityProfiles.LABELS[report.ajuste.perfil]
	var out: PackedStringArray = ["Meta do perfil %s: %d quadros por segundo. Passou em %d de %d lugares." % [name, goal, good, report.cenas.size()]]
	var cpu: float = heavy.jogo_ms.media + heavy.desenho_ms.media
	var who := "" if heavy.placa_ms.media <= 0.0 else (" Quem segura é a placa de vídeo." if heavy.placa_ms.media > cpu else " Quem segura é o processador.")
	out.append("Onde pesou mais: %s, com %d quadros por segundo.%s" % [heavy.nome, roundi(heavy.fps), who])
	var at := QualityProfiles.ORDER.find(report.ajuste.perfil)
	if good < report.cenas.size() and at > 0:
		out.append("Se incomodar, experimente o perfil %s ou uma resolução de renderização menor." % QualityProfiles.LABELS[QualityProfiles.ORDER[at - 1]])
	elif least > goal * SPARE and at < QualityProfiles.ORDER.size() - 1:
		out.append("Sobra folga: dá para experimentar o perfil %s." % QualityProfiles.LABELS[QualityProfiles.ORDER[at + 1]])
	return out


## A classe de aparelho com que o relatório se compara: a do mesmo sistema com o mesmo perfil ou, sem ela, a mais modesta.
static func goal_for(report: Dictionary) -> Dictionary:
	var kind := "android" if report.aparelho.plataforma == "Android" else "pc"
	var mine: Array = Util.load_json(CLASSES).classes.filter(func(c: Dictionary) -> bool: return c.sistema == kind)
	for c: Dictionary in mine:
		if c.perfil == report.ajuste.perfil:
			return c
	return mine[0]


static func _version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


## Grava o relatório e devolve o caminho completo ("" se não deu).
static func save(report: Dictionary, folder: String = "user://desempenho") -> String:
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join("desempenho_%s_%s.json" % [report.ajuste.perfil, str(report.quando).left(19).replace(":", "-")])
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(report, "\t", false) + "\n")
	return ProjectSettings.globalize_path(path)
