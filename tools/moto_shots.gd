extends "res://tools/vehicle_shots.gd"
## Estúdio das motos (validação visual), uma foto por vista. Pelas variáveis LUZES (bits de Vehicle.Light; 128 = com quem
## dirige) e ESTERCO (rad), acende e vira o guidão.
## Uso: xvfb-run godot --path . res://tools/moto_shots.tscn -- <pasta> <modelo> <nível 0 a 3> <vista,vista...> [inclinação]

const MOTO_VIEWS := {
	"frente34": [Vector3(2.3, 1.35, -2.6), Vector3(0.0, 0.62, -0.05), 34.0],
	"lado": [Vector3(4.6, 0.95, 0.0), Vector3(0.0, 0.66, 0.05), 31.0],
	"esq": [Vector3(-4.6, 0.95, 0.0), Vector3(0.0, 0.66, 0.05), 31.0],
	"tras34": [Vector3(-2.1, 1.45, 2.7), Vector3(0.0, 0.66, 0.1), 34.0],
	"frente": [Vector3(0.0, 1.0, -4.4), Vector3(0.0, 0.7, 0.0), 24.0],
	"tras": [Vector3(0.0, 1.05, 4.4), Vector3(0.0, 0.7, 0.0), 24.0],
	"cima": [Vector3(1.0, 3.8, 0.7), Vector3(0.0, 0.5, 0.05), 34.0],
	"painel": [Vector3(0.12, 1.75, 0.35), Vector3(0.0, 1.05, -0.4), 46.0],
	"motor": [Vector3(1.6, 0.75, -0.5), Vector3(0.0, 0.5, 0.0), 34.0],
	"roda": [Vector3(1.3, 0.5, -1.5), Vector3(0.0, 0.34, -0.7), 32.0],
}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir := args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var id := args[1]
	var level := int(args[2])
	var views := args[3].split(",", false)
	_studio()
	var t0 := Time.get_ticks_usec()
	var body := MotoBody.build(VehicleCatalog.model(id), level)
	body.crew(body.shell.builder(CarShell.Part.BODY))
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var paint := VehicleCatalog.paint_material(id, Util.color(VehicleCatalog.model(id).get("color", "#f2f2f0")), 5)
	paint.set_shader_parameter("lights", int(OS.get_environment("LUZES")) if OS.has_environment("LUZES") else 0)
	paint.set_shader_parameter("clock", 0.1)
	paint.set_shader_parameter("steer", OS.get_environment("ESTERCO").to_float())
	var tris := 0
	if level > 0:
		var kit := VehicleCatalog.kit(id, level)
		var mi := MeshInstance3D.new()
		mi.mesh = kit.body
		mi.set_surface_override_material(0, paint)
		for k in (kit.body as ArrayMesh).get_surface_count():
			tris += (kit.body as ArrayMesh).surface_get_arrays(k)[Mesh.ARRAY_INDEX].size() / 3
		print("[motos] %s nível %d: %d triângulos" % [id, level, tris])
		holder.add_child(mi)
		body.shell.solid.clear()
		body.shell.glass.clear()
	for k: int in body.shell.solid:
		tris += (body.shell.solid[k] as MeshBuilder).indices.size() / 3
		print("  %s: %d" % [CarShell.PART_NAMES[k], (body.shell.solid[k] as MeshBuilder).indices.size() / 3])
		holder.add_child((body.shell.solid[k] as MeshBuilder).to_instance(paint, CarShell.PART_NAMES[k]))
	for k: int in body.shell.glass:
		holder.add_child((body.shell.glass[k] as MeshBuilder).to_instance(VehicleCatalog.glass_material(), "vidro"))
	var wheels := MeshBuilder.new()
	for hub: Vector3 in body.hubs():
		MotoWheel.build(wheels, hub, body.wheel_r, body.wheel_w, String(VehicleCatalog.model(id).rim), level)
	if level == 0:
		holder.add_child(wheels.to_instance(paint, "rodas"))
		tris += wheels.indices.size() / 3
	print("[motos] %s nível %d: %d triângulos (rodas %d), %.0f ms" % [id, level, tris, wheels.indices.size() / 3, ms])
	if args.size() > 4:
		holder.rotation.z = deg_to_rad(args[4].to_float())
	for v in views:
		var w: Array = MOTO_VIEWS[v]
		cam.fov = w[2]
		cam.global_position = w[0]
		cam.look_at(w[1], Vector3.UP)
		for k in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.save_png(out_dir.path_join("%s_%d_%s.png" % [id, level, v]))
	get_tree().quit(0)
