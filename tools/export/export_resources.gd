extends Node
## Grava os recursos que nascem do código do jogo em glTF 2.0 (.glb), a partir das mesmas malhas que se vê em jogo, mais um
## manifesto por categoria (peças, triângulos, medidas) e os materiais em texto com as texturas soltas. O que existe está em
## library/<categoria>/catalogo.json; daqui o conversor faz a versão de cada engine (tools/pipeline/converter.py). Quem
## chama é `ucs recursos exportar`:
##   godot --headless --path . res://tools/export/export_resources.tscn -- <pasta> --categorias=veiculos --ids=hatch,sedan
## A categoria `texturas` é pintada pela placa de vídeo: roda com tela, e antes das que usam as texturas dela.

const LIBRARY := "res://library"

var _folder := ""
var _wanted: Dictionary = {}            # ids pedidos; vazio: todos
var _failures := 0
var _map: CityLayout


func _ready() -> void:
	var categories: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--categorias="):
			categories = a.trim_prefix("--categorias=").split(",", false)
		elif a.begins_with("--ids="):
			for id in a.trim_prefix("--ids=").split(",", false):
				_wanted[id] = true
		elif not a.begins_with("--"):
			_folder = a
	if _folder == "" or categories.is_empty():
		push_error("uso: -- <pasta> --categorias=a,b [--ids=x,y]")
		get_tree().quit(2)
		return
	for c in categories:
		if c == "texturas":
			await _textures()
		else:
			_export(c)
	print("[recursos] fim, %d falha(s)" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


## Fichas da categoria que nascem do código, já com os campos comuns do `padrao`. O que é arquivo de artista não passa por
## aqui: vai direto ao Blender.
static func cards(category: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var book: Variant = Util.load_json(LIBRARY.path_join(category).path_join("catalogo.json"))
	if book is Dictionary:
		for r: Dictionary in book.recursos:
			if r.has("receita") and r.receita.de != "arquivo":
				out.append(r.merged(book.padrao))
	return out


func _export(category: String) -> void:
	var palette := ResourcePalette.new(category)
	var models: Array[ResourceModel] = []
	var shared: Dictionary = {}
	if category == "calibracao":
		models.append(CalibrationSource.build(palette))
		shared = CalibrationSource.shared_materials(palette)
	elif not FileAccess.file_exists(LIBRARY.path_join(category).path_join("catalogo.json")):
		push_error("categoria desconhecida: " + category)
		_failures += 1
		return
	# todos entram na paleta, mesmo quando se pede um só: a posição de cada cor não pode depender do pedido
	for card in cards(category):
		match String(card.receita.de):
			"veiculo":
				models.append(VehicleSource.build(card.id, palette))
			"personagem", "figurante", "manequim", "movimento":
				if _wanted.is_empty() or _wanted.has(card.id):
					models.append(PeopleSource.build(card, category, self))
			_:
				if card.receita.de in ["loja", "interior"] and _map == null:
					_map = CityLayout.load_from_file(World.MAP_PATH)
				models.append(ScenerySource.build(card, category, palette, _map))
	match category:
		"veiculos":
			shared = VehicleSource.shared_materials(palette)
		"personagens", "animacoes":
			shared = PeopleSource.shared_materials()
		"objetos_urbanos", "vegetacao", "construcoes", "interiores":
			shared = ScenerySource.shared_materials(palette)
			for m in models:
				for name: String in m.extra.get("superficies", {}):
					if not shared.has(name):
						shared[name] = ScenerySource.surface_material(name, _folder.path_join("texturas"))
				if m.extra.has("superficies"):
					m.extra.superficies = (m.extra.superficies as Dictionary).keys()
	shared[ResourceModel.COLLISION] = ResourceMaterials.collision()
	_write(category, models, shared, palette)


func _write(category: String, models: Array[ResourceModel], shared: Dictionary, palette: ResourcePalette) -> void:
	var dir := _folder.path_join(category)
	DirAccess.make_dir_recursive_absolute(dir)
	var manifest: Dictionary = {}
	var old: Variant = Util.load_json(dir.path_join("manifesto.json")) if FileAccess.file_exists(dir.path_join("manifesto.json")) else null
	if old is Dictionary and not _wanted.is_empty():
		for r: Dictionary in old.recursos:
			manifest[r.id] = r
	var sheets := ResourceMaterials.Sheets.new(dir.path_join("texturas"))
	for name: String in shared:
		sheets.add(shared[name])
	for m in models:
		for name: String in m.materials:
			sheets.add(m.materials[name], m.id)
		if not _wanted.is_empty() and not _wanted.has(m.id):
			continue
		var root := m.scene(shared)
		var path := dir.path_join(m.id + ".glb")
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		state.copyright = "UCS: Rio Underworld"
		var err := doc.append_from_scene(root, state)
		if err == OK:
			err = doc.write_to_filesystem(state, path)
		root.free()
		if err != OK:
			push_error("%s: %s" % [path, error_string(err)])
			_failures += 1
			continue
		var card := m.summary()
		if card.pecas.is_empty():
			push_error("%s/%s saiu sem nenhuma peça" % [category, m.id])
			_failures += 1
			continue
		card["arquivo"] = "%s/%s.glb" % [category, m.id]
		manifest[m.id] = card
		print("[recursos] %s/%s: %s triângulos" % [category, m.id, card.triangulos])
	var ids := manifest.keys()
	ids.sort()
	_save(dir.path_join("manifesto.json"), {"categoria": category, "paleta": palette.size(),
		"recursos": ids.map(func(i: String) -> Dictionary: return manifest[i])})
	_save(dir.path_join("materiais.json"), {"categoria": category, "materiais": sheets.list})


## Pinta as superfícies que se repetem e copia as artes desenhadas (adesivos, placas, letreiros).
func _textures() -> void:
	var dir := _folder.path_join("texturas")
	DirAccess.make_dir_recursive_absolute(dir)
	var baker := SurfaceBaker.new()
	baker.setup(self)
	var table := SurfaceTable.all()
	var list: Array[Dictionary] = []
	for card in cards("texturas"):
		if card.receita.de != "superficie":
			continue
		var s: Dictionary = table[card.id]
		var entry := {"id": card.id, "largura": s.width, "altura": s.height, "comeca_em": s.from, "mapas": []}
		if _wanted.is_empty() or _wanted.has(card.id):
			var maps: Dictionary = await baker.bake(card.id, s)
			for kind: String in maps:
				(maps[kind] as Image).save_png(dir.path_join("%s_%s.png" % [card.id, kind]))
			print("[recursos] texturas/%s: %s" % [card.id, ", ".join(maps.keys())])
		for kind: String in ["cor", "mascara", "acabamento", "luz"]:
			if FileAccess.file_exists(dir.path_join("%s_%s.png" % [card.id, kind])):
				entry.mapas.append(kind)
		if entry.mapas.is_empty():
			push_error("texturas/%s não foi pintada" % card.id)
			_failures += 1
		list.append(entry)
	_save(dir.path_join("manifesto.json"), {"categoria": "texturas", "recursos": list})


func _save(path: String, data: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t", false) + "\n")
	f.close()
