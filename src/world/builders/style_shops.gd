class_name StyleShops
extends RefCounted
## A barbearia e as lojas de roupa (brechó, surf e alfaiataria) por dentro: a mobília, onde fica quem atende e onde fica a
## freguesia. Quem chama é o ShopBuilder, com as coordenadas da sala dele: x ao longo da frente, z para dentro.
##
## Barbearia: cadeiras em fila diante dos espelhos, na parede da esquerda; espera na da direita; lavatório e caixa no fundo.
## Loja de roupa: araras na esquerda, balcão no fundo com o provador ao lado, e no meio o que cada uma tem de seu.

const K_MATTE := Materials.K_MATTE
const K_PLASTIC := Materials.K_PLASTIC
const K_PAINT := Materials.K_PAINT
const K_METAL := Materials.K_METAL
const K_GLASS := Materials.K_GLASS
const K_EMISSIVE := Materials.K_EMISSIVE

const CHROME := Color(0.8, 0.81, 0.82, K_METAL)
const MIRROR := Color(0.6, 0.68, 0.71, K_PAINT)
const WHITE := Color(0.95, 0.95, 0.94, K_PLASTIC)
const BLACK := Color(0.11, 0.11, 0.12, K_PLASTIC)
## Madeira, cortina do provador, letreiro do fundo e as cores do que está à venda.
const STYLE := {
	"brecho": {"wood": Color(0.47, 0.32, 0.2, K_MATTE), "curtain": Color(0.55, 0.2, 0.24, K_MATTE), "sign": "ROUPA COM HISTÓRIA",
		"cloth": [Color(0.62, 0.24, 0.2, K_MATTE), Color(0.24, 0.42, 0.34, K_MATTE), Color(0.8, 0.64, 0.3, K_MATTE), Color(0.3, 0.34, 0.5, K_MATTE),
			Color(0.78, 0.72, 0.62, K_MATTE), Color(0.45, 0.28, 0.4, K_MATTE), Color(0.35, 0.3, 0.26, K_MATTE), Color(0.72, 0.45, 0.4, K_MATTE)]},
	"surf": {"wood": Color(0.78, 0.66, 0.47, K_MATTE), "curtain": Color(0.95, 0.76, 0.26, K_MATTE), "sign": "PRANCHA · PARAFINA · BERMUDA",
		"cloth": [Color(0.94, 0.48, 0.1, K_MATTE), Color(0.18, 0.44, 0.71, K_MATTE), Color(0.25, 0.65, 0.63, K_MATTE), Color(0.95, 0.94, 0.92, K_MATTE),
			Color(0.95, 0.76, 0.26, K_MATTE), Color(0.86, 0.3, 0.34, K_MATTE), Color(0.18, 0.23, 0.33, K_MATTE)]},
	"alfaiataria": {"wood": Color(0.31, 0.19, 0.12, K_PAINT), "curtain": Color(0.2, 0.28, 0.24, K_MATTE), "sign": "SOB MEDIDA · BAINHA · CONSERTO",
		"cloth": [Color(0.17, 0.19, 0.24, K_MATTE), Color(0.13, 0.13, 0.14, K_MATTE), Color(0.36, 0.33, 0.28, K_MATTE), Color(0.95, 0.94, 0.92, K_MATTE),
			Color(0.55, 0.73, 0.85, K_MATTE), Color(0.48, 0.18, 0.16, K_MATTE), Color(0.3, 0.32, 0.36, K_MATTE)]},
}


# ------------------------------------------------------------------ medidas e pontos

## Barbearia: a fila de cadeiras ("chairs", em z) e a de quem corta agora ("busy"). Loja de roupa: o balcão.
static func plan(shop: Dictionary) -> Dictionary:
	var hw: float = shop.hw
	var d: float = shop.depth
	if shop.kind != "barbearia":
		return {"zc": clampf(d - 2.3, 3.4, 5.7), "x0": -hw + 1.5, "x1": hw - 1.15}
	var chairs: Array[float] = []
	while chairs.size() < 3 and 1.9 + chairs.size() * 1.75 < d - 1.5:
		chairs.append(1.9 + chairs.size() * 1.75)
	return {"chairs": chairs, "x": -hw + 1.25, "busy": chairs[mini(1, chairs.size() - 1)]}


## Onde fica quem atende e a freguesia, com `put` (ShopBuilder.spots) para levar cada ponto ao mundo. O primeiro ponto é o
## de quem chega para falar com quem atende.
static func spots(shop: Dictionary, put: Callable) -> Dictionary:
	var hw: float = shop.hw
	var p := plan(shop)
	if shop.kind == "barbearia":
		var at := Vector2(p.x, p.busy)
		return {"work": put.call(at.x + 0.72, at.y, Vector3.LEFT, "stand", [Vector2(at.x + 1.5, 0.9), Vector2(at.x + 1.5, at.y)]),
			"spots": [put.call(at.x + 1.9, at.y + 0.5, Vector3.LEFT, "stand", []),
				put.call(at.x, at.y, Vector3.LEFT, "sit", [Vector2(at.x + 1.3, 0.9), Vector2(at.x + 1.3, at.y - 0.8), Vector2(at.x, at.y - 0.8)]),
				put.call(hw - 0.45, 1.55, Vector3.LEFT, "sit", [Vector2(hw - 1.2, 1.55)]),
				put.call(hw - 0.45, 2.9, Vector3.LEFT, "sit", [Vector2(hw - 1.2, 0.9), Vector2(hw - 1.2, 2.9)])]}
	# quem atende dá a volta no que está encostado na parede da direita e passa ao lado do balcão
	var zc: float = p.zc
	var aisle := -hw + 1.15
	return {"work": put.call(0.4, zc + 1.0, Vector3.FORWARD, "stand", [Vector2(hw - 1.3, 0.9), Vector2(hw - 1.3, zc - 0.5),
			Vector2(hw - 0.55, zc - 0.1), Vector2(hw - 0.55, zc + 1.0)]),
		"spots": [put.call(0.9, zc - 0.6, Vector3.BACK, "stand", [Vector2(0.9, 0.9)]),
			put.call(aisle, 1.8, Vector3.LEFT, "stand", [Vector2(aisle, 0.8)]), put.call(aisle, 2.9, Vector3.LEFT, "stand", [Vector2(aisle, 0.8)])]}


static func furnish(r: ShopBuilder.R, shop: Dictionary) -> void:
	if shop.kind == "barbearia":
		_barber(r, shop)
	else:
		_clothes(r, shop)


# ------------------------------------------------------------------ barbearia

static func _barber(r: ShopBuilder.R, s: Dictionary) -> void:
	var hw: float = s.hw
	var d: float = s.depth
	var rh: float = s.room_h
	var p := plan(s)
	var wood := Color(0.36, 0.23, 0.15, K_PAINT)
	var wall := -hw + 0.02
	# Bancada corrida; diante de cada cadeira, um espelho com luz em cima, os pentes no vidro e a máquina
	var chairs: Array[float] = p.chairs
	var z0 := chairs[0] - 0.75
	var z1 := minf(chairs.back() + 0.75, d - 0.95)
	r.block(Vector3(wall, 0.3, z0), Vector3(wall + 0.36, 0.84, z1), wood)
	r.box(Vector3(wall, 0.84, z0 - 0.02), Vector3(wall + 0.4, 0.88, z1 + 0.02), Color(0.9, 0.9, 0.88, K_PAINT))
	for z in chairs:
		r.box(Vector3(wall, 1.02, z - 0.5), Vector3(wall + 0.04, 2.06, z + 0.5), wood)
		r.box(Vector3(wall + 0.04, 1.07, z - 0.45), Vector3(wall + 0.05, 2.01, z + 0.45), MIRROR)
		r.box(Vector3(wall, 2.12, z - 0.4), Vector3(wall + 0.09, 2.19, z + 0.4), Color(1.0, 0.94, 0.82, K_EMISSIVE), Vector2(1.6, 1.2))
		r.cyl(Vector3(wall + 0.2, 0.88, z - 0.32), 0.045, 0.045, 0.15, 7, Color(0.24, 0.5, 0.78, K_GLASS))
		r.cyl(Vector3(wall + 0.2, 0.88, z - 0.16), 0.035, 0.022, 0.2, 7, WHITE)
		r.box(Vector3(wall + 0.14, 0.88, z + 0.14), Vector3(wall + 0.2, 0.93, z + 0.32), BLACK)
		r.box(Vector3(wall + 0.1, 0.88, z + 0.36), Vector3(wall + 0.3, 0.95, z + 0.5), Color(0.86, 0.9, 0.93, K_MATTE))
		_barber_chair(r, p.x, z)
	# Lavatório no canto do fundo
	r.block(Vector3(wall, 0.0, d - 0.72), Vector3(wall + 0.95, 0.86, d - 0.04), WHITE)
	r.box(Vector3(wall + 0.2, 0.86, d - 0.62), Vector3(wall + 0.76, 0.875, d - 0.2), Color(0.62, 0.7, 0.73, K_METAL))
	r.cyl(Vector3(wall + 0.48, 0.86, d - 0.14), 0.02, 0.02, 0.26, 6, CHROME)
	# Espera: assentos encostados na parede, e as revistas
	for k in 4:
		var z := 1.55 + k * 0.675
		if z > d - 2.4:
			break
		r.block(Vector3(hw - 0.7, 0.41, z - 0.29), Vector3(hw - 0.2, 0.47, z + 0.29), Color(0.16, 0.2, 0.26, K_PLASTIC))
		r.box(Vector3(hw - 0.2, 0.47, z - 0.29), Vector3(hw - 0.14, 0.95, z + 0.29), Color(0.16, 0.2, 0.26, K_PLASTIC))
		for lz: float in [z - 0.25, z + 0.23]:
			r.box(Vector3(hw - 0.68, 0.0, lz), Vector3(hw - 0.65, 0.41, lz + 0.02), CHROME)
			r.box(Vector3(hw - 0.17, 0.0, lz), Vector3(hw - 0.14, 0.41, lz + 0.02), CHROME)
	for k in 3:                                    # na parede, retratos de corte: moldura, fundo, ombros, rosto e cabelo
		var z := 1.7 + k * 0.72
		var skin: Color = [Color(0.45, 0.29, 0.19, K_MATTE), Color(0.68, 0.48, 0.34, K_MATTE), Color(0.36, 0.22, 0.15, K_MATTE)][k]
		var top: float = [0.02, 0.06, 0.1][k]
		r.box(Vector3(hw - 0.05, 1.42, z - 0.24), Vector3(hw - 0.02, 2.02, z + 0.24), BLACK)
		r.box(Vector3(hw - 0.055, 1.46, z - 0.2), Vector3(hw - 0.05, 1.98, z + 0.2), [Color(0.85, 0.8, 0.68, K_MATTE), Color(0.6, 0.72, 0.76, K_MATTE), Color(0.86, 0.72, 0.52, K_MATTE)][k])
		r.box(Vector3(hw - 0.06, 1.46, z - 0.16), Vector3(hw - 0.055, 1.57, z + 0.16), [WHITE, Color(0.2, 0.3, 0.42, K_MATTE), Color(0.62, 0.2, 0.16, K_MATTE)][k])
		r.box(Vector3(hw - 0.065, 1.55, z - 0.035), Vector3(hw - 0.06, 1.64, z + 0.035), skin.darkened(0.2))
		r.box(Vector3(hw - 0.07, 1.61, z - 0.07), Vector3(hw - 0.065, 1.82, z + 0.07), skin)
		r.box(Vector3(hw - 0.075, 1.79, z - 0.075 - top * 0.4), Vector3(hw - 0.065, 1.83 + top, z + 0.075 + top * 0.4), BLACK)
	# Caixa e prateleira de frascos no fundo
	r.block(Vector3(hw - 1.75, 0.0, d - 1.05), Vector3(hw - 0.4, 0.98, d - 0.6), wood)
	r.box(Vector3(hw - 1.78, 0.98, d - 1.08), Vector3(hw - 0.37, 1.02, d - 0.57), Color(0.9, 0.9, 0.88, K_PAINT))
	_till(r, hw - 0.9, d - 0.82, 1.02)
	var rng := Util.pos_rng(r.fr.origin, 914)
	var jars := [Color(0.3, 0.55, 0.8, K_GLASS), Color(0.55, 0.3, 0.12, K_GLASS), Color(0.92, 0.9, 0.84, K_PLASTIC), Color(0.2, 0.42, 0.3, K_GLASS)]
	for y: float in [1.35, 1.7]:
		r.box(Vector3(hw - 1.75, y - 0.03, d - 0.24), Vector3(hw - 0.4, y, d - 0.02), wood)
		var x := hw - 1.65
		while x < hw - 0.5:
			r.cyl(Vector3(x, y, d - 0.13), 0.035, 0.03, rng.randf_range(0.12, 0.2), 6, jars[rng.randi() % jars.size()])
			x += rng.randf_range(0.1, 0.17)
	r.sign("CABELO · BARBA · PEZINHO", Vector3(-0.3, 2.62, d), Vector3.FORWARD, minf(hw * 2.0 - 1.0, 3.6), 0.44, Color(0.98, 0.93, 0.8), Color(0.42, 0.1, 0.09))
	if String(s.name).begins_with("BARBEARIA"):
		_pole(r, float(s.door_w) * 0.5 + 0.42)
	for z: float in [d * 0.28, d * 0.68]:
		r.light(-1.2, z, 1.2, z + 0.28, rh, ShopBuilder.LIGHT.barbearia)


## Cadeira de barbeiro, virada para o espelho da esquerda.
static func _barber_chair(r: ShopBuilder.R, x: float, z: float) -> void:
	var seat := Color(0.6, 0.12, 0.1, K_PLASTIC)
	r.cyl(Vector3(x, 0.0, z), 0.31, 0.27, 0.05, 12, CHROME)
	r.cyl(Vector3(x, 0.05, z), 0.075, 0.06, 0.29, 8, CHROME)
	r.block(Vector3(x - 0.27, 0.34, z - 0.26), Vector3(x + 0.27, 0.47, z + 0.26), seat)
	r.block(Vector3(x + 0.21, 0.47, z - 0.25), Vector3(x + 0.32, 1.06, z + 0.25), seat)
	r.box(Vector3(x + 0.22, 1.1, z - 0.13), Vector3(x + 0.3, 1.26, z + 0.13), seat)
	r.box(Vector3(x + 0.25, 1.06, z - 0.03), Vector3(x + 0.27, 1.1, z + 0.03), CHROME)
	for side: float in [-0.31, 0.31]:
		r.box(Vector3(x - 0.24, 0.66, z + side - 0.035), Vector3(x + 0.26, 0.71, z + side + 0.035), seat)
		r.box(Vector3(x - 0.18, 0.4, z + side - 0.02), Vector3(x - 0.13, 0.66, z + side + 0.02), CHROME)
	r.box(Vector3(x - 0.42, 0.14, z - 0.025), Vector3(x - 0.24, 0.36, z + 0.025), CHROME)
	r.box(Vector3(x - 0.66, 0.11, z - 0.2), Vector3(x - 0.4, 0.14, z + 0.2), CHROME)


## O poste listrado da barbearia, na fachada, ao lado da porta.
static func _pole(r: ShopBuilder.R, x: float) -> void:
	var z := -ShopBuilder.T - 0.17
	var bands := [Color(0.95, 0.95, 0.95, K_EMISSIVE), Color(0.85, 0.1, 0.12, K_EMISSIVE), Color(0.95, 0.95, 0.95, K_EMISSIVE), Color(0.12, 0.25, 0.7, K_EMISSIVE)]
	for k in 12:
		r.ext_box(Vector3(x - 0.07, 1.62 + k * 0.07, z - 0.07), Vector3(x + 0.07, 1.69 + k * 0.07, z + 0.07), bands[k % 4], Vector2(1.1, 0.7))
	for y: float in [1.54, 2.46]:
		r.ext_box(Vector3(x - 0.09, y, z - 0.09), Vector3(x + 0.09, y + 0.08, z + 0.17), CHROME)


# ------------------------------------------------------------------ lojas de roupa

static func _clothes(r: ShopBuilder.R, s: Dictionary) -> void:
	var hw: float = s.hw
	var d: float = s.depth
	var p := plan(s)
	var zc: float = p.zc
	var kind: String = s.kind
	var wood: Color = STYLE[kind].wood
	var cloth: Array = STYLE[kind].cloth
	var rng := Util.pos_rng(r.fr.origin, 915)
	# Balcão com o caixa e, atrás dele, as pilhas dobradas (na alfaiataria, as peças de tecido)
	r.block(Vector3(p.x0, 0.0, zc), Vector3(p.x1, 0.96, zc + 0.55), wood)
	r.box(Vector3(p.x0 - 0.03, 0.96, zc - 0.04), Vector3(p.x1 + 0.03, 1.0, zc + 0.58), wood.lightened(0.18))
	_till(r, float(p.x1) - 0.45, zc + 0.3, 1.0)
	_piles(r, Vector3(-hw + 1.45, 0.0, d - 0.42), Vector3(hw - 0.12, 2.1, d - 0.02), wood, cloth, rng, 0.52 if kind == "alfaiataria" else 0.34)
	r.sign(STYLE[kind].sign, Vector3(0.6, 2.62, d), Vector3.FORWARD, minf(hw * 2.0 - 2.4, 4.2), 0.42, Color(0.98, 0.94, 0.84), Color(wood.darkened(0.45), 1.0))
	_fitting_room(r, hw, d, STYLE[kind].curtain, wood)
	# Araras na parede da esquerda
	_rack(r, -hw + 0.4, 1.15, zc - 0.85, cloth, rng, 0.98 if kind == "alfaiataria" else 0.72)
	match kind:
		"surf":
			_surf(r, hw, zc, wood, cloth, rng)
		"alfaiataria":
			_tailor(r, hw, zc, wood, cloth)
		_:
			_thrift(r, hw, zc, wood, cloth, rng)
	for z: float in [1.5, zc + 0.1]:
		r.light(-1.2, z, 1.2, z + 0.28, float(s.room_h), ShopBuilder.LIGHT[kind])


## Brechó: uma segunda arara no meio, malas empilhadas, chapéus e quadros sem dono.
static func _thrift(r: ShopBuilder.R, hw: float, zc: float, wood: Color, cloth: Array, rng: RandomNumberGenerator) -> void:
	_rack(r, -0.55, 1.9, zc - 1.15, cloth, rng, 0.8)
	var y := 0.0
	for k in 3:                                    # as malas
		var w := 0.36 - k * 0.05
		r.block(Vector3(hw - 0.62 + k * 0.03, y, 0.35), Vector3(hw - 0.1, y + 0.2, 0.35 + w * 2.0), [Color(0.45, 0.28, 0.16, K_MATTE), Color(0.24, 0.34, 0.3, K_MATTE), Color(0.6, 0.2, 0.16, K_MATTE)][k])
		y += 0.2
	r.box(Vector3(hw - 0.3, 1.5, 1.6), Vector3(hw - 0.02, 1.53, zc - 0.6), wood)       # os chapéus
	var z := 1.85
	while z < zc - 0.75:
		var c: Color = cloth[rng.randi() % cloth.size()]
		r.cyl(Vector3(hw - 0.17, 1.53, z), 0.13, 0.13, 0.015, 9, c)
		r.cyl(Vector3(hw - 0.17, 1.545, z), 0.08, 0.07, 0.1, 9, c)
		z += 0.36
	for k in 3:
		var fz := 1.8 + k * 0.62
		r.box(Vector3(hw - 0.05, 1.98 + (k % 2) * 0.12, fz), Vector3(hw - 0.02, 2.42 + (k % 2) * 0.12, fz + 0.42), wood.lightened(0.15))
		r.box(Vector3(hw - 0.055, 2.03 + (k % 2) * 0.12, fz + 0.05), Vector3(hw - 0.05, 2.37 + (k % 2) * 0.12, fz + 0.37), cloth[(k * 3 + 1) % cloth.size()])


## Loja de surf: pranchas em pé na parede da direita e uma mesa de bermudas.
static func _surf(r: ShopBuilder.R, hw: float, zc: float, wood: Color, cloth: Array, rng: RandomNumberGenerator) -> void:
	var z := 1.1
	var k := 0
	while z < zc - 0.5:
		var h := rng.randf_range(0.92, 1.12)
		r.blob(Vector3(hw - 0.16, h + 0.06, z), Vector3(0.045, h, 0.25), Color(0.95, 0.94, 0.9, K_PLASTIC) if k % 2 == 0 else cloth[(k * 2 + 1) % cloth.size()])
		r.blob(Vector3(hw - 0.19, h + 0.06, z), Vector3(0.03, h * 0.94, 0.05), cloth[(k * 2) % cloth.size()])
		z += 0.62
		k += 1
	r.solid(Vector3(hw - 0.24, 0.0, 0.85), Vector3(hw - 0.02, 2.0, zc - 0.5))
	r.box(Vector3(hw - 0.27, 0.62, 0.8), Vector3(hw - 0.23, 0.68, zc - 0.45), wood)
	_table(r, -1.1, 1.9, 0.0, zc - 1.25, wood)
	for i in 6:
		var at := Vector3(-0.98 + (i % 2) * 0.5, 0.78, 2.05 + floorf(i / 2.0) * 0.4)
		if at.z + 0.3 < zc - 1.25:
			for n in 3 + i % 2:
				r.box(at + Vector3(0, n * 0.045, 0), at + Vector3(0.36, n * 0.045 + 0.04, 0.3), cloth[(i + n * 2) % cloth.size()])


## Alfaiataria: a mesa de corte com o tecido aberto, a máquina de costura e um manequim de paletó.
static func _tailor(r: ShopBuilder.R, hw: float, zc: float, wood: Color, cloth: Array) -> void:
	_table(r, -1.15, 1.9, 0.05, zc - 1.2, wood)
	r.box(Vector3(-1.05, 0.78, 2.0), Vector3(-0.1, 0.79, zc - 1.55), cloth[0])
	r.box(Vector3(-1.05, 0.78, zc - 1.52), Vector3(-0.1, 0.88, zc - 1.3), cloth[2])
	r.box(Vector3(-0.62, 0.79, 2.15), Vector3(-0.2, 0.8, 2.19), Color(0.93, 0.8, 0.3, K_PLASTIC))       # a régua
	var x := hw - 0.75
	r.block(Vector3(x - 0.05, 0.0, zc - 1.5), Vector3(hw - 0.06, 0.74, zc - 0.75), wood)                 # a máquina de costura
	r.box(Vector3(x + 0.22, 0.74, zc - 1.32), Vector3(x + 0.38, 0.8, zc - 0.92), BLACK)
	r.box(Vector3(x + 0.24, 0.8, zc - 1.3), Vector3(x + 0.36, 1.02, zc - 1.2), BLACK)
	r.box(Vector3(x + 0.24, 1.0, zc - 1.3), Vector3(x + 0.36, 1.08, zc - 0.95), BLACK)
	r.box(Vector3(x + 0.27, 0.84, zc - 1.02), Vector3(x + 0.33, 1.0, zc - 0.96), CHROME)
	var m := Vector3(hw - 0.62, 0.0, 0.75)                                                                # o manequim
	r.cyl(m, 0.2, 0.18, 0.04, 10, BLACK)
	r.cyl(m + Vector3(0, 0.04, 0), 0.02, 0.02, 0.85, 6, CHROME)
	r.blob(m + Vector3(0, 1.0, 0), Vector3(0.17, 0.2, 0.13), cloth[0])
	r.blob(m + Vector3(0, 1.3, 0), Vector3(0.22, 0.24, 0.14), cloth[0])
	r.box(m + Vector3(-0.035, 1.12, -0.16), m + Vector3(0.035, 1.46, -0.12), cloth[3])
	r.cyl(m + Vector3(0, 1.52, 0), 0.055, 0.045, 0.1, 8, Color(0.85, 0.72, 0.55, K_MATTE))
	r.solid(m + Vector3(-0.2, 0.0, -0.2), m + Vector3(0.2, 1.6, 0.2))
	r.box(Vector3(hw - 0.05, 0.5, 1.6), Vector3(hw - 0.02, 2.05, 2.35), wood)                              # o espelho de corpo inteiro
	r.box(Vector3(hw - 0.06, 0.56, 1.66), Vector3(hw - 0.05, 1.99, 2.29), MIRROR)


# ------------------------------------------------------------------ peças

## Caixa registradora, virada para a porta.
static func _till(r: ShopBuilder.R, x: float, z: float, y: float) -> void:
	r.box(Vector3(x - 0.22, y, z - 0.17), Vector3(x + 0.22, y + 0.11, z + 0.17), BLACK)
	r.box(Vector3(x - 0.17, y + 0.11, z + 0.04), Vector3(x + 0.17, y + 0.33, z + 0.07), Color(0.3, 0.6, 0.8, K_EMISSIVE), Vector2(0.9, 0.9))


static func _table(r: ShopBuilder.R, x0: float, z0: float, x1: float, z1: float, wood: Color) -> void:
	r.block(Vector3(x0, 0.72, z0), Vector3(x1, 0.78, z1), wood.lightened(0.1))
	r.solid(Vector3(x0 + 0.05, 0.0, z0 + 0.05), Vector3(x1 - 0.05, 0.72, z1 - 0.05))
	for x: float in [x0 + 0.05, x1 - 0.11]:
		for z: float in [z0 + 0.05, z1 - 0.11]:
			r.box(Vector3(x, 0.0, z), Vector3(x + 0.06, 0.72, z + 0.06), wood)


## Arara ao longo de z: a barra, os pés e as peças penduradas, cada uma de uma cor e um comprimento.
static func _rack(r: ShopBuilder.R, x: float, z0: float, z1: float, cloth: Array, rng: RandomNumberGenerator, drop: float) -> void:
	r.box(Vector3(x - 0.015, 1.62, z0), Vector3(x + 0.015, 1.65, z1), CHROME)
	for z: float in [z0, z1 - 0.03]:
		r.box(Vector3(x - 0.015, 0.0, z), Vector3(x + 0.015, 1.65, z + 0.03), CHROME)
		r.box(Vector3(x - 0.25, 0.0, z), Vector3(x + 0.25, 0.04, z + 0.03), CHROME)
	var z := z0 + 0.1
	while z < z1 - 0.12:
		var c: Color = cloth[rng.randi() % cloth.size()]
		var h := drop * rng.randf_range(0.82, 1.08)
		var w := rng.randf_range(0.17, 0.2)
		r.box(Vector3(x - w - 0.04, 1.33, z), Vector3(x + w + 0.04, 1.56, z + 0.05), c)            # os ombros
		r.box(Vector3(x - w, 1.56 - h, z), Vector3(x + w, 1.33, z + 0.05), c.darkened(0.06))
		z += rng.randf_range(0.085, 0.13)
	r.solid(Vector3(x - 0.25, 0.0, z0), Vector3(x + 0.25, 1.65, z1))


## Prateleiras de parede, viradas para a porta, com pilhas de `wide` metros.
static func _piles(r: ShopBuilder.R, mn: Vector3, mx: Vector3, wood: Color, cloth: Array, rng: RandomNumberGenerator, wide: float) -> void:
	r.block(Vector3(mn.x, 0.0, mn.z), Vector3(mx.x, 0.34, mx.z), wood)
	r.solid(Vector3(mn.x, 0.34, mn.z), mx)
	for x: float in [mn.x, mx.x - 0.04]:
		r.box(Vector3(x, 0.34, mn.z), Vector3(x + 0.04, mx.y, mx.z), wood)
	for lv in 4:
		var y := 0.34 + lv * 0.44
		r.box(Vector3(mn.x, y, mn.z), Vector3(mx.x, y + 0.03, mx.z), wood)
		var x := mn.x + 0.09
		while x + wide < mx.x - 0.05:
			for n in rng.randi_range(2, 4):
				var c: Color = cloth[rng.randi() % cloth.size()]
				r.front(Vector3(x, y + 0.03 + n * 0.07, mn.z + 0.05), Vector3(x + wide, y + 0.095 + n * 0.07, mx.z - 0.03), c, Vector3.FORWARD)
			x += wide + 0.07


## Provador no canto do fundo: parede de lado e cortina na frente.
static func _fitting_room(r: ShopBuilder.R, hw: float, d: float, curtain: Color, wood: Color) -> void:
	var x1 := -hw + 1.2
	r.block(Vector3(x1, 0.0, d - 1.15), Vector3(x1 + 0.05, 2.1, d - 0.02), wood.lightened(0.12))
	r.box(Vector3(-hw + 0.02, 2.06, d - 1.17), Vector3(x1 + 0.05, 2.1, d - 1.13), CHROME)
	var x := -hw + 0.04
	while x < x1 - 0.05:
		r.box(Vector3(x, 0.16, d - 1.17), Vector3(x + 0.1, 2.06, d - 1.12), curtain)
		r.box(Vector3(x + 0.1, 0.16, d - 1.15), Vector3(x + 0.16, 2.06, d - 1.12), curtain.darkened(0.18))
		x += 0.16
	r.solid(Vector3(-hw, 0.0, d - 1.17), Vector3(x1, 2.1, d - 1.12))
