extends Node3D
## Diagnóstico visual: jogador e NPCs lado a lado num cenário mínimo.


func _ready() -> void:
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(cs)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	mi.mesh = pm
	floor_body.add_child(mi)
	add_child(floor_body)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.6, 0.7)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	add_child(env)
	var player := Player.new()
	add_child(player)
	player.teleport(Vector3(0, 0, 0), 0.0)
	for i in 2:
		var n := NPC.new()
		add_child(n)
		n.setup_story({"id": "diag_%d" % i, "character": "ventura" if i == 0 else "pacheco", "pose": "idle"})
		n.place(Vector3(-1.2 + i * 2.4, 0, 0), 0.0, true)
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0, 1.4, 4.0)
	cam.look_at(Vector3(0, 1.0, 0))
	cam.make_current()
	for f in 30:
		await get_tree().process_frame
	print("player rig global: ", player.rig.global_transform.origin, " mesh aabb: ", player.rig.mesh_instance.get_aabb())
	print("bone0 pose: ", player.rig.skeleton.get_bone_global_pose(0))
	var img := get_viewport().get_texture().get_image()
	var out := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp/diag_player.png"
	img.save_png(out)
	print("salvo: ", out)
	get_tree().quit()
