extends Node
## Capturas de tela do mundo em pontos de vista fixos (validação visual / documentação).
## Uso: xvfb-run godot --path . res://tools/screenshot.tscn -- <pasta_saida> [hora] [clima] [filtro]

const VIEWS := [
	{"id": "base", "pos": Vector3(-232, 2.4, -186), "look": Vector3(-246, 3.0, -205)},
	{"id": "orla", "pos": Vector3(-60, 6.0, 236), "look": Vector3(60, 3.0, 205)},
	{"id": "morro", "pos": Vector3(100.0, 1.8, -36.0), "look": Vector3(135, 22.0, -150)},
	{"id": "escadaria", "pos": Vector3(103.0, 1.9, -70), "look": Vector3(108, 6.0, -100)},
	{"id": "arcos", "pos": Vector3(-170, 2.2, -380), "look": Vector3(-140, 8.0, -400)},
	{"id": "praca", "pos": Vector3(-335, 2.0, -232), "look": Vector3(-335, 9.0, -290)},
	{"id": "loja", "pos": Vector3(-160, 1.8, 30), "look": Vector3(-178, 2.0, 18)},
	{"id": "mirante", "pos": Vector3(206, 0.0, -236), "look": Vector3(80, -40.0, 150), "rel": true},
	{"id": "aerea", "pos": Vector3(-420, 160, 420), "look": Vector3(0, 0, -100)},
]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "user://shots"
	var hour := float(args[1]) if args.size() > 1 else 10.0
	var weather_id: String = args[2] if args.size() > 2 else "limpo"
	var only: String = args[3] if args.size() > 3 else ""
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_window().size = Vector2i(1280, 720)
	var w := World.new()
	add_child(w)
	await w.build_async()
	var cam := Camera3D.new()
	cam.far = 9000.0
	cam.fov = 70.0
	add_child(cam)
	cam.make_current()
	w.time_of_day.paused = true
	w.time_of_day.set_hour(hour)
	w.weather.set_weather(weather_id, 0.0)
	for v: Dictionary in VIEWS:
		if only != "" and not String(v.id).contains(only):
			continue
		var p: Vector3 = v.pos
		var look: Vector3 = v.look
		if v.get("rel", false):
			var gy := w.layout.surface_height(p.x, p.z)
			p.y = gy + 1.7
			look.y += gy
		cam.global_position = p
		cam.look_at(look, Vector3.UP)
		for i in 24:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var path := "%s/%s_%02d_%s.png" % [out_dir, v.id, int(hour), weather_id]
		img.save_png(path)
		print("[screenshot] ", path)
	get_tree().quit(0)
