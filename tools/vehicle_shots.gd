extends Node
## Estúdio de veículos (validação visual): fotografa os modelos de vários lados, com o céu refletido na
## lataria, e monta uma prancha por modelo e por nível de detalhe.
## Uso: xvfb-run godot --path . res://tools/vehicle_shots.tscn -- <pasta> [modelo,modelo...|todos] [nível 0 a 3] [vistas]

const SIZE := Vector2i(960, 600)
## Vista: posição da câmera, alvo e abertura.
const VIEWS := {
	"frente34": [Vector3(3.9, 1.75, -4.6), Vector3(0.0, 0.72, -0.1), 36.0],
	"lado": [Vector3(8.4, 1.25, 0.0), Vector3(0.0, 0.8, 0.0), 32.0],
	"tras34": [Vector3(-3.9, 1.9, 4.7), Vector3(0.0, 0.75, 0.1), 36.0],
	"frente": [Vector3(0.0, 1.1, -7.4), Vector3(0.0, 0.8, 0.0), 24.0],
	"cima": [Vector3(3.2, 6.2, -2.4), Vector3(0.0, 0.5, 0.0), 40.0],
	"farol": [Vector3(1.75, 1.15, -3.5), Vector3(0.55, 0.74, -2.0), 34.0],
	"lanterna": [Vector3(1.9, 1.35, 3.7), Vector3(0.55, 0.85, 2.0), 36.0],
	"cabine": [Vector3(-2.3, 1.75, -1.0), Vector3(0.0, 0.95, 0.0), 42.0],
	"tras": [Vector3(0.0, 1.1, 7.4), Vector3(0.0, 0.8, 0.0), 24.0],
	# de perto nos veículos longos (medidas do ônibus, sem a escala das outras)
	"porta": [Vector3(4.4, 1.75, -6.6), Vector3(1.0, 1.4, -4.2), 44.0],
	"porta_meio": [Vector3(4.6, 1.7, 0.2), Vector3(0.6, 1.5, 0.7), 46.0],
	"janela": [Vector3(-3.4, 2.0, -0.6), Vector3(0.0, 1.75, -1.4), 50.0],
	"cara": [Vector3(1.6, 1.7, -9.6), Vector3(0.0, 1.55, -5.0), 40.0],
	"motorista": [Vector3(-2.6, 2.1, -6.4), Vector3(-0.6, 1.75, -4.4), 34.0],
}
const NEAR_VIEWS := ["porta", "porta_meio", "janela", "cara", "motorista"]

var vp: SubViewport
var cam: Camera3D
var holder: Node3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir := args[0] if args.size() > 0 else "user://veiculos"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var models: Dictionary = Util.load_json("res://data/vehicles/modelos.json")
	var ids: Array = models.keys().filter(func(id: String) -> bool: return not VehicleCatalog.is_moto(id))      # as motos: moto_shots
	if args.size() > 1 and args[1] != "todos":
		ids = Array(args[1].split(",", false))
	var level := int(args[2]) if args.size() > 2 else 0
	var views: Array = Array(args[3].split(",", false)) if args.size() > 3 else ["frente34", "lado", "tras34", "frente"]
	_studio()
	for id: String in ids:
		var t0 := Time.get_ticks_usec()
		var body := CarBody.build(models[id], level)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		_place(body, id)
		var tris := 0
		for d: Dictionary in [body.shell.solid, body.shell.glass]:
			for k: int in d:
				tris += (d[k] as MeshBuilder).indices.size() / 3
		print("[veículos] %s nível %d: %d triângulos, %.0f ms" % [id, level, tris, ms])
		var cols := mini(views.size(), 2)
		var sheet := Image.create_empty(SIZE.x * cols, SIZE.y * ceili(float(views.size()) / cols), false, Image.FORMAT_RGBA8)
		for i in views.size():
			var v: Array = VIEWS[views[i]]
			var far := 1.0 if views[i] in NEAR_VIEWS else maxf(body.form.length / 5.6, 1.0)
			cam.fov = v[2]
			cam.global_position = (v[0] as Vector3) * far
			cam.look_at((v[1] as Vector3) * far, Vector3.UP)
			for k in 3:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, SIZE), Vector2i((i % cols) * SIZE.x, (i / cols) * SIZE.y))
		var path := out_dir.path_join("%s_%d.png" % [id, level])
		sheet.save_png(path)
		print("[veículos] ", path)
		for c in holder.get_children():
			c.queue_free()
	get_tree().quit(0)


func _place(body: CarBody, id: String) -> void:
	var model := VehicleCatalog.model(id)
	var paint := VehicleCatalog.paint_material(id, Util.color(model.get("color", "#f2f2f0")), 5)
	paint.set_shader_parameter("lights", int(OS.get_environment("LUZES")) if OS.has_environment("LUZES") else 0)
	paint.set_shader_parameter("clock", OS.get_environment("RELOGIO").to_float() if OS.has_environment("RELOGIO") else 0.15)      # 0,15: um lado da sirene; 0,52: o outro
	paint.set_shader_parameter("leaves", OS.get_environment("PORTAS").to_float())
	var clear := VehicleCatalog.glass_material()
	for k: int in body.shell.solid:
		holder.add_child((body.shell.solid[k] as MeshBuilder).to_instance(paint, CarShell.PART_NAMES[k]))
	for k: int in body.shell.glass:
		holder.add_child((body.shell.glass[k] as MeshBuilder).to_instance(clear, "vidro_" + String(CarShell.PART_NAMES[k])))
	var f := body.form
	var hubs := body.hubs()
	var wheel := MeshBuilder.new()
	CarWheel.build(wheel, Transform3D.IDENTITY, f.wheel_r, f.wheel_w, String(model.get("rim", "liga")), clampi(body.detail - 1, 0, 2))
	for i in hubs.size():
		var mi := wheel.to_instance(paint, "roda")
		holder.add_child(mi)
		mi.position = hubs[i]
		if hubs[i].x < 0.0:
			mi.rotation.y = PI
	if body.detail == CarBody.Detail.HERO and model.has("cabin"):      # no carro dirigível o volante é uma peça à parte
		var ring := MeshBuilder.new()
		CarCabin.wheel_ring(ring, CarCabin.wheel_xf(body), float(model.cabin.get("wheel_r", 0.18)))
		holder.add_child(ring.to_instance(paint, "volante"))


func _studio() -> void:
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.size = SIZE
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.42, 0.72)
	sky_mat.sky_horizon_color = Color(0.72, 0.79, 0.86)
	sky_mat.ground_bottom_color = Color(0.16, 0.15, 0.14)
	sky_mat.ground_horizon_color = Color(0.48, 0.47, 0.45)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42, 152, 0)
	key.light_energy = 1.35
	key.shadow_enabled = true
	vp.add_child(key)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.3, 0.3, 0.31)
	fm.roughness = 0.9
	floor_mi.material_override = fm
	vp.add_child(floor_mi)
	holder = Node3D.new()
	vp.add_child(holder)
	cam = Camera3D.new()
	vp.add_child(cam)
	cam.make_current()
