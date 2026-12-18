class_name Ocean
extends Node3D
## Oceano: malha próxima com ondas que acompanha a câmera (encaixada na grade para não
## "nadar") + plano distante até o horizonte.

var near: MeshInstance3D
var far: MeshInstance3D
var water_level := -1.0
var _step := 3.0
var _shore_min_z := 250.0


func setup(layout: CityLayout, quality: Dictionary) -> void:
	water_level = layout.water_level
	var t := layout.terrain
	var mat := Materials.get_material("water") as ShaderMaterial
	mat.set_shader_parameter("shore_base", t.shore_base)
	mat.set_shader_parameter("shore_curve", t.shore_curve)
	mat.set_shader_parameter("shore_half", t.shore_half)
	mat.set_shader_parameter("wave_scale", 1.0)
	var size := 560.0
	var low: bool = quality.get("render_scale", 1.0) < 0.8
	_step = 6.0 if low else 3.0
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	pm.subdivide_width = int(size / _step) - 1
	pm.subdivide_depth = int(size / _step) - 1
	near = MeshInstance3D.new()
	near.name = "OceanNear"
	near.mesh = pm
	near.material_override = mat
	near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	near.extra_cull_margin = 4.0
	add_child(near)
	var fm := PlaneMesh.new()
	fm.size = Vector2(16000, 16000)
	var far_mat := mat.duplicate() as ShaderMaterial
	far_mat.set_shader_parameter("wave_scale", 0.0)
	far = MeshInstance3D.new()
	far.name = "OceanFar"
	far.mesh = fm
	far.material_override = far_mat
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far.position = Vector3(0, water_level - 0.08, 4000)
	add_child(far)
	_shore_min_z = t.shore_base - 40.0
	near.position = Vector3(0, water_level, _shore_min_z + size * 0.5 - 60.0)


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	var cz := maxf(p.z, _shore_min_z + 220.0)
	near.position = Vector3(snappedf(p.x, _step), water_level, snappedf(cz, _step))
