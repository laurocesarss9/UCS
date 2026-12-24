extends Node
## Monta o mundo completo em modo headless e imprime estatísticas (teste de fumaça do gerador): quanto demora cada etapa do
## carregamento e quanto pesam as malhas da camada base, que ficam inteiras na memória, e as do detalhe em volta da base.
## Uso: godot --headless --path . res://tools/build_world.tscn

var _t0 := 0
var _label := ""


func _ready() -> void:
	var w := World.new()
	w.name = "World"
	add_child(w)
	w.progress.connect(_on_progress)
	var ok: bool = await w.build_async()
	if not ok:
		print("[build_world] FALHOU")
		get_tree().quit(1)
		return
	for layer: Node3D in [w.static_root, w.detail_root]:
		var m := _measure(layer)
		print("[build_world] %s: nós=%d triângulos≈%d vértices=%d malhas=%.1f MB" % [layer.name, m.nodes, m.tris, m.verts, m.bytes / 1048576.0])
	var signs := 0
	for k: Vector2i in w.streamer.index.cells:
		signs += (DetailBuilder.build_cell(w.layout, w.streamer.index.cells[k]).signs as Array).size()
	print("[build_world] letreiros=%d cabeças de poste=%d colisão: %d corpos, %d formas" % [
		signs, w.street_lights.head_count(), w.stats.corpos, w.stats.formas])
	print("[build_world] memória: agora %s, no pico %s" % [_from_system("VmRSS"), _from_system("VmHWM")])
	get_tree().quit(0)


func _on_progress(f: float, label: String) -> void:
	var now := Time.get_ticks_msec()
	if _label != "":
		print("  %6d ms  %s" % [now - _t0, _label])
	_t0 = now
	_label = "" if f >= 1.0 else label


func _measure(root: Node) -> Dictionary:
	var out := {"nodes": 0, "tris": 0, "verts": 0, "bytes": 0}
	var seen := {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		out.nodes += 1
		stack.append_array(n.get_children())
		var mesh: Mesh = n.mesh if n is MeshInstance3D else n.multimesh.mesh if n is MultiMeshInstance3D and n.multimesh != null else null
		if not mesh is ArrayMesh or seen.has(mesh):
			continue
		seen[mesh] = true
		for s in mesh.get_surface_count():
			var verts: int = mesh.surface_get_array_len(s)
			var idx: int = mesh.surface_get_array_index_len(s)
			var f: int = mesh.surface_get_format(s)
			out.verts += verts
			out.tris += (idx if idx > 0 else verts) / 3
			out.bytes += verts * (RenderingServer.mesh_surface_get_format_vertex_stride(f, verts)
				+ RenderingServer.mesh_surface_get_format_normal_tangent_stride(f, verts)
				+ RenderingServer.mesh_surface_get_format_attribute_stride(f, verts)
				+ RenderingServer.mesh_surface_get_format_skin_stride(f, verts)) + idx * (2 if verts <= 65536 else 4)
	return out


## Memória do processo, contada pelo sistema (só no Linux).
func _from_system(key: String) -> String:
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	while f != null and not f.eof_reached():
		var line := f.get_line()
		if line.begins_with(key + ":"):
			return "%d MB" % (line.trim_prefix(key + ":").strip_edges().to_int() / 1024)
	return "?"
