class_name Photo
extends RefCounted
## Fotos de conferência, tiradas pelo robô e pelas ferramentas. Entre uma e outra nada é desenhado: sem
## placa de vídeo, a partida corre muitas vezes mais depressa. O laço de desenho fica desligado e o 3D
## também, porque a engine desenha a cena toda quando algum recurso muda, e o minimapa muda a cada quadro.
## Com a variável de ambiente SO, só as fotos cujo nome começa por um destes trechos: SO=10,11,12.


static func wanted(id: String) -> bool:
	var only := OS.get_environment("SO").split(",", false)
	return only.is_empty() or Array(only).any(func(s: String) -> bool: return id.begins_with(s))


static func rest(view: Viewport) -> void:
	RenderingServer.render_loop_enabled = false
	view.disable_3d = true


static func take(view: Viewport, path: String) -> bool:
	RenderingServer.render_loop_enabled = true
	view.disable_3d = false
	var env := view.find_world_3d().environment
	if env != null and env.sky != null:          # a luz do céu se refaz aos poucos: aqui, de uma vez
		env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	for i in 3:
		await RenderingServer.frame_post_draw
	var img := view.get_texture().get_image()
	rest(view)
	return img != null and img.save_png(path) == OK
