class_name ResourceModel
extends RefCounted
## Um recurso do jogo pronto para sair em glTF: peças com nome, cada uma com os triângulos separados por material. Quem
## constrói (VehicleSource, ScenerySource, PeopleSource) entrega as malhas do jogo; aqui elas viram nós, giradas para a
## frente que o glTF manda (+z; a do jogo é −z), mais o volume de colisão.
##
## Nomes: `<id>_<peça>_LOD<n>` para o que se vê e `<id>_col_<n>` para a colisão. É por eles que o conversor
## (tools/pipeline/converter.py) sabe o que é cada coisa.

const HULL_EPS := 0.0005                # folga para dizer que um ponto está na face do volume convexo (m)
const COLLISION := "colisao"

static var _collision_name := RegEx.create_from_string("^UCX_|_col(_malha)?_\\d+$|colonly$")


## Quem decide, triângulo a triângulo, o material e as coordenadas de textura.
class Sorter:
	var material := ""
	var uv: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var uv2: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]

	## Falso deixa o triângulo de fora.
	func sort(_arrays: Array, _tri: Vector3i) -> bool:
		return false


class Surface:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var colors := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	var seen: Dictionary = {}           # vértice de origem com as suas coordenadas → vértice daqui
	var faces: Dictionary = {}          # triângulos já postos, pelos três vértices de origem, em qualquer ordem


class Piece:
	var name: String
	var xf: Transform3D
	var surfaces: Dictionary = {}       # material → Surface

	func _init(piece_name: String, at: Transform3D) -> void:
		name = piece_name
		xf = at

	func surface(material: String) -> Surface:
		if not surfaces.has(material):
			surfaces[material] = Surface.new()
		return surfaces[material]

	func triangles() -> int:
		var n := 0
		for s: Surface in surfaces.values():
			n += s.indices.size() / 3
		return n


var id: String
var category: String
var pieces: Array[Piece] = []
var materials: Dictionary = {}          # nome → Material, os que este recurso usa além dos da família
var extra: Dictionary = {}              # o que mais vai para o manifesto (letreiros, cores, ossos)
var skeleton := false                   # gente: as malhas ficam presas ao esqueleto do jogo (PeopleSource)
var clip: Dictionary = {}               # movimento amostrado (PeopleSource)
var broken := 0                         # triângulos com posição inválida (NaN): defeito de quem construiu, a exportação falha


func _init(resource_id: String, resource_category: String) -> void:
	id = resource_id
	category = resource_category


func piece(name: String, at: Transform3D = Transform3D.IDENTITY) -> Piece:
	for p in pieces:
		if p.name == name:
			return p
	pieces.append(Piece.new(name, at))
	return pieces[-1]


## Acrescenta uma malha à peça, já no espaço dela. `xf` leva os vértices para lá.
func add(to: Piece, arrays: Array, sorter: Sorter, xf: Transform3D = Transform3D.IDENTITY) -> void:
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx := indices_of(arrays)
	var colors := PackedColorArray()
	if arrays[Mesh.ARRAY_COLOR] != null and sorter.has_method("color_at"):
		colors = arrays[Mesh.ARRAY_COLOR]
	var skinned: bool = arrays[Mesh.ARRAY_BONES] != null
	for s: Surface in to.surfaces.values():     # os números de vértice valem só dentro desta malha
		s.seen = {}
		s.faces = {}
	for t in range(0, idx.size(), 3):
		var tri := Vector3i(idx[t], idx[t + 1], idx[t + 2])
		var a := v[tri.x]
		var face := (v[tri.z] - a).cross(v[tri.y] - a)
		if not face.is_finite():
			broken += 1
			continue
		if face.length_squared() < 1e-14 or not sorter.sort(arrays, tri):
			continue
		var s := to.surface(sorter.material)
		# o verso de uma rede usa os mesmos vértices da frente, e o Blender jogaria um dos dois fora: aqui ele ganha os seus
		var trio := Vector3i(mini(mini(tri.x, tri.y), tri.z), maxi(maxi(tri.x, tri.y), tri.z), tri.x + tri.y + tri.z)
		var back := int(s.faces.has(trio))
		s.faces[trio] = true
		for k in 3:
			var i := tri[k]
			var key := Vector4i(i, hash(sorter.uv[k]), hash(sorter.uv2[k]), back)
			var at: int = s.seen.get(key, -1)
			if at < 0:
				at = s.verts.size()
				s.seen[key] = at
				var normal := n[i] if n[i].length_squared() > 0.25 else face
				if back == 1 and normal.dot(face) < 0.0:
					normal = -normal
				s.verts.append(turned(xf * v[i]))
				s.normals.append(turned((xf.basis * normal).normalized()))
				s.uvs.append(sorter.uv[k])
				s.uv2s.append(sorter.uv2[k])
				if not colors.is_empty():
					s.colors.append(sorter.call("color_at", colors[i]))
				if skinned:
					s.bones.append_array((arrays[Mesh.ARRAY_BONES] as PackedInt32Array).slice(i * 4, i * 4 + 4))
					s.weights.append_array((arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array).slice(i * 4, i * 4 + 4))
			s.indices.append(at)


static func indices_of(arrays: Array) -> PackedInt32Array:
	if arrays[Mesh.ARRAY_INDEX] != null:
		return arrays[Mesh.ARRAY_INDEX]
	return PackedInt32Array(range((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()))


# ------------------------------------------------------------------ colisão

## Volume convexo a partir dos pontos (poucos: o cálculo experimenta todos os planos).
func add_hull(points: PackedVector3Array) -> void:
	var s := _collision_piece()
	for tri in hull_triangles(points):
		_push_flat(s, points[tri.x], points[tri.y], points[tri.z])


## Formas de colisão do cenário, como o CellBatcher as descreve.
func add_shapes(shapes: Array) -> void:
	for d: Array in shapes:
		if d[0] in ["faces", "malha"]:
			var s := _collision_piece("_malha")
			var f := triangles_of(d)
			for t in range(0, f.size(), 3):
				_push_flat(s, f[t], f[t + 1], f[t + 2])
		else:
			add_hull(_corners(d))


## Os cantos de uma caixa ou de um cilindro (de dez lados).
static func _corners(d: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	if d[0] == "box":
		var half: Vector3 = d[1] * 0.5
		for k in 8:
			out.append(d[2] * Vector3(half.x if k & 1 else -half.x, half.y if k & 2 else -half.y, half.z if k & 4 else -half.z))
	else:
		for k in 10:
			for side: float in [-0.5, 0.5]:
				out.append(d[2] * Vector3(cos(TAU * k / 10.0) * d[1].x, side * d[1].y, sin(TAU * k / 10.0) * d[1].x))
	return out


## Uma forma de colisão em triângulos soltos. As faces avulsas saem com os dois lados: no Godot uma parede segura pela
## frente e por trás, e a física da Unity (PhysX) só enxerga o triângulo pela frente. "malha" é o que já passou por aqui.
static func triangles_of(d: Array) -> PackedVector3Array:
	if d[0] == "malha":
		return d[1]
	if d[0] == "faces":
		var f: PackedVector3Array = d[1]
		var both := f.duplicate()
		for t in range(0, f.size(), 3):
			both.append_array([f[t], f[t + 2], f[t + 1]])
		return both
	var points := _corners(d)
	var out := PackedVector3Array()
	for t in hull_triangles(points):
		out.append_array([points[t.x], points[t.y], points[t.z]])
	return out


## A peça é de colisão? Pelo fim do nome, nunca por "_col" no meio: `poste_colonial_LOD0` é um poste.
static func is_collision(name: String) -> bool:
	return _collision_name.search(name) != null


func _collision_piece(suffix: String = "") -> Surface:
	var n := pieces.filter(func(p: Piece) -> bool: return is_collision(p.name)).size()
	return piece("%s_col%s_%d" % [id, suffix, n]).surface(COLLISION)


static func _push_flat(s: Surface, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (c - a).cross(b - a)
	if normal.length_squared() < 1e-12:
		return
	for p: Vector3 in [a, b, c]:
		s.indices.append(s.verts.size())
		s.verts.append(turned(p))
		s.normals.append(turned(normal.normalized()))
		s.uvs.append(Vector2.ZERO)
		s.uv2s.append(Vector2.ZERO)


## Triângulos (na ordem de desenho do Godot) do menor volume convexo que contém os pontos.
static func hull_triangles(points: PackedVector3Array) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var done: Dictionary = {}
	for i in points.size():
		for j in range(i + 1, points.size()):
			for k in range(j + 1, points.size()):
				var normal := (points[j] - points[i]).cross(points[k] - points[i])
				if normal.length_squared() < 1e-10:
					continue
				normal = normal.normalized()
				var d := normal.dot(points[i])
				var face: Array[int] = []
				var above := false
				var below := false
				for m in points.size():
					var side := normal.dot(points[m]) - d
					if absf(side) <= HULL_EPS:
						face.append(m)
					elif side > 0.0:
						above = true
					else:
						below = true
				if (above and below) or not (above or below):
					continue
				if above:
					normal = -normal
					d = -d
				var key := Vector4i((normal * 500.0).round().x, (normal * 500.0).round().y, (normal * 500.0).round().z, roundi(d * 200.0))
				if done.has(key):
					continue
				done[key] = true
				_fan(points, _rim(points, face, normal), normal, out)
	return out


## Os pontos do contorno de uma face plana, em volta do centro dela.
static func _rim(points: PackedVector3Array, face: Array[int], normal: Vector3) -> Array[int]:
	var u := (Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).cross(normal).normalized()
	var w := normal.cross(u)
	var flat := PackedVector2Array()
	for m in face:
		flat.append(Vector2(points[m].dot(u), points[m].dot(w)))
	var rim := Geometry2D.convex_hull(flat)
	var out: Array[int] = []
	for i in rim.size() - 1:
		for m in face.size():
			if flat[m].is_equal_approx(rim[i]):
				out.append(face[m])
				break
	return out


static func _fan(points: PackedVector3Array, rim: Array[int], normal: Vector3, out: Array[Vector3i]) -> void:
	for i in range(1, rim.size() - 1):
		var tri := Vector3i(rim[0], rim[i], rim[i + 1])
		if (points[tri.z] - points[tri.x]).cross(points[tri.y] - points[tri.x]).dot(normal) < 0.0:
			tri = Vector3i(tri.x, tri.z, tri.y)
		out.append(tri)


# ------------------------------------------------------------------ saída

## Meia-volta em torno do eixo vertical: a frente do jogo (−z) vira a do glTF (+z).
static func turned(p: Vector3) -> Vector3:
	return Vector3(-p.x, p.y, -p.z)


static func turned_xf(xf: Transform3D) -> Transform3D:
	var b := xf.basis
	return Transform3D(Basis(Vector3(b.x.x, -b.x.y, b.x.z), Vector3(-b.y.x, b.y.y, -b.y.z), Vector3(b.z.x, -b.z.y, b.z.z)), turned(xf.origin))


## Os nós do recurso. `shared` são os materiais da família.
func scene(shared: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = id
	var holder: Node3D = root
	if skeleton:
		holder = PeopleSource.skeleton()
		root.add_child(holder)
		holder.owner = root
	for p in pieces:
		if p.surfaces.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.name = p.name
		mi.mesh = mesh_of(p, shared)
		mi.transform = turned_xf(p.xf)
		holder.add_child(mi)
		mi.owner = root
		if skeleton:
			mi.skeleton = NodePath("..")
			mi.skin = (holder as Skeleton3D).create_skin_from_rest_transforms()
	if not clip.is_empty():
		var player := AnimationPlayer.new()
		player.name = "Movimentos"
		root.add_child(player)
		player.owner = root
		var library := AnimationLibrary.new()
		library.add_animation(id, PeopleSource.animation(clip, String(holder.name)))
		player.add_animation_library("", library)
	return root


func mesh_of(p: Piece, shared: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.resource_name = p.name
	var names := p.surfaces.keys()
	names.sort()
	for name: String in names:
		var s: Surface = p.surfaces[name]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = s.verts
		arrays[Mesh.ARRAY_NORMAL] = s.normals
		arrays[Mesh.ARRAY_INDEX] = s.indices
		if name != COLLISION:
			arrays[Mesh.ARRAY_TEX_UV] = s.uvs
			arrays[Mesh.ARRAY_TEX_UV2] = s.uv2s
		if not s.colors.is_empty():
			arrays[Mesh.ARRAY_COLOR] = s.colors
		if not s.bones.is_empty():
			arrays[Mesh.ARRAY_BONES] = s.bones
			arrays[Mesh.ARRAY_WEIGHTS] = s.weights
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var last := mesh.get_surface_count() - 1
		mesh.surface_set_name(last, name)
		mesh.surface_set_material(last, materials.get(name, shared.get(name)))
	return mesh


## Ficha do que saiu, para o manifesto: peças, triângulos por nível de detalhe, medidas (já com a frente em +z).
func summary() -> Dictionary:
	var parts: Array[Dictionary] = []
	var lods: Dictionary = {}
	var box := AABB()
	var first := true
	var hulls := 0
	var concave := {}
	for p in pieces:
		if p.surfaces.is_empty():
			continue
		if p.surfaces.has(COLLISION):
			hulls += 1
			if "_col_malha_" in p.name:
				concave = _concave(p, concave)
			continue
		var level := p.name.get_slice("_LOD", 1) if "_LOD" in p.name else "0"
		lods[level] = int(lods.get(level, 0)) + p.triangles()
		var names := p.surfaces.keys()
		names.sort()
		var vertices := 0
		for s: Surface in p.surfaces.values():
			vertices += s.verts.size()
			if level == "0":
				for q in s.verts:
					var at := turned_xf(p.xf) * q
					box = AABB(at, Vector3.ZERO) if first else box.expand(at)
					first = false
		parts.append({"nome": p.name, "triangulos": p.triangles(), "vertices": vertices, "materiais": names})
	var out := {"id": id, "categoria": category, "pecas": parts, "triangulos": lods, "colisao": hulls,
		"min": _short(box.position), "max": _short(box.end)}
	if not concave.is_empty():
		out["malha_de_colisao"] = {"triangulos": concave.count, "min": _short(concave.box.position), "max": _short(concave.box.end)}
	out.merge(extra)
	return out


static func _concave(p: Piece, sum: Dictionary) -> Dictionary:
	var box: AABB = sum.get("box", AABB())
	var count: int = sum.get("count", 0)
	for s: Surface in p.surfaces.values():
		for q in s.verts:
			box = AABB(q, Vector3.ZERO) if count == 0 and box == AABB() else box.expand(q)
		count += s.indices.size() / 3
	return {"box": box, "count": count}


static func _short(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]
