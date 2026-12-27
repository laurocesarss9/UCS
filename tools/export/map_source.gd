class_name MapSource
extends RefCounted
## A cidade repartida para as outras engines: o que é igual a um recurso da biblioteca vira posição (a engine repete um
## modelo só), e o resto (rua, prédio, casa, túnel, fio, peça de medida própria) vira malha por célula de 128 m, a mesma
## divisão que o jogo usa para carregar. De cada célula saem até dois modelos: `base_…`, o que se vê de longe e fica sempre
## carregado, e `detalhe_…`, o que só existe em volta do jogador.

const CATEGORY := "mapa"
const PALETTE_SIDE := 64                # 4.096 pares de cor e acabamento
## Listas do layout com peça da biblioteca, e o `de` da receita de cada uma.
const PLACED := {"lamps": "poste", "trees": "arvore", "props": "objeto", "pieces": "peca"}
## O que não muda a forma da peça: vai junto da posição, ou não importa para outra engine.
const TEXTS := ["name", "name_x", "name_z", "label", "title", "text", "number", "id"]
const IGNORED := ["type", "pos", "yaw", "scale", "seed", "sit", "head", "head2", "raised", "group", "junction", "stop", "lines", "line", "level", "lift"]
## Diferença de medida que ninguém nota (m): os braços de semáforo de 3,8 e 3,9 são o mesmo.
const CLOSE := {"arm": 0.11}
const ROCK := Color("#8E8C86")          # a `rocha` de tools/pipeline/perfis.json, com que as engines pintam o relevo

var layout: CityLayout
var placed: Dictionary = {}             # recurso → [{pos, giro, escala, cor, id, escondido, textos}]
var different: Dictionary = {}          # tipo → quantos têm medida ou cor própria, e por isso vão na malha
var _books: Dictionary = {}             # "de tipo" → fichas
var _kept: Dictionary = {}              # lista → {índice: verdadeiro}, o que virou posição


func _init(map: CityLayout, cards: Array[Dictionary]) -> void:
	layout = map
	for card in cards:
		if PLACED.values().has(card.receita.de):
			(_books.get_or_add("%s %s" % [card.receita.de, card.receita.type], []) as Array).append(card)
	for list: String in PLACED:
		_kept[list] = {}
		var items: Array = layout.get(list)
		for i in items.size():
			var it: Dictionary = items[i]
			if it.type == "tunnel":     # as luzes do túnel nascem com a parede dele, na camada base
				continue
			var id := _card_of(PLACED[list], it)
			if id == "":
				different[it.type] = int(different.get(it.type, 0)) + 1
				continue
			_kept[list][i] = true
			var more := _some(it, TEXTS)
			if more.has("id"):
				more.id = _full_name(it)
			_put(id, it.pos, it.yaw, float(it.get("scale", 1.0)), more)
	for car: Dictionary in layout.cars:
		var more := _some(car, ["id"]).merged({"cor": "#" + (car.color as Color).to_html(false)})
		if car.get("hidden", false):
			more["escondido"] = true    # carro da história: fica guardado até a missão pedir
		_put(car.kind, car.pos, car.yaw, 1.0, more)


func _put(id: String, pos: Vector3, yaw: float, size: float, more: Dictionary) -> void:
	var at := {"pos": [snappedf(pos.x, 0.001), snappedf(pos.y, 0.001), snappedf(pos.z, 0.001)], "giro": snappedf(wrapf(rad_to_deg(yaw), -180.0, 180.0), 0.01)}
	if absf(size - 1.0) > 0.001:
		at["escala"] = snappedf(size, 0.001)
	(placed.get_or_add(id, []) as Array).append(at.merged(more))


## O nome por que a missão chama a peça, "<lugar>:<peça>" (layout.anchors): só "portaria" serviria para o hospital e para o
## ferro-velho.
func _full_name(it: Dictionary) -> String:
	for key: String in layout.anchors:
		if key.ends_with(":%s" % it.id) and layout.anchors[key] is Transform3D and (layout.anchors[key] as Transform3D).origin.is_equal_approx(it.pos):
			return key
	return it.id


static func _some(it: Dictionary, keep: Array) -> Dictionary:
	var out := {}
	for k: String in keep:
		if it.has(k) and str(it[k]) != "":
			out[k] = it[k]
	return out


## A ficha que faz exatamente esta peça, ou nada: basta uma medida ou uma cor diferente para não servir.
func _card_of(from: String, it: Dictionary) -> String:
	if int(it.get("level", 0)) != 0:
		return ""
	for card: Dictionary in _books.get("%s %s" % [from, it.type], []):
		var recipe: Dictionary = card.receita
		var same := true
		for k: String in it:
			if not (k in TEXTS or k in IGNORED) and not (recipe.has(k) and _equal(recipe[k], it[k], CLOSE.get(k, 0.005))):
				same = false
		for k: String in recipe:
			if not (k in TEXTS or k in IGNORED or k == "de" or it.has(k)):
				same = false
		if same:
			return card.id
	return ""


static func _equal(a: Variant, b: Variant, slack: float) -> bool:
	if a is String and (b is Color or b is String and (b as String).begins_with("#")):
		return Util.color(a).to_html(false) == Util.color(b).to_html(false)
	if a is Array:
		return Util.vec2(a).is_equal_approx(Util.vec2(b))
	if a is float or a is int:
		return absf(float(a) - float(b)) < slack
	return a == b


# ------------------------------------------------------------------ malhas por célula

## Tudo o que não virou posição, uma célula por vez: chama `done` com cada modelo pronto, para não guardar a cidade inteira.
func each_cell(palette: ResourcePalette, wanted: Dictionary, done: Callable) -> void:
	var whole := CellBatcher.new()
	var loose := Node3D.new()
	CityBuilder.build(layout, whole)
	WayBuilder.build(layout, whole)
	FavelaBuilder.build(layout, whole)
	CoastBuilder.build(layout, whole)
	LandmarkBuilder.build(layout, whole, loose)
	YardBuilder.build(layout, whole)
	var everything := layout.pieces
	layout.pieces = _left(everything)   # a peça que virou posição já traz a silhueta dela
	PlanBuilder.build(layout, whole)
	layout.pieces = everything
	_close_over_mouths(whole)
	loose.free()                        # morros do horizonte: cada engine faz os seus (ver ASSET_PIPELINE.md)
	layout.signs.append_array(whole.signs)
	var near := DetailIndex.build(layout)
	var keys: Dictionary = {}
	for k: Vector2i in whole._cells:
		keys[k] = true
	for k: Vector2i in near.cells:
		keys[k] = true
	var order := keys.keys()
	order.sort()
	for k: Vector2i in order:
		for layer: String in ["base", "detalhe"]:
			var id := "%s_%s_%s" % [layer, _signed(k.x), _signed(k.y)]
			if not wanted.is_empty() and not wanted.has(id):
				continue
			var model := ResourceModel.new(id, CATEGORY)
			var got := _base_of(whole, k) if layer == "base" else _detail_of(near.items(k))
			got.shapes = _one_shape(got.shapes)
			ScenerySource.add_built(model, palette, 0, got, Transform3D(Basis.IDENTITY, -centre(k)))
			if not model.pieces.is_empty():
				var c := centre(k)
				model.extra["centro"] = [c.x, c.y, c.z]
				model.extra["longe"] = not TerrainBuilder.EXTENT.has_point(Vector2(c.x, c.z))
				done.call(model)


func _left(pieces: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in pieces.size():
		if not _kept.pieces.has(i):
			out.append(pieces[i])
	return out


static func centre(k: Vector2i) -> Vector3:
	return Vector3(k.x + 0.5, 0.0, k.y + 0.5) * CellBatcher.CELL


## Número que serve em nome de arquivo e de malha em qualquer engine: −3 vira m3.
static func _signed(n: int) -> String:
	return ("m%d" % -n) if n < 0 else str(n)


static func _base_of(whole: CellBatcher, k: Vector2i) -> Dictionary:
	var b := CellBatcher.new()
	b.single = true
	for part: Array in [[b._cells, whole._cells], [b._shapes, whole._shapes], [b._faces, whole._faces]]:
		if part[1].has(k):
			part[0][Vector2i.ZERO] = part[1][k]
	return b.extract()


## O paredão por cima da boca de cada túnel e o passo de morro atrás dele: no relevo das engines esses quadrados ficam
## abertos (ReliefSource.mouths), e é aqui que eles se fecham, acima da boca.
func _close_over_mouths(b: CellBatcher) -> void:
	var t := layout.terrain
	for c in t.cuts():
		if (c.mouth as Array).is_empty():
			continue
		var inside := float(c.z) + int(c.face) * ReliefSource.STEP
		var x := float(c.mouth[0])
		while x < float(c.mouth[1]) - 0.01:
			var row: Array[Vector3] = []        # de cada lado da coluna: em cima da boca, na beira do morro, um passo adentro
			for at: float in [x, x + ReliefSource.STEP]:
				var edge := maxf(float(c.mouth[2]), t.height_no_carve(at, c.z, c.pad))
				row.append_array([Vector3(at, c.mouth[2], c.z), Vector3(at, edge, c.z), Vector3(at, t.height(at, inside), inside)])
			for k in 2:
				var out := (row[k + 3] - row[k]).cross(row[k + 1] - row[k]).normalized()
				if out.dot(Vector3(0.0, 1.0, -int(c.face))) < 0.0:
					out = -out
				b.mb("prop", row[k]).add_quad(row[k], row[k + 3], row[k + 4], row[k + 1], out, ROCK, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
				b.quad_faces(row[k], row[k + 3], row[k + 4], row[k + 1])
			x += ReliefSource.STEP


## Centenas de formas soltas viram uma malha de colisão por célula: cenário que não se mexe custa menos assim.
static func _one_shape(shapes: Array) -> Array:
	var all := PackedVector3Array()
	for d: Array in shapes:
		all.append_array(ResourceModel.triangles_of(d))
	return [] if all.is_empty() else [["malha", all, Transform3D.IDENTITY]]


func _detail_of(items: Dictionary) -> Dictionary:
	var left := {}
	for kind: String in items:
		left[kind] = (items[kind] as Array).filter(func(i: int) -> bool: return not _kept.get(kind, {}).has(i))
	return DetailBuilder.build_cell(layout, left)
