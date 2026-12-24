class_name LampMap
extends SubViewport
## Luz dos postes vista de cima: uma imagem do mapa inteiro com a mancha de cada lâmpada, desenhada pela placa de
## vídeo uma vez só, ao montar o mundo. Os sombreadores (shaders/lamps.gdshaderinc) a somam à cor do que estiver
## embaixo: chão, gente, carros, térreo dos prédios. Custa uma leitura de textura por ponto em qualquer aparelho,
## quantos postes houver; perto da câmera, onde o perfil tem lâmpadas de verdade (StreetLights), ela cede lugar.
##
## No canal A vai a planta dos túneis (RoadWay.cover). As lâmpadas de lá clareiam só o que está dentro deles: a mancha é
## recortada na largura da via, e `tunnel_roof` separa quem está embaixo de quem está no morro por cima.

const PER_METER := 0.83                  # pontos da imagem por metro
const MAX_SIDE := 2048.0                 # lado maior da imagem
const SPOT := 64                         # lado da imagem de uma mancha
const REACH := 2.6                       # raio da mancha, em alturas da lâmpada
const ROOF_EDGE := 1.0                   # quanto a planta do túnel passa das paredes (m)

static var _spot: ImageTexture
static var _none: ImageTexture


## `heads` = posição de cada lâmpada; `looks` = {color, height, force} de cada uma e, nas de túnel, {way, s}.
func setup(layout: CityLayout, heads: PackedVector3Array, looks: Array) -> void:
	name = "MapaDeLuz"
	var area := layout.bounds.grow(8.0)
	var scale_px := minf(PER_METER, MAX_SIDE / maxf(area.size.x, area.size.y))
	size = Vector2i((area.size * scale_px).ceil())
	disable_3d = true
	transparent_bg = true
	gui_disable_input = true
	render_target_update_mode = SubViewport.UPDATE_ONCE
	var canvas := Node2D.new()
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA      # com alfa 0 a cor soma e o alfa de baixo fica
	canvas.material = mat
	canvas.scale = Vector2.ONE * scale_px
	canvas.draw.connect(func() -> void:
		_draw_tunnels(canvas, area.position, layout.ways)
		_draw_spots(canvas, area.position, heads, looks))
	add_child(canvas)
	RenderingServer.global_shader_parameter_set("tunnel_roof", _roof(layout.ways))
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
		c.a = 0.0
		if look.has("way"):
			_draw_inside(canvas, origin, look.way, float(look.s), r, at, tex, c)
		else:
			canvas.draw_texture_rect(tex, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, c)


## A mancha de uma lâmpada de túnel: o pedaço dela que cabe entre as paredes.
func _draw_inside(canvas: Node2D, origin: Vector2, w: RoadWay, s: float, r: float, at: Vector2, tex: Texture2D, c: Color) -> void:
	const PARTS := 4
	var half := w.width * 0.5 + ROOF_EDGE
	for i in PARTS:
		var s0 := clampf(lerpf(s - r, s + r, float(i) / PARTS), 0.0, w.length)
		var s1 := clampf(lerpf(s - r, s + r, float(i + 1) / PARTS), 0.0, w.length)
		if s1 - s0 < 0.05:
			continue
		var pts := PackedVector2Array()
		var uv := PackedVector2Array()
		for corner: Vector3 in [w.at(s0, -half), w.at(s1, -half), w.at(s1, half), w.at(s0, half)]:
			var p := Vector2(corner.x, corner.z) - origin
			pts.append(p)
			uv.append((p - at) / (2.0 * r) + Vector2(0.5, 0.5))
		canvas.draw_polygon(pts, PackedColorArray([c]), uv, tex)


## A planta dos túneis no canal A.
func _draw_tunnels(canvas: Node2D, origin: Vector2, ways: Array[RoadWay]) -> void:
	for w in ways:
		var half := w.width * 0.5 + ROOF_EDGE
		for span in w.spans(RoadWay.Part.TUNNEL):
			var n := ceili((span.y - span.x) / 3.0)
			for i in n:
				var s0 := lerpf(span.x, span.y, float(i) / n)
				var s1 := lerpf(span.x, span.y, float(i + 1) / n)
				var pts := PackedVector2Array()
				for corner: Vector3 in [w.at(s0, -half), w.at(s1, -half), w.at(s1, half), w.at(s0, half)]:
					pts.append(Vector2(corner.x, corner.z) - origin)
				var a := Color(0, 0, 0, w.cover(lerpf(s0, s1, 0.02)))
				var b := Color(0, 0, 0, w.cover(lerpf(s0, s1, 0.98)))
				canvas.draw_polygon(pts, PackedColorArray([a, b, b, a]))


## O teto do túnel como um plano (altura = x·X + y·Z + z), um pouco acima da abóbada; sem túnel, lá embaixo.
static func _roof(ways: Array[RoadWay]) -> Vector3:
	for w in ways:
		for span in w.spans(RoadWay.Part.TUNNEL):
			var a := w.at(span.x)
			var b := w.at(span.y)
			var d := Vector2(b.x - a.x, b.z - a.z)
			var slope := d * ((b.y - a.y) / maxf(d.length_squared(), 0.01))
			return Vector3(slope.x, slope.y, a.y + RoadWay.CROWN + 0.9 - slope.x * a.x - slope.y * a.z)
	return Vector3(0.0, 0.0, -1000.0)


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
