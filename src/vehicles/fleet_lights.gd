class_name FleetLights
extends Node3D
## A luz que os carros do trânsito jogam na rua à noite. No chão, manchas somadas, todas numa MultiMesh só: o facho
## na frente, o vermelho atrás e o salão aceso dos ônibus. Nos mais perto da câmera, conforme o perfil de qualidade,
## um refletor de verdade (`car_lamps`), que ilumina também gente, muros e outros carros.

const BEAM := Vector2(9.0, 19.0)         # largura e comprimento da mancha dos faróis (m)
const TAIL := Vector2(3.4, 2.6)
const NARROW := Vector2(0.62, 0.9)       # moto: um farol e uma lanterna só
const CABIN := Vector2(3.6, 0.6)         # quanto a luz do salão passa da lataria, para os lados e para as pontas
const HEAD_COLOR := Color(1.0, 0.93, 0.8)
const TAIL_COLOR := Color(1.0, 0.1, 0.06)
const CABIN_COLOR := Color(0.8, 0.93, 1.0)
const LIFT := 0.2                        # acima da pista, para a mancha passar também por cima da calçada
const LOW := 0.035                       # o vermelho vai rente ao asfalto: na altura do facho, riscava a roda do carro de trás
const REACH := 170.0                     # mais longe que isto o chão quase não aparece
const LAMP_REACH := 55.0                 # refletor de verdade, só até aqui
const LAMP_ENERGY := 3.4
const CHOOSE_EVERY := 0.25
const FADE := 3.0


## Um refletor de verdade e o carro que está com ele.
class Lamp:
	var light := SpotLight3D.new()
	var car: FleetCar = null
	var next: FleetCar = null
	var k := 0.0


var _mm := MultiMesh.new()
var _node := MultiMeshInstance3D.new()
var _buf := PackedFloat32Array()
var _room := 0
var _lamps: Array[Lamp] = []
var _near: Array = []                    # [distância, carro, onde ele está] de quem pode ganhar um refletor
var _where: Dictionary = {}              # FleetCar → onde ele está neste quadro
var _t := 0.0


func setup(reach: AABB) -> void:
	name = "Fachos"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = _sheet()
	_mm.custom_aabb = reach
	_node.name = "Chao"
	_node.multimesh = _mm
	_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_node.visible = false
	add_child(_node)
	apply_profile()


## Um metro quadrado deitado, do para-choque (z = 0) para a frente (z = −1).
static func _sheet() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(-0.5, 0, -1), Vector3(0.5, 0, -1), Vector3(0.5, 0, 0)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/road_glow.gdshader")
	m.surface_set_material(0, mat)
	return m


func apply_profile() -> void:
	var n := int(Settings.profile.get("car_lamps", 0))
	while _lamps.size() > n:
		_lamps.pop_back().light.queue_free()
	while _lamps.size() < n:
		var l := Lamp.new()
		l.light.name = "Farol%d" % _lamps.size()
		l.light.light_color = Color(1.0, 0.95, 0.86)
		l.light.spot_range = 30.0
		l.light.spot_angle = 38.0
		l.light.spot_angle_attenuation = 1.5
		l.light.spot_attenuation = 0.9
		l.light.light_specular = 0.4
		l.light.shadow_enabled = false
		l.light.visible = false
		add_child(l.light)
		_lamps.append(l)


# ------------------------------------------------------------------ a cada quadro

## Este carro da frota, desenhado em `xf` a `d` metros da câmera, está de luz acesa.
func add(c: FleetCar, xf: Transform3D, d: float) -> void:
	var real := 0.0
	if d < LAMP_REACH and not _lamps.is_empty():
		_near.append([d, c])
		_where[c] = xf
		for l in _lamps:
			if l.car == c:
				real = l.k
	_cast(xf, c.half, c.lights, d, real)


## Os que são Vehicle (a viatura, os que acordaram) têm refletor próprio; falta o facho no asfalto.
func add_vehicles(eye: Vector3) -> void:
	for v in Vehicle.lit:
		if v.visible:
			var xf := v.get_global_transform_interpolated()
			_cast(xf, v.dims * 0.5, v.visual.lights, xf.origin.distance_to(eye), 0.3)


func _cast(xf: Transform3D, half: Vector3, lights: int, d: float, real: float) -> void:
	var k := TimeOfDay.night * (1.0 - smoothstep(REACH * 0.7, REACH, d))
	if k < 0.02:
		return
	var nose := half.z - 0.15
	var size := NARROW if half.x < 0.6 else Vector2.ONE
	_put(xf, -nose, BEAM * size, HEAD_COLOR * (k * 0.62 * (1.0 - 0.45 * real)), 0.0, false)
	_put(xf, nose, TAIL * size, TAIL_COLOR * (k * (0.3 if lights & Vehicle.Light.STOP else 0.11)), 1.0, true)
	if half.y > 1.3 and half.z > 4.0:
		_put(xf, nose + CABIN.y, Vector2(half.x + CABIN.x, half.z + CABIN.y) * 2.0, CABIN_COLOR * (k * 0.34), 1.0, false)


## Uma mancha a partir de `z` (no eixo do carro), para a frente ou, com `back`, para trás.
func _put(xf: Transform3D, z: float, size: Vector2, col: Color, shape: float, back: bool) -> void:
	var way := -1.0 if back else 1.0
	var x := xf.basis.x * (size.x * way)
	var y := xf.basis.y
	var f := xf.basis.z * (size.y * way)
	var o := xf * Vector3(0.0, LIFT, z)
	if back:                              # deitado no chão, mesmo com o carro de frente baixa ou empinada
		x.y = 0.0
		y = Vector3.UP
		f.y = 0.0
		o.y = maxf(xf.origin.y, 0.0) + LOW
	_buf.append_array([x.x, y.x, f.x, o.x, x.y, y.y, f.y, o.y, x.z, y.z, f.z, o.z, col.r, col.g, col.b, shape])


func flush(delta: float) -> void:
	@warning_ignore("integer_division")
	var n := _buf.size() / 16
	_node.visible = n > 0
	if n > 0:
		if n > _room:
			_room = nearest_po2(n)
			_mm.instance_count = _room
		_mm.visible_instance_count = n
		_buf.resize(_room * 16)
		RenderingServer.multimesh_set_buffer(_mm.get_rid(), _buf)
		_buf.clear()
	_shine(delta)


# ------------------------------------------------------------------ refletores de verdade

func _shine(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = CHOOSE_EVERY
		_choose()
	for l in _lamps:
		if l.car != l.next and l.k <= 0.0:
			l.car = l.next
		var on := l.car != null and l.car == l.next and _where.has(l.car)
		l.k = move_toward(l.k, 1.0 if on else 0.0, delta * FADE)
		l.light.visible = l.k > 0.0 and _where.has(l.car)
		if not l.light.visible:
			if not _where.has(l.car):
				l.k = 0.0
			continue
		l.light.light_energy = LAMP_ENERGY * l.k * TimeOfDay.night
		var at: Transform3D = _where[l.car]
		l.light.global_transform = at * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-5.0)), Vector3(0.0, 0.75, -l.car.half.z - 0.05))
	_near.clear()
	_where.clear()


## Os mais perto ficam com os refletores. Quem já tem o seu só o perde para alguém bem mais perto.
func _choose() -> void:
	if _lamps.is_empty():
		return
	for e: Array in _near:
		if _lamps.any(func(l: Lamp) -> bool: return l.car == e[1]):
			e[0] = float(e[0]) - 6.0
	_near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var want: Array = []
	for i in mini(_near.size(), _lamps.size()):
		want.append(_near[i][1])
	for l in _lamps:
		if want.has(l.car):
			l.next = l.car
			want.erase(l.car)
		else:
			l.next = null
	for l in _lamps:
		if l.next == null and not want.is_empty():
			l.next = want.pop_front()
