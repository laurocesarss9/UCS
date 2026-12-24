class_name Interactable
extends Area3D
## Algo com que o jogador pode interagir: NPC, porta, evidência, objeto de cena.
##
## Fica na camada física 5 ("interacao"). O Interactor do jogador escolhe o melhor alvo
## próximo (distância + ângulo + linha de visada), mostra o aviso e chama interact().
## O texto e a disponibilidade podem ser dinâmicos (prompt_provider / available_provider).

signal interacted(by: Node)
signal focus_changed(focused: bool)

const LAYER := 16   # bit da camada 5 "interacao"

var interact_id := ""
var prompt := "Interagir"
var enabled := true
## Desempate entre alvos sobrepostos (maior = preferido).
var interact_priority := 0
## Cone de frente do jogador em graus (180 = qualquer direção).
var max_angle_deg := 80.0
## Ponto de referência para distância, ângulo e linha de visada (local ao nó).
var focus_offset := Vector3.ZERO
## Callable() -> String para texto dinâmico; Callable() -> bool para disponibilidade.
var prompt_provider: Callable
var available_provider: Callable
## Callable() -> bool: agora é só um gesto de quem passa (cumprimentar) e cede a vez a qualquer outra ação.
var idle_provider: Callable
## Emite EventBus.interacted(interact_id) ao interagir (missões ouvem esse sinal).
var broadcast := true
## Corpo físico do próprio objeto, ignorado no teste de linha de visada (ex.: folha da porta).
var ignore_body: CollisionObject3D

var _focused := false


func _init() -> void:
	collision_layer = LAYER
	collision_mask = 0
	monitoring = false
	monitorable = true


## Fábrica: área esférica (raio em metros) com id e texto.
static func create(id: String, text: String, radius: float = 0.8) -> Interactable:
	var it := Interactable.new()
	it.name = "Interacao"
	it.interact_id = id
	it.prompt = text
	it.set_sphere(radius)
	return it


## O peso na escolha do alvo, agora.
func priority() -> int:
	return interact_priority - int(idle_provider.is_valid() and bool(idle_provider.call()))


func set_sphere(radius: float) -> void:
	_clear_shapes()
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = radius
	cs.shape = sph
	add_child(cs)


func set_box(size: Vector3, offset: Vector3 = Vector3.ZERO) -> void:
	_clear_shapes()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = offset
	add_child(cs)


func _clear_shapes() -> void:
	for c in get_children():
		if c is CollisionShape3D:
			c.queue_free()


func is_available() -> bool:
	if not enabled or not is_inside_tree():
		return false
	if available_provider.is_valid():
		return bool(available_provider.call())
	return true


func get_prompt() -> String:
	if prompt_provider.is_valid():
		return str(prompt_provider.call())
	return prompt


func get_interaction_point() -> Vector3:
	return global_transform * focus_offset


func set_focused(f: bool) -> void:
	if f == _focused:
		return
	_focused = f
	focus_changed.emit(f)


func is_focused() -> bool:
	return _focused


func interact(by: Node) -> void:
	interacted.emit(by)
	if broadcast and interact_id != "":
		EventBus.interacted.emit(interact_id)
