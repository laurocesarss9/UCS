class_name CellBatcher
extends RefCounted
## Agrupa a geometria por célula do mundo (128 m) e por material: poucas chamadas de desenho
## por região, com culling por célula. Também acumula a colisão estática e os letreiros.
##
## A colisão é guardada como descrição ([tipo, parâmetros, transformação]) e só vira forma física
## em `commit`/`make_shapes`, no thread principal: assim os construtores podem rodar numa thread
## de fundo (streaming de células, ver CellStreamer).

const CELL := 128.0
const TUNNEL_LAYER := 4                  # camada visual do que está dentro de um túnel (1 é a de tudo, 2 a dos rostos)

## Alcance de visibilidade (0 = sempre) e sombras por material. O alcance conta do meio da célula, que
## pode estar a 90 m do que ela tem de mais perto. "fixed": alcance que não muda com o perfil de
## qualidade. Um grupo "nome@id" usa a configuração de "nome" e vira uma malha própria (ex.:
## "interior@padaria_12": a mobília de cada loja some sozinha a 60 m). "indoor": tetos e mobília de
## interiores na camada base (material "interior", sem alcance). "layers": camada visual própria (o sol não acende a dos túneis).
const MATERIAL_CFG := {
	"facade": {"range": 0.0, "shadow": true},
	"ground": {"range": 0.0, "shadow": false},
	"prop": {"range": 300.0, "shadow": true},
	"prop_big": {"range": 0.0, "shadow": true, "material": "prop"},
	"foliage": {"range": 380.0, "shadow": true},
	"wires": {"range": 200.0, "shadow": false, "material": "prop", "fixed": true},
	"interior": {"range": 60.0, "shadow": false, "fixed": true},
	"indoor": {"range": 0.0, "shadow": false, "material": "interior"},
	"tunnel_ground": {"range": 0.0, "shadow": false, "layers": TUNNEL_LAYER},
	"tunnel_facade": {"range": 0.0, "shadow": false, "layers": TUNNEL_LAYER},
	"tunnel_prop": {"range": 0.0, "shadow": false, "layers": TUNNEL_LAYER},
}

## Modo célula única: toda a geometria vai para o mesmo grupo (montagem de uma célula de detalhe).
var single := false
## Letreiros emitidos pelos construtores (texto vira Label3D no thread principal).
var signs: Array[Dictionary] = []

var _cells: Dictionary = {}
var _shapes: Dictionary = {}
var _faces: Dictionary = {}


func key(p: Vector3) -> Vector2i:
	if single:
		return Vector2i.ZERO
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


static func cell_of(p: Vector3) -> Vector2i:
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
	_add_shape(center, ["box", size.max(Vector3(0.05, 0.05, 0.05)), Transform3D(basis, center)])


func cylinder_shape(base: Vector3, radius: float, height: float) -> void:
	_add_shape(base, ["cyl", Vector2(radius, height), Transform3D(Basis.IDENTITY, base + Vector3(0, height * 0.5, 0))])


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


func add_sign(s: Dictionary) -> void:
	signs.append(s)


func _add_shape(at: Vector3, desc: Array) -> void:
	var k := key(at)
	if not _shapes.has(k):
		_shapes[k] = []
	(_shapes[k] as Array).append(desc)


## Converte descrições de colisão em [Shape3D, Transform3D] (só no thread principal).
static func make_shapes(descs: Array) -> Array:
	var out: Array = []
	for d: Array in descs:
		match String(d[0]):
			"box":
				var s := BoxShape3D.new()
				s.size = d[1]
				out.append([s, d[2]])
			"cyl":
				var c := CylinderShape3D.new()
				var rh: Vector2 = d[1]
				c.radius = rh.x
				c.height = rh.y
				out.append([c, d[2]])
			"faces":
				var f := ConcavePolygonShape3D.new()
				f.backface_collision = true
				f.set_faces(d[1])
				out.append([f, Transform3D.IDENTITY])
	return out


static func cfg_for(mat: String) -> Dictionary:
	return MATERIAL_CFG.get(mat.get_slice("@", 0), {"range": 0.0, "shadow": true})


## Aplica a configuração de um material (sombra e alcance) a uma instância.
static func configure_instance(mi: MeshInstance3D, mat: String, range_scale: float) -> void:
	var cfg := cfg_for(mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cfg.get("shadow", true) \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = int(cfg.get("layers", 1))
	var r := float(cfg.get("range", 0.0)) * (1.0 if cfg.get("fixed", false) else range_scale)
	if r > 0.0:
		mi.visibility_range_end = r
		mi.visibility_range_end_margin = r * 0.1
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


static func material_for(mat: String) -> Material:
	var base := mat.get_slice("@", 0)
	return Materials.get_material(cfg_for(mat).get("material", base))


## Extrai tudo como dados puros (pode rodar fora do thread principal): arrays de malha por
## material, descrições de colisão e letreiros. Usado no modo célula única.
func extract() -> Dictionary:
	var meshes := {}
	var vcount := 0
	for k: Vector2i in _cells:
		var c: Dictionary = _cells[k]
		for mat: String in c:
			var b: MeshBuilder = c[mat]
			if b.is_empty():
				continue
			vcount += b.vertex_count()
			if not meshes.has(mat):
				meshes[mat] = []
			(meshes[mat] as Array).append(b.build_arrays())
	var shapes: Array = []
	for k: Vector2i in _shapes:
		shapes.append_array(_shapes[k])
	for k: Vector2i in _faces:
		shapes.append(["faces", _faces[k], Transform3D.IDENTITY])
	var out := {"meshes": meshes, "shapes": shapes, "signs": signs.duplicate(), "verts": vcount}
	_cells.clear()
	_shapes.clear()
	_faces.clear()
	signs.clear()
	return out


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
			var mi := b.to_instance(material_for(mat), mat)
			configure_instance(mi, mat, range_scale)
			cell_node.add_child(mi)
			count += 1
	for k: Vector2i in _shapes:
		colliders.add_body(make_shapes(_shapes[k]))
	for k: Vector2i in _faces:
		colliders.add_body(make_shapes([["faces", _faces[k], Transform3D.IDENTITY]]))
	_cells.clear()
	_shapes.clear()
	_faces.clear()
	return count
