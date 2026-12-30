class_name ModelStudio
extends SubViewport
## Bancada em que uma tela mostra um objeto de perto (exame de evidências, tela da garagem): mundo próprio, uma luz forte
## com sombra, duas fracas para o outro lado e a câmera. Quem usa põe o objeto aqui dentro, aponta a câmera e pede a
## imagem com shoot(): parada, a bancada não custa nada.

const MIN_SIZE := Vector2(64, 64)
const MAX_SIZE := Vector2(1920, 1440)

var camera := Camera3D.new()
var lights := Node3D.new()


## `depth`: até onde, a partir da câmera, há sombra (m). O padrão serve a um objeto que cabe na mão.
func _init(depth: float = 6.0) -> void:
	own_world_3d = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF        # aqui tudo se mexe por quadro, não por passo da física
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.78, 0.83, 0.92)
	sky.sky_horizon_color = Color(0.5, 0.5, 0.5)
	sky.ground_horizon_color = Color(0.32, 0.3, 0.27)
	sky.ground_bottom_color = Color(0.09, 0.085, 0.08)
	sky.sun_angle_max = 0.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.075, 0.09, 0.115)
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	add_child(lights)
	for l: Array in [[Vector3(-42, -34, 0), 1.15, Color(1.0, 0.96, 0.9), true], [Vector3(-12, 58, 0), 0.32, Color(0.72, 0.84, 1.0), false],
			[Vector3(-28, 168, 0), 0.5, Color(1.0, 0.86, 0.66), false]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = l[0]
		light.light_energy = l[1]
		light.light_color = l[2]
		light.shadow_enabled = l[3]
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		light.directional_shadow_max_distance = depth
		light.shadow_bias = 0.02
		light.shadow_normal_bias = 0.6
		light.shadow_opacity = 0.75
		lights.add_child(light)
	camera.near = 0.02
	camera.far = 30.0
	add_child(camera)


## A imagem da bancada, ocupando `into` inteiro.
func image_in(into: Control) -> TextureRect:
	var out := TextureRect.new()
	out.texture = get_texture()
	out.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UITheme.fill(out)
	into.add_child(out)
	return out


## Tamanho da imagem em pixels de verdade: o texto do objeto precisa continuar legível em qualquer janela.
func fit(c: Control) -> void:
	var px := c.size * Vector2(c.get_window().size) / c.get_viewport_rect().size
	size = Vector2i(px.clamp(MIN_SIZE, MAX_SIZE).round())


## Desenha mais um quadro.
func shoot() -> void:
	render_target_update_mode = SubViewport.UPDATE_ONCE


func rest() -> void:
	render_target_update_mode = SubViewport.UPDATE_DISABLED
