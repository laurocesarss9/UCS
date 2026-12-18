extends Node
## Monta o mundo completo em modo headless e imprime estatísticas (teste de fumaça do gerador).
## Uso: godot --headless --path . res://tools/build_world.tscn

func _ready() -> void:
	var w := World.new()
	w.name = "World"
	add_child(w)
	w.progress.connect(func(f: float, label: String) -> void: print("  [%3d%%] %s" % [int(f * 100.0), label]))
	var ok: bool = await w.build_async()
	if not ok:
		print("[build_world] FALHOU")
		get_tree().quit(1)
		return
	var nodes := 0
	var tris := 0
	var stack: Array[Node] = [w.static_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		nodes += 1
		if n is MeshInstance3D and n.mesh != null:
			for s in n.mesh.get_surface_count():
				tris += n.mesh.surface_get_array_index_len(s) / 3
		stack.append_array(n.get_children())
	print("[build_world] nós=%d triângulos≈%d letreiros=%d cabeças de poste=%d" % [nodes, tris, w.stats.get("letreiros", 0), w.street_lights.head_count()])
	get_tree().quit(0)
