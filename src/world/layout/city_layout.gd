class_name CityLayout
extends RefCounted
## Converte o JSON do mapa (data/world/*.json) em um layout determinístico:
## relevo, ruas, quadras, lotes, comunidade, mobiliário urbano, POIs e dados do mapa.
## Não cria nós: os builders (src/world/builders) transformam o layout em cena 3D.
##
## Eixos: x = leste, z = sul (mar ao sul), y = altura. Retângulos Rect2 usam (x, z).

const CELL := 128.0
const FLAT_MARGIN := 4.0
const FLAT_BLEND := 6.0

const PALETTES := {
	"zona_sul": ["#ECE7DD", "#E4DCCB", "#F2EFE8", "#D9D2C3", "#E8E0D0", "#CFC8BA", "#E9DCC9",
		"#D6CFC0", "#BFC5C9", "#E3D5BE", "#F0E6D2", "#C8BFAF", "#D8E3E0", "#E6D3C3", "#B9C3C8"],
	"colonial": ["#E8C872", "#D9A441", "#E3B65C", "#C98B4E", "#7FA7C9", "#9CC5B0", "#E7B7B0",
		"#F0E2B6", "#D7C6A2", "#C46F55", "#A9C8D8", "#EDE0C8", "#E2CF8F", "#B8D4C0"],
	"office": ["#8E9AA3", "#A7B0B5", "#6F7C86", "#B5B9B8"],
}
const SHOPS := {
	"zona_sul": ["FARMÁCIA PRINCESA", "PADARIA ATLÂNTICA", "HORTIFRUTI", "SUCOS & CIA", "ÓTICA MAR",
		"BANCO ORLA", "PET SHOP", "LAVANDERIA", "BOTEQUIM DO ZÉ", "PIZZARIA SOLAR", "SALÃO BELA",
		"CHAVEIRO", "PAPELARIA", "AÇAÍ DA PRAIA", "LOJA DE SURF", "MERCADO SUL", "CAFÉ COPAÍBA"],
	"colonial": ["ALFAIATARIA", "SEBO DO CENTRO", "CASA DOS FIOS", "RELOJOARIA", "LIVRARIA ROSÁRIO",
		"BAR LUIZ VELHO", "ARMARINHO", "CONFEITARIA IMPERIAL", "CAMBIO", "LOTÉRICA", "TECIDOS",
		"FERRAGENS", "CHOPERIA", "SAPATARIA", "RESTAURANTE LAPA", "ANTIQUÁRIO"],
}

var data: Dictionary = {}
var map_id := ""
var map_name := ""
var seed_value := 0
var rng := RandomNumberGenerator.new()
var terrain := TerrainField.new()
var favela: FavelaLayout
var bounds := Rect2()
var sidewalk_h := 0.16
var hill_limit := 3.0
var water_level := -1.0

var roads: Array[Dictionary] = []
var blocks: Array[Dictionary] = []
var lots: Array[Dictionary] = []
var lamps: Array[Dictionary] = []
var trees: Array[Dictionary] = []
var props: Array[Dictionary] = []
var cars: Array[Dictionary] = []
var walls: Array[Dictionary] = []
var signs: Array[Dictionary] = []
## Comércio com interior (ShopLayout): padarias, botequins e farmácias.
var shops: Array[Dictionary] = []
var crossings: Array[Dictionary] = []
var map_labels: Array[Dictionary] = []
var walk_loops: Array[Dictionary] = []
## O que é grande e fica por onde se anda (banca, quiosque, pilares dos Arcos), em planta: ver WalkLines.
var solids: Array[Rect2] = []
## Rede de pedestres (calçadas, faixas, calçadão, caminhos da comunidade e entradas).
var ped: PedGraph
## Malha das ruas para quem dirige (faixas, mão, cruzamentos).
var streets: RoadNetwork
## Linhas de ônibus: caminho de cada uma e os pontos em que param.
var bus: BusNetwork
## Moradores com casa, trabalho e agenda (rotina da cidade).
var citizens: Citizens
var ambient_spots: Array[Dictionary] = []
var pois: Array[Dictionary] = []
var npcs: Array[Dictionary] = []
var evidence: Array[Dictionary] = []
var districts: Array[Dictionary] = []
var special_lots: Dictionary = {}
## Pontos nomeados criados pelos builders (ex.: "loja_conecta:dvr" → Transform3D, ":room" → AABB).
var anchors: Dictionary = {}
var block_lots: Dictionary = {}  # índice da quadra -> Array[int] de lotes
var yards: Array[YardLayout] = []  # pátios murados (quadras especiais "patio")
var coast: Dictionary = {}
## As duas pistas da avenida da orla, no formato das ruas e com `oneway` (o sentido em x). Ficam fora de
## `roads`, que é a malha das quadras.
var avenue: Array[Dictionary] = []
var player_spawn := Vector3.ZERO
var player_spawn_yaw := 0.0

var _road_buckets: Dictionary = {}
var _block_buckets: Dictionary = {}
var _lot_buckets: Dictionary = {}


static func load_from_file(path: String) -> CityLayout:
	var d: Variant = Util.load_json(path)
	if not (d is Dictionary):
		push_error("CityLayout: mapa inválido em %s" % path)
		return null
	var layout := CityLayout.new()
	layout.build(d)
	return layout


func build(d: Dictionary) -> void:
	var t0 := Time.get_ticks_msec()
	data = d
	map_id = d.get("id", "mapa")
	map_name = d.get("name", "")
	seed_value = int(d.get("seed", 1))
	rng.seed = seed_value
	var b: Array = d.get("bounds", [-500, -500, 500, 500])
	bounds = Rect2(float(b[0]), float(b[1]), float(b[2]) - float(b[0]), float(b[3]) - float(b[1]))
	sidewalk_h = float(d.get("sidewalk_height", 0.16))
	hill_limit = float(d.get("city_hill_limit", 3.0))
	water_level = float(d.get("water_level", -1.0))
	coast = d.get("coast", {})
	if not coast.is_empty():
		var xr: Array = coast.x_range
		for lane: Array in [[coast.avenue_z[0], coast.median_z[0], -1.0], [coast.median_z[1], coast.avenue_z[1], 1.0]]:
			avenue.append({"kind": "segment", "axis": "x", "name": coast.avenue_name, "avenue": true, "oneway": lane[2],
				"rect": Rect2(float(xr[0]), float(lane[0]), float(xr[1]) - float(xr[0]), float(lane[1]) - float(lane[0]))})
	districts.assign(d.get("districts", []))
	terrain.setup(seed_value, d)

	for sl: Dictionary in d.get("special_lots", []):
		special_lots[sl.id] = sl
	for g: Dictionary in d.get("grids", []):
		_generate_grid(g)
	_register_city_flats()
	_generate_lots()
	_register_pads()
	favela = FavelaLayout.new()
	favela.build(self, d.get("favela", {}))
	_open_median()
	streets = RoadNetwork.build(self)
	StreetFurniture.populate(self)
	streets.link_crossings(crossings)
	var doorways := ShopLayout.assign(self)
	bus = BusNetwork.build(self)
	WalkLines.settle(self)
	ped = PedGraph.build(self)
	_collect_entities()
	_build_map_labels()
	citizens = Citizens.build(self)
	print("[CityLayout] %s: %d ruas, %d quadras, %d lotes, %d casas, %d postes, %d árvores, %d props, %d carros, %d lojas com interior (entradas: %d itens deslocados, %d removidos) em %d ms" % [
		map_id, roads.size(), blocks.size(), lots.size(), favela.houses.size(), lamps.size(),
		trees.size(), props.size(), cars.size(), shops.size(), int(doorways.moved), int(doorways.removed), Time.get_ticks_msec() - t0])
	print("[CityLayout] pedestres: grafo com %d nós em %.1f ms; %d moradores, %d lugares em %.1f ms %s" % [
		ped.node_count(), float(ped.stats.ms), int(citizens.stats.moradores), int(citizens.stats.lugares),
		float(citizens.stats.ms), str(citizens.stats.perfis)])


# --- Malha viária e quadras ----------------------------------------------------------------

func _generate_grid(g: Dictionary) -> void:
	var gid: String = g.get("id", "grid")
	var style: String = g.get("style", "zona_sul")
	var district: String = g.get("district", "")
	var xs: Array = g.get("xs", [])
	var zs: Array = g.get("zs", [])
	var rw := float(g.get("road_width", 9.0))
	var sw := float(g.get("sidewalk", 3.0))
	var wide: Dictionary = g.get("wide", {})
	var skip_x: Array = g.get("skip_x_lines", [])
	var skip_z: Array = g.get("skip_z_lines", [])
	var x_names: Array = g.get("x_names", [])
	var z_names: Array = g.get("z_names", [])
	var south_edge := float(g.get("south_edge", zs[zs.size() - 1]))
	var south_sw := float(g.get("south_sidewalk", sw))
	var has_south := south_edge > float(zs[zs.size() - 1]) + 0.1
	var flow: Dictionary = g.get("flow", {})          # mão das ruas estreitas: "x:-560": "s", "z:26": "e"

	var wxs: Array[float] = []
	for x: Variant in xs:
		wxs.append(float(wide.get("x:%d" % int(x), rw)))
	var wzs: Array[float] = []
	for z: Variant in zs:
		wzs.append(float(wide.get("z:%d" % int(z), rw)))
	var zb: Array[float] = []
	for z: Variant in zs:
		zb.append(float(z))
	if has_south:
		zb.append(south_edge)

	# Ruas no sentido x (em cada linha z)
	for j in zs.size():
		if skip_z.has(zs[j]):
			continue
		var zc := float(zs[j])
		for i in xs.size() - 1:
			var x0 := float(xs[i]) + wxs[i] * 0.5
			var x1 := float(xs[i + 1]) - wxs[i + 1] * 0.5
			_add_road(Rect2(x0, zc - wzs[j] * 0.5, x1 - x0, wzs[j]), "x",
				z_names[j] if j < z_names.size() else "", wzs[j], district, gid, "segment", _flow_of(flow, "z", zs[j], wzs[j], j))
	# Ruas no sentido z (em cada linha x)
	for i in xs.size():
		if skip_x.has(xs[i]):
			continue
		var xc := float(xs[i])
		for r in zb.size() - 1:
			var z0 := zb[r] + wzs[r] * 0.5
			var z1 := zb[r + 1] - (wzs[r + 1] * 0.5 if r + 1 < zs.size() else 0.0)
			_add_road(Rect2(xc - wxs[i] * 0.5, z0, wxs[i], z1 - z0), "z",
				x_names[i] if i < x_names.size() else "", wxs[i], district, gid, "segment", _flow_of(flow, "x", xs[i], wxs[i], i))
	# Cruzamentos
	for i in xs.size():
		if skip_x.has(xs[i]):
			continue
		for j in zs.size():
			if skip_z.has(zs[j]):
				continue
			var r := Rect2(float(xs[i]) - wxs[i] * 0.5, float(zs[j]) - wzs[j] * 0.5, wxs[i], wzs[j])
			_add_road(r, "", "", maxf(wxs[i], wzs[j]), district, gid, "intersection")
	# Quadras
	for i in xs.size() - 1:
		for r in zb.size() - 1:
			var x0 := float(xs[i]) + wxs[i] * 0.5
			var x1 := float(xs[i + 1]) - wxs[i + 1] * 0.5
			var z0 := zb[r] + wzs[r] * 0.5
			var at_south := r + 1 >= zs.size()
			var z1 := zb[r + 1] - (0.0 if at_south else wzs[r + 1] * 0.5)
			var rect := Rect2(x0, z0, x1 - x0, z1 - z0)
			var sws := [sw, sw, south_sw if at_south else sw, sw]  # n, e, s, w
			var inner := Rect2(x0 + sws[3], z0 + sws[0], rect.size.x - sws[1] - sws[3], rect.size.y - sws[0] - sws[2])
			var blk := {
				"rect": rect, "inner": inner, "sw": sws, "district": district, "style": style,
				"grid": gid, "ix": i, "iz": r, "beachfront": at_south, "special": "", "special_id": "",
				"name": "", "city": _is_city_block(rect, inner),
				"street_names": [z_names[r] if r < z_names.size() else "",
					x_names[i + 1] if i + 1 < x_names.size() else "",
					(z_names[r + 1] if r + 1 < z_names.size() else coast.get("avenue_name", "")),
					x_names[i] if i < x_names.size() else ""],
			}
			for sb: Dictionary in data.get("special_blocks", []):
				var at := Util.vec2(sb.get("at", [0, 0]))
				if rect.has_point(at):
					blk.special = sb.get("type", "")
					blk.special_id = sb.get("id", "")
					blk.name = sb.get("name", "")
					blk.church = sb.get("church", "")
					blk.plan = sb.get("plan", "")
					blk.city = true
			blocks.append(blk)
			_register(_block_buckets, rect, blocks.size() - 1)


## Sentido de uma rua (+1 leste ou sul, −1 oeste ou norte; 0 = mão dupla). Sem indicação no mapa, alternam.
static func _flow_of(flow: Dictionary, axis: String, at: Variant, width: float, index: int) -> int:
	if width >= RoadNetwork.NARROW:
		return 0
	var way := String(flow.get("%s:%d" % [axis, int(at)], ""))
	if way == "":
		return 1 if index % 2 == 0 else -1
	return 1 if way in ["s", "e"] else -1


func _add_road(rect: Rect2, axis: String, road_name: String, width: float, district: String,
		gid: String, kind: String, oneway: int = 0) -> void:
	if rect.size.x <= 0.1 or rect.size.y <= 0.1:
		return
	var city := max_hill_in_rect(rect, 8.0) < hill_limit
	if not city:
		return
	var rd := {"rect": rect, "axis": axis, "name": road_name, "width": width, "district": district, "grid": gid, "kind": kind}
	if oneway != 0:
		rd.oneway = float(oneway)
	roads.append(rd)
	_register(_road_buckets, rect, roads.size() - 1)


func _is_city_block(rect: Rect2, inner: Rect2) -> bool:
	if terrain.hill_height(rect.get_center().x, rect.get_center().y) >= 2.0:
		return false
	var ok := 0
	for fx: float in [0.04, 0.5, 0.96]:
		for fz: float in [0.04, 0.5, 0.96]:
			var p := inner.position + inner.size * Vector2(fx, fz)
			if terrain.hill_height(p.x, p.y) < hill_limit:
				ok += 1
	return ok >= 6


func max_hill_in_rect(r: Rect2, step: float) -> float:
	var nx := maxi(1, ceili(r.size.x / step))
	var nz := maxi(1, ceili(r.size.y / step))
	var m := 0.0
	for ix in nx + 1:
		for iz in nz + 1:
			var p := r.position + r.size * Vector2(float(ix) / nx, float(iz) / nz)
			m = maxf(m, terrain.hill_height(p.x, p.y))
	return m


## Orla: o canteiro abre onde uma rua desce até a avenida (quem vem por ela cruza para a pista do mar) e no
## retorno da ponta.
func _open_median() -> void:
	if coast.is_empty():
		return
	var mz: Array = coast.median_z
	for t in RoadNetwork.tees(self):
		var r: Rect2 = t.rect
		if r.end.y > float(mz[1]) and float(t.mouth.get("oneway", 0.0)) * float(t.side) > 0.0:
			avenue.append({"kind": "opening", "axis": "z", "name": coast.avenue_name,
				"rect": Rect2(r.position.x, float(mz[0]), r.size.x, float(mz[1]) - float(mz[0]))})
	var ret: Array = coast.get("turnaround", [])
	if ret.size() == 2:
		avenue.append({"kind": "turnaround", "axis": "z", "name": coast.avenue_name,
			"rect": Rect2(float(ret[0]), float(coast.avenue_z[0]), float(ret[1]) - float(ret[0]), float(coast.avenue_z[1]) - float(coast.avenue_z[0]))})


## Trechos [de, até] em x onde o canteiro central da orla existe.
func median_runs() -> Array[Vector2]:
	var out: Array[Vector2] = []
	if coast.is_empty():
		return out
	var gaps: Array[Vector2] = []
	for rd in avenue:
		if rd.kind != "segment":
			gaps.append(Vector2((rd.rect as Rect2).position.x, (rd.rect as Rect2).end.x))
	gaps.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var from := float(coast.x_range[0])
	for g in gaps:
		out.append(Vector2(from, g.x))
		from = g.y
	if float(coast.x_range[1]) - from > 1.0:
		out.append(Vector2(from, float(coast.x_range[1])))
	return out


func _register_city_flats() -> void:
	for rd in roads:
		terrain.add_flat((rd.rect as Rect2).grow(FLAT_MARGIN), FLAT_BLEND)
	for blk in blocks:
		if blk.city:
			terrain.add_flat((blk.rect as Rect2).grow(FLAT_MARGIN), FLAT_BLEND)
	# Orla: avenida + calçadão (só afeta morros; a praia já é plana até o calçadão)
	var xr: Array = coast.get("x_range", [-600, 600])
	var az: Array = coast.get("avenue_z", [196, 220])
	var cz: Array = coast.get("calcadao_z", [220, 230])
	terrain.add_flat(Rect2(float(xr[0]), float(az[0]) - 8.0, float(xr[1]) - float(xr[0]), float(cz[1]) - float(az[0]) + 8.0),
		FLAT_BLEND)


# --- Lotes -----------------------------------------------------------------------------------

func _generate_lots() -> void:
	for bi in blocks.size():
		var blk := blocks[bi]
		if not blk.city or (blk.special != "" and blk.special != "patio"):
			continue
		var first := lots.size()
		_subdivide_block(bi, blk)
		if blk.special == "patio":
			# os lotes são sorteados e descartados: assim o resto da cidade continua igual
			_drop_lots(bi, first)
	# Lotes especiais fora de quadras (ex.: favela) entram direto
	for id: String in special_lots:
		var sl: Dictionary = special_lots[id]
		if sl.get("kind", "") == "favela":
			continue
		var found := false
		for lot in lots:
			if lot.get("special_id", "") == id:
				found = true
		if not found:
			push_warning("CityLayout: lote especial %s não coube em nenhuma quadra" % id)


func _drop_lots(bi: int, first: int) -> void:
	lots.resize(first)
	block_lots.erase(bi)
	for k: Vector2i in _lot_buckets:
		var arr: PackedInt32Array = _lot_buckets[k]
		while not arr.is_empty() and arr[arr.size() - 1] >= first:
			arr.remove_at(arr.size() - 1)
		_lot_buckets[k] = arr


func _style_params(style: String) -> Dictionary:
	if style == "colonial":
		return {"dmin": 12.0, "dmax": 18.0, "fmin": 8.0, "fmax": 14.0}
	return {"dmin": 18.0, "dmax": 24.0, "fmin": 12.0, "fmax": 22.0}


func _subdivide_block(bi: int, blk: Dictionary) -> void:
	var inner: Rect2 = blk.inner
	var style: String = blk.style
	var p := _style_params(style)
	var dn := rng.randf_range(p.dmin, p.dmax)
	var ds := rng.randf_range(p.dmin, p.dmax)
	if blk.beachfront:
		ds = rng.randf_range(22.0, 26.0)
	if inner.size.y < dn + ds + 4.0:
		dn = inner.size.y * 0.5
		ds = inner.size.y * 0.5
	var holes: Array[Rect2] = []
	var specials: Array[Dictionary] = []
	for id: String in special_lots:
		var sl: Dictionary = special_lots[id]
		if sl.get("kind", "") == "favela":
			continue
		var r := _rect_from(sl.rect)
		if inner.grow(0.5).encloses(r):
			holes.append(r)
			specials.append(sl)
			if r.end.y >= inner.end.y - 0.5:
				ds = inner.end.y - r.position.y
			elif r.position.y <= inner.position.y + 0.5:
				dn = r.end.y - inner.position.y
	for i in specials.size():
		_add_special_lot(bi, specials[i], holes[i])

	var x0 := inner.position.x
	var x1 := inner.end.x
	var z0 := inner.position.y
	var z1 := inner.end.y
	_add_strip_lots(bi, blk, Rect2(x0, z1 - ds, x1 - x0, ds), "x", 1, holes, p)
	_add_strip_lots(bi, blk, Rect2(x0, z0, x1 - x0, dn), "x", 4, holes, p)
	var mid := z1 - ds - (z0 + dn)
	if mid > 6.0:
		var dw := minf(rng.randf_range(p.dmin, p.dmax), inner.size.x * 0.5)
		var de := minf(rng.randf_range(p.dmin, p.dmax), inner.size.x * 0.5)
		_add_strip_lots(bi, blk, Rect2(x0, z0 + dn, dw, mid), "z", 8, holes, p)
		_add_strip_lots(bi, blk, Rect2(x1 - de, z0 + dn, de, mid), "z", 2, holes, p)


func _add_strip_lots(bi: int, blk: Dictionary, strip: Rect2, axis: String, front: int,
		holes: Array[Rect2], p: Dictionary) -> void:
	var a0 := strip.position.x if axis == "x" else strip.position.y
	var a1 := strip.end.x if axis == "x" else strip.end.y
	var intervals: Array[Vector2] = [Vector2(a0, a1)]
	for h in holes:
		if not h.intersects(strip.grow(-0.2)):
			continue
		var h0 := h.position.x if axis == "x" else h.position.y
		var h1 := h.end.x if axis == "x" else h.end.y
		var next: Array[Vector2] = []
		for iv in intervals:
			if h1 <= iv.x or h0 >= iv.y:
				next.append(iv)
				continue
			if h0 - iv.x > 0.5:
				next.append(Vector2(iv.x, h0))
			if iv.y - h1 > 0.5:
				next.append(Vector2(h1, iv.y))
		intervals = next
	for iv in intervals:
		var length := iv.y - iv.x
		if length < 3.0:
			continue
		var n := maxi(1, roundi(length / rng.randf_range(p.fmin, p.fmax)))
		var cuts: Array[float] = [iv.x]
		for k in range(1, n):
			var base := iv.x + length * float(k) / n
			cuts.append(base + rng.randf_range(-0.15, 0.15) * length / n)
		cuts.append(iv.y)
		for k in n:
			var r: Rect2
			if axis == "x":
				r = Rect2(cuts[k], strip.position.y, cuts[k + 1] - cuts[k], strip.size.y)
			else:
				r = Rect2(strip.position.x, cuts[k], strip.size.x, cuts[k + 1] - cuts[k])
			var f := front
			var inner: Rect2 = blk.inner
			if absf(r.position.x - inner.position.x) < 0.3:
				f |= 8
			if absf(r.end.x - inner.end.x) < 0.3:
				f |= 2
			if absf(r.position.y - inner.position.y) < 0.3:
				f |= 4
			if absf(r.end.y - inner.end.y) < 0.3:
				f |= 1
			_add_lot(bi, blk, r, f)


func _add_lot(bi: int, blk: Dictionary, r: Rect2, front: int) -> void:
	var style: String = blk.style
	var lot := {
		"rect": r, "front": front, "district": blk.district, "block": bi, "ground_y": sidewalk_h,
		"seed": rng.randf() * 100.0, "roof": "flat", "roof_color": Color(0.6, 0.59, 0.56),
		"special_id": "", "interior": "", "shop": "", "shop_color": Color.WHITE,
	}
	var palette: Array = PALETTES[style if PALETTES.has(style) else "zona_sul"]
	lot.color = Util.color(palette[rng.randi() % palette.size()])
	if style == "colonial":
		var tower := r.size.x >= 12.0 and r.size.y >= 14.0 and rng.randf() < 0.12
		if tower:
			lot.floors = rng.randi_range(10, 22)
			lot.style = MeshBuilder.STYLE_OFFICE
			lot.height = lot.floors * 3.6 + 1.5
			lot.color = Util.color(PALETTES.office[rng.randi() % PALETTES.office.size()])
		else:
			lot.floors = rng.randi_range(2, 4)
			lot.style = MeshBuilder.STYLE_COLONIAL_COMMERCIAL if rng.randf() < 0.65 else MeshBuilder.STYLE_COLONIAL
			lot.height = 4.6 + (lot.floors - 1) * 4.0 + 1.0
			if lot.floors <= 3 and rng.randf() < 0.45:
				lot.roof = "hip"
				lot.roof_color = Color(0.62, 0.3, 0.18)
	else:
		if blk.beachfront and (front & 1):
			lot.floors = rng.randi_range(10, 16)
		elif rng.randf() < 0.18:
			lot.floors = rng.randi_range(3, 5)
		else:
			lot.floors = rng.randi_range(5, 13)
		var commercial := rng.randf() < 0.72
		lot.style = MeshBuilder.STYLE_RES_COMMERCIAL if commercial else MeshBuilder.STYLE_RES_MODERN
		lot.height = (4.2 if commercial else 0.0) + lot.floors * 2.95 + 0.9
	var shop_list: Array = SHOPS.get(style, SHOPS.zona_sul)
	if lot.style in [MeshBuilder.STYLE_RES_COMMERCIAL, MeshBuilder.STYLE_COLONIAL_COMMERCIAL] and rng.randf() < 0.55:
		lot.shop = shop_list[rng.randi() % shop_list.size()]
		lot.shop_color = Color.from_hsv(rng.randf(), rng.randf_range(0.45, 0.8), rng.randf_range(0.45, 0.85))
	add_lot(lot)


func _add_special_lot(bi: int, sl: Dictionary, r: Rect2) -> void:
	var style := int(sl.get("style", MeshBuilder.STYLE_RES_MODERN))
	var floors := int(sl.get("floors", 3))
	var h := 0.0
	match style:
		MeshBuilder.STYLE_RES_MODERN, MeshBuilder.STYLE_RES_COMMERCIAL:
			h = (4.2 if style == MeshBuilder.STYLE_RES_COMMERCIAL else 0.0) + floors * 2.95 + 0.9
		MeshBuilder.STYLE_COLONIAL, MeshBuilder.STYLE_COLONIAL_COMMERCIAL:
			h = 4.6 + (floors - 1) * 4.0 + 1.0
		MeshBuilder.STYLE_INSTITUTIONAL:
			h = floors * 3.5 + 0.8
		_:
			h = floors * 2.75 + 0.3
	var blk := blocks[bi]
	var lot := {
		"rect": r, "front": int(sl.get("front", 1)), "district": blk.district, "block": bi,
		"ground_y": sidewalk_h, "seed": rng.randf() * 100.0, "roof": "flat",
		"roof_color": Color(0.6, 0.59, 0.56), "special_id": sl.id, "interior": sl.get("interior", ""),
		"door": sl.get("door", {}), "floors": floors, "style": style, "height": h,
		"color": Util.color(sl.get("color", "#DDDDDD")), "shop": sl.get("shop", ""),
		"shop_color": Util.color(sl.get("shop_color", "#FFFFFF")), "awning": bool(sl.get("awning", true)),
	}
	if sl.has("room"):
		lot.room = _rect_from(sl.room)
	if sl.has("annex"):
		lot.annex = _rect_from(sl.annex)
		lot.annex_door = sl.annex_door
	add_lot(lot)


## Registra um lote (índices espaciais e agrupamento por quadra).
func add_lot(lot: Dictionary) -> void:
	lots.append(lot)
	var idx := lots.size() - 1
	_register(_lot_buckets, lot.rect, idx)
	var bi := int(lot.get("block", -1))
	if not block_lots.has(bi):
		block_lots[bi] = []
	(block_lots[bi] as Array).append(idx)


## Lotes especiais com platô (favela): nivelam o terreno no nível do caminho junto à porta.
func _register_pads() -> void:
	for id: String in special_lots:
		var sl: Dictionary = special_lots[id]
		var pad: Variant = sl.get("pad")
		if not (pad is Dictionary):
			continue
		var r := _rect_from(sl.rect)
		var at := Util.vec2(pad.get("level_at", [r.get_center().x, r.get_center().y]))
		var level := terrain.height_no_carve(at.x, at.y) + float(pad.get("offset", 0.1))
		terrain.add_pad(r.grow(2.0), level, 3.0)
		sl["pad_level"] = level


# --- Entidades (POIs, NPCs, evidências) --------------------------------------------------------

func _collect_entities() -> void:
	for p: Dictionary in data.get("pois", []):
		var v := Util.vec2(p.get("pos", [0, 0]))
		var e := p.duplicate()
		e.position = Vector3(v.x, surface_height(v.x, v.y), v.y)
		pois.append(e)
	for n: Dictionary in data.get("npcs", []):
		var v := Util.vec2(n.get("pos", [0, 0]))
		var e := n.duplicate()
		e.position = Vector3(v.x, surface_height(v.x, v.y), v.y)
		e.yaw_rad = _resolve_yaw(n, v)
		npcs.append(e)
	for ev: Dictionary in data.get("evidence", []):
		var e := ev.duplicate()
		if ev.has("pos"):
			var v := Util.vec2(ev.pos)
			e.position = Vector3(v.x, surface_height(v.x, v.y), v.y)
		e.yaw_rad = deg_to_rad(float(ev.get("yaw", 0.0)))
		evidence.append(e)
	var sp: Dictionary = data.get("player_spawn", {})
	var v := Util.vec2(sp.get("pos", [0, 0]))
	player_spawn = Vector3(v.x, surface_height(v.x, v.y), v.y)
	player_spawn_yaw = _resolve_yaw(sp, v)


func _resolve_yaw(d: Dictionary, from: Vector2) -> float:
	if d.has("face"):
		var to := Util.vec2(d.face)
		var dir := to - from
		if dir.length() > 0.01:
			return yaw_from_dir(Vector3(dir.x, 0, dir.y))
	return deg_to_rad(float(d.get("yaw", 0.0)))


## Ângulo Y (rad) para que o −Z local aponte na direção dada.
static func yaw_from_dir(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


## Nome de cada bairro no mapa: no meio dele ou onde o arquivo diz ("label"), quando o meio cai longe das ruas.
func _build_map_labels() -> void:
	for d in districts:
		var pos := Vector2.ZERO
		if d.has("label"):
			pos = Util.vec2(d.label)
		elif d.get("favela", false) and favela != null:
			pos = favela.label_position()
		elif d.has("rect"):
			var r := _rect_from(d.rect)
			var clipped := r.intersection(bounds)
			pos = clipped.get_center()
		else:
			continue
		map_labels.append({"text": d.get("name", ""), "pos": pos, "kind": "district"})
	var best: Dictionary = {}
	for rd in roads:
		if rd.kind != "segment" or rd.name == "":
			continue
		var r: Rect2 = rd.rect
		var length := maxf(r.size.x, r.size.y)
		if not best.has(rd.name) or length > best[rd.name].len:
			best[rd.name] = {"len": length, "pos": r.get_center(), "axis": rd.axis}
	for n: String in best:
		map_labels.append({"text": n, "pos": best[n].pos, "kind": "street",
			"angle": 0.0 if best[n].axis == "x" else -PI * 0.5})
	if favela != null:
		for p: Dictionary in favela.paths:
			if p.get("name", "") != "" and not p.get("branch", false):
				var pts: PackedVector3Array = p.points
				var mid := pts[pts.size() / 2]
				map_labels.append({"text": p.name, "pos": Vector2(mid.x, mid.z), "kind": "path"})


# --- Consultas espaciais ------------------------------------------------------------------------

func road_at(x: float, z: float) -> Dictionary:
	var list: Variant = _road_buckets.get(_bucket_key(x, z))
	if list != null:
		for i: int in list:
			if (roads[i].rect as Rect2).has_point(Vector2(x, z)):
				return roads[i]
	return {}


## Passa carro por aqui? Vale para as ruas das quadras e para a avenida da orla.
func is_carriageway(x: float, z: float) -> bool:
	return not road_at(x, z).is_empty() or avenue.any(func(rd: Dictionary) -> bool: return (rd.rect as Rect2).has_point(Vector2(x, z)))


func block_at(x: float, z: float) -> Dictionary:
	var list: Variant = _block_buckets.get(_bucket_key(x, z))
	if list != null:
		for i: int in list:
			if (blocks[i].rect as Rect2).has_point(Vector2(x, z)):
				return blocks[i]
	return {}


func lot_at(x: float, z: float) -> Dictionary:
	var list: Variant = _lot_buckets.get(_bucket_key(x, z))
	if list != null:
		for i: int in list:
			if (lots[i].rect as Rect2).has_point(Vector2(x, z)):
				return lots[i]
	return {}


## Ponto dentro de uma construção (lote edificado, casa da favela ou lote especial)?
func is_inside_building(x: float, z: float, margin: float = 0.0) -> bool:
	var lot := lot_at(x, z)
	if not lot.is_empty():
		var r: Rect2 = lot.rect
		if r.grow(-margin).has_point(Vector2(x, z)) and lot.get("interior", "") == "":
			var si := int(lot.get("shop_index", -1))
			if si < 0 or not (shops[si].room as Rect2).has_point(Vector2(x, z)):
				return true
	if favela != null and favela.house_at(x, z, margin) >= 0:
		return true
	return false


## Altura da superfície caminhável (rua, calçada, caminho da favela ou terreno).
func surface_height(x: float, z: float) -> float:
	var blk := block_at(x, z)
	if not blk.is_empty() and blk.city:
		return sidewalk_h
	if not road_at(x, z).is_empty():
		return 0.0
	var az: Array = coast.get("avenue_z", [196, 220])
	var mz: Array = coast.get("median_z", [205, 211])
	var cz: Array = coast.get("calcadao_z", [220, 230])
	var xr: Array = coast.get("x_range", [-600, 600])
	if x >= float(xr[0]) and x <= float(xr[1]):
		if z >= float(mz[0]) and z <= float(mz[1]):
			return 0.0 if is_carriageway(x, z) else sidewalk_h
		if z >= float(az[0]) and z <= float(az[1]):
			return 0.0
		if z > float(az[1]) and z <= float(cz[1]):
			return sidewalk_h
	if favela != null:
		var ph := favela.path_height_at(x, z)
		if ph > -INF:
			return ph
	for id: String in special_lots:
		var sl: Dictionary = special_lots[id]
		if sl.has("pad_level") and _rect_from(sl.rect).has_point(Vector2(x, z)):
			return float(sl.pad_level)
	return terrain.ground_height(x, z) if favela != null and favela.bbox.has_point(Vector2(x, z)) else terrain.height(x, z)


func district_at(x: float, z: float) -> Dictionary:
	for d in districts:
		if d.get("favela", false):
			if favela != null and favela.in_district(x, z):
				return d
		elif d.has("rect") and _rect_from(d.rect).has_point(Vector2(x, z)):
			return d
	return {}


func cell_key(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))


func _rect_from(a: Array) -> Rect2:
	return Rect2(float(a[0]), float(a[1]), float(a[2]) - float(a[0]), float(a[3]) - float(a[1]))


func rect_from(a: Array) -> Rect2:
	return _rect_from(a)


func _bucket_key(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / 32.0), floori(z / 32.0))


func _register(store: Dictionary, r: Rect2, idx: int) -> void:
	var a := _bucket_key(r.position.x, r.position.y)
	var b := _bucket_key(r.end.x, r.end.y)
	for bx in range(a.x, b.x + 1):
		for bz in range(a.y, b.y + 1):
			var k := Vector2i(bx, bz)
			if not store.has(k):
				store[k] = PackedInt32Array()
			var arr: PackedInt32Array = store[k]
			arr.append(idx)
			store[k] = arr
