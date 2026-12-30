class_name ChaseBot
extends RefCounted
## Robô que persegue como um jogador: corre pelo rastro de quem foge, com disparo, usando os mesmos
## comandos (eixo de movimento e botão de correr), e passa ao lado de quem está no caminho. Serve ao teste da perseguição
## e às fotos.

const PEOPLE := 4            # a camada de física de gente
const AHEAD := 1.5           # olha a esta distância à frente, num círculo deste raio (m)
const AROUND := 1.1
const SHOULDER := 0.8        # de lado, a partir daqui já se passa sem esbarrar (m)

var player: Player
var target: NPC
var trail: Array[Vector3] = []

var _frames := 0
var _stick: BotStick
var _look := PhysicsShapeQueryParameters3D.new()


func _init(p: Player, n: NPC) -> void:
	player = p
	target = n
	trail.append(n.global_position)
	_stick = BotStick.new(p)
	_look.shape = SphereShape3D.new()
	(_look.shape as SphereShape3D).radius = AROUND
	_look.collision_mask = PEOPLE
	_look.exclude = [p.get_rid(), n.get_rid()]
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
		_stick.push(_past_people(d.normalized()), delta)
	else:
		_stick.rest()


## A direção que passa ao lado de quem está na frente, pelo lado em que há mais lugar.
func _past_people(ahead: Vector3) -> Vector3:
	var right := Vector3(-ahead.z, 0.0, ahead.x)
	var me := player.global_position
	_look.transform.origin = me + ahead * AHEAD + Vector3(0, 1.0, 0)
	var turn := 0.0
	for hit in player.get_world_3d().direct_space_state.intersect_shape(_look, 8):
		var off := ((hit.collider as Node3D).global_position - me).dot(right)
		if absf(off) < SHOULDER:
			turn += (-1.0 if off > 0.0 else 1.0) * (1.0 - absf(off) / SHOULDER)
	if is_zero_approx(turn):
		return ahead
	var side := right * signf(turn)
	if player.test_move(player.global_transform.translated(Vector3(0, 0.2, 0)), side * SHOULDER):
		side = -side
	return ahead + side


## Solta os comandos.
func stop() -> void:
	_stick.drop()
	Input.action_release("sprint")
