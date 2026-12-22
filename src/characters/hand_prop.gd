class_name HandProp
extends BoneAttachment3D
## Objeto pequeno preso à mão de um personagem: celular de quem filma, rádio, documento. As malhas
## são geradas em código e ficam em cache por tipo. No referencial da mão (braço em repouso): −Y
## aponta para os dedos, −Z para a frente do corpo.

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
