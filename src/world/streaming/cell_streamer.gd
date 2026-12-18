class_name CellStreamer
extends Node
## Carrega e descarrega a camada de detalhe do mapa por célula de 128 m em volta do jogador e da
## câmera. A montagem de cada célula (DetailBuilder) roda no WorkerThreadPool; o thread principal
## só transforma o resultado em malhas, colisão e letreiros, com um orçamento de tempo por quadro.
##
## - Raio de carga: o alcance visual da vegetação (380 m) × escala de detalhe do perfil de
##   qualidade, com piso de 170 m. Descarga só depois de 64 m a mais (histerese).
## - Teleporte do jogador (EventBus.player_teleported) e corte de câmera para longe: o entorno
##   imediato (NEAR_RADIUS) é montado na hora, em paralelo, antes do próximo quadro.
## - prefetch(pos, s): ponto de interesse temporário (ex.: o próximo plano do menu).

const CELL := CellBatcher.CELL
const BASE_RADIUS := 380.0
const MIN_RADIUS := 170.0
const MARGIN := 16.0
const UNLOAD_EXTRA := 64.0
const NEAR_RADIUS := 160.0
const CAMERA_JUMP := 60.0
const MAX_JOBS := 2
const COMMIT_BUDGET_USEC := 3000


## Montagem de uma célula numa thread de fundo.
class Job:
	var cell: Vector2i
	var layout: CityLayout
	var items: Dictionary
	var result: Dictionary = {}
	var task_id := -1
	var noted := false

	func run() -> void:
		result = DetailBuilder.build_cell(layout, items)


var layout: CityLayout
var index: DetailIndex
var root: Node3D
var colliders: StaticColliders
var range_scale := 1.0
var radius := BASE_RADIUS
## Desliga a carga automática (testes que controlam tudo com ensure_loaded/load_all).
var auto := true

## Vector2i → {"node", "body", "verts", "shapes", "labels"}
var loaded: Dictionary = {}
var stats := {"built": 0, "unloaded": 0, "sync_loads": 0, "build_ms_total": 0.0, "build_ms_max": 0.0,
	"commit_ms_max": 0.0}

var _jobs: Dictionary = {}      # Vector2i → Job em andamento
var _ready: Array[Job] = []     # resultados prontos esperando o thread principal
var _foci: Array[Vector3] = []
var _hints: Array = []          # [posição, tempo restante]
var _last_cam := Vector3.INF


func setup(p_layout: CityLayout, p_index: DetailIndex, p_root: Node3D, p_colliders: StaticColliders,
		p_range_scale: float) -> void:
	layout = p_layout
	index = p_index
	root = p_root
	colliders = p_colliders
	range_scale = p_range_scale
	radius = maxf(BASE_RADIUS * range_scale, MIN_RADIUS) + MARGIN
	PropBuilder.sphere_arrays()  # aquece o cache estático antes de qualquer thread usar
	if not EventBus.player_teleported.is_connected(_on_player_teleported):
		EventBus.player_teleported.connect(_on_player_teleported)


# ------------------------------------------------------------------ API

## Monta agora (em paralelo, esperando terminar) as células a até `r` metros de `pos`.
## Retorna quantas células foram montadas.
func ensure_loaded(pos: Vector3, r: float = NEAR_RADIUS) -> int:
	return _load_now(_cells_within(pos, r))


## Monta todas as células do mapa (testes e comparação com a montagem completa).
func load_all() -> int:
	var cells: Array[Vector2i] = []
	for k: Vector2i in index.cells:
		cells.append(k)
	return _load_now(cells)


func unload_all() -> void:
	_wait_jobs()
	_ready.clear()
	for k: Vector2i in loaded.keys():
		_unload(k)


## Ponto extra a manter carregado por `seconds` segundos (carga em segundo plano).
func prefetch(pos: Vector3, seconds: float = 5.0) -> void:
	_hints.append([pos, seconds])


func clear_prefetch() -> void:
	_hints.clear()


## Células que deveriam estar carregadas e ainda não estão (0 = entorno completo).
func pending_count() -> int:
	_gather_foci()
	var n := 0
	for k: Vector2i in _wanted():
		if not loaded.has(k):
			n += 1
	return n


func busy() -> bool:
	return not _jobs.is_empty() or not _ready.is_empty()


func totals() -> Dictionary:
	var out := {"cells": loaded.size(), "verts": 0, "shapes": 0, "labels": 0}
	for k: Vector2i in loaded:
		var c: Dictionary = loaded[k]
		out.verts += int(c.verts)
		out.shapes += int(c.shapes)
		out.labels += int(c.labels)
	return out


func summary() -> String:
	var avg := float(stats.build_ms_total) / maxf(1.0, float(stats.built))
	return "Células %d/%d (+%d) · montagem %.1f ms (máx %.0f) · commit máx %.1f ms" % [
		loaded.size(), index.cell_count() if index else 0, _jobs.size() + _ready.size(), avg,
		float(stats.build_ms_max), float(stats.commit_ms_max)]


# ------------------------------------------------------------------ ciclo

func _process(delta: float) -> void:
	if index == null or not auto:
		return
	_tick_hints(delta)
	_check_camera_jump()
	_gather_foci()
	if _foci.is_empty():
		return
	_collect_finished()
	_commit_ready()
	_unload_far()
	_schedule()


func _exit_tree() -> void:
	_wait_jobs()


func _camera() -> Camera3D:
	if not is_inside_tree():
		return null
	var cam := get_viewport().get_camera_3d()
	return cam if cam != null and cam.is_inside_tree() else null


## Corte de câmera para longe (cinemática, plano do menu): monta o entorno imediato na hora.
func _check_camera_jump() -> void:
	var cam := _camera()
	if cam == null:
		return
	var cp := cam.global_position
	if _last_cam != Vector3.INF and cp.distance_to(_last_cam) > CAMERA_JUMP:
		ensure_loaded(cp, NEAR_RADIUS)
	_last_cam = cp


func _tick_hints(delta: float) -> void:
	for i in range(_hints.size() - 1, -1, -1):
		_hints[i][1] -= delta
		if float(_hints[i][1]) <= 0.0:
			_hints.remove_at(i)


## Pontos que mantêm células carregadas: câmera, jogador e pontos temporários.
func _gather_foci() -> void:
	_foci.clear()
	var cam := _camera()
	if cam != null:
		_foci.append(cam.global_position)
	var player := WorldRegistry.player
	if player != null and is_instance_valid(player) and player.is_inside_tree():
		_foci.append(player.global_position)
	for h: Array in _hints:
		_foci.append(h[0])


func _collect_finished() -> void:
	for k: Vector2i in _jobs.keys():
		var job: Job = _jobs[k]
		if WorkerThreadPool.is_task_completed(job.task_id):
			WorkerThreadPool.wait_for_task_completion(job.task_id)
			_jobs.erase(k)
			_note_build(job)
			_ready.append(job)


func _commit_ready() -> void:
	if _ready.is_empty():
		return
	# mais perto primeiro
	_ready.sort_custom(func(a: Job, b: Job) -> bool: return _focus_distance(a.cell) < _focus_distance(b.cell))
	var t0 := Time.get_ticks_usec()
	while not _ready.is_empty():
		var job: Job = _ready.pop_front()
		if _focus_distance(job.cell) > radius + UNLOAD_EXTRA:
			continue  # saiu do alcance enquanto montava
		_commit(job)
		if Time.get_ticks_usec() - t0 > COMMIT_BUDGET_USEC:
			break


func _unload_far() -> void:
	for k: Vector2i in loaded.keys():
		if _focus_distance(k) > radius + UNLOAD_EXTRA:
			_unload(k)


func _schedule() -> void:
	if _jobs.size() >= MAX_JOBS:
		return
	var want := _wanted()
	if want.is_empty():
		return
	var cand: Array[Vector2i] = []
	for k: Vector2i in want:
		if not loaded.has(k) and not _jobs.has(k) and not _is_ready(k):
			cand.append(k)
	cand.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _focus_distance(a) < _focus_distance(b))
	for k in cand:
		if _jobs.size() >= MAX_JOBS:
			break
		_start(k)


# ------------------------------------------------------------------ células

## Monta as células indicadas usando todas as threads do pool e espera terminar.
func _load_now(cells: Array[Vector2i]) -> int:
	var todo: Array[Job] = []
	for k: Vector2i in cells:
		if loaded.has(k):
			continue
		var pending := _take_ready(k)
		if pending != null:
			todo.append(pending)
		elif _jobs.has(k):
			todo.append(_jobs[k])
		else:
			todo.append(_start(k, true))
	for job in todo:
		if _jobs.has(job.cell):
			WorkerThreadPool.wait_for_task_completion(job.task_id)
			_jobs.erase(job.cell)
		_note_build(job)
		_commit(job)
	if not todo.is_empty():
		stats.sync_loads += 1
	return todo.size()


## Em segundo plano a montagem usa a fila de baixa prioridade do pool (não disputa com o motor);
## na carga imediata, a de alta prioridade (todas as threads).
func _start(k: Vector2i, urgent: bool = false) -> Job:
	var job := Job.new()
	job.cell = k
	job.layout = layout
	job.items = index.items(k)
	job.task_id = WorkerThreadPool.add_task(job.run, urgent, "UCS: célula %d,%d" % [k.x, k.y])
	_jobs[k] = job
	return job


func _commit(job: Job) -> void:
	var t0 := Time.get_ticks_usec()
	var data := job.result
	var node := Node3D.new()
	node.name = "Celula_%d_%d" % [job.cell.x, job.cell.y]
	var meshes: Dictionary = data.get("meshes", {})
	for mat: String in meshes:
		var mesh := ArrayMesh.new()
		for arrays: Array in meshes[mat]:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, CellBatcher.material_for(mat))
		var mi := MeshInstance3D.new()
		mi.name = mat
		mi.mesh = mesh
		CellBatcher.configure_instance(mi, mat, range_scale)
		node.add_child(mi)
	var labels := SignBuilder.labels(node, data.get("signs", []))
	root.add_child(node)
	var body := RID()
	var shapes: Array = data.get("shapes", [])
	if not shapes.is_empty():
		body = colliders.add_body(CellBatcher.make_shapes(shapes))
	loaded[job.cell] = {"node": node, "body": body, "verts": int(data.get("verts", 0)), "shapes": shapes.size(),
		"labels": labels}
	job.result = {}
	stats.commit_ms_max = maxf(float(stats.commit_ms_max), (Time.get_ticks_usec() - t0) / 1000.0)


func _unload(k: Vector2i) -> void:
	var c: Dictionary = loaded[k]
	loaded.erase(k)
	var node: Node3D = c.node
	if is_instance_valid(node):
		node.queue_free()
	var body: RID = c.body
	if body.is_valid():
		colliders.remove_body(body)
	stats.unloaded += 1


func _note_build(job: Job) -> void:
	if job.noted:
		return
	job.noted = true
	var ms := float(job.result.get("build_us", 0)) / 1000.0
	stats.built += 1
	stats.build_ms_total += ms
	stats.build_ms_max = maxf(float(stats.build_ms_max), ms)


func _take_ready(k: Vector2i) -> Job:
	for i in _ready.size():
		if _ready[i].cell == k:
			var job: Job = _ready[i]
			_ready.remove_at(i)
			return job
	return null


func _is_ready(k: Vector2i) -> bool:
	for job in _ready:
		if job.cell == k:
			return true
	return false


func _wait_jobs() -> void:
	for k: Vector2i in _jobs:
		WorkerThreadPool.wait_for_task_completion((_jobs[k] as Job).task_id)
	_jobs.clear()


func _wanted() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var seen := {}
	for f in _foci:
		for k in _cells_within(f, radius):
			if not seen.has(k):
				seen[k] = true
				out.append(k)
	return out


## Células do índice cujo retângulo fica a até `r` metros de `p` (no plano).
func _cells_within(p: Vector3, r: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if index == null:
		return out
	var x0 := floori((p.x - r) / CELL)
	var x1 := floori((p.x + r) / CELL)
	var z0 := floori((p.z - r) / CELL)
	var z1 := floori((p.z + r) / CELL)
	for cx in range(x0, x1 + 1):
		for cz in range(z0, z1 + 1):
			var k := Vector2i(cx, cz)
			if index.has_cell(k) and cell_distance(k, p) <= r:
				out.append(k)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return cell_distance(a, p) < cell_distance(b, p))
	return out


func _focus_distance(k: Vector2i) -> float:
	var best := INF
	for f in _foci:
		best = minf(best, cell_distance(k, f))
	return best


static func cell_distance(k: Vector2i, p: Vector3) -> float:
	var x0 := k.x * CELL
	var z0 := k.y * CELL
	var dx := maxf(maxf(x0 - p.x, 0.0), p.x - (x0 + CELL))
	var dz := maxf(maxf(z0 - p.z, 0.0), p.z - (z0 + CELL))
	return sqrt(dx * dx + dz * dz)


func _on_player_teleported(pos: Vector3) -> void:
	if index != null:
		ensure_loaded(pos, NEAR_RADIUS)
