extends "res://lab.gd"
## Phantom Camera: segue alguém, não atravessa parede e troca de plano por prioridade, como a Cinemachine faria na Unity.

const SHOULDER := 3.4                # m da câmera até a pessoa


func _run() -> void:
	var hero := CharacterBody3D.new()
	add_child(hero)
	var cam := Camera3D.new()
	add_child(cam)
	cam.add_child(PhantomCameraHost.new())
	var follow := PhantomCamera3D.new()
	follow.follow_mode = PhantomCamera3D.FollowMode.SIMPLE
	follow.follow_target = hero
	follow.follow_offset = Vector3(0, 2, 4)
	follow.priority = 10
	add_child(follow)
	var wide := PhantomCamera3D.new()
	wide.position = Vector3(50, 5, 50)          # começa com prioridade 0: só observa
	add_child(wide)
	await _wait(0.5)
	hero.position = Vector3(10, 0, 0)
	await _wait(2.0)
	_check(cam.global_position.distance_to(Vector3(10, 2, 4)) < 0.05, "segue: parou em %s, a 2 m de altura e 4 m atrás" % cam.global_position)

	wide.priority = 20
	await _wait(0.3)
	var midway := cam.global_position
	await _wait(1.6)
	_check(midway.distance_to(wide.position) > 1.0 and cam.global_position.distance_to(wide.position) < 0.05,
		"plano de maior prioridade assume com transição: no meio em %s, no fim em %s" % [midway, cam.global_position])

	var shoulder := PhantomCamera3D.new()
	shoulder.follow_mode = PhantomCamera3D.FollowMode.THIRD_PERSON
	shoulder.follow_target = hero
	shoulder.spring_length = SHOULDER
	shoulder.priority = 30
	add_child(shoulder)
	await _wait(2.5)
	var free := cam.global_position.distance_to(hero.global_position)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(8, 8, 0.2)
	wall.add_child(shape)
	wall.position = hero.position + (cam.global_position - hero.global_position).normalized() * 1.5
	add_child(wall)
	await _wait(2.0)
	var blocked := cam.global_position.distance_to(hero.global_position)
	_check(absf(free - SHOULDER) < 0.1 and blocked < 1.5, "câmera de ombro: a %.1f m em campo aberto, a %.1f m com uma parede atrás" % [free, blocked])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
