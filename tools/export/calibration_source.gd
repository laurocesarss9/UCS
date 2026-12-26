class_name CalibrationSource
extends RefCounted
## Peça de calibração: um cubo de 1 m com três setas de 1 m, uma para a frente (azul), uma para cima (verde) e uma para a
## direita (vermelha). É a primeira coisa que se importa numa engine: se ela sair torta ou do tamanho errado, nada mais entra.
## Em cima do cubo há dois quadrados do mesmo laranja, um pela textura da paleta e outro pela cor do vértice: se aparecerem
## diferentes, a engine está lendo uma das duas com a curva de cor errada.

const FAMILY := "calibracao"
const SAMPLE := Color(0.85, 0.42, 0.12)
const ARROWS := {
	"frente": [Vector3.FORWARD, Color(0.12, 0.34, 0.9)],
	"cima": [Vector3.UP, Color(0.1, 0.62, 0.22)],
	"direita": [Vector3.RIGHT, Color(0.85, 0.12, 0.1)],
}


class FlatSorter:
	extends ResourceModel.Sorter
	var palette: ResourcePalette

	func sort(a: Array, t: Vector3i) -> bool:
		material = "calibracao_paleta"
		var spot := palette.uv_of((a[Mesh.ARRAY_COLOR] as PackedColorArray)[t.x], 0.7, 0.0)
		uv = [spot, spot, spot]
		return true


class PaintedSorter:
	extends ResourceModel.Sorter

	func sort(_a: Array, _t: Vector3i) -> bool:
		material = "calibracao_vertice"
		return true

	func color_at(c: Color) -> Color:
		return Color(c.r, c.g, c.b).srgb_to_linear()


static func build(palette: ResourcePalette) -> ResourceModel:
	var out := ResourceModel.new("calibracao", FAMILY)
	var sorter := FlatSorter.new()
	sorter.palette = palette
	var cube := MeshBuilder.new()
	cube.add_box_xf(Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0)), Vector3.ONE, Color(0.62, 0.63, 0.65))
	out.add(out.piece("calibracao_cubo_LOD0"), cube.build_arrays(), sorter)
	for name: String in ARROWS:
		var way: Vector3 = ARROWS[name][0]
		var color: Color = ARROWS[name][1]
		var from := Vector3(0, 0.5, 0) + way * 0.5
		var arrow := MeshBuilder.new()
		arrow.add_tube(from, from + way * 0.7, 0.05, 0.05, 8, color)
		arrow.add_tube(from + way * 0.7, from + way, 0.13, 0.001, 8, color)
		out.add(out.piece("calibracao_%s_LOD0" % name), arrow.build_arrays(), sorter)
	for k in 2:
		var tile := MeshBuilder.new()
		tile.add_box_xf(Transform3D(Basis.IDENTITY, Vector3(-0.12 + 0.24 * k, 1.005, -0.35)), Vector3(0.24, 0.01, 0.24), SAMPLE)
		out.add(out.piece("calibracao_amostra_LOD0"), tile.build_arrays(), sorter if k == 0 else PaintedSorter.new())
	return out


static func shared_materials(palette: ResourcePalette) -> Dictionary:
	var images := palette.images()
	var painted := ResourceMaterials.plain("calibracao_vertice", Color.WHITE, 0.7, 0.0)
	painted.vertex_color_use_as_albedo = true
	return {"calibracao_paleta": ResourceMaterials.from_palette("calibracao_paleta", ImageTexture.create_from_image(images.cor),
		ImageTexture.create_from_image(images.acabamento)), "calibracao_vertice": painted}
