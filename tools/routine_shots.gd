extends Node
## Capturas da rotina da cidade (validação visual): a multidão com os moradores de agenda perto de
## uma padaria de manhã (de fora e de dentro), dentro de um botequim à noite e numa calçada no fim
## da tarde. Uso: xvfb-run godot --path . res://tools/routine_shots.tscn -- <pasta>

var world: World
var crowd: Crowd
var cam: Camera3D
var fake: Node3D
var out_dir := "user://rotina"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else out_dir
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_window().size = Vector2i(1280, 720)
	world = World.new()
	add_child(world)
	await world.build_async()
	world.time_of_day.paused = true
	world.weather.set_weather("limpo", 0.0)
	Settings.profile["npc_density"] = 1.0
	fake = Node3D.new()
	add_child(fake)
	WorldRegistry.player = fake
	crowd = Crowd.new()
	world.add_child(crowd)
	crowd.setup(world.layout, world.time_of_day, world.weather)
	cam = Camera3D.new()
	cam.far = 4000.0
	cam.fov = 70.0
	add_child(cam)

	var padaria := _shop("padaria", 7.5)
	var bar := _shop("botequim", 21.0)
	if not padaria.is_empty():
		var fr := ShopLayout.frame(padaria)
		await _scene(7.5, fr * Vector3(0.0, 0.0, -14.0), [
			["padaria_fora", fr * Vector3(2.5, 1.7, -9.0), fr * Vector3(-0.5, 1.4, 2.5)],
			["padaria_dentro", fr * Vector3(-0.8, 1.65, 0.4), fr * Vector3(0.3, 1.1, float(padaria.depth))],
		])
	if not bar.is_empty():
		var fr := ShopLayout.frame(bar)
		await _scene(21.0, fr * Vector3(0.0, 0.0, -14.0), [
			["botequim_dentro", fr * Vector3(-float(bar.hw) + 0.6, 1.7, 0.5), fr * Vector3(0.5, 1.0, float(bar.depth) - 1.0)],
			["botequim_fora", fr * Vector3(-3.0, 1.7, -8.0), fr * Vector3(0.0, 1.3, 2.0)],
		])
	if not padaria.is_empty():
		# calçada no fim da tarde, de costas para a padaria
		var fr := ShopLayout.frame(padaria)
		await _scene(18.2, fr * Vector3(0.0, 0.0, -14.0), [
			["calcada_18h", fr * Vector3(-12.0, 1.7, -2.2), fr * Vector3(14.0, 1.2, -2.2)],
		])
	get_tree().quit(0)


## Uma loja do tipo aberta na hora dada, com frente larga (boa de fotografar).
func _shop(kind: String, h: float) -> Dictionary:
	for shop: Dictionary in world.layout.shops:
		if shop.kind == kind and float(shop.hw) >= 4.0 and ShopLayout.is_open(shop, h):
			return shop
	return {}


## Coloca o jogador num ponto, deixa a rotina povoar a rua (sem câmera: ninguém "vê" quem surge)
## e fotografa cada vista depois de alguns segundos de movimento.
func _scene(h: float, player_pos: Vector3, views: Array) -> void:
	crowd.clear()
	world.time_of_day.set_hour(h)
	for d: RollupDoor in world.shops.doors:
		d.set_open(ShopLayout.is_open(d.shop, h), true)
	fake.global_position = player_pos
	cam.clear_current()
	await get_tree().create_timer(5.0).timeout
	for v: Array in views:
		cam.make_current()
		cam.global_position = v[1]
		cam.look_at(v[2], Vector3.UP)
		await get_tree().create_timer(2.5).timeout
		var path := "%s/%s.png" % [out_dir, v[0]]
		get_viewport().get_texture().get_image().save_png(path)
		print("[rotina] %s: %d moradores na rua, %d de passagem" % [path, crowd.routine_count(), crowd.active.size()])
