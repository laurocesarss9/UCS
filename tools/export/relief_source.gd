class_name ReliefSource
extends RefCounted
## O relevo do mapa numa grade de alturas, com o que cobre o chão e com o que não pode mudar de lugar. Quem converte para
## cada engine é tools/studio/mapa.py; quem desenha relevo por fora (Gaea, Houdini, Blender) parte desta grade e volta a ela.
## Linhas do norte para o sul, colunas do oeste para o leste, uma amostra por metro. Fora do que o jogo monta, a borda se
## repete: ali cada engine põe o horizonte dela.

const STEP := 1.0                       # metros entre duas amostras
const SIDE := 2049                      # amostras por lado: 2.048 m, com sobra em volta de tudo o que se percorre
const MOVED := 0.01                     # diferença para o morro natural a partir da qual a cidade mexeu ali (m)
const DEEP := 2.0                       # fundo de água mais baixo que isto ninguém pisa (m)
const AROUND := 1.5                     # folga em volta do que está de pé no chão (m)
const STEEP := [0.5, 0.68]              # inclinação em que a pedra aparece, como em terrain.gdshader

## Uma fileira de amostras: cada uma se calcula numa linha de execução.
class Row:
	var heights := PackedFloat32Array()
	var cover := PackedByteArray()      # areia, mata, comunidade, rocha: a soma é até 255, e o que falta é chão de cidade
	var fixed := PackedByteArray()      # 255 onde a altura não pode mudar


static func origin() -> Vector2:
	return TerrainBuilder.EXTENT.get_center() - Vector2.ONE * (SIDE - 1) * STEP * 0.5


static func sample(layout: CityLayout) -> Array[Row]:
	var rows: Array[Row] = []
	var played := Rect2i(((TerrainBuilder.EXTENT.position - origin()) / STEP).round(), (TerrainBuilder.EXTENT.size / STEP).round())
	for j in SIDE:
		rows.append(Row.new())
	Util.in_parallel(played.size.y + 1, func(j: int) -> void: _measure(layout, rows[played.position.y + j], played.position.y + j, played), "alturas")
	Util.in_parallel(played.size.y + 1, func(j: int) -> void: _describe(layout, rows, played.position.y + j, played), "cobertura do chão")
	for j in SIDE:
		if j < played.position.y or j > played.end.y:
			var edge := rows[clampi(j, played.position.y, played.end.y)]
			rows[j].heights = edge.heights
			rows[j].cover = edge.cover
			rows[j].fixed.resize(SIDE)
	for h in layout.favela.houses:
		_hold(rows, h.center, (h.size as Vector2).length() * 0.5 + AROUND)
	for list: Array in [layout.lamps, layout.trees, layout.props, layout.pieces, layout.cars]:
		for it: Dictionary in list:
			_hold(rows, Vector2(it.pos.x, it.pos.z), AROUND)
	return rows


static func _measure(layout: CityLayout, row: Row, j: int, played: Rect2i) -> void:
	var z := origin().y + j * STEP
	row.heights.resize(SIDE)
	for i in range(played.position.x, played.end.x + 1):
		row.heights[i] = layout.terrain.height(origin().x + i * STEP, z)
	for i in SIDE:
		if i < played.position.x or i > played.end.x:
			row.heights[i] = row.heights[clampi(i, played.position.x, played.end.x)]


static func _describe(layout: CityLayout, rows: Array[Row], j: int, played: Rect2i) -> void:
	var t := layout.terrain
	var row := rows[j]
	var z := origin().y + j * STEP
	var above := rows[maxi(j - 1, played.position.y)].heights
	var below := rows[mini(j + 1, played.end.y)].heights
	row.cover.resize(SIDE * 4)
	row.fixed.resize(SIDE)
	for i in range(played.position.x, played.end.x + 1):
		var x := origin().x + i * STEP
		var h := row.heights[i]
		var c := TerrainBuilder._vertex_color(layout, x, z, h, Vector3.UP)
		var natural := t.base_height(x, z) + t.hill_height(x, z)
		var wild := h < t.water_level - DEEP or c.b == 0.0 and maxf(c.g, c.a) > 0.0
		row.fixed[i] = 0 if wild and absf(h - natural) < MOVED else 255
		if maxf(c.g, c.a) > 0.0:
			var normal := Vector3(row.heights[i - 1] - row.heights[i + 1], 2.0 * STEP, above[i] - below[i]).normalized()
			c.a = maxf(c.a, smoothstep(STEEP[0], STEEP[1], 1.0 - normal.y))
		# as camadas se cobrem nesta ordem no sombreador: areia, mata, comunidade, rocha
		var left := 1.0
		for part: Array in [[3, c.a], [2, c.b], [1, c.g], [0, c.r]]:
			row.cover[i * 4 + int(part[0])] = int(left * float(part[1]) * 255.0)
			left *= 1.0 - float(part[1])
	for i in SIDE:
		var k := clampi(i, played.position.x, played.end.x)
		if i != k:
			row.cover.encode_u32(i * 4, row.cover.decode_u32(k * 4))


static func _hold(rows: Array[Row], at: Vector2, radius: float) -> void:
	var from := Vector2i(((at - Vector2.ONE * radius - origin()) / STEP).floor()).clampi(0, SIDE - 1)
	var to := Vector2i(((at + Vector2.ONE * radius - origin()) / STEP).ceil()).clampi(0, SIDE - 1)
	for j in range(from.y, to.y + 1):
		for i in range(from.x, to.x + 1):
			rows[j].fixed[i] = 255


## Onde um túnel entra no morro, a grade sobe da pista ao alto num passo só, e esse degrau fecharia a boca. São os
## quadrados que cada engine tem de deixar abertos; o que fica por cima da boca sai na malha da célula (MapSource).
static func mouths(layout: CityLayout) -> Array:
	var out: Array = []
	for c in layout.terrain.cuts():
		if not (c.mouth as Array).is_empty():
			var inside := float(c.z) + int(c.face) * STEP
			out.append({"min": [c.mouth[0], minf(c.z, inside)], "max": [c.mouth[1], maxf(c.z, inside)]})
	return out


## Pontos fora da grade, com a altura exata, para conferir o que cada engine recebe.
static func control(layout: CityLayout) -> Array:
	var out: Array = []
	var r := TerrainBuilder.EXTENT
	var z := r.position.y + 5.3
	while z < r.end.y:
		var x := r.position.x + 5.7
		while x < r.end.x:
			out.append([x, z, layout.terrain.height(x, z)])
			x += 23.7
		z += 23.3
	return out
