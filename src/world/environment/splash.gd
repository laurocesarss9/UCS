class_name Splash
extends Node3D
## Alguma coisa caiu na água: o leque de gotas, a espuma que se abre em volta e o som. Some sozinho.

const LIFE := 2.4

## `size`: 1 = uma pessoa; um carro passa de 2.
static func burst(parent: Node, at: Vector3, size: float) -> void:
	var s := Splash.new()
	s.name = "Respingo"
	parent.add_child(s)
	s.global_position = at
	AudioManager.play_sfx_3d("agua_queda", at, 1.0 + size, clampf(1.18 - size * 0.16, 0.7, 1.1), 90.0)
	if int(Settings.profile.get("rain_particles", 1000)) > 0:
		s._spray(size)
	s.get_tree().create_timer(LIFE).timeout.connect(s.queue_free)


func _spray(size: float) -> void:
	var m := Puff.material()
	m.set_shader_parameter("ground", global_position.y - 0.2)
	var up := Puff.emitter(m, 26, 1.15, Color(0.93, 0.97, 0.98, 0.7))
	up.direction = Vector3.UP
	up.spread = 34.0
	up.gravity = Vector3(0, -9.8, 0)
	up.initial_velocity_min = 2.4 * sqrt(size)
	up.initial_velocity_max = 5.6 * sqrt(size)
	up.scale_amount_min = 0.35 * size
	up.scale_amount_max = 0.8 * size
	var ring := Puff.emitter(m, 22, 2.0, Color(0.9, 0.95, 0.95, 0.6))
	ring.direction = Vector3.RIGHT
	ring.spread = 180.0
	ring.flatness = 1.0
	ring.gravity = Vector3.ZERO
	ring.initial_velocity_min = 0.6 * size
	ring.initial_velocity_max = 1.9 * size
	ring.scale_amount_min = 0.7 * size
	ring.scale_amount_max = 1.2 * size
	for p: CPUParticles3D in [up, ring]:
		p.one_shot = true
		p.explosiveness = 0.92
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.3 * size
		add_child(p)
		p.emitting = true
