class_name YardBuilder
extends RefCounted
## Construções de um pátio murado (YardLayout): galpão aberto de telha ondulada, escritório com
## interior, pórtico amarelo com garra, pilares dos portões, faixa pintada e arame dos muros. Os
## objetos soltos são do YardProps. Entra na camada base do mundo, com colisão.

const C_WIRE := Color(0.5, 0.51, 0.52, Materials.K_METAL)
const C_DARK := Color(0.13, 0.13, 0.14, Materials.K_MATTE)


static func build(layout: CityLayout, batcher: CellBatcher) -> Dictionary:
	var stats := {"patios": 0, "objetos": 0}
	for yard in layout.yards:
		if yard.walled():
			_wall_trim(batcher, yard)
		for w: Dictionary in yard.sheds():
			_warehouse(layout, batcher, yard, w)
		if yard.plan.has("office"):
			_office(layout, batcher, yard)
		if yard.plan.has("crane"):
			_crane(batcher, yard)
		for it: Dictionary in yard.plan.get("items", []):
			YardProps.build(batcher, yard, it)
			if it.has("id"):
				layout.anchors["%s:%s" % [yard.id, it.id]] = Transform3D(Basis(Vector3.UP, deg_to_rad(float(it.get("yaw", 0.0)))),
					yard.to_world(float(it.at[0]), float(it.at[1])))
			stats.objetos += 1
		stats.patios += 1
	return stats


# ------------------------------------------------------------------ muro

static func _wall_trim(b: CellBatcher, yard: YardLayout) -> void:
	var w: Dictionary = yard.plan.wall
	var band := Util.color(String(w.band))
	var uv := Vector2(3.7, MeshBuilder.STYLE_PLAIN)
	var top := yard.ground + float(w.height)
	var half := yard.inner.size * 0.5
	for side: String in YardLayout.SIDES:
		var sd: Dictionary = YardLayout.SIDES[side]
		var out: Vector2 = sd.out
		var a: Vector2 = yard.center + (sd.a as Vector2) * half
		var z: Vector2 = yard.center + (sd.b as Vector2) * half
		var dir := (z - a).normalized()
		for iv in yard._solid_spans(side, a.distance_to(z)):
			var p0 := a + dir * iv.x
			var p1 := a + dir * iv.y
			var c3 := Vector3((p0.x + p1.x) * 0.5, 0, (p0.y + p1.y) * 0.5)
			b.mb("facade", c3).add_wall(p0 + out * 0.008, p1 + out * 0.008, yard.ground, yard.ground + float(w.band_height), yard.ground,
				band, uv, Vector3(out.x, 0, out.y))
			if bool(w.get("wire", false)):
				_wire(b, p0 - out * 0.11, p1 - out * 0.11, top, out)
	# pilares nos vãos dos portões
	for g: Dictionary in yard.gates():
		var out: Vector2 = YardLayout.SIDES[String(g.side)].out
		var along := Vector2(absf(out.y), absf(out.x))
		var c := yard.on_side(String(g.side), float(g.at)) - out * 0.11
		var tall := float(g.width) > 3.0
		var t := YardLayout.PILLAR if tall else 0.26
		var h := float(w.height) + (0.35 if tall else 0.0)
		for s: float in [-1.0, 1.0]:
			var q := c + along * s * (float(g.width) * 0.5 + t * 0.5)
			var center := Vector3(q.x, yard.ground + h * 0.5, q.y)
			var size := Vector3(t, h, t)
			b.mb("prop", center).add_box(center - size * 0.5, center + size * 0.5, YardProps.paint(Util.color(String(w.color)).darkened(0.12), Materials.K_MATTE))
			b.box_shape(center, size)
		if String(g.get("kind", "")) == "vao" and tall:
			pass
		elif tall:
			_gate_track(b, yard, c, along, out, float(g.width))
		else:
			# verga por cima da porta: o muro continua
			var y0 := yard.ground + float(g.height)
			var lintel := Vector3(absf(along.x) * float(g.width) + absf(out.x) * 0.22, top - y0, absf(along.y) * float(g.width) + absf(out.y) * 0.22)
			var lc := Vector3(c.x, (y0 + top) * 0.5, c.y)
			b.mb("prop", lc).add_box(lc - lintel * 0.5, lc + lintel * 0.5, YardProps.paint(Util.color(String(w.color)), Materials.K_MATTE), Vector2.ZERO, true)
			b.box_shape(lc, lintel)


## Trilho no chão do portão de correr.
static func _gate_track(b: CellBatcher, yard: YardLayout, c: Vector2, along: Vector2, out: Vector2, width: float) -> void:
	var q := c - along * width * 0.5 - out * 0.29
	var center := Vector3(q.x, yard.ground + 0.012, q.y)
	var size := Vector3(absf(along.x), 0, absf(along.y)) * width * 2.0 + Vector3(absf(out.x), 0, absf(out.y)) * 0.1 + Vector3(0, 0.024, 0)
	b.mb("prop", center).add_box(center - size * 0.5, center + size * 0.5, C_WIRE.darkened(0.4))


## Hastes inclinadas para fora com três fios.
static func _wire(b: CellBatcher, a: Vector2, z: Vector2, y: float, out: Vector2) -> void:
	var length := a.distance_to(z)
	if length < 1.0:
		return
	var dir := (z - a) / length
	var n := maxi(1, roundi(length / 2.6))
	var o3 := Vector3(out.x, 0, out.y)
	var m := b.mb("wires", Vector3((a.x + z.x) * 0.5, 0, (a.y + z.y) * 0.5))
	for i in n + 1:
		var p := a + dir * length * float(i) / n
		var base := Vector3(p.x, y - 0.05, p.y)
		m.add_tube(base, base + Vector3(0, 0.55, 0) + o3 * 0.26, 0.018, 0.014, 4, C_WIRE)
	for k in 3:
		var f := 0.34 + k * 0.32
		var lift := Vector3(0, 0.55 * f - 0.05, 0) + o3 * 0.26 * f
		m.add_tube(Vector3(a.x, y, a.y) + lift, Vector3(z.x, y, z.y) + lift, 0.007, 0.007, 3, C_WIRE)


# ------------------------------------------------------------------ galpão

## Galpão aberto para o sul ou, com "open": "n", para o norte: base de alvenaria, telha ondulada por cima, tesouras de aço e
## telhado de duas águas com faixas translúcidas.
static func _warehouse(layout: CityLayout, b: CellBatcher, yard: YardLayout, w: Dictionary) -> void:
	var r := yard.rect_of(w.rect)
	var g := yard.ground
	var x0 := r.position.x
	var x1 := r.end.x
	var z0 := r.position.y
	var z1 := r.end.y
	var c3 := Vector3(r.get_center().x, 0, r.get_center().y)
	var m := b.mb("prop_big", c3)
	var f := b.mb("facade", c3)
	var h := float(w.height)
	var base := float(w.base)
	var ridge := h + float(w.rise)
	var zm := (z0 + z1) * 0.5
	var T := 0.2
	var metal := YardProps.paint(Util.color(String(w.color)))
	var rusty := YardProps.paint(Util.color(String(w.color)).lerp(YardProps.RUST, 0.45))
	var uv := Vector2(8.3, MeshBuilder.STYLE_PLAIN)
	var id := Transform3D.IDENTITY
	var way := -1.0 if String(w.get("open", "s")) == "n" else 1.0       # para onde ele abre: 1 sul, −1 norte
	var mouth := z1 if way > 0.0 else z0
	var back := z0 if way > 0.0 else z1
	var sides := [
		[Vector2(x0, back), Vector2(x1, back), Vector3(0, 0, -way)],
		[Vector2(x1, z0), Vector2(x1, z1), Vector3(1, 0, 0)],
		[Vector2(x0, z0), Vector2(x0, z1), Vector3(-1, 0, 0)],
	]
	for s: Array in sides:
		var a: Vector2 = s[0]
		var z: Vector2 = s[1]
		var out: Vector3 = s[2]
		var inn := Vector2(out.x, out.z) * T
		f.add_wall(a, z, g - 0.2, g + base, g, Util.color(String(w.base_color)), uv, out)
		f.add_wall(a - inn, z - inn, g, g + base, g, Util.color(String(w.base_color)).darkened(0.12), uv, -out)
		m.add_quad(Vector3(a.x, g + base, a.y), Vector3(z.x, g + base, z.y), Vector3(z.x - inn.x, g + base, z.y - inn.y), Vector3(a.x - inn.x, g + base, a.y - inn.y),
			Vector3.UP, YardProps.paint(Util.color(String(w.base_color)), Materials.K_MATTE), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		var a3 := Vector3(a.x, g + base, a.y) - out * 0.06
		var z3 := Vector3(z.x, g + base, z.y) - out * 0.06
		YardProps.corrugated(m, id, a3, z3, h - base, out, 0.045, 0.36, metal, rusty)
		YardProps.corrugated(m, id, a3 - out * 0.06, z3 - out * 0.06, h - base, -out, 0.045, 0.36, metal.darkened(0.25), rusty.darkened(0.25))
		var mid := (a + z) * 0.5 - inn * 0.5
		var size := Vector3(absf(z.x - a.x) + absf(inn.x), h + 0.4, absf(z.y - a.y) + absf(inn.y))
		b.box_shape(Vector3(mid.x, g + h * 0.5, mid.y), size)
	# empenas (triângulos do telhado) a leste e oeste
	for sx: float in [-1.0, 1.0]:
		var x := x1 if sx > 0.0 else x0
		for k: float in [1.0, -1.0]:
			m.add_tri(Vector3(x - sx * 0.05, g + h, z0), Vector3(x - sx * 0.05, g + h, z1), Vector3(x - sx * 0.05, g + ridge, zm), Vector3(sx * k, 0, 0),
				metal if k > 0.0 else metal.darkened(0.3), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	_roof(m, x0, x1, z0, z1, g + h, g + ridge, YardProps.paint(Util.color(String(w.roof))))
	b.box_shape(Vector3(c3.x, g + h + float(w.rise) * 0.5, c3.z), Vector3(r.size.x + 0.8, float(w.rise), r.size.y + 0.8))
	# pórticos: pilares na boca do galpão, tesouras e luminárias
	var bays := int(w.bays)
	var steel := Color(0.34, 0.36, 0.38, Materials.K_PLASTIC)
	for i in bays + 1:
		var x := lerpf(x0 + 0.15, x1 - 0.15, float(i) / bays)
		_across(m, x - 0.13, x + 0.13, g, g + h, mouth - way * 0.26, mouth, steel)
		_across(m, x - 0.24, x + 0.24, g, g + 0.35, mouth - way * 0.38, mouth + way * 0.12, Color(0.62, 0.6, 0.55, Materials.K_MATTE))
		b.box_shape(Vector3(x, g + h * 0.5, mouth - way * 0.13), Vector3(0.28, h, 0.28))
		m.add_box(Vector3(x - 0.07, g + h - 0.22, z0 + 0.1), Vector3(x + 0.07, g + h - 0.06, z1 - 0.1), steel, Vector2.ZERO, true)
		for s: float in [-1.0, 1.0]:
			var zr := z0 if s < 0.0 else z1
			m.add_tube(Vector3(x, g + h - 0.1, zr - s * 0.1), Vector3(x, g + ridge - 0.12, zm), 0.07, 0.07, 4, steel)
			for q in 3:
				var t := (q + 1) * 0.25
				var zz := lerpf(zr, zm, t)
				m.add_tube(Vector3(x, g + h - 0.1, zz), Vector3(x, g + h + (ridge - h) * t - 0.12, zz), 0.03, 0.03, 4, steel)
		if i < bays:
			var lx := x + (x1 - x0) / bays * 0.5
			for lz: float in [lerpf(z0, z1, 0.3), lerpf(z0, z1, 0.72)]:
				var y := g + h - 1.25
				m.add_tube(Vector3(lx, g + h - 0.1, lz), Vector3(lx, y + 0.3, lz), 0.012, 0.012, 3, C_DARK)
				m.add_cylinder(Vector3(lx, y, lz), 0.3, 0.08, 0.3, 10, Color(0.2, 0.32, 0.28, Materials.K_PLASTIC))
				m.add_cylinder(Vector3(lx, y - 0.02, lz), 0.2, 0.2, 0.02, 10, Color(1.0, 0.94, 0.8, Materials.K_EMISSIVE), Vector2(5.0, 2.2), true, true)
	_across(m, x0, x1, g + h - 0.18, g + h + 0.06, mouth - way * 0.2, mouth - way * 0.02, steel, true)
	layout.anchors["%s:%s" % [yard.id, w.get("id", "galpao")]] = Transform3D(Basis.IDENTITY, Vector3(c3.x, g, c3.z))


## Caixa de `za` a `zb`, em qualquer ordem: a boca do galpão pode dar para o norte ou para o sul.
static func _across(m: MeshBuilder, xa: float, xb: float, ya: float, yb: float, za: float, zb: float, col: Color, bottom: bool = false) -> void:
	m.add_box(Vector3(xa, ya, minf(za, zb)), Vector3(xb, yb, maxf(za, zb)), col, Vector2.ZERO, bottom)


## Duas águas de telha ondulada com beiral; uma telha translúcida a cada poucas.
static func _roof(m: MeshBuilder, x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, col: Color) -> void:
	var over := 0.45
	var zm := (z0 + z1) * 0.5
	var drop := (y1 - y0) / (zm - z0) * over
	for s: float in [-1.0, 1.0]:
		var ze := (z0 - over) if s < 0.0 else (z1 + over)
		var n := Vector3(0, zm - z0, s * (y1 - y0)).normalized()
		var length := x1 - x0 + over * 2.0
		var sheets := roundi(length / 1.1)
		var step := length / sheets
		for i in sheets:
			var clear := i % 7 == 3
			var c := Color(0.72, 0.75, 0.66, Materials.K_PLASTIC) if clear else col.darkened(0.05 * float((i * 5) % 4))
			for k in 4:
				var xa := x0 - over + (i + k * 0.25) * step
				var xb := xa + step * 0.25
				var ya := 0.03 if k % 2 == 0 else -0.02
				var yb := -0.02 if k % 2 == 0 else 0.03
				var tilt := (n + Vector3(0.35 if k % 2 == 0 else -0.35, 0, 0)).normalized()
				m.add_quad(Vector3(xa, y0 - drop + ya, ze), Vector3(xb, y0 - drop + yb, ze), Vector3(xb, y1 + yb, zm), Vector3(xa, y1 + ya, zm), tilt, c,
					Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
			var xa := x0 - over + i * step
			var under := Color(0.86, 0.88, 0.76, Materials.K_EMISSIVE) if clear else col.darkened(0.45)
			m.add_quad(Vector3(xa, y0 - drop - 0.05, ze), Vector3(xa + step, y0 - drop - 0.05, ze), Vector3(xa + step, y1 - 0.05, zm), Vector3(xa, y1 - 0.05, zm), -n, under,
				Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2(0.0, 0.9) if clear else Vector2.ZERO)
	m.add_box(Vector3(x0 - over, y1 - 0.02, zm - 0.2), Vector3(x1 + over, y1 + 0.06, zm + 0.2), col.darkened(0.2))


# ------------------------------------------------------------------ escritório

static func _office(layout: CityLayout, b: CellBatcher, yard: YardLayout) -> void:
	var o: Dictionary = yard.plan.office
	var r := yard.rect_of(o.rect)
	var g := yard.ground
	var oid := String(o.id)
	var d: Dictionary = o.door
	var door := {"id": String(d.id), "side": "south", "pos": [yard.center.x + float(d.at), r.end.y], "width": float(d.width),
		"height": float(d.height), "color": String(d.color), "label": String(d.label), "locked": bool(d.get("locked", false))}
	InteriorBuilder.build_room(layout, b, oid, r, g, 2.7, 3.15, door, Util.color(String(o.color)), Color(0.83, 0.84, 0.78))
	var m := b.mb("prop", Vector3(r.get_center().x, g, r.get_center().y))
	# rodapé pintado, laje com beiral, aparelho de ar e janela gradeada
	var top := g + 3.15
	m.add_box(Vector3(r.position.x - 0.3, top, r.position.y - 0.3), Vector3(r.end.x + 0.3, top + 0.16, r.end.y + 0.55), Color(0.6, 0.58, 0.53, Materials.K_MATTE), Vector2.ZERO, true)
	var win: Dictionary = o.window
	var wx := yard.center.x + float(win.at)
	var wh := float(win.height)
	var ww := float(win.width)
	var z := r.end.y
	m.add_box(Vector3(wx - ww * 0.5 - 0.07, g + 1.03, z - 0.01), Vector3(wx + ww * 0.5 + 0.07, g + 1.17 + wh, z + 0.05), Color(0.36, 0.42, 0.45, Materials.K_PLASTIC))
	m.add_box(Vector3(wx - ww * 0.5, g + 1.1, z + 0.02), Vector3(wx + ww * 0.5, g + 1.1 + wh, z + 0.06), Color(0.42, 0.5, 0.55, Materials.K_GLASS))
	for k in 7:
		var bx := wx - ww * 0.5 + (k + 0.5) * ww / 7.0
		m.add_box(Vector3(bx - 0.012, g + 1.1, z + 0.09), Vector3(bx + 0.012, g + 1.1 + wh, z + 0.115), C_DARK)
	for y: float in [1.32, 1.98]:
		m.add_box(Vector3(wx - ww * 0.5 - 0.05, g + y, z + 0.08), Vector3(wx + ww * 0.5 + 0.05, g + y + 0.03, z + 0.125), C_DARK)
	m.add_box(Vector3(r.end.x, g + 1.9, r.position.y + 1.6), Vector3(r.end.x + 0.35, g + 2.35, r.position.y + 2.4), Color(0.82, 0.82, 0.78, Materials.K_PLASTIC))
	layout.signs.append({"text": String(o.sign), "pos": Vector3(yard.center.x + float(d.at), g + 2.62, z + 0.03), "yaw": PI, "width": 1.9, "height": 0.3,
		"color": Color(0.95, 0.94, 0.88), "bg": Color(0.2, 0.3, 0.27), "kind": "street"})
	_furnish_office(layout, b, oid, r, g + 0.01, wx, ww, wh)


## Mesa com o caderno, rádio na estante, mural de papéis, arquivo e cofre.
static func _furnish_office(layout: CityLayout, b: CellBatcher, oid: String, r: Rect2, fy: float, wx: float, ww: float, wh: float) -> void:
	var p := b.mb("indoor", Vector3(r.get_center().x, fy, r.get_center().y))
	var x0 := r.position.x + InteriorBuilder.T
	var x1 := r.end.x - InteriorBuilder.T
	var z0 := r.position.y + InteriorBuilder.T
	var z1 := r.end.y - InteriorBuilder.T
	var wood := Color(0.42, 0.3, 0.2, Materials.K_MATTE)
	var gray := Color(0.52, 0.55, 0.55, Materials.K_PLASTIC)
	# claridade da janela por dentro
	p.add_box(Vector3(wx - ww * 0.5, fy + 1.1, z1 - 0.02), Vector3(wx + ww * 0.5, fy + 1.1 + wh, z1), Color(0.78, 0.86, 0.9, Materials.K_EMISSIVE), Vector2(0.05, 1.5))
	for k in 6:
		var bx := wx - ww * 0.5 + (k + 0.5) * ww / 6.0
		p.add_box(Vector3(bx - 0.015, fy + 1.1, z1 - 0.05), Vector3(bx + 0.015, fy + 1.1 + wh, z1 - 0.02), C_DARK)
	# mesa em L virada para a porta
	var dx := x0 + 4.4
	p.add_box(Vector3(dx, fy + 0.72, z0 + 1.35), Vector3(dx + 2.1, fy + 0.77, z0 + 2.15), wood)
	p.add_box(Vector3(dx + 0.05, fy, z0 + 1.4), Vector3(dx + 0.55, fy + 0.72, z0 + 2.1), wood.darkened(0.2))
	p.add_box(Vector3(dx + 1.55, fy, z0 + 1.4), Vector3(dx + 2.05, fy + 0.72, z0 + 2.1), wood.darkened(0.2))
	p.add_box(Vector3(dx + 0.12, fy + 0.77, z0 + 1.45), Vector3(dx + 0.62, fy + 0.79, z0 + 1.8), Color(0.88, 0.87, 0.8, Materials.K_MATTE))
	p.add_box(Vector3(dx + 1.72, fy + 0.77, z0 + 1.5), Vector3(dx + 1.95, fy + 0.93, z0 + 1.74), Color(0.7, 0.72, 0.74, Materials.K_PLASTIC))
	# cadeira atrás e duas na frente
	for ch: Array in [[dx + 1.05, z0 + 0.8, 1.0], [dx + 0.5, z0 + 2.95, -1.0], [dx + 1.6, z0 + 2.95, -1.0]]:
		var cx: float = ch[0]
		var cz: float = ch[1]
		var back: float = ch[2]
		p.add_box(Vector3(cx - 0.23, fy + 0.42, cz - 0.23), Vector3(cx + 0.23, fy + 0.47, cz + 0.23), Color(0.16, 0.2, 0.24, Materials.K_PLASTIC))
		p.add_box(Vector3(cx - 0.22, fy + 0.47, cz - back * 0.24 - 0.02), Vector3(cx + 0.22, fy + 0.92, cz - back * 0.24 + 0.02), Color(0.16, 0.2, 0.24, Materials.K_PLASTIC))
		for sx: float in [-0.2, 0.17]:
			for sz: float in [-0.2, 0.17]:
				p.add_box(Vector3(cx + sx, fy, cz + sz), Vector3(cx + sx + 0.03, fy + 0.42, cz + sz + 0.03), C_DARK)
	# estante do rádio, arquivos de aço e cofre
	p.add_box(Vector3(x1 - 0.46, fy, z0 + 0.4), Vector3(x1 - 0.02, fy + 1.0, z0 + 2.0), wood.darkened(0.1))
	for k in 3:
		p.add_box(Vector3(x0 + 0.05 + k * 0.5, fy, z0 + 0.03), Vector3(x0 + 0.51 + k * 0.5, fy + 1.32, z0 + 0.6), gray.darkened(0.05 * k))
		for q in 4:
			p.add_box(Vector3(x0 + 0.18 + k * 0.5, fy + 0.2 + q * 0.31, z0 + 0.6), Vector3(x0 + 0.38 + k * 0.5, fy + 0.23 + q * 0.31, z0 + 0.63), C_DARK)
	p.add_box(Vector3(x0 + 0.08, fy, z0 + 2.7), Vector3(x0 + 0.62, fy + 0.62, z0 + 3.3), Color(0.16, 0.18, 0.2, Materials.K_METAL))
	p.add_box(Vector3(x0 + 0.62, fy + 0.26, z0 + 2.95), Vector3(x0 + 0.66, fy + 0.36, z0 + 3.05), Color(0.75, 0.75, 0.7, Materials.K_METAL))
	# mural na parede do fundo, calendário e luminária
	p.add_box(Vector3(x0 + 2.0, fy + 1.05, z0), Vector3(x0 + 3.7, fy + 2.05, z0 + 0.03), Color(0.68, 0.52, 0.34, Materials.K_MATTE))
	for k in 9:
		var qx := x0 + 2.1 + (k % 5) * 0.32
		var qy := fy + 1.16 + float(k / 5) * 0.44
		var c := Color(0.92, 0.91, 0.86, Materials.K_MATTE) if k % 3 != 1 else Color(0.95, 0.86, 0.5, Materials.K_MATTE)
		p.add_box(Vector3(qx, qy, z0 + 0.03), Vector3(qx + 0.21 + 0.04 * float(k % 2), qy + 0.3 - 0.05 * float(k % 3), z0 + 0.036), c)
	p.add_box(Vector3(dx + 0.8, fy + 1.4, z0), Vector3(dx + 1.25, fy + 1.98, z0 + 0.012), Color(0.86, 0.3, 0.22, Materials.K_MATTE))
	p.add_box(Vector3(dx + 0.84, fy + 1.43, z0 + 0.012), Vector3(dx + 1.21, fy + 1.7, z0 + 0.016), Color(0.94, 0.94, 0.9, Materials.K_MATTE))
	var ly := fy + 2.68
	p.add_box(Vector3(r.get_center().x - 0.7, ly - 0.06, r.get_center().y - 0.1), Vector3(r.get_center().x + 0.7, ly - 0.02, r.get_center().y + 0.1),
		Color(1.0, 0.98, 0.92, Materials.K_EMISSIVE), Vector2(3.0, 2.4), true)
	b.box_shape(Vector3(dx + 1.05, fy + 0.385, z0 + 1.75), Vector3(2.1, 0.77, 0.8))
	b.box_shape(Vector3(x1 - 0.24, fy + 0.5, z0 + 1.2), Vector3(0.44, 1.0, 1.6))
	b.box_shape(Vector3(x0 + 0.78, fy + 0.66, z0 + 0.32), Vector3(1.5, 1.32, 0.6))
	b.box_shape(Vector3(x0 + 0.35, fy + 0.31, z0 + 3.0), Vector3(0.56, 0.62, 0.62))
	layout.anchors[oid + ":mesa"] = Transform3D(Basis(Vector3.UP, 0.15), Vector3(dx + 1.05, fy + 0.77, z0 + 1.75))
	layout.anchors[oid + ":radio"] = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x1 - 0.26, fy + 1.0, z0 + 1.2))
	layout.anchors[oid + ":mural"] = Transform3D(Basis(Vector3.UP, PI), Vector3(x0 + 2.85, fy + 1.32, z0 + 0.05))


# ------------------------------------------------------------------ pórtico

## Pórtico rolante sobre a sucata: dois cavaletes, viga dupla, carrinho e garra pendurada.
static func _crane(b: CellBatcher, yard: YardLayout) -> void:
	var c: Dictionary = yard.plan.crane
	var a := yard.to_world(float(c.from[0]), float(c.from[1]))
	var z := yard.to_world(float(c.to[0]), float(c.to[1]))
	var h := float(c.height)
	var sp := float(c.spread)
	var col := YardProps.paint(Util.color(String(c.color)))
	var worn := YardProps.paint(Util.color(String(c.color)).lerp(YardProps.RUST, 0.45))
	var dir := (z - a).normalized()
	var side := Vector3(-dir.z, 0, dir.x)
	var mid := (a + z) * 0.5
	var m := b.mb("prop_big", mid)
	var up := Vector3(0, h, 0)
	for e: Vector3 in [a, z]:
		for s: float in [-1.0, 1.0]:
			var foot := e + side * s * sp
			m.add_tube(foot + Vector3(0, 0.3, 0), e + side * s * 0.55 + up, 0.17, 0.15, 6, col)
			m.add_box(foot - Vector3(0.35, 0, 0.35), foot + Vector3(0.35, 0.36, 0.35), Color(0.25, 0.25, 0.26, Materials.K_METAL))
			b.box_shape(foot + Vector3(0, 0.9, 0), Vector3(0.6, 1.8, 0.6))
			b.cylinder_shape(foot.lerp(e, 0.2) + Vector3(0, 0.0, 0), 0.24, 2.6)
		m.add_tube(e + side * sp * 0.62 + up * 0.42, e - side * sp * 0.62 + up * 0.42, 0.08, 0.08, 5, worn)
	for s: float in [-1.0, 1.0]:
		var o := side * s * 0.5 + up
		var beam := Transform3D(Basis(dir, Vector3.UP, dir.cross(Vector3.UP)), mid + o)
		m.add_box_xf(beam, Vector3(a.distance_to(z) + 1.6, 0.5, 0.24), col)
	for k in 9:
		var q := a.lerp(z, (k + 0.5) / 9.0) + up
		m.add_box_xf(Transform3D(Basis(dir, Vector3.UP, dir.cross(Vector3.UP)), q), Vector3(0.12, 0.2, 1.0), worn)
	var t := a.lerp(z, float(c.trolley)) + up
	var tb := Basis(dir, Vector3.UP, dir.cross(Vector3.UP))
	m.add_box_xf(Transform3D(tb, t + Vector3(0, 0.42, 0)), Vector3(1.6, 0.55, 1.3), Color(0.3, 0.31, 0.33, Materials.K_PLASTIC))
	var hook := t - Vector3(0, float(c.drop), 0)
	for s: float in [-0.25, 0.25]:
		m.add_tube(t + dir * s, hook + dir * s * 0.6, 0.018, 0.018, 4, C_DARK)
	m.add_box_xf(Transform3D(tb, hook), Vector3(0.5, 0.36, 0.4), worn)
	# garra de cinco dedos, entreaberta
	for k in 5:
		var an := TAU * k / 5.0
		var o := Vector3(cos(an), 0, sin(an))
		m.add_tube(hook + o * 0.18 - Vector3(0, 0.16, 0), hook + o * 0.85 - Vector3(0, 0.62, 0), 0.07, 0.06, 5, worn)
		m.add_tube(hook + o * 0.85 - Vector3(0, 0.62, 0), hook + o * 0.62 - Vector3(0, 1.35, 0), 0.06, 0.02, 5, Color(0.3, 0.3, 0.31, Materials.K_METAL))
