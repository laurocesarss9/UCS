class_name TrafficLights
extends Node3D
## Acende os semáforos do mapa (os postes são do PropBuilder): uma MultiMesh com as lentes de todas as
## cabeças e outra com o clarão delas. Só mexe em quem mudou de fase.

const RADIUS := 0.105
const EVERY := 0.1

var plan: SignalPlan

var _heads: Dictionary = {}              # "cruzamento/grupo" → [cruzamento, grupo, [instâncias]]
var _shown: Dictionary = {}
var _lens := MultiMesh.new()
var _halo := MultiMesh.new()
var _t := 0.0


func setup(layout: CityLayout, p: SignalPlan) -> void:
	name = "Semaforos"
	plan = p
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var places: Array[Transform3D] = []
	for pr: Dictionary in layout.props:
		if pr.type != "traffic_light":
			continue
		var xf := Transform3D(Basis(Vector3.UP, float(pr.yaw)), pr.pos)
		var j := layout.streets.junctions[int(pr.junction)]
		var key := "%d/%d" % [j.id, int(pr.group)]
		if not _heads.has(key):
			_heads[key] = [j, int(pr.group), []]
		for head in PropBuilder.signal_heads(float(pr.arm)):
			(_heads[key][2] as Array).append(places.size())
			places.append(xf * Transform3D(Basis.IDENTITY, head))
	_fill(_lens, _lens_mesh(), "Lentes", places)
	_fill(_halo, _halo_mesh(), "Clarao", places)
	_update()


## Quantas cabeças mostram a fase deste grupo do cruzamento.
func heads_of(j: RoadNetwork.Junction, group: int) -> int:
	var h: Array = _heads.get("%d/%d" % [j.id, group], [])
	return (h[2] as Array).size() if not h.is_empty() else 0


func _fill(mm: MultiMesh, mesh: Mesh, title: String, places: Array[Transform3D]) -> void:
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = places.size()
	for i in places.size():
		mm.set_instance_transform(i, places[i])
	var node := MultiMeshInstance3D.new()
	node.name = title
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


static func _lens_mesh() -> Mesh:
	var b := MeshBuilder.new()
	for k in 3:
		var c := Vector3(0, 0.3 - 0.3 * k, -0.02)
		var uv2 := Vector2(k, 0)
		for i in 14:
			var a0 := TAU * i / 14.0
			var a1 := TAU * (i + 1) / 14.0
			var u := Vector2(cos(a0), sin(a0))
			var v := Vector2(cos(a1), sin(a1))
			b.add_tri(c, c + Vector3(u.x, u.y, 0) * RADIUS, c + Vector3(v.x, v.y, 0) * RADIUS, Vector3.FORWARD, Color.WHITE,
				Vector2.ZERO, u, v, uv2)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/signal_lens.gdshader")
	return b.commit(m)


static func _halo_mesh() -> Mesh:
	var b := MeshBuilder.new()
	for k in 3:
		var c := Vector3(0, 0.3 - 0.3 * k, -0.02)
		var first := b.vertex_count()
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			b._push(c, Vector3.FORWARD, Color.WHITE, corner, Vector2(k, 0))
		b.indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/signal_halo.gdshader")
	return b.commit(m)


func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = EVERY
		_update()


func _update() -> void:
	for key: String in _heads:
		var h: Array = _heads[key]
		var lit: int = [0, 1, 2, 3][plan.aspect(h[0], h[1])]
		if _shown.get(key, -1) == lit:
			continue
		_shown[key] = lit
		for i: int in h[2]:
			var c := Color(lit, float((h[0] as RoadNetwork.Junction).id % 7) / 7.0, 0, 0)
			_lens.set_instance_custom_data(i, c)
			_halo.set_instance_custom_data(i, c)
