extends "res://tools/shot_stage.gd"
## Fotos do trabalho policial (validação visual).
##   poses:  xvfb-run godot --path . res://tools/police_shots.tscn -- <pasta> poses [pose,pose,...]
##           prancha com cada pose de frente e de lado, no estúdio;
##   cena:   xvfb-run godot --fixed-fps 20 --path . res://tools/police_shots.tscn -- <pasta> cena [hora]
##           uma abordagem completa no plantão livre: observar, ordem, conversa, revista, algemas,
##           custódia e entrega na viatura;
##   disputa: (como `cena`) a pessoa resiste à algema: a disputa começando, com acerto, com erro e no fim.

const POSES := ["halt", "hands_up", "hands_head", "palms", "film", "search", "cuffing", "cuffed", "peek", "radio"]
const CELL := Vector2i(230, 420)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_open_dir(args)
	if args.size() > 1 and args[1] == "cena":
		await _scene(float(args[2]) if args.size() > 2 else 16.0)
	elif args.size() > 1 and args[1] == "disputa":
		await _resist(float(args[2]) if args.size() > 2 else 16.0)
	else:
		await _poses(Array(args[2].split(",", false)) if args.size() > 2 else POSES)
	get_tree().quit(0)


# ------------------------------------------------------------------ poses
func _poses(list: Array) -> void:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.size = CELL
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.33, 0.35, 0.38)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.7)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 35, 0)
	key.light_energy = 1.3
	vp.add_child(key)
	var cam := Camera3D.new()
	cam.fov = 32.0
	vp.add_child(cam)
	cam.make_current()
	var sheet := Image.create_empty(CELL.x * list.size(), CELL.y * 2, false, Image.FORMAT_RGBA8)
	var civil := {"skin": "#8D5A3B", "hair": "short", "hair_color": "#17110C", "outfit": "casual", "top": "#2E6FB5",
		"bottom": "#454B53", "shoes": "#D9D9D9"}
	for i in list.size():
		var p: String = list[i]
		var rig := HumanoidRig.new()
		vp.add_child(rig)
		rig.setup(Appearance.for_character("ventura") if p in ["halt", "search", "cuffing", "radio", "aim", "aim_low", "reload", "cover", "tend"]
			else Appearance.from_dict(civil))
		rig.pose = p
		if p == "film":
			rig.set_prop("celular", true)
		await _frames(45)
		for k in 2:
			cam.global_position = Vector3(0.7, 1.3, -3.4) if k == 0 else Vector3(-3.3, 1.3, -0.9)
			cam.look_at(Vector3(0, 0.95, 0), Vector3.UP)
			await _frames(2)
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(i * CELL.x, k * CELL.y))
		rig.queue_free()
	sheet.save_png(out_dir.path_join("poses.png"))
	print("[policia] ", out_dir.path_join("poses.png"))


# ------------------------------------------------------------------ cena
func _scene(hour: float) -> void:
	await _start_shift(hour)
	await _shot("01_rua")
	var n := _pick()
	var to := n.global_position - player.global_position
	session.camera_rig.yaw = CityLayout.yaw_from_dir(to)
	session.camera_rig.pitch = -0.06
	Input.action_press("aim")
	await _seconds(0.8)
	n = police.target if police.target != null else n
	await _shot("02_observar")
	Input.action_release("aim")
	var e := police.start_encounter(n)
	e.forced_reaction = "coopera"
	await _seconds(0.35)
	await _shot("03_ordem")
	await _until(func() -> bool: return e.phase == Encounter.Phase.HELD, 4.0)
	var dir := player.global_position - n.global_position
	dir.y = 0.0
	player.global_position = n.global_position + dir.normalized() * 1.8 + Vector3(0, 0.05, 0)
	await _seconds(0.7)
	await _shot("04_parada")
	n._on_interacted(player)
	await _seconds(1.0)
	await _shot("05_conversa")
	await _to_choice()
	await _seconds(0.4)
	await _shot("06_escolhas")
	_choose("documento")
	await _seconds(1.5)
	await _shot("07_documento")
	await _to_choice()
	_choose("revistar")
	await _until(func() -> bool: return e._staging == "revista", 8.0, true)
	await _seconds(1.7)
	await _shot("08_revista")
	await _to_choice()
	_choose("conduzir")
	await _until(func() -> bool: return e._staging == "algemas", 8.0, true)
	await _seconds(1.5)
	await _shot("09_algemas")
	session.entities.vehicle(GameSession.SHIFT_CAR).set_present(false)       # sem ela por perto, vem o apoio
	await _until(func() -> bool: return police.custody != null, 8.0, true)
	await _until(func() -> bool: return police.custody.support != null and police.custody.support.phase == SupportUnit.Phase.COMING, 14.0)
	var s := police.custody.support
	await _until(func() -> bool: return s.distance_left() < 9.0, 14.0)
	session.camera_rig.yaw = CityLayout.yaw_from_dir(s.stop_point - player.global_position)
	await _seconds(0.3)
	await _shot("10_viatura")
	await _until(func() -> bool: return s.is_ready() and s._walk_i >= s._officer_path.size(), 14.0)
	var goal := s.meeting_point() + Vector3(1.0, 0, 0.8)
	var t := 0.0
	var shot := false
	while t < 40.0 and Vector2(goal.x - player.global_position.x, goal.z - player.global_position.z).length() > 0.4:
		var d := goal - player.global_position
		session.camera_rig.yaw = CityLayout.yaw_from_dir(d)
		player.use_input_override = true
		player.input_override = Vector2(0, -0.6)
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if t > 0.9 and not shot:
			shot = true
			await _shot("11_conducao")
	player.use_input_override = false
	await _seconds(0.8)
	await _shot("12_entrega")


# ------------------------------------------------------------------ disputa
func _resist(hour: float) -> void:
	await _start_shift(hour)
	var n := _pick()
	var e := police.start_encounter(n)
	e.forced_reaction = "coopera"
	await _until(func() -> bool: return e.phase == Encounter.Phase.HELD, 4.0)
	var dir := player.global_position - n.global_position
	dir.y = 0.0
	player.global_position = n.global_position + dir.normalized() * 1.8 + Vector3(0, 0.05, 0)
	await _seconds(0.7)
	n._on_interacted(player)
	await _to_choice()
	Struggle.forced = 1
	_choose("conduzir")
	await _until(func() -> bool: return police.struggle != null, 12.0, true)
	var s := police.struggle
	if s == null:
		print("[fotos] ninguém resistiu")
		return
	await _seconds(0.7)
	await _shot("disputa_1_comeco")
	await _until(func() -> bool: return s.in_zone(), 4.0)
	s.attempt()
	await _seconds(0.15)
	await _shot("disputa_2_acerto")
	s.calm()
	await _until(func() -> bool: return not s.in_zone(), 4.0)
	s.attempt()
	await _seconds(0.15)
	await _shot("disputa_3_tranco")
	while is_instance_valid(s) and not s.over:
		if s.in_zone():
			s.attempt()
		await get_tree().process_frame
	await _seconds(0.5)
	await _shot("disputa_4_contida")


func _pick() -> NPC:
	var best: NPC
	for n in session.crowd.people_near(session.player.global_position, 40.0):
		if n.is_seated() or n.busy_by != null:
			continue
		if best == null or n.global_position.distance_to(session.player.global_position) < best.global_position.distance_to(session.player.global_position):
			best = n
	return best
