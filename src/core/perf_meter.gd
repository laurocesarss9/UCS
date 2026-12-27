class_name PerfMeter
extends Node
## Quanto custa cada quadro (o quadro inteiro, a lógica com a física, o preparo do desenho e a placa de vídeo) e quanta
## memória o jogo ocupa. Serve ao painel F3 e ao teste de desempenho. Mede no relógio, porque os monitores de tempo da
## engine guardam só o pior quadro do último segundo; e pergunta a memória ao sistema, porque na versão exportada a engine
## não conta a dela.

signal measured()                    # um quadro terminou: os valores abaixo são os dele

const MB := 1048576.0
const TICKS := 100.0                 # quantas vezes por segundo o Linux conta o tempo de processador

static var _users := 0               # o painel e o teste podem medir ao mesmo tempo

var frame_ms := 0.0
var logic_ms := 0.0                  # scripts e física, na linha principal
var draw_ms := 0.0                   # preparo do desenho, no processador
var gpu_ms := 0.0                    # 0: o aparelho não informa

var _view: RID
var _last := 0
var _began := 0
var _working := false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1 << 20       # o último a processar


func _enter_tree() -> void:
	_users += 1
	_last = 0
	_view = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_view, true)
	get_tree().physics_frame.connect(_begin)
	get_tree().process_frame.connect(_next)
	RenderingServer.frame_pre_draw.connect(_end)


func _exit_tree() -> void:
	_users -= 1
	if _users == 0:
		RenderingServer.viewport_set_measure_render_time(_view, false)
	get_tree().physics_frame.disconnect(_begin)
	get_tree().process_frame.disconnect(_next)
	RenderingServer.frame_pre_draw.disconnect(_end)


## Cada volta do jogo começa no primeiro passo de física ou, sem nenhum, no quadro.
func _begin() -> void:
	if not _working:
		_working = true
		_began = Time.get_ticks_usec()


func _next() -> void:
	var now := Time.get_ticks_usec()
	if _last > 0:
		frame_ms = (now - _last) / 1000.0
		draw_ms = RenderingServer.get_frame_setup_time_cpu() + RenderingServer.viewport_get_measured_render_time_cpu(_view)
		gpu_ms = RenderingServer.viewport_get_measured_render_time_gpu(_view)
		measured.emit()
	_last = now
	_begin()


func _process(_delta: float) -> void:
	_end()


## Chamado duas vezes: pelo último nó a processar e, se há desenho, logo antes dele, com o que ficou para o fim do quadro.
func _end() -> void:
	logic_ms = (Time.get_ticks_usec() - _began) / 1000.0
	_working = false


# ------------------------------------------------------------------ o que o sistema sabe do jogo

static func video_mb() -> float:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / MB


## Memória ocupada (MB); 0 se ninguém souber. Fora do Linux só um comando do sistema responde, e leva uma fração de segundo:
## `wait` diz se quem pede pode esperar.
static func memory_mb(wait: bool = false) -> float:
	var found := 0.0
	if OS.get_name() != "Windows":
		found = _resident(_about_me("status", wait))
	elif wait:
		found = task_memory_mb(_ask("tasklist", ["/FI", "PID eq %d" % OS.get_process_id(), "/FO", "CSV", "/NH"]), OS.get_process_id())
	return found if found > 0.0 else OS.get_static_memory_usage() / MB


## A coluna de memória da linha deste processo na lista do Windows: "jogo.exe","1234","Console","1","13.716 K".
static func task_memory_mb(table: String, pid: int) -> float:
	for line in table.split("\n", false):
		var cells := line.strip_edges().trim_prefix("\"").trim_suffix("\"").split("\",\"")
		if cells.size() > 4 and cells[1] == str(pid):
			return "".join(Array(cells[4].split("")).filter(func(c: String) -> bool: return c.is_valid_int())).to_float() / 1024.0
	return 0.0


## Segundos de processador gastos até agora, somando todas as linhas de execução. −1: o sistema não diz.
static func cpu_seconds() -> float:
	var stat := _about_me("stat", true)
	var cells := stat.substr(stat.rfind(")") + 2).split(" ")          # o nome do programa pode ter espaço
	return (cells[11].to_float() + cells[12].to_float()) / TICKS if cells.size() > 12 else -1.0


static func _resident(status: String) -> float:
	var at := status.find("VmRSS:")
	return status.substr(at + 6).get_slice("kB", 0).strip_edges().to_float() / 1024.0 if at >= 0 else 0.0


## Um arquivo do sistema sobre este processo. No Android a engine não abre nada fora das pastas do jogo; um comando abre.
static func _about_me(file: String, wait: bool) -> String:
	match OS.get_name():
		"Linux":
			var f := FileAccess.open("/proc/self/" + file, FileAccess.READ)
			var lines: PackedStringArray = []
			while f != null and not f.eof_reached():        # diz ter tamanho zero: só se lê linha a linha
				lines.append(f.get_line())
			return "\n".join(lines)
		"Android" when wait:
			return _ask("cat", ["/proc/%d/%s" % [OS.get_process_id(), file]])
	return ""


static func _ask(program: String, args: PackedStringArray) -> String:
	var out: Array = []
	OS.execute(program, args, out)
	return "".join(out)
