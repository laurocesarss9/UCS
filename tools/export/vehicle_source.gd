class_name VehicleSource
extends RefCounted
## Veículos para o pipeline: as mesmas malhas do jogo (VehicleCatalog), nos quatro níveis de detalhe, com as peças que se
## mexem separadas e presas no lugar certo: portas na dobradiça, rodas no cubo, volante na coluna, garfo no eixo da moto.
## Quem vai dentro (CarPeople) fica de fora: cada engine põe a sua gente.

const FAMILY := "veiculo"
const NAMES := ["LOD0", "LOD1", "LOD2", "LOD3"]
## Acabamento por classe do vértice (CarShell): [aspereza, metal, quanto da cor fica]. Os mesmos de vehicle_surface.gdshaderinc.
const FINISH := {
	0: [0.92, 0.0, 1.0], 1: [0.82, 0.0, 1.0], 2: [0.52, 0.0, 1.0], 3: [1.0, 0.0, 1.0], 4: [0.34, 0.3, 1.0], 5: [0.1, 1.0, 1.0],
	6: [0.36, 0.85, 1.0], 7: [0.4, 0.0, 1.0], 8: [0.05, 0.0, 0.25], 9: [0.08, 0.0, 1.0], 10: [0.12, 0.0, 0.55],
}
const PLATE_GRID := Vector2(0.125, 0.0625)      # uma placa na folha de placas
const LAMP_SLOTS := 16.0                        # canais de luz numa fileira da segunda coordenada


## Lataria, vidro, luzes, placa e letreiro.
class CarSorter:
	extends ResourceModel.Sorter
	var palette: ResourcePalette
	var livery := {}                        # {box, width, split} quando o modelo tem adesivo
	var paint := Color.WHITE                # a cor de fábrica, para o que fica fora do adesivo
	var origin := Vector3.ZERO              # onde a peça está no carro (o adesivo é medido no carro)
	var see_through := false

	func sort(a: Array, t: Vector3i) -> bool:
		var uv2_in: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		if roundi(uv2_in[t.x].y) == CarShell.Moves.PERSON:
			return false
		var c: Color = (a[Mesh.ARRAY_COLOR] as PackedColorArray)[t.x]
		var kind := roundi(c.a * 10.0)
		var lamp := Vector2((uv2_in[t.x].x + 0.5) / LAMP_SLOTS, 0.5)
		uv2 = [lamp, lamp, lamp]
		if see_through:
			material = "veiculo_vidro"
			uv = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
			return true
		var at: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		if kind == 7:
			material = "veiculo_placa" if at[t.x].x < 1.5 else "veiculo_letreiro"
			for k in 3:
				uv[k] = at[t[k]] * PLATE_GRID if at[t.x].x < 1.5 else VehicleSource.sign_uv(at[t[k]], at[t.x].x)
			return true
		if kind == 4 and not livery.is_empty() and _dress(a, t):
			material = "veiculo_adesivo"
			return true
		var look: Array = VehicleSource.FINISH[kind]
		material = "veiculo_luzes" if kind == 10 else ("veiculo_pintura" if kind == 4 and livery.is_empty() else "veiculo_opaco")
		var tone := c * (paint if kind == 4 and not livery.is_empty() else Color.WHITE) * float(look[2])
		var spot := palette.uv_of(tone, look[0], look[1])
		uv = [spot, spot, spot]
		return true

	## O adesivo é uma projeção (livery_at, em shaders/vehicle.gdshaderinc): cada face cai na lateral, em cima, na frente ou
	## atrás, conforme para onde olha. Falso: esta face não tem adesivo.
	func _dress(a: Array, t: Vector3i) -> bool:
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		if (a[Mesh.ARRAY_COLOR] as PackedColorArray)[t.x].r < 0.9:
			return false                        # pintura por dentro da porta
		var look := (n[t.x] + n[t.y] + n[t.z]).normalized()
		var mid := (v[t.x] + v[t.y] + v[t.z]) / 3.0 + origin
		var box: Vector4 = livery.box
		var half: float = livery.width * 0.5
		var split: float = livery.split
		var height := 1.0 - (mid.y - box.z) / box.w
		for k in 3:
			var p := v[t[k]] + origin
			var u := clampf((p.z - box.x) / box.y, 0.0, 1.0)
			var down := clampf(1.0 - (p.y - box.z) / box.w, 0.0, 1.0)
			var x := clampf((p.x + half) / (half * 2.0), 0.0, 1.0)
			if absf(look.x) > 0.48 and height > 0.0 and height < 1.0:
				uv[k] = Vector2(1.0 - u, down * 0.34) if look.x > 0.0 else Vector2(u, 0.34 + down * 0.34)
			elif look.y > 0.55:
				uv[k] = Vector2(u * split, 0.68 + 0.32 * (1.0 - x))
			elif look.z < -0.45 and split < 0.67:
				uv[k] = Vector2(lerpf(split, 0.68, 1.0 - x), 0.68 + 0.32 * down)
			elif look.z > 0.45:
				uv[k] = Vector2(0.68 + 0.32 * x, 0.68 + 0.32 * down)
			else:
				return false
		return true


static func ids() -> Array:
	return VehicleCatalog.models().keys()


## Letreiro do ônibus: a primeira linha da folha de letreiros (o painel de cima e a tabela do lado).
static func sign_uv(at: Vector2, first: float) -> Vector2:
	if first < 3.5:
		return Vector2(at.x - 2.0, at.y * 0.1)
	return Vector2((at.x - 4.0) * 0.25, 0.8 + at.y * 0.025)


static func build(id: String, palette: ResourcePalette) -> ResourceModel:
	var out := ResourceModel.new(id, "veiculos")
	var m := VehicleCatalog.model(id)
	var sorter := CarSorter.new()
	sorter.palette = palette
	var colors: Array[String] = []
	if m.has("livery"):
		var f: Dictionary = m.form
		var l := float(f.length)
		sorter.paint = Color(String(m.get("color", "#FFFFFF")))
		sorter.livery = {"box": Vector4(-l * 0.5, l, float(m.livery.y), l * 0.34), "width": float(f.width),
			"split": 0.36 if bool(m.livery.get("front", false)) else 0.68}
		out.materials["veiculo_adesivo"] = _livery_material(m, sorter.paint)
		colors.append("#" + sorter.paint.to_html(false).to_upper())
	else:
		for c: String in VehicleCatalog.PAINTS:
			colors.append(c)
	_hero(out, sorter, id)
	for detail in [VehicleCatalog.Detail.NEAR, VehicleCatalog.Detail.MID, VehicleCatalog.Detail.FAR]:
		_fleet(out, sorter, id, detail)
	var kit := VehicleCatalog.kit(id, VehicleCatalog.Detail.HERO)
	for points: PackedVector3Array in kit.hulls:
		out.add_hull(points)
	out.extra = {"cores": colors, "raio_da_roda": snappedf(float(kit.wheel_r), 0.001), "letreiro": m.form.has("tall")}
	return out


static func _hero(out: ResourceModel, sorter: CarSorter, id: String) -> void:
	var kit := VehicleCatalog.kit(id, VehicleCatalog.Detail.HERO)
	for see_through: bool in [false, true]:
		var list: Dictionary = kit.glass if see_through else kit.solid
		for part: int in list:
			var at := Vector3.ZERO
			if part != CarShell.Part.BODY:
				at = kit.joints[part][0] if kit.has("joints") else kit.hinges[part]
			sorter.see_through = see_through
			sorter.origin = at
			var p := out.piece("%s_%s_LOD0" % [out.id, CarShell.PART_NAMES[part]], Transform3D(Basis.IDENTITY, at))
			_all_surfaces(out, p, list[part], sorter)
	sorter.see_through = false
	sorter.origin = Vector3.ZERO
	for hub: Vector3 in kit.hubs:
		var turn := Basis(Vector3.UP, PI) if hub.x < 0.0 else Basis.IDENTITY
		var p := out.piece("%s_%s_LOD0" % [out.id, wheel_name(hub)], Transform3D(Basis.IDENTITY, hub))
		_all_surfaces(out, p, kit.wheel, sorter, Transform3D(turn, Vector3.ZERO))
	if kit.has("steering"):
		_all_surfaces(out, out.piece(out.id + "_volante_LOD0", kit.steering_xf), kit.steering, sorter)


## Níveis da frota: a malha é uma só. De perto (LOD1) as rodas saem dela, para girar; dali em diante vai tudo junto.
static func _fleet(out: ResourceModel, sorter: CarSorter, id: String, detail: int) -> void:
	var kit := VehicleCatalog.kit(id, detail)
	var level: String = NAMES[detail]
	var body := out.piece("%s_corpo_%s" % [out.id, level])
	var mesh: ArrayMesh = kit.body
	if detail != VehicleCatalog.Detail.NEAR:
		_all_surfaces(out, body, mesh, sorter)
		return
	var arrays := mesh.surface_get_arrays(0)
	var moves: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var where: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx := ResourceModel.indices_of(arrays)
	var groups: Dictionary = {}                 # cubo da roda (ou nenhum) → índices (lista comum: empacotada, sairia uma cópia)
	for t in range(0, idx.size(), 3):
		var i := idx[t]
		var kind := roundi(moves[i].y)
		var hub := Vector3.INF
		if kind == CarShell.Moves.WHEEL_REAR or kind == CarShell.Moves.WHEEL_FRONT:
			hub = _hub_near(kit.hubs, where[i], verts[i].x)
		if not groups.has(hub):
			groups[hub] = []
		(groups[hub] as Array).append_array([i, idx[t + 1], idx[t + 2]])
	for hub: Vector3 in groups:
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(groups[hub])
		if hub == Vector3.INF:
			out.add(body, arrays, sorter)
		else:
			var p := out.piece("%s_%s_%s" % [out.id, wheel_name(hub), level], Transform3D(Basis.IDENTITY, hub))
			out.add(p, arrays, sorter, Transform3D(Basis.IDENTITY, -hub))
	if mesh.get_surface_count() > 1:
		sorter.see_through = true
		out.add(body, mesh.surface_get_arrays(1), sorter)
		sorter.see_through = false


static func _all_surfaces(out: ResourceModel, p: ResourceModel.Piece, mesh: ArrayMesh, sorter: CarSorter, xf: Transform3D = Transform3D.IDENTITY) -> void:
	for s in mesh.get_surface_count():
		out.add(p, mesh.surface_get_arrays(s), sorter, xf)


static func _hub_near(hubs: PackedVector3Array, at: Vector2, x: float) -> Vector3:
	for hub in hubs:
		if absf(hub.z - at.x) < 0.01 and (absf(hub.x) < 0.01 or signf(hub.x) == signf(x)):
			return hub
	return Vector3.INF


## roda_dd: dianteira direita; roda_te: traseira esquerda. Na moto, roda_d e roda_t.
static func wheel_name(hub: Vector3) -> String:
	var side := "" if absf(hub.x) < 0.01 else ("d" if hub.x > 0.0 else "e")
	return "roda_" + ("d" if hub.z < 0.0 else "t") + side


# ------------------------------------------------------------------ materiais

## Os materiais que todos os veículos dividem.
static func shared_materials(palette: ResourcePalette) -> Dictionary:
	var images := palette.images()
	var color := ImageTexture.create_from_image(images.cor)
	var finish := ImageTexture.create_from_image(images.acabamento)
	var out := {}
	for name: String in ["veiculo_opaco", "veiculo_pintura", "veiculo_luzes"]:
		out[name] = ResourceMaterials.from_palette(name, color, finish)
	(out.veiculo_pintura as StandardMaterial3D).albedo_color = Color(VehicleCatalog.PAINTS[1])
	var glass := ResourceMaterials.plain("veiculo_vidro", Color(0.012, 0.016, 0.017, 0.55), 0.03, 0.0)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	out.veiculo_vidro = glass
	out.veiculo_placa = ResourceMaterials.picture("veiculo_placa", "res://assets/vehicles/placas.png", 0.4)
	out.veiculo_letreiro = ResourceMaterials.picture("veiculo_letreiro", "res://assets/vehicles/letreiros.png", 0.4)
	return out


## Pintura com o adesivo por cima, numa imagem só.
static func _livery_material(m: Dictionary, paint: Color) -> StandardMaterial3D:
	var over := ResourceMaterials.image("res://assets/vehicles/%s.png" % m.livery.file)
	over.convert(Image.FORMAT_RGBA8)
	var img := Image.create_empty(over.get_width(), over.get_height(), false, Image.FORMAT_RGBA8)
	img.fill(paint)
	img.blend_rect(over, Rect2i(Vector2i.ZERO, over.get_size()), Vector2i.ZERO)
	img.convert(Image.FORMAT_RGB8)
	var out := ResourceMaterials.plain("veiculo_adesivo", Color.WHITE, 0.34, 0.3)
	out.albedo_texture = ImageTexture.create_from_image(img)
	out.albedo_texture.resource_name = String(m.livery.file)
	return out
