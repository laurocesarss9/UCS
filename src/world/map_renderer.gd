class_name MapRenderer
extends RefCounted
## Desenha o mapa 2D (minimapa e mapa da cidade) a partir do layout, na CPU, sem depender do
## renderizador 3D — funciona igual em PC, mobile, web e em modo headless (testes).

const C_WATER_DEEP := Color("#12324A")
const C_WATER := Color("#1B4F6B")
const C_SAND := Color("#CDBB8E")
const C_FOREST := Color("#2E4A2B")
const C_FAVELA := Color("#5E5144")
const C_ROCK := Color("#6E6A64")
const C_URBAN := Color("#2A2F35")
const C_ROAD := Color("#4A5058")
const C_ROAD_MAIN := Color("#5E646C")
const C_SIDEWALK := Color("#3B4148")
const C_PLAZA := Color("#4E5A4A")
const C_BUILDING := Color("#8E8B85")
const C_HOUSE := Color("#A57C5F")
const C_PATH := Color("#D8C79C")
const C_CALCADAO := Color("#B9B3A6")


static func render(layout: CityLayout, px_per_m: float = 1.0, debug: bool = false) -> Image:
	var b := layout.bounds
	var w := maxi(16, int(b.size.x * px_per_m))
	var h := maxi(16, int(b.size.y * px_per_m))
	var img := _terrain_layer(layout, w, h)
	var tf := func(x: float, z: float) -> Vector2i:
		return Vector2i(int((x - b.position.x) * px_per_m), int((z - b.position.y) * px_per_m))
	var fill := func(r: Rect2, c: Color) -> void:
		var p0: Vector2i = tf.call(r.position.x, r.position.y)
		var p1: Vector2i = tf.call(r.end.x, r.end.y)
		var rr := Rect2i(p0, (p1 - p0).max(Vector2i.ONE)).intersection(Rect2i(0, 0, w, h))
		if rr.size.x > 0 and rr.size.y > 0:
			img.fill_rect(rr, c)

	# Orla
	var co := layout.coast
	if not co.is_empty():
		var xr: Array = co.get("x_range", [-600, 600])
		var az: Array = co.get("avenue_z", [196, 220])
		var mz: Array = co.get("median_z", [205, 211])
		var cz: Array = co.get("calcadao_z", [220, 230])
		var x0 := float(xr[0])
		var x1 := float(xr[1])
		fill.call(Rect2(x0, float(az[0]), x1 - x0, float(az[1]) - float(az[0])), C_ROAD_MAIN)
		fill.call(Rect2(x0, float(mz[0]), x1 - x0, float(mz[1]) - float(mz[0])), C_SIDEWALK)
		fill.call(Rect2(x0, float(cz[0]), x1 - x0, float(cz[1]) - float(cz[0])), C_CALCADAO)
	# Quadras (calçadas) e ruas
	for blk in layout.blocks:
		if not blk.city:
			continue
		var col := C_SIDEWALK
		if blk.special in ["praca", "praca_small"]:
			col = C_PLAZA
		fill.call(blk.rect, col)
		if blk.special == "base":
			fill.call(blk.inner, C_SIDEWALK.lightened(0.08))
	for rd in layout.roads:
		fill.call(rd.rect, C_ROAD_MAIN if float(rd.width) >= 16.0 else C_ROAD)
	# Edificações (tom pela altura)
	for lot in layout.lots:
		if lot.get("collision_only", false) and lot.get("special_id", "") != "igreja":
			continue
		var t := clampf(float(lot.height) / 60.0, 0.0, 1.0)
		var c := C_BUILDING.lerp(Color("#C9C4BA"), t)
		if lot.get("special_id", "") != "":
			c = Color("#D7B45A") if lot.special_id in ["loja_conecta", "base_predio"] else c.lightened(0.1)
		fill.call((lot.rect as Rect2).grow(-0.4), c)
	# Quadras com plano: muro, piso e construções
	for y in layout.yards:
		if y.walled():
			fill.call(y.inner, C_BUILDING.darkened(0.25))
			fill.call(y.inner.grow(-0.8), C_SIDEWALK.darkened(0.12))
		elif y.plan.has("map"):
			fill.call(y.inner, Util.color(String(y.plan.map)))
		for s in y.shapes:
			fill.call(s.rect, s.color)
	# Comunidade: caminhos e casas
	if layout.favela != null:
		for p in layout.favela.paths:
			var pts: PackedVector3Array = p.points
			var r := maxf(float(p.width) * 0.5, 0.8)
			for i in range(0, pts.size(), 1):
				fill.call(Rect2(pts[i].x - r, pts[i].z - r, r * 2.0, r * 2.0), C_PATH)
		for hs in layout.favela.houses:
			var s: Vector2 = hs.size
			var hc: Vector2 = hs.center
			var e := minf(s.x, s.y) * 0.5
			var c := C_HOUSE.lerp(Color("#C9A27E"), clampf(float(hs.floors) / 5.0, 0.0, 1.0))
			if hs.special_id != "":
				c = Color("#5FB3D9")
			fill.call(Rect2(hc.x - e, hc.y - e, e * 2.0, e * 2.0), c)
	if debug:
		for lamp in layout.lamps:
			var p: Vector3 = lamp.pos
			fill.call(Rect2(p.x - 0.6, p.z - 0.6, 1.2, 1.2), Color(1.0, 0.9, 0.5))
		for tr in layout.trees:
			var p: Vector3 = tr.pos
			fill.call(Rect2(p.x - 1.2, p.z - 1.2, 2.4, 2.4), Color(0.3, 0.7, 0.3))
		for car in layout.cars:
			var p: Vector3 = car.pos
			fill.call(Rect2(p.x - 1.0, p.z - 1.0, 2.0, 2.0), Color(0.9, 0.3, 0.9) if car.kind == "viatura" else Color(0.75, 0.75, 0.9))
		for pr in layout.props:
			var p: Vector3 = pr.pos
			fill.call(Rect2(p.x - 0.8, p.z - 0.8, 1.6, 1.6), Color(1, 0.55, 0.1))
		for poi in layout.pois:
			var p: Vector3 = poi.position
			fill.call(Rect2(p.x - 2.5, p.z - 2.5, 5, 5), Color(1, 0.1, 0.1))
		for n in layout.npcs:
			var p: Vector3 = n.position
			fill.call(Rect2(p.x - 1.5, p.z - 1.5, 3, 3), Color(0.1, 0.5, 1))
		for ev in layout.evidence:
			if ev.has("position"):
				var p: Vector3 = ev.position
				fill.call(Rect2(p.x - 1.5, p.z - 1.5, 3, 3), Color(1, 1, 0))
		var sp := layout.player_spawn
		fill.call(Rect2(sp.x - 2, sp.z - 2, 4, 4), Color(0, 1, 0))
	return img


## Camada de relevo: água, areia, mata, chão de comunidade e rocha, com sombreamento.
static func _terrain_layer(layout: CityLayout, w: int, h: int) -> Image:
	var b := layout.bounds
	var step := 4.0
	var lw := int(ceil(b.size.x / step)) + 1
	var lh := int(ceil(b.size.y / step)) + 1
	var heights := PackedFloat32Array()
	heights.resize(lw * lh)
	for j in lh:
		for i in lw:
			heights[j * lw + i] = layout.terrain.height(b.position.x + i * step, b.position.y + j * step)
	var low := Image.create(lw, lh, false, Image.FORMAT_RGBA8)
	var light := Vector3(-0.55, 0.75, -0.35).normalized()
	var wl := layout.water_level
	for j in lh:
		for i in lw:
			var x := b.position.x + i * step
			var z := b.position.y + j * step
			var hh := heights[j * lw + i]
			var c: Color
			if hh < wl - 0.02:
				c = C_WATER.lerp(C_WATER_DEEP, clampf((wl - hh) / 7.0, 0.0, 1.0))
			else:
				var hx := heights[j * lw + mini(i + 1, lw - 1)] - heights[j * lw + maxi(i - 1, 0)]
				var hz := heights[mini(j + 1, lh - 1) * lw + i] - heights[maxi(j - 1, 0) * lw + i]
				var n := Vector3(-hx, 2.0 * step, -hz).normalized()
				var shade := clampf(0.55 + 0.6 * n.dot(light), 0.35, 1.25)
				if z > layout.terrain.sand_z and hh < 0.5:
					c = C_SAND
				elif hh > 0.4:
					if layout.terrain.rock_amount(x, z) > 0.5 or n.y < 0.72:
						c = C_ROCK
					elif layout.favela != null and layout.favela.in_zone(x, z):
						c = C_FAVELA
					else:
						c = C_FOREST
				else:
					c = C_URBAN
				c = Color(c.r * shade, c.g * shade, c.b * shade, 1.0)
			low.set_pixel(i, j, c)
	low.resize(w, h, Image.INTERPOLATE_BILINEAR)
	return low
