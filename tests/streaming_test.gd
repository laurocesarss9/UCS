extends Node
## Teste do carregamento do mapa por células (CellStreamer):
##   1. a montagem de uma célula é determinística e dá o mesmo resultado numa thread de fundo;
##   2. todo item de detalhe do mapa cai em exatamente uma célula;
##   3. a carga inicial cobre o entorno do ponto de partida;
##   4. teleporte: o entorno imediato do destino é montado na hora;
##   5. carga em segundo plano: um ponto distante fica completo em poucos quadros, sem erros;
##   6. descarga: longe do foco as células saem e a colisão volta ao que era;
##   7. carga completa: totais de letreiros e itens batem com o mapa.
##
## Uso: godot --headless --path . res://tests/streaming_test.tscn
## Sai com código 0 se tudo estiver certo e 1 se houver falha.

var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	var world := World.new()
	add_child(world)
	if not await world.build_async():
		_fail("o mundo não montou")
		_finish()
		return
	var st := world.streamer
	var layout := world.layout
	var index := world.detail_index
	print("[streaming] %d células com detalhe; raio %.0f m; carga inicial %d células em %d ms" % [
		index.cell_count(), st.radius, int(world.stats.celulas_iniciais), int(world.stats.detalhe_ms)])

	# 1. determinismo e thread de fundo
	var cells: Array = index.cells.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (index.items(a).get("props", []) as Array).size() > (index.items(b).get("props", []) as Array).size())
	var busiest: Vector2i = cells[0]
	var a := DetailBuilder.build_cell(layout, index.items(busiest))
	var b := DetailBuilder.build_cell(layout, index.items(busiest))
	_check(_digest(a) == _digest(b), "célula %s montada duas vezes dá resultados diferentes" % busiest)
	var job := CellStreamer.Job.new()
	job.layout = layout
	job.items = index.items(busiest)
	var tid := WorkerThreadPool.add_task(job.run, true, "teste")
	WorkerThreadPool.wait_for_task_completion(tid)
	_check(_digest(job.result) == _digest(a), "célula %s montada numa thread difere do thread principal" % busiest)
	print("[streaming] célula mais cheia %s: %d vértices, %d formas, %d letreiros, %.1f ms" % [
		busiest, int(a.verts), (a.shapes as Array).size(), (a.signs as Array).size(), float(a.build_us) / 1000.0])

	# 2. partição: cada item em exatamente uma célula
	var tot := index.totals()
	var mission_cars := 0
	for car: Dictionary in layout.cars:
		if String(car.get("id", "")) != "":
			mission_cars += 1
	_check(tot.lamps == layout.lamps.size(), "postes no índice %d ≠ %d" % [tot.lamps, layout.lamps.size()])
	_check(tot.trees == layout.trees.size(), "árvores no índice %d ≠ %d" % [tot.trees, layout.trees.size()])
	_check(tot.props == layout.props.size(), "objetos no índice %d ≠ %d" % [tot.props, layout.props.size()])
	_check(tot.cars == layout.cars.size() - mission_cars, "carros no índice %d ≠ %d" % [tot.cars, layout.cars.size() - mission_cars])
	_check(tot.signs == layout.signs.size(), "letreiros no índice %d ≠ %d" % [tot.signs, layout.signs.size()])
	_check(tot.houses == layout.favela.houses.size(), "casas no índice %d ≠ %d" % [tot.houses, layout.favela.houses.size()])
	_check(tot.wires == layout.favela.wires.size(), "fios no índice %d ≠ %d" % [tot.wires, layout.favela.wires.size()])

	# 3. carga inicial em volta do ponto de partida
	st.auto = false
	_check(_missing(st, layout.player_spawn, st.radius) == 0, "faltam células em volta do ponto de partida")
	var base_bodies := world.colliders.body_count() - _loaded_bodies(st)

	# 4. teleporte para longe: entorno imediato montado na hora
	var far := _farthest_cell_center(index, layout.player_spawn)
	EventBus.player_teleported.emit(far)
	_check(_missing(st, far, CellStreamer.NEAR_RADIUS) == 0, "teleporte para %s não montou o entorno imediato" % far)

	# 5. carga em segundo plano em volta de outro ponto distante
	st.unload_all()
	await get_tree().process_frame
	st.auto = true
	st.stats.commit_ms_max = 0.0  # descarta o custo único da primeira carga (fonte, materiais)
	var target := Vector3(-160, 11, -400)
	st.prefetch(target, 1e9)
	var frames := 0
	var t0 := Time.get_ticks_msec()
	# (limite no relógio: sem janela, os quadros correm muito mais depressa que as outras threads)
	while (st.pending_count() > 0 or st.busy()) and Time.get_ticks_msec() - t0 < 40000:
		await get_tree().process_frame
		frames += 1
	var ms := Time.get_ticks_msec() - t0
	_check(st.pending_count() == 0, "carga em segundo plano não terminou em %d quadros" % frames)
	print("[streaming] segundo plano: %d células em %d quadros (%d ms); commit máximo %.1f ms" % [
		st.loaded.size(), frames, ms, float(st.stats.commit_ms_max)])

	# 6. descarga: sem foco perto, tudo sai e a colisão volta ao valor base
	st.clear_prefetch()
	st.prefetch(Vector3(100000, 0, 100000), 1e9)
	for i in 4:
		await get_tree().process_frame
	_check(st.loaded.is_empty(), "células não descarregaram longe do foco (%d)" % st.loaded.size())
	_check(world.colliders.body_count() == base_bodies, "colisão não voltou ao valor base (%d ≠ %d)" % [
		world.colliders.body_count(), base_bodies])
	await get_tree().process_frame
	_check(world.detail_root.get_child_count() == 0, "nós de célula sobraram depois da descarga")

	# 7. carga completa: confere totais
	st.auto = false
	st.clear_prefetch()
	var t1 := Time.get_ticks_msec()
	var n := st.load_all()
	var all_ms := Time.get_ticks_msec() - t1
	var sum := st.totals()
	var expected_labels := 0
	for s: Dictionary in layout.signs:
		if String(s.get("text", "")).strip_edges() != "":
			expected_labels += 1
	_check(n == index.cell_count(), "load_all montou %d de %d células" % [n, index.cell_count()])
	_check(int(sum.labels) >= expected_labels, "letreiros criados %d < %d do mapa" % [sum.labels, expected_labels])
	print("[streaming] mapa inteiro: %d células em %d ms; %d vértices, %d formas, %d letreiros; %s" % [
		n, all_ms, int(sum.verts), int(sum.shapes), int(sum.labels), st.summary()])
	_finish()


func _missing(st: CellStreamer, pos: Vector3, r: float) -> int:
	var n := 0
	for k in st._cells_within(pos, r):
		if not st.loaded.has(k):
			n += 1
	return n


func _loaded_bodies(st: CellStreamer) -> int:
	var n := 0
	for k: Vector2i in st.loaded:
		if (st.loaded[k].body as RID).is_valid():
			n += 1
	return n


func _farthest_cell_center(index: DetailIndex, from: Vector3) -> Vector3:
	var best := from
	var best_d := -1.0
	for k: Vector2i in index.cells:
		var c := Vector3((k.x + 0.5) * CellBatcher.CELL, 0.0, (k.y + 0.5) * CellBatcher.CELL)
		var d := c.distance_to(from)
		if d > best_d:
			best_d = d
			best = c
	return best


## Resumo do conteúdo de uma célula montada (para comparar montagens).
func _digest(d: Dictionary) -> String:
	var parts: PackedStringArray = []
	var meshes: Dictionary = d.get("meshes", {})
	var mats: Array = meshes.keys()
	mats.sort()
	for mat: String in mats:
		for arrays: Array in meshes[mat]:
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var c: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			parts.append("%s:%d:%d:%d" % [mat, v.size(), hash(v), hash(c)])
	parts.append("shapes:%d:%d" % [(d.get("shapes", []) as Array).size(), hash(var_to_str(d.get("shapes", [])))])
	parts.append("signs:%d" % (d.get("signs", []) as Array).size())
	return ",".join(parts)


func _check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		_fail(msg)


func _fail(msg: String) -> void:
	failures.append(msg)
	print("[streaming] FALHA: " + msg)


func _finish() -> void:
	if failures.is_empty():
		print("[streaming] OK: %d verificações" % checks)
		get_tree().quit(0)
	else:
		print("[streaming] FALHOU: %d de %d verificações" % [failures.size(), checks])
		get_tree().quit(1)
