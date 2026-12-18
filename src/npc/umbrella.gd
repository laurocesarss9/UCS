class_name Umbrella
extends Node3D
## Guarda-chuva aberto preso à mão direita (pose "umbrella" do HumanoidRig).
## Malhas em cache por cor; o nó é filho do rig e acompanha a escala do personagem.

const GRIP := Vector3(0.26, 1.3, -0.38)
const TOP := Vector3(0.17, 2.08, -0.22)
const RADIUS := 0.56
const DROP := 0.26
const SEGMENTS := 8

static var _cache: Dictionary = {}


var color := Color()
var _mi: MeshInstance3D


static func create(col: Color) -> Umbrella:
	var u := Umbrella.new()
	u.name = "GuardaChuva"
	u._mi = MeshInstance3D.new()
	u._mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	u.add_child(u._mi)
	u.set_color(col)
	return u


func set_color(col: Color) -> void:
	color = col
	_mi.mesh = _mesh_for(col)


func set_shadow(on: bool) -> void:
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _mesh_for(col: Color) -> ArrayMesh:
	var key := col.to_html(false)
	if _cache.has(key):
		return _cache[key]
	var mb := MeshBuilder.new()
	var metal := Color(0.2, 0.2, 0.22, Materials.K_METAL)
	mb.add_tube(GRIP, TOP, 0.009, 0.009, 5, metal)
	mb.add_tube(GRIP, GRIP + Vector3(0, -0.12, 0.03), 0.016, 0.016, 5, Color(0.12, 0.08, 0.05, Materials.K_PLASTIC))
	var fabric := col
	fabric.a = Materials.K_MATTE
	var inner := col.darkened(0.25)
	inner.a = Materials.K_MATTE
	var apex := TOP + Vector3(0, 0.02, 0)
	for i in SEGMENTS:
		var a0 := TAU * i / SEGMENTS
		var a1 := TAU * (i + 1) / SEGMENTS
		var p0 := TOP + Vector3(cos(a0) * RADIUS, -DROP, sin(a0) * RADIUS)
		var p1 := TOP + Vector3(cos(a1) * RADIUS, -DROP, sin(a1) * RADIUS)
		var n := (p0 - apex).cross(p1 - apex).normalized()
		if n.y < 0.0:
			n = -n
		mb.add_tri(apex, p0, p1, n, fabric, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		mb.add_tri(apex, p1, p0, -n, inner, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	var m := mb.commit(Materials.get_material("prop"))
	_cache[key] = m
	return m
