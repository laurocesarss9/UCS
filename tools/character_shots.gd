extends Node
## Estúdio de personagens (validação visual da arte): fotografa os personagens principais com luz
## neutra, de corpo inteiro e o rosto de frente e de três-quartos, e monta duas pranchas:
## corpos.png (uma coluna por personagem) e rostos.png (frente em cima, três-quartos embaixo).
## Uso: xvfb-run godot --path . res://tools/character_shots.tscn -- <pasta> [id,id,...|todos] [pose]
## Variável de ambiente GIRO: gira os corpos (180 = de costas).
## "oficio:estivador" (ou "oficio:estivador:7", com a semente da pessoa) no lugar de um id: gente de serviço (Trades).
## "moto:ventura" ou "moto:7" (a semente de alguém da rua): a pessoa de capacete.
## No mundo do jogo (luz do sol, céu e sombras de verdade), todos em fila no ponto de partida:
##      xvfb-run godot --path . res://tools/character_shots.tscn -- <pasta> mundo [hora] [clima]

const IDS := ["ventura", "pacheco", "duarte", "rosa", "nonato", "conceicao", "diego"]
const BODY := Vector2i(300, 600)
const FACE := Vector2i(300, 340)

var out_dir := "user://personagens"
var vp: SubViewport
var cam: Camera3D
var holder: Node3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else out_dir
	var ids: Array = IDS
	if args.size() > 1 and args[1] != "todos":
		ids = Array(args[1].split(",", false))
	var pose := args[2] if args.size() > 2 else "idle"
	DirAccess.make_dir_recursive_absolute(out_dir)
	if args.size() > 1 and args[1] == "mundo":
		await _in_world(float(args[2]) if args.size() > 2 else 10.0, args[3] if args.size() > 3 else "limpo")
		return
	_studio()
	var bodies := Image.create_empty(BODY.x * ids.size(), BODY.y, false, Image.FORMAT_RGBA8)
	var faces := Image.create_empty(FACE.x * ids.size(), FACE.y * 2, false, Image.FORMAT_RGBA8)
	for i in ids.size():
		var id: String = ids[i]
		var rig := HumanoidRig.new()
		holder.add_child(rig)
		rig.setup(_look(id, i))
		rig.pose = pose
		rig.rotation.y = PI + deg_to_rad(float(OS.get_environment("GIRO")))    # de frente para +z (câmera)
		await _frames(8)
		var h := float(rig.appearance.get("height", 1.0))
		var img := await _shot(BODY, Vector3(0.9, 1.25 * h, 2.6), Vector3(0, 0.93 * h, 0), 40.0)
		bodies.blit_rect(img, Rect2i(Vector2i.ZERO, BODY), Vector2i(i * BODY.x, 0))
		img = await _shot(FACE, Vector3(0.0, 1.71 * h, 0.62), Vector3(0, 1.69 * h, 0), 24.0)
		faces.blit_rect(img, Rect2i(Vector2i.ZERO, FACE), Vector2i(i * FACE.x, 0))
		img = await _shot(FACE, Vector3(0.44, 1.73 * h, 0.44), Vector3(0, 1.69 * h, 0), 24.0)
		faces.blit_rect(img, Rect2i(Vector2i.ZERO, FACE), Vector2i(i * FACE.x, FACE.y))
		rig.queue_free()
		await _frames(2)
		print("[personagens] %s" % id)
	bodies.save_png(out_dir.path_join("corpos.png"))
	faces.save_png(out_dir.path_join("rostos.png"))
	print("[personagens] pranchas em %s" % out_dir)
	get_tree().quit(0)


func _look(id: String, i: int) -> Dictionary:
	if id.begins_with("moto:"):
		var who := id.trim_prefix("moto:")
		if not who.is_valid_int():
			return Appearance.helmeted(Appearance.for_character(who))
		return Appearance.helmeted(Motorist.look(int(who)), Motorist.helmet(int(who)))
	if not id.begins_with("oficio:"):
		return Appearance.for_character(id)
	var part := id.split(":")
	var rng := RandomNumberGenerator.new()
	rng.seed = int(part[2]) if part.size() > 2 else 31 + i
	return Trades.dress(Appearance.random(rng, "porto"), part[1], rng.seed)


func _studio() -> void:
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.size = BODY
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.33, 0.35, 0.38)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.7)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 35, 0)
	key.light_energy = 1.3
	key.shadow_enabled = true
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 200, 0)
	rim.light_energy = 0.45
	rim.light_color = Color(0.8, 0.88, 1.0)
	vp.add_child(rim)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(6, 6)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.42, 0.42, 0.44)
	floor_mi.material_override = fm
	vp.add_child(floor_mi)
	holder = Node3D.new()
	vp.add_child(holder)
	cam = Camera3D.new()
	vp.add_child(cam)
	cam.make_current()


func _shot(size: Vector2i, pos: Vector3, look: Vector3, fov: float) -> Image:
	vp.size = size
	cam.fov = fov
	cam.global_position = pos
	cam.look_at(look, Vector3.UP)
	await _frames(3)
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Fila com todos os personagens no ponto de partida do jogador: foto do grupo e de perto.
func _in_world(hour: float, weather_id: String) -> void:
	get_window().size = Vector2i(1280, 720)
	var w := World.new()
	add_child(w)
	await w.build_async()
	w.time_of_day.paused = true
	w.time_of_day.set_hour(hour)
	w.weather.set_weather(weather_id, 0.0)
	var yaw := w.layout.player_spawn_yaw
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var center := w.layout.player_spawn + fwd * 4.2
	for i in IDS.size():
		var rig := HumanoidRig.new()
		add_child(rig)
		rig.setup(Appearance.for_character(IDS[i]))
		var p := center + right * (float(i) - (IDS.size() - 1) * 0.5) * 0.74
		p.y = w.layout.surface_height(p.x, p.z)
		rig.global_position = p
		rig.rotation.y = yaw + PI      # de frente para o ponto de partida (câmera)
	var cam3 := Camera3D.new()
	cam3.far = 4000.0
	add_child(cam3)
	cam3.make_current()
	var gy := w.layout.surface_height(center.x, center.z)
	var shots := [
		["grupo", w.layout.player_spawn + Vector3(0, 1.45, 0), center + Vector3(0, gy - center.y + 1.0, 0), 40.0],
		["perto", center - fwd * 1.25 + Vector3(0, gy - center.y + 1.62, 0) - right * 1.48,
			center + Vector3(0, gy - center.y + 1.6, 0) - right * 1.48, 34.0],
	]
	for sh: Array in shots:
		cam3.fov = float(sh[3])
		cam3.global_position = sh[1]
		cam3.look_at(sh[2], Vector3.UP)
		await _frames(30)
		await RenderingServer.frame_post_draw
		var path := out_dir.path_join("mundo_%s_%02d_%s.png" % [sh[0], int(hour), weather_id])
		get_viewport().get_texture().get_image().save_png(path)
		print("[personagens] ", path)
	get_tree().quit(0)
