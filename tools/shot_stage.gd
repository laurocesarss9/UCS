extends Node
## Base das fotos de validação dentro do jogo: monta o mundo, começa um plantão livre e fotografa
## só nos momentos pedidos. Entre uma foto e outra nada é desenhado (sem GPU, a simulação corre
## muito mais rápido). Perfil de qualidade pela variável de ambiente PERFIL (padrão: medio).

var out_dir := "user://fotos"
var ui: UIRoot
var world: World
var session: GameSession
var police: PoliceDirector
var player: Player


func _open_dir(args: PackedStringArray) -> void:
	out_dir = args[0] if args.size() > 0 else out_dir
	DirAccess.make_dir_recursive_absolute(out_dir)


func _start_shift(hour: float) -> void:
	SaveSystem.save_dir = "user://fotos_%d" % OS.get_process_id()
	Settings.profile = QualityProfiles.profile(OS.get_environment("PERFIL") if OS.has_environment("PERFIL") else "medio").duplicate()
	if OS.has_environment("DOF"):          # o desfoque dos planos fechados num perfil leve, para fotos rápidas
		Settings.profile["dof"] = true
	get_window().size = Vector2i(1280, 720)
	ui = UIRoot.new()
	add_child(ui)
	world = World.new()
	add_child(world)
	await world.build_async()
	session = GameSession.new()
	add_child(session)
	session.setup(world, ui)
	ui.loading.visible = false
	RenderingServer.render_loop_enabled = false
	police = session.police
	player = session.player
	session.new_shift()
	police.calls.enabled = false
	Struggle.forced = 0          # ninguém resiste à algema no meio de uma sequência de fotos
	world.time_of_day.set_hour(hour)
	world.time_of_day.paused = true
	await _seconds(2.0)


## Leva o jogador até um ponto, olhando para outro.
func _stand(at: Vector3, look: Vector3) -> void:
	world.streamer.ensure_loaded(at)
	player.global_position = Vector3(at.x, world.layout.surface_height(at.x, at.z) + 0.1, at.z)
	player.velocity = Vector3.ZERO
	player.rotation.y = CityLayout.yaw_from_dir(look - at)
	session.camera_rig.snap_behind(player.rotation.y)
	session.camera_rig.pitch = -0.1


func _choose(act: String) -> void:
	var list: Array = DialogueManager.current_line.get("choices", [])
	for i in list.size():
		if String(list[i].get("act", "")) == act:
			DialogueManager.choose(i)
			return
	print("[fotos] sem a escolha ", act)


func _to_choice() -> void:
	await _until(func() -> bool: return DialogueManager.is_awaiting_choice(), 12.0, true)


func _until(cond: Callable, limit: float, advance: bool = false) -> void:
	var t := 0.0
	while t < limit and not cond.call():
		if advance:
			DialogueManager.advance()
		await get_tree().process_frame
		t += get_process_delta_time()


func _shot(id: String) -> void:
	print("[fotos] pronto para %s (%.0f s)" % [id, Time.get_ticks_msec() / 1000.0])
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	var path := out_dir.path_join(id + ".png")
	get_viewport().get_texture().get_image().save_png(path)
	print("[fotos] %s (%.0f s)" % [path, Time.get_ticks_msec() / 1000.0])
	RenderingServer.render_loop_enabled = false


func _seconds(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
