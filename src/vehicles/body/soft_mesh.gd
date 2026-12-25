class_name SoftMesh
extends RefCounted
## Superfícies lisas para peças que não são caixa nem torno: roliças de seção variável (tanque, banco, rabeta), canos
## curvos (guidão, escapamento) e chapas finas (para-lama, carenagem). Escreve num MeshBuilder; roda em qualquer thread.


## Peça roliça ao longo de Z. Cada seção é [z, y, meia-largura, meia-altura, n, boca]: n = 2 é elipse, mais que isso é mais
## quadrada; `boca` > 0 alarga em cima e estreita embaixo. Uma ponta de medida zero fecha a peça.
static func loft(mb: MeshBuilder, xf: Transform3D, rings: Array, seg: int, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
	var rows: Array[PackedVector3Array] = []
	var mids := PackedVector3Array()
	for r: Array in rings:
		var n := 2.0 / float(r[4] if r.size() > 4 else 2.4)
		var wide := float(r[5]) if r.size() > 5 else 0.0
		var line := PackedVector3Array()
		var c := Vector3(0.0, r[1], r[0])
		for i in seg:
			var a := TAU * i / seg
			var x := signf(cos(a)) * pow(absf(cos(a)), n)
			var y := signf(sin(a)) * pow(absf(sin(a)), n)
			line.append(c + Vector3(x * float(r[2]) * (1.0 + wide * y), y * float(r[3]), 0.0))
		rows.append(line)
		mids.append(c)
	var norms: Array[PackedVector3Array] = []
	for i in rows.size():
		var line := PackedVector3Array()
		var before := rows[maxi(i - 1, 0)]
		var after := rows[mini(i + 1, rows.size() - 1)]
		var way := mids[mini(i + 1, rows.size() - 1)] - mids[maxi(i - 1, 0)]
		for j in seg:
			var around := rows[i][(j + 1) % seg] - rows[i][(j + seg - 1) % seg]
			var out := rows[i][j] - mids[i]
			var nor := (after[j] - before[j]).cross(around)
			if around.length_squared() < 1e-10:          # ponta fechada: olha para fora da peça
				nor = -way if i == 0 else way
			elif nor.dot(out) < 0.0:
				nor = -nor
			line.append(nor.normalized())
		norms.append(line)
	_grid(mb, xf, rows, norms, true, col, uv2)


## Cano liso por `pts`. `radii`: um raio por ponto (ou um só).
static func pipe(mb: MeshBuilder, xf: Transform3D, pts: PackedVector3Array, radii: PackedFloat32Array, seg: int, col: Color, uv2: Vector2 = Vector2.ZERO,
		ends: bool = true) -> void:
	var rows: Array[PackedVector3Array] = []
	var norms: Array[PackedVector3Array] = []
	var u := Vector3.ZERO
	for i in pts.size():
		var dir := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		if i == 0:
			u = dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
		else:
			u = (u - dir * u.dot(dir)).normalized()
		var v := dir.cross(u)
		var r := radii[mini(i, radii.size() - 1)]
		var line := PackedVector3Array()
		var nor := PackedVector3Array()
		for j in seg:
			var a := TAU * j / seg
			var d := u * cos(a) + v * sin(a)
			line.append(pts[i] + d * r)
			nor.append(d)
		rows.append(line)
		norms.append(nor)
	_grid(mb, xf, rows, norms, true, col, uv2)
	if not ends:
		return
	for i: int in [0, pts.size() - 1]:
		var n := (pts[0] - pts[1] if i == 0 else pts[i] - pts[i - 1]).normalized()
		var fan := PackedVector3Array()
		var flat := PackedVector3Array()
		var tip := PackedVector3Array()
		for j in seg:
			fan.append(pts[i])
			tip.append(rows[i][j])
			flat.append(n)
		_grid(mb, xf, [fan, tip], [flat, flat], true, col, uv2)


## Peça torneada em volta do eixo Y de `xf`, lisa também ao longo do perfil (pares raio, altura). O perfil anda deixando a
## peça à direita dele.
static func turn(mb: MeshBuilder, xf: Transform3D, profile: Array, seg: int, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
	var rows: Array[PackedVector3Array] = []
	var norms: Array[PackedVector3Array] = []
	for i in profile.size():
		var t: Vector2 = (profile[mini(i + 1, profile.size() - 1)] as Vector2) - (profile[maxi(i - 1, 0)] as Vector2)
		var slope := Vector2(t.y, -t.x).normalized()
		var p: Vector2 = profile[i]
		var line := PackedVector3Array()
		var nor := PackedVector3Array()
		for j in seg:
			var a := TAU * j / seg
			var d := Vector3(cos(a), 0.0, sin(a))
			line.append(d * p.x + Vector3.UP * p.y)
			nor.append(d * slope.x + Vector3.UP * slope.y)
		rows.append(line)
		norms.append(nor)
	_grid(mb, xf, rows, norms, true, col, uv2)


## Chapa fina de duas faces: `rows` são linhas de pontos; `out` diz para que lado olha a face de fora.
static func sheet(mb: MeshBuilder, xf: Transform3D, rows: Array[PackedVector3Array], out: Vector3, thick: float, col: Color, inside: Color,
		uv2: Vector2 = Vector2.ZERO) -> void:
	var norms: Array[PackedVector3Array] = []
	var back: Array[PackedVector3Array] = []
	var other: Array[PackedVector3Array] = []
	var ni := rows.size()
	for i in ni:
		var line := PackedVector3Array()
		var under := PackedVector3Array()
		var flip := PackedVector3Array()
		var nj := rows[i].size()
		for j in nj:
			var a := rows[mini(i + 1, ni - 1)][j] - rows[maxi(i - 1, 0)][j]
			var b := rows[i][mini(j + 1, nj - 1)] - rows[i][maxi(j - 1, 0)]
			var n := a.cross(b).normalized()
			if n.dot(out) < 0.0:
				n = -n
			line.append(n)
			under.append(rows[i][j] - n * thick)
			flip.append(-n)
		norms.append(line)
		back.append(under)
		other.append(flip)
	_grid(mb, xf, rows, norms, false, col, uv2)
	_grid(mb, xf, back, other, false, inside, uv2)


## Pontos de uma curva que passa por `pts` (Catmull-Rom), com `steps` trechos entre um e outro.
static func curve(pts: PackedVector3Array, steps: int) -> PackedVector3Array:
	if steps <= 1 or pts.size() < 3:
		return pts
	var out := PackedVector3Array()
	for i in pts.size() - 1:
		var a := pts[i - 1] if i > 0 else pts[0] * 2.0 - pts[1]
		var d := pts[i + 2] if i + 2 < pts.size() else pts[i + 1] * 2.0 - pts[i]
		for k in steps:
			out.append(pts[i].cubic_interpolate(pts[i + 1], a, d, float(k) / steps))
	out.append(pts[pts.size() - 1])
	return out


## Une as linhas numa malha só. `ring`: a última coluna encosta na primeira.
static func _grid(mb: MeshBuilder, xf: Transform3D, rows: Array, norms: Array, ring: bool, col: Color, uv2: Vector2) -> void:
	var start := mb.verts.size()
	var nb := xf.basis.inverse().transposed()
	var nj: int = (rows[0] as PackedVector3Array).size()
	for i in rows.size():
		for j in nj:
			mb._push(xf * (rows[i] as PackedVector3Array)[j], (nb * (norms[i] as PackedVector3Array)[j]).normalized(), col, Vector2.ZERO, uv2)
	for i in rows.size() - 1:
		for j in (nj if ring else nj - 1):
			var a := start + i * nj + j
			var b := start + i * nj + (j + 1) % nj
			var c := a + nj
			var d := b + nj
			var n := (mb.verts[b] - mb.verts[a]).cross(mb.verts[c] - mb.verts[a])
			if n.length_squared() < 1e-14:
				n = (mb.verts[d] - mb.verts[a]).cross(mb.verts[c] - mb.verts[a])
			if n.dot(mb.normals[a] + mb.normals[b] + mb.normals[c] + mb.normals[d]) > 0.0:
				mb.indices.append_array([a, c, b, b, c, d])
			else:
				mb.indices.append_array([a, b, c, b, d, c])
