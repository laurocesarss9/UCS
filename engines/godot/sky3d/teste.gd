extends "res://lab.gd"
## Sky3D: o sol no alto ao meio-dia, baixo no fim da tarde e abaixo do horizonte à noite.


func _run() -> void:
	var sky := Sky3D.new()
	add_child(sky)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(200, 200)
	add_child(ground)
	var box := MeshInstance3D.new()
	box.mesh = BoxMesh.new()
	box.mesh.size = Vector3(4, 8, 4)
	box.position.y = 4
	add_child(box)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 5, 22)
	add_child(cam)
	cam.make_current()
	for i in 5:
		await get_tree().process_frame
	sky.game_time_enabled = false
	var heights: Array[float] = []
	var days: Array[bool] = []
	for hour: float in [12.0, 17.0, 23.0]:
		sky.current_time = hour
		for i in 25:
			await get_tree().process_frame
		heights.append(-rad_to_deg(sky.sun.global_rotation.x))
		days.append(sky.is_day())
		await _photo("ceu_%02d" % int(hour))
	_check(heights[0] > heights[1] and heights[1] > 0.0 and heights[2] < 0.0, "altura do sol às 12, 17 e 23 h: %.0f°, %.0f° e %.0f°" % heights)
	_check(days == [true, true, false], "sabe quando é dia e quando é noite")
