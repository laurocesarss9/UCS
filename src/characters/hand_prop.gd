class_name HandProp
extends BoneAttachment3D
## Objeto pequeno preso à mão de um personagem: celular de quem filma, rádio, documento, arma. As
## malhas são geradas em código e ficam em cache por tipo. No referencial da mão (braço em repouso):
## −Y aponta para os dedos, −Z para a frente do corpo. Com o braço esticado para a frente, −Y é a
## direção da mira e −Z é "para cima".

const MUZZLE := Vector3(0.0, -0.27, -0.06)      # boca da arma, no referencial da mão

static var _cache: Dictionary = {}


static func attach(skeleton: Skeleton3D, kind: String, left: bool = false) -> HandProp:
	var p := HandProp.new()
	p.name = "Prop_" + kind
	p.bone_name = "Hand.L" if left else "Hand.R"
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


static func _radio(mb: MeshBuilder) -> void:
	var c := Color(0.07, 0.07, 0.08, Materials.K_PLASTIC)
	mb.add_box(Vector3(-0.025, -0.14, -0.05), Vector3(0.025, -0.01, -0.015), c)
	mb.add_box(Vector3(0.008, -0.21, -0.04), Vector3(0.016, -0.14, -0.03), c)


static func _card(mb: MeshBuilder) -> void:
	mb.add_box(Vector3(-0.045, -0.125, -0.006), Vector3(0.045, -0.062, -0.002), Color(0.72, 0.82, 0.74, Materials.K_PLASTIC))
	mb.add_box(Vector3(-0.038, -0.118, -0.0075), Vector3(-0.012, -0.08, -0.0055), Color(0.35, 0.4, 0.42, Materials.K_MATTE))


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
