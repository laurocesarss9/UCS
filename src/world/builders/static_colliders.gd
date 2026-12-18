class_name StaticColliders
extends Node3D
## Colisão estática do cenário criada direto no PhysicsServer3D (sem milhares de nós).
## Os corpos são liberados quando o nó sai da árvore.

const LAYER_WORLD := 1

var _bodies: Array[RID] = []
var _keep: Array[Shape3D] = []


## shapes: Array de [Shape3D, Transform3D]
func add_body(shapes: Array, layer: int = LAYER_WORLD) -> RID:
	assert(is_inside_tree(), "StaticColliders precisa estar na árvore para acessar o espaço físico")
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_collision_layer(body, layer)
	PhysicsServer3D.body_set_collision_mask(body, 0)
	for s: Array in shapes:
		var shape: Shape3D = s[0]
		_keep.append(shape)
		PhysicsServer3D.body_add_shape(body, shape.get_rid(), s[1])
	PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D.IDENTITY)
	PhysicsServer3D.body_set_space(body, get_world_3d().space)
	_bodies.append(body)
	return body


func body_count() -> int:
	return _bodies.size()


func shape_count() -> int:
	return _keep.size()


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
