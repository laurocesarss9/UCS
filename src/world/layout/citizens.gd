class_name Citizens
extends RefCounted
## Moradores da cidade com casa, trabalho e agenda diária. Tudo é dado puro, derivado do mapa e
## da semente: a mesma cidade tem sempre as mesmas pessoas. Ninguém é simulado longe do jogador;
## a situação de cada morador numa hora qualquer sai do relógio (state_at) e a CityRoutine
## materializa como NPC quem estiver por perto.
##
## Lugares (places): {kind, pos, yaw, pose, hidden, node, shop, route, route_len, spot, district,
## outdoor, cap, stop}
##   casa    porta de prédio ou de casa da comunidade (some ao entrar)
##   porta   trabalho dentro de prédio (escritório, loja de rua; work = true) ou "fora" (ônibus para
##           outro bairro)
##   balcao  atrás do balcão de uma loja com interior (fica visível pela porta)
##   cliente ponto de clientela de loja (balcão, mesa, gôndola)
##   banco   ponto de convivência: banco de praça, areia, escadaria, quiosque, birosca
##   ponto   lugar num ponto de ônibus (espera e embarca); `stop` é o ponto (BusNetwork)
##   posto   trabalho na rua, à vista (CityLayout.work_posts); `post` é o índice dele
##
## Morador: {id, seed, group, district, home, job, profile, plan, bbox} e, em quem trabalha num posto, `trade` (o ofício,
## que dá a roupa e as falas: Trades). O plano cobre um dia de
## DAY0 a DAY0 + 24 h em pedaços [t0, t1, tipo, lugar, de, ot0, ot1, desloc]:
##   tipo EM = parado no lugar; INDO = a caminho, de `de` para `lugar`. ot0/ot1 são as horas do
##   trecho inteiro (antes de cortar na virada do dia) e desloc, o deslocamento aplicado (±24 h).

const DAY0 := 4.0
const WALK_SPEED := 1.35
## Metros por hora de jogo na agenda. Uma hora de jogo dura 120 s reais (TimeOfDay padrão): na
## velocidade a pé de verdade (162 m/h) uma ida à padaria levaria horas de jogo. A agenda conta o
## dobro; quem está na tela anda na velocidade normal e chega um pouco depois do relógio (a
## CityRoutine segura uma permanência mínima), e longe da vista a posição volta a seguir o relógio.
const RATE := WALK_SPEED * 120.0 * 2.0
const RESIDENTS := 900          # moradores além dos funcionários das lojas e das biroscas ("residents" muda numa região)
## Distâncias a pé (estimadas pela rede, não em linha reta):
const STAFF_RADIUS := 420.0     # quem trabalha numa loja mora por perto
const JOB_RADIUS := 500.0       # trabalho no bairro; mais longe que isso, vai de ônibus
## Até onde cada um vai para cada programa (m a pé, a partir de casa ou do trabalho).
const RADIUS := {"padaria": 300.0, "farmacia": 450.0, "botequim": 350.0, "praca": 360.0, "morro": 320.0,
	"praia": 700.0, "quiosque": 700.0, "ponto": 600.0}
const HILL_STOP_RADIUS := 900.0 # do alto do morro se desce até o asfalto para pegar ônibus
const BUS_WAIT := [0.4, 1.5]    # quanto se espera no ponto (h)
const HOME_BUCKET := 64.0
const LIST_CELL := 64.0
const SHOP_KINDS: Array[String] = ["padaria", "botequim", "farmacia"]
const SHOPPERS := 3             # gente do bairro que passa o dia por perto e vai a cada barbearia ou loja de roupa

enum { EM, INDO }

var layout: CityLayout
var ped: PedGraph
var places: Array[Dictionary] = []
var people: Array[Dictionary] = []
var stats := {}

var _reg: CityLayout.Region           # a região que está sendo povoada
var _rng := RandomNumberGenerator.new()
var _who := 0                         # semente do morador que está sendo criado
var _place_key: Dictionary = {}       # chave → id do lugar (−1: não dá para chegar)
var _resv: Dictionary = {}            # id do lugar → Array[Vector2] (janelas ocupadas)
var _homes: Array = []                # [chave, Vector3 pos, peso, distrito, distância até o asfalto, saída]
var _home_buckets: Dictionary = {}    # Vector2i → Array[int] (índices em _homes)
var _home_weight := 0.0
var _home_cum := PackedFloat64Array() # pesos acumulados (sorteio por busca binária)
var _workplaces: Array = []           # [chave, Vector3 pos] escritórios e lojas de rua
## tipo de programa → Dictionary(Vector2i → Array de "sítios" [id representante, PackedInt32Array
## ids]): os pontos de uma mesma loja formam um sítio só (a distância é calculada uma vez por loja)
var _lists: Dictionary = {}
var _sites: Dictionary = {}           # "lista:grupo" → sítio
var _shop_door: Dictionary = {}       # índice da loja → nó da porta no grafo
var _exact: Dictionary = {}           # Vector2i(nó, nó) → metros pela rede (trajetos dentro do morro)
var _late: Array[Dictionary] = []     # quem veio com as lojas que abriram depois


static func build(l: CityLayout) -> Citizens:
	var t0 := Time.get_ticks_usec()
	var c := Citizens.new()
	c.layout = l
	c.ped = l.ped
	for reg in l.regions:
		c._reg = reg
		c._populate()
	# No fim da lista: a partida salva guarda o número de cada morador, e o de quem já estava aqui não muda. Pelo mesmo
	# motivo, a próxima região do mapa entra depois destes.
	for p in c._late:
		p.id = c.people.size()
		c.people.append(p)
	var profiles := {}
	for p: Dictionary in c.people:
		profiles[p.profile] = int(profiles.get(p.profile, 0)) + 1
	c.stats = {"moradores": c.people.size(), "lugares": c.places.size(), "perfis": profiles,
		"ms": (Time.get_ticks_usec() - t0) / 1000.0}
	return c


## Povoa uma região: quem mora nela trabalha, compra e passeia nela (para o resto da cidade, vai de ônibus).
func _populate() -> void:
	_homes.clear()
	_home_buckets.clear()
	_home_weight = 0.0
	_workplaces.clear()
	_lists.clear()
	_sites.clear()
	_collect()
	_staff(false)
	_post_staff()
	if _reg.index == 0:
		_birosca_owners()
	_residents()
	var known := people.size()
	_staff(true)
	_shoppers()
	_late.append_array(people.slice(known))
	people.resize(known)


## O ponto é da região que está sendo povoada?
func _here(p: Vector3) -> bool:
	return layout.region_at(p.x, p.z) == _reg


## Cada morador tem o seu sorteio: um ponto de ônibus ou uma loja a mais na cidade só muda a vida de quem for a eles.
func _deal(key: Array) -> void:
	_rng.seed = hash([_reg.seed_value, key])


## O sorteio dele para um lugar, na visita das `t`: não depende de quantos outros há para escolher.
func _draw(q: Vector3, t: float, salt: int) -> int:
	return hash(Vector4i(roundi(q.x * 10.0), roundi(q.z * 10.0), _who, roundi(t * 60.0) * 2 + salt))


# ------------------------------------------------------------------ consultas

## Situação do morador na hora h (0–24): {} se estiver escondido (em casa, no trabalho, fora) ou
## {kind: EM|INDO, place, from, f (fração do trajeto), t0, t1 (horas do trecho)}.
## Chuva: quem ia ficar ao ar livre (praça, areia, escadaria) fica em casa. Alerta num distrito
## (operação policial): quem estaria na rua por lá fica em casa.
func state_at(p: Dictionary, h: float, rain: bool = false, alerts: Dictionary = {}) -> Dictionary:
	var seg := segment_at(p, h)
	if seg.is_empty():
		return {}
	var place: Dictionary = places[int(seg[3])]
	if int(seg[2]) == EM:
		if place.hidden:
			return {}
		if rain and place.outdoor:
			return {}
		if not alerts.is_empty() and alerts.has(place.district):
			return {}
		return {"kind": EM, "place": int(seg[3]), "from": -1, "f": 0.0, "t0": seg[5], "t1": seg[6]}
	var from: Dictionary = places[int(seg[4])]
	if rain and (place.outdoor or from.outdoor):
		return {}
	if not alerts.is_empty() and (alerts.has(place.district) or alerts.has(from.district)):
		return {}
	var hh := _unwrap(h) - float(seg[7])
	var f := clampf((hh - float(seg[5])) / maxf(float(seg[6]) - float(seg[5]), 0.001), 0.0, 1.0)
	return {"kind": INDO, "place": int(seg[3]), "from": int(seg[4]), "f": f, "t0": seg[5], "t1": seg[6]}


## Pedaço do plano em vigor na hora h.
func segment_at(p: Dictionary, h: float) -> Array:
	var hh := _unwrap(h)
	for seg: Array in p.plan:
		if hh >= float(seg[0]) and hh < float(seg[1]):
			return seg
	return []


## Lugar onde o morador "deveria" estar agora (destino do trecho em vigor), ignorando chuva.
func target_place(p: Dictionary, h: float) -> int:
	var seg := segment_at(p, h)
	return int(seg[3]) if not seg.is_empty() else int(p.home)


## Viagem de ônibus da hora h: (quando a agenda já o dá por embarcado, quando volta), ou zero. Vale desde a chegada
## ao ponto na ida até a volta.
func bus_trip_at(p: Dictionary, h: float) -> Vector2:
	var hh := _unwrap(h)
	for seg: Array in p.plan:
		if hh > float(seg[0]) - BUS_WAIT[1] - 0.3 and hh < float(seg[1]) and is_away(seg):
			return Vector2(seg[0], seg[1])
	return Vector2.ZERO


## O trecho do plano é uma ida de ônibus para fora do bairro?
func is_away(seg: Array) -> bool:
	var place: Dictionary = places[int(seg[3])]
	return int(seg[2]) == EM and place.hidden and int(place.stop) >= 0


## Algum morador marcado neste ponto de convivência (índice em layout.ambient_spots) na hora h?
func spot_booked(spot_index: int, h: float) -> bool:
	var id: int = _place_key.get("spot:%d" % spot_index, -1)
	if id < 0:
		return false
	var hh := _unwrap(h)
	for w: Vector2 in _resv.get(id, []):
		for s: float in [-24.0, 0.0, 24.0]:
			if hh >= w.x + s and hh < w.y + s:
				return true
	return false


## Duração estimada (h) de ir de um lugar a outro a pé.
func travel_h(a: int, b: int) -> float:
	var A: Dictionary = places[a]
	var B: Dictionary = places[b]
	if int(A.node) == int(B.node):
		return 0.0
	var len := 0.0
	if float(A.exit_d) >= 0.0 and float(B.exit_d) >= 0.0:
		# dois pontos do morro: becos que não se ligam enganam qualquer estimativa; A* de verdade
		var key := Vector2i(mini(int(A.node), int(B.node)), maxi(int(A.node), int(B.node)))
		if not _exact.has(key):
			_exact[key] = PedGraph.length_of(ped.find_path(key.x, key.y))
		len = float(_exact[key])
	else:
		len = walk_len(A, B)
	return (len + float(A.route_len) + float(B.route_len)) / RATE + 0.03


## Metros a pé pela rede, estimados sem A*: na cidade, em "L" pelas quadras; do morro, o caminho
## até o asfalto (PedGraph.exit_of) e daí em "L"; entre dois pontos do morro, o menor entre ir
## direto pelos becos (reta com acréscimo pelas voltas e degraus) e descer e subir pelo asfalto.
func walk_len(A: Dictionary, B: Dictionary) -> float:
	var ha := float(A.exit_d)
	var hb := float(B.exit_d)
	var pa: Vector3 = A.pos
	var pb: Vector3 = B.pos
	if ha < 0.0 and hb < 0.0:
		return _manhattan(pa, pb) + 8.0
	if hb < 0.0:
		return ha + _manhattan(A.exit_pos, pb) + 8.0
	if ha < 0.0:
		return hb + _manhattan(pa, B.exit_pos) + 8.0
	var direct := Vector2(pa.x - pb.x, pa.z - pb.z).length() * 1.5 + absf(pa.y - pb.y) * 1.2 + 12.0
	return minf(direct, ha + _manhattan(A.exit_pos, B.exit_pos) + hb + 8.0)


static func _manhattan(a: Vector3, b: Vector3) -> float:
	return absf(a.x - b.x) + absf(a.z - b.z)


## Metros a pé estimados de um lugar até um ponto da cidade (ainda sem lugar criado).
func _walk_to_point(A: Dictionary, q: Vector3) -> float:
	if float(A.exit_d) >= 0.0:
		return float(A.exit_d) + _manhattan(A.exit_pos, q) + 8.0
	return _manhattan(A.pos, q) + 8.0


static func _unwrap(h: float) -> float:
	return h + 24.0 if h < DAY0 else h


# ------------------------------------------------------------------ lugares

func _add_place(key: String, d: Dictionary) -> int:
	if key != "" and _place_key.has(key):
		return _place_key[key]
	var place := {"kind": "casa", "pos": Vector3.ZERO, "yaw": 0.0, "pose": "idle", "hidden": true, "node": -1,
		"shop": -1, "route": PackedVector3Array(), "spot": -1, "district": "", "outdoor": false, "cap": 1,
		"work": false, "stop": -1, "post": -1}
	place.merge(d, true)
	if int(place.node) < 0:
		var link := float(d.get("link_max", 25.0))
		place.node = ped.add_entrance(place.pos, link)
		if ped.astar.get_point_connections(int(place.node)).is_empty():
			var n := ped.nearest(place.pos, 80.0)
			if n < 0:
				if key != "":
					_place_key[key] = -1
				return -1
			ped.join(int(place.node), n)
	place.erase("link_max")
	place.route_len = PedGraph.length_of(place.route)
	var ex := ped.exit_of(int(place.node))
	place.exit_d = float(ex[0])
	place.exit_pos = ex[1]
	var id := places.size()
	places.append(place)
	if key != "":
		_place_key[key] = id
	return id


## Porta de um lote da cidade: meio da maior fachada voltada para a rua, na calçada; longe da
## porta de enrolar quando o térreo é uma loja com interior.
func _lot_door(li: int) -> Array:
	var lot: Dictionary = layout.lots[li]
	var r: Rect2 = lot.rect
	var best: Array = []
	for f: Array in ShopLayout.FACES:
		if not (int(lot.front) & int(f[0])):
			continue
		var length := r.size.x if int(f[0]) & 5 else r.size.y
		if best.is_empty() or length > float(best[1]):
			best = [f, length]
	if best.is_empty():
		return []
	var out: Vector2 = best[0][2]
	var c := r.get_center() + Vector2(out.x * r.size.x, out.y * r.size.y) * 0.5
	var along := Vector2(out.y, -out.x)
	var si := int(lot.get("shop_index", -1))
	if si >= 0:
		var dc: Vector2 = layout.shops[si].door_c
		if c.distance_to(dc) < 2.6:
			var side := 1.0 if (c - dc).dot(along) >= 0.0 else -1.0
			c = dc + along * side * 2.8
	c = WalkLines.beside_shelter(layout, c, along)
	var p := c + out * 0.45
	return [Vector3(p.x, float(lot.ground_y), p.y), CityLayout.yaw_from_dir(Vector3(-out.x, 0, -out.y))]


## Porta de uma casa da comunidade: na beira do caminho mais perto, do lado da casa.
func _house_door(hi: int) -> Array:
	var h: Dictionary = layout.favela.houses[hi]
	var c: Vector2 = h.center
	var n := ped.nearest(Vector3(c.x, float(h.ground_y), c.y), 14.0)
	if n < 0:
		return []
	var q := ped.position(n)
	var to_house := Vector2(c.x - q.x, c.y - q.z)
	var off := to_house.normalized() * minf(0.8, to_house.length()) if to_house.length() > 0.01 else Vector2.ZERO
	return [Vector3(q.x + off.x, q.y, q.z + off.y), CityLayout.yaw_from_dir(Vector3(off.x, 0, off.y))]


func _home_place(key: String) -> int:
	if _place_key.has(key):
		return _place_key[key]
	var parts := key.split(":")
	var i := int(parts[1])
	var door: Array = _lot_door(i) if parts[0] == "lote" else _house_door(i)
	if door.is_empty():
		_place_key[key] = -1
		return -1
	var district: String = layout.lots[i].district if parts[0] == "lote" else "sabia"
	return _add_place(key, {"kind": "casa", "pos": door[0], "yaw": door[1], "hidden": true, "district": district})


func _shop_place(i: int, kind: String, spot: Array, k: int) -> int:
	var shop: Dictionary = layout.shops[i]
	if not _shop_door.has(i):
		var out: Vector2 = shop.out
		var dc: Vector2 = shop.door_c
		var p := Vector3(dc.x + out.x * 1.0, layout.sidewalk_h, dc.y + out.y * 1.0)
		var node := ped.add_entrance(p)
		if ped.astar.get_point_connections(node).is_empty():
			var n := ped.nearest(p, 80.0)
			if n >= 0:
				ped.join(node, n)
		_shop_door[i] = node
	return _add_place("loja:%d:%s:%d" % [i, kind, k], {"kind": kind, "pos": spot[0], "yaw": spot[1], "pose": spot[2],
		"hidden": false, "node": _shop_door[i], "shop": i, "route": spot[3], "district": shop.district})


func _collect() -> void:
	var fav := layout.favela
	# casas e locais de trabalho
	for li in layout.lots.size():
		var lot: Dictionary = layout.lots[li]
		if String(lot.get("special_id", "")) != "" or String(lot.get("interior", "")) != "" or lot.get("collision_only", false):
			continue
		var st := int(lot.style)
		var r: Rect2 = lot.rect
		var pos := Vector3(r.get_center().x, float(lot.ground_y), r.get_center().y)
		if not _here(pos):
			continue
		if st <= MeshBuilder.STYLE_COLONIAL_COMMERCIAL:
			var floors := maxf(1.0, float(lot.get("height", 9.0)) / 3.0)
			_add_home(["lote:%d" % li, pos, floors, String(lot.district), -1.0, pos])
		var si := int(lot.get("shop_index", -1))
		if st == MeshBuilder.STYLE_OFFICE or ((st == MeshBuilder.STYLE_RES_COMMERCIAL or st == MeshBuilder.STYLE_COLONIAL_COMMERCIAL)
				and (si < 0 or _opened_late(layout.shops[si])) and String(lot.get("shop", "")) != ""):
			_workplaces.append(["lote:%d" % li, pos])
	if fav != null and _reg.index == 0:
		for hi in fav.houses.size():
			var h: Dictionary = fav.houses[hi]
			if String(h.special_id) != "":
				continue
			var c: Vector2 = h.center
			var hp := Vector3(c.x, float(h.ground_y), c.y)
			var n := ped.nearest(hp, 14.0)
			var ex: Array = ped.exit_of(n) if n >= 0 else [-1.0, hp]
			_add_home(["casa:%d" % hi, hp, float(h.floors), "sabia", float(ex[0]), ex[1]])
	_home_cum.resize(_homes.size())
	var acc := 0.0
	for i in _homes.size():
		acc += float(_homes[i][2])
		_home_cum[i] = acc
	# pontos de convivência e de ônibus (os lugares de um abrigo contam como um ponto só)
	for si in layout.ambient_spots.size():
		var s: Dictionary = layout.ambient_spots[si]
		if not _here(s.pos):
			continue
		var at_stop := s.has("stop")
		var district := String(s.get("district", ""))
		var id := _add_place("spot:%d" % si, {"kind": "ponto" if at_stop else "banco", "pos": s.pos, "yaw": float(s.yaw),
			"pose": String(s.pose), "hidden": false, "spot": si, "district": district,
			"outdoor": not at_stop and not s.get("covered", false), "hours": s.get("hours", Vector2(0.0, 24.0)),
			"link_max": 70.0 if district == "praia" else 25.0, "stop": int(s.get("stop", -1))})
		if id < 0:
			continue
		if at_stop:
			_list_add("ponto", id, str(s.stop))
		elif district == "sabia":
			_list_add("morro", id)
		elif district == "praia":
			_list_add("praia", id)
		else:
			_list_add("praca", id)
	# quiosques da orla: balcão (em pé) e mesas na areia (sentados)
	for pr: Dictionary in layout.props:
		if pr.type != "kiosk" or not _here(pr.pos):
			continue
		var kp: Vector3 = pr.pos
		for k in 3:
			var sp := Vector3(kp.x - 1.8 + k * 1.8, 0.0, kp.z - 3.0)
			sp.y = layout.surface_height(sp.x, sp.z)
			var id := _add_place("quiosque:%d:%d" % [int(kp.x), k], {"kind": "banco", "pos": sp,
				"yaw": CityLayout.yaw_from_dir(Vector3(0, 0, 1)), "pose": "stand", "hidden": false, "district": "praia",
				"outdoor": true})
			if id >= 0:
				_list_add("quiosque", id, "%d" % int(kp.x))
		for t in 4:
			var tp := Vector3(kp.x - 6.0 + t * 4.0 + 0.75, 0.0, kp.z + 5.5)
			tp.y = layout.surface_height(tp.x, tp.z)
			var id := _add_place("mesa:%d:%d" % [int(kp.x), t], {"kind": "banco", "pos": tp,
				"yaw": PI * 0.5, "pose": "sit", "hidden": false, "district": "praia", "outdoor": true, "link_max": 40.0})
			if id >= 0:
				_list_add("quiosque", id, "%d" % int(kp.x))
	# clientela das lojas com interior
	for i in layout.shops.size():
		var shop: Dictionary = layout.shops[i]
		if not _shop_here(shop) or _opened_late(shop):
			continue
		for k in (shop.spots as Array).size():
			var id := _shop_place(i, "cliente", shop.spots[k], k)
			if id >= 0:
				_list_add(String(shop.kind), id, str(i))


func _add_home(h: Array) -> void:
	var idx := _homes.size()
	_homes.append(h)
	_home_weight += float(h[2])
	var p: Vector3 = h[1]
	var k := Vector2i(floori(p.x / HOME_BUCKET), floori(p.z / HOME_BUCKET))
	var arr: Array = _home_buckets.get(k, [])
	arr.append(idx)
	_home_buckets[k] = arr


func _list_add(list: String, id: int, group: String = "") -> void:
	var skey := list + ":" + group
	if group != "" and _sites.has(skey):
		var site: Array = _sites[skey]
		var ids: PackedInt32Array = site[1]
		ids.append(id)
		site[1] = ids
		return
	var site := [id, PackedInt32Array([id])]
	if group != "":
		_sites[skey] = site
	var grid: Dictionary = _lists.get(list, {})
	var p: Vector3 = places[id].pos
	var k := Vector2i(floori(p.x / LIST_CELL), floori(p.z / LIST_CELL))
	var arr: Array = grid.get(k, [])
	arr.append(site)
	grid[k] = arr
	_lists[list] = grid


## Casa sorteada (peso = andares) a até `radius` m a pé do lugar `near`; sem ele, em toda a cidade.
func _pick_home(near_place: int = -1, radius: float = 0.0) -> int:
	if near_place < 0:
		for attempt in 6:
			var i := mini(_home_cum.bsearch(_rng.randf() * _home_weight), _homes.size() - 1)
			var id := _home_place(_homes[i][0])
			if id >= 0:
				return id
		return -1
	var cands: Array = []
	var total := 0.0
	var target: Dictionary = places[near_place]
	var near: Vector3 = target.pos
	var r := ceili(radius / HOME_BUCKET)
	var k0 := Vector2i(floori(near.x / HOME_BUCKET), floori(near.z / HOME_BUCKET))
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			for idx: int in _home_buckets.get(Vector2i(k0.x + dx, k0.y + dz), []):
				var h: Array = _homes[idx]
				var hp: Vector3 = h[1]
				if hp.distance_to(near) > radius:
					continue
				# a pé: do morro, pela escadaria até o asfalto
				var ed := float(h[4])
				var from: Vector3 = h[5] if ed >= 0.0 else hp
				var walk := maxf(ed, 0.0) + absf(from.x - near.x) + absf(from.z - near.z) + 8.0
				if walk <= radius:
					cands.append(h)
					total += float(h[2])
	if cands.is_empty():
		return _pick_home()
	var x := _rng.randf() * total
	for h: Array in cands:
		x -= float(h[2])
		if x <= 0.0:
			var id := _home_place(h[0])
			if id >= 0:
				return id
	return _pick_home()


## Lugar livre de uma lista para a visita [t0, t1], preferindo os mais perto a pé do lugar
## `origin` (com um pouco de sorte no meio, para não lotar sempre o mesmo); −1 se não houver.
## Lojas: só as que estiverem abertas durante a visita.
func _pick_free(list: String, origin: int, t0: float, t1: float, max_d: float = -1.0) -> int:
	var o: Dictionary = places[origin]
	var near: Vector3 = o.pos
	if max_d < 0.0:
		max_d = float(RADIUS.get(list, 300.0))
	var grid: Dictionary = _lists.get(list, {})
	if grid.is_empty():
		return -1
	var shop_list := list in SHOP_KINDS
	var score := PackedFloat32Array()
	var sites: Array = []
	var r := ceili(max_d / LIST_CELL)
	var k0 := Vector2i(floori(near.x / LIST_CELL), floori(near.z / LIST_CELL))
	# células da lista ao alcance (a lista costuma ter menos células que o quadrado do raio)
	var cells: Array = []
	if (2 * r + 1) * (2 * r + 1) > grid.size():
		for k: Vector2i in grid:
			if absi(k.x - k0.x) <= r and absi(k.y - k0.y) <= r:
				cells.append(grid[k])
	else:
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				var c: Variant = grid.get(Vector2i(k0.x + dx, k0.y + dz))
				if c != null:
					cells.append(c)
	for cell: Array in cells:
		for site: Array in cell:
			var rep: Dictionary = places[int(site[0])]
			var q: Vector3 = rep.pos
			if Vector2(q.x - near.x, q.z - near.z).length() > max_d:
				continue
			if shop_list and not _shop_open_during(int(rep.shop), t0, t1):
				continue
			if rep.has("hours") and (t0 < rep.hours.x or t1 > rep.hours.y) and rep.hours != Vector2(0.0, 24.0):
				continue
			var d := walk_len(o, rep) + absf(q.y - near.y)
			if d <= max_d:
				score.append(d + _draw(q, t0, 0) % 1000 * 0.05)
				sites.append(site)
	# seleção do melhor por vez: quase sempre o primeiro já serve
	while not sites.is_empty():
		var best := 0
		for k in range(1, sites.size()):
			if score[k] < score[best]:
				best = k
		var ids: PackedInt32Array = sites[best][1]
		var start := _draw(places[int(sites[best][0])].pos, t0, 1) % ids.size()
		for j in ids.size():
			var id := ids[(start + j) % ids.size()]
			if _is_free(id, t0 - 0.3, t1 + 0.1):
				return id
		var last := sites.size() - 1
		score[best] = score[last]
		sites[best] = sites[last]
		score.resize(last)
		sites.resize(last)
	return -1


func _is_free(id: int, t0: float, t1: float) -> bool:
	var cap := int(places[id].cap)
	var used := 0
	for w: Vector2 in _resv.get(id, []):
		for s: float in [-24.0, 0.0, 24.0]:
			if t0 < w.y + s and t1 > w.x + s:
				used += 1
	return used < cap


func _reserve(id: int, t0: float, t1: float) -> void:
	if places[id].hidden:
		return
	var arr: Array = _resv.get(id, [])
	arr.append(Vector2(t0, t1))
	_resv[id] = arr


func _shop_open_during(i: int, t0: float, t1: float) -> bool:
	var shop: Dictionary = layout.shops[i]
	return ShopLayout.is_open(shop, fposmod(t0 - 0.3, 24.0)) and ShopLayout.is_open(shop, fposmod(t1 + 0.3, 24.0)) \
		and ShopLayout.is_open(shop, fposmod((t0 + t1) * 0.5, 24.0))


# ------------------------------------------------------------------ pessoas

func _new_person(profile: String, home: int) -> Dictionary:
	var p := {"id": people.size(), "seed": _rng.randi(), "profile": profile, "home": home, "job": -1,
		"district": places[home].district, "plan": [], "bbox": Rect2()}
	p.group = p.district if p.district in Crowd.GROUPS else "princesa"
	_who = p.seed
	return p


func _shop_here(shop: Dictionary) -> bool:
	var c: Vector2 = shop.door_c
	return _here(Vector3(c.x, 0.0, c.y))


## Loja que abriu com a cidade já povoada: ninguém muda de emprego nem de caminho por causa dela.
static func _opened_late(shop: Dictionary) -> bool:
	return shop.kind in ShopLayout.STYLE


## Funcionários das lojas com interior: um por turno, morando perto.
func _staff(late: bool) -> void:
	for i in layout.shops.size():
		var shop: Dictionary = layout.shops[i]
		if not _shop_here(shop) or _opened_late(shop) != late:
			continue
		var work := _shop_place(i, "balcao", shop.work, 0)
		if work < 0:
			continue
		for sh: Vector2 in _shifts(shop):
			_deal([shop.door_c, sh.x])
			var home := _pick_home(work, STAFF_RADIUS)
			if home < 0:
				continue
			var p := _new_person("comerciario", home)
			p.job = work
			var visits: Array = [[work, sh.x, sh.y, true]]
			# depois do turno do dia, às vezes uma cerveja no botequim
			if sh.y < 20.0 and _rng.randf() < 0.3:
				_add_leisure(visits, "botequim", sh.y + 0.2, _rng.randf_range(1.0, 2.5), work)
			_finish(p, visits)


## Quem vai às lojas que abriram depois, cada um na sua hora. O primeiro ponto, diante de quem atende, fica livre.
func _shoppers() -> void:
	for i in layout.shops.size():
		var shop: Dictionary = layout.shops[i]
		if not _shop_here(shop) or not _opened_late(shop):
			continue
		var work := _shop_place(i, "balcao", shop.work, 0)
		if work < 0:
			continue
		var span := (float(shop.close_h) - float(shop.open_h) - 1.5) / SHOPPERS
		for n in SHOPPERS:
			_deal([shop.door_c, "freguesia", n])
			var home := _pick_home(work, STAFF_RADIUS)
			if home < 0:
				continue
			var p := _new_person("em_casa", home)
			var t := float(shop.open_h) + 0.4 + (n + _rng.randf() * 0.4) * span
			var dur := _rng.randf_range(0.7, 0.95) * minf(span, 1.4)
			var visits: Array = []
			for k in range(1, (shop.spots as Array).size()):
				var id := _shop_place(i, "cliente", shop.spots[k], k)
				if id >= 0 and _is_free(id, t - 0.3, t + dur + 0.1):
					visits.append([id, t, t + dur, false])
					break
			_finish(p, visits)


## Quem trabalha na rua, à vista: um por turno em cada posto, com a roupa do ofício. Do posto, vai para casa.
func _post_staff() -> void:
	for i in layout.work_posts.size():
		var post: Dictionary = layout.work_posts[i]
		if not _here(post.pos):
			continue
		var work := _add_place("posto:%d" % i, {"kind": "posto", "pos": post.pos, "yaw": post.yaw, "pose": post.pose, "hidden": false,
			"district": post.district, "outdoor": not post.covered, "post": i})
		if work < 0:
			continue
		for sh: Vector2 in post.shifts:
			_deal([post.pos, sh.x])
			var home := _pick_home(work, STAFF_RADIUS)
			if home < 0:
				continue
			var p := _new_person("oficio", home)
			p.job = work
			p.trade = post.trade
			_finish(p, [[work, sh.x, sh.y, true]])


## Turnos (horas absolutas; o fim pode passar de 24): chega logo depois de abrir e sai pouco
## antes de fechar, para não ficar preso atrás da porta de aço.
func _shifts(shop: Dictionary) -> Array[Vector2]:
	if shop.get("always", false):
		return [Vector2(6.0, 14.0), Vector2(14.0, 22.0), Vector2(22.0, 30.0)]
	var o := float(shop.open_h) + 0.05
	var c := float(shop.close_h) - 0.1
	if c <= o:
		c += 24.0
	if c - o <= 9.5:
		return [Vector2(o, c)]
	var mid := snappedf((o + c) * 0.5, 0.5)
	return [Vector2(o, mid), Vector2(mid, c)]


## Donos de birosca na comunidade: atendem na porta de casa.
func _birosca_owners() -> void:
	var fav := layout.favela
	if fav == null:
		return
	for hi in fav.houses.size():
		var h: Dictionary = fav.houses[hi]
		if String(h.get("shop", "")) == "" or String(h.special_id) != "":
			continue
		var home := _home_place("casa:%d" % hi)
		if home < 0:
			continue
		_deal(["birosca", hi])
		var door: Dictionary = places[home]
		# na porta, de costas para a casa (de frente para o caminho)
		var counter := _add_place("birosca:%d" % hi, {"kind": "banco", "pos": door.pos, "yaw": fposmod(float(door.yaw) + PI, TAU),
			"pose": "arms_crossed", "hidden": false, "node": door.node, "district": "sabia", "outdoor": false})
		var p := _new_person("biroscas", home)
		p.job = counter
		var o := snappedf(_rng.randf_range(7.5, 9.5), 0.25)
		_finish(p, [[counter, o, o + _rng.randf_range(9.0, 12.0), true]])


## Demais moradores: trabalhadores, estudantes, aposentados, quem fica em casa, ambulantes e
## quem trabalha à noite.
func _residents() -> void:
	for n in int(_reg.data.get("residents", RESIDENTS)):
		_deal([n])
		var home := _pick_home()
		if home < 0:
			continue
		var roll := _rng.randf()
		var profile := "noturno"
		if roll < 0.40:
			profile = "trabalhador"
		elif roll < 0.52:
			profile = "estudante"
		elif roll < 0.67:
			profile = "aposentado"
		elif roll < 0.87:
			profile = "em_casa"
		elif roll < 0.94:
			profile = "ambulante"
		var p := _new_person(profile, home)
		var hill: bool = p.district == "sabia"
		var visits: Array = []
		match profile:
			"trabalhador":
				var start := snappedf(_rng.randf_range(7.0, 9.5), 0.25)
				var job := _pick_job(home, start, hill)
				if job < 0:
					_finish(p, visits)
					continue
				p.job = job
				if _rng.randf() < 0.3:
					# pão e café antes do trabalho, com tempo de chegar
					var dur := _rng.randf_range(0.15, 0.3)
					_add_leisure(visits, "padaria", start - travel_h(home, job) - dur - 0.15, dur, home)
				if places[job].kind == "ponto":
					_bus_trip(visits, job, start, start + 9.0)
				elif _rng.randf() < 0.22:
					# almoço no botequim perto do trabalho
					visits.append([job, start, start + 4.0, true])
					_add_leisure(visits, "botequim", start + 4.1, _rng.randf_range(0.6, 0.9), job)
					visits.append([job, start + 5.1, start + 9.0, true])
				else:
					visits.append([job, start, start + 9.0, true])
				var after := start + 9.0 + 0.2
				var r2 := _rng.randf()
				if r2 < 0.34:
					# a saideira: direto do trabalho ou depois de passar em casa
					_add_leisure(visits, "botequim", after + _rng.randf_range(0.0, 2.0), _rng.randf_range(1.5, 3.5), home)
				elif r2 < 0.42:
					_add_leisure(visits, "morro" if hill else "praca", after, _rng.randf_range(0.6, 1.5), home)
				elif r2 < 0.52 and after < 18.0:
					_add_leisure(visits, "praia", after, _rng.randf_range(0.8, 1.6), home)
			"estudante":
				var s0 := (6.75 if _rng.randf() < 0.6 else 12.25) + _rng.randf_range(-0.4, 0.4)
				var stop := _pick_free("ponto", home, s0, s0 + BUS_WAIT[1], HILL_STOP_RADIUS if hill else -1.0)
				if stop >= 0:
					p.job = stop
					_bus_trip(visits, stop, s0, s0 + 5.5)
				if _rng.randf() < 0.45:
					var where: String = ["praia", "praca", "morro" if hill else "praca", "quiosque"][_rng.randi() % 4]
					_add_leisure(visits, where, s0 + 6.2, _rng.randf_range(1.0, 2.5), home)
				if _rng.randf() < 0.3:
					_add_leisure(visits, "botequim", _rng.randf_range(20.0, 22.0), _rng.randf_range(1.5, 3.0), home)
			"aposentado":
				_add_leisure(visits, "padaria", _rng.randf_range(6.3, 7.6), _rng.randf_range(0.2, 0.45), home)
				_add_leisure(visits, "morro" if hill else "praca", _rng.randf_range(8.5, 9.5), _rng.randf_range(1.0, 2.2), home)
				if _rng.randf() < 0.35:
					_add_leisure(visits, "farmacia", _rng.randf_range(11.5, 12.5), 0.2, home)
				var r3 := _rng.randf()
				if r3 < 0.35:
					_add_leisure(visits, "praia", _rng.randf_range(15.5, 16.5), _rng.randf_range(1.0, 1.8), home)
				elif r3 < 0.65:
					_add_leisure(visits, "botequim", _rng.randf_range(16.5, 18.0), _rng.randf_range(1.0, 2.0), home)
			"em_casa":
				if _rng.randf() < 0.55:
					_add_leisure(visits, "padaria", _rng.randf_range(6.8, 9.0), _rng.randf_range(0.15, 0.35), home)
				if _rng.randf() < 0.3:
					_add_leisure(visits, "farmacia", _rng.randf_range(9.5, 17.0), _rng.randf_range(0.15, 0.3), home)
				if _rng.randf() < 0.45:
					var where: String = "morro" if hill and _rng.randf() < 0.6 else ["praca", "praia", "quiosque"][_rng.randi() % 3]
					_add_leisure(visits, where, _rng.randf_range(14.5, 17.0), _rng.randf_range(1.0, 2.0), home)
				if _rng.randf() < 0.35:
					_add_leisure(visits, "botequim", _rng.randf_range(19.0, 21.5), _rng.randf_range(1.5, 3.0), home)
			"ambulante":
				# vende na areia e no calçadão, de ponto em ponto
				var t := _rng.randf_range(8.5, 10.0)
				for k in 4:
					_add_leisure(visits, "praia" if k % 2 == 0 else "quiosque", t, _rng.randf_range(1.0, 1.8), home, 700.0)
					t += 2.2
			"noturno":
				var s0 := _rng.randf_range(18.0, 19.5)
				var stop := _pick_free("ponto", home, s0, s0 + BUS_WAIT[1], HILL_STOP_RADIUS if hill else -1.0)
				if stop >= 0:
					p.job = stop
					_bus_trip(visits, stop, s0, s0 + 11.0)
				if _rng.randf() < 0.5:
					_add_leisure(visits, "padaria", 15.5, 0.25, home)
		_finish(p, visits)


## Trabalho: escritório ou loja de rua a até JOB_RADIUS m a pé; senão, ônibus para outro bairro.
func _pick_job(home: int, start: float, hill: bool) -> int:
	var h: Dictionary = places[home]
	var hp: Vector3 = h.pos
	var cands: Array = []
	for w: Array in _workplaces:
		var wp: Vector3 = w[1]
		if absf(wp.x - hp.x) < JOB_RADIUS and absf(wp.z - hp.z) < JOB_RADIUS and _walk_to_point(h, wp) < JOB_RADIUS:
			cands.append(w)
	if not cands.is_empty() and _rng.randf() < 0.72:
		var w: Array = cands[_rng.randi() % cands.size()]
		var li := int(String(w[0]).split(":")[1])
		var door := _lot_door(li)
		if not door.is_empty():
			var id := _add_place("trabalho:%d" % li, {"kind": "porta", "pos": door[0], "yaw": door[1], "hidden": true,
				"work": true, "district": String(layout.lots[li].district)})
			if id >= 0:
				return id
	return _pick_free("ponto", home, start, start + BUS_WAIT[1], HILL_STOP_RADIUS if hill else -1.0)


## Ida de ônibus: espera no ponto, embarca (some) e volta no fim do dia pelo mesmo ponto. A espera é a de quem não
## vê passar ônibus nenhum; se um para ali antes, sobe nele (CityRoutine.board).
func _bus_trip(visits: Array, stop: int, t_out: float, t_back: float) -> void:
	var away := _away_place(stop)
	var wait := _rng.randf_range(BUS_WAIT[0], BUS_WAIT[1])
	var spot := _spot_to_alight(stop, t_back)
	for i in 10:
		if spot >= 0:
			break
		t_back += 0.12                       # ponto cheio: volta no ônibus seguinte
		spot = _spot_to_alight(stop, t_back)
	visits.append([stop, t_out, t_out + wait, true])
	visits.append([away, t_out + wait + 0.01, t_back, true])
	visits.append([spot if spot >= 0 else stop, t_back, t_back + 0.06, true])


## Lugar para descer do ônibus às `t`, no mesmo ponto: outro, se nesse houver gente esperando (-1: todos têm gente).
func _spot_to_alight(stop: int, t: float) -> int:
	var ids: PackedInt32Array = _sites["ponto:%d" % int(places[stop].stop)][1]
	var first := ids.find(stop)
	for j in ids.size():
		var id := ids[(first + j) % ids.size()]
		if _is_free(id, t - 0.03, t + 0.1):
			return id
	return -1


## Lugar invisível "fora do bairro" ligado a um ponto de ônibus (some no ponto e volta por ele).
func _away_place(stop: int) -> int:
	var s: Dictionary = places[stop]
	return _add_place("fora:%d" % stop, {"kind": "porta", "pos": s.pos, "yaw": s.yaw, "hidden": true, "node": s.node,
		"district": s.district, "stop": s.stop})


## Programa de lazer ou compra: escolhe um lugar livre do tipo pedido e o põe na agenda (a reserva
## só é feita em _finish, com as horas reais de chegada e saída).
func _add_leisure(visits: Array, what: String, t0: float, dur: float, origin: int,
		max_d: float = -1.0) -> void:
	var id := _pick_free(what, origin, t0, t0 + dur, max_d)
	if id >= 0:
		visits.append([id, t0, t0 + dur, false])


## Monta o plano do dia a partir das visitas [lugar, início, fim, fixa] (horas absolutas):
## sai de casa a tempo de chegar, fica, vai ao próximo (passando em casa se der tempo) e volta.
## Compromissos fixos (trabalho, ônibus) atrasam se o anterior passou da hora; programas de lazer
## que não cabem mais (ou cujo lugar já está ocupado na hora real) são descartados.
func _finish(p: Dictionary, visits: Array) -> void:
	visits.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) < float(b[1]))
	var home := int(p.home)
	var raw: Array = []
	var cur := home
	var t := -INF
	var day_start := INF
	for v: Array in visits:
		var place := int(v[0])
		var fixed := bool(v[3])
		if place == cur:
			# já está lá: fica mais, se o lugar (um banco, a mesa) não for de outra pessoa depois
			if not raw.is_empty():
				var last: Array = raw[raw.size() - 1]
				var until := float(v[2])
				var from := float(last[1])
				if until > from and (places[place].hidden or fixed or _is_free(place, from + 0.1, until + 0.1)):
					last[1] = until
					_reserve(place, from + 0.1, until + 0.1)
					t = until
			continue
		# entre um programa e outro, se der tempo, passa em casa
		if cur != home:
			var back := travel_h(cur, home)
			if float(v[1]) - t > back + travel_h(home, place) + 0.5:
				raw.append([t, t + back, INDO, home, cur])
				cur = home
				t += back
		var dt := travel_h(cur, place)
		var leave := float(v[1]) - dt
		if t != -INF:
			leave = maxf(leave, t)
		var arrive := leave + dt
		var end := maxf(float(v[2]), arrive + minf(0.25, float(v[2]) - float(v[1])))
		if not fixed:
			end = float(v[2])
			if end - arrive < 0.08 or not _is_free(place, arrive - 0.1, end + 0.1):
				continue
		if is_inf(day_start):
			day_start = leave
		elif leave > t:
			# espera onde está até a hora de sair; se o lugar (um banco, a mesa) já é de outra
			# pessoa a partir de agora, sai já e vai devagar
			if cur != home and not _is_free(cur, t + 0.1, leave):
				leave = t
			elif leave - t > 0.01:
				raw.append([t, leave, EM, cur, -1])
				_reserve(cur, t, leave)
			else:
				raw[raw.size() - 1][1] = leave
		raw.append([leave, arrive, INDO, place, cur])
		raw.append([arrive, end, EM, place, -1])
		_reserve(place, arrive - 0.1, end + 0.1)
		cur = place
		t = end
	if raw.is_empty():
		# dia inteiro em casa (de madrugada a madrugada)
		p.plan = [[DAY0, DAY0 + 24.0, EM, home, -1, DAY0, DAY0 + 24.0, 0.0]]
	else:
		var back := travel_h(cur, home)
		raw.append([t, t + back, INDO, home, cur])
		var day_end := day_start + 24.0
		if t + back < day_end:
			raw.append([t + back, day_end, EM, home, -1])
		p.plan = _wrap(raw, day_end)
	_bbox(p)
	people.append(p)


## Corta o dia [início, fim) em pedaços dentro de [DAY0, DAY0 + 24).
func _wrap(raw: Array, day_end: float) -> Array:
	var out: Array = []
	for s: Array in raw:
		var a := float(s[0])
		var b := minf(float(s[1]), day_end)
		if b <= a:
			continue
		for shift: float in [-48.0, -24.0, 0.0, 24.0, 48.0]:
			var a2 := maxf(a + shift, DAY0)
			var b2 := minf(b + shift, DAY0 + 24.0)
			if b2 > a2 + 0.0001:
				out.append([a2, b2, s[2], s[3], s[4], a, float(s[1]), shift])
	out.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	# costura: pedaços vizinhos encostam exatamente (sem frestas de arredondamento)
	for i in range(1, out.size()):
		out[i][0] = out[i - 1][1]
	return out


## Retângulo (xz) com todos os lugares do morador: quem está longe dele não precisa ser avaliado.
func _bbox(p: Dictionary) -> void:
	var r := Rect2()
	var first := true
	for seg: Array in p.plan:
		for id: int in [int(seg[3]), int(seg[4])]:
			if id < 0:
				continue
			var q: Vector3 = places[id].pos
			if first:
				r = Rect2(q.x, q.z, 0.0, 0.0)
				first = false
			else:
				r = r.expand(Vector2(q.x, q.z))
	p.bbox = r
