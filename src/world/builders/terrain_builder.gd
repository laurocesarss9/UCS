class_name TerrainBuilder
extends RefCounted
## Malha do terreno em blocos de 128 m (2 m de resolução na comunidade, 4 m no resto),
## com cores por vértice (areia, mata, chão de comunidade, rocha) e colisão côncava por bloco.
## Blocos totalmente planos viram um único quadrilátero; blocos submersos fundos são omitidos.

const CHUNK := 128.0
const EXTENT := Rect2(-640, -640, 1536, 1152)


static func build(layout: CityLayout, parent: Node3D, colliders: StaticColliders, detail: float = 1.0) -> Dictionary:
	var mat := Materials.get_material("terrain") as ShaderMaterial
	mat.set_shader_parameter("water_level", layout.water_level)
	var fine := Rect2()
	if layout.favela != null and layout.favela.hill != null:
		fine = layout.favela.bbox.grow(24.0)
	var stats := {"chunks": 0, "flat": 0, "verts": 0}
	var nx := int(EXTENT.size.x / CHUNK)
	var nz := int(EXTENT.size.y / CHUNK)
	for cz in nz:
		for cx in nx:
			var r := Rect2(EXTENT.position + Vector2(cx, cz) * CHUNK, Vector2(CHUNK, CHUNK))
			var step := TerrainField.FINE_STEP if r.intersects(fine) else 4.0 / maxf(detail, 0.25)
			_build_chunk(layout, r, step, parent, colliders, mat, stats)
	return stats


static func _build_chunk(layout: CityLayout, r: Rect2, step: float, parent: Node3D,
		colliders: StaticColliders, mat: Material, stats: Dictionary) -> void:
	var t := layout.terrain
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
	var mi := MeshInstance3D.new()
	mi.name = "Terrain_%d_%d" % [int(r.position.x), int(r.position.y)]
	mi.material_override = mat
	var faces := PackedVector3Array()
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
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mi.mesh = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		faces = PackedVector3Array([p0, p1, p2, p1, p3, p2])
		stats.flat += 1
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
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = indices
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mi.mesh = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if hmax - hmin > 3.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		faces.resize(indices.size())
		for q in indices.size():
			faces[q] = verts[indices[q]]
		stats.verts += count
	parent.add_child(mi)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	colliders.add_body([[shape, Transform3D.IDENTITY]])
	stats.chunks += 1


## r = areia · g = mata · b = chão de comunidade · a = rocha forçada
static func _vertex_color(layout: CityLayout, x: float, z: float, h: float, n: Vector3) -> Color:
	var t := layout.terrain
	var sand := 0.0
	if z > t.sand_z - 2.0:
		sand = clampf((z - t.sand_z + 2.0) / 4.0, 0.0, 1.0) * (1.0 - clampf((h - 0.3) / 2.0, 0.0, 1.0))
	var rock := t.rock_amount(x, z)
	var veg := 0.0
	var fav := 0.0
	if h > 0.15:
		if layout.favela != null and layout.favela.hill != null and layout.favela.in_zone(x, z):
			fav = 1.0
		else:
			veg = clampf((h - 0.15) / 1.2, 0.0, 1.0) * (1.0 - sand)
	return Color(sand, veg, fav, rock)
