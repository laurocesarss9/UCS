class_name ScenerySource
extends RefCounted
## Cenário para o pipeline: objetos de rua, peças de cais e de praça, vegetação, prédios e interiores, feitos pelos mesmos
## construtores que montam a cidade. O que construir está na `receita` da ficha (library/<categoria>/catalogo.json):
##   {"de": "poste" | "arvore" | "objeto", "type": …}   PropBuilder
##   {"de": "peca", "type": …}                          PieceBuilder (pátio, praça, cais, quadra)
##   {"de": "predio", "style": …, "floors": …, "size": [largura, fundo]}   CityBuilder
##   {"de": "casa", …}                                  FavelaBuilder
##   {"de": "loja", "kind": "padaria"} | {"de": "interior", "lot": "loja_conecta"}   sala mobiliada, tirada do mapa
## A frente de tudo é −z, e o chão está em y = 0.

const FAMILY := "cenario"
## Acabamento por classe do vértice (Materials.K_*): [aspereza, metal, quanto da cor fica]. Os mesmos de prop.gdshader.
const FINISH := [[0.85, 0.0, 1.0], [0.45, 0.0, 1.0], [0.22, 0.15, 1.0], [0.35, 0.75, 1.0], [0.04, 0.1, 0.35], [0.3, 0.0, 0.88]]
const GLOW := 10.0                      # energia da luz que vira 1,0 na segunda coordenada
const WALL := 0.2                       # parede das salas (m)


class PropSorter:
	extends ResourceModel.Sorter
	var palette: ResourcePalette
	var two_sided := false                  # vegetação

	func sort(a: Array, t: Vector3i) -> bool:
		var colors: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var c := colors[t.x]
		var more: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		var spot: Vector2
		if two_sided:
			material = "cenario_folha"
			spot = palette.uv_of(c, 0.85, 0.0)
			for k in 3:                         # quanto balança com o vento e a semente da árvore
				uv2[k] = Vector2(colors[t[k]].a, more[t[k]].x)
		else:
			var kind := clampi(roundi(c.a * 5.0), 0, 5)
			var look: Array = ScenerySource.FINISH[kind]
			material = "cenario_luz" if kind == 5 else "cenario_opaco"
			spot = palette.uv_of(c * float(look[2]), look[0], look[1])
			var glow := (more[t.x] / ScenerySource.GLOW).clampf(0.0, 1.0) if kind == 5 else Vector2.ZERO
			uv2 = [glow, glow, glow]
		uv = [spot, spot, spot]
		return true


class SurfaceSorter:
	extends ResourceModel.Sorter
	var walls := true
	var used: Dictionary = {}               # nome da superfície → verdadeiro
	var from := Vector3.ZERO                # de onde se conta o ladrilho: no mapa, a emenda entre células não aparece
	var _tint := Color.WHITE

	func sort(a: Array, t: Vector3i) -> bool:
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var at: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var more: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		var kind := roundi(more[t.x].y)
		_tint = (a[Mesh.ARRAY_COLOR] as PackedColorArray)[t.x]
		var s: Array
		if walls:
			var height := (at[t.x].y + at[t.y].y + at[t.z].y) / 3.0
			s = SurfaceTable.wall_at(kind, height)
			if height < 0.0 and not SurfaceTable.LYING.has(kind):
				_tint = _tint.lerp(Color(0.5, 0.49, 0.46), 0.6)
			for k in 3:
				var q := v[t[k]] + from
				uv[k] = Vector2(q.x / s[1], q.z / s[2]) if SurfaceTable.LYING.has(kind) \
					else Vector2(at[t[k]].x / s[1], 1.0 - (at[t[k]].y - float(s[3])) / s[2])
		else:
			s = SurfaceTable.FLOORS[kind]
			if kind == 9 and more[t.x].x > 0.5:
				s = [SurfaceTable.CHECKERED, s[1], s[2]]
			if not SurfaceTable.TINTED_FLOORS.has(kind):
				_tint = Color.WHITE
			for k in 3:
				uv[k] = Vector2((v[t[k]].x + from.x) / s[1], (v[t[k]].z + from.z) / s[2])
		material = s[0]
		used[material] = true
		uv2 = [more[t.x], more[t.y], more[t.z]]
		return true

	## No glTF a cor do vértice é linear.
	func color_at(_c: Color) -> Color:
		return Color(_tint.r, _tint.g, _tint.b).srgb_to_linear()


static func build(card: Dictionary, category: String, palette: ResourcePalette, map: CityLayout) -> ResourceModel:
	var out := ResourceModel.new(card.id, category)
	var recipe: Dictionary = card.receita
	match String(recipe.de):
		"loja":
			_shop(out, palette, map, String(recipe.kind))
		"interior":
			_interior(out, palette, map, String(recipe.lot))
		"peca":
			var it := recipe.merged({"pos": Vector3.ZERO, "yaw": 0.0, "level": 0}, true)
			_level(out, palette, 0, func(b: CellBatcher) -> void: PieceBuilder.near(b, it))
			var whole := out.pieces.is_empty()
			_level(out, palette, 0 if whole else 1, func(b: CellBatcher) -> void: PieceBuilder.far(b, it))
			if whole:
				out.extra["sempre_carregado"] = true    # guindaste, navio, armazém: do tamanho de um prédio, e sempre à vista
		_:
			_level(out, palette, 0, func(b: CellBatcher) -> void: _place(b, recipe))
	return out


static func _place(b: CellBatcher, recipe: Dictionary) -> void:
	var it := recipe.merged({"pos": Vector3.ZERO, "yaw": 0.0}, true)
	if it.get("color") is String:
		it.color = Util.color(it.color)
	var layout := CityLayout.new()
	match String(recipe.de):
		"poste":
			layout.lamps.append(it)
			PropBuilder.build_items(layout, b, {"lamps": [0]})
		"arvore":
			layout.trees.append(it)
			PropBuilder.build_items(layout, b, {"trees": [0]})
		"objeto":
			layout.props.append(it)
			PropBuilder.build_items(layout, b, {"props": [0]})
		"predio":
			var size := Util.vec2(recipe.size)
			CityBuilder.building(b, {"rect": Rect2(-size * 0.5, size), "ground_y": 0.0, "height": float(recipe.height), "style": int(recipe.style),
				"seed": float(recipe.get("seed", 3.0)), "color": it.color, "roof": recipe.get("roof", "flat"), "roof_color": Color(0.6, 0.59, 0.56)})
		"casa":
			var floors := int(recipe.floors)
			var house := {"center": Vector2.ZERO, "size": Util.vec2(recipe.size), "angle": PI, "special_id": "", "interior": "", "shop": "", "sign": "",
				"seed": float(recipe.get("seed", 3.0)), "floors": floors, "style": int(recipe.style), "color": it.color, "ground_y": 0.0, "y0": -0.6,
				"top": floors * FavelaLayout.FLOOR_H + 0.25, "front": Vector2(0.0, -1.0), "extras": recipe.get("extras", {})}
			FavelaBuilder._house(layout, b, house)
			FavelaBuilder.build_house_detail(layout, b, house)
		_:
			push_error("receita desconhecida: %s" % recipe)


## Constrói num grupo só e reparte pelos materiais do pipeline.
static func _level(out: ResourceModel, palette: ResourcePalette, lod: int, make: Callable, xf: Transform3D = Transform3D.IDENTITY, inside: AABB = AABB()) -> void:
	var b := CellBatcher.new()
	b.single = true
	make.call(b)
	add_built(out, palette, lod, b.extract(), xf, inside)


## O que um CellBatcher extraiu, repartido pelos materiais do pipeline. `xf` leva do lugar no mapa ao da peça; com `inside`,
## só entra o que couber na caixa.
static func add_built(out: ResourceModel, palette: ResourcePalette, lod: int, got: Dictionary, xf: Transform3D = Transform3D.IDENTITY, inside: AABB = AABB()) -> void:
	if got.meshes.is_empty():
		return
	var piece := out.piece("%s_LOD%d" % [out.id, lod])
	var props := PropSorter.new()
	props.palette = palette
	for mat: String in got.meshes:
		var sorter: ResourceModel.Sorter = props
		var kind := mat.get_slice("@", 0).trim_prefix("tunnel_")
		props.two_sided = kind == "foliage"
		if kind == "facade" or kind == "ground":
			sorter = SurfaceSorter.new()
			(sorter as SurfaceSorter).walls = kind == "facade"
			(sorter as SurfaceSorter).from = Vector3.ZERO if inside.has_volume() else -xf.origin
		for arrays: Array in got.meshes[mat]:
			var a := arrays if xf.is_equal_approx(Transform3D.IDENTITY) else moved(arrays, xf)
			if inside.has_volume():
				a = _kept(a, inside)
			if kind == "facade":
				a = _cut_rows(a)
			out.add(piece, a, sorter)
		if sorter is SurfaceSorter:
			var list: Dictionary = out.extra.get_or_add("superficies", {})
			list.merge((sorter as SurfaceSorter).used)
	if lod == 0:
		var signs: Array = []
		for s: Dictionary in got.signs:
			var at: Vector3 = xf * (s.pos as Vector3)
			if not inside.has_volume() or inside.grow(0.3).has_point(at):
				signs.append({"texto": s.text, "pos": ResourceModel._short(ResourceModel.turned(at)), "giro": roundi(rad_to_deg(float(s.yaw) + xf.basis.get_euler().y)),
					"largura": s.width, "altura": s.height, "cor": (s.color as Color).to_html(false)})
		if not signs.is_empty():
			out.extra["letreiros"] = signs
		var shapes: Array = []
		for d: Array in got.shapes:
			if not inside.has_volume():
				shapes.append(_shape_at(d, xf))
			elif d[0] == "box" and inside.has_point(xf * (d[2] as Transform3D).origin) and maxf(d[1].x, d[1].z) < inside.size[inside.size.max_axis_index()] * 0.98:
				shapes.append([d[0], d[1], xf * (d[2] as Transform3D)])
			elif d[0] == "cyl" and inside.has_point(xf * (d[2] as Transform3D).origin):
				shapes.append([d[0], d[1], xf * (d[2] as Transform3D)])
		out.add_shapes(shapes)


static func _shape_at(d: Array, xf: Transform3D) -> Array:
	return [d[0], xf * (d[1] as PackedVector3Array), d[2]] if d[0] in ["faces", "malha"] else [d[0], d[1], xf * (d[2] as Transform3D)]


# ------------------------------------------------------------------ salas

static func _shop(out: ResourceModel, palette: ResourcePalette, map: CityLayout, kind: String) -> void:
	for shop: Dictionary in map.shops:
		if String(shop.kind) != kind:
			continue
		var room := AABB(Vector3(-shop.hw, 0.0, 0.0), Vector3(float(shop.hw) * 2.0, shop.room_h, shop.depth))
		var make := func(b: CellBatcher) -> void:
			ShopBuilder.build_shell(b, map.lots[int(shop.lot)], shop)
			ShopBuilder.furnish(b, shop)
		_room(out, palette, make, ShopLayout.frame(shop), room, Vector2(shop.door_w, shop.door_h))
		return
	push_error("o mapa não tem loja do tipo " + kind)


static func _interior(out: ResourceModel, palette: ResourcePalette, map: CityLayout, id: String) -> void:
	var lot: Dictionary = {}
	for l: Dictionary in map.lots:
		if String(l.get("special_id", "")) == id:
			lot = l
	var house := lot.is_empty()
	if house:
		for h: Dictionary in map.favela.houses:
			if String(h.special_id) == id:
				lot = h
	if lot.is_empty():
		push_error("lote com interior não encontrado: " + id)
		return
	var door: Dictionary = lot.door
	var at := Util.vec2(door.pos)
	var out_dir: Vector2 = {"south": Vector2(0, 1), "north": Vector2(0, -1), "east": Vector2(1, 0), "west": Vector2(-1, 0)}[String(door.side)]
	var inward := -out_dir
	var along := Vector2(inward.y, -inward.x)
	var origin := at + inward * WALL
	var floor_y := float(lot.ground_y) + (0.02 if house else 0.01)
	var frame := Transform3D(Basis(Vector3(along.x, 0, along.y), Vector3.UP, Vector3(inward.x, 0, inward.y)), Vector3(origin.x, floor_y, origin.y))
	var rect: Rect2 = Rect2((lot.center as Vector2) - (lot.size as Vector2) * 0.5, lot.size) if house else (lot.get("room", Rect2()) as Rect2)
	if house:
		rect = rect.grow(-WALL)
	elif not rect.has_area():                       # loja: a sala ocupa 9,6 m a partir da porta
		rect = (lot.rect as Rect2).grow(-WALL)
		rect = Rect2(rect.position.x, rect.end.y - 9.6, rect.size.x, 9.6)
	var back := frame.affine_inverse()
	var a := back * Vector3(rect.position.x, floor_y, rect.position.y)
	var room := AABB(a, Vector3.ZERO).expand(back * Vector3(rect.end.x, floor_y + (2.5 if house else 3.4), rect.end.y))
	var make := func(b: CellBatcher) -> void:
		if house:
			InteriorBuilder.build_house(map, b, lot)
		else:
			InteriorBuilder.build_lot(map, b, lot)
	_room(out, palette, make, frame, room, Vector2(float(door.get("width", 1.0)), float(door.get("height", 2.1))))


## A sala sozinha: tudo o que o construtor pôs dentro dela, na medida da porta (origem na soleira, porta para −z), com paredes,
## piso e teto sólidos em volta.
static func _room(out: ResourceModel, palette: ResourcePalette, make: Callable, frame: Transform3D, room: AABB, door: Vector2) -> void:
	var keep := AABB(room.position - Vector3(0.05, 0.05, WALL + 0.01), room.size + Vector3(0.1, 0.1, WALL + 0.06))
	_level(out, palette, 0, make, frame.affine_inverse(), keep)
	var a := room.position
	var b := room.end
	var half := door.x * 0.5
	var t := WALL
	for box: AABB in [AABB(Vector3(a.x - t, a.y, a.z), Vector3(t, room.size.y, room.size.z)), AABB(Vector3(b.x, a.y, a.z), Vector3(t, room.size.y, room.size.z)),
			AABB(Vector3(a.x, a.y, b.z), Vector3(room.size.x, room.size.y, t)), AABB(Vector3(a.x, a.y - t, a.z), Vector3(room.size.x, t, room.size.z)),
			AABB(Vector3(a.x, b.y, a.z), Vector3(room.size.x, t, room.size.z)), AABB(Vector3(a.x, a.y, a.z - t), Vector3(-half - a.x, room.size.y, t)),
			AABB(Vector3(half, a.y, a.z - t), Vector3(b.x - half, room.size.y, t)), AABB(Vector3(-half, door.y, a.z - t), Vector3(door.x, room.size.y - door.y, t))]:
		if box.size.x > 0.02 and box.size.y > 0.02:
			out.add_shapes([["box", box.size, Transform3D(Basis.IDENTITY, box.get_center())]])


# ------------------------------------------------------------------ malhas

static func moved(arrays: Array, xf: Transform3D) -> Array:
	var out := arrays.duplicate()
	out[Mesh.ARRAY_VERTEX] = xf * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	out[Mesh.ARRAY_NORMAL] = Transform3D(xf.basis, Vector3.ZERO) * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)
	return out


## Só os triângulos inteiros dentro da caixa.
static func _kept(arrays: Array, box: AABB) -> Array:
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx := ResourceModel.indices_of(arrays)
	var kept := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if box.has_point(v[idx[t]]) and box.has_point(v[idx[t + 1]]) and box.has_point(v[idx[t + 2]]):
			kept.append_array(idx.slice(t, t + 3))
	var out := arrays.duplicate()
	out[Mesh.ARRAY_INDEX] = kept
	return out


## Corta os triângulos das paredes na altura em que o ladrilho troca (o pé e o fim do térreo).
static func _cut_rows(arrays: Array) -> Array:
	var out := arrays
	var kinds: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var heights: Dictionary = {}
	for k in kinds:
		for h in SurfaceTable.breaks(roundi(k.y)):
			heights[h] = true
	for h: float in heights:
		out = _cut_at(out, h)
	return out


static func _cut_at(arrays: Array, h: float) -> Array:
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL].duplicate()
	var c: PackedColorArray = arrays[Mesh.ARRAY_COLOR].duplicate()
	var at: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV].duplicate()
	var more: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2].duplicate()
	var idx := ResourceModel.indices_of(arrays)
	var out := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		var tri := [idx[t], idx[t + 1], idx[t + 2]]
		var kind := roundi(more[tri[0]].y)
		var sides := tri.map(func(i: int) -> float: return at[i].y - h)
		if not SurfaceTable.breaks(kind).has(h) or sides.min() > -0.001 or sides.max() < 0.001:
			out.append_array(tri)
			continue
		var above: Array[int] = []
		var below: Array[int] = []
		for k in 3:
			var i: int = tri[k]
			var j: int = tri[(k + 1) % 3]
			(above if sides[k] >= 0.0 else below).append(i)
			if (sides[k] >= 0.0) != (sides[(k + 1) % 3] >= 0.0):
				var w: float = sides[k] / (sides[k] - sides[(k + 1) % 3])
				above.append(v.size())
				below.append(v.size())
				v.append(v[i].lerp(v[j], w))
				n.append(n[i])
				c.append(c[i])
				at.append(at[i].lerp(at[j], w))
				more.append(more[i])
		for poly: Array[int] in [above, below]:
			for k in range(1, poly.size() - 1):
				out.append_array([poly[0], poly[k], poly[k + 1]])
	var res := arrays.duplicate()
	res[Mesh.ARRAY_VERTEX] = v
	res[Mesh.ARRAY_NORMAL] = n
	res[Mesh.ARRAY_COLOR] = c
	res[Mesh.ARRAY_TEX_UV] = at
	res[Mesh.ARRAY_TEX_UV2] = more
	res[Mesh.ARRAY_INDEX] = out
	return res


# ------------------------------------------------------------------ materiais

static func shared_materials(palette: ResourcePalette) -> Dictionary:
	var images := palette.images()
	var color := ImageTexture.create_from_image(images.cor)
	var finish := ImageTexture.create_from_image(images.acabamento)
	var out := {}
	for name: String in ["cenario_opaco", "cenario_luz", "cenario_folha"]:
		out[name] = ResourceMaterials.from_palette(name, color, finish)
	(out.cenario_folha as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	return out


## Material de uma superfície que se repete, com as texturas que o SurfaceBaker já gravou em `folder` (ou só com o nome).
static func surface_material(name: String, folder: String) -> StandardMaterial3D:
	var m := ResourceMaterials.plain(name, Color.WHITE, 0.86, 0.0)
	m.vertex_color_use_as_albedo = true
	var path := folder.path_join(name)
	if FileAccess.file_exists(path + "_cor.png"):
		m.albedo_texture = ResourceMaterials.texture(path + "_cor.png")
		m.roughness = 1.0
		m.roughness_texture = ResourceMaterials.texture(path + "_acabamento.png")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.metallic = 1.0
		m.metallic_texture = m.roughness_texture
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	return m
