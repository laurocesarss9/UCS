class_name Interactor
extends Area3D
## Sensor de interação do jogador. Mantém os Interactables sobrepostos, escolhe o melhor
## (perto, à frente e visível), publica o aviso na HUD e dispara a interação pela ação
## "interact" (teclado/controle) ou por try_interact() (botão de toque, bot de testes).

const RADIUS := 2.4
const REFRESH := 0.08

var player: Node3D
var current: Interactable
## Bloqueio externo (menus, cinemáticas). Diálogos e controle desativado já bloqueiam.
var blocked := false
## () -> bool: quem quer o botão antes de tudo (ao volante, ele serve para descer). Verdadeiro = usou.
var override: Callable

var _candidates: Array[Interactable] = []
var _accum := 0.0
var _last_text := ""
var _last_visible := false


func _ready() -> void:
	collision_layer = 0
	collision_mask = Interactable.LAYER
	monitoring = true
	monitorable = false
	position = Vector3(0, 1.0, 0)
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = RADIUS
	cs.shape = sph
	add_child(cs)
	area_entered.connect(_on_area_entered)
	area_exited.connect(_on_area_exited)


func _on_area_entered(a: Area3D) -> void:
	if a is Interactable and not _candidates.has(a):
		_candidates.append(a)


func _on_area_exited(a: Area3D) -> void:
	if a is Interactable:
		_candidates.erase(a)


func _physics_process(delta: float) -> void:
	_accum += delta
	if _accum >= REFRESH:
		_accum = 0.0
		refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and not event.is_echo():
		if try_interact():
			get_viewport().set_input_as_handled()


## Interage com o alvo atual. Retorna true se houve interação.
func try_interact() -> bool:
	if override.is_valid() and override.call():
		return true
	refresh()
	if current == null or not can_act():
		return false
	var target := current
	target.interact(player)
	refresh.call_deferred()
	return true


func can_act() -> bool:
	if blocked or player == null:
		return false
	if DialogueManager.is_active():
		return false
	if player is Player and (not (player as Player).control_enabled or (player as Player).health <= 0.0 or (player as Player).ride != null):
		return false
	return true


func refresh() -> void:
	var best: Interactable = null
	if can_act():
		best = _pick_best()
	if best != current:
		if current != null and is_instance_valid(current):
			current.set_focused(false)
		current = best
		if current != null:
			current.set_focused(true)
	var text := current.get_prompt() if current != null else ""
	var vis := current != null and text != ""
	if text != _last_text or vis != _last_visible:
		_last_text = text
		_last_visible = vis
		EventBus.interaction_prompt_changed.emit(text, vis)


func _pick_best() -> Interactable:
	var origin := global_position
	var facing := -player.global_transform.basis.z
	facing.y = 0.0
	facing = facing.normalized()
	var best: Interactable = null
	var best_score := INF
	var space := get_world_3d().direct_space_state
	for i in range(_candidates.size() - 1, -1, -1):
		var c := _candidates[i]
		if not is_instance_valid(c):
			_candidates.remove_at(i)
			continue
		if not c.is_available():
			continue
		var p := c.get_interaction_point()
		var d := p - origin
		var flat := Vector3(d.x, 0.0, d.z)
		var dist := d.length()
		var angle := 0.0
		if flat.length() > 0.35:
			angle = rad_to_deg(facing.angle_to(flat.normalized()))
			if angle > c.max_angle_deg:
				continue
		if not _visible(space, origin, p, c):
			continue
		var score := dist * (1.0 + angle / 90.0) - float(c.interact_priority) * 10.0
		if score < best_score:
			best_score = score
			best = c
	return best


## Linha de visada contra o cenário (camada 1). O corpo do próprio alvo (porta, bancada)
## é ignorado; acertos colados no ponto de foco também contam como visíveis.
func _visible(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, c: Interactable) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	var ex: Array[RID] = []
	if player is CollisionObject3D:
		ex.append((player as CollisionObject3D).get_rid())
	if c.ignore_body != null and is_instance_valid(c.ignore_body):
		ex.append(c.ignore_body.get_rid())
	q.exclude = ex
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return true
	return (hit["position"] as Vector3).distance_to(to) < 0.5
