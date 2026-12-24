class_name CityLayout
extends RefCounted
## Converte o JSON do mapa (data/world/*.json) em um layout determinístico:
## relevo, ruas, quadras, lotes, comunidade, mobiliário urbano, POIs e dados do mapa.
## Não cria nós: os builders (src/world/builders) transformam o layout em cena 3D.
##
## O mapa é feito de regiões (Region), um arquivo cada: a primeira é a que o World carrega e as outras estão na lista
## "regions" dela. Cada uma tem a própria semente e é sorteada à parte, na ordem: uma região nova não muda nada das
## que já existem (tools/layout_dump.tscn confere).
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

const NO_FOOTING := 1.5                          # água mais funda que isto não dá pé (m)
const OUT_OF_WATER := 1.4                        # quem sobe pela escada do cais aparece a esta distância da borda (m)

## Um pedaço do mapa, com arquivo e semente próprios.
class Region:
	var index := 0
	var id := ""
	var data: Dictionary = {}
	var seed_value := 0
	var bounds := Rect2()
	var area: Array[Rect2] = []                  # por onde ela vale: o que cai aqui é dela, e não das de antes
	var blocks := Vector2i.ZERO                  # [primeira quadra dela, a depois da última]
	var lots := Vector2i.ZERO                    # e os lotes


var regions: Array[Region] = []
var data: Dictionary = {}                        # o arquivo da primeira região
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
var ways: Array[RoadWay] = []                    # vias por trajeto (túnel, elevado)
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
## Pilares dos elevados (WayLayout): {pos, yaw, top (altura da face de baixo do tabuleiro), way, s}.
var pillars: Array[Dictionary] = []
## Rede de pedestres (calçadas, faixas, calçadão, caminhos da comunidade e entradas).
var ped: PedGraph
## Malha das ruas para quem dirige (faixas, mão, cruzamentos).
var streets: RoadNetwork
## Linhas de ônibus: caminho de cada uma e os pontos em que param.
var bus: BusNetwork
## Moradores com casa, trabalho e agenda (rotina da cidade).
var citizens: Citizens
var ambient_spots: Array[Dictionary] = []
## Postos de quem trabalha na rua: {pos, yaw, pose, trade, shifts, covered, beat, load, tool, district} (PlanLayout, Citizens).
var work_posts: Array[Dictionary] = []
var pois: Array[Dictionary] = []
var npcs: Array[Dictionary] = []
var evidence: Array[Dictionary] = []
var districts: Array[Dictionary] = []
var special_lots: Dictionary = {}
## Pontos nomeados criados pelos builders (ex.: "loja_conecta:dvr" → Transform3D, ":room" → AABB).
var anchors: Dictionary = {}
var block_lots: Dictionary = {}  # índice da quadra -> Array[int] de lotes
var yards: Array[YardLayout] = []  # quadras com plano em JSON ("patio", "plano")
var pieces: Array[Dictionary] = []  # peças dos planos: {type, pos, yaw, ...} (PieceBuilder)
var coast: Dictionary = {}
## As duas pistas da avenida da orla, no formato das ruas e com `oneway` (o sentido em x). Ficam fora de
## `roads`, que é a malha das quadras.
var avenue: Array[Dictionary] = []
var player_spawn := Vector3.ZERO
var player_spawn_yaw := 0.0

# Índices em planta: Vector2i → PackedInt32Array
var road_buckets: Dictionary = {}
var block_buckets: Dictionary = {}
var lot_buckets: Dictionary = {}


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
	_add_region(d)
	for path: String in d.get("regions", []):
		_add_region(Util.load_json(path))
	sidewalk_h = float(d.get("sidewalk_height", 0.16))
	hill_limit = float(d.get("city_hill_limit", 3.0))
	water_level = float(d.get("water_level", -1.0))
	coast = d.get("coast", {})
	if not coast.is_empty():
		var xr: Array = coast.x_range
		for lane: Array in [[coast.avenue_z[0], coast.median_z[0], -1.0], [coast.median_z[1], coast.avenue_z[1], 1.0]]:
			avenue.append({"kind": "segment", "axis": "x", "name": coast.avenue_name, "avenue": true, "oneway": lane[2],
				"rect": Rect2(float(xr[0]), float(lane[0]), float(xr[1]) - float(xr[0]), float(lane[1]) - float(lane[0]))})
	for i in range(regions.size() - 1, -1, -1):              # o bairro da região nova vale por cima dos antigos
		districts.append_array(regions[i].data.get("districts", []))
	terrain.setup(seed_value, d)
	for reg in regions:
		if reg.data.has("bay"):
			terrain.add_bay(reg.data.bay)
		terrain.add_hills(reg.data.get("hills", []))
		for sl: Dictionary in reg.data.get("special_lots", []):
			special_lots[sl.id] = sl
	for reg in regions:
		reg.blocks.x = blocks.size()
		for g: Dictionary in reg.data.get("grids", []):
			StreetGrid.add(self, g, reg)
		reg.blocks.y = blocks.size()
		for w: Dictionary in reg.data.get("ways", []):
			ways.append(RoadWay.from_data(w))
			ways[ways.size() - 1].road.region = reg.index
	_register_city_flats()
	LotLayout.populate(self)
	_register_pads()
	favela = FavelaLayout.new()
	favela.build(self, d.get("favela", {}))
	_open_median()
	streets = RoadNetwork.build(self)
	StreetFurniture.populate(self)
	WayLayout.populate(self)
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


func _add_region(d: Dictionary) -> void:
	var reg := Region.new()
	reg.index = regions.size()
	reg.id = String(d.get("id", "mapa"))
	reg.data = d
	reg.seed_value = int(d.get("seed", 1))
	reg.bounds = rect_from(d.get("bounds", [-500, -500, 500, 500]))
	for a: Array in d.get("area", []):
		reg.area.append(rect_from(a))
	bounds = bounds.merge(reg.bounds) if reg.index > 0 else reg.bounds
	regions.append(reg)


## A região de um ponto do mapa: a mais nova que o tem na área dela.
func region_at(x: float, z: float) -> Region:
	for i in range(regions.size() - 1, 0, -1):
		if regions[i].area.any(func(r: Rect2) -> bool: return r.has_point(Vector2(x, z))):
			return regions[i]
	return regions[0]


## Tudo o que os arquivos das regiões têm na lista `key`.
func entries(key: String) -> Array:
	var out := []
	for reg in regions:
		out.append_array(reg.data.get(key, []))
	return out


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
	for p: Dictionary in entries("cuts"):
		terrain.add_cut(rect_from(p.rect), float(p.level), float(p.get("blend", 2.0)), p.face, p.get("mouth", []))


## Registra um lote (índices espaciais e agrupamento por quadra).
func add_lot(lot: Dictionary) -> void:
	lots.append(lot)
	var idx := lots.size() - 1
	register(lot_buckets, lot.rect, idx)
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
		var r := rect_from(sl.rect)
		var at := Util.vec2(pad.get("level_at", [r.get_center().x, r.get_center().y]))
		var level := terrain.height_no_carve(at.x, at.y) + float(pad.get("offset", 0.1))
		terrain.add_pad(r.grow(2.0), level, 3.0)
		sl["pad_level"] = level


# --- Entidades (POIs, NPCs, evidências) --------------------------------------------------------

func _collect_entities() -> void:
	for p: Dictionary in entries("pois"):
		var v := Util.vec2(p.get("pos", [0, 0]))
		var e := p.duplicate()
		e.position = Vector3(v.x, surface_height(v.x, v.y), v.y)
		pois.append(e)
	for n: Dictionary in entries("npcs"):
		var v := Util.vec2(n.get("pos", [0, 0]))
		var e := n.duplicate()
		e.position = Vector3(v.x, surface_height(v.x, v.y), v.y)
		e.yaw_rad = _resolve_yaw(n, v)
		npcs.append(e)
	for ev: Dictionary in entries("evidence"):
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
	for reg in regions:
		for d: Dictionary in reg.data.get("districts", []):
			var pos := Vector2.ZERO
			if d.has("label"):
				pos = Util.vec2(d.label)
			elif d.get("favela", false) and favela != null:
				pos = favela.label_position()
			elif d.has("rect"):
				pos = rect_from(d.rect).intersection(reg.bounds).get_center()
			else:
				continue
			map_labels.append({"text": d.get("name", ""), "pos": pos, "kind": "district"})
	var best: Dictionary = {}
	for rd in roads:
		if rd.kind != "segment" or rd.name == "":
			continue
		var r: Rect2 = rd.rect
		var length := maxf(r.size.x, r.size.y)
		if not best.has(rd.name) or length > best[rd.name].len and rd.region == best[rd.name].region:
			best[rd.name] = {"len": length, "pos": r.get_center(), "axis": rd.axis, "region": rd.region}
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
	var list: Variant = road_buckets.get(_bucket_key(x, z))
	if list != null:
		for i: int in list:
			if (roads[i].rect as Rect2).has_point(Vector2(x, z)):
				return roads[i]
	return {}


## Passa carro por aqui? Vale para as ruas das quadras e para a avenida da orla.
func is_carriageway(x: float, z: float) -> bool:
	return not road_at(x, z).is_empty() or avenue.any(func(rd: Dictionary) -> bool: return (rd.rect as Rect2).has_point(Vector2(x, z)))


func block_at(x: float, z: float) -> Dictionary:
	var list: Variant = block_buckets.get(_bucket_key(x, z))
	if list != null:
		for i: int in list:
			if (blocks[i].rect as Rect2).has_point(Vector2(x, z)):
				return blocks[i]
	return {}


func lot_at(x: float, z: float) -> Dictionary:
	var list: Variant = lot_buckets.get(_bucket_key(x, z))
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


## A via por trajeto em que está quem está em `p` (nula se ele está embaixo dela, no morro ou longe).
func way_at(p: Vector3) -> RoadWay:
	for w in ways:
		if w.holds(p):
			return w
	return null


## O piso de quem está em `p`: o da via por trajeto, se ele está em cima de uma; senão, o da cidade.
func floor_at(p: Vector3) -> float:
	var w := way_at(p)
	return w.height_at(p.x, p.z) if w != null else surface_height(p.x, p.z)


## Está `margin` metros abaixo da linha d'água, onde não dá pé?
func is_under(p: Vector3, margin: float) -> bool:
	return p.y < water_level - margin and terrain.height(p.x, p.z) < water_level - NO_FOOTING


## Por onde se sai da água: o alto da escada de marinheiro mais próxima, de costas para o mar (origem infinita: não há
## nenhuma a até `reach` metros).
func way_out_of_water(p: Vector3, reach: float) -> Transform3D:
	var best := Transform3D(Basis.IDENTITY, Vector3.INF)
	for piece in pieces:
		if String(piece.type) != "ladder":
			continue
		var at: Vector3 = piece.pos
		var d := Vector2(at.x - p.x, at.z - p.z).length()
		if d < reach:
			reach = d
			var land := Basis(Vector3.UP, float(piece.yaw) + PI)          # a peça tem a frente (−Z) para a água
			best = Transform3D(land, at - land.z * OUT_OF_WATER)
	return best


## Por onde uma via por trajeto passa rente ao chão dentro deste retângulo: ali a quadra não tem piso nem calçada.
func openings(r: Rect2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for w in ways:
		for f in w.flats:
			if f.intersects(r):
				out.append(f.intersection(r))
	return out


## Quanto `p` está dentro de um túnel: 0 a céu aberto, quase nada logo depois da boca, 1 onde a luz do dia já não chega.
func cover_at(p: Vector3) -> float:
	for w in ways:
		var c := w.cover_at(p)
		if c > 0.0:
			return c
	return 0.0


## A quadra com planta própria em que está `p`, por dentro da calçada dela (null se não houver).
func yard_at(p: Vector3) -> YardLayout:
	for y in yards:
		if y.area.has_point(Vector2(p.x, p.z)):
			return y
	return null


func yard(id: String) -> YardLayout:
	for y in yards:
		if y.id == id:
			return y
	return null


## Passa carro onde está `p`, no andar dele?
func is_road(p: Vector3) -> bool:
	return way_at(p) != null or is_carriageway(p.x, p.z)


## O ponto do mapa (x, z) no chão da cidade.
func on_ground(p: Vector2) -> Vector3:
	return Vector3(p.x, surface_height(p.x, p.y), p.y)


## Altura da superfície caminhável (rua, calçada, caminho da favela ou terreno), no nível da cidade: o que passa por cima
## (elevado) ou por dentro do morro (túnel) é com floor_at.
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
		if sl.has("pad_level") and rect_from(sl.rect).has_point(Vector2(x, z)):
			return float(sl.pad_level)
	return terrain.ground_height(x, z) if favela != null and favela.bbox.has_point(Vector2(x, z)) else terrain.height(x, z)


func district_at(x: float, z: float) -> Dictionary:
	for d in districts:
		if d.get("favela", false):
			if favela != null and favela.in_district(x, z):
				return d
		elif (d.get("rects", [d.rect] if d.has("rect") else []) as Array).any(func(r: Array) -> bool: return rect_from(r).has_point(Vector2(x, z))):
			return d
	return {}


func cell_key(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))


func rect_from(a: Array) -> Rect2:
	return Rect2(float(a[0]), float(a[1]), float(a[2]) - float(a[0]), float(a[3]) - float(a[1]))



func _bucket_key(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / 32.0), floori(z / 32.0))


func register(store: Dictionary, r: Rect2, idx: int) -> void:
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
