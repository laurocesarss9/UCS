class_name ObjectiveMarker
extends MeshInstance3D
## Losango âmbar flutuante que indica um alvo de missão (NPC, evidência, porta).
## A malha é compartilhada entre todos os marcadores.

static var _mesh: ArrayMesh

var active := false:
	set(v):
		active = v
		visible = v
var base_height := 0.75
var _time := 0.0


func _init() -> void:
	name = "Marcador"
	if _mesh == null:
		_mesh = _build_mesh()
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	_time = randf() * 6.0


func _process(delta: float) -> void:
	if not active:
		return
	_time += delta
	rotation.y = _time * 1.6
	position.y = base_height + sin(_time * 2.4) * 0.06


static func _build_mesh() -> ArrayMesh:
	var mb := MeshBuilder.new()
	var c := Color(0.96, 0.72, 0.04, Materials.K_EMISSIVE)
	var top := Vector3(0, 0.13, 0)
	var bot := Vector3(0, -0.13, 0)
	var ring: Array[Vector3] = [Vector3(0.085, 0, 0), Vector3(0, 0, 0.085), Vector3(-0.085, 0, 0), Vector3(0, 0, -0.085)]
	for i in 4:
		var a := ring[i]
		var b := ring[(i + 1) % 4]
		mb.add_tri(top, a, b, (a + b + top).normalized(), c, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2(2.5, 2.5))
		mb.add_tri(bot, b, a, (a + b + bot).normalized(), c, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2(2.5, 2.5))
	return mb.commit(Materials.get_material("prop"))
