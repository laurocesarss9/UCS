class_name SkidMarks
extends MultiMeshInstance3D
## Marcas de pneu no asfalto: faixas finas num MultiMesh único, reaproveitado em anel (a mais velha some).

const COUNT := 420
const LIFT := 0.012

var _next := 0


## O nó de marcas do mundo onde o carro está (criado na primeira derrapagem).
static func of(car: Node3D) -> SkidMarks:
	var root := car.get_tree().get_first_node_in_group("marcas_de_pneu") as SkidMarks
	if root == null:
		root = SkidMarks.new()
		root.name = "MarcasDePneu"
		root.add_to_group("marcas_de_pneu")
		car.get_parent().add_child(root)
	return root


func _init() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var quad := PlaneMesh.new()
	quad.size = Vector2(1, 1)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.85
	quad.material = m
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = quad
	multimesh.instance_count = COUNT
	for i in COUNT:
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	custom_aabb = AABB(Vector3(-4000, -100, -4000), Vector3(8000, 400, 8000))


func add(from: Vector3, to: Vector3, up: Vector3, width: float, strength: float) -> void:
	var dir := to - from
	var len := dir.length()
	if len < 0.01:
		return
	var z := dir / len
	var x := up.cross(z).normalized()
	var xf := Transform3D(Basis(x * width, up, z * (len + 0.03)), (from + to) * 0.5 + up * LIFT)
	multimesh.set_instance_transform(_next, xf)
	multimesh.set_instance_color(_next, Color(0.02, 0.02, 0.02, 0.25 + 0.4 * strength))
	_next = (_next + 1) % COUNT
