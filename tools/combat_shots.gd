extends "res://tools/shot_stage.gd"
## Fotos do confronto (validação visual).
##   poses:  xvfb-run godot --path . res://tools/combat_shots.tscn -- <pasta> poses
##           prancha com as poses armadas, de frente e de lado, no estúdio
##   rua:    xvfb-run godot --fixed-fps 20 --path . res://tools/combat_shots.tscn -- <pasta> rua [hora]
##           um confronto no meio da rua: impasse, conversa, tiroteio, rendição, algema e socorro
##   passos: (como `rua`) sem depender da sorte do tiroteio: coberto, cercado, ferido, socorro e curativo

const CELL := Vector2i(230, 420)
## [nome, aparência, pose, braços, peça, agachado, andando de lado]
const POSES := [
	["armado", "ventura", "idle", "armed", "pistola", 0.0, 0.0], ["mira", "ventura", "idle", "aim", "pistola", 0.0, 0.0],
	["mira_agachado", "ventura", "idle", "aim", "pistola", 1.0, 0.0], ["de_lado", "ventura", "idle", "aim", "pistola", 0.0, 1.0],
	["encostado", "ventura", "idle", "ready_high", "pistola", 0.0, 0.0], ["recarga", "ventura", "idle", "reload", "pistola", 0.0, 0.0],
	["enguia", "ventura", "idle", "aim", "enguia", 0.0, 0.0], ["um_braco", "civil", "idle", "aim_one", "revolver", 0.0, 0.0],
	["encolhido", "civil", "cower", "", "", 0.0, 0.0], ["ferido", "civil", "wounded", "", "", 0.0, 0.0],
	["choque", "civil", "stunned", "", "", 0.0, 0.0], ["algemado", "civil", "sit_cuffed", "", "", 0.0, 0.0],
	["ajoelhado", "civil", "kneel", "", "", 0.0, 0.0], ["socorro", "ventura", "tend", "", "", 0.0, 0.0],
	["curativo", "ventura", "bandage", "", "", 0.0, 0.0], ["sentado", "civil", "sit_floor", "", "", 0.0, 0.0],
	["caido", "civil", "tumble", "", "", 0.0, 0.0], ["sem_folego", "civil", "tired", "", "", 0.0, 0.0],
]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_open_dir(args)
	if args.size() > 1 and args[1] == "rua":
		await _street(float(args[2]) if args.size() > 2 else 16.0)
	elif args.size() > 1 and args[1] == "passos":
		await _steps(float(args[2]) if args.size() > 2 else 16.0)
	else:
		await _poses()
	get_tree().quit(0)


func _poses() -> void:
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
	var sheet := Image.create_empty(CELL.x * POSES.size(), CELL.y * 2, false, Image.FORMAT_RGBA8)
	var civil := {"skin": "#8D5A3B", "hair": "short", "hair_color": "#17110C", "outfit": "casual", "top": "#2E6FB5",
		"bottom": "#454B53", "shoes": "#D9D9D9"}
	for i in POSES.size():
		var p: Array = POSES[i]
		var rig := HumanoidRig.new()
		vp.add_child(rig)
		rig.setup(Appearance.for_character("ventura") if p[1] == "ventura" else Appearance.from_dict(civil))
		rig.pose = p[2]
		rig.arms = p[3]
		rig.reload_t = 0.45
		if p[4] != "":
			rig.set_prop(p[4], true)
		rig.crouch = p[5]
		if p[6] > 0.0:
			rig.speed = 1.6
			rig.strafe = Vector2(1, 0)
		await _frames(50)
		for k in 2:
			cam.global_position = Vector3(0.7, 1.3, -3.4) if k == 0 else Vector3(-3.3, 1.3, -0.9)
			cam.look_at(Vector3(0, 0.95, 0), Vector3.UP)
			await _frames(2)
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(i * CELL.x, k * CELL.y))
		rig.queue_free()
	sheet.save_png(out_dir.path_join("poses_armadas.png"))
	print("[combate] ", out_dir.path_join("poses_armadas.png"))


# ------------------------------------------------------------------ na rua

## Ventura e dois suspeitos frente a frente na calçada do Centro.
func _face_off() -> Confrontation:
	var a := Vector3(-20, 0, 110)
	var g := world.layout.ped
	var here := g.position(g.nearest(a, 40.0))
	var ahead := g.position(g.nearest(here + Vector3(14, 0, 0), 20.0))
	var dir := (ahead - here).normalized()
	_stand(here, ahead)
	await _seconds(2.0)
	var side := Vector3(-dir.z, 0, dir.x)
	var c := police.start_confrontation({
		"id": "fotos", "center": here + dir * 7.0, "half": Vector2(18, 18), "phase": Confrontation.Phase.STANDOFF, "tension": 0.45,
		"foes": [_foe("assaltante", ahead, here), _foe("encarregado", ahead + side * 1.8, here)],
		"exits": [ahead + dir * 14.0],
	})
	session.camera_rig.yaw = CityLayout.yaw_from_dir(dir)
	await _seconds(1.6)
	return c


func _look_at(p: Vector3, pitch: float = -0.08) -> void:
	session.camera_rig.yaw = CityLayout.yaw_from_dir(p - player.global_position)
	session.camera_rig.pitch = pitch


## Encosta Ventura no obstáculo mais perto que fique entre ele e os suspeitos (um carro, de preferência).
func _hide_somewhere(c: Confrontation) -> bool:
	await get_tree().physics_frame
	var threat := c.foes[0].position()
	var from := player.global_position
	var best := Vector3.INF
	var best_d := INF
	for cell in c.grid.edges:
		var p := c.grid.point_of(cell)
		var to := (threat - p).normalized()
		var found := PlayerCover.find(c.space(), p, to)
		if found.is_empty() or (found.normal as Vector3).dot(-to) < 0.7 or p.distance_to(threat) < 6.0:
			continue
		if Ballistics.open(c.space(), threat + Vector3(0, CoverFinder.EYE, 0), found.pos + Vector3(0, CoverFinder.BODY, 0)):
			continue
		var d := p.distance_to(from) + (6.0 if found.high else 0.0)
		if d < best_d:
			best_d = d
			best = found.pos
	if not best.is_finite():
		return false
	_stand(best, threat)
	for k in 4:
		await get_tree().physics_frame
	return player.take_cover()


## As cenas que no tiroteio de verdade dependem da sorte, uma por uma.
func _steps(hour: float) -> void:
	await _start_shift(hour)
	var c := await _face_off()
	var first := c.foes[0]
	var second := c.foes[1]
	player.use_input_override = true
	player.input_override = Vector2.ZERO
	player.health = 100000.0          # ninguém cai no meio da foto
	c.open_fire(false)
	if await _hide_somewhere(c):
		police.gunplay.draw()
		await _seconds(0.9)
		_look_at(first.position())
		await _seconds(0.3)
		await _shot("04_coberto")
		player.cover.leave()
	else:
		print("[fotos] nenhum lugar para se cobrir")
	first.hurt(500.0, (first.position() - player.global_position).normalized())
	second.surrender()
	_stand(first.position() + (player.global_position - first.position()).normalized() * 3.4, first.position())
	await _seconds(1.4)
	_look_at(first.position().lerp(second.position(), 0.4), -0.16)
	await _seconds(0.3)
	await _shot("07_ferido")
	_stand(first.position() + Vector3(1.1, 0, 0.4), first.position())
	await _seconds(0.3)
	c.hands.start("socorrer", first)
	await _seconds(1.7)
	await _shot("09_socorro")
	await _until(func() -> bool: return not c.hands.busy(), 6.0)
	c.hands.start("algemar", second)
	await _seconds(1.5)
	await _shot("08_algema")
	await _until(func() -> bool: return not is_instance_valid(c) or not c.hands.busy(), 6.0)
	await _seconds(1.0)
	player.health = 40.0
	police.gunplay.heal()
	await _seconds(0.9)
	await _shot("11_curativo")


func _street(hour: float) -> void:
	await _start_shift(hour)
	var c := await _face_off()
	await _shot("01_impasse")
	police.give_order()
	await _seconds(1.0)
	await _shot("02_conversa")
	await _to_choice()
	await _seconds(0.4)
	await _shot("03_jeitos")
	DialogueManager.stop()
	await _seconds(0.3)
	police.gunplay.draw()
	c.open_fire(false)
	var bot := FightBot.new(c, 5)
	bot.skill = 1.6
	var got := {}
	var t := 0.0
	var over := [false]
	c.ended.connect(func(_r: Dictionary) -> void: over[0] = true)
	while t < 90.0 and not over[0]:
		bot.tick(get_physics_process_delta_time())
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if over[0]:
			break
		if not got.has("coberto") and player.cover.active and not player.aiming and bot.doing == FightBot.Do.HIDE:
			got["coberto"] = true
			await _shot("04_coberto")
		elif not got.has("mira") and player.aiming and police.gunplay.is_ready_to_fire() and police.gunplay.weapon().bloom > 0.5:
			got["mira"] = true
			await _shot("05_tiro")
		elif not got.has("rende") and c.count_state([Opponent.State.SURRENDER]) > 0:
			got["rende"] = true
			await _shot("06_rende")
		elif not got.has("ferido") and c.count_state([Opponent.State.WOUNDED]) > 0:
			got["ferido"] = true
			await _shot("07_ferido")
		elif not got.has("algema") and c.is_staging() and player.rig.pose == "cuffing":
			got["algema"] = true
			await _shot("08_algema")
		elif not got.has("socorro") and c.is_staging() and player.rig.pose == "tend":
			got["socorro"] = true
			await _shot("09_socorro")
	bot.stop()
	await _seconds(0.5)
	await _shot("10_fim")
