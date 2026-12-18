class_name CellBatcher
extends RefCounted
## Agrupa a geometria por célula do mundo (128 m) e por material: poucas chamadas de desenho
## por região, com culling por célula. Também acumula a colisão estática de cada célula.

const CELL := 128.0

## Alcance de visibilidade (0 = sempre) e sombras por material.
const MATERIAL_CFG := {
	"facade": {"range": 0.0, "shadow": true},
	"ground": {"range": 0.0, "shadow": false},
	"prop": {"range": 300.0, "shadow": true},
	"prop_big": {"range": 0.0, "shadow": true, "material": "prop"},
	"foliage": {"range": 380.0, "shadow": true},
	"light_pool": {"range": 150.0, "shadow": false},
	"wires": {"range": 160.0, "shadow": false, "material": "prop"},
}

var _cells: Dictionary = {}
var _shapes: Dictionary = {}
var _faces: Dictionary = {}


func key(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


## MeshBuilder da célula que contém `at` para o material pedido.
func mb(mat: String, at: Vector3) -> MeshBuilder:
	var k := key(at)
	if not _cells.has(k):
		_cells[k] = {}
	var c: Dictionary = _cells[k]
	if not c.has(mat):
		c[mat] = MeshBuilder.new()
	return c[mat]


func box_shape(center: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	var s := BoxShape3D.new()
	s.size = size.max(Vector3(0.05, 0.05, 0.05))
	_add_shape(center, s, Transform3D(basis, center))


func cylinder_shape(base: Vector3, radius: float, height: float) -> void:
	var s := CylinderShape3D.new()
	s.radius = radius
	s.height = height
	_add_shape(base, s, Transform3D(Basis.IDENTITY, base + Vector3(0, height * 0.5, 0)))


## Triângulos (na mesma ordem de desenho) para a malha de colisão côncava da célula.
func faces(at: Vector3, tris: PackedVector3Array) -> void:
	var k := key(at)
	if not _faces.has(k):
		_faces[k] = PackedVector3Array()
	var arr: PackedVector3Array = _faces[k]
	arr.append_array(tris)
	_faces[k] = arr


func quad_faces(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	faces(a, PackedVector3Array([a, b, c, a, c, d]))


func _add_shape(at: Vector3, shape: Shape3D, xf: Transform3D) -> void:
	var k := key(at)
	if not _shapes.has(k):
		_shapes[k] = []
	(_shapes[k] as Array).append([shape, xf])


## Cria os MeshInstance3D e corpos estáticos. Retorna o número de malhas criadas.
func commit(parent: Node3D, colliders: StaticColliders, range_scale: float = 1.0) -> int:
	var count := 0
	for k: Vector2i in _cells:
		var cell_node := Node3D.new()
		cell_node.name = "Cell_%d_%d" % [k.x, k.y]
		parent.add_child(cell_node)
		var c: Dictionary = _cells[k]
		for mat: String in c:
			var b: MeshBuilder = c[mat]
			if b.is_empty():
				continue
			var cfg: Dictionary = MATERIAL_CFG.get(mat, {"range": 0.0, "shadow": true})
			var material := Materials.get_material(cfg.get("material", mat))
			var mi := b.to_instance(material, mat, cfg.get("shadow", true))
			var r := float(cfg.get("range", 0.0)) * range_scale
			if r > 0.0:
				mi.visibility_range_end = r
				mi.visibility_range_end_margin = r * 0.1
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			cell_node.add_child(mi)
			count += 1
	for k: Vector2i in _shapes:
		colliders.add_body(_shapes[k])
	for k: Vector2i in _faces:
		var s := ConcavePolygonShape3D.new()
		s.backface_collision = true
		s.set_faces(_faces[k])
		colliders.add_body([[s, Transform3D.IDENTITY]])
	_cells.clear()
	_shapes.clear()
	_faces.clear()
	return count
