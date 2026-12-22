class_name InteriorBuilder
extends RefCounted
## Construções com interior acessível: casca com abertura de porta (fachada externa, paredes
## internas, batentes, piso e teto), pavimentos superiores sólidos e mobília.
## Registra âncoras (layout.anchors) usadas por evidências, portas e luzes internas.

const T := 0.2  # espessura das paredes


## Lote da cidade formal com interior (ex.: loja Conecta Cell).
static func build_lot(layout: CityLayout, batcher: CellBatcher, lot: Dictionary) -> void:
	var r: Rect2 = lot.rect
	var gy := float(lot.ground_y)
	var room_h := 3.4
	var ceiling_top := gy + 4.2
	var top := gy + float(lot.height)
	_shell(layout, batcher, lot.special_id, r, gy, gy + 0.01, room_h, ceiling_top, top, lot.get("door", {}),
		lot.color, float(lot.seed), int(lot.style), Color(0.93, 0.92, 0.88), MeshBuilder.G_TILE, 0.0, 9.6)
	if lot.interior == "shop":
		_furnish_shop(layout, batcher, lot.special_id, r, gy + 0.01, lot.get("door", {}))


## Casa da comunidade com interior (ex.: casa do Diego).
static func build_house(layout: CityLayout, batcher: CellBatcher, h: Dictionary) -> void:
	var c: Vector2 = h.center
	var s: Vector2 = h.size
	var r := Rect2(c - s * 0.5, s)
	var gy := float(h.ground_y)
	var room_h := 2.5
	var ceiling_top := gy + FavelaLayout.FLOOR_H
	_shell(layout, batcher, h.special_id, r, gy, gy + 0.02, room_h, ceiling_top, float(h.top), h.get("door", {}),
		h.color, float(h.seed), int(h.style), Color(0.82, 0.8, 0.74), MeshBuilder.G_INDOOR, float(h.y0), 0.0)
	if h.interior == "house":
		_furnish_house(layout, batcher, h.special_id, r, gy + 0.02)


## Construção térrea de uma sala só (escritório de pátio, guarita grande): casca com porta, sem mobília.
static func build_room(layout: CityLayout, batcher: CellBatcher, id: String, r: Rect2, gy: float, room_h: float, height: float,
		door: Dictionary, wall_col: Color, inner_col: Color) -> void:
	_shell(layout, batcher, id, r, gy, gy + 0.01, room_h, gy + height - 0.05, gy + height, door, wall_col, 11.0,
		MeshBuilder.STYLE_PLAIN, inner_col, MeshBuilder.G_TILE, gy - 0.2, 0.0)


## depth: profundidade da sala a partir da porta (0 = casa inteira).
static func _shell(layout: CityLayout, batcher: CellBatcher, id: String, r: Rect2, gy: float, floor_y: float,
		room_h: float, ceiling_top: float, top: float, door: Dictionary, wall_col: Color, seed: float,
		style: int, inner_col: Color, floor_kind: int, y0: float, depth: float) -> void:
	var c3 := Vector3(r.get_center().x, gy, r.get_center().y)
	var f := batcher.mb("facade", c3)
	var g := batcher.mb("ground", c3)
	var p := batcher.mb("indoor", c3)
	var side: String = door.get("side", "south")
	var dp := Util.vec2(door.get("pos", [r.get_center().x, r.end.y]))
	var dw := float(door.get("width", 1.0))
	var dh := float(door.get("height", 2.1))
	var x0 := r.position.x
	var z0 := r.position.y
	var x1 := r.end.x
	var z1 := r.end.y
	var uv := Vector2(seed, style)
	# Sala: retângulo interno, limitado pela profundidade a partir da parede da porta
	var room := r.grow(-T)
	if depth > 0.0:
		match side:
			"south":
				room = Rect2(room.position.x, maxf(room.position.y, room.end.y - depth), room.size.x, minf(depth, room.size.y))
			"north":
				room.size.y = minf(depth, room.size.y)
			"east":
				room = Rect2(maxf(room.position.x, room.end.x - depth), room.position.y, minf(depth, room.size.x), room.size.y)
			"west":
				room.size.x = minf(depth, room.size.x)
	# Faces externas (sul, leste, norte, oeste) com abertura na face da porta
	var faces := [
		["south", Vector2(x0, z1), Vector2(x1, z1), Vector3.BACK],
		["east", Vector2(x1, z1), Vector2(x1, z0), Vector3.RIGHT],
		["north", Vector2(x1, z0), Vector2(x0, z0), Vector3.FORWARD],
		["west", Vector2(x0, z0), Vector2(x0, z1), Vector3.LEFT],
	]
	var u := 0.0
	for fc: Array in faces:
		var a: Vector2 = fc[1]
		var b: Vector2 = fc[2]
		var length := a.distance_to(b)
		if fc[0] == side:
			var t0 := _proj(a, b, dp) - dw * 0.5
			_wall_with_door(f, a, b, y0, ceiling_top, gy, wall_col, uv, fc[3], u, t0, t0 + dw, floor_y, floor_y + dh)
		else:
			f.add_wall(a, b, y0, ceiling_top, gy, wall_col, uv, fc[3], u)
		u += length
	# Pavimentos superiores sólidos
	f.add_building(x0, z0, x1, z1, ceiling_top, top, gy, wall_col, seed, style, MeshBuilder.STYLE_ROOF_FLAT, Color(0.6, 0.59, 0.56), 0)
	# Interior: paredes internas voltadas para dentro, batentes, piso e teto
	var iuv := Vector2(seed, MeshBuilder.STYLE_INDOOR)
	var rx0 := room.position.x
	var rz0 := room.position.y
	var rx1 := room.end.x
	var rz1 := room.end.y
	var cy := floor_y + room_h
	var inner := [
		["south", Vector2(rx1, rz1), Vector2(rx0, rz1), Vector3.FORWARD],
		["east", Vector2(rx1, rz0), Vector2(rx1, rz1), Vector3.LEFT],
		["north", Vector2(rx0, rz0), Vector2(rx1, rz0), Vector3.BACK],
		["west", Vector2(rx0, rz1), Vector2(rx0, rz0), Vector3.RIGHT],
	]
	for fc: Array in inner:
		var a: Vector2 = fc[1]
		var b: Vector2 = fc[2]
		if fc[0] == side:
			var t0 := _proj(a, b, dp) - dw * 0.5
			_wall_with_door(f, a, b, floor_y, cy, floor_y, inner_col, iuv, fc[3], 0.0, t0, t0 + dw, floor_y, floor_y + dh)
		else:
			f.add_wall(a, b, floor_y, cy, floor_y, inner_col, iuv, fc[3], 0.0)
	# Batentes da porta
	var along := _side_dir(side)
	var outn := _side_normal(side)
	var o0 := dp - along * dw * 0.5
	var o1 := dp + along * dw * 0.5
	var i0 := o0 - outn * T
	var i1 := o1 - outn * T
	var jcol := inner_col.darkened(0.15)
	var dtop := floor_y + dh
	f.add_quad(Vector3(o0.x, floor_y, o0.y), Vector3(i0.x, floor_y, i0.y), Vector3(i0.x, dtop, i0.y), Vector3(o0.x, dtop, o0.y),
		Vector3(along.x, 0, along.y), jcol, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, iuv)
	f.add_quad(Vector3(o1.x, floor_y, o1.y), Vector3(i1.x, floor_y, i1.y), Vector3(i1.x, dtop, i1.y), Vector3(o1.x, dtop, o1.y),
		Vector3(-along.x, 0, -along.y), jcol, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, iuv)
	f.add_quad(Vector3(o0.x, dtop, o0.y), Vector3(o1.x, dtop, o1.y), Vector3(i1.x, dtop, i1.y), Vector3(i0.x, dtop, i0.y),
		Vector3.DOWN, jcol, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, iuv)
	# piso de interior (não molha na chuva): lajota clara ou cimento queimado
	var fcol := Color(0.55, 0.54, 0.5) if floor_kind == MeshBuilder.G_INDOOR else Color(0.9, 0.9, 0.88)
	g.add_floor(rx0, rz0, rx1, rz1, floor_y, fcol, Vector2(0, floor_kind))
	g.add_quad(Vector3(o0.x, floor_y, o0.y), Vector3(o1.x, floor_y, o1.y), Vector3(i1.x, floor_y, i1.y), Vector3(i0.x, floor_y, i0.y),
		Vector3.UP, fcol, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2(0, floor_kind))
	p.add_quad(Vector3(rx0, cy, rz0), Vector3(rx1, cy, rz0), Vector3(rx1, cy, rz1), Vector3(rx0, cy, rz1), Vector3.DOWN,
		Color(0.9, 0.9, 0.88, 0.0), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	# Colisão: paredes (com vão), piso, bloco sólido atrás da sala e pavimentos superiores
	var wall_h := ceiling_top - y0
	var wy := (y0 + ceiling_top) * 0.5
	for fc: Array in faces:
		var a: Vector2 = fc[1]
		var b: Vector2 = fc[2]
		var n3: Vector3 = fc[3]
		var n := Vector2(n3.x, n3.z)
		var a_in := a - n * T * 0.5
		var b_in := b - n * T * 0.5
		if fc[0] == side:
			var t0 := _proj(a, b, dp) - dw * 0.5
			var t1 := t0 + dw
			var dir := (b - a).normalized()
			_wall_box(batcher, a_in, a_in + dir * t0, wy, wall_h)
			_wall_box(batcher, a_in + dir * t1, b_in, wy, wall_h)
			var lintel_y0 := floor_y + dh
			_wall_box(batcher, a_in + dir * t0, a_in + dir * t1, (lintel_y0 + ceiling_top) * 0.5, ceiling_top - lintel_y0)
		else:
			_wall_box(batcher, a_in, b_in, wy, wall_h)
	batcher.box_shape(Vector3(r.get_center().x, (y0 + floor_y) * 0.5, r.get_center().y), Vector3(r.size.x, maxf(floor_y - y0, 0.1), r.size.y))
	batcher.box_shape(Vector3(r.get_center().x, (cy + top) * 0.5, r.get_center().y), Vector3(r.size.x, top - cy, r.size.y))
	if depth > 0.0:
		var solid := Rect2()
		match side:
			"south":
				solid = Rect2(x0, z0, r.size.x, room.position.y - z0)
			"north":
				solid = Rect2(x0, room.end.y, r.size.x, z1 - room.end.y)
			"east":
				solid = Rect2(x0, z0, room.position.x - x0, r.size.y)
			"west":
				solid = Rect2(room.end.x, z0, x1 - room.end.x, r.size.y)
		if solid.size.x > 0.2 and solid.size.y > 0.2:
			batcher.box_shape(Vector3(solid.get_center().x, (floor_y + cy) * 0.5, solid.get_center().y), Vector3(solid.size.x, cy - floor_y, solid.size.y))
	var center := Vector3(room.get_center().x, floor_y, room.get_center().y)
	layout.anchors[id + ":center"] = Transform3D(Basis.IDENTITY, center)
	layout.anchors[id + ":light"] = Transform3D(Basis.IDENTITY, center + Vector3(0, room_h - 0.35, 0))
	var yaw := CityLayout.yaw_from_dir(Vector3(outn.x, 0, outn.y))
	layout.anchors[id + ":door"] = Transform3D(Basis(Vector3.UP, yaw), Vector3(o0.x, floor_y, o0.y))
	layout.anchors[id + ":door_inside"] = Transform3D(Basis(Vector3.UP, yaw), Vector3(dp.x, floor_y, dp.y) - Vector3(outn.x, 0, outn.y) * 1.2)
	layout.anchors[id + ":room"] = AABB(Vector3(rx0, floor_y, rz0), Vector3(room.size.x, room_h, room.size.y))
	# Dados da abertura para portas articuladas (WorldEntities cria a folha se a porta tiver "id").
	layout.anchors[id + ":door_info"] = {
		"id": str(door.get("id", "")), "locked": bool(door.get("locked", false)),
		"color": str(door.get("color", "#6B4A2E")), "label": str(door.get("label", "")),
		"hinge": Vector3(o0.x, floor_y, o0.y), "along": Vector3(along.x, 0, along.y),
		"out": Vector3(outn.x, 0, outn.y), "width": dw, "height": dh, "wall": T,
	}


static func _wall_box(batcher: CellBatcher, a: Vector2, b: Vector2, cy: float, h: float) -> void:
	var length := a.distance_to(b)
	if length < 0.05:
		return
	var dir := (b - a) / length
	var mid := (a + b) * 0.5
	batcher.box_shape(Vector3(mid.x, cy, mid.y), Vector3(T, h, length), Basis(Vector3.UP, atan2(dir.x, dir.y)))


static func _proj(a: Vector2, b: Vector2, p: Vector2) -> float:
	return (p - a).dot((b - a).normalized())


static func _side_dir(side: String) -> Vector2:
	match side:
		"south", "north":
			return Vector2(1, 0)
	return Vector2(0, 1)


static func _side_normal(side: String) -> Vector2:
	match side:
		"south":
			return Vector2(0, 1)
		"north":
			return Vector2(0, -1)
		"east":
			return Vector2(1, 0)
	return Vector2(-1, 0)


## Parede a→b com vão de porta entre as distâncias t0..t1 (de a), do piso até door_top.
static func _wall_with_door(f: MeshBuilder, a: Vector2, b: Vector2, y0: float, y1: float, gy: float, col: Color,
		uv: Vector2, out: Vector3, u0: float, t0: float, t1: float, floor_y: float, door_top: float) -> void:
	var length := a.distance_to(b)
	var dir := (b - a) / length
	var p0 := a + dir * t0
	var p1 := a + dir * t1
	f.add_wall(a, p0, y0, y1, gy, col, uv, out, u0)
	f.add_wall(p1, b, y0, y1, gy, col, uv, out, u0 + t1)
	f.add_wall(p0, p1, door_top, y1, gy, col, uv, out, u0 + t0)
	if floor_y - y0 > 0.01:
		f.add_wall(p0, p1, y0, floor_y, gy, col, uv, out, u0 + t0)


# --- Mobília -------------------------------------------------------------------------------------

static func _furnish_shop(layout: CityLayout, batcher: CellBatcher, id: String, r: Rect2, fy: float, door: Dictionary) -> void:
	var p := batcher.mb("indoor", Vector3(r.get_center().x, fy, r.get_center().y))
	var room := Rect2(r.position.x + T, r.end.y - T - 9.6, r.size.x - T * 2, 9.6)
	var bx0 := room.position.x
	var bx1 := room.end.x
	var bz := room.position.y
	var K := Materials
	# Balcão com tampo de vidro
	var cz := bz + 2.4
	p.add_box(Vector3(bx0 + 2.0, fy, cz), Vector3(bx1 - 2.0, fy + 1.0, cz + 0.6), Color(0.15, 0.55, 0.52, Materials.K_PLASTIC))
	p.add_box(Vector3(bx0 + 2.0, fy + 1.0, cz - 0.05), Vector3(bx1 - 2.0, fy + 1.04, cz + 0.65), Color(0.8, 0.9, 0.9, Materials.K_GLASS))
	# Bancada de fundo com o DVR e o monitor das câmeras
	p.add_box(Vector3(bx0 + 1.0, fy, bz + 0.05), Vector3(bx1 - 1.0, fy + 0.9, bz + 0.65), Color(0.32, 0.27, 0.22, Materials.K_MATTE))
	var dvr_pos := Vector3(bx1 - 3.2, fy + 0.9, bz + 0.35)
	p.add_box(dvr_pos + Vector3(-0.6, 0.0, -0.2), dvr_pos + Vector3(0.0, 0.42, 0.25), Color(0.1, 0.1, 0.11, Materials.K_PLASTIC))
	p.add_box(dvr_pos + Vector3(-0.55, 0.43, -0.12), dvr_pos + Vector3(-0.05, 0.75, -0.08), Color(0.2, 0.45, 0.6, Materials.K_EMISSIVE), Vector2(1.2, 1.2))
	layout.anchors[id + ":dvr"] = Transform3D(Basis.IDENTITY, dvr_pos + Vector3(0.45, 0.0, 0.0))
	# Prateleiras laterais com aparelhos expostos
	for side in 2:
		var sx := bx0 + 0.05 if side == 0 else bx1 - 0.45
		p.add_box(Vector3(sx, fy, bz + 3.6), Vector3(sx + 0.4, fy + 2.2, room.end.y - 1.2), Color(0.88, 0.88, 0.86, Materials.K_PLASTIC))
		for shelf in 4:
			var sy := fy + 0.45 + shelf * 0.45
			var z := bz + 3.9
			while z < room.end.y - 1.5:
				var pc := Color.from_hsv(fmod(z * 0.37 + shelf * 0.21, 1.0), 0.4, 0.35 + 0.3 * float(shelf % 2), Materials.K_PLASTIC)
				p.add_box(Vector3(sx + (0.42 if side == 0 else -0.04), sy, z), Vector3(sx + (0.5 if side == 0 else 0.0), sy + 0.16, z + 0.08), pc)
				z += 0.32
	# Cartazes e ventilador de teto
	p.add_box(Vector3(bx0 + 2.5, fy + 1.6, bz + 0.02), Vector3(bx0 + 4.1, fy + 2.6, bz + 0.05), Color(0.12, 0.7, 0.66, Materials.K_EMISSIVE), Vector2(0.8, 0.8))
	p.add_box(Vector3(bx1 - 6.4, fy + 1.6, bz + 0.02), Vector3(bx1 - 5.0, fy + 2.4, bz + 0.05), Color(0.95, 0.72, 0.1, Materials.K_MATTE))
	var ceil := fy + 3.4
	var cc := Vector3(room.get_center().x, ceil, room.get_center().y)
	p.add_box(cc + Vector3(-0.05, -0.5, -0.05), cc + Vector3(0.05, 0.0, 0.05), Color(0.2, 0.2, 0.2, Materials.K_METAL))
	p.add_box(cc + Vector3(-0.7, -0.56, -0.06), cc + Vector3(0.7, -0.52, 0.06), Color(0.85, 0.85, 0.82, Materials.K_PLASTIC))
	p.add_box(cc + Vector3(-0.06, -0.56, -0.7), cc + Vector3(0.06, -0.52, 0.7), Color(0.85, 0.85, 0.82, Materials.K_PLASTIC))
	for k in 2:
		var lz := bz + 2.5 + k * 4.0
		p.add_box(Vector3(bx0 + 3.0, ceil - 0.04, lz), Vector3(bx1 - 3.0, ceil - 0.01, lz + 0.3), Color(1.0, 0.97, 0.9, Materials.K_EMISSIVE), Vector2(3.0, 3.0))
	# Banquetas e grade de enrolar levantada
	for k in 2:
		var sp := Vector3(bx0 + 4.0 + k * 3.0, fy, cz + 1.3)
		p.add_cylinder(sp, 0.18, 0.18, 0.7, 8, Color(0.15, 0.15, 0.16, Materials.K_METAL))
	var dp := Util.vec2(door.get("pos", [r.get_center().x, r.end.y]))
	var dw := float(door.get("width", 2.0))
	p.add_box(Vector3(dp.x - dw * 0.5 - 0.1, fy + 2.62, r.end.y - 0.05), Vector3(dp.x + dw * 0.5 + 0.1, fy + 3.0, r.end.y + 0.12), Color(0.55, 0.56, 0.57, Materials.K_METAL))
	batcher.box_shape(Vector3((bx0 + bx1) * 0.5, fy + 0.5, cz + 0.3), Vector3(bx1 - bx0 - 4.0, 1.0, 0.6))
	batcher.box_shape(Vector3((bx0 + bx1) * 0.5, fy + 0.45, bz + 0.35), Vector3(bx1 - bx0 - 2.0, 0.9, 0.6))
	batcher.box_shape(Vector3(bx0 + 0.25, fy + 1.1, (bz + 3.6 + room.end.y - 1.2) * 0.5), Vector3(0.4, 2.2, room.end.y - 1.2 - bz - 3.6))
	batcher.box_shape(Vector3(bx1 - 0.25, fy + 1.1, (bz + 3.6 + room.end.y - 1.2) * 0.5), Vector3(0.4, 2.2, room.end.y - 1.2 - bz - 3.6))


static func _furnish_house(layout: CityLayout, batcher: CellBatcher, id: String, r: Rect2, fy: float) -> void:
	var p := batcher.mb("indoor", Vector3(r.get_center().x, fy, r.get_center().y))
	var room := r.grow(-T)
	var x0 := room.position.x
	var x1 := room.end.x
	var z0 := room.position.y
	var z1 := room.end.y
	var K := Materials
	# Colchão no chão, encostado na parede leste
	p.add_box(Vector3(x1 - 1.0, fy, z0 + 1.2), Vector3(x1 - 0.05, fy + 0.22, z0 + 3.2), Color(0.55, 0.62, 0.72, Materials.K_MATTE))
	p.add_box(Vector3(x1 - 0.95, fy + 0.22, z0 + 1.25), Vector3(x1 - 0.1, fy + 0.3, z0 + 1.7), Color(0.9, 0.88, 0.8, Materials.K_MATTE))
	# Mesa e cadeiras de plástico
	var tc := Vector3(x0 + 1.4, fy, z0 + 1.4)
	p.add_box(tc + Vector3(-0.5, 0.72, -0.4), tc + Vector3(0.5, 0.76, 0.4), Color(0.92, 0.92, 0.9, Materials.K_PLASTIC))
	for k in 4:
		var lx := -0.45 if k % 2 == 0 else 0.41
		var lz := -0.35 if k < 2 else 0.31
		p.add_box(tc + Vector3(lx, 0, lz), tc + Vector3(lx + 0.04, 0.72, lz + 0.04), Color(0.92, 0.92, 0.9, Materials.K_PLASTIC))
	for k in 2:
		var cp := tc + Vector3(-0.2 + k * 0.6, 0, 0.75 if k == 0 else -0.8)
		p.add_box(cp + Vector3(-0.22, 0.42, -0.22), cp + Vector3(0.22, 0.46, 0.22), Color(0.85, 0.15, 0.12, Materials.K_PLASTIC))
		p.add_box(cp + Vector3(-0.22, 0.0, -0.22), cp + Vector3(-0.18, 0.42, -0.18), Color(0.85, 0.15, 0.12, Materials.K_PLASTIC))
		p.add_box(cp + Vector3(0.18, 0.0, 0.18), cp + Vector3(0.22, 0.42, 0.22), Color(0.85, 0.15, 0.12, Materials.K_PLASTIC))
	# TV sobre um caixote, estante, ventilador
	p.add_box(Vector3(x0 + 0.1, fy, z1 - 1.5), Vector3(x0 + 0.6, fy + 0.55, z1 - 0.6), Color(0.5, 0.36, 0.22, Materials.K_MATTE))
	p.add_box(Vector3(x0 + 0.2, fy + 0.55, z1 - 1.4), Vector3(x0 + 0.3, fy + 1.05, z1 - 0.7), Color(0.05, 0.05, 0.06, Materials.K_PLASTIC))
	p.add_box(Vector3(x0 + 0.31, fy + 0.6, z1 - 1.35), Vector3(x0 + 0.32, fy + 1.0, z1 - 0.75), Color(0.3, 0.45, 0.7, Materials.K_EMISSIVE), Vector2(0.9, 0.9))
	p.add_box(Vector3(x1 - 0.45, fy, z1 - 2.6), Vector3(x1 - 0.05, fy + 1.8, z1 - 1.0), Color(0.62, 0.5, 0.36, Materials.K_MATTE))
	p.add_cylinder(Vector3(x0 + 2.6, fy, z1 - 0.7), 0.15, 0.12, 1.1, 8, Color(0.9, 0.9, 0.9, Materials.K_PLASTIC))
	p.add_cylinder(Vector3(x0 + 2.6, fy + 1.1, z1 - 0.7), 0.28, 0.28, 0.08, 10, Color(0.2, 0.5, 0.8, Materials.K_PLASTIC))
	# Caixa com os celulares, ao lado do colchão
	var box_pos := Vector3(x1 - 1.6, fy, z0 + 2.9)
	layout.anchors[id + ":box"] = Transform3D(Basis(Vector3.UP, 0.3), box_pos)
	# Lâmpada pendente e varal de roupas
	var lamp := Vector3(room.get_center().x, fy + 2.5, room.get_center().y)
	p.add_box(lamp + Vector3(-0.01, -0.5, -0.01), lamp + Vector3(0.01, 0, 0.01), Color(0.1, 0.1, 0.1, Materials.K_MATTE))
	p.add_box(lamp + Vector3(-0.06, -0.62, -0.06), lamp + Vector3(0.06, -0.5, 0.06), Color(1.0, 0.85, 0.55, Materials.K_EMISSIVE), Vector2(5.0, 3.0))
	for k in 4:
		var cx := x0 + 1.0 + k * 0.6
		var cc := Color.from_hsv(fmod(0.13 + k * 0.29, 1.0), 0.5, 0.8, Materials.K_MATTE)
		p.add_box(Vector3(cx, fy + 1.4, z1 - 0.32), Vector3(cx + 0.45, fy + 2.05, z1 - 0.3), cc)
	batcher.box_shape(Vector3(x1 - 0.52, fy + 0.11, z0 + 2.2), Vector3(0.95, 0.22, 2.0))
	batcher.box_shape(tc + Vector3(0, 0.38, 0), Vector3(1.0, 0.76, 0.8))
	batcher.box_shape(Vector3(x1 - 0.25, fy + 0.9, z1 - 1.8), Vector3(0.4, 1.8, 1.6))
	batcher.box_shape(Vector3(x0 + 0.35, fy + 0.5, z1 - 1.05), Vector3(0.5, 1.0, 0.9))
