class_name Puff
extends RefCounted
## Tufos de fumaça, vapor e poeira: a receita comum das partículas que os soltam (shaders/puff.gdshader).

const SIZE := 1.1


## Um por dono: `ground` (altura do chão sob ele) é ajustado enquanto solta fumaça.
static func material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/puff.gdshader")
	m.set_shader_parameter("half_size", SIZE * 0.5)
	return m


## Emissor parado; quem usa posiciona, dá direção e velocidade e liga. `tint.a` é o quanto cada tufo cobre.
static func emitter(m: ShaderMaterial, amount: int, life: float, tint: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.gravity = Vector3(0, 0.7, 0)
	p.damping_min = 0.6
	p.damping_max = 1.2
	p.angular_velocity_min = -35.0
	p.angular_velocity_max = 35.0
	p.color = tint
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.28))
	grow.add_point(Vector2(0.35, 0.68))
	grow.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	fade.add_point(0.08, Color(1, 1, 1, 1.0))
	fade.add_point(0.5, Color(1, 1, 1, 0.55))
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(SIZE, SIZE)
	quad.material = m
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p
