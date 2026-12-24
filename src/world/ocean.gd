class_name Ocean
extends Node3D
## Oceano: malha próxima com ondas que acompanha a câmera (encaixada na grade para não
## "nadar") + plano distante até o horizonte. A margem da baía, que não é uma curva simples como a da praia, vai para o
## sombreador numa textura de uma linha só: o x da margem para cada z.

const SIZE := 560.0                      # lado da malha próxima (m)
const SHORE_FROM := -760.0               # a textura da margem cobre de SHORE_FROM a SHORE_TO (z)
const SHORE_TO := 340.0
const SHORE_STEPS := 512
const SHORE_MID := 920.0                 # e guarda o x a partir daqui (a meia precisão não daria conta do valor inteiro)

var near: MeshInstance3D
var far: MeshInstance3D
var water_level := -1.0
var _step := 3.0
var _shore_min_z := 250.0
var _terrain: TerrainField


func setup(layout: CityLayout, quality: Dictionary) -> void:
	water_level = layout.water_level
	var t := layout.terrain
	var mat := Materials.get_material("water") as ShaderMaterial
	mat.set_shader_parameter("shore_base", t.shore_base)
	mat.set_shader_parameter("shore_curve", t.shore_curve)
	mat.set_shader_parameter("shore_half", t.shore_half)
	mat.set_shader_parameter("wave_scale", 1.0)
	_terrain = t
	_draw_bay(mat)
	var size := SIZE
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
	var at := Vector2(p.x, maxf(p.z, _shore_min_z + 220.0))
	var bay := _terrain.bay_x(p.z)
	if bay - p.x < _terrain.shore_z(p.x) - p.z:                # a água mais perto é a da baía
		at = Vector2(maxf(p.x, bay + 190.0), p.z)
	near.position = Vector3(snappedf(at.x, _step), water_level, snappedf(at.y, _step))


## A margem de verdade: onde o relevo (com os morros que entram na água) passa do nível do mar.
func _draw_bay(mat: ShaderMaterial) -> void:
	if _terrain.bay.is_empty():
		mat.set_shader_parameter("bay_rect", Vector3.ZERO)
		return
	var img := Image.create_empty(SHORE_STEPS, 1, false, Image.FORMAT_RH)
	for i in SHORE_STEPS:
		var z := lerpf(SHORE_FROM, SHORE_TO, (i + 0.5) / SHORE_STEPS)
		var x := _terrain.bay_x(z)
		if z > _terrain.quay.y:
			for k in 40:
				if _terrain.height(x + k * 2.0 + 2.0, z) < water_level:
					x += k * 2.0
					break
		img.set_pixel(i, 0, Color(x - SHORE_MID, 0, 0))
	mat.set_shader_parameter("bay_shore", ImageTexture.create_from_image(img))
	mat.set_shader_parameter("bay_rect", Vector3(SHORE_FROM, 1.0 / (SHORE_TO - SHORE_FROM), SHORE_MID))
