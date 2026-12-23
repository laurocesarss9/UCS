class_name LampMap
extends SubViewport
## Luz dos postes vista de cima: uma imagem do mapa inteiro com a mancha de cada lâmpada, desenhada pela placa de
## vídeo uma vez só, ao montar o mundo. Os sombreadores (shaders/lamps.gdshaderinc) a somam à cor do que estiver
## embaixo: chão, gente, carros, térreo dos prédios. Custa uma leitura de textura por ponto em qualquer aparelho,
## quantos postes houver; perto da câmera, onde o perfil tem lâmpadas de verdade (StreetLights), ela cede lugar.

const PIXELS := 1024.0                   # lado maior da imagem
const SPOT := 64                         # lado da imagem de uma mancha
const REACH := 2.6                       # raio da mancha, em alturas da lâmpada

static var _spot: ImageTexture
static var _none: ImageTexture


## `heads` = posição de cada lâmpada; `looks` = {color, height, force} de cada uma.
func setup(layout: CityLayout, heads: PackedVector3Array, looks: Array) -> void:
	name = "MapaDeLuz"
	var area := layout.bounds.grow(8.0)
	var scale_px := PIXELS / maxf(area.size.x, area.size.y)
	size = Vector2i((area.size * scale_px).ceil())
	disable_3d = true
	transparent_bg = true
	gui_disable_input = true
	render_target_update_mode = SubViewport.UPDATE_ONCE
	var canvas := Node2D.new()
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	canvas.material = mat
	canvas.scale = Vector2.ONE * scale_px
	canvas.draw.connect(_draw_spots.bind(canvas, area.position, heads, looks))
	add_child(canvas)
	RenderingServer.global_shader_parameter_set("lamp_map", get_texture())
	RenderingServer.global_shader_parameter_set("lamp_rect", Vector4(area.position.x, area.position.y,
		scale_px / float(size.x), scale_px / float(size.y)))


func _exit_tree() -> void:
	if _none == null:
		var img := Image.create_empty(1, 1, false, Image.FORMAT_RGB8)
		_none = ImageTexture.create_from_image(img)
	RenderingServer.global_shader_parameter_set("lamp_map", _none)


func _draw_spots(canvas: Node2D, origin: Vector2, heads: PackedVector3Array, looks: Array) -> void:
	var tex := _spot_texture()
	for i in heads.size():
		var look: Dictionary = looks[i]
		var r := float(look.height) * REACH
		var at := Vector2(heads[i].x, heads[i].z) - origin
		var c: Color = look.color * float(look.force)
		c.a = 1.0
		canvas.draw_texture_rect(tex, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, c)


## Uma lâmpada só, no chão: cai com a distância e com a inclinação da luz, e some na borda da mancha.
static func _spot_texture() -> ImageTexture:
	if _spot == null:
		var img := Image.create_empty(SPOT, SPOT, false, Image.FORMAT_RGB8)
		for y in SPOT:
			for x in SPOT:
				var r := Vector2(x + 0.5, y + 0.5).distance_to(Vector2.ONE * SPOT * 0.5) / (SPOT * 0.5)
				var k := pow(1.0 + (r * REACH) * (r * REACH), -1.5) * smoothstep(1.0, 0.55, r)
				img.set_pixel(x, y, Color(k, k, k))
		_spot = ImageTexture.create_from_image(img)
	return _spot
