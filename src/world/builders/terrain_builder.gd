class_name TerrainBuilder
extends RefCounted
## Malha do terreno em blocos de 128 m (2 m de resolução na comunidade e nos cortes na rocha, 4 m no resto),
## com cores por vértice (areia, mata, chão de comunidade, rocha) e colisão côncava por bloco.
## Blocos totalmente planos viram um único quadrilátero; blocos submersos fundos são omitidos.
## Num corte na rocha (TerrainField.cuts) a malha sobe a prumo, e no paredão fica aberta a boca do túnel.
## As contas de cada bloco correm em várias threads (o relevo já está pronto e só é lido); malha e colisão nascem no
## thread principal, na ordem dos blocos.

const CHUNK := 128.0
const EXTENT := Rect2(-640, -640, 1664, 1152)
const SHORE_ROCK := 12.0                 # faixa de pedra junto à água da baía (m)
const SKIRT := 3.0                       # quanto desce a saia na divisa entre blocos de passos diferentes (m)


## Um bloco: o que se calcula dele fora do thread principal.
class Chunk:
	var rect: Rect2
	var step := 4.0
	var around: Array[float] = []        # o passo dos blocos vizinhos: norte, leste, sul, oeste
	var arrays := []                     # as da malha; vazio: mar aberto, sem bloco
	var faces := PackedVector3Array()    # as da colisão
	var count := 0                       # pontos do relevo; 0 num bloco plano
	var shades := false


static func build(layout: CityLayout, parent: Node3D, colliders: StaticColliders, detail: float = 1.0) -> Dictionary:
	var mat := Materials.get_material("terrain") as ShaderMaterial
	mat.set_shader_parameter("water_level", layout.water_level)
	var fine: Array[Rect2] = []
	if layout.favela != null and layout.favela.hill != null:
		fine.append(layout.favela.bbox.grow(24.0))
	var cuts := layout.terrain.cuts()
	for c in cuts:
		fine.append(c.rect)
	var coarse := 4.0 / maxf(detail, 0.25)
	var stats := {"chunks": 0, "flat": 0, "verts": 0}
	var chunks: Array[Chunk] = []
	var nx := int(EXTENT.size.x / CHUNK)
	var nz := int(EXTENT.size.y / CHUNK)
	for cz in nz:
		for cx in nx:
			var c := Chunk.new()
			c.rect = Rect2(EXTENT.position + Vector2(cx, cz) * CHUNK, Vector2(CHUNK, CHUNK))
			c.step = _step_of(c.rect, fine, coarse)
			for to: Vector2 in [Vector2(0, -CHUNK), Vector2(CHUNK, 0), Vector2(0, CHUNK), Vector2(-CHUNK, 0)]:
				c.around.append(_step_of(Rect2(c.rect.position + to, c.rect.size), fine, coarse))
			chunks.append(c)
	Util.in_parallel(chunks.size(), func(i: int) -> void: _sculpt(layout, chunks[i], cuts), "relevo")
	for c in chunks:
		if not c.arrays.is_empty():
			_place(c, parent, colliders, mat, stats)
	return stats


static func _step_of(r: Rect2, fine: Array[Rect2], coarse: float) -> float:
	return minf(TerrainField.FINE_STEP, coarse) if fine.any(func(f: Rect2) -> bool: return f.intersects(r)) else coarse


## Na divisa com um bloco de passo maior, os pontos ficam nas retas que ele desenha: sem isso, abre uma fresta.
static func _match_neighbours(t: TerrainField, r: Rect2, hs: PackedFloat32Array, w: int, n: int, step: float, around: Array[float]) -> void:
	for side in 4:
		var wide := around[side]
		if wide < step + 0.01:
			continue
		var from := Vector2(r.position.x if side != 1 else r.end.x, r.position.y if side != 2 else r.end.y)
		var way := Vector2(1, 0) if side % 2 == 0 else Vector2(0, 1)
		var line := PackedFloat32Array()
		for k in int(round(CHUNK / wide)) + 1:
			var p := from + way * k * wide
			line.append(t.height(p.x, p.y))
		for k in n + 1:
			var at := k * step / wide
			var i := mini(int(at), line.size() - 2)
			hs[_edge(w, n, side, k)] = lerpf(line[i], line[i + 1], at - i)


static func _edge(w: int, n: int, side: int, k: int) -> int:
	match side:
		0:
			return w + k + 1
		1:
			return (k + 1) * w + n + 1
		2:
			return (n + 1) * w + k + 1
	return (k + 1) * w + 1


## A geometria de um bloco. Corre fora do thread principal: só lê o layout e só escreve no bloco.
static func _sculpt(layout: CityLayout, chunk: Chunk, cuts: Array[Dictionary]) -> void:
	var t := layout.terrain
	var r := chunk.rect
	var step := chunk.step
	var around := chunk.around
	var n := int(round(r.size.x / step))
	var w := n + 3  # borda de 1 amostra para as normais
	var hs := PackedFloat32Array()
	hs.resize(w * w)
	var hmin := INF
	var hmax := -INF
	for j in w:
		for i in w:
			var x := r.position.x + (i - 1) * step
			var z := r.position.y + (j - 1) * step
			var h := t.height(x, z)
			hs[j * w + i] = h
			if i >= 1 and i <= n + 1 and j >= 1 and j <= n + 1:
				hmin = minf(hmin, h)
				hmax = maxf(hmax, h)
	if hmax < layout.water_level - 3.0:
		return  # mar aberto: coberto pela água opaca
	_match_neighbours(t, r, hs, w, n, step, around)
	if hmax - hmin < 0.002:
		# Bloco plano (cidade): um único quadrilátero
		var y := hmin
		var c := _vertex_color(layout, r.get_center().x, r.get_center().y, y, Vector3.UP)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		var p0 := Vector3(r.position.x, y, r.position.y)
		var p1 := Vector3(r.end.x, y, r.position.y)
		var p2 := Vector3(r.position.x, y, r.end.y)
		var p3 := Vector3(r.end.x, y, r.end.y)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([p0, p1, p2, p3])
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
		arrays[Mesh.ARRAY_COLOR] = PackedColorArray([c, c, c, c])
		arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(p0.x, p0.z), Vector2(p1.x, p1.z), Vector2(p2.x, p2.z), Vector2(p3.x, p3.z)])
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 1, 3, 2])
		chunk.arrays = arrays
		chunk.faces = PackedVector3Array([p0, p1, p2, p1, p3, p2])
	else:
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var colors := PackedColorArray()
		var uvs := PackedVector2Array()
		var count := (n + 1) * (n + 1)
		verts.resize(count)
		normals.resize(count)
		colors.resize(count)
		uvs.resize(count)
		var idx := 0
		for j in range(1, n + 2):
			for i in range(1, n + 2):
				var x := r.position.x + (i - 1) * step
				var z := r.position.y + (j - 1) * step
				var h := hs[j * w + i]
				var nrm := Vector3(hs[j * w + i - 1] - hs[j * w + i + 1], 2.0 * step,
					hs[(j - 1) * w + i] - hs[(j + 1) * w + i]).normalized()
				verts[idx] = Vector3(x, h, z)
				normals[idx] = nrm
				colors[idx] = _vertex_color(layout, x, z, h, nrm)
				uvs[idx] = Vector2(x, z)
				idx += 1
		var indices := PackedInt32Array()
		indices.resize(n * n * 6)
		var k := 0
		for j in n:
			for i in n:
				var a := j * (n + 1) + i
				var b := a + 1
				var c := a + (n + 1)
				var d := c + 1
				indices[k] = a
				indices[k + 1] = b
				indices[k + 2] = c
				indices[k + 3] = b
				indices[k + 4] = d
				indices[k + 5] = c
				k += 6
		for c in cuts:
			_open_cut(layout, c, r, step, n, verts, normals, colors, uvs, indices)
		for side in 4:
			if absf(around[side] - step) > 0.01:
				_skirt(side, n, verts, normals, colors, uvs, indices)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = indices
		var faces := PackedVector3Array()
		faces.resize(indices.size())
		for q in indices.size():
			faces[q] = verts[indices[q]]
		chunk.arrays = arrays
		chunk.faces = faces
		chunk.count = count
		chunk.shades = hmax - hmin > 3.0


static func _place(c: Chunk, parent: Node3D, colliders: StaticColliders, mat: Material, stats: Dictionary) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Terrain_%d_%d" % [int(c.rect.position.x), int(c.rect.position.y)]
	mi.material_override = mat
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, c.arrays)
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if c.shades else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(c.faces)
	colliders.add_body([[shape, Transform3D.IDENTITY]])
	stats.chunks += 1
	stats.verts += c.count
	if c.count == 0:
		stats.flat += 1


## O paredão de um corte: a fileira de quadrados atrás dele passa a começar na altura do morro, e o desnível é fechado com
## uma face a prumo, com a boca do túnel aberta nela. As medidas do corte caem na grade (múltiplos do passo).
static func _open_cut(layout: CityLayout, c: Dictionary, r: Rect2, step: float, n: int, verts: PackedVector3Array,
		normals: PackedVector3Array, colors: PackedColorArray, uvs: PackedVector2Array, indices: PackedInt32Array) -> void:
	var t := layout.terrain
	var z: float = c.z
	var face: int = c.face
	var row := int(round((z - r.position.y) / step)) - (1 if face < 0 else 0)      # a fileira do lado do morro
	if row < 0 or row >= n:
		return
	var span: Rect2 = c.rect
	var i0 := maxi(0, int(round((span.position.x - r.position.x) / step)))
	var i1 := mini(n, int(round((span.end.x - r.position.x) / step)))
	if i1 <= i0:
		return
	var up := {}                                 # coluna → vértice novo, na altura do morro
	for i in range(i0, i1 + 1):
		var x := r.position.x + i * step
		var h := t.height_no_carve(x, z, c.pad)
		up[i] = verts.size()
		verts.append(Vector3(x, h, z))
		normals.append(Vector3(t.height_no_carve(x - step, z, c.pad) - t.height_no_carve(x + step, z, c.pad), 2.0 * step,
			t.height_no_carve(x, z - step, c.pad) - t.height_no_carve(x, z + step, c.pad)).normalized())
		colors.append(Color(0, 0, 0, 1))
		uvs.append(Vector2(x, z))
	for i in range(i0, i1):
		var q := (row * n + i) * 6
		var line := (row + (1 if face < 0 else 0)) * (n + 1)          # a linha de vértices do paredão
		for k in range(q, q + 6):
			if indices[k] == line + i:
				indices[k] = up[i]
			elif indices[k] == line + i + 1:
				indices[k] = up[i + 1]
	var out := Vector3(0, 0, -face)              # para onde o paredão olha: o lado do corte
	var mouth: Array = c.mouth
	for i in range(i0, i1):
		var top0 := verts[up[i]]
		var top1 := verts[up[i + 1]]
		var low0 := t.height(top0.x, z)
		var low1 := t.height(top1.x, z)
		if not mouth.is_empty() and top0.x > float(mouth[0]) - 0.1 and top1.x < float(mouth[1]) + 0.1:
			low0 = float(mouth[2])
			low1 = low0
		var base := verts.size()
		for p: Vector3 in [Vector3(top0.x, minf(low0, top0.y), z), Vector3(top1.x, minf(low1, top1.y), z), top1, top0]:
			verts.append(p)
			normals.append(out)
			colors.append(Color(0, 0, 0, 1))
			uvs.append(Vector2(p.x, p.y))
		var turn := [0, 1, 2, 0, 2, 3] if out.z < 0.0 else [0, 2, 1, 0, 3, 2]
		for k: int in turn:
			indices.append(base + k)


## Os pontos de um passo caem entre os do outro, e no morro íngreme sobra uma fresta de um a outro: a borda ganha uma saia,
## que fica por baixo do vizinho e fecha o vão.
static func _skirt(side: int, n: int, verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		uvs: PackedVector2Array, indices: PackedInt32Array) -> void:
	var out: Vector3 = [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT][side]
	var row := n + 1
	var base := verts.size()
	for k in row:
		var v: int = [k, k * row + n, n * row + k, k * row][side]
		for drop: float in [0.0, SKIRT]:
			verts.append(verts[v] - Vector3(0, drop, 0))
			normals.append(normals[v])
			colors.append(colors[v])
			uvs.append(uvs[v])
	for k in n:
		var a := base + k * 2
		if (verts[a + 2] - verts[a]).cross(verts[a + 3] - verts[a]).dot(out) > 0.0:
			indices.append_array(PackedInt32Array([a, a + 3, a + 2, a, a + 1, a + 3]))
		else:
			indices.append_array(PackedInt32Array([a, a + 2, a + 3, a, a + 3, a + 1]))


## r = areia · g = mata · b = chão de comunidade · a = rocha forçada
static func _vertex_color(layout: CityLayout, x: float, z: float, h: float, n: Vector3) -> Color:
	var t := layout.terrain
	var sand := 0.0
	if z > t.sand_z - 2.0:
		sand = clampf((z - t.sand_z + 2.0) / 4.0, 0.0, 1.0) * (1.0 - clampf((h - 0.3) / 2.0, 0.0, 1.0))
	var rock := t.rock_amount(x, z)
	if x > t.bay_x(z) - SHORE_ROCK:
		rock = maxf(rock, smoothstep(4.0, 1.5, h))
	var veg := 0.0
	var fav := 0.0
	if h > 0.15:
		if layout.favela != null and layout.favela.hill != null and layout.favela.in_zone(x, z):
			fav = 1.0
		else:
			veg = clampf((h - 0.15) / 1.2, 0.0, 1.0) * (1.0 - sand)
	return Color(sand, veg, fav, rock)
