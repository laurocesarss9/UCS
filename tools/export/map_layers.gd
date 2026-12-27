class_name MapLayers
extends RefCounted
## O mapa em camadas de desenho (GeoJSON), para abrir no QGIS. Metros do jogo num plano: x para o leste e y para o norte
## (o contrário do nosso z), em volta do ponto (0, 0) de EPSG:3857, onde um metro na tela é um metro no chão. A cidade é
## inventada: esse ponto fica no mar, e não quer dizer lugar nenhum.

const CRS := {"type": "name", "properties": {"name": "urn:ogc:def:crs:EPSG::3857"}}


static func all(layout: CityLayout) -> Dictionary:
	return {
		"bairros": _areas(layout.districts, ["id", "name", "subtitle"]),
		"ruas": _areas(layout.roads, ["name", "width", "axis", "kind", "district"]) + layout.ways.map(func(w: RoadWay) -> Dictionary:
			return _feature("LineString", _line(w.pts), {"id": w.id, "name": w.name, "width": w.width, "kind": "way"})),
		"faixas": layout.streets.lanes.map(func(l: RoadNetwork.Lane) -> Dictionary:
			return _feature("LineString", _line(l.pts), {"id": l.id, "conversao": l.junction != null, "aberta": l.open, "velocidade": l.speed})),
		"quadras": _areas(layout.blocks, ["name", "district", "style", "special", "special_id"]),
		"lotes": _areas(layout.lots, ["special_id", "district", "style", "floors", "height", "shop", "color"]),
		"casas": layout.favela.houses.map(_house),
		"trilhas": layout.favela.paths.map(func(p: Dictionary) -> Dictionary:
			return _feature("LineString", _line(p.points), _some(p, ["name", "width", "stairs"]))),
		"lugares": _points(layout.pois, ["id", "name", "icon"], "position"),
		"arvores": _points(layout.trees, ["type", "scale"]),
		"postes": _points(layout.lamps, ["type"]),
		"objetos": _points(layout.props, ["type", "name"]) + _points(layout.pieces, ["type", "id", "color"]),
		"carros_parados": _points(layout.cars, ["kind"]),
		"faixas_de_pedestres": _areas(layout.crossings, []),
		"linhas_de_onibus": layout.bus.lines.map(func(b: BusNetwork.Line) -> Dictionary:
			var pts := PackedVector3Array()
			for k in ceili(b.length / 5.0) + 1:
				pts.append(b.place(minf(k * 5.0, b.length)))
			return _feature("LineString", _line(pts), {"id": b.id, "name": b.name})),
		"pontos_de_onibus": layout.bus.stops.map(func(s: BusNetwork.Stop) -> Dictionary:
			return _feature("Point", _at(s.pos), {"linhas": ", ".join(s.lines.map(func(b: BusNetwork.Line) -> String: return b.id))})),
	}


static func document(name: String, features: Array) -> Dictionary:
	return {"type": "FeatureCollection", "name": name, "crs": CRS, "features": features}


static func _feature(kind: String, coordinates: Array, properties: Dictionary) -> Dictionary:
	return {"type": "Feature", "properties": properties, "geometry": {"type": kind, "coordinates": coordinates}}


## Retângulos: "rect", ou "rects" quando são vários.
static func _areas(list: Array, keep: Array) -> Array:
	var out: Array = []
	for it: Dictionary in list:
		var rects: Array = it.rects if it.has("rects") else [it.rect] if it.has("rect") else []
		for r: Variant in rects:
			var box: Rect2 = r if r is Rect2 else Rect2(r[0], r[1], float(r[2]) - r[0], float(r[3]) - r[1])
			out.append(_feature("Polygon", [_ring([box.position, Vector2(box.position.x, box.end.y), box.end, Vector2(box.end.x, box.position.y)])],
				_some(it, keep)))
	return out


static func _house(h: Dictionary) -> Dictionary:
	var half: Vector2 = h.size * 0.5
	var turn := Basis(Vector3.UP, float(h.angle))
	var corners: Array = []
	for c: Vector2 in [Vector2(-half.x, -half.y), Vector2(-half.x, half.y), half, Vector2(half.x, -half.y)]:
		var p := turn * Vector3(c.x, 0.0, c.y)
		corners.append(Vector2(h.center.x + p.x, h.center.y + p.z))
	return _feature("Polygon", [_ring(corners)], _some(h, ["special_id", "floors", "style", "color", "ground_y", "shop"]))


static func _points(list: Array, keep: Array, where: String = "pos") -> Array:
	return list.map(func(it: Dictionary) -> Dictionary:
		var p := _some(it, keep)
		if it.has("yaw"):
			p["giro"] = snappedf(rad_to_deg(float(it.yaw)), 0.1)
		p["altura"] = snappedf((it[where] as Vector3).y, 0.01)
		return _feature("Point", _at(it[where]), p))


static func _some(it: Dictionary, keep: Array) -> Dictionary:
	var out := {}
	for k: String in keep:
		var v: Variant = it.get(k)
		if v == null or v is String and v == "":
			continue
		out[k] = "#" + (v as Color).to_html(false) if v is Color else snappedf(v, 0.01) if v is float else v
	return out


static func _at(p: Vector3) -> Array:
	return [snappedf(p.x, 0.01), snappedf(-p.z, 0.01)]


static func _line(pts: Variant) -> Array:
	var out: Array = []
	for p: Vector3 in pts:
		out.append(_at(p))
	return out


## Contorno fechado, no sentido contrário ao do relógio visto do alto, como o GeoJSON pede para o lado de fora.
static func _ring(corners: Array) -> Array:
	var out := corners.map(func(c: Vector2) -> Array: return _at(Vector3(c.x, 0.0, c.y)))
	out.append(out[0])
	return out
