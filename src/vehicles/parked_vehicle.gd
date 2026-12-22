class_name ParkedVehicle
extends StaticBody3D
## Veículo de missão estacionado (ex.: viatura do Sgt. Pacheco). Malha gerada pelo
## PropBuilder, colisão em caixa e giroflex opcional (luzes vermelha/azul alternadas).
## A condução de veículos entra na Fase 4; este nó já é registrado como entidade de missão.

var vehicle_id := ""
var kind := "sedan"
var dims := Vector3(1.8, 1.4, 4.5)
var siren_on := false

var _mesh: MeshInstance3D
var _lights: Array[OmniLight3D] = []
var _time := 0.0
var _car: Dictionary = {}


func setup(car: Dictionary) -> void:
	_car = car
	vehicle_id = str(car.get("id", ""))
	name = vehicle_id if vehicle_id != "" else "Veiculo"
	kind = str(car.get("kind", "sedan"))
	collision_layer = 8
	collision_mask = 0
	position = car.get("pos", Vector3.ZERO)
	rotation = Vector3(0, float(car.get("yaw", 0.0)), 0)
	_rebuild_mesh(false)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = dims
	cs.shape = box
	cs.position = Vector3(0, dims.y * 0.5, 0)
	add_child(cs)
	if kind in ["viatura", "ambulancia"]:
		for k in 2:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.12, 0.1) if k == 0 or kind == "ambulancia" else Color(0.15, 0.35, 1.0)
			l.omni_range = 9.0
			l.light_energy = 0.0
			l.shadow_enabled = false
			l.position = Vector3(-0.35 if k == 0 else 0.35, dims.y + 0.25, 0.0)
			add_child(l)
			_lights.append(l)


func _rebuild_mesh(lights: bool) -> void:
	if _mesh != null:
		_mesh.queue_free()
	var mb := MeshBuilder.new()
	dims = PropBuilder.car_mesh(mb, Transform3D.IDENTITY, _car, lights)
	_mesh = mb.to_instance(Materials.get_material("prop"), "Carroceria")
	add_child(_mesh)


## Em cena ou fora dela (uma viatura que só existe durante a missão).
func set_present(on: bool) -> void:
	visible = on
	collision_layer = 8 if on else 0
	if not on:
		set_siren(false)


func set_siren(on: bool) -> void:
	if on == siren_on:
		return
	siren_on = on
	# a multidão procura viaturas de sirene ligada por este grupo (param e olham)
	if on:
		add_to_group("sirene")
	elif is_in_group("sirene"):
		remove_from_group("sirene")
	_rebuild_mesh(on)
	for l in _lights:
		l.light_energy = 0.0


func _process(delta: float) -> void:
	if not siren_on or _lights.is_empty():
		return
	_time += delta
	var phase := fmod(_time * 2.2, 1.0)
	var night := TimeOfDay.night
	var e := lerpf(1.2, 3.2, night)
	_lights[0].light_energy = e if phase < 0.5 else 0.0
	_lights[1].light_energy = 0.0 if phase < 0.5 else e


func get_interaction_point() -> Vector3:
	return global_position + global_transform.basis * Vector3(-1.4, 0.0, 0.0)


func to_dict() -> Dictionary:
	return {"siren": siren_on, "visible": visible}


func from_dict(d: Dictionary) -> void:
	set_present(bool(d.get("visible", visible)))
	set_siren(bool(d.get("siren", false)))
