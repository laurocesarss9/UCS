class_name TerrainField
extends RefCounted
## Campo de altura determinístico do mapa. Fonte única para a malha do terreno,
## a colisão, o posicionamento de objetos e o minimapa.
##
## altura = base (praia/mar/baía) + morros × (1 − aplainamento urbano)
##          → platôs (lotes especiais, cortes na rocha) → cortes de caminhos (becos/escadarias)

const BUCKET := 32.0
## Nível do terreno sob a cidade aplainada (abaixo do asfalto, evita z-fighting).
const FLAT_LEVEL := -0.15
const NOWHERE: Array = []                        # balde sem morro nenhum


class Hill:
	var id := ""
	var name := ""
	var cx := 0.0
	var cz := 0.0
	var radius := 100.0
	var reach := 100.0       ## até onde ele chega, com a irregularidade do contorno
	var height := 50.0
	var power := 1.6
	var noise := 0.05
	var cliff_x := 0.0
	var cliff_z := 0.0
	var cliff_strength := 0.0
	var rock_from := 2.0  ## fração da altura a partir da qual a rocha aparece (>1 = nunca)
	var detail := 1.0


## Retângulo com transição suave (aplainamento urbano ou platô de um lote).
class Zone:
	var x0 := 0.0
	var z0 := 0.0
	var x1 := 0.0
	var z1 := 0.0
	var blend := 3.0
	var level := 0.0
	var face := 0              # corte na rocha: o lado que fica a prumo (−1 norte, +1 sul), sem transição; 0 = nenhum
	var mouth: Array = []      # a boca do túnel nesse paredão: [de x, até x, altura de cima dela]

	func weight(x: float, z: float) -> float:
		if face < 0 and z < z0 or face > 0 and z > z1:
			return 0.0
		var dx := maxf(maxf(x0 - x, x - x1), 0.0)
		var dz := maxf(maxf(z0 - z, z - z1), 0.0)
		var d := sqrt(dx * dx + dz * dz)
		if d >= blend:
			return 0.0
		var t := d / blend
		return 1.0 - t * t * (3.0 - 2.0 * t)


## Trecho de caminho escavado/aterrado no morro.
class Carve:
	var path := 0
	var ax := 0.0
	var az := 0.0
	var bx := 0.0
	var bz := 0.0
	var ha := 0.0
	var hb := 0.0
	var half := 1.5
	var blend := 2.0


## Quanto o relevo fica abaixo do piso dos caminhos, para não aparecer por cima dele.
const DIP := 0.08
## Malha do relevo na comunidade (m), a mesma em todos os perfis: casas, escadas e gente dependem dela.
const FINE_STEP := 2.0
## Quanto a margem da baía foge, no máximo, da linha traçada no mapa (m).
const BAY_NOISE := 6.0

var water_level := -1.0
var hills: Array[Hill] = []
var sand_z := 230.0
var beach_top := -0.3
var shore_base := 290.0
var shore_curve := 18.0
var shore_half := 600.0
var seabed_slope := 0.07
var seabed_min := -9.0
## A baía a leste do porto: a água fica a leste da margem (ver bay_x). No cais (`quay`, trecho em z) a margem é a prumo.
var bay := PackedVector2Array()                  # (z, x), do norte para o sul
var quay := Vector2.ZERO
var bay_depth := -6.0

var _noise := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _flats: Array[Zone] = []
var _pads: Array[Zone] = []
var _carves: Array[Carve] = []
var _bay_from := INF                             # a oeste deste x não há margem da baía
var _hill_buckets: Dictionary = {}               # balde → os morros que chegam até ele, na ordem de `hills`
var _flat_buckets: Dictionary = {}
var _pad_buckets: Dictionary = {}
var _carve_buckets: Dictionary = {}


func setup(seed_value: int, data: Dictionary) -> void:
	_noise.seed = seed_value
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0 / 95.0
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = 3
	_detail.seed = seed_value + 7
	_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_detail.frequency = 1.0 / 23.0
	water_level = float(data.get("water_level", -1.0))
	var coast: Dictionary = data.get("coast", {})
	sand_z = float(coast.get("calcadao_z", [220, 230])[1])
	beach_top = float(coast.get("beach_top", -0.3))
	shore_base = float(coast.get("shore_base", 290.0))
	shore_curve = float(coast.get("shore_curve", 18.0))
	shore_half = float(coast.get("shore_half", 600.0))


func add_bay(d: Dictionary) -> void:
	for p: Array in d.shore:
		bay.append(Vector2(float(p[0]), float(p[1])))
		_bay_from = minf(_bay_from, float(p[1]) - BAY_NOISE)
	quay = Vector2(float(d.quay[0]), float(d.quay[1]))
	bay_depth = float(d.get("depth", bay_depth))


func add_hills(list: Array) -> void:
	for hd: Dictionary in list:
		var h := Hill.new()
		h.id = hd.get("id", "")
		h.name = hd.get("name", "")
		var c: Array = hd.get("center", [0, 0])
		h.cx = float(c[0])
		h.cz = float(c[1])
		h.radius = float(hd.get("radius", 100))
		h.height = float(hd.get("height", 50))
		h.power = float(hd.get("power", 1.6))
		h.noise = float(hd.get("noise", 0.05))
		h.detail = float(hd.get("detail", 1.0))
		h.rock_from = float(hd.get("rock_from", 2.0))
		var cd: Array = hd.get("cliff_dir", [0, 0])
		var cv := Vector2(float(cd[0]), float(cd[1]))
		if cv.length() > 0.001:
			cv = cv.normalized()
		h.cliff_x = cv.x
		h.cliff_z = cv.y
		h.cliff_strength = float(hd.get("cliff_strength", 0.0))
		h.reach = h.radius * (1.0 + h.noise * 1.2)
		hills.append(h)
		var a := _bucket_key(h.cx - h.reach, h.cz - h.reach)
		var b := _bucket_key(h.cx + h.reach, h.cz + h.reach)
		for bx in range(a.x, b.x + 1):
			for bz in range(a.y, b.y + 1):
				var k := Vector2i(bx, bz)
				if not _hill_buckets.has(k):
					_hill_buckets[k] = []
				(_hill_buckets[k] as Array).append(h)


# --- Componentes -------------------------------------------------------------------------

func shore_z(x: float) -> float:
	var u := x / shore_half
	return shore_base + shore_curve * u * u


## A margem da baía neste z (INF: não há baía): reta no cais e irregular no resto.
func bay_x(z: float) -> float:
	if bay.is_empty():
		return INF
	var i := 1
	while i < bay.size() - 1 and z > bay[i].x:
		i += 1
	var x := remap(clampf(z, bay[i - 1].x, bay[i].x), bay[i - 1].x, bay[i].x, bay[i - 1].y, bay[i].y)
	return x + _detail.get_noise_2d(z, 900.0) * BAY_NOISE * smoothstep(quay.y + 4.0, quay.y + 40.0, z)


func base_height(x: float, z: float) -> float:
	var out := 0.0
	if z > sand_z:
		var sz := shore_z(x)
		if z <= sz:
			var t := (z - sand_z) / maxf(sz - sand_z, 1.0)
			out = lerpf(beach_top, water_level - 0.05, pow(t, 1.15))
		else:
			out = maxf(water_level - 0.05 - (z - sz) * seabed_slope, seabed_min)
	if x > _bay_from - 4.0:
		var d := x - bay_x(z)
		if d > -4.0:
			var bed := -(d + 4.0) * 1.5 if z < quay.y else -(d + 3.0) * 0.35
			out = minf(out, maxf(bed, bay_depth))
	return out


## Altura dos morros (sem aplainamento). Retorna também, via out_hill, o índice do morro dominante.
func hill_height(x: float, z: float) -> float:
	var best := 0.0
	for h: Hill in _hill_buckets.get(_bucket_key(x, z), NOWHERE):
		var v := single_hill(h, x, z)
		if v > best:
			best = v
	return best


func dominant_hill(x: float, z: float) -> Hill:
	var best := 0.0
	var found: Hill = null
	for h: Hill in _hill_buckets.get(_bucket_key(x, z), NOWHERE):
		var v := single_hill(h, x, z)
		if v > best:
			best = v
			found = h
	return found


func single_hill(h: Hill, x: float, z: float) -> float:
	var dx := x - h.cx
	var dz := z - h.cz
	var d2 := dx * dx + dz * dz
	if d2 > h.reach * h.reach:
		return 0.0
	var d := sqrt(d2)
	var k := 1.0
	if h.cliff_strength > 0.0 and d > 0.001:
		var c := (dx * h.cliff_x + dz * h.cliff_z) / d
		if c > 0.0:
			k += h.cliff_strength * c * c
	var t := d * k / h.radius + h.noise * _noise.get_noise_2d(x, z)
	if t >= 1.0:
		return 0.0
	t = maxf(t, 0.0)
	var s := t * t * (3.0 - 2.0 * t)
	var v := h.height * pow(1.0 - s, h.power)
	# micro-relevo só onde o morro já tem altura (a cidade continua plana)
	v += _detail.get_noise_2d(x, z) * 1.3 * h.detail * clampf(v / 6.0, 0.0, 1.0)
	return maxf(v, 0.0)


func flat_factor(x: float, z: float) -> float:
	var list: Variant = _flat_buckets.get(_bucket_key(x, z))
	if list == null:
		return 0.0
	var f := 0.0
	for i: int in list:
		f = maxf(f, _flats[i].weight(x, z))
		if f >= 1.0:
			return 1.0
	return f


## Altura sem os cortes de caminhos (usada para traçar o perfil dos próprios caminhos). `skip` = platô a ignorar: é o
## morro atrás de um paredão (ver cuts).
func height_no_carve(x: float, z: float, skip: int = -1) -> float:
	var h := base_height(x, z)
	var f := flat_factor(x, z)
	h += (hill_height(x, z) * (1.0 - f) if f < 1.0 else 0.0) + FLAT_LEVEL * f
	var plist: Variant = _pad_buckets.get(_bucket_key(x, z))
	if plist != null:
		for i: int in plist:
			var w := _pads[i].weight(x, z) if i != skip else 0.0
			if w > 0.0:
				h = lerpf(h, _pads[i].level, w)
	return h


## O relevo com os caminhos abertos nele. De cada caminho vale o trecho mais perto (o seguinte, morro acima, já é mais alto e
## soterraria este); entre caminhos vizinhos, conta mais o mais perto; e nada cobre o leito de nenhum deles.
func height(x: float, z: float) -> float:
	var h := height_no_carve(x, z)
	var clist: Variant = _carve_buckets.get(_bucket_key(x, z))
	if clist == null:
		return h
	var near := {}                               # caminho → [distância ao meio dele, altura, corte]
	for i: int in clist:
		var c := _carves[i]
		var abx := c.bx - c.ax
		var abz := c.bz - c.az
		var len2 := abx * abx + abz * abz
		var t := 0.0
		if len2 > 0.0001:
			t = clampf(((x - c.ax) * abx + (z - c.az) * abz) / len2, 0.0, 1.0)
		var px := c.ax + abx * t - x
		var pz := c.az + abz * t - z
		var d := sqrt(px * px + pz * pz)
		if d < c.half + c.blend and (not near.has(c.path) or d < float(near[c.path][0])):
			near[c.path] = [d, lerpf(c.ha, c.hb, t) - DIP, c]
	if near.is_empty():
		return h
	var most := 0.0
	var sum := 0.0
	var level := 0.0
	var top := INF
	for id: int in near:
		var d: float = near[id][0]
		var c: Carve = near[id][2]
		var u := clampf((d - c.half) / c.blend, 0.0, 1.0)
		var w := 1.0 - u * u * (3.0 - 2.0 * u)
		var k := w / pow(d + 0.3, 3.0)
		most = maxf(most, w)
		sum += k
		level += k * float(near[id][1])
		if d < c.half:
			top = minf(top, near[id][1])
	return minf(lerpf(h, level / sum, most) if sum > 0.0 else h, top)


## Onde se pisa na comunidade: a altura do relevo em triângulos, como TerrainBuilder o monta.
func ground_height(x: float, z: float) -> float:
	var i := floorf(x / FINE_STEP) * FINE_STEP
	var j := floorf(z / FINE_STEP) * FINE_STEP
	var u := (x - i) / FINE_STEP
	var v := (z - j) / FINE_STEP
	var b := height(i + FINE_STEP, j)
	var c := height(i, j + FINE_STEP)
	if u + v <= 1.0:
		var a := height(i, j)
		return a + (b - a) * u + (c - a) * v
	var d := height(i + FINE_STEP, j + FINE_STEP)
	return d + (c - d) * (1.0 - u) + (b - d) * (1.0 - v)


func normal(x: float, z: float, e: float = 1.0) -> Vector3:
	var hx := height(x - e, z) - height(x + e, z)
	var hz := height(x, z - e) - height(x, z + e)
	return Vector3(hx, 2.0 * e, hz).normalized()


func is_water(x: float, z: float) -> bool:
	return height(x, z) < water_level - 0.02


## Quantidade de rocha forçada (cume de granito) — usada na cor do terreno.
func rock_amount(x: float, z: float) -> float:
	var r := 0.0
	for h: Hill in _hill_buckets.get(_bucket_key(x, z), NOWHERE):
		if h.rock_from > 1.0:
			continue
		var v := single_hill(h, x, z)
		if v <= 0.0:
			continue
		var frac := v / h.height
		r = maxf(r, smoothstep(h.rock_from, h.rock_from + 0.12, frac))
	return r


# --- Registro de zonas -------------------------------------------------------------------

func add_flat(rect: Rect2, blend: float) -> void:
	var z := Zone.new()
	z.x0 = rect.position.x
	z.z0 = rect.position.y
	z.x1 = rect.end.x
	z.z1 = rect.end.y
	z.blend = blend
	_flats.append(z)
	_register(_flat_buckets, rect.grow(blend), _flats.size() - 1)


## Platô no nível `level` (lotes especiais com interior). Retorna o nível usado.
func add_pad(rect: Rect2, level: float, blend: float) -> float:
	var z := Zone.new()
	z.x0 = rect.position.x
	z.z0 = rect.position.y
	z.x1 = rect.end.x
	z.z1 = rect.end.y
	z.blend = blend
	z.level = level
	_pads.append(z)
	_register(_pad_buckets, rect.grow(blend), _pads.size() - 1)
	return level


## Corte na rocha: um platô com um lado a prumo ("n" ou "s"), onde o morro continua inteiro por trás. É por esse
## paredão que um túnel entra (`mouth`).
func add_cut(rect: Rect2, level: float, blend: float, face: String, mouth: Array) -> void:
	add_pad(rect, level, blend)
	var z := _pads[_pads.size() - 1]
	z.face = {"n": -1, "s": 1}[face]
	z.mouth = mouth


## Os cortes na rocha: {pad, rect (com a transição), z do paredão, face, mouth}.
func cuts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in _pads.size():
		var p := _pads[i]
		if p.face != 0:
			out.append({"pad": i, "rect": Rect2(p.x0 - p.blend, p.z0, p.x1 - p.x0 + p.blend * 2.0, p.z1 - p.z0),
				"z": p.z0 if p.face < 0 else p.z1, "face": p.face, "mouth": p.mouth})
	return out


## Abre no relevo um trecho do caminho `path`: plano até `half` metros do meio dele, e emendando com o morro em mais `blend`.
func add_carve(path: int, a: Vector3, b: Vector3, half: float, blend: float) -> void:
	var c := Carve.new()
	c.path = path
	c.ax = a.x
	c.az = a.z
	c.bx = b.x
	c.bz = b.z
	c.ha = a.y
	c.hb = b.y
	c.half = half
	c.blend = blend
	_carves.append(c)
	var r := Rect2(Vector2(minf(a.x, b.x), minf(a.z, b.z)), Vector2(absf(b.x - a.x), absf(b.z - a.z)))
	_register(_carve_buckets, r.grow(half + blend), _carves.size() - 1)


func _bucket_key(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / BUCKET), floori(z / BUCKET))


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
