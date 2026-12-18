extends Node
## Registro de pontos de interesse (POIs), entidades nomeadas e dados do mapa.
## Missões, HUD e minimapa consultam posições por ID sem conhecer a cena.

var pois: Dictionary = {}       # id -> {position, name, icon, district, show_on_map}
var entities: Dictionary = {}   # id -> Node3D
var layout: RefCounted = null   # CityLayout do mundo carregado
var player: Node3D = null
var camera: Camera3D = null


func clear() -> void:
	pois.clear()
	entities.clear()
	layout = null
	player = null
	camera = null


func register_poi(id: String, position: Vector3, display_name: String = "", icon: String = "",
		show_on_map: bool = true, district: String = "") -> void:
	pois[id] = {
		"position": position,
		"name": display_name,
		"icon": icon,
		"show_on_map": show_on_map,
		"district": district,
	}


func register_entity(id: String, node: Node3D) -> void:
	entities[id] = node


func get_entity(id: String) -> Node3D:
	var n: Variant = entities.get(id, null)
	if n != null and is_instance_valid(n):
		return n
	return null


## Posição de um alvo de missão: entidade viva tem prioridade sobre o POI.
func get_target_position(id: String) -> Variant:
	var e := get_entity(id)
	if e != null:
		if e.has_method("get_interaction_point"):
			return e.get_interaction_point()
		return e.global_position
	if pois.has(id):
		return pois[id]["position"]
	return null


func has_target(id: String) -> bool:
	return get_entity(id) != null or pois.has(id)
