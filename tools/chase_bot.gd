class_name ChaseBot
extends RefCounted
## Robô que persegue como um jogador: corre pelo rastro de quem foge, com disparo, usando os mesmos
## comandos (eixo de movimento e botão de correr). Serve ao teste da perseguição e às fotos.

var player: Player
var target: NPC
var trail: Array[Vector3] = []

var _frames := 0
var _stick: BotStick


func _init(p: Player, n: NPC) -> void:
	player = p
	target = n
	trail.append(n.global_position)
	_stick = BotStick.new(p)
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
	player.camera_rig.yaw = CityLayout.yaw_from_dir(pos - me)
	player.camera_rig.pitch = -0.12
	if d.length() > 0.05:
		_stick.push(d, delta)
	else:
		_stick.rest()


## Solta os comandos.
func stop() -> void:
	_stick.drop()
	Input.action_release("sprint")
