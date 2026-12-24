class_name Crosswalks
extends RefCounted
## As faixas de pedestres, para quem atravessa e para quem dirige: de que cruzamento é cada uma, a que sinal
## obedece, que faixas de rolamento corta e quem está esperando na calçada.

const Lane := RoadNetwork.Lane
const GRID := 16.0
const PATIENCE := 0.6                   # quem não repete o pedido há este tempo desistiu (s)


class Walk:
	var id := 0
	var rect := Rect2()
	var along_z := true                  # atravessa-se em z (a rua corre em x)
	var length := 9.0                    # metros de pista
	var junction: RoadNetwork.Junction = null
	var group := 1                       # grupo do sinal dos carros que passam por cima
	var lanes: Array[Lane] = []          # faixas e conversões que a cortam
	var spans := PackedVector2Array()    # e onde: (entra, sai), em metros de cada uma
	var asking: Dictionary = {}          # id de quem espera na calçada → instante do último pedido

	func waiting(now: float) -> bool:
		for k: int in asking:
			if now - float(asking[k]) < PATIENCE:
				return true
		return false


var walks: Array[Walk] = []

var _grid: Dictionary = {}              # Vector2i → Array[Walk]


static func build(layout: CityLayout) -> Crosswalks:
	var out := Crosswalks.new()
	for c: Dictionary in layout.crossings:
		var w := Walk.new()
		w.id = out.walks.size()
		w.rect = c.rect
		w.along_z = String(c.stripes_along) == "z"
		w.length = w.rect.size.y if w.along_z else w.rect.size.x
		out.walks.append(w)
		for x in range(floori((w.rect.position.x - 2.0) / GRID), floori((w.rect.end.x + 2.0) / GRID) + 1):
			for z in range(floori((w.rect.position.y - 2.0) / GRID), floori((w.rect.end.y + 2.0) / GRID) + 1):
				var k := Vector2i(x, z)
				if not out._grid.has(k):
					out._grid[k] = []
				(out._grid[k] as Array).append(w)
	for l in layout.streets.lanes:
		for v in l.walks:
			var w := out.walks[int(v.z)]
			w.lanes.append(l)
			w.spans.append(Vector2(v.x, v.y))
	for w in out.walks:
		for j in layout.streets.junctions:
			if j.rect.grow(5.5).intersects(w.rect):
				w.junction = j
				w.group = _group_over(w)
				break
	return out


## A fase do sinal de quem passa por cima de `w`: a de quem chega ao cruzamento por esta rua ou, se dali só se sai, a
## de quem entra nela.
static func _group_over(w: Walk) -> int:
	for l in w.junction.into:
		if (absf(l.end_dir.x) > 0.5) == w.along_z:
			return l.group
	return w.lanes[0].group if not w.lanes.is_empty() else 1


## A faixa por onde passa quem pisa na pista em `p`, ou null.
func at(p: Vector3, margin: float = 1.0) -> Walk:
	for w: Walk in _grid.get(Vector2i(floori(p.x / GRID), floori(p.z / GRID)), []):
		if w.rect.grow(margin).has_point(Vector2(p.x, p.z)):
			return w
	return null
