extends Node
## Pranchas dos arquivos do pipeline (.glb e .fbx): abre cada um pelo leitor do Godot, do jeito que ele ficou gravado, e
## fotografa com luz de estúdio. Serve para olhar o que saiu para cada engine antes de abrir a engine.
## Quando a pasta da engine tem o pacote.json, os materiais são montados por ele, pelo nome, como o importador dela faz.
## Uso: xvfb-run godot --path . res://tools/resource_shots.tscn -- <pasta de saída> <pasta ou arquivo[,outro]> [vista] [LOD] [momento]
##   vista: frente34 (padrão), lado, tras34, cima · LOD: 0 (padrão) a 3; sem nível no nome, a peça aparece sempre
##   momento: 0 a 1, em que ponto do movimento parar (padrão: 0,25)

const TILE := Vector2i(480, 340)
const COLUMNS := 4
const PER_SHEET := 24
const LABEL := 0.17                     # parte de cima do quadro, reservada ao nome e às medidas
const VIEWS := {"frente34": Vector3(0.62, 0.42, 1.0), "lado": Vector3(1.0, 0.12, 0.0), "tras34": Vector3(-0.62, 0.42, -1.0), "cima": Vector3(0.35, 1.3, 0.5)}
## Para onde olha a frente do modelo em cada pasta do pipeline.
const FRONTS := {"godot": Vector3.FORWARD, "unreal": Vector3.RIGHT, "unity": Vector3.BACK, "base": Vector3.BACK}
const PEOPLE := ["personagens", "animacoes"]    # na Unreal, gente olha para +y, como o manequim dela

var vp: SubViewport
var cam: Camera3D
var holder: Node3D
var label: Label
var _packages: Dictionary = {}          # pasta da engine → pacote.json lido
var _materials: Dictionary = {}         # "pasta|instância|.ext" → material


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("uso: -- <pasta de saída> <pasta ou arquivo[,outro]> [vista] [LOD]")
		get_tree().quit(2)
		return
	DirAccess.make_dir_recursive_absolute(args[0])
	var files: Array[String] = []
	for path in args[1].split(",", false):
		_collect(path, files)
	files.sort()
	var view: Vector3 = VIEWS[args[2] if args.size() > 2 else "frente34"]
	var level := args[3] if args.size() > 3 else "0"
	var moment := float(args[4]) if args.size() > 4 else 0.25
	_studio()
	var sheet: Image
	for i in files.size():
		var k := i % PER_SHEET
		if k == 0:
			var left := mini(files.size() - i, PER_SHEET)
			sheet = Image.create_empty(TILE.x * mini(left, COLUMNS), TILE.y * ceili(float(left) / COLUMNS), false, Image.FORMAT_RGB8)
		if await _pose(files[i], view, level, moment):
			var shot := vp.get_texture().get_image()
			shot.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, TILE), Vector2i(k % COLUMNS, k / COLUMNS) * TILE)
		else:
			print("[prancha] não abriu: ", files[i])
		if k == PER_SHEET - 1 or i == files.size() - 1:
			var out := args[0].path_join("prancha_%02d.png" % (i / PER_SHEET))
			sheet.save_png(out)
			print("[prancha] ", out)
	get_tree().quit(1 if files.is_empty() else 0)


func _collect(path: String, out: Array[String]) -> void:
	if FileAccess.file_exists(path):
		out.append(path)
		return
	for f in DirAccess.get_files_at(path):
		if f.get_extension() in ["glb", "fbx"]:
			out.append(path.path_join(f))
	for d in DirAccess.get_directories_at(path):
		_collect(path.path_join(d), out)


func _studio() -> void:
	vp = SubViewport.new()
	vp.size = TILE
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.36, 0.5, 0.68)
	sky.sky_horizon_color = Color(0.78, 0.82, 0.86)
	sky.ground_bottom_color = Color(0.3, 0.3, 0.31)
	sky.ground_horizon_color = Color(0.7, 0.71, 0.72)
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 38, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	vp.add_child(sun)
	cam = Camera3D.new()
	cam.fov = 30.0
	vp.add_child(cam)
	holder = Node3D.new()
	vp.add_child(holder)
	label = Label.new()
	label.position = Vector2(10, 6)
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 5)
	vp.add_child(label)


func _pose(path: String, view: Vector3, level: String, moment: float) -> bool:
	for c in holder.get_children():
		c.free()
	var doc: GLTFDocument = FBXDocument.new() if path.ends_with(".fbx") else GLTFDocument.new()
	var state: GLTFState = FBXState.new() if path.ends_with(".fbx") else GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		return false
	var root := doc.generate_scene(state)
	holder.add_child(root)
	_dress(root, path)
	for p: AnimationPlayer in root.find_children("*", "AnimationPlayer", true, false):
		var clip := p.get_animation_list()[0]
		p.play(clip)
		p.seek(p.get_animation(clip).length * moment, true)
		p.pause()
	var box := AABB()
	var first := true
	var tris := 0
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var name := String(n.name)
		var mine := name.get_slice("_LOD", 1) if "_LOD" in name else level
		n.visible = mine == level and not ResourceModel.is_collision(name)
		if not n.visible:
			continue
		var mi := n as MeshInstance3D
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
		for s in mi.mesh.get_surface_count():
			tris += ResourceModel.indices_of(mi.mesh.surface_get_arrays(s)).size() / 3
	if first:
		return false
	var front := Vector3.BACK
	for part in path.split("/"):
		front = Vector3.BACK if part in PEOPLE and front == FRONTS.unreal else FRONTS.get(part, front)
	_frame(box, (Basis(Vector3.UP, atan2(front.x, front.z)) * view).normalized())
	label.text = "%s\n%d triângulos · %.1f × %.1f × %.1f m" % [path.get_file(), tris, box.size.x, box.size.y, box.size.z]
	for k in 3:
		await RenderingServer.frame_post_draw
	return true


## Troca cada material pelo do pacote. Sem pacote (a pasta `base`), fica o que veio no arquivo.
func _dress(root: Node, path: String) -> void:
	var folder := path.get_base_dir().get_base_dir()
	if not _packages.has(folder):
		var file := folder.path_join("pacote.json")
		_packages[folder] = Util.load_json(file) if FileAccess.file_exists(file) else null
	var pack: Variant = _packages[folder]
	if pack == null:
		return
	var id := path.get_file()
	var slots := {}
	for r: Dictionary in pack.recursos:
		for a: Dictionary in r.arquivos:
			if String(a.arquivo) == path.trim_prefix(folder + "/"):
				slots = r.materiais
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var was := mi.mesh.surface_get_material(s)
			if was != null and slots.has(was.resource_name):
				mi.set_surface_override_material(s, _from_package(pack, folder, slots[was.resource_name], id.get_extension()))


func _from_package(pack: Dictionary, folder: String, name: String, ext: String) -> StandardMaterial3D:
	var key := "%s|%s|%s" % [folder, name, ext]
	if not _materials.has(key):
		var d: Dictionary = pack.materiais[name]
		var m := ResourceMaterials.plain(name, Color(String(d.cor)), 0.6 if d.texturas.has("acabamento") else float(d.aspereza),
			0.0 if d.texturas.has("acabamento") else float(d.metal))
		if d.texturas.has("cor"):
			m.albedo_texture = ResourceMaterials.texture(folder.path_join("texturas/%s.png" % d.texturas.cor))
		if d.sem_filtro:
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.vertex_color_use_as_albedo = d.cor_do_vertice
		m.vertex_color_is_srgb = ext == "fbx"           # no FBX a cor do vértice vai com a curva sRGB; no glTF, linear
		m.cull_mode = BaseMaterial3D.CULL_DISABLED if d.dois_lados else BaseMaterial3D.CULL_BACK
		if d.transparente:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_materials[key] = m
	return _materials[key]


## Afasta a câmera até caber a caixa inteira, alta ou larga, abaixo do nome.
func _frame(box: AABB, way: Vector3) -> void:
	var center := box.get_center()
	cam.global_position = center + way
	cam.look_at(center, Vector3.UP)
	var half := tan(deg_to_rad(cam.fov * 0.5))
	var wide := half * TILE.x / TILE.y * 0.94
	var tall := half * (1.0 - LABEL) * 0.96
	var reach := 0.1
	for i in 8:
		var p := cam.global_basis.inverse() * (box.get_endpoint(i) - center)
		reach = maxf(reach, maxf(absf(p.x) / wide, absf(p.y) / tall) + p.z)
	cam.global_position = center + way * reach
	cam.v_offset = reach * half * LABEL
	cam.near = maxf(reach * 0.01, 0.02)
	cam.far = reach * 4.0 + 50.0
