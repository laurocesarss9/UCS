class_name DetailIndex
extends RefCounted
## Partição do conteúdo de detalhe do mapa por célula de 128 m (a mesma grade do CellBatcher).
## Cada item cai na célula do seu ponto de ancoragem e é montado inteiro com ela, mesmo que a
## geometria passe um pouco da borda. A camada base (relevo, ruas, prédios, casas, orla, marcos e
## toda a colisão do cenário fixo) fica fora daqui e é montada uma vez, no carregamento.
##
## Em cada célula: índices em layout.lamps, trees, props, cars (sem os veículos de missão), signs e
## shops (mobília das lojas com interior); e em layout.favela.houses, poles e wires.

const KINDS := ["lamps", "trees", "props", "cars", "signs", "shops", "houses", "poles", "wires"]

## Vector2i → {tipo: Array[int]}
var cells: Dictionary = {}


static func build(layout: CityLayout) -> DetailIndex:
	var idx := DetailIndex.new()
	for i in layout.lamps.size():
		idx._put("lamps", layout.lamps[i].pos, i)
	for i in layout.trees.size():
		idx._put("trees", layout.trees[i].pos, i)
	for i in layout.props.size():
		idx._put("props", layout.props[i].pos, i)
	for i in layout.cars.size():
		var car: Dictionary = layout.cars[i]
		if String(car.get("id", "")) == "":
			idx._put("cars", car.pos, i)
	for i in layout.signs.size():
		idx._put("signs", layout.signs[i].pos, i)
	for i in layout.shops.size():
		var rc: Vector2 = (layout.shops[i].room as Rect2).get_center()
		idx._put("shops", Vector3(rc.x, 0.0, rc.y), i)
	var fav := layout.favela
	if fav != null and fav.hill != null:
		for i in fav.houses.size():
			var c: Vector2 = fav.houses[i].center
			idx._put("houses", Vector3(c.x, 0.0, c.y), i)
		for i in fav.poles.size():
			idx._put("poles", fav.poles[i], i)
		for i in fav.wires.size():
			var w: Dictionary = fav.wires[i]
			idx._put("wires", ((w.a as Vector3) + (w.b as Vector3)) * 0.5, i)
	return idx


func _put(kind: String, pos: Vector3, i: int) -> void:
	var k := CellBatcher.cell_of(pos)
	if not cells.has(k):
		cells[k] = {}
	var c: Dictionary = cells[k]
	if not c.has(kind):
		c[kind] = []
	(c[kind] as Array).append(i)


func has_cell(k: Vector2i) -> bool:
	return cells.has(k)


func items(k: Vector2i) -> Dictionary:
	return cells.get(k, {})


func cell_count() -> int:
	return cells.size()


## Total de itens por tipo (para testes e estatísticas).
func totals() -> Dictionary:
	var out := {}
	for kind: String in KINDS:
		out[kind] = 0
	for k: Vector2i in cells:
		var c: Dictionary = cells[k]
		for kind: String in c:
			out[kind] += (c[kind] as Array).size()
	return out
