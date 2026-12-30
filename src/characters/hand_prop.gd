class_name HandProp
extends BoneAttachment3D
## Objeto preso ao corpo de um personagem: o que se tem na mão (celular de quem filma, rádio, documento,
## arma, prancheta), o que se come e se bebe (FOOD, para a pose "snack") e a carga que se leva nos braços (LOADS, presa
## ao peito, para as poses "carry" e "read"). As
## malhas são geradas em código e ficam em cache por tipo. No referencial da mão (braço em repouso):
## −Y aponta para os dedos, −Z para a frente do corpo. Com o braço esticado para a frente, −Y é a
## direção da mira e −Z é "para cima".

const MUZZLE := Vector3(0.0, -0.27, -0.06)      # boca da arma, no referencial da mão

const HELD := ["celular", "radio", "documento", "pistola", "revolver", "enguia", "prancheta"]
const FOOD := ["cafe", "suco", "garrafa", "pao", "salgado", "fruta", "doce"]
const LOADS := ["caixa", "saco", "caixote", "placas", "bandeja", "jornal"]
const BITE := Vector3(0.0, -0.092, -0.088)      # o que chega à boca na pose "snack", no referencial da mão
const IN_ARMS := Vector3(0.0, -0.05, -0.3)      # onde a carga se apoia nos antebraços, a partir do osso do peito

static var _cache: Dictionary = {}


static func attach(skeleton: Skeleton3D, kind: String, left: bool = false) -> HandProp:
	var p := HandProp.new()
	p.name = "Prop_" + kind
	p.bone_name = "Chest" if kind in LOADS else ("Hand.L" if left else "Hand.R")
	skeleton.add_child(p)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh_for(kind)
	mi.visibility_range_end = 45.0
	p.add_child(mi)
	return p


static func mesh_for(kind: String) -> ArrayMesh:
	if _cache.has(kind):
		return _cache[kind]
	var mb := MeshBuilder.new()
	match kind:
		"celular":
			_phone(mb)
		"telefonema":
			_phone_at_ear(mb)
		"radio":
			_radio(mb)
		"documento":
			_card(mb)
		"pistola":
			_pistol(mb)
		"revolver":
			_revolver(mb)
		"enguia":
			_stunner(mb)
		"prancheta":
			_clipboard(mb)
		"caixa":
			_cardboard_box(mb)
		"saco":
			_sack(mb)
		"caixote":
			_fish_crate(mb)
		"placas":
			_plates(mb)
		"bandeja":
			_tray(mb)
		"jornal":
			_newspaper(mb)
		"cafe":
			_glass(mb, 0.075, Vector2(0.022, 0.028), Color(0.93, 0.93, 0.9, Materials.K_PLASTIC), Color(0.16, 0.08, 0.04, Materials.K_PLASTIC))
		"suco":
			_glass(mb, 0.13, Vector2(0.026, 0.034), Color(0.95, 0.62, 0.16, Materials.K_PLASTIC), Color(0.98, 0.72, 0.24, Materials.K_PLASTIC))
		"garrafa":
			_bottle(mb)
		"pao":
			_bread(mb)
		"salgado":
			_pastry(mb)
		"fruta":
			_banana(mb)
		"doce":
			_sweet(mb)
		_:
			push_warning("[HandProp] objeto desconhecido: %s" % kind)
			_card(mb)
	var m := mb.commit(Materials.get_material("prop"))
	_cache[kind] = m
	return m


## Celular de lado, com a tela virada para quem segura (pose "film" ou "phone").
static func _phone(mb: MeshBuilder) -> void:
	var tilt := Transform3D(Basis(Vector3.RIGHT, -0.68), Vector3(0.0, -0.105, -0.028))
	mb.add_box_xf(tilt, Vector3(0.15, 0.011, 0.076), Color(0.06, 0.06, 0.07, Materials.K_PLASTIC))
	var screen := tilt * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0062, 0.0))
	mb.add_box_xf(screen, Vector3(0.138, 0.002, 0.066), Color(0.55, 0.68, 0.8, Materials.K_EMISSIVE), Vector2(0.9, 0.9))


## O mesmo celular ao longo da palma, com a tela para o rosto (pose "call").
static func _phone_at_ear(mb: MeshBuilder) -> void:
	mb.add_box(Vector3(-0.036, -0.17, -0.05), Vector3(-0.025, -0.02, 0.026), Color(0.06, 0.06, 0.07, Materials.K_PLASTIC))
	mb.add_box(Vector3(-0.038, -0.164, -0.045), Vector3(-0.036, -0.026, 0.021), Color(0.55, 0.68, 0.8, Materials.K_EMISSIVE), Vector2(0.4, 0.4))


static func _radio(mb: MeshBuilder) -> void:
	var c := Color(0.07, 0.07, 0.08, Materials.K_PLASTIC)
	mb.add_box(Vector3(-0.025, -0.14, -0.05), Vector3(0.025, -0.01, -0.015), c)
	mb.add_box(Vector3(0.008, -0.21, -0.04), Vector3(0.016, -0.14, -0.03), c)


## Documento preso pela ponta dos dedos, virado de lado: deitado na palma, só se via o fio dele.
static func _card(mb: MeshBuilder) -> void:
	var tilt := Transform3D(Basis(Vector3.UP, 0.85), Vector3(0.0, -0.128, -0.012))
	mb.add_box_xf(tilt, Vector3(0.104, 0.076, 0.004), Color(0.72, 0.82, 0.74, Materials.K_PLASTIC))
	for face: float in [-1.0, 1.0]:
		mb.add_box_xf(tilt * Transform3D(Basis.IDENTITY, Vector3(-0.03 * face, -0.002, 0.0022 * face)), Vector3(0.028, 0.042, 0.001), Color(0.35, 0.4, 0.42, Materials.K_MATTE))
		for k in 3:
			mb.add_box_xf(tilt * Transform3D(Basis.IDENTITY, Vector3(0.017 * face, 0.016 - 0.016 * k, 0.0022 * face)), Vector3(0.05, 0.005, 0.001), Color(0.42, 0.5, 0.46, Materials.K_MATTE))


## Prancheta de conferente, deitada no antebraço esquerdo (pose "work").
static func _clipboard(mb: MeshBuilder) -> void:
	var tilt := Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3(0.06, -0.1, -0.055))
	mb.add_box_xf(tilt, Vector3(0.23, 0.32, 0.008), Color(0.36, 0.23, 0.13, Materials.K_PAINT))
	mb.add_box_xf(tilt * Transform3D(Basis.IDENTITY, Vector3(0.0, -0.012, -0.006)), Vector3(0.205, 0.28, 0.003), Color(0.9, 0.9, 0.86, Materials.K_MATTE))
	mb.add_box_xf(tilt * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.145, -0.009)), Vector3(0.09, 0.03, 0.012), Color(0.6, 0.62, 0.64, Materials.K_METAL))


static func _cardboard_box(mb: MeshBuilder) -> void:
	var c := IN_ARMS + Vector3(0.0, 0.15, 0.0)
	var card := Color(0.66, 0.49, 0.31, Materials.K_MATTE)
	mb.add_box_xf(Transform3D(Basis.IDENTITY, c), Vector3(0.44, 0.3, 0.32), card)
	mb.add_box_xf(Transform3D(Basis.IDENTITY, c), Vector3(0.07, 0.303, 0.323), Color(0.78, 0.66, 0.46, Materials.K_PLASTIC))
	mb.add_box_xf(Transform3D(Basis.IDENTITY, c + Vector3(-0.13, 0.03, -0.161)), Vector3(0.1, 0.07, 0.002), Color(0.92, 0.91, 0.87, Materials.K_MATTE))


## Saco de café, atravessado nos braços.
static func _sack(mb: MeshBuilder) -> void:
	var c := IN_ARMS + Vector3(0.0, 0.125, 0.0)
	var jute := Color(0.71, 0.58, 0.4, Materials.K_MATTE)
	mb.add_rounded_box(Transform3D(Basis(Vector3.BACK, 0.05), c), Vector3(0.68, 0.25, 0.36), 0.11, jute, 3)
	for side: float in [-1.0, 1.0]:
		mb.add_tube(c + Vector3(0.32 * side, 0.0, 0.0), c + Vector3(0.39 * side, 0.01, 0.0), 0.075, 0.035, 8, jute.darkened(0.08))
	mb.add_box_xf(Transform3D(Basis(Vector3.BACK, 0.05), c + Vector3(0.0, 0.0, -0.181)), Vector3(0.26, 0.1, 0.002), Color(0.24, 0.34, 0.27, Materials.K_MATTE))


## Caixote de plástico com peixe no gelo.
static func _fish_crate(mb: MeshBuilder) -> void:
	var c := IN_ARMS + Vector3(0.0, 0.11, 0.0)
	var blue := Color(0.12, 0.36, 0.62, Materials.K_PLASTIC)
	var ice := Color(0.86, 0.92, 0.95, Materials.K_PLASTIC)
	var fish := Color(0.55, 0.6, 0.64, Materials.K_METAL)
	mb.add_box_xf(Transform3D(Basis.IDENTITY, c + Vector3(0.0, -0.02, 0.0)), Vector3(0.52, 0.18, 0.34), blue)
	for side: float in [-1.0, 1.0]:
		mb.add_box_xf(Transform3D(Basis.IDENTITY, c + Vector3(0.0, 0.085, 0.165 * side)), Vector3(0.54, 0.035, 0.022), blue.lightened(0.1))
		mb.add_box_xf(Transform3D(Basis.IDENTITY, c + Vector3(0.26 * side, 0.085, 0.0)), Vector3(0.022, 0.035, 0.34), blue.lightened(0.1))
	mb.add_box_xf(Transform3D(Basis.IDENTITY, c + Vector3(0.0, 0.074, 0.0)), Vector3(0.49, 0.02, 0.31), ice)
	for k in 4:
		var xf := Transform3D(Basis(Vector3.UP, 0.25 * (k - 1.5)) * Basis(Vector3.RIGHT, 0.12), c + Vector3(0.0, 0.092, -0.105 + 0.07 * k))
		mb.add_rounded_box(xf, Vector3(0.36, 0.045, 0.06), 0.022, fish.lerp(ice, 0.15 * (k % 2)), 2)


## Pilha de placas de carro, tortas umas sobre as outras.
static func _plates(mb: MeshBuilder) -> void:
	for k in 14:
		var c := IN_ARMS + Vector3(0.018 * sin(k * 2.1), 0.03 + 0.014 * k, 0.015 * cos(k * 1.7))
		var xf := Transform3D(Basis(Vector3.UP, 0.11 * sin(k * 3.3)), c)
		mb.add_box_xf(xf, Vector3(0.4, 0.009, 0.13), Color(0.9, 0.91, 0.92, Materials.K_METAL) if k % 5 != 3 else Color(0.62, 0.64, 0.66, Materials.K_METAL))
		mb.add_box_xf(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.055)), Vector3(0.4, 0.0105, 0.024), Color(0.1, 0.22, 0.55, Materials.K_PAINT))
		if k == 13:                          # a de cima mostra os caracteres
			for i in 7:
				mb.add_box_xf(xf * Transform3D(Basis.IDENTITY, Vector3(-0.15 + 0.05 * i, 0.0052, -0.012)), Vector3(0.028, 0.002, 0.066), Color(0.08, 0.08, 0.09, Materials.K_MATTE))


## Bandeja de alumínio com a garrafa térmica, os copos de café e um prato de pastel.
static func _tray(mb: MeshBuilder) -> void:
	var c := IN_ARMS + Vector3(0.0, 0.03, 0.0)
	var metal := Color(0.72, 0.74, 0.76, Materials.K_METAL)
	mb.add_box_xf(Transform3D(Basis.IDENTITY, c), Vector3(0.46, 0.012, 0.32), metal)
	for side: float in [-1.0, 1.0]:
		mb.add_box_xf(Transform3D(Basis.IDENTITY, c + Vector3(0.0, 0.014, 0.156 * side)), Vector3(0.46, 0.022, 0.01), metal)
		mb.add_box_xf(Transform3D(Basis.IDENTITY, c + Vector3(0.226 * side, 0.014, 0.0)), Vector3(0.01, 0.022, 0.32), metal)
	var flask := c + Vector3(-0.13, 0.006, 0.03)
	mb.add_cylinder(flask, 0.052, 0.05, 0.2, 14, Color(0.72, 0.13, 0.12, Materials.K_PLASTIC))
	mb.add_cylinder(flask + Vector3(0.0, 0.2, 0.0), 0.046, 0.036, 0.055, 14, Color(0.1, 0.1, 0.11, Materials.K_PLASTIC))
	for k in 5:
		var cup := c + Vector3(-0.03 + 0.062 * (k % 3), 0.006, -0.1 + 0.066 * floori(k / 3.0))
		mb.add_cylinder(cup, 0.018, 0.025, 0.05, 10, Color(0.93, 0.93, 0.9, Materials.K_PLASTIC))
		mb.add_cylinder(cup + Vector3(0.0, 0.05, 0.0), 0.022, 0.022, 0.001, 10, Color(0.16, 0.08, 0.04, Materials.K_PLASTIC))
	mb.add_cylinder(c + Vector3(0.12, 0.006, 0.08), 0.07, 0.085, 0.012, 16, Color(0.95, 0.95, 0.93, Materials.K_PLASTIC))
	for k in 3:
		mb.add_rounded_box(Transform3D(Basis(Vector3.UP, 0.5 * (k - 1)), c + Vector3(0.12, 0.032 + 0.012 * k, 0.08)), Vector3(0.11, 0.024, 0.062), 0.011,
			Color(0.82, 0.58, 0.24, Materials.K_MATTE), 2)


## Peça redonda de comer ou beber: `profile` vai do fundo à ponta em pares (raio, distância até a boca).
static func _turned(mb: MeshBuilder, profile: Array, col: Color) -> void:
	var up := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), BITE)
	mb.add_lathe(up, profile.map(func(p: Vector2) -> Vector2: return Vector2(p.x, -p.y)), 14, col)


## Copo com a beira na altura da boca: `r` é o raio no fundo e na beira.
static func _glass(mb: MeshBuilder, tall: float, r: Vector2, cup: Color, drink: Color) -> void:
	_turned(mb, [Vector2(0.0, tall), Vector2(r.x, tall), Vector2(r.y, 0.0), Vector2(r.y * 0.88, 0.0)], cup)
	_turned(mb, [Vector2(r.y * 0.88, 0.004), Vector2(0.0, 0.004)], drink)


static func _bottle(mb: MeshBuilder) -> void:
	_turned(mb, [Vector2(0.0, 0.215), Vector2(0.032, 0.215), Vector2(0.032, 0.075), Vector2(0.013, 0.03)], Color(0.62, 0.8, 0.88, Materials.K_PLASTIC))
	_turned(mb, [Vector2(0.0135, 0.034), Vector2(0.0135, 0.0), Vector2(0.0, 0.0)], Color(0.9, 0.92, 0.94, Materials.K_PLASTIC))
	_turned(mb, [Vector2(0.0326, 0.165), Vector2(0.0326, 0.105)], Color(0.14, 0.42, 0.78, Materials.K_MATTE))


## Pão francês num guardanapo.
static func _bread(mb: MeshBuilder) -> void:
	var c := BITE + Vector3(0.0, 0.0, 0.055)
	mb.add_rounded_box(Transform3D(Basis.IDENTITY, c), Vector3(0.062, 0.05, 0.125), 0.024, Color(0.78, 0.52, 0.24, Materials.K_MATTE), 3)
	mb.add_box_xf(Transform3D(Basis.IDENTITY, c), Vector3(0.064, 0.012, 0.118), Color(0.94, 0.8, 0.42, Materials.K_MATTE))
	mb.add_rounded_box(Transform3D(Basis.IDENTITY, c + Vector3(0.0, 0.0, 0.038)), Vector3(0.07, 0.058, 0.062), 0.02, Color(0.93, 0.93, 0.91, Materials.K_MATTE), 2)


## Pastel ou bolinho, dourado, com a ponta no papel.
static func _pastry(mb: MeshBuilder) -> void:
	var c := BITE + Vector3(0.0, 0.0, 0.052)
	mb.add_rounded_box(Transform3D(Basis.IDENTITY, c), Vector3(0.082, 0.026, 0.115), 0.012, Color(0.82, 0.58, 0.24, Materials.K_MATTE), 2)
	mb.add_box_xf(Transform3D(Basis.IDENTITY, c), Vector3(0.09, 0.006, 0.122), Color(0.73, 0.47, 0.17, Materials.K_MATTE))
	mb.add_rounded_box(Transform3D(Basis.IDENTITY, c + Vector3(0.0, 0.0, 0.036)), Vector3(0.088, 0.034, 0.055), 0.012, Color(0.9, 0.87, 0.79, Materials.K_MATTE), 2)


## Banana descascada pela metade.
static func _banana(mb: MeshBuilder) -> void:
	var peel := Color(0.93, 0.77, 0.16, Materials.K_PLASTIC)
	var at := func(z: float) -> Vector3: return BITE + Vector3(0.0, -0.9 * z * (0.13 - z), z)
	mb.add_tube(at.call(0.045), at.call(0.0), 0.0155, 0.003, 10, Color(0.97, 0.92, 0.74, Materials.K_MATTE))
	mb.add_tube(at.call(0.09), at.call(0.045), 0.018, 0.0175, 10, peel)
	mb.add_tube(at.call(0.135), at.call(0.09), 0.003, 0.018, 10, peel)
	for k in 3:
		var side := Vector3(cos(k * TAU / 3.0), sin(k * TAU / 3.0), 0.0)
		mb.add_tube(at.call(0.047) + side * 0.012, at.call(0.075) + side * 0.042, 0.009, 0.003, 6, peel.darkened(0.06))


## Paçoca, barra de cereal ou sacolé: um doce na embalagem aberta.
static func _sweet(mb: MeshBuilder) -> void:
	var c := BITE + Vector3(0.0, 0.0, 0.05)
	mb.add_rounded_box(Transform3D(Basis.IDENTITY, c), Vector3(0.034, 0.02, 0.1), 0.008, Color(0.72, 0.53, 0.32, Materials.K_MATTE), 2)
	mb.add_rounded_box(Transform3D(Basis.IDENTITY, c + Vector3(0.0, 0.0, 0.024)), Vector3(0.04, 0.026, 0.06), 0.008, Color(0.82, 0.22, 0.2, Materials.K_PLASTIC), 2)


## Jornal aberto diante do peito: duas folhas em ângulo, com título, foto e colunas.
static func _newspaper(mb: MeshBuilder) -> void:
	var paper := Color(0.86, 0.85, 0.8, Materials.K_MATTE)
	var ink := Color(0.24, 0.24, 0.25, Materials.K_MATTE)
	var spine := Transform3D(Basis(Vector3.RIGHT, -0.62), Vector3(0.0, 0.02, -0.37))
	for side: float in [-1.0, 1.0]:
		var page := spine * Transform3D(Basis(Vector3.UP, 0.2 * side), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0.135 * side, 0.0, 0.0))
		mb.add_box_xf(page, Vector3(0.27, 0.36, 0.003), paper)
		for face: float in [-1.0, 1.0]:
			var on := func(x: float, y: float) -> Transform3D: return page * Transform3D(Basis.IDENTITY, Vector3(x, y, 0.002 * face))
			mb.add_box_xf(on.call(0.0, 0.145), Vector3(0.22, 0.03, 0.001), ink)
			mb.add_box_xf(on.call(-0.05, 0.065), Vector3(0.12, 0.09, 0.001), Color(0.5, 0.52, 0.55, Materials.K_MATTE))
			for k in 9:
				mb.add_box_xf(on.call(0.065, 0.1 - 0.014 * k), Vector3(0.09, 0.005, 0.001), ink.lightened(0.35))
				mb.add_box_xf(on.call(-0.055 + 0.11 * (k % 2), -0.03 - 0.028 * floori(k / 2.0)), Vector3(0.095, 0.005, 0.001), ink.lightened(0.35))


## Boca da arma no mundo (clarão e rastro do disparo).
func muzzle() -> Vector3:
	return global_transform * MUZZLE


## Coronha inclinada, comum às três armas.
static func _grip(mb: MeshBuilder, col: Color, length: float = 0.105, width: float = 0.026) -> void:
	var xf := Transform3D(Basis(Vector3.RIGHT, 0.24), Vector3(0.0, -0.072, -0.004))
	mb.add_box_xf(xf, Vector3(width, 0.044, length), col)


static func _pistol(mb: MeshBuilder) -> void:
	var steel := Color(0.13, 0.14, 0.16, Materials.K_METAL)
	var frame := Color(0.07, 0.075, 0.085, Materials.K_PLASTIC)
	_grip(mb, frame)
	mb.add_box(Vector3(-0.0135, -0.262, -0.078), Vector3(0.0135, -0.052, -0.046), steel)          # ferrolho
	mb.add_box(Vector3(-0.0115, -0.235, -0.048), Vector3(0.0115, -0.06, -0.033), frame)           # armação
	mb.add_box(Vector3(-0.0055, -0.266, -0.069), Vector3(0.0055, -0.26, -0.057), Color(0.02, 0.02, 0.02, Materials.K_MATTE))
	mb.add_box(Vector3(-0.002, -0.256, -0.084), Vector3(0.002, -0.248, -0.078), frame)             # massa de mira
	mb.add_box(Vector3(-0.007, -0.066, -0.084), Vector3(0.007, -0.058, -0.078), frame)
	mb.add_tube(Vector3(0, -0.098, -0.034), Vector3(0, -0.128, -0.012), 0.003, 0.003, 5, frame)     # guarda-mato
	mb.add_tube(Vector3(0, -0.128, -0.012), Vector3(0, -0.15, -0.034), 0.003, 0.003, 5, frame)


static func _revolver(mb: MeshBuilder) -> void:
	var steel := Color(0.3, 0.31, 0.33, Materials.K_METAL)
	_grip(mb, Color(0.24, 0.14, 0.08, Materials.K_PAINT), 0.095, 0.024)
	mb.add_box(Vector3(-0.01, -0.155, -0.075), Vector3(0.01, -0.055, -0.035), steel)
	mb.add_tube(Vector3(0, -0.15, -0.063), Vector3(0, -0.262, -0.063), 0.0085, 0.008, 8, steel)
	mb.add_tube(Vector3(0, -0.098, -0.054), Vector3(0, -0.138, -0.054), 0.019, 0.019, 10, steel.darkened(0.15))
	mb.add_box(Vector3(-0.002, -0.262, -0.078), Vector3(0.002, -0.25, -0.07), steel)
	mb.add_tube(Vector3(0, -0.095, -0.034), Vector3(0, -0.13, -0.014), 0.003, 0.003, 5, steel)


## Dispositivo de choque: corpo quadrado amarelo, bem diferente de uma pistola.
static func _stunner(mb: MeshBuilder) -> void:
	var body := Color(0.93, 0.72, 0.06, Materials.K_PLASTIC)
	var dark := Color(0.09, 0.09, 0.1, Materials.K_PLASTIC)
	_grip(mb, dark, 0.1, 0.03)
	mb.add_box(Vector3(-0.019, -0.215, -0.082), Vector3(0.019, -0.055, -0.036), body)
	mb.add_box(Vector3(-0.021, -0.252, -0.085), Vector3(0.021, -0.213, -0.033), dark)
	for sx: float in [-0.009, 0.009]:
		mb.add_box(Vector3(sx - 0.003, -0.256, -0.064), Vector3(sx + 0.003, -0.251, -0.054), Color(0.5, 0.8, 1.0, Materials.K_EMISSIVE))
