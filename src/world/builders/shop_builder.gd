class_name ShopBuilder
extends RefCounted
## Lojas com interior (dados em ShopLayout).
##  - build_shell (camada base): o prédio do lote sem a face da loja, a face refeita com o vão da
##    porta (o térreo leva o horário da loja para o shader da fachada), a sala (paredes internas,
##    batentes, piso de lajota, teto) e a colisão do prédio com a sala vazada.
##  - furnish (camada de detalhe, roda na thread do streaming): mobília de cada modelo.
##      padaria: balcão com vitrine, prateleira de pães, máquina de café, geladeira, cardápio;
##      botequim: balcão comprido com banquetas, garrafas, estufa, chopeira, TV, mesas de metal;
##      farmácia: balcão com caixas, prateleiras, gôndolas, balança e a cruz verde na fachada;
##      barbearia e lojas de roupa: em StyleShops.
##  - spots: onde fica quem trabalha e onde fica a clientela (rotina da cidade).
## Coordenadas locais da sala (ShopLayout.frame): x ao longo da frente, y para cima, z para dentro.

const T := ShopLayout.T
const K_MATTE := Materials.K_MATTE
const K_PLASTIC := Materials.K_PLASTIC
const K_PAINT := Materials.K_PAINT
const K_METAL := Materials.K_METAL
const K_GLASS := Materials.K_GLASS
const K_EMISSIVE := Materials.K_EMISSIVE

const INNER := {"padaria": Color(0.95, 0.91, 0.82), "botequim": Color(0.86, 0.9, 0.82), "farmacia": Color(0.96, 0.97, 0.97),
	"barbearia": Color(0.93, 0.94, 0.9), "brecho": Color(0.92, 0.85, 0.72), "surf": Color(0.84, 0.93, 0.95), "alfaiataria": Color(0.88, 0.84, 0.76)}
## Piso: cor da lajota e xadrez (1) ou liso (0).
const FLOOR := {"padaria": [Color(0.84, 0.78, 0.66), 0.0], "botequim": [Color(0.6, 0.23, 0.15), 1.0],
	"farmacia": [Color(0.9, 0.9, 0.88), 0.0], "barbearia": [Color(0.84, 0.84, 0.82), 1.0], "brecho": [Color(0.62, 0.43, 0.3), 0.0],
	"surf": [Color(0.86, 0.8, 0.68), 0.0], "alfaiataria": [Color(0.55, 0.38, 0.27), 1.0]}
const TILES := {"padaria": [Color(0.96, 0.95, 0.9), 1.3], "botequim": [Color(0.3, 0.55, 0.42), 1.5],
	"farmacia": [Color(0.93, 0.96, 0.97), 1.2], "barbearia": [Color(0.9, 0.94, 0.93), 1.0], "brecho": [Color(0.52, 0.37, 0.26), 0.8],
	"surf": [Color(0.24, 0.56, 0.7), 0.6], "alfaiataria": [Color(0.3, 0.19, 0.13), 1.0]}
const LIGHT := {"padaria": Color(1.0, 0.93, 0.8), "botequim": Color(1.0, 0.84, 0.6), "farmacia": Color(0.92, 0.97, 1.0),
	"barbearia": Color(1.0, 0.96, 0.88), "brecho": Color(1.0, 0.88, 0.68), "surf": Color(1.0, 0.97, 0.9), "alfaiataria": Color(1.0, 0.9, 0.74)}


## Pincel no referencial da sala: caixas, cilindros, bolinhas, colisão e letreiros.
class R:
	var fr: Transform3D
	var m: MeshBuilder
	var b: CellBatcher
	## Malha de fora da loja (fachada): alcance normal de objetos.
	var ext: MeshBuilder

	func _init(frame: Transform3D, mb: MeshBuilder, batcher: CellBatcher) -> void:
		fr = frame
		m = mb
		b = batcher
		ext = batcher.mb("prop", frame.origin)

	func ext_box(mn: Vector3, mx: Vector3, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
		var p := fr * mn
		var q := fr * mx
		ext.add_box(p.min(q), p.max(q), col, uv2)

	func box(mn: Vector3, mx: Vector3, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
		var p := fr * mn
		var q := fr * mx
		m.add_box(p.min(q), p.max(q), col, uv2)

	func solid(mn: Vector3, mx: Vector3) -> void:
		var p := fr * mn
		var q := fr * mx
		var lo := p.min(q)
		var hi := p.max(q)
		b.box_shape((lo + hi) * 0.5, hi - lo)

	## Caixa com colisão.
	func block(mn: Vector3, mx: Vector3, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
		box(mn, mx, col, uv2)
		solid(mn, mx)

	func cyl(base: Vector3, r0: float, r1: float, h: float, seg: int, col: Color, uv2: Vector2 = Vector2.ZERO) -> void:
		m.add_cylinder(fr * base, r0, r1, h, seg, col, uv2, true)

	func blob(c: Vector3, s: Vector3, col: Color) -> void:
		m.add_mesh_arrays(PropBuilder.small_sphere_arrays(), Transform3D(fr.basis * Basis.from_scale(s), fr * c), col)

	## Só a frente e o topo de uma caixa encostada (produtos em prateleira): facing local.
	func front(mn: Vector3, mx: Vector3, col: Color, facing: Vector3) -> void:
		var n := fr.basis * facing
		var a: Vector3
		var b2: Vector3
		if absf(facing.z) > 0.5:
			var z := mn.z if facing.z < 0.0 else mx.z
			a = Vector3(mn.x, mn.y, z)
			b2 = Vector3(mx.x, mn.y, z)
		else:
			var x := mn.x if facing.x < 0.0 else mx.x
			a = Vector3(x, mn.y, mn.z)
			b2 = Vector3(x, mn.y, mx.z)
		var up := Vector3(0, mx.y - mn.y, 0)
		m.add_quad(fr * a, fr * b2, fr * (b2 + up), fr * (a + up), n, col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO,
			Vector2.ZERO, Vector2.ZERO)
		m.add_quad(fr * Vector3(mn.x, mx.y, mn.z), fr * Vector3(mx.x, mx.y, mn.z), fr * Vector3(mx.x, mx.y, mx.z),
			fr * Vector3(mn.x, mx.y, mx.z), Vector3.UP, col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)

	## Painel de luz no teto (emissivo: energia à noite, de dia).
	func light(x0: float, z0: float, x1: float, z1: float, y: float, col: Color) -> void:
		box(Vector3(x0, y - 0.05, z0), Vector3(x1, y, z1), Color(col.r, col.g, col.b, K_EMISSIVE), Vector2(2.4, 1.8))

	## Letreiro (Label3D no commit da célula): pos na superfície, facing para onde a face aponta.
	func sign(text: String, pos: Vector3, facing: Vector3, w: float, h: float, color: Color, bg: Color) -> void:
		b.add_sign({"text": text, "pos": fr * pos, "yaw": CityLayout.yaw_from_dir(fr.basis * facing), "width": w,
			"height": h, "color": color, "bg": bg, "kind": "street"})

	## Banqueta de bar (assento redondo, coluna e base).
	func stool(x: float, z: float, h: float, col: Color) -> void:
		cyl(Vector3(x, 0.0, z), 0.2, 0.2, 0.03, 8, Color(0.2, 0.2, 0.21, K_METAL))
		cyl(Vector3(x, 0.03, z), 0.03, 0.03, h - 0.08, 4, Color(0.6, 0.6, 0.6, K_METAL))
		cyl(Vector3(x, h - 0.06, z), 0.18, 0.18, 0.06, 8, col)
		b.cylinder_shape(fr * Vector3(x, 0.0, z), 0.2, h)


# ------------------------------------------------------------------ dados

## Semente negativa que leva o horário da loja para o shader da fachada (ver facade.gdshader).
static func hours_seed(shop: Dictionary) -> float:
	var o := 0 if shop.get("always", false) else int(round(float(shop.open_h) * 2.0))
	var c := 48 if shop.get("always", false) else int(round(float(shop.close_h) * 2.0))
	var cool := 1 if shop.kind == "farmacia" else 0
	return -(1.0 + cool * 4096 + o * 64 + c)


## Medidas internas de cada modelo, comuns à mobília e aos pontos de clientela.
static func dims(shop: Dictionary) -> Dictionary:
	var hw: float = shop.hw
	var d: float = shop.depth
	match String(shop.kind):
		"padaria":
			var zc := clampf(d * 0.5, 3.2, 4.6)
			return {"zc": zc, "cx0": -hw + 0.6, "cx1": hw - 1.6}
		"botequim":
			return {"xb": hw - 2.0, "z0": 1.3, "z1": d - 1.1}
		_:
			var zc := clampf(d - 2.4, 2.6, d - 1.6)
			return {"zc": zc, "gx": [-1.6, 1.6] if hw >= 4.0 else [0.0], "g1": zc - 1.0}


## Pontos de trabalho e de clientela: {"work": ponto, "spots": [ponto, ...]}, com
## ponto = [posição, yaw, pose, trajeto]. O trajeto (mundo) sai da soleira da porta e contorna o
## balcão e as gôndolas até o ponto (o último item é o próprio ponto).
static func spots(shop: Dictionary) -> Dictionary:
	var fr := ShopLayout.frame(shop)
	var hw: float = shop.hw
	var d: float = shop.depth
	var dm := dims(shop)
	var out := {"work": [], "spots": []}
	# local: x ao longo da fachada, z para dentro (a partir da parede da frente)
	var put := func(x: float, z: float, face: Vector3, pose: String, via: Array) -> Array:
		var route := PackedVector3Array([fr * Vector3(0.0, 0.0, 0.0), fr * Vector3(0.0, 0.0, 0.7)])
		for w: Vector2 in via:
			route.append(fr * Vector3(w.x, 0.0, w.y))
		route.append(fr * Vector3(x, 0.0, z))
		return [fr * Vector3(x, 0.0, z), CityLayout.yaw_from_dir(fr.basis * face), pose, route]
	if shop.kind in ShopLayout.STYLE:
		return StyleShops.spots(shop, put)
	match String(shop.kind):
		"padaria":
			# atrás do balcão pela passagem da direita (entre o balcão e a geladeira)
			var zc: float = dm.zc
			var gx := hw - 1.15
			out.work = put.call(-0.4, zc + 1.15, Vector3.FORWARD, "stand", [Vector2(gx, 1.4), Vector2(gx, zc + 1.15)])
			out.spots = [put.call(-1.0, zc - 0.55, Vector3.BACK, "stand", []), put.call(0.7, zc - 0.55, Vector3.BACK, "stand", []),
				put.call(-hw + 0.8, 1.3, Vector3.LEFT, "stand", [])]
		"botequim":
			# atrás do balcão pela frente (o balcão começa a 1,3 m da parede); clientes no balcão e nas mesas
			var xb: float = dm.xb
			var mid := (float(dm.z0) + float(dm.z1)) * 0.5
			out.work = put.call(hw - 0.85, mid, Vector3.LEFT, "stand", [Vector2(hw - 0.85, 0.75)])
			var z := float(dm.z0) + 0.6
			while z < float(dm.z1) - 0.2:
				out.spots.append(put.call(xb - 0.75, z, Vector3.RIGHT, "stand", []))
				z += 0.85
			var tx := (-hw + xb - 0.9) * 0.5
			if xb - 0.9 - (-hw) >= 2.0:
				var aisle := (tx + 0.82 + xb - 0.62) * 0.5
				var tz := 1.9
				while tz < d - 1.3:
					out.spots.append(put.call(tx + 0.62, tz, Vector3.LEFT, "sit", [Vector2(aisle, tz)]))
					out.spots.append(put.call(tx, tz - 0.62, Vector3.BACK, "sit", [Vector2(aisle, tz - 0.62)]))
					tz += 2.0
		_:
			# farmácia: atrás do balcão pelo corredor da direita (ao lado da prateleira lateral e depois
			# rente à parede, onde o balcão termina)
			var zc: float = dm.zc
			out.work = put.call(0.0, zc + 1.0, Vector3.FORWARD, "stand", [Vector2(hw - 0.7, 0.8), Vector2(hw - 0.7, zc - 0.35),
				Vector2(hw - 0.42, zc + 0.3), Vector2(hw - 0.42, zc + 1.0)])
			var gx: Array = dm.gx                       # sala estreita: uma gôndola só, no meio, e se passa ao lado dela
			var by := func(x: float) -> Array: return [Vector2(x, 0.9)] if gx.size() == 1 else []
			out.spots = [put.call(-0.9, zc - 0.55, Vector3.BACK, "stand", by.call(-1.0)), put.call(0.9, zc - 0.55, Vector3.BACK, "stand", by.call(1.0))]
			if float(dm.g1) - 1.6 >= 1.2:
				out.spots.append(put.call(float(gx[0]) + 0.75, (1.6 + float(dm.g1)) * 0.5, Vector3.LEFT, "stand", by.call(1.0)))
	return out


# ------------------------------------------------------------------ casca (camada base)

static func build_shell(batcher: CellBatcher, lot: Dictionary, shop: Dictionary) -> void:
	var face: Dictionary = shop.face
	var side_bit := {"south": 1, "east": 2, "north": 4, "west": 8}[String(shop.side)] as int
	CityBuilder.building(batcher, lot, side_bit, false)
	var r: Rect2 = lot.rect
	var gy := float(lot.ground_y)
	var top := gy + float(lot.height)
	var gf_top: float = shop.gf_top
	var a: Vector2 = face.a
	var dir: Vector2 = face.dir
	var length: float = face.length
	var u0: float = face.u0
	var t: float = face.t
	var out: Vector2 = shop.out
	var inward := -out
	var out3 := Vector3(out.x, 0, out.y)
	var in3 := -out3
	var b := a + dir * length
	var dw: float = shop.door_w
	var dh: float = shop.door_h
	var fy: float = shop.floor_y
	var hw: float = shop.hw
	var dep: float = shop.depth
	var rh: float = shop.room_h
	var col: Color = lot.color
	var seed := float(lot.seed)
	var style := int(lot.style)
	var kind := String(shop.kind)
	var c3 := Vector3(r.get_center().x, 0, r.get_center().y)
	var f := batcher.mb("facade", c3)
	var g := batcher.mb("ground", c3)
	var p := batcher.mb("indoor", c3)
	# Face da loja: térreo com o vão da porta (horário no shader) e os andares de cima
	InteriorBuilder._wall_with_door(f, a, b, 0.0, gf_top, gy, col, Vector2(hours_seed(shop), style), out3, u0,
		t - dw * 0.5, t + dw * 0.5, fy, fy + dh)
	f.add_wall(a, b, gf_top, top, gy, col, Vector2(seed, style), out3, u0 + 0.0)
	# Sala: paredes internas voltadas para dentro (a da frente com o vão)
	var inner: Color = INNER.get(kind, Color(0.9, 0.9, 0.88))
	var iuv := Vector2(seed, MeshBuilder.STYLE_INDOOR)
	var dc: Vector2 = shop.door_c
	var o := dc + inward * T
	var fl := o - dir * hw
	var frr := o + dir * hw
	var bl := fl + inward * dep
	var br := frr + inward * dep
	var cy := fy + rh
	InteriorBuilder._wall_with_door(f, fl, frr, fy, cy, fy, inner, iuv, in3, 0.0, hw - dw * 0.5, hw + dw * 0.5, fy, fy + dh)
	f.add_wall(fl, bl, fy, cy, fy, inner, iuv, Vector3(dir.x, 0, dir.y))
	f.add_wall(frr, br, fy, cy, fy, inner, iuv, Vector3(-dir.x, 0, -dir.y))
	f.add_wall(bl, br, fy, cy, fy, inner, iuv, out3)
	# Batentes e face de baixo da verga
	var o0 := dc - dir * dw * 0.5
	var o1 := dc + dir * dw * 0.5
	var i0 := o0 + inward * T
	var i1 := o1 + inward * T
	var dtop := fy + dh
	var jcol := inner.darkened(0.2)
	f.add_quad(Vector3(o0.x, fy, o0.y), Vector3(i0.x, fy, i0.y), Vector3(i0.x, dtop, i0.y), Vector3(o0.x, dtop, o0.y),
		Vector3(dir.x, 0, dir.y), jcol, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, iuv)
	f.add_quad(Vector3(o1.x, fy, o1.y), Vector3(i1.x, fy, i1.y), Vector3(i1.x, dtop, i1.y), Vector3(o1.x, dtop, o1.y),
		Vector3(-dir.x, 0, -dir.y), jcol, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, iuv)
	f.add_quad(Vector3(o0.x, dtop, o0.y), Vector3(o1.x, dtop, o1.y), Vector3(i1.x, dtop, i1.y), Vector3(i0.x, dtop, i0.y),
		Vector3.DOWN, jcol, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, iuv)
	# Piso de lajota (sala e soleira) e teto
	var fc: Array = FLOOR.get(kind, [Color(0.85, 0.85, 0.83), 0.0])
	var room: Rect2 = shop.room
	var fuv := Vector2(float(fc[1]), MeshBuilder.G_TILE)
	g.add_floor(room.position.x, room.position.y, room.end.x, room.end.y, fy, fc[0], fuv)
	g.add_quad(Vector3(o0.x, fy, o0.y), Vector3(o1.x, fy, o1.y), Vector3(i1.x, fy, i1.y), Vector3(i0.x, fy, i0.y),
		Vector3.UP, fc[0], Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, fuv)
	p.add_quad(Vector3(fl.x, cy, fl.y), Vector3(frr.x, cy, frr.y), Vector3(br.x, cy, br.y), Vector3(bl.x, cy, bl.y),
		Vector3.DOWN, Color(0.93, 0.93, 0.9, K_MATTE), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	# Colisão: o prédio inteiro menos a sala e o vão da porta (coordenadas da face: s ao longo, q para dentro)
	var lot_deep := r.size.y if int(side_bit) & 5 else r.size.x
	var s0 := t - dw * 0.5
	var s1 := t + dw * 0.5
	_solid(batcher, a, dir, inward, 0.0, s0, 0.0, T, 0.0, gf_top)                     # frente, à esquerda da porta
	_solid(batcher, a, dir, inward, s1, length, 0.0, T, 0.0, gf_top)                  # frente, à direita
	_solid(batcher, a, dir, inward, s0, s1, 0.0, T, dtop, gf_top)                     # verga
	_solid(batcher, a, dir, inward, 0.0, t - hw, T, T + dep, 0.0, gf_top)             # lado da sala
	_solid(batcher, a, dir, inward, t + hw, length, T, T + dep, 0.0, gf_top)          # outro lado
	_solid(batcher, a, dir, inward, 0.0, length, T + dep, lot_deep, 0.0, gf_top)      # fundos
	_solid(batcher, a, dir, inward, 0.0, length, 0.0, lot_deep, cy, top)              # laje e andares
	_solid(batcher, a, dir, inward, t - hw, t + hw, 0.0, T + dep, fy - 0.3, fy)       # piso


static func _solid(batcher: CellBatcher, a: Vector2, dir: Vector2, inward: Vector2, s0: float, s1: float,
		q0: float, q1: float, y0: float, y1: float) -> void:
	if s1 - s0 < 0.05 or q1 - q0 < 0.05 or y1 - y0 < 0.05:
		return
	var p0 := a + dir * s0 + inward * q0
	var p1 := a + dir * s1 + inward * q1
	var lo := p0.min(p1)
	var hi := p0.max(p1)
	batcher.box_shape(Vector3((lo.x + hi.x) * 0.5, (y0 + y1) * 0.5, (lo.y + hi.y) * 0.5), Vector3(hi.x - lo.x, y1 - y0, hi.y - lo.y))


# ------------------------------------------------------------------ mobília (camada de detalhe)

static func furnish(batcher: CellBatcher, shop: Dictionary) -> void:
	var fr := ShopLayout.frame(shop)
	var r := R.new(fr, batcher.mb("interior@" + String(shop.id), fr.origin), batcher)
	var kind := String(shop.kind)
	match kind:
		"padaria":
			_padaria(r, shop)
		"botequim":
			_botequim(r, shop)
		"farmacia":
			_farmacia(r, shop)
		_:
			StyleShops.furnish(r, shop)
	var tl: Array = TILES.get(kind, [Color(0.95, 0.95, 0.93), 1.2])
	_tiles(r, shop, tl[0], tl[1])


## Barra de azulejo nas paredes (com o vão da porta livre).
static func _tiles(r: R, s: Dictionary, col: Color, h: float) -> void:
	var hw: float = s.hw
	var d: float = s.depth
	var dw: float = s.door_w
	var c := Color(col.r, col.g, col.b, K_PLASTIC)
	r.box(Vector3(-hw, 0.0, d - 0.02), Vector3(hw, h, d), c)
	r.box(Vector3(-hw, 0.0, 0.0), Vector3(-hw + 0.02, h, d), c)
	r.box(Vector3(hw - 0.02, 0.0, 0.0), Vector3(hw, h, d), c)
	r.box(Vector3(-hw, 0.0, 0.0), Vector3(-dw * 0.5, h, 0.02), c)
	r.box(Vector3(dw * 0.5, 0.0, 0.0), Vector3(hw, h, 0.02), c)
	var trim := c.darkened(0.25)
	r.box(Vector3(-hw, h, d - 0.03), Vector3(hw, h + 0.05, d), trim)
	r.box(Vector3(-hw, h, 0.0), Vector3(-hw + 0.03, h + 0.05, d), trim)
	r.box(Vector3(hw - 0.03, h, 0.0), Vector3(hw, h + 0.05, d), trim)


static func _padaria(r: R, s: Dictionary) -> void:
	var hw: float = s.hw
	var d: float = s.depth
	var dw: float = s.door_w
	var rh: float = s.room_h
	var dm := dims(s)
	var zc: float = dm.zc
	var cx0: float = dm.cx0
	var cx1: float = dm.cx1
	var rng := Util.pos_rng(r.fr.origin, 911)
	var metal := Color(0.75, 0.76, 0.77, K_METAL)
	var golden := Color(0.78, 0.52, 0.22, K_MATTE)
	var bread := Color(0.82, 0.6, 0.32, K_MATTE)
	var wood := Color(0.52, 0.36, 0.22, K_MATTE)
	# Balcão: corpo claro, rodapé escuro, tampo de granito
	r.block(Vector3(cx0, 0.0, zc), Vector3(cx1, 0.95, zc + 0.7), Color(0.93, 0.9, 0.84, K_PLASTIC))
	r.box(Vector3(cx0, 0.0, zc - 0.012), Vector3(cx1, 0.12, zc), Color(0.3, 0.25, 0.2, K_MATTE))
	r.box(Vector3(cx0 - 0.03, 0.95, zc - 0.04), Vector3(cx1 + 0.03, 0.99, zc + 0.73), Color(0.2, 0.19, 0.18, K_PAINT))
	# Caixa registradora na ponta
	r.box(Vector3(cx0 + 0.12, 0.99, zc + 0.15), Vector3(cx0 + 0.6, 1.12, zc + 0.55), Color(0.12, 0.12, 0.13, K_PLASTIC))
	r.box(Vector3(cx0 + 0.18, 1.12, zc + 0.36), Vector3(cx0 + 0.54, 1.36, zc + 0.39), Color(0.3, 0.6, 0.8, K_EMISSIVE), Vector2(0.9, 0.9))
	# Vitrine: tampo de vidro sobre bandejas de salgados e doces
	var vx0 := cx0 + 0.85
	var vx1 := cx1 - 0.15
	if vx1 - vx0 > 0.6:
		r.box(Vector3(vx0, 1.38, zc + 0.04), Vector3(vx1, 1.41, zc + 0.62), Color(0.78, 0.86, 0.86, K_GLASS))
		r.box(Vector3(vx0, 0.99, zc + 0.04), Vector3(vx0 + 0.03, 1.4, zc + 0.62), metal)
		r.box(Vector3(vx1 - 0.03, 0.99, zc + 0.04), Vector3(vx1, 1.4, zc + 0.62), metal)
		var cakes := [Color(0.95, 0.85, 0.88, K_MATTE), Color(0.45, 0.27, 0.16, K_MATTE), Color(0.98, 0.9, 0.7, K_MATTE)]
		var x := vx0 + 0.28
		var k := 0
		while x < vx1 - 0.25:
			r.box(Vector3(x - 0.2, 0.99, zc + 0.12), Vector3(x + 0.2, 1.01, zc + 0.52), Color(0.86, 0.86, 0.84, K_METAL))
			if k % 3 == 2:
				r.box(Vector3(x - 0.14, 1.01, zc + 0.18), Vector3(x + 0.14, 1.16, zc + 0.46), cakes[k % 3])
			else:
				for i in 2:
					for j in 2:
						var px := x - 0.09 + i * 0.18
						var pz := zc + 0.24 + j * 0.16
						r.box(Vector3(px - 0.06, 1.01, pz - 0.05), Vector3(px + 0.06, 1.07, pz + 0.05), golden)
			x += 0.48
			k += 1
	# Prateleira de pães no fundo, com cestos
	var sx0 := -hw + 0.5
	var sx1 := hw - 1.4
	if sx1 - sx0 > 0.8:
		r.block(Vector3(sx0, 0.0, d - 0.45), Vector3(sx1, 0.55, d - 0.02), wood)
		for lv in 3:
			var y := 0.95 + lv * 0.45
			r.box(Vector3(sx0, y - 0.03, d - 0.45), Vector3(sx1, y, d - 0.02), wood)
			var x := sx0 + 0.35
			while x < sx1 - 0.3:
				r.box(Vector3(x - 0.28, y, d - 0.42), Vector3(x + 0.28, y + 0.08, d - 0.06), Color(0.72, 0.56, 0.32, K_MATTE))
				for n in 2:
					r.blob(Vector3(x - 0.1 + n * 0.2, y + 0.1, d - 0.24 + rng.randf_range(-0.06, 0.06)), Vector3(0.11, 0.05, 0.06), bread)
				x += 0.7
		r.box(Vector3(sx0, 0.55, d - 0.45), Vector3(sx0 + 0.04, 2.0, d - 0.02), wood)
		r.box(Vector3(sx1 - 0.04, 0.55, d - 0.45), Vector3(sx1, 2.0, d - 0.02), wood)
		r.solid(Vector3(sx0, 0.55, d - 0.45), Vector3(sx1, 2.0, d - 0.02))
		r.sign("PÃO FRANCÊS · CAFÉ · PINGADO · PÃO DE QUEIJO", Vector3((sx0 + sx1) * 0.5, 2.55, d), Vector3.FORWARD,
			minf(sx1 - sx0, 4.4), 0.5, Color(0.98, 0.92, 0.72), Color(0.13, 0.1, 0.08))
	# Bancada lateral com a máquina de café, atrás do balcão
	var bz0 := zc + 1.0
	var bz1 := d - 0.1
	if bz1 - bz0 >= 1.0:
		r.block(Vector3(hw - 0.7, 0.0, bz0), Vector3(hw - 0.02, 0.92, bz1), Color(0.55, 0.4, 0.28, K_MATTE))
		r.box(Vector3(hw - 0.72, 0.92, bz0), Vector3(hw - 0.02, 0.95, bz1), Color(0.8, 0.8, 0.8, K_METAL))
		var mz := bz0 + 0.25
		r.box(Vector3(hw - 0.6, 0.95, mz), Vector3(hw - 0.12, 1.42, mz + 0.62), Color(0.78, 0.79, 0.8, K_METAL))
		r.box(Vector3(hw - 0.66, 1.12, mz + 0.12), Vector3(hw - 0.6, 1.2, mz + 0.22), Color(0.1, 0.1, 0.1, K_METAL))
		r.box(Vector3(hw - 0.66, 1.12, mz + 0.4), Vector3(hw - 0.6, 1.2, mz + 0.5), Color(0.1, 0.1, 0.1, K_METAL))
		for n in 3:
			r.cyl(Vector3(hw - 0.4, 1.42, mz + 0.12 + n * 0.18), 0.035, 0.04, 0.07, 6, Color(0.96, 0.96, 0.94, K_PLASTIC))
	# Balcão de café em pé na parede lateral, com banquetas
	var wz1 := zc - 0.7
	if wz1 - 0.8 >= 1.0:
		r.block(Vector3(-hw, 1.02, 0.8), Vector3(-hw + 0.36, 1.07, wz1), Color(0.42, 0.28, 0.18, K_PAINT))
		var z := 1.25
		while z < wz1 - 0.2:
			r.stool(-hw + 0.72, z, 0.78, Color(0.6, 0.12, 0.1, K_PLASTIC))
			z += 0.9
	# Geladeira de bebidas junto à parede, perto da porta
	if hw - dw * 0.5 >= 1.5:
		r.block(Vector3(hw - 0.75, 0.0, 0.35), Vector3(hw - 0.03, 2.0, 1.25), Color(0.95, 0.95, 0.94, K_PLASTIC))
		r.box(Vector3(hw - 0.77, 0.15, 0.42), Vector3(hw - 0.75, 1.86, 1.18), Color(0.78, 0.92, 1.0, K_EMISSIVE), Vector2(1.2, 0.9))
	# Luzes
	r.light(-1.3, maxf(zc * 0.45 - 0.15, 0.4), 1.3, maxf(zc * 0.45 + 0.15, 0.7), rh, LIGHT.padaria)
	r.light(-1.3, zc + 1.0, 1.3, zc + 1.3, rh, LIGHT.padaria)


static func _botequim(r: R, s: Dictionary) -> void:
	var hw: float = s.hw
	var d: float = s.depth
	var rh: float = s.room_h
	var dm := dims(s)
	var xb: float = dm.xb
	var z0: float = dm.z0
	var z1: float = dm.z1
	var rng := Util.pos_rng(r.fr.origin, 912)
	var steel := Color(0.78, 0.78, 0.77, K_METAL)
	# Balcão de fórmica com tampo de inox
	r.block(Vector3(xb, 0.0, z0), Vector3(xb + 0.6, 1.05, z1), Color(0.55, 0.15, 0.11, K_PAINT))
	r.box(Vector3(xb - 0.08, 1.05, z0 - 0.06), Vector3(xb + 0.62, 1.1, z1), steel)
	r.box(Vector3(xb - 0.012, 0.0, z0), Vector3(xb, 0.14, z1), Color(0.18, 0.12, 0.1, K_MATTE))
	# Estufa de salgados e chopeira
	r.box(Vector3(xb + 0.04, 1.1, z0 + 0.1), Vector3(xb + 0.56, 1.46, z0 + 0.82), Color(1.0, 0.74, 0.42, K_EMISSIVE), Vector2(0.9, 0.7))
	r.box(Vector3(xb + 0.02, 1.46, z0 + 0.08), Vector3(xb + 0.58, 1.49, z0 + 0.84), steel)
	var tz := z0 + 1.5
	if tz < z1 - 0.3:
		r.cyl(Vector3(xb + 0.3, 1.1, tz), 0.05, 0.05, 0.38, 8, steel)
		r.box(Vector3(xb + 0.1, 1.38, tz - 0.03), Vector3(xb + 0.3, 1.43, tz + 0.03), steel)
		r.box(Vector3(xb + 0.08, 1.4, tz - 0.02), Vector3(xb + 0.12, 1.58, tz + 0.02), Color(0.1, 0.1, 0.1, K_PLASTIC))
	# Garrafas na parede atrás do balcão
	var bottle_cols := [Color(0.12, 0.38, 0.18, K_GLASS), Color(0.45, 0.25, 0.08, K_GLASS), Color(0.85, 0.88, 0.86, K_GLASS),
		Color(0.55, 0.12, 0.1, K_GLASS)]
	var wood := Color(0.4, 0.27, 0.17, K_MATTE)
	for lv in 3:
		var y := 1.25 + lv * 0.42
		r.box(Vector3(hw - 0.3, y - 0.03, z0), Vector3(hw - 0.02, y, z1), wood)
		var z := z0 + 0.1
		while z < z1 - 0.1:
			r.cyl(Vector3(hw - 0.16, y, z), 0.035, 0.03, 0.27, 5, bottle_cols[rng.randi() % bottle_cols.size()])
			z += rng.randf_range(0.14, 0.24)
	r.solid(Vector3(hw - 0.3, 1.1, z0), Vector3(hw - 0.02, 2.2, z1))
	# Geladeira de cerveja encostada no fundo
	if xb - 1.3 > -hw + 0.2:
		r.block(Vector3(xb - 1.3, 0.0, d - 0.72), Vector3(xb - 0.2, 1.9, d - 0.03), Color(0.92, 0.92, 0.9, K_PLASTIC))
		r.box(Vector3(xb - 1.22, 0.15, d - 0.74), Vector3(xb - 0.28, 1.78, d - 0.72), Color(0.78, 0.9, 1.0, K_EMISSIVE), Vector2(1.1, 0.8))
	# TV no alto, no canto oposto
	r.box(Vector3(-hw + 0.4, 2.3, d - 0.12), Vector3(-hw + 1.6, 2.98, d - 0.04), Color(0.05, 0.05, 0.06, K_PLASTIC))
	r.box(Vector3(-hw + 0.46, 2.35, d - 0.13), Vector3(-hw + 1.54, 2.93, d - 0.12), Color(0.22, 0.62, 0.26, K_EMISSIVE), Vector2(1.0, 0.9))
	# Banquetas no balcão
	var z := z0 + 0.6
	while z < z1 - 0.2:
		r.stool(xb - 0.42, z, 0.76, Color(0.15, 0.15, 0.16, K_PLASTIC))
		z += 0.85
	# Mesas de metal com cadeiras dobráveis
	var tx := (-hw + xb - 0.9) * 0.5
	var tcol := Color(0.92, 0.72, 0.12, K_PAINT)
	if xb - 0.9 - (-hw) >= 2.0:
		var tzz := 1.9
		while tzz < d - 1.3:
			r.block(Vector3(tx - 0.35, 0.72, tzz - 0.35), Vector3(tx + 0.35, 0.75, tzz + 0.35), tcol)
			for k in 4:
				var lx := tx + (-0.31 if k % 2 == 0 else 0.29)
				var lz := tzz + (-0.31 if k < 2 else 0.29)
				r.box(Vector3(lx, 0.0, lz), Vector3(lx + 0.02, 0.72, lz + 0.02), Color(0.5, 0.5, 0.5, K_METAL))
			for k in 4:
				var off: Vector2 = [Vector2(0, -0.62), Vector2(0, 0.62), Vector2(-0.62, 0), Vector2(0.62, 0)][k]
				var cx := tx + off.x
				var cz := tzz + off.y
				r.block(Vector3(cx - 0.2, 0.44, cz - 0.2), Vector3(cx + 0.2, 0.47, cz + 0.2), tcol)
				var back := Vector2(signf(off.x), signf(off.y)) * 0.2
				r.box(Vector3(cx + back.x - (0.2 if back.x == 0.0 else 0.01), 0.47, cz + back.y - (0.2 if back.y == 0.0 else 0.01)),
					Vector3(cx + back.x + (0.2 if back.x == 0.0 else 0.01), 0.9, cz + back.y + (0.2 if back.y == 0.0 else 0.01)), tcol)
			tzz += 2.0
	# Quadro com o cardápio, ventilador e lâmpadas
	r.sign("PF · PETISCOS · CERVEJA GELADA", Vector3(-hw, 1.95, d * 0.5), Vector3.RIGHT, minf(d - 1.6, 2.6), 0.5,
		Color(0.95, 0.95, 0.9), Color(0.1, 0.15, 0.12))
	var fc := Vector3(-0.3, rh, d * 0.5)
	r.box(fc + Vector3(-0.04, -0.45, -0.04), fc + Vector3(0.04, 0.0, 0.04), Color(0.2, 0.2, 0.2, K_METAL))
	r.box(fc + Vector3(-0.75, -0.5, -0.07), fc + Vector3(0.75, -0.47, 0.07), Color(0.42, 0.3, 0.2, K_MATTE))
	r.box(fc + Vector3(-0.07, -0.5, -0.75), fc + Vector3(0.07, -0.47, 0.75), Color(0.42, 0.3, 0.2, K_MATTE))
	for k in 2:
		var lz := d * (0.28 + k * 0.44)
		r.box(Vector3(-0.08, rh - 0.42, lz - 0.08), Vector3(0.08, rh - 0.3, lz + 0.08), Color(1.0, 0.82, 0.55, K_EMISSIVE), Vector2(4.0, 3.0))
		r.box(Vector3(-0.01, rh - 0.3, lz - 0.01), Vector3(0.01, rh, lz + 0.01), Color(0.1, 0.1, 0.1, K_MATTE))
	r.light(xb + 0.75, z0 + 0.3, xb + 1.0, z1 - 0.3, rh, LIGHT.botequim)


static func _farmacia(r: R, s: Dictionary) -> void:
	var hw: float = s.hw
	var d: float = s.depth
	var dw: float = s.door_w
	var rh: float = s.room_h
	var dm := dims(s)
	var zc: float = dm.zc
	var rng := Util.pos_rng(r.fr.origin, 913)
	var white := Color(0.96, 0.96, 0.95, K_PLASTIC)
	var green := Color(0.1, 0.55, 0.32, K_PAINT)
	var products := [Color(0.92, 0.92, 0.95, K_PLASTIC), Color(0.2, 0.45, 0.8, K_PLASTIC), Color(0.85, 0.2, 0.2, K_PLASTIC),
		Color(0.95, 0.75, 0.2, K_PLASTIC), Color(0.3, 0.7, 0.45, K_PLASTIC), Color(0.75, 0.55, 0.85, K_PLASTIC)]
	# Balcão com dois caixas
	r.block(Vector3(-hw + 0.9, 0.0, zc), Vector3(hw - 0.9, 1.0, zc + 0.6), white)
	r.box(Vector3(-hw + 0.9, 0.55, zc - 0.012), Vector3(hw - 0.9, 0.7, zc), green)
	r.box(Vector3(-hw + 0.87, 1.0, zc - 0.03), Vector3(hw - 0.87, 1.04, zc + 0.63), Color(0.82, 0.83, 0.84, K_PAINT))
	for k in 2:
		var x := (-1.0 if k == 0 else 1.0) * minf(1.1, hw - 1.4)
		r.box(Vector3(x - 0.22, 1.04, zc + 0.15), Vector3(x + 0.22, 1.15, zc + 0.5), Color(0.15, 0.15, 0.16, K_PLASTIC))
		r.box(Vector3(x - 0.18, 1.15, zc + 0.36), Vector3(x + 0.18, 1.38, zc + 0.39), Color(0.3, 0.62, 0.85, K_EMISSIVE), Vector2(0.9, 0.9))
	# Prateleiras atrás do balcão
	_product_wall(r, Vector3(-hw + 0.3, 0.0, d - 0.4), Vector3(hw - 0.3, 2.3, d - 0.02), 5, products, rng, Vector3.FORWARD)
	# Gôndolas
	var g1: float = dm.g1
	if g1 - 1.6 >= 1.2:
		for gx: float in dm.gx:
			r.block(Vector3(gx - 0.3, 0.0, 1.6), Vector3(gx + 0.3, 1.5, g1), white)
			_product_rows(r, gx - 0.31, 1.65, g1 - 0.05, 3, products, rng, -1.0)
			_product_rows(r, gx + 0.31, 1.65, g1 - 0.05, 3, products, rng, 1.0)
	# Prateleiras laterais
	if zc - 0.5 - 0.9 >= 0.8:
		_product_wall(r, Vector3(-hw + 0.02, 0.0, 0.9), Vector3(-hw + 0.4, 2.0, zc - 0.5), 4, products, rng, Vector3.RIGHT)
		_product_wall(r, Vector3(hw - 0.4, 0.0, 0.9), Vector3(hw - 0.02, 2.0, zc - 0.5), 4, products, rng, Vector3.LEFT)
	# Balança perto da porta
	var bx := -(dw * 0.5 + 0.55)
	if bx > -hw + 0.5:
		r.block(Vector3(bx - 0.22, 0.0, 0.25), Vector3(bx + 0.22, 0.08, 0.6), white)
		r.box(Vector3(bx - 0.06, 0.08, 0.5), Vector3(bx + 0.06, 1.3, 0.6), white)
		r.box(Vector3(bx - 0.16, 1.3, 0.46), Vector3(bx + 0.16, 1.55, 0.62), Color(0.2, 0.5, 0.8, K_EMISSIVE), Vector2(0.6, 0.5))
	# Cruz verde na fachada, ao lado da porta
	var cx := dw * 0.5 + 0.85
	var cz := -T - 0.04
	var cross := Color(0.12, 0.9, 0.4, K_EMISSIVE)
	r.ext_box(Vector3(cx - 0.1, 2.25, cz - 0.03), Vector3(cx + 0.1, 2.85, cz), cross, Vector2(2.6, 1.3))
	r.ext_box(Vector3(cx - 0.3, 2.45, cz - 0.03), Vector3(cx + 0.3, 2.65, cz), cross, Vector2(2.6, 1.3))
	# Luzes frias
	var z := 1.2
	while z < d - 0.6:
		r.light(-1.6, z, 1.6, z + 0.3, rh, LIGHT.farmacia)
		z += 2.4


## Estante encostada na parede (mn..mx local) com `levels` prateleiras de caixinhas.
static func _product_wall(r: R, mn: Vector3, mx: Vector3, levels: int, cols: Array, rng: RandomNumberGenerator,
		facing: Vector3) -> void:
	var frame := Color(0.94, 0.94, 0.93, K_PLASTIC)
	r.block(Vector3(mn.x, 0.0, mn.z), Vector3(mx.x, 0.3, mx.z), frame)
	var along_x := absf(facing.z) > 0.5
	for lv in levels:
		var y := 0.3 + (mx.y - 0.3) * float(lv) / levels
		r.box(Vector3(mn.x, y, mn.z), Vector3(mx.x, y + 0.02, mx.z), frame)
		var from := mn.x if along_x else mn.z
		var to := mx.x if along_x else mx.z
		var p := from + 0.05
		while p < to - 0.1:
			var w := rng.randf_range(0.2, 0.36)
			var h := rng.randf_range(0.12, 0.3)
			var c: Color = cols[rng.randi() % cols.size()]
			if along_x:
				r.front(Vector3(p, y + 0.02, mn.z + 0.05), Vector3(minf(p + w, to - 0.05), y + 0.02 + h, mx.z - 0.04), c, facing)
			else:
				r.front(Vector3(mn.x + 0.04, y + 0.02, p), Vector3(mx.x - 0.04, y + 0.02 + h, minf(p + w, to - 0.05)), c, facing)
			p += w + 0.03
	r.solid(Vector3(mn.x, 0.3, mn.z), mx)


## Fileiras de produtos na face de uma gôndola (x fixo, ao longo de z).
static func _product_rows(r: R, x: float, z0: float, z1: float, levels: int, cols: Array, rng: RandomNumberGenerator,
		side: float) -> void:
	for lv in levels:
		var y := 0.25 + lv * 0.42
		var z := z0
		while z < z1 - 0.1:
			var w := rng.randf_range(0.18, 0.32)
			var h := rng.randf_range(0.12, 0.28)
			var c: Color = cols[rng.randi() % cols.size()]
			r.front(Vector3(x if side > 0.0 else x - 0.06, y, z), Vector3(x + 0.06 if side > 0.0 else x, y + h, minf(z + w, z1)), c,
				Vector3(side, 0, 0))
			z += w + 0.03
