extends Node
## Estúdio de rostos (validação visual): fotografa a cabeça dos personagens com luz neutra.
##   xvfb-run godot --path . res://tools/face_shots.tscn -- <pasta> vistas [id,id,...|todos]
##       uma linha por personagem: de frente até de costas
##   ... -- <pasta> bocas [ids]        uma linha por personagem: cada forma da boca
##   ... -- <pasta> humores [ids]      uma linha por personagem: cada expressão
##   ... -- <pasta> olhar [ids]        pálpebras (aberta, meio, fechada) e olhar para os lados
##   ... -- <pasta> gente [n]          pedestres sorteados, de frente e de três-quartos
##   ... -- <pasta> fala [id]          a mesma fala fotografada a cada 0,08 s
## Variáveis de ambiente: ESCALA=2 dobra o tamanho das fotos; FORMAS=a,e escolhe as formas da boca.

const STORY := ["ventura", "pacheco", "duarte", "rosa", "nonato", "conceicao", "diego",
	"bira", "nando", "tito", "leo", "wesley", "jo", "cida"]
const LINE := "Você viu o que aconteceu? Eu não falei nada pra ninguém, moço!"

var cell := Vector2i(360, 420)
var out_dir := ""
var vp: SubViewport
var cam: Camera3D
var holder: Node3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0]
	var mode := args[1] if args.size() > 1 else "vistas"
	DirAccess.make_dir_recursive_absolute(out_dir)
	_studio()
	var ids: Array = STORY
	if args.size() > 2 and args[2] != "todos" and mode != "gente":
		ids = Array(args[2].split(",", false))
	match mode:
		"vistas":
			await _views(ids)
		"bocas":
			await _mouths(ids)
		"humores":
			await _moods(ids)
		"olhar":
			await _eyes(ids)
		"gente":
			await _people(int(args[2]) if args.size() > 2 else 12)
		"fala":
			await _speech(ids)
	print("[rostos] pronto em %s" % out_dir)
	get_tree().quit(0)


func _views(ids: Array) -> void:
	var sheet := _sheet(5, ids.size())
	for i in ids.size():
		var rig := _person(Appearance.for_character(ids[i]))
		await _frames(6)
		for k in 5:
			_paste(sheet, await _shot([0.0, 42.0, 90.0, 138.0, 180.0][k], [0.62, 0.66, 0.70, 0.74, 0.74][k]), k, i)
		rig.queue_free()
		await _frames(1)
	sheet.save_png(out_dir.path_join("vistas.png"))


## Repouso e cada forma da boca, de perto.
func _mouths(ids: Array) -> void:
	_resize(Vector2i(240, 250))
	var shapes: Array = ["_"] + LipSync.SHAPES.keys().filter(func(k: String) -> bool: return k != "_")
	if OS.get_environment("FORMAS") != "":
		shapes = Array(OS.get_environment("FORMAS").split(","))
	var sheet := _sheet(shapes.size(), ids.size() * 2)
	for i in ids.size():
		var rig := _person(Appearance.for_character(ids[i]), true)
		for k in shapes.size():
			var s: Vector4 = LipSync.SHAPES[shapes[k]]
			rig.face.pose_mouth(s.x * FaceRig.TALK_OPEN, s.y * FaceRig.TALK_WIDE, s.z, s.w)
			_paste(sheet, await _shot(0.0, 0.36, 17.0, 1.645, 0.07), k, i * 2)
			_paste(sheet, await _shot(55.0, 0.36, 17.0, 1.645, 0.07), k, i * 2 + 1)
		rig.queue_free()
		await _frames(1)
	print("[rostos] colunas: ", shapes)
	sheet.save_png(out_dir.path_join("bocas.png"))


## Cada expressão da tabela, seis por linha.
func _moods(ids: Array) -> void:
	_resize(Vector2i(280, 320))
	var moods: Array = (FaceRig.data().humores as Dictionary).keys()
	for id: String in ids:
		var sheet := _sheet(6, ceili(moods.size() / 6.0))
		var rig := _person(Appearance.for_character(id), true)
		for k in moods.size():
			rig.mood = moods[k]
			_run(rig, 1.5)
			_paste(sheet, await _shot(14.0, 0.60, 25.0), k % 6, k / 6)
		rig.queue_free()
		await _frames(1)
		sheet.save_png(out_dir.path_join("humores_%s.png" % id))
	print("[rostos] ordem: ", moods)


## Pálpebras e olhar.
func _eyes(ids: Array) -> void:
	_resize(Vector2i(300, 210))
	var head := Vector3(0, 1.70, 0)
	var aims := [null, Vector3(-0.9, 0, 2), Vector3(0.9, 0, 2), Vector3(0, 0.55, 2), Vector3(0, -0.7, 2), Vector3(0, 0, 0.5)]
	var sheet := _sheet(aims.size() + 3, ids.size())
	for i in ids.size():
		var rig := _person(Appearance.for_character(ids[i]), true)
		for k in 3:
			_run(rig, 0.4)
			rig.face.close_eyes([0.0, 0.5, 1.0][k])
			_paste(sheet, await _shot(0.0, 0.40, 18.0, 1.705), k, i)
		for k in aims.size():
			rig.look_target = null if aims[k] == null else head * rig.scale.y + (aims[k] as Vector3)
			_run(rig, 1.2)
			_paste(sheet, await _shot(0.0, 0.40, 18.0, 1.705), k + 3, i)
		rig.queue_free()
		await _frames(1)
	sheet.save_png(out_dir.path_join("olhar.png"))


## Pedestres sorteados: de frente e de três-quartos, quatro pessoas por linha.
func _people(n: int) -> void:
	_resize(Vector2i(240, 280))
	var sheet := _sheet(8, ceili(n / 4.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in n:
		var rig := _person(Appearance.random(rng), true)
		for k in 2:
			_paste(sheet, await _shot([0.0, 48.0][k], 0.66), (i % 4) * 2 + k, i / 4)
		rig.queue_free()
		await _frames(1)
	sheet.save_png(out_dir.path_join("gente.png"))


## Uma fala inteira, foto a foto.
func _speech(ids: Array) -> void:
	_resize(Vector2i(220, 240))
	for id: String in ids:
		var rig := _person(Appearance.for_character(id), true)
		rig.say(LINE)
		var n := int(rig.face.speech_length() / 0.08) + 4
		var sheet := _sheet(10, ceili(n / 10.0))
		for i in n:
			_run(rig, 0.08)
			_paste(sheet, await _shot(10.0, 0.58, 25.0), i % 10, i / 10)
		rig.queue_free()
		await _frames(1)
		sheet.save_png(out_dir.path_join("fala_%s.png" % id))


# ------------------------------------------------------------------ estúdio

## `still`: o relógio do personagem é da ferramenta (ver _run), sem piscadas ao acaso.
func _person(a: Dictionary, still: bool = false) -> HumanoidRig:
	var rig := HumanoidRig.new()
	holder.add_child(rig)
	rig.setup(a)
	rig.rotation.y = PI          # de frente para +z (câmera)
	if still:
		rig.set_process(false)
		rig.face.calm = true
		_run(rig, 1.0)
	return rig


func _run(rig: HumanoidRig, seconds: float) -> void:
	for i in maxi(1, int(seconds * 50.0)):
		rig.step(0.02)


func _resize(size: Vector2i) -> void:
	cell = size * maxi(1, int(OS.get_environment("ESCALA")))
	vp.size = cell


func _sheet(cols: int, rows: int) -> Image:
	return Image.create_empty(cell.x * cols, cell.y * rows, false, Image.FORMAT_RGBA8)


## Foto do rosto, girando em volta dele (`deg`: 0 de frente, 90 de perfil). `height` e `front` são
## medidos no personagem em repouso; o ponto acompanha a cabeça de verdade.
func _shot(deg: float, dist: float = 0.62, fov: float = 26.0, height: float = 1.692, front: float = 0.0) -> Image:
	var rig: HumanoidRig
	for c in holder.get_children():
		if c is HumanoidRig and not c.is_queued_for_deletion():
			rig = c
	var sk := rig.skeleton
	var rest := sk.get_bone_global_rest(HumanoidMesh.HEAD)
	var head := sk.global_transform * sk.get_bone_global_pose(HumanoidMesh.HEAD)
	var out := Vector3(sin(deg_to_rad(deg)), 0.0, cos(deg_to_rad(deg)))
	var look := head * (rest.affine_inverse() * Vector3(0, height, -front if front > 0.0 else -0.035 * out.x))
	cam.fov = fov
	cam.position = look + (out * dist + Vector3(0, 0.02, 0)) * rig.scale.y
	cam.look_at(look, Vector3.UP)
	await _frames(2)
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img


func _paste(sheet: Image, img: Image, col: int, row: int) -> void:
	sheet.blit_rect(img, Rect2i(Vector2i.ZERO, cell), Vector2i(col * cell.x, row * cell.y))


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _studio() -> void:
	RenderingServer.directional_shadow_atlas_set_size(8192, true)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.size = cell
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.33, 0.35, 0.38)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.7)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-32, 38, 0)
	key.light_energy = 1.0
	key.shadow_enabled = OS.get_environment("SEM_SOMBRA") == ""
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 1.6
	key.shadow_bias = 0.02
	key.shadow_normal_bias = 0.6
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 200, 0)
	rim.light_energy = 0.4
	rim.light_color = Color(0.8, 0.88, 1.0)
	vp.add_child(rim)
	holder = Node3D.new()
	vp.add_child(holder)
	cam = Camera3D.new()
	cam.near = 0.02
	vp.add_child(cam)
	cam.make_current()
