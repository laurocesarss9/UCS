extends Node
## Ferramenta: compila todos os scripts de res://src, res://tools e res://tests e falha se algum tiver erro.
## Uso: godot --headless --path . res://tools/check_scripts.tscn


func _ready() -> void:
	var files: Array[String] = []
	_collect("res://src", files)
	_collect("res://tools", files)
	_collect("res://tests", files)
	var failed: Array[String] = []
	for path in files:
		if path == get_script().resource_path:
			continue
		var s: Variant = load(path)
		if s == null or not (s is GDScript) or not (s as GDScript).can_instantiate():
			failed.append(path)
	print("[check] %d scripts verificados, %d com erro" % [files.size(), failed.size()])
	for f in failed:
		print("[check] ERRO: ", f)
	get_tree().quit(1 if not failed.is_empty() else 0)


func _collect(dir: String, out: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(d), out)
