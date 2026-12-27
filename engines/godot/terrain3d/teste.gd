extends "res://lab.gd"
## Terrain3D com o relevo de verdade do UCS: a altura tem de sair igual à do jogo, e dá para pisar nela.
## `get_surface_height` é a altura do chão naquele ponto; `get_height` é só a do vértice, e num morro erra mais de um metro.

const TOLERANCE := 0.05              # m: diferença que quem anda não sente


func _run() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://dados/relevo.json"))
	var side := int(data.lado)
	var heights := Image.create_from_data(side, side, false, Image.FORMAT_RF, FileAccess.get_file_as_bytes("res://dados/alturas.f32"))
	var terrain := Terrain3D.new()
	terrain.free_editor_textures = false          # só vale com os materiais gravados em arquivo
	add_child(terrain)
	var cam := Camera3D.new()
	cam.far = 4000.0
	add_child(cam)
	cam.position = Vector3(-250, 150, 420)
	cam.look_at(Vector3(150, 40, -150))
	cam.make_current()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	add_child(sun)
	var t0 := Time.get_ticks_msec()
	terrain.data.import_images([heights, null, null], Vector3(data.origem[0], 0, data.origem[1]), 0.0, 1.0)
	_note("relevo de %d × %d m importado em %d ms, em %d regiões" % [side - 1, side - 1, Time.get_ticks_msec() - t0, terrain.data.get_region_count()])

	var off: Array[float] = []
	for p: Array in data.pontos:
		off.append(absf(terrain.data.get_surface_height(Vector3(p[0], 0, p[1])) - float(p[2])))
	off.sort()
	var most := off[int(off.size() * 0.95)]
	_check(most <= TOLERANCE, "altura do jogo em %d pontos: 95%% a menos de %.1f cm, o pior a %.0f cm" % [off.size(), most * 100.0, off[-1] * 100.0])

	terrain.collision_mode = 3          # colisão completa, montada na hora
	for i in 12:
		await get_tree().physics_frame
	var hits := 0
	var worst := 0.0
	var tries := 0
	for i in range(0, data.pontos.size(), data.pontos.size() / 60):
		var x: float = data.pontos[i][0]
		var z: float = data.pontos[i][1]
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 400, z), Vector3(x, -100, z)))
		tries += 1
		if hit:
			hits += 1
			worst = maxf(worst, absf(hit.position.y - terrain.data.get_surface_height(Vector3(x, 0, z))))
	_check(hits == tries and worst < TOLERANCE, "chão firme em %d de %d lugares, a até %.1f cm do que se vê" % [hits, tries, worst * 100.0])
	await _photo("relevo")
