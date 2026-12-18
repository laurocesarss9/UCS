extends Node
## Capturas da multidão com nível de detalhe (validação visual): calçadão e avenida com NPCs
## completos perto e figuração de fundo longe, de dia, no fim da tarde, à noite e na chuva.
## Uso: xvfb-run godot --path . res://tools/crowd_shots.tscn -- <pasta> [perfil] [comparar | cena,cena...]

var world: World
var crowd: Crowd
var cam: Camera3D
var fake: Node3D
var out_dir := "user://multidao"
var only: PackedStringArray = []        # cenas pedidas (vazio = todas)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else out_dir
	if args.size() > 1:
		Settings.profile = QualityProfiles.profile(args[1]).duplicate()
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_window().size = Vector2i(1280, 720)
	world = World.new()
	add_child(world)
	await world.build_async()
	world.time_of_day.paused = true
	fake = Node3D.new()
	add_child(fake)
	WorldRegistry.player = fake
	crowd = Crowd.new()
	world.add_child(crowd)
	crowd.setup(world.layout, world.time_of_day, world.weather)
	cam = Camera3D.new()
	cam.far = 4000.0
	cam.fov = 65.0
	add_child(cam)
	var h := world.layout.sidewalk_h
	if args.size() > 2 and args[2] == "comparar":
		await _compare(h)
		get_tree().quit(0)
		return
	if args.size() > 2:
		only = args[2].split(",", false)
	# calçadão, olhando para leste ao longo da orla
	await _scene("orla_10h", 10.0, "limpo", Vector3(-60, h, 225), Vector3(-60, h + 1.7, 223.5), Vector3(60, h + 1.0, 226))
	await _scene("orla_18h", 18.2, "limpo", Vector3(-60, h, 225), Vector3(-60, h + 1.7, 223.5), Vector3(60, h + 1.0, 226))
	# calçada da avenida (lado da Princesa), olhando para oeste
	await _scene("avenida_12h", 12.0, "nublado", Vector3(40, h, 193), Vector3(40, h + 1.75, 196.5), Vector3(-80, h + 1.0, 192))
	await _scene("orla_chuva", 16.5, "chuva", Vector3(-60, h, 225), Vector3(-60, h + 1.7, 223.5), Vector3(60, h + 1.0, 226))
	await _scene("orla_noite", 21.0, "limpo", Vector3(-60, h, 225), Vector3(-60, h + 1.7, 223.5), Vector3(60, h + 1.0, 226))
	get_tree().quit(0)


func _scene(id: String, hour: float, weather: String, player_pos: Vector3, cam_pos: Vector3, look: Vector3) -> void:
	if not only.is_empty() and not only.has(id):
		return
	crowd.clear()
	world.time_of_day.set_hour(hour)
	world.weather.set_weather(weather, 0.0)
	fake.global_position = player_pos
	cam.make_current()
	cam.global_position = cam_pos
	cam.look_at(look, Vector3.UP)
	await get_tree().create_timer(15.0).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := out_dir.path_join(id + ".png")
	img.save_png(path)
	var in_view := 0
	var on_lines := 0
	for w: Dictionary in crowd.far.walkers():
		if cam.is_position_in_frustum((w.pos as Vector3) + Vector3(0, 1, 0)):
			in_view += 1
		if not bool(world.layout.walk_loops[int(w.loop)].get("closed", false)):
			on_lines += 1
	var near_view := 0
	var people: Array[NPC] = crowd.active.duplicate()
	if crowd.routine != null:
		people.append_array(crowd.routine.npcs())
	for n in people:
		if cam.is_position_in_frustum(n.global_position + Vector3(0, 1, 0)):
			near_view += 1
	print("[multidao] %s: %d NPCs completos (%d com agenda, %d no quadro), %d figurantes (%d no quadro, %d na orla/avenida) · %s" % [path,
		people.size(), crowd.routine_count(), near_view, crowd.far.count, in_view, on_lines, crowd.far.stats])


## Lado a lado: NPC completo (esquerda) e figurante (direita) com a mesma aparência, de perto, a
## 25 m e a 50 m (a troca acontece por volta de 50-60 m).
func _compare(h: float) -> void:
	crowd.set_process(false)
	crowd.far.set_process(false)
	crowd.clear()
	world.time_of_day.set_hour(10.0)
	world.weather.set_weather("limpo", 0.0)
	fake.global_position = Vector3(0, h, 300)
	var rows := [0, 3, 12, 25, 31, 44]
	for i in rows.size():
		var row: int = rows[i]
		var x := -7.5 + i * 3.0
		var p := Vector3(x, h, 224.0)
		var npc := crowd._acquire(crowd.appearance_of_row(row), "praia")
		npc.place(p, 0.0, false)
		npc.set_pose("idle")
		npc.process_mode = Node.PROCESS_MODE_DISABLED
		npc.rig.process_mode = Node.PROCESS_MODE_INHERIT
		var umb := 1 + i % 6 if i >= 4 else 0
		if umb > 0:
			npc.set_umbrella(true, Crowd.UMBRELLA_COLORS[umb - 1])
		crowd.far.debug_place(p + Vector3(1.1, 0, 0), 0.0, row, 0.25 if i % 2 == 1 else 0.0, 1.0 if i % 2 == 1 else 0.0, umb)
	cam.make_current()
	for v: Array in [["comparar_perto", 9.0], ["comparar_25m", 25.0], ["comparar_50m", 50.0]]:
		var dist: float = v[1]
		cam.fov = 65.0 if dist < 20.0 else 22.0
		cam.global_position = Vector3(0, h + 1.4, 224.0 - dist)
		cam.look_at(Vector3(0, h + 1.0, 224.0), Vector3.UP)
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(out_dir.path_join(str(v[0]) + ".png"))
	print("[multidao] comparação salva em ", out_dir)
