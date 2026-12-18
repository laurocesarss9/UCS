class_name StaticColliders
extends Node3D
## Colisão estática do cenário criada direto no PhysicsServer3D (sem milhares de nós).
## Os corpos são liberados quando o nó sai da árvore ou quando a célula do streaming descarrega.

const LAYER_WORLD := 1

var _bodies: Array[RID] = []
## Formas mantidas vivas enquanto o corpo existir (RID do corpo → Array[Shape3D]).
var _keep: Dictionary = {}
var _shape_total := 0


## shapes: Array de [Shape3D, Transform3D]
func add_body(shapes: Array, layer: int = LAYER_WORLD) -> RID:
	assert(is_inside_tree(), "StaticColliders precisa estar na árvore para acessar o espaço físico")
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_collision_layer(body, layer)
	PhysicsServer3D.body_set_collision_mask(body, 0)
	var kept: Array[Shape3D] = []
	for s: Array in shapes:
		var shape: Shape3D = s[0]
		kept.append(shape)
		PhysicsServer3D.body_add_shape(body, shape.get_rid(), s[1])
	PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D.IDENTITY)
	PhysicsServer3D.body_set_space(body, get_world_3d().space)
	_bodies.append(body)
	_keep[body] = kept
	_shape_total += kept.size()
	return body


## Remove um corpo criado por add_body (descarga de célula do streaming).
func remove_body(body: RID) -> void:
	if not _keep.has(body):
		return
	_shape_total -= (_keep[body] as Array).size()
	_keep.erase(body)
	_bodies.erase(body)
	if body.is_valid():
		PhysicsServer3D.free_rid(body)


func body_count() -> int:
	return _bodies.size()


func shape_count() -> int:
	return _shape_total


func _exit_tree() -> void:
	_release()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_release()


func _release() -> void:
	for b in _bodies:
		if b.is_valid():
			PhysicsServer3D.free_rid(b)
	_bodies.clear()
	_keep.clear()
	_shape_total = 0
