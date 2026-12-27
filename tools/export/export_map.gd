extends Node
## Grava o mapa montado para as outras engines e para as ferramentas de mapa. Quem chama é `ucs recursos-mapa`:
##   godot --headless --path . res://tools/export/export_map.tscn -- <pasta> [relevo] [colocacoes] [camadas]
## Sai em <pasta>/mapa: a grade do relevo em números crus, onde fica cada peça da biblioteca e o desenho em GeoJSON. As
## malhas das células saem por export_resources.gd, como as dos outros recursos.

const ExportResources := preload("res://tools/export/export_resources.gd")


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("uso: -- <pasta> [relevo] [colocacoes] [camadas]")
		get_tree().quit(2)
		return
	var parts := args.slice(1) if args.size() > 1 else PackedStringArray(["relevo", "colocacoes", "camadas"])
	var dir := args[0].path_join("mapa")
	DirAccess.make_dir_recursive_absolute(dir)
	var layout := CityLayout.load_from_file(World.MAP_PATH)
	var ok := true
	if "colocacoes" in parts:
		ok = _placements(layout, dir) and ok
	if "camadas" in parts:
		DirAccess.make_dir_recursive_absolute(dir.path_join("camadas"))
		var layers := MapLayers.all(layout)
		for name: String in layers:
			ok = _save(dir.path_join("camadas/%s.geojson" % name), MapLayers.document(name, layers[name])) and ok
		print("[mapa] %d camadas" % layers.size())
	if "relevo" in parts:
		ok = _relief(layout, dir) and ok
	print("[mapa] fim, %d falha(s)" % (0 if ok else 1))
	get_tree().quit(0 if ok else 1)


func _placements(layout: CityLayout, dir: String) -> bool:
	var map := MapSource.new(layout, ExportResources.cards("objetos_urbanos") + ExportResources.cards("vegetacao") + ExportResources.cards("construcoes"))
	var total := 0
	for id: String in map.placed:
		total += (map.placed[id] as Array).size()
	print("[mapa] %d peças de %d recursos no lugar; medida ou cor própria: %s" % [total, map.placed.size(), map.different])
	return _save(dir.path_join("colocacoes.json"), {"recursos": map.placed, "proprios": map.different})


func _relief(layout: CityLayout, dir: String) -> bool:
	var t0 := Time.get_ticks_msec()
	var rows := ReliefSource.sample(layout)
	var ok := true
	for part: Array in [["alturas.f32", func(r: ReliefSource.Row) -> PackedByteArray: return r.heights.to_byte_array()],
			["cobertura.rgba", func(r: ReliefSource.Row) -> PackedByteArray: return r.cover], ["fixo.u8", func(r: ReliefSource.Row) -> PackedByteArray: return r.fixed]]:
		var f := FileAccess.open(dir.path_join(part[0]), FileAccess.WRITE)
		ok = ok and f != null
		if f != null:
			for r in rows:
				f.store_buffer((part[1] as Callable).call(r))
	var o := ReliefSource.origin()
	print("[mapa] relevo de %d × %d em %.1f s" % [ReliefSource.SIDE, ReliefSource.SIDE, (Time.get_ticks_msec() - t0) / 1000.0])
	return _save(dir.path_join("relevo.json"), {"lado": ReliefSource.SIDE, "passo": ReliefSource.STEP, "origem": [o.x, o.y], "agua": layout.water_level,
		"camadas": ["areia", "mata", "comunidade", "rocha"], "pontos": ReliefSource.control(layout)}) and ok


func _save(path: String, data: Dictionary) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("não deu para gravar " + path)
		return false
	f.store_string(JSON.stringify(data, "", false))
	return true
