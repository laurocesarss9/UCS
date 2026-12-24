class_name StreetLights
extends Node3D
## Iluminação pública real apenas onde importa: um pequeno conjunto de OmniLight3D (tamanho pelo
## perfil de qualidade) é redistribuído entre os postes mais próximos da câmera, com fade, à noite.
## No resto da cidade, e no perfil que não tem nenhuma, a luz vem do LampMap e das lentes emissivas.

## Nas ruas e avenidas, LED de tom quente; no casario do Centro e no morro, a luz amarela de antes.
## `energy` e `range`: a lâmpada de verdade; `height` (dá o tamanho da mancha) e `force`: o LampMap.
const TYPE_LIGHT := {
	"street": {"color": Color(1.0, 0.94, 0.85), "energy": 5.5, "range": 15.0, "height": 7.5, "force": 0.5},
	"avenue": {"color": Color(1.0, 0.94, 0.85), "energy": 7.0, "range": 21.0, "height": 9.5, "force": 0.5},
	"tall": {"color": Color(1.0, 0.94, 0.85), "energy": 7.0, "range": 21.0, "height": 9.5, "force": 0.5},
	"beach": {"color": Color(0.94, 0.96, 1.0), "energy": 8.0, "range": 25.0, "height": 9.5, "force": 0.55},
	"colonial": {"color": Color(1.0, 0.82, 0.56), "energy": 2.0, "range": 9.0, "height": 4.2, "force": 0.4},
	"favela_wall": {"color": Color(1.0, 0.74, 0.45), "energy": 1.5, "range": 7.5, "height": 3.2, "force": 0.4},
	"yard": {"color": Color(0.9, 0.94, 1.0), "energy": 3.0, "range": 17.0, "height": 9.0, "force": 0.55},
	"shelter": {"color": Color(0.93, 0.97, 1.0), "energy": 1.0, "range": 5.5, "height": 2.4, "force": 0.4},
	"canopy": {"color": Color(0.94, 0.97, 1.0), "energy": 2.4, "range": 10.0, "height": 4.2, "force": 0.5},
	"underdeck": {"color": Color(0.95, 0.97, 1.0), "energy": 3.0, "range": 13.0, "height": 6.0, "force": 0.5},
	"tunnel": {"color": Color(1.0, 0.95, 0.86), "energy": 4.0, "range": 14.0, "height": 9.5, "force": 0.42, "always": true},
}
const NEAR := 0.6                        # força do LampMap perto da câmera, onde há lâmpadas de verdade
const UPDATE_EVERY := 0.25
const MAX_DIST := 70.0

var time_of_day: Node = null
var _heads := PackedVector3Array()
var _types: Array[String] = []
var _always := PackedInt32Array()        # as que não apagam de dia (túnel)
var _lights: Array[OmniLight3D] = []
var _assigned: PackedInt32Array = PackedInt32Array()
var _fade: PackedFloat32Array = PackedFloat32Array()
var _wanted: Dictionary = {}
var _timer := 0.0


func setup(layout: CityLayout, count: int, tod: Node) -> void:
	time_of_day = tod
	var looks: Array = []
	for lamp in layout.lamps:
		var look: Dictionary = TYPE_LIGHT.get(lamp.type, TYPE_LIGHT.street)
		if lamp.has("way"):
			look = look.merged({"way": lamp.way, "s": lamp.s})
		for key: String in ["head", "head2"]:
			if lamp.has(key):
				if look.has("always"):
					_always.append(_heads.size())
				_heads.append(lamp[key])
				_types.append(lamp.type)
				looks.append(look)
	for pr in layout.props:
		if pr.type == "bus_stop":
			_heads.append(pr.pos + Basis(Vector3.UP, float(pr.yaw)) * BusShelter.LAMP)
			_types.append("shelter")
			looks.append(TYPE_LIGHT.shelter)
	for it in layout.pieces:
		for lamp: Array in PieceBuilder.lamps(it):
			_heads.append(lamp[0])
			_types.append(lamp[1])
			looks.append(TYPE_LIGHT[lamp[1]])
	var map := LampMap.new()
	map.setup(layout, _heads, looks)
	add_child(map)
	RenderingServer.global_shader_parameter_set("lamp_near", NEAR if count > 0 else 1.0)
	for i in count:
		var l := OmniLight3D.new()
		l.name = "Poste%d" % i
		l.shadow_enabled = false
		l.light_energy = 0.0
		l.omni_attenuation = 1.6
		l.light_specular = 0.6
		l.visible = false
		add_child(l)
		_lights.append(l)
		_assigned.append(-1)
		_fade.append(0.0)


func head_count() -> int:
	return _heads.size()


func _process(delta: float) -> void:
	if _lights.is_empty():
		return
	var night: float = time_of_day.night_factor if time_of_day != null else 0.0
	_timer -= delta
	if _timer <= 0.0:
		_timer = UPDATE_EVERY
		_choose()
	for i in _lights.size():
		var l := _lights[i]
		var idx := _assigned[i]
		var always: bool = idx >= 0 and TYPE_LIGHT.get(_types[idx], TYPE_LIGHT.street).has("always")
		var target := 1.0 if idx >= 0 and _wanted.has(idx) and (night > 0.03 or always) else 0.0
		_fade[i] = move_toward(_fade[i], target, delta * 2.5)
		if _fade[i] <= 0.001:
			l.visible = false
			if idx >= 0 and not _wanted.has(idx):
				_assigned[i] = -1
			continue
		var cfg: Dictionary = TYPE_LIGHT.get(_types[idx], TYPE_LIGHT.street)
		l.visible = true
		l.light_energy = float(cfg.energy) * _fade[i] * (1.0 if always else night)


func _choose() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	var cand: Array = []
	var max2 := MAX_DIST * MAX_DIST
	var night: float = time_of_day.night_factor if time_of_day != null else 0.0
	for i: int in (range(_heads.size()) if night > 0.03 else _always):
		var d2 := _heads[i].distance_squared_to(cp)
		if d2 < max2:
			cand.append(Vector2(d2, i))
	cand.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	_wanted.clear()
	for k in mini(cand.size(), _lights.size()):
		_wanted[int(cand[k].y)] = true
	# Luzes já atribuídas a postes desejados ficam; as livres recebem os postes ainda descobertos
	var covered := {}
	for i in _lights.size():
		if _assigned[i] >= 0 and _wanted.has(_assigned[i]):
			covered[_assigned[i]] = true
	for idx: int in _wanted.keys():
		if covered.has(idx):
			continue
		for i in _lights.size():
			if _assigned[i] == -1 or (_fade[i] <= 0.001 and not _wanted.has(_assigned[i])):
				_assigned[i] = idx
				_fade[i] = 0.0
				var cfg: Dictionary = TYPE_LIGHT.get(_types[idx], TYPE_LIGHT.street)
				var l := _lights[i]
				l.light_color = cfg.color
				l.omni_range = cfg.range
				l.global_position = _heads[idx] - Vector3(0, 0.35, 0)
				l.reset_physics_interpolation()
				covered[idx] = true
				break
