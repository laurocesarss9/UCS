class_name RoadWay
extends RefCounted
## Via por trajeto: um eixo com curvas e subidas, para o que não cabe na grade das quadras (túnel, elevado, alça de
## acesso). Vem do arquivo da região ("ways"):
##   plan     vértices do eixo, [x, z] ou [x, z, raio da curva]
##   profile  alturas, [metros do começo, altura]; as mudanças de rampa são arredondadas (EASE)
##   parts    o que ela é em cada trecho, [até quantos metros, "surface" | "tunnel" | "viaduct", nome, se for outro]
##   pier     onde cai um dos pilares do elevado, em metros do começo: os outros se contam dele (WayLayout)
## As duas pontas encostam em cruzamentos no nível da rua. Quem anda nela são as faixas que RoadNetwork tira daqui;
## quem a constrói é WayBuilder; e quem está em cima dela pisa em `height_at`, não no que há embaixo.

enum Part { SURFACE, TUNNEL, VIADUCT }

const PARTS := {"surface": Part.SURFACE, "tunnel": Part.TUNNEL, "viaduct": Part.VIADUCT}
const BEND := 3.0            # nas curvas e nas rampas, um ponto do eixo a cada tantos metros
const EASE := 44.0           # comprimento da concordância entre duas rampas (m)
const CELL := 16.0           # índice dos trechos em planta
const HEADROOM := 3.2        # acima do piso até esta altura, ainda é quem está nela
const BELOW := 1.1           # e um pouco abaixo (tabuleiro)
const CROWN := 6.4           # no túnel, do piso ao ponto mais alto do teto
const MOUTH := 26.0          # da boca do túnel até onde a luz do dia já não chega
const JOINT := 0.1           # sobra de um trecho sobre o vizinho nas emendas do eixo (m)

var id := ""
var name := ""
var width := 16.0            # de mureta a mureta
var lanes := PackedFloat32Array([2.05, 5.8])     # do eixo ao meio de cada faixa, para a direita de quem anda
var speed := 14.5
var group := 1               # fase do sinal de quem chega por ela às pontas
var pier := 0.0
var pts := PackedVector3Array()
var cum := PackedFloat32Array()
var side := PackedVector3Array()                 # em cada ponto, para a direita do eixo (a bissetriz, nas curvas)
var length := 0.0
var bounds := Rect2()
var parts: Array[Dictionary] = []                # {kind, from, to, name}
var data: Dictionary = {}
var road: Dictionary = {}                        # como RoadNetwork e quem lê uma rua a veem
var flats: Array[Rect2] = []                     # em planta, onde ela é rua rente ao chão

var _profile: Array = []
var _cells: Dictionary = {}                      # Vector2i → PackedInt32Array (trechos do eixo)


static func from_data(d: Dictionary) -> RoadWay:
	var w := RoadWay.new()
	w.data = d
	w.id = String(d.id)
	w.name = String(d.name)
	w.width = float(d.get("width", w.width))
	w.speed = float(d.get("speed", w.speed))
	w.group = int(d.get("group", w.group))
	w.pier = float(d.get("pier", w.pier))
	if d.has("lanes"):
		w.lanes = PackedFloat32Array(d.lanes)
	w._profile = d.profile
	w._trace(d.plan)
	var from := 0.0
	for p: Array in d.parts:
		var to := minf(float(p[0]), w.length)
		w.parts.append({"kind": PARTS[String(p[1])], "from": from, "to": to, "name": String(p[2]) if p.size() > 2 else w.name})
		if PARTS[String(p[1])] == Part.SURFACE:
			var flat := Rect2(w.at(from).x, w.at(from).z, 0.0, 0.0)
			for corner: Vector3 in [w.at(from, -w.width * 0.5), w.at(from, w.width * 0.5), w.at(to, -w.width * 0.5), w.at(to, w.width * 0.5)]:
				flat = flat.expand(Vector2(corner.x, corner.z))
			w.flats.append(flat)
		from = to
	w.road = {"kind": "way", "way": w, "name": w.name, "axis": "", "rect": w.bounds, "width": w.width, "district": String(d.get("district", "")),
		"lanes": w.lanes, "group": w.group, "speed": w.speed, "parks": false, "region": 0}
	return w


# ------------------------------------------------------------------ traçado

func _trace(plan: Array) -> void:
	var flat := PackedVector2Array([_v2(plan[0])])
	for i in range(1, plan.size()):
		var here := _v2(plan[i])
		var radius := float(plan[i][2]) if plan[i].size() > 2 else 0.0
		if i == plan.size() - 1 or radius <= 0.0:
			_go(flat, here)
			continue
		var d0 := (here - _v2(plan[i - 1])).normalized()
		var d1 := (_v2(plan[i + 1]) - here).normalized()
		var turn := d0.angle_to(d1)
		var reach := radius * tan(absf(turn) * 0.5)
		_go(flat, here - d0 * reach)
		var from := flat[flat.size() - 1]
		var center := from + d0.orthogonal() * radius * (-1.0 if turn > 0.0 else 1.0)
		var n := maxi(2, ceili(absf(turn) * radius / BEND))
		for k in range(1, n + 1):
			flat.append(center + (from - center).rotated(turn * k / n))
	cum.append(0.0)
	for i in range(1, flat.size()):
		cum.append(cum[i - 1] + flat[i - 1].distance_to(flat[i]))
	length = cum[cum.size() - 1]
	for i in flat.size():
		pts.append(Vector3(flat[i].x, _ease(cum[i]), flat[i].y))
		var u := (flat[maxi(i, 1)] - flat[maxi(i, 1) - 1]).normalized()
		var v := (flat[mini(i + 1, flat.size() - 1)] - flat[mini(i, flat.size() - 2)]).normalized()
		var d := (u + v).normalized()
		d = d / maxf(d.dot(u), 0.5)              # nas curvas, a borda fica à mesma distância do eixo dos dois lados do vértice
		side.append(Vector3(-d.y, 0.0, d.x))
	bounds = Rect2(flat[0], Vector2.ZERO)
	for i in flat.size() - 1:
		bounds = bounds.expand(flat[i + 1])
		var box := Rect2(flat[i], Vector2.ZERO).expand(flat[i + 1]).grow(width * 0.5 + 1.0)
		for x in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
			for z in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
				var k := Vector2i(x, z)
				var list: PackedInt32Array = _cells.get(k, PackedInt32Array())
				list.append(i)
				_cells[k] = list
	bounds = bounds.grow(width * 0.5)


## Segue reto até `to`, com pontos a cada BEND metros onde a altura muda.
func _go(flat: PackedVector2Array, to: Vector2) -> void:
	var from := flat[flat.size() - 1]
	var far := from.distance_to(to)
	if far < 0.01:
		return
	var start := 0.0
	for i in range(1, flat.size()):
		start += flat[i - 1].distance_to(flat[i])
	var n := maxi(1, ceili(far / BEND))
	var last := 0.0
	for k in range(1, n + 1):
		var at := far * k / n
		if k == n or absf(_ease(start + at) - _ease(start + last) - (_ease(start + far * (k + 1) / n) - _ease(start + at))) > 0.0004 \
				or at - last > 24.0:
			flat.append(from.lerp(to, float(k) / n))
			last = at


## A altura a `s` metros do começo: a média do perfil em volta dele, que arredonda as quebras de rampa.
func _ease(s: float) -> float:
	var out := 0.0
	for k in 12:
		out += _raw(s + EASE * ((k + 0.5) / 12.0 - 0.5))
	return out / 12.0


func _raw(s: float) -> float:
	for i in range(1, _profile.size()):
		if s <= float(_profile[i][0]):
			var a := float(_profile[i - 1][0])
			return lerpf(float(_profile[i - 1][1]), float(_profile[i][1]), clampf((s - a) / maxf(float(_profile[i][0]) - a, 0.01), 0.0, 1.0))
	return float(_profile[_profile.size() - 1][1])


static func _v2(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


# ------------------------------------------------------------------ medidas

func _seg(s: float) -> int:
	return clampi(cum.bsearch(clampf(s, 0.0, length)) - 1, 0, pts.size() - 2)


func at(s: float, off: float = 0.0) -> Vector3:
	var i := _seg(s)
	var t := clampf((s - cum[i]) / maxf(cum[i + 1] - cum[i], 0.001), 0.0, 1.0)
	return pts[i].lerp(pts[i + 1], t) + side[i].lerp(side[i + 1], t) * off


## O rumo em planta a `s` metros.
func heading(s: float) -> Vector3:
	var i := _seg(s)
	var d := pts[i + 1] - pts[i]
	return Vector3(d.x, 0.0, d.z).normalized()


func part_at(s: float) -> Part:
	return _part(s).kind


## Como se chama o trecho a `s` metros do começo.
func name_at(s: float) -> String:
	return _part(s).name


func _part(s: float) -> Dictionary:
	for p in parts:
		if s <= float(p.to):
			return p
	return parts[parts.size() - 1]


## Os trechos deste tipo, como (de, até).
func spans(kind: Part) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for p in parts:
		if p.kind == kind:
			out.append(Vector2(p.from, p.to))
	return out


## Quanto se está dentro do túnel a `s` metros do começo: 0 fora dele, quase nada na boca, 1 onde a luz do dia já não chega.
func cover(s: float) -> float:
	var p := _part(s)
	if p.kind != Part.TUNNEL:
		return 0.0
	return 0.02 + 0.98 * smoothstep(0.0, MOUTH, minf(s - float(p.from), float(p.to) - s))


func cover_at(p: Vector3) -> float:
	if not bounds.has_point(Vector2(p.x, p.z)):
		return 0.0
	var hit := locate(p.x, p.z)
	if hit == Vector2.INF:
		return 0.0
	var up := p.y - at(hit.x).y
	return cover(hit.x) if up > -BELOW and up < CROWN + 0.6 else 0.0


## Uma linha paralela ao eixo, de `from` a `to` metros, `off` à direita dele (`way` −1: de trás para a frente, com
## `off` à direita de quem vai).
func line(way: float, off: float, from: float, to: float) -> PackedVector3Array:
	var out := PackedVector3Array([at(from, off * way)])
	for i in pts.size():
		if cum[i] > from + 0.05 and cum[i] < to - 0.05:
			out.append(pts[i] + side[i] * off * way)
	out.append(at(to, off * way))
	if way < 0.0:
		out.reverse()
	return out


## As medidas dos pontos de `line`, em metros andados pelo eixo.
func marks(way: float, from: float, to: float) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0])
	for c in cum:
		if c > from + 0.05 and c < to - 0.05:
			out.append(c - from)
	out.append(to - from)
	if way < 0.0:
		out.reverse()
		for i in out.size():
			out[i] = to - from - out[i]
	return out


# ------------------------------------------------------------------ consultas

## Onde o ponto cai na via, em planta: (metros do começo, para a direita do eixo). Vector2.INF fora dela.
func locate(x: float, z: float, margin: float = 0.0) -> Vector2:
	var best := Vector2.INF
	var list: Variant = _cells.get(Vector2i(floori(x / CELL), floori(z / CELL)))
	if list == null:
		return best
	var p := Vector2(x, z)
	for i: int in list:
		var a := Vector2(pts[i].x, pts[i].z)
		var b := Vector2(pts[i + 1].x, pts[i + 1].z)
		# entre as emendas com os vizinhos: nas curvas elas se abrem em leque, e do lado de fora não sobra fresta
		if (p - a).dot(Vector2(side[i].z, -side[i].x)) < -JOINT or (p - b).dot(Vector2(side[i + 1].z, -side[i + 1].x)) > JOINT:
			continue
		var d := b - a
		var len2 := maxf(d.length_squared(), 0.0001)
		var t := clampf((p - a).dot(d) / len2, 0.0, 1.0)
		var off := (p - a).dot(Vector2(-d.y, d.x)) / sqrt(len2)
		if absf(off) <= width * 0.5 + margin and absf(off) < absf(best.y):
			best = Vector2(cum[i] + sqrt(len2) * t, off)
	return best


## O piso da via neste ponto, em planta (−INF fora dela).
func height_at(x: float, z: float, margin: float = 0.0) -> float:
	var hit := locate(x, z, margin)
	return at(hit.x).y if hit != Vector2.INF else -INF


## Quem está em `p` está em cima desta via, e não embaixo nem no morro acima dela?
func holds(p: Vector3) -> bool:
	if not bounds.has_point(Vector2(p.x, p.z)):
		return false
	var h := height_at(p.x, p.z)
	return p.y > h - BELOW and p.y < h + HEADROOM


## Metros do começo do ponto do eixo mais perto de `p` em planta, esteja onde estiver.
func project(p: Vector3) -> float:
	var best := INF
	var out := 0.0
	for i in pts.size() - 1:
		var a := Vector2(pts[i].x, pts[i].z)
		var d := Vector2(pts[i + 1].x, pts[i + 1].z) - a
		var t := clampf((Vector2(p.x, p.z) - a).dot(d) / maxf(d.length_squared(), 0.0001), 0.0, 1.0)
		var gap := (a + d * t).distance_squared_to(Vector2(p.x, p.z))
		if gap < best:
			best = gap
			out = lerpf(cum[i], cum[i + 1], t)
	return out
