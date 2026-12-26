class_name SurfaceBaker
extends RefCounted
## Pinta as superfícies procedurais do jogo em texturas que se repetem. Usa o próprio sombreador (facade ou ground) com o
## final trocado: em vez de iluminar, ele grava a variável pedida. Assim a textura é o que se vê no jogo, sem copiar regra.
## Precisa de tela (não roda com --headless).
##
## De cada superfície saem quatro imagens: `cor` (com a parede branca, para multiplicar pela cor do prédio), `mascara`
## (vermelho: onde essa cor pega; verde: vidro), `acabamento` (verde: aspereza; azul: metal) e, nas fachadas, `luz` (o que
## acende à noite).

const SIDE := 1024                      # lado da textura (px)
const JOIN := 0.17                      # emenda das que têm desenho (m): cabe na coluna ou no rejunte
const JOIN_PLAIN := 0.25                # emenda das lisas, em parte do ladrilho
const HOUR := 14.0                      # hora em que o comércio é fotografado: aberto
const CUTS := {"facade": "\tfloat wet = wetness", "ground": "\t// Chuva: escurece"}
const MODES := "render_mode cull_back, diffuse_burley, specular_schlick_ggx;"
const OUTPUTS := {
	"facade": {"cor": "col", "finish": "vec3(1.0, mix(rough, 0.14, glass), 0.0)", "glass": "vec3(glass)", "luz": "emit"},
	"ground": {"cor": "col", "finish": "vec3(1.0, rough, 0.0)"},
}

var _vp: SubViewport
var _quad: MeshInstance3D
var _cam: Camera3D
var _materials: Dictionary = {}


func setup(parent: Node) -> void:
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	parent.add_child(_vp)
	_quad = MeshInstance3D.new()
	_vp.add_child(_quad)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.keep_aspect = Camera3D.KEEP_WIDTH
	_vp.add_child(_cam)
	RenderingServer.global_shader_parameter_set("wetness", 0.0)
	RenderingServer.global_shader_parameter_set("world_hour", HOUR)
	RenderingServer.global_shader_parameter_set("night_factor", 1.0)


## {cor, mascara, acabamento, luz}: imagens prontas para gravar.
func bake(name: String, s: Dictionary) -> Dictionary:
	var join := Vector2(s.width, s.height) * JOIN_PLAIN if SurfaceTable.PLAIN.has(name) else Vector2(JOIN, JOIN)
	var white := await _shoot(s, "cor", Color.WHITE, join)
	var black := await _shoot(s, "cor", Color.BLACK, join)
	var out := {"cor": white, "acabamento": await _shoot(s, "finish", Color.WHITE, join)}
	var glass: Image = await _shoot(s, "glass", Color.WHITE, join) if s.shader == "facade" else null
	out["mascara"] = _mask(white, black, glass)
	if s.shader == "facade":
		var light := await _shoot(s, "luz", Color.WHITE, join)
		if _brightest(light) > 12:
			out["luz"] = light
	return out


func _shoot(s: Dictionary, output: String, paint: Color, join: Vector2) -> Image:
	var size := Vector2(s.width, s.height)
	var px := Vector2i(roundi(SIDE * join.x / size.x), roundi(SIDE * join.y / size.y))
	var pad := Vector2(px) * size / SIDE                  # a emenda em pixels inteiros
	_vp.size = Vector2i(SIDE, SIDE) + px
	var full := size + pad
	_quad.mesh = _sheet(s, paint, pad)
	_quad.material_override = _material(s.shader, output)
	_cam.size = full.x
	# pixel quadrado na textura não é quadrado no chão: a câmera olha uma folha esticada para a proporção da imagem
	_quad.scale = Vector3(1.0, 1.0, (full.x / _vp.size.x) / (full.y / _vp.size.y))
	_cam.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3((size.x - pad.x) * 0.5, 5.0, (size.y - pad.y) * 0.5 * _quad.scale.z))
	for k in 3:
		await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return _wrap(img, px)


## Folha deitada: x para o leste e z para o sul, do jeito que os pisos são medidos. As paredes levam a altura na segunda
## coordenada, de cima para baixo.
func _sheet(s: Dictionary, paint: Color, pad: Vector2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo := -pad
	var hi := Vector2(s.width, s.height)
	for p: Vector2 in [lo, Vector2(hi.x, lo.y), hi, lo, hi, Vector2(lo.x, hi.y)]:
		st.set_color(paint)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(p.x, float(s.from) + float(s.height) - p.y))
		st.set_uv2(Vector2(s.checker if s.shader == "ground" else 3.0, s.kind))
		st.add_vertex(Vector3(p.x, 0.0, p.y))
	return st.commit()


func _material(shader: String, output: String) -> ShaderMaterial:
	var key := shader + output
	if _materials.has(key):
		return _materials[key]
	var code := (load("res://shaders/%s.gdshader" % shader) as Shader).code
	var cut := code.find(CUTS[shader])
	if cut < 0 or code.find(MODES) < 0:
		push_error("SurfaceBaker: shaders/%s.gdshader mudou de forma; ajuste CUTS ou MODES" % shader)
		return null
	var value: String = OUTPUTS[shader][output]
	# a folha é esticada para caber na imagem: quem mede pelo chão usa a posição de antes
	code = code.left(cut).replace(MODES, "render_mode unshaded, cull_disabled;") \
		.replace("v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;", "v_wpos = VERTEX;") + "\tALBEDO = paint_out(%s);\n}\n" % value
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	_materials[key] = m
	return m


## A faixa a mais (à esquerda e em cima) é o que vem antes do ladrilho: o fim dele se desfaz nela, e a repetição não aparece.
static func _wrap(img: Image, px: Vector2i) -> Image:
	var w := img.get_width()
	var data := img.get_data()
	var out := PackedByteArray()
	var tile := Vector2i(SIDE, SIDE)
	for y in tile.y:
		var from := ((y + px.y) * w + px.x) * 3
		out.append_array(data.slice(from, from + tile.x * 3))
	for y in tile.y:                                     # colunas: o fim da linha vai para a faixa da esquerda
		var row := y * tile.x * 3
		var band := (y + px.y) * w * 3
		for x in px.x:
			var t := (x + 1) * 256 / (px.x + 1)
			for c in 3:
				var i := row + (tile.x - px.x + x) * 3 + c
				var a := out[i]
				out[i] = a + ((data[band + x * 3 + c] - a) * t >> 8)
	for y in px.y:                                       # linhas: o pé do ladrilho vai para a faixa de cima
		var t := (y + 1) * 256 / (px.y + 1)
		var row := (tile.y - px.y + y) * tile.x * 3
		var band := (y * w + px.x) * 3
		for i in tile.x * 3:
			var a := out[row + i]
			out[row + i] = a + ((data[band + i] - a) * t >> 8)
	return Image.create_from_data(tile.x, tile.y, false, Image.FORMAT_RGB8, out)


static func _mask(white: Image, black: Image, glass: Image) -> Image:
	var a := white.get_data()
	var b := black.get_data()
	var g := glass.get_data() if glass != null else PackedByteArray()
	var out := PackedByteArray()
	out.resize(a.size())
	for i in range(0, a.size(), 3):
		out[i] = clampi(a[i] - b[i], 0, 255)
		out[i + 1] = g[i + 1] if not g.is_empty() else 0
	return Image.create_from_data(white.get_width(), white.get_height(), false, Image.FORMAT_RGB8, out)


static func _brightest(img: Image) -> int:
	var best := 0
	var data := img.get_data()
	for i in range(0, data.size(), 97):
		best = maxi(best, data[i])
	return best
