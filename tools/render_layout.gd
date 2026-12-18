extends SceneTree
## Gera uma imagem de depuração do layout (vista de cima) para conferência visual.
## Uso: godot --headless --path . --script res://tools/render_layout.gd -- [saida.png] [px_por_metro]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path := args[0] if args.size() > 0 else "user://layout_debug.png"
	var scale := float(args[1]) if args.size() > 1 else 1.0
	var layout := CityLayout.load_from_file("res://data/world/rio_fase1.json")
	if layout == null:
		quit(1)
		return
	var img := MapRenderer.render(layout, scale, true)
	img.save_png(out_path)
	print("[render_layout] salvo em ", out_path, " (", img.get_width(), "x", img.get_height(), ")")
	quit(0)
