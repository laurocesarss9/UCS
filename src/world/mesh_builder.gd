class_name MeshBuilder
extends RefCounted
## Acumula geometria procedural e gera ArrayMesh. A orientação dos triângulos é
## corrigida automaticamente a partir da normal desejada (Godot: horário = frente).
##
## Convenções de canais (ver shaders/):
##   COLOR = cor base (alpha livre por shader) | UV = coordenadas em metros
##   UV2.x = semente/variação | UV2.y = estilo de fachada ou tipo de piso

# Estilos de fachada (shaders/facade.gdshader)
const STYLE_RES_MODERN := 0
const STYLE_RES_COMMERCIAL := 1
const STYLE_COLONIAL := 2
const STYLE_COLONIAL_COMMERCIAL := 3
const STYLE_OFFICE := 4
const STYLE_FAVELA_BRICK := 5
const STYLE_FAVELA_PAINTED := 6
const STYLE_FAVELA_BLOCK := 7
const STYLE_INSTITUTIONAL := 8
const STYLE_ROOF_FLAT := 9
const STYLE_ROOF_TILE := 10
const STYLE_PLAIN := 11
## Parede interna (lisa, sem chuva nem sujeira, recebe pouca luz do céu).
const STYLE_INDOOR := 12

# Tipos de piso (shaders/ground.gdshader)
const G_ASPHALT := 0
const G_MOSAIC := 1
const G_WAVES := 2
const G_CONCRETE := 3
const G_GRANITE := 4
const G_PAINT := 5
const G_GRASS := 6
const G_CURB := 7
const G_DIRT := 8
## Piso de interior (sem poças na chuva): lajota cerâmica (cor no vértice) e cimento queimado.
const G_TILE := 9
const G_INDOOR := 10
## Cimentado de pátio industrial: placas com junta, terra solta e manchas de óleo.
const G_YARD := 11

var verts := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var uvs := PackedVector2Array()
var uv2s := PackedVector2Array()
var indices := PackedInt32Array()


func is_empty() -> bool:
	return verts.is_empty()


func vertex_count() -> int:
	return verts.size()


func _push(p: Vector3, n: Vector3, c: Color, uv: Vector2, uv2: Vector2) -> int:
	verts.append(p)
	normals.append(n)
	colors.append(c)
	uvs.append(uv)
	uv2s.append(uv2)
	return verts.size() - 1


func add_tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color,
		uva: Vector2, uvb: Vector2, uvc: Vector2, uv2: Vector2) -> void:
	var ia := _push(a, n, col, uva, uv2)
	var ib := _push(b, n, col, uvb, uv2)
	var ic := _push(c, n, col, uvc, uv2)
	if (b - a).cross(c - a).dot(n) > 0.0:
		indices.append_array([ia, ic, ib])
	else:
		indices.append_array([ia, ib, ic])


## Quadrilátero com vértices em ordem ao redor do perímetro (qualquer sentido).
func add_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color,
		uva: Vector2, uvb: Vector2, uvc: Vector2, uvd: Vector2, uv2: Vector2) -> void:
	var ia := _push(a, n, col, uva, uv2)
	var ib := _push(b, n, col, uvb, uv2)
	var ic := _push(c, n, col, uvc, uv2)
	var id := _push(d, n, col, uvd, uv2)
	if (b - a).cross(c - a).dot(n) > 0.0:
		indices.append_array([ia, ic, ib, ia, id, ic])
	else:
		indices.append_array([ia, ib, ic, ia, ic, id])


## Quadrilátero com cor por vértice (bandeiras, gradientes de flexibilidade).
func add_quad_colors(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3,
		ca: Color, cb: Color, cc: Color, cd: Color, uv2: Vector2) -> void:
	var ia := _push(a, n, ca, Vector2(0, 0), uv2)
	var ib := _push(b, n, cb, Vector2(1, 0), uv2)
	var ic := _push(c, n, cc, Vector2(1, 1), uv2)
	var id := _push(d, n, cd, Vector2(0, 1), uv2)
	if (b - a).cross(c - a).dot(n) > 0.0:
		indices.append_array([ia, ic, ib, ia, id, ic])
	else:
		indices.append_array([ia, ib, ic, ia, ic, id])


## Grade horizontal que acompanha uma função de altura (manchas de luz sobre escadas e meios-fios).
func add_height_grid(cx: float, cz: float, half: float, segments: int, height_fn: Callable, col: Color,
		uv2: Vector2 = Vector2.ZERO) -> void:
	var start := verts.size()
	var n := segments + 1
	for j in n:
		for i in n:
			var u := float(i) / segments
			var v := float(j) / segments
			var x := cx - half + u * half * 2.0
			var z := cz - half + v * half * 2.0
			_push(Vector3(x, float(height_fn.call(x, z)), z), Vector3.UP, col, Vector2(u, v), uv2)
	for j in segments:
		for i in segments:
			var a := start + j * n + i
			# vista de cima: a → a+1 → a+n+1 → a+n é horário com +x à direita e +z para baixo
			indices.append_array([a, a + 1, a + n + 1, a, a + n + 1, a + n])


## Retângulo horizontal (piso) de x0..x1, z0..z1 na altura y. UV = mundo xz.
func add_floor(x0: float, z0: float, x1: float, z1: float, y: float, col: Color, uv2: Vector2,
		up: bool = true) -> void:
	var n := Vector3.UP if up else Vector3.DOWN
	add_quad(Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), n, col,
		Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1), uv2)


## Parede vertical do ponto p0 ao p1 (xz), de y0 a y1. UV: u em metros a partir de u0,
## v = altura acima de ground_y. A normal aponta para "fora" (direita de p0→p1 se outward_right).
func add_wall(p0: Vector2, p1: Vector2, y0: float, y1: float, ground_y: float, col: Color,
		uv2: Vector2, outward: Vector3, u0: float = 0.0) -> void:
	var length := p0.distance_to(p1)
	var a := Vector3(p0.x, y0, p0.y)
	var b := Vector3(p1.x, y0, p1.y)
	var c := Vector3(p1.x, y1, p1.y)
	var d := Vector3(p0.x, y1, p0.y)
	add_quad(a, b, c, d, outward, col,
		Vector2(u0, y0 - ground_y), Vector2(u0 + length, y0 - ground_y),
		Vector2(u0 + length, y1 - ground_y), Vector2(u0, y1 - ground_y), uv2)


## Caixa de construção: 4 fachadas (estilo de parede) + cobertura (estilo de telhado).
func add_building(x0: float, z0: float, x1: float, z1: float, y0: float, y1: float, ground_y: float,
		wall_color: Color, seed: float, style: int, roof_style: int = STYLE_ROOF_FLAT,
		roof_color: Color = Color(0.62, 0.6, 0.57), skip_faces: int = 0) -> void:
	var uvw := Vector2(seed, style)
	# Ordem: sul(+z), leste(+x), norte(-z), oeste(-x). skip_faces é uma máscara de bits.
	var u := 0.0
	if not (skip_faces & 1):
		add_wall(Vector2(x0, z1), Vector2(x1, z1), y0, y1, ground_y, wall_color, uvw, Vector3.BACK, u)
	u += x1 - x0
	if not (skip_faces & 2):
		add_wall(Vector2(x1, z1), Vector2(x1, z0), y0, y1, ground_y, wall_color, uvw, Vector3.RIGHT, u)
	u += z1 - z0
	if not (skip_faces & 4):
		add_wall(Vector2(x1, z0), Vector2(x0, z0), y0, y1, ground_y, wall_color, uvw, Vector3.FORWARD, u)
	u += x1 - x0
	if not (skip_faces & 8):
		add_wall(Vector2(x0, z0), Vector2(x0, z1), y0, y1, ground_y, wall_color, uvw, Vector3.LEFT, u)
	add_floor(x0, z0, x1, z1, y1, roof_color, Vector2(seed, roof_style))


## Telhado de quatro águas (telhas cerâmicas) sobre o retângulo, com beiral.
func add_hip_roof(x0: float, z0: float, x1: float, z1: float, y: float, rise: float, col: Color,
		seed: float, overhang: float = 0.35) -> void:
	x0 -= overhang
	z0 -= overhang
	x1 += overhang
	z1 += overhang
	var uv2 := Vector2(seed, STYLE_ROOF_TILE)
	var a := Vector3(x0, y, z0)
	var b := Vector3(x1, y, z0)
	var c := Vector3(x1, y, z1)
	var d := Vector3(x0, y, z1)
	var w := x1 - x0
	var dd := z1 - z0
	if w >= dd:
		var zm := (z0 + z1) * 0.5
		var r0 := Vector3(x0 + dd * 0.5, y + rise, zm)
		var r1 := Vector3(x1 - dd * 0.5, y + rise, zm)
		_roof_quad(a, b, r1, r0, col, uv2)
		_roof_quad(c, d, r0, r1, col, uv2)
		_roof_tri(b, c, r1, col, uv2)
		_roof_tri(d, a, r0, col, uv2)
	else:
		var xm := (x0 + x1) * 0.5
		var r0 := Vector3(xm, y + rise, z0 + w * 0.5)
		var r1 := Vector3(xm, y + rise, z1 - w * 0.5)
		_roof_quad(b, c, r1, r0, col, uv2)
		_roof_quad(d, a, r0, r1, col, uv2)
		_roof_tri(a, b, r0, col, uv2)
		_roof_tri(c, d, r1, col, uv2)


func _roof_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, uv2: Vector2) -> void:
	var n := (b - a).cross(d - a).normalized()
	if n.y < 0.0:
		n = -n
	add_quad(a, b, c, d, n, col, Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z), Vector2(d.x, d.z), uv2)


func _roof_tri(a: Vector3, b: Vector3, c: Vector3, col: Color, uv2: Vector2) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.y < 0.0:
		n = -n
	add_tri(a, b, c, n, col, Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z), uv2)


## Caixa genérica alinhada aos eixos (props, móveis). UV em metros por face.
func add_box(mn: Vector3, mx: Vector3, col: Color, uv2: Vector2 = Vector2.ZERO, bottom: bool = false) -> void:
	var s := mx - mn
	# topo
	add_quad(Vector3(mn.x, mx.y, mn.z), Vector3(mx.x, mx.y, mn.z), Vector3(mx.x, mx.y, mx.z), Vector3(mn.x, mx.y, mx.z),
		Vector3.UP, col, Vector2(0, 0), Vector2(s.x, 0), Vector2(s.x, s.z), Vector2(0, s.z), uv2)
	if bottom:
		add_quad(Vector3(mn.x, mn.y, mn.z), Vector3(mx.x, mn.y, mn.z), Vector3(mx.x, mn.y, mx.z), Vector3(mn.x, mn.y, mx.z),
			Vector3.DOWN, col, Vector2(0, 0), Vector2(s.x, 0), Vector2(s.x, s.z), Vector2(0, s.z), uv2)
	add_quad(Vector3(mn.x, mn.y, mx.z), Vector3(mx.x, mn.y, mx.z), Vector3(mx.x, mx.y, mx.z), Vector3(mn.x, mx.y, mx.z),
		Vector3.BACK, col, Vector2(0, 0), Vector2(s.x, 0), Vector2(s.x, s.y), Vector2(0, s.y), uv2)
	add_quad(Vector3(mn.x, mn.y, mn.z), Vector3(mx.x, mn.y, mn.z), Vector3(mx.x, mx.y, mn.z), Vector3(mn.x, mx.y, mn.z),
		Vector3.FORWARD, col, Vector2(0, 0), Vector2(s.x, 0), Vector2(s.x, s.y), Vector2(0, s.y), uv2)
	add_quad(Vector3(mx.x, mn.y, mn.z), Vector3(mx.x, mn.y, mx.z), Vector3(mx.x, mx.y, mx.z), Vector3(mx.x, mx.y, mn.z),
		Vector3.RIGHT, col, Vector2(0, 0), Vector2(s.z, 0), Vector2(s.z, s.y), Vector2(0, s.y), uv2)
	add_quad(Vector3(mn.x, mn.y, mn.z), Vector3(mn.x, mn.y, mx.z), Vector3(mn.x, mx.y, mx.z), Vector3(mn.x, mx.y, mn.z),
		Vector3.LEFT, col, Vector2(0, 0), Vector2(s.z, 0), Vector2(s.z, s.y), Vector2(0, s.y), uv2)


## Caixa orientada por um Transform3D (lados em espaço local de -0.5..0.5 * size).
func add_box_xf(xf: Transform3D, size: Vector3, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
	var h := size * 0.5
	var faces := [
		[Vector3.UP, Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)],
		[Vector3.DOWN, Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z)],
		[Vector3.BACK, Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)],
		[Vector3.FORWARD, Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z)],
		[Vector3.RIGHT, Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z)],
		[Vector3.LEFT, Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, h.y, -h.z)],
	]
	for f: Array in faces:
		var n: Vector3 = (xf.basis * (f[0] as Vector3)).normalized()
		add_quad(xf * (f[1] as Vector3), xf * (f[2] as Vector3), xf * (f[3] as Vector3), xf * (f[4] as Vector3), n, col,
			Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), uv2)


## Caixa de cantos e quinas arredondados, centrada em `xf` (objetos vistos de perto). `seg` = faixas por canto.
func add_rounded_box(xf: Transform3D, size: Vector3, radius: float, col: Color, seg: int = 3, uv2: Vector2 = Vector2.ZERO) -> void:
	var half := size * 0.5
	var r := minf(radius, minf(half.x, minf(half.y, half.z)))
	var inner := half - Vector3.ONE * r
	var steps := PackedFloat32Array()              # de −1 (quina) a 0 (início do canto), em tangente
	for i in seg + 1:
		steps.append(tan(PI * 0.25 * (1.0 - float(i) / seg)))
	var nb := xf.basis.inverse().transposed()
	var n := (seg + 1) * 2
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for s: float in [-1.0, 1.0]:
			var start := verts.size()
			for j in n:
				for i in n:
					var p := Vector3.ZERO
					p[axis] = s * half[axis]
					p[u] = -(inner[u] + r * steps[i]) if i <= seg else inner[u] + r * steps[n - 1 - i]
					p[v] = -(inner[v] + r * steps[j]) if j <= seg else inner[v] + r * steps[n - 1 - j]
					var q := p.clamp(-inner, inner)
					var d := (p - q).normalized() if r > 0.0 else Vector3.ZERO
					if r <= 0.0:
						d[axis] = s
					_push(xf * (q + d * r), (nb * d).normalized(), col, Vector2(p[u], p[v]), uv2)
			for j in n - 1:
				for i in n - 1:
					var a := start + j * n + i
					if s > 0.0:
						indices.append_array([a, a + n + 1, a + 1, a, a + n, a + n + 1])
					else:
						indices.append_array([a, a + 1, a + n + 1, a, a + n + 1, a + n])


## Peça torneada em volta do eixo Y de `xf`: `profile` traz pares (raio, altura) em sequência. Liso em volta,
## com quina viva entre um trecho do perfil e o outro (botões, lentes, parafusos).
func add_lathe(xf: Transform3D, profile: Array, segments: int, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
	var nb := xf.basis.inverse().transposed()
	for k in profile.size() - 1:
		var p0: Vector2 = profile[k]
		var p1: Vector2 = profile[k + 1]
		var slope := Vector2(p1.y - p0.y, p0.x - p1.x).normalized()      # normal do trecho, no plano (raio, altura)
		var start := verts.size()
		for i in segments + 1:
			var a := TAU * i / segments
			var d := Vector3(cos(a), 0, sin(a))
			var n := (nb * (d * slope.x + Vector3.UP * slope.y)).normalized()
			_push(xf * (d * p0.x + Vector3.UP * p0.y), n, col, Vector2(a * p0.x, p0.y), uv2)
			_push(xf * (d * p1.x + Vector3.UP * p1.y), n, col, Vector2(a * p1.x, p1.y), uv2)
		for i in segments:
			var a := start + i * 2
			indices.append_array([a, a + 3, a + 1, a, a + 2, a + 3])


## Cilindro vertical (ou cone se r_top difere) com base em `base`.
func add_cylinder(base: Vector3, r_bottom: float, r_top: float, height: float, segments: int,
		col: Color, uv2: Vector2 = Vector2.ZERO, cap_top: bool = true, cap_bottom: bool = false) -> void:
	var top := base + Vector3(0, height, 0)
	for i in segments:
		var a0 := TAU * float(i) / segments
		var a1 := TAU * float(i + 1) / segments
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var nm := ((d0 + d1) * 0.5).normalized()
		var u0 := float(i) / segments * TAU * r_bottom
		var u1 := float(i + 1) / segments * TAU * r_bottom
		add_quad(base + d0 * r_bottom, base + d1 * r_bottom, top + d1 * r_top, top + d0 * r_top, nm, col,
			Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, height), Vector2(u0, height), uv2)
		if cap_top and r_top > 0.001:
			add_tri(top, top + d0 * r_top, top + d1 * r_top, Vector3.UP, col,
				Vector2.ZERO, Vector2(d0.x, d0.z) * r_top, Vector2(d1.x, d1.z) * r_top, uv2)
		if cap_bottom:
			add_tri(base, base + d0 * r_bottom, base + d1 * r_bottom, Vector3.DOWN, col,
				Vector2.ZERO, Vector2(d0.x, d0.z) * r_bottom, Vector2(d1.x, d1.z) * r_bottom, uv2)


## Segmento cilíndrico entre dois pontos quaisquer (fios, troncos curvos, corrimãos).
func add_tube(p0: Vector3, p1: Vector3, r0: float, r1: float, segments: int, col: Color,
		uv2: Vector2 = Vector2.ZERO) -> void:
	var axis := p1 - p0
	var length := axis.length()
	if length < 0.0001:
		return
	var dir := axis / length
	var side := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
	var u := dir.cross(side).normalized()
	var v := dir.cross(u).normalized()
	for i in segments:
		var a0 := TAU * float(i) / segments
		var a1 := TAU * float(i + 1) / segments
		var d0 := u * cos(a0) + v * sin(a0)
		var d1 := u * cos(a1) + v * sin(a1)
		var nm := ((d0 + d1) * 0.5).normalized()
		add_quad(p0 + d0 * r0, p0 + d1 * r0, p1 + d1 * r1, p1 + d0 * r1, nm, col,
			Vector2(float(i) / segments, 0), Vector2(float(i + 1) / segments, 0),
			Vector2(float(i + 1) / segments, length), Vector2(float(i) / segments, length), uv2)


## Anexa a geometria de uma PrimitiveMesh (esfera, cápsula...) transformada.
func add_primitive(prim: PrimitiveMesh, xf: Transform3D, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
	add_mesh_arrays(prim.get_mesh_arrays(), xf, col, uv2)


## Anexa arrays de malha (ex.: de uma PrimitiveMesh em cache) transformados.
func add_mesh_arrays(arrays: Array, xf: Transform3D, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
	var pv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var pn: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var pu: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var pi: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var nb := xf.basis.inverse().transposed()
	var start := verts.size()
	for i in pv.size():
		verts.append(xf * pv[i])
		normals.append((nb * pn[i]).normalized())
		colors.append(col)
		uvs.append(pu[i] if i < pu.size() else Vector2.ZERO)
		uv2s.append(uv2)
	for idx in pi:
		indices.append(start + idx)


func append_builder(other: MeshBuilder) -> void:
	var start := verts.size()
	verts.append_array(other.verts)
	normals.append_array(other.normals)
	colors.append_array(other.colors)
	uvs.append_array(other.uvs)
	uv2s.append_array(other.uv2s)
	for idx in other.indices:
		indices.append(start + idx)


func build_arrays() -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


func commit(material: Material = null, mesh: ArrayMesh = null) -> ArrayMesh:
	if mesh == null:
		mesh = ArrayMesh.new()
	if verts.is_empty():
		return mesh
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, build_arrays())
	if material != null:
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	return mesh


## Cria um MeshInstance3D pronto (ou null se vazio).
func to_instance(material: Material, instance_name: String = "Mesh", cast_shadows: bool = true) -> MeshInstance3D:
	if verts.is_empty():
		return null
	var mi := MeshInstance3D.new()
	mi.name = instance_name
	mi.mesh = commit(material)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
