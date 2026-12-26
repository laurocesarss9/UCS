class_name ResourceMaterials
extends RefCounted
## Materiais simples para o glTF. O nome é o que vale: é por ele que cada engine troca pelo material de verdade dela.


static func plain(name: String, color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = name
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


static func from_palette(name: String, color: Texture2D, finish: Texture2D) -> StandardMaterial3D:
	var m := plain(name, Color.WHITE, 1.0, 1.0)
	m.albedo_texture = color
	m.roughness_texture = finish
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic_texture = finish
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


static func picture(name: String, path: String, roughness: float) -> StandardMaterial3D:
	var m := plain(name, Color.WHITE, roughness, 0.0)
	m.albedo_texture = texture(path)
	return m


static func texture(path: String) -> ImageTexture:
	var t := ImageTexture.create_from_image(image(path))
	t.resource_name = path.get_file().get_basename()
	return t


## O PNG como foi desenhado (o importado pode estar comprimido para a placa de vídeo).
static func image(path: String) -> Image:
	var out := Image.new()
	out.load_png_from_buffer(FileAccess.get_file_as_bytes(path))
	return out


## A colisão não se desenha: o tom é só para quem abrir o arquivo num visualizador.
static func collision() -> StandardMaterial3D:
	var m := plain(ResourceModel.COLLISION, Color(0.2, 0.9, 0.6, 0.25), 1.0, 0.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


## Os materiais em texto, com as texturas ao lado: é o que as engines leem para montar os de verdade (o arquivo de malha só
## leva o nome de cada um).
class Sheets:
	var list: Array[Dictionary] = []
	var _folder: String
	var _done: Dictionary = {}              # nome do arquivo → verdadeiro

	func _init(folder: String) -> void:
		_folder = folder

	## `owner`: quando o mesmo nome muda de um recurso para o outro (o adesivo de cada viatura).
	func add(m: StandardMaterial3D, owner: String = "") -> void:
		if m.resource_name == ResourceModel.COLLISION:
			return
		var card := {"nome": m.resource_name, "cor": "#" + m.albedo_color.to_html(true).to_upper(), "aspereza": snappedf(m.roughness, 0.01),
			"metal": snappedf(m.metallic, 0.01), "transparente": m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED,
			"dois_lados": m.cull_mode == BaseMaterial3D.CULL_DISABLED, "cor_do_vertice": m.vertex_color_use_as_albedo,
			"sem_filtro": m.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST}
		if owner != "":
			card["recurso"] = owner
		var maps := {"cor": m.albedo_texture, "acabamento": m.roughness_texture}
		var names := {}
		for kind: String in maps:
			var t: Texture2D = maps[kind]
			if t == null:
				continue
			var name: String = t.resource_name if t.resource_name != "" else "%s_%s" % [_folder.get_base_dir().get_file(), kind]
			names[kind] = name + ".png"
			if t.resource_name.ends_with("_" + kind):          # superfície: já está na pasta das texturas
				names[kind] = "../../texturas/" + name + ".png"
			elif not _done.has(name):
				_done[name] = true
				DirAccess.make_dir_recursive_absolute(_folder)
				t.get_image().save_png(_folder.path_join(name + ".png"))
		if not names.is_empty():
			card["texturas"] = names
		list.append(card)
