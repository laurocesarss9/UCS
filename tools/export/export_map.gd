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
	return _save(dir.path_join("colocacoes.json"), {"recursos": map.placed, "proprios": map.different}.merged(_points(layout)))


## Onde o jogo começa, por onde passa a câmera do teste de desempenho (data/performance/cenas.json), já na altura certa, os
## perfis de qualidade e os comandos: as três engines saem do mesmo lugar, medem o mesmo caminho, têm os mesmos quatro ajustes e
## se jogam com os mesmos botões.
func _points(layout: CityLayout) -> Dictionary:
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Benchmark.PLAN))
	var shots: Array = []
	for s: Dictionary in plan.cenas:
		var from := Util.vec2(s.camera[0])
		var to := Util.vec2(s.camera[1])
		var steps := maxi(1, ceili(from.distance_to(to) / 5.0))
		var way: Array = []
		for i in steps + 1:
			var at := from.lerp(to, float(i) / steps)
			way.append([snappedf(at.x, 0.001), snappedf(layout.surface_height(at.x, at.y) + float(s.altura), 0.001), snappedf(at.y, 0.001)])
		shots.append({"id": s.id, "nome": s.nome, "hora": s.hora, "clima": s.clima, "segundos": s.segundos, "camera": way, "olhar": s.olhar})
	var start := layout.player_spawn
	return {"inicio": {"pos": [start.x, snappedf(start.y, 0.001), start.z], "giro": snappedf(rad_to_deg(layout.player_spawn_yaw), 0.01)},
		"cenas": {"aquecer_s": plan.aquecer_s, "campo_de_visao": plan.campo_de_visao, "lista": shots},
		"perfis": QualityProfiles.ORDER.map(_profile), "controles": ControlsSource.all(self)}


## O que um perfil quer dizer fora do Godot. Distâncias em metros, também na Unreal; `detalhe` multiplica a distância em que um
## modelo troca de nível (Fleet), e `carregar_m` é até onde o detalhe da rua fica montado (World e CellStreamer).
static func _profile(id: String) -> Dictionary:
	var q: Dictionary = QualityProfiles.PROFILES[id]
	var reach := maxf(CellStreamer.BASE_RADIUS * clampf(q.detail_distance / 200.0, 0.3, 1.5), CellStreamer.MIN_RADIUS) + CellStreamer.MARGIN
	return {"id": id, "nome": QualityProfiles.LABELS[id], "quadros": q.fps_cap, "escala": q.render_scale, "msaa": q.msaa,
		"sombra_px": q.shadow_size, "sombra_m": q.shadow_distance, "cascatas": q.shadow_splits,
		"carregar_m": snappedf(reach, 0.1), "soltar_m": snappedf(reach + CellStreamer.UNLOAD_EXTRA, 0.1),
		"detalhe": clampf(q.detail_distance / 160.0, 0.5, 1.4), "gente": q.npc_density, "carros": q.cars}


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
		"camadas": ["areia", "mata", "comunidade", "rocha"], "bocas": ReliefSource.mouths(layout), "pontos": ReliefSource.control(layout)}) and ok


func _save(path: String, data: Dictionary) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("não deu para gravar " + path)
		return false
	f.store_string(JSON.stringify(data, "", false))
	return true
