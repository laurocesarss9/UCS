class_name ChaseBot
extends RefCounted
## Robô que persegue como um jogador: corre pelo rastro de quem foge, com disparo, usando os mesmos
## comandos (eixo de movimento e botão de correr). Serve ao teste da perseguição e às fotos.

var player: Player
var target: NPC
var trail: Array[Vector3] = []

var _frames := 0
var _slow := 0.0
var _dodge := 0.0
var _dodge_side := 1.0


func _init(p: Player, n: NPC) -> void:
	player = p
	target = n
	trail.append(n.global_position)
	player.use_input_override = true
	Input.action_press("sprint")


## Um tique: escolhe a direção e vira a câmera para quem foge.
func tick(delta: float) -> void:
	_frames += 1
	var pos := target.global_position
	if trail.back().distance_to(pos) > 0.9:
		trail.append(pos)
	var me := player.global_position
	while trail.size() > 1 and Vector2(trail[0].x - me.x, trail[0].z - me.z).length() < 0.9:
		trail.pop_front()
	# o ponto mais adiante do rastro a que dá para ir reto
	if _frames % 8 == 0:
		var space := player.get_world_3d().direct_space_state
		for k in range(mini(trail.size() - 1, 16), 0, -1):
			if me.distance_to(trail[k]) < 14.0 and WalkProbe.clear(space, me, trail[k]):
				trail = trail.slice(k)
				break
	var d := (trail[0] if trail.size() > 1 else pos) - me
	d.y = 0.0
	d = d.normalized() if d.length() > 0.05 else Vector3.ZERO
	# encostou em algo: desvia para um lado, como qualquer jogador
	if player.velocity.length() < 1.0 and _frames > 30:
		_slow += delta
		if _slow > 0.25:
			_slow = 0.0
			_dodge = 0.7
			_dodge_side = -_dodge_side
	else:
		_slow = 0.0
	_dodge -= delta
	if _dodge > 0.0:
		d = (d * 0.35 + Vector3(-d.z, 0.0, d.x) * _dodge_side).normalized()
	player.camera_rig.yaw = CityLayout.yaw_from_dir(pos - me)
	player.camera_rig.pitch = -0.12
	var local := Basis(Vector3.UP, -player.camera_rig.yaw) * d
	player.input_override = Vector2(local.x, local.z)


## Solta os comandos.
func stop() -> void:
	player.input_override = Vector2.ZERO
	player.use_input_override = false
	Input.action_release("sprint")
