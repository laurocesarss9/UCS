extends Node
## Mede o custo da multidão: monta o mundo, põe o jogador numa calçada movimentada ao meio-dia e
## mede o tempo de quadro (processo e física) com lotações diferentes.
## Uso: godot --headless --fixed-fps 60 --path . res://tools/crowd_bench.tscn [-- densidades [figurantes [perfil]]]
## (densidades separadas por vírgula, padrão 0,1,2,4; figurantes, padrão 110; perfil de qualidade
## para o alcance e as sombras, padrão o da máquina)

var world: World
var crowd: Crowd
var fake: Node3D
var cam: Camera3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var densities: Array[float] = [0.0, 1.0, 2.0, 4.0]
	if args.size() > 0:
		densities.clear()
		for s in args[0].split(","):
			densities.append(float(s))
	if args.size() > 2:
		Settings.profile = QualityProfiles.profile(args[2]).duplicate()
	Settings.profile["npc_far"] = int(args[1]) if args.size() > 1 else 110
	world = World.new()
	add_child(world)
	await world.build_async()
	world.time_of_day.paused = true
	world.time_of_day.set_hour(12.0)
	world.weather.set_weather("limpo", 0.0)
	fake = Node3D.new()
	add_child(fake)
	WorldRegistry.player = fake
	# calçada da orla, no meio do calçadão
	var layout := world.layout
	var p := Vector3(0.0, layout.sidewalk_h, 225.0)
	fake.global_position = p
	cam = Camera3D.new()
	cam.far = 2000.0
	add_child(cam)
	cam.global_position = p + Vector3(0, 2.0, 4.0)
	cam.look_at(p + Vector3(0, 1.4, -20.0), Vector3.UP)
	cam.make_current()
	crowd = Crowd.new()
	world.add_child(crowd)
	crowd.setup(layout, world.time_of_day, world.weather)
	for d in densities:
		await _run(d)
	get_tree().quit(0)


func _run(density: float) -> void:
	Settings.profile["npc_density"] = density
	crowd.clear()
	# enche a lotação (a multidão põe poucos por tique)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 40000:
		await get_tree().process_frame
		if crowd.active.size() + crowd.routine_count() >= crowd.target_population() - 1 \
				and Time.get_ticks_msec() - t0 > 3000:
			break
	for i in 60:
		await get_tree().process_frame
	var frames := 300
	var proc := 0.0
	var phys := 0.0
	var start := Time.get_ticks_usec()
	for i in frames:
		await get_tree().process_frame
		proc += Performance.get_monitor(Performance.TIME_PROCESS)
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	var wall := float(Time.get_ticks_usec() - start) / 1000.0 / frames
	var walking := 0
	var people: Array[NPC] = crowd.active.duplicate()
	people.append_array(crowd.routine.npcs() if crowd.routine != null else [])
	for n in people:
		if n.is_walking():
			walking += 1
	print("[bench] densidade %.1f: %d NPCs (%d andando) + %d figurantes · quadro %.2f ms · processo %.2f ms · física %.2f ms · %s" % [
		density, people.size(), walking, crowd.far.count, wall, proc / frames * 1000.0, phys / frames * 1000.0, crowd.far.stats])
