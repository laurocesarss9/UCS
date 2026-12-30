extends Node
## Capturas das lojas com interior (validação visual): uma de cada tipo, por fora, da porta e do fundo,
## nas horas pedidas; e a delegacia. Uso: xvfb-run godot --path . res://tools/shop_shots.tscn -- <pasta> [horas separadas por
## vírgula] [só estes: tipos de loja ou delegacia, separados por vírgula]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "user://shops"
	var hours: PackedStringArray = (args[1] if args.size() > 1 else "11,22").split(",")
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_window().size = Vector2i(1280, 720)
	var w := World.new()
	add_child(w)
	await w.build_async()
	var cam := Camera3D.new()
	cam.far = 4000.0
	cam.fov = 72.0
	add_child(cam)
	cam.make_current()
	w.time_of_day.paused = true
	w.weather.set_weather("limpo", 0.0)
	var picked := {}
	var only: PackedStringArray = args[2].split(",") if args.size() > 2 else PackedStringArray()
	for shop: Dictionary in w.layout.shops:
		var seen: Dictionary = picked.get(shop.kind, {})
		if (only.is_empty() or shop.kind in only) and (seen.is_empty() or float(seen.hw) < 4.0 and float(shop.hw) >= 4.0):
			picked[shop.kind] = shop
	for hs in hours:
		var h := float(hs)
		w.time_of_day.set_hour(h)
		for d: RollupDoor in w.shops.doors:
			d.set_open(ShopLayout.is_open(d.shop, h), true)
		for kind: String in picked:
			var shop: Dictionary = picked[kind]
			var fr := ShopLayout.frame(shop)
			var views := {
				"fora": [fr * Vector3(1.5, 1.7, -8.0), fr * Vector3(0.0, 1.8, 2.0)],
				"dentro": [fr * Vector3(-0.6, 1.65, 0.5), fr * Vector3(0.4, 1.1, float(shop.depth))],
				"fundo": [fr * Vector3(float(shop.hw) - 0.5, 1.9, float(shop.depth) - 0.7), fr * Vector3(-1.2, 0.8, 1.6)],
			}
			for vid: String in views:
				var v: Array = views[vid]
				cam.global_position = v[0]
				cam.look_at(v[1], Vector3.UP)
				for i in 20:
					await get_tree().process_frame
				var path := "%s/%s_%s_%02d.png" % [out_dir, kind, vid, int(h)]
				get_viewport().get_texture().get_image().save_png(path)
				print("[lojas] %s (%s, %s, aberta=%s)" % [path, shop.title, ShopLayout.hours_text(shop), ShopLayout.is_open(shop, h)])
		if only.is_empty() or "delegacia" in only:
			await _station(w, cam, "%s/delegacia_%%s_%02d.png" % [out_dir, int(h)])
		if not only.is_empty():
			continue
		# Interiores da missão (loja Conecta Cell, casa do Diego): vistos de dentro, da porta
		for it: Array in _mission_rooms(w.layout):
			var dp: Vector2 = it[1]
			var inward: Vector2 = it[2]
			var fy: float = it[3]
			cam.global_position = Vector3(dp.x + inward.x * 0.6, fy + 1.6, dp.y + inward.y * 0.6)
			cam.look_at(Vector3(dp.x + inward.x * 6.0, fy + 1.0, dp.y + inward.y * 6.0), Vector3.UP)
			for i in 20:
				await get_tree().process_frame
			var path := "%s/missao_%s_%02d.png" % [out_dir, it[0], int(h)]
			get_viewport().get_texture().get_image().save_png(path)
			print("[lojas] " + path)
	get_tree().quit(0)


## A delegacia: do outro lado da avenida, da porta, de trás do balcão, do corredor e da fila de cadeiras.
func _station(w: World, cam: Camera3D, path: String) -> void:
	var a := w.layout.anchors
	var door: Vector3 = (a["delegacia:entrada"] as Transform3D).origin
	var clerk: Vector3 = (a["delegacia:balcao"] as Transform3D).origin
	var gate: Vector3 = (a["delegacia:custodia"] as Transform3D).origin
	var room: AABB = a["delegacia:room"]
	for v: Array in [["rua", door + Vector3(9.0, 2.6, 17.0), door + Vector3(1.0, 3.6, -2.0)], ["porta", door + Vector3(0.4, 1.6, 1.0), clerk + Vector3(0, 1.1, 0)],
			["balcao", clerk + Vector3(1.6, 1.75, -1.4), door + Vector3(0.0, 1.0, 0.6)], ["corredor", door + Vector3(-3.4, 1.65, -1.2), gate + Vector3(0.0, 1.1, 0.0)],
			["custodia", gate + Vector3(0.2, 1.65, 1.6), gate + Vector3(0.0, 1.2, -4.0)], ["espera", room.end + Vector3(-0.7, -1.7, -6.4), room.position + Vector3(4.0, 0.9, 8.6)]]:
		cam.global_position = v[1]
		cam.look_at(v[2], Vector3.UP)
		for i in 20:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(path % v[0])
		print("[lojas] " + path % v[0])


## [id, porta (Vector2), direção para dentro, piso] dos interiores de missão.
func _mission_rooms(layout: CityLayout) -> Array:
	const INWARD := {"south": Vector2(0, -1), "north": Vector2(0, 1), "east": Vector2(-1, 0), "west": Vector2(1, 0)}
	var out: Array = []
	for lot: Dictionary in layout.lots:
		if String(lot.get("interior", "")) != "" and lot.has("door"):
			out.append([lot.special_id, Util.vec2(lot.door.pos), INWARD[lot.door.get("side", "south")], float(lot.ground_y)])
	for hs: Dictionary in layout.favela.houses:
		if String(hs.get("interior", "")) != "" and hs.has("door"):
			out.append([hs.special_id, Util.vec2(hs.door.pos), INWARD[hs.door.get("side", "south")], float(hs.ground_y)])
	return out
