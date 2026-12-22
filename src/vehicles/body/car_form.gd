class_name CarForm
extends RefCounted
## Forma de um veículo descrita por poucas curvas (data/vehicles/modelos.json, campo "form"): cintura,
## soleira, seção da lateral, planta, teto. Dela saem as superfícies contínuas que a lataria, os faróis e
## os frisos amostram com a finura que cada nível de detalhe pede.
##
## Eixos do carro: −Z frente, +X direita, +Y para cima, origem no chão sob o centro. Só a metade direita
## (x ≥ 0) é descrita; CarShell espelha.
##
## O contorno (meia volta) é percorrido por `s`, de 0 a 3: 0 = centro da frente, 1 = fim do canto
## dianteiro, 1..2 = lateral, 2 = começo do canto traseiro, 3 = centro da traseira.

## Curva suave por pontos [x, y] (cúbica monótona: não ondula entre os pontos), em tabela.
class Profile:
	const SAMPLES := 72
	var _x0 := 0.0
	var _span := 1.0
	var _v := PackedFloat32Array()

	func _init(points: Array) -> void:
		var n := points.size()
		var xs := PackedFloat64Array()
		var ys := PackedFloat64Array()
		for p: Array in points:
			xs.append(float(p[0]))
			ys.append(float(p[1]))
		_x0 = xs[0]
		_span = maxf(xs[n - 1] - xs[0], 0.0001)
		var d := PackedFloat64Array()
		for i in n - 1:
			d.append((ys[i + 1] - ys[i]) / maxf(xs[i + 1] - xs[i], 0.0001))
		var m := PackedFloat64Array()
		m.resize(n)
		for i in n:
			if n == 1:
				m[i] = 0.0
			elif i == 0:
				m[i] = d[0]
			elif i == n - 1:
				m[i] = d[n - 2]
			else:
				m[i] = 0.0 if d[i - 1] * d[i] <= 0.0 else 2.0 * d[i - 1] * d[i] / (d[i - 1] + d[i])
		_v.resize(SAMPLES + 1)
		var k := 0
		for j in SAMPLES + 1:
			var x := _x0 + _span * j / SAMPLES
			while k < n - 2 and x > xs[k + 1]:
				k += 1
			if n == 1:
				_v[j] = ys[0]
				continue
			var h := xs[k + 1] - xs[k]
			var t := clampf((x - xs[k]) / maxf(h, 0.0001), 0.0, 1.0)
			var t2 := t * t
			var t3 := t2 * t
			_v[j] = ys[k] * (2.0 * t3 - 3.0 * t2 + 1.0) + m[k] * h * (t3 - 2.0 * t2 + t) \
				+ ys[k + 1] * (3.0 * t2 - 2.0 * t3) + m[k + 1] * h * (t3 - t2)

	func at(x: float) -> float:
		var u := clampf((x - _x0) / _span, 0.0, 1.0) * SAMPLES
		var i := mini(int(u), SAMPLES - 1)
		return lerpf(_v[i], _v[i + 1], u - i)


var length := 4.4
var width := 1.76
var axles := PackedFloat32Array([-1.35, 1.25])     # z dos eixos, da frente para trás
var track := 1.5                                    # distância entre os centros das rodas de um eixo
var wheel_r := 0.31
var wheel_w := 0.2
var arch_r := 0.37
var flare := 0.02                                   # quanto o para-lama salta em volta da roda
var belt: Profile
var sill: Profile
var section: Profile          # recuo da lateral pela altura: 0 = soleira, 1 = cintura
var plan: Profile             # recuo da lateral ao longo do comprimento
var nose: Profile             # recuo da frente pela altura
var tail: Profile             # recuo da traseira pela altura
var front_depth := 0.45       # comprimento do canto dianteiro
var front_power := 2.6        # 2 = elipse; maior = mais quadrado
var rear_depth := 0.35
var rear_power := 3.0
var hood_s := 0.62            # onde o capô vira a quina (s do contorno)
var deck_s := 0.66
var hood_crown := 0.05
var deck_crown := 0.03
var cowl := Vector2(-0.95, -0.66)        # base do para-brisa: z no centro e no canto
var header := Vector2(-0.2, 0.1)         # topo do para-brisa: z no centro e recuo no canto
var back := Vector2(1.6, 1.44)           # base do vidro traseiro: z no centro e no canto
var back_header := Vector2(1.05, 0.08)   # topo do vidro traseiro: z no centro e avanço no canto
var roof: Profile
var roof_half: Profile
var roof_drop := 0.055
var shelf := 0.045            # entre a cintura e o vidro
var pillar := 0.075           # largura da coluna dianteira
var windows: Array = []       # [base z, topo z] de cada borda de vidro lateral, aos pares
var doors := PackedFloat32Array()        # z das folgas das portas: frente, meio, fim

# Carroceria de parede alta (ônibus), campo "tall": ver wall() e TallBody.
var tall := false
var glass_y := 2.5                       # onde acabam as janelas
var shield_y := 2.42                     # e o para-brisa
var cove_y := 2.7                        # onde a parede começa a virar teto
var lean := Vector3(0.1, 0.03, 0.04)     # quanto a frente, a lateral e a traseira caem para dentro até ali
var reach := Vector2(0.45, 0.35)         # e quanto a frente e a traseira recuam até o teto
var panes: Array[Vector2] = []           # janelas da lateral: z da frente e de trás
var gates: Array[Vector2] = []           # vãos de porta, só na direita

var z_front := -2.2
var z_rear := 2.2
var z_side0 := -1.75          # onde a lateral começa e termina
var z_side1 := 1.85


func _init(f: Dictionary) -> void:
	length = float(f.length)
	width = float(f.width)
	z_front = -length * 0.5
	z_rear = length * 0.5
	axles = PackedFloat32Array(f.axles)
	track = float(f.track)
	wheel_r = float(f.wheel[0])
	wheel_w = float(f.wheel[1])
	arch_r = float(f.arch)
	flare = float(f.get("flare", flare))
	belt = Profile.new(f.belt)
	sill = Profile.new(f.sill)
	section = Profile.new(f.section)
	plan = Profile.new(f.plan)
	nose = Profile.new(f.front.profile)
	tail = Profile.new(f.rear.profile)
	front_depth = float(f.front.depth)
	front_power = float(f.front.power)
	rear_depth = float(f.rear.depth)
	rear_power = float(f.rear.power)
	hood_s = float(f.front.get("lid", hood_s))
	deck_s = float(f.rear.get("lid", deck_s))
	hood_crown = float(f.get("hood_crown", hood_crown))
	deck_crown = float(f.get("deck_crown", deck_crown))
	cowl = Util.vec2(f.get("cowl", cowl))
	header = Util.vec2(f.get("header", header))
	back = Util.vec2(f.get("back", back))
	back_header = Util.vec2(f.get("back_header", back_header))
	roof = Profile.new(f.roof)
	roof_half = Profile.new(f.roof_half)
	roof_drop = float(f.get("roof_drop", roof_drop))
	shelf = float(f.get("shelf", shelf))
	pillar = float(f.get("pillar", pillar))
	windows = f.get("windows", [])
	doors = PackedFloat32Array(f.get("doors", []))
	# o canto acaba antes da caixa de roda: a borda do para-lama precisa de colunas da lateral para se apoiar
	front_depth = minf(front_depth, axles[0] - arch_r - 0.012 - z_front)
	rear_depth = minf(rear_depth, z_rear - axles[1] - arch_r - 0.012)
	z_side0 = z_front + front_depth
	z_side1 = z_rear - rear_depth
	if f.has("tall"):
		_raise(f.tall)


func _raise(t: Dictionary) -> void:
	tall = true
	glass_y = float(t.glass)
	shield_y = float(t.shield)
	cove_y = float(t.cove)
	lean = Vector3(t.lean[0], t.lean[1], t.lean[2])
	reach = Util.vec2(t.reach)
	for p: Array in t.panes:
		panes.append(Util.vec2(p))
	for p: Array in t.gates:
		gates.append(Util.vec2(p))


# ------------------------------------------------------------------ casco

## Meia largura da lateral num ponto (altura, comprimento).
func side_x(y: float, z: float) -> float:
	var s := sill.at(z)
	var t := (y - s) / maxf(belt.at(z) - s, 0.05)
	var x := width * 0.5 - section.at(t) - plan.at(z)
	for a in axles:
		var d := Vector2(z - a, y - wheel_r).length()
		if d < arch_r + 0.2:
			x += flare * smoothstep(arch_r + 0.2, arch_r + 0.01, d)
	return x


## Altura de baixo da lateral: soleira ou, em volta da roda, o arco do para-lama.
func bottom_y(z: float) -> float:
	for a in axles:
		var d := absf(z - a)
		if d < arch_r:
			return wheel_r + sqrt(arch_r * arch_r - d * d)
	return sill.at(z)


## z nominal (na altura da cintura) de um ponto do contorno.
func z_at(s: float) -> float:
	if s < 1.0:
		return lerpf(z_side0, z_front + nose.at(1.0), pow(cos(s * PI * 0.5), 2.0 / front_power))
	if s > 2.0:
		return lerpf(z_side1, z_rear - tail.at(1.0), pow(cos((3.0 - s) * PI * 0.5), 2.0 / rear_power))
	return lerpf(z_side0, z_side1, s - 1.0)


## `s` da lateral no comprimento z.
func s_at_z(z: float) -> float:
	return 1.0 + (z - z_side0) / (z_side1 - z_side0)


## Ponto do casco no contorno `s`, na altura y.
func hull(s: float, y: float) -> Vector3:
	if tall and y > belt.at(z_at(s)) + 0.0005:
		return wall(s, y)
	if s >= 1.0 and s <= 2.0:
		var z := lerpf(z_side0, z_side1, s - 1.0)
		return Vector3(side_x(y, z), y, z)
	var front := s < 1.0
	var a := (s if front else 3.0 - s) * PI * 0.5
	var pw := 2.0 / (front_power if front else rear_power)
	var c := pow(maxf(cos(a), 0.0), pw)
	var zn := z_at(s)
	var y0 := sill.at(zn)
	var t := (y - y0) / maxf(belt.at(zn) - y0, 0.05)
	var zc := z_side0 if front else z_side1
	var ze := z_front + nose.at(t) if front else z_rear - tail.at(t)
	return Vector3(side_x(y, zc) * pow(maxf(sin(a), 0.0), pw), y, lerpf(zc, ze, c))


## Normal do casco (para fora) no mesmo ponto.
func hull_normal(s: float, y: float) -> Vector3:
	var ds := 0.012
	var du := hull(s + ds, y) - hull(maxf(s - ds, 0.0), y)
	var dv := hull(s, y + 0.012) - hull(s, y - 0.012)
	var n := dv.cross(du).normalized()
	var out := Vector3(1, 0, 0) if s >= 0.8 and s <= 2.2 else Vector3(0.05, 0, -1 if s < 1.0 else 1)
	return n if n.dot(out) > 0.0 else -n


## `s` em que o contorno, na altura da cintura, está a `k` (0..1) da quina do capô (ou da tampa traseira).
func s_of_lid(k: float, front: bool) -> float:
	var lim := (hood_s if front else deck_s) * PI * 0.5
	var pw := 2.0 / (front_power if front else rear_power)
	var sx := pow(sin(lim), pw) * clampf(k, 0.0, 1.0)
	var s := asin(clampf(pow(sx, 1.0 / pw), 0.0, 1.0)) / (PI * 0.5)
	return s if front else 3.0 - s


## O mesmo contorno acima da cintura, na carroceria alta: quase a prumo até a calha e daí vira teto num quarto de
## elipse.
func wall(s: float, y: float) -> Vector3:
	var zn := z_at(s)
	var y0 := belt.at(zn)
	var u := clampf((y - y0) / maxf(cove_y - y0, 0.1), 0.0, 1.0)
	var q := clampf((y - cove_y) / maxf(eaves() - cove_y, 0.01), 0.0, 1.0)
	var bend := 1.0 - sqrt(maxf(1.0 - q * q, 0.0))
	var zs := clampf(zn, z_side0, z_side1)
	var wide := belt_x(zs)
	var x := wide - lerpf(lean.y * u, wide - roof_half.at(zs), bend)
	if s >= 1.0 and s <= 2.0:
		return Vector3(x, y, lerpf(z_side0, z_side1, s - 1.0))
	var front := s < 1.0
	var a := (s if front else 3.0 - s) * PI * 0.5
	var pw := 2.0 / (front_power if front else rear_power)
	var inset := lerpf((lean.x if front else lean.z) * u, reach.x if front else reach.y, bend)
	var ze := z_front + nose.at(1.0) + inset if front else z_rear - tail.at(1.0) - inset
	return Vector3(x * pow(maxf(sin(a), 0.0), pw), y, lerpf(z_side0 if front else z_side1, ze, pow(maxf(cos(a), 0.0), pw)))


## Altura da borda do teto na carroceria alta.
func eaves() -> float:
	return roof.at(0.0) - roof_drop


## Está num vão de porta da lateral direita?
func in_gate(z: float) -> bool:
	return gates.any(func(g: Vector2) -> bool: return z > g.x and z < g.y)


# ------------------------------------------------------------------ cabine

## Meia largura na linha da cintura.
func belt_x(z: float) -> float:
	return side_x(belt.at(z), z)


## Base do para-brisa (ou do vidro traseiro) a `x` do centro, apoiada no capô (ou na tampa).
func glass_base(x: float, front: bool) -> Vector3:
	if tall:
		var pw := 2.0 / (front_power if front else rear_power)
		var c := clampf(x / belt_x(z_side0 if front else z_side1), 0.0, 1.0)
		var s := asin(clampf(pow(c, 1.0 / pw), 0.0, 1.0)) / (PI * 0.5)
		return wall(s if front else 3.0 - s, belt.at(z_at(s if front else 3.0 - s)))
	var g := cowl if front else back
	var edge := belt_x(g.y)
	var k := clampf(x / edge, 0.0, 1.0)
	var z := lerpf(g.x, g.y, pow(k, 2.2))
	return Vector3(x, belt.at(z) + (hood_crown if front else deck_crown) * (1.0 - pow(k, 2.4)), z)


func roof_y(x: float, z: float) -> float:
	return roof.at(z) - roof_drop * pow(clampf(absf(x) / maxf(roof_half.at(z), 0.1), 0.0, 1.0), 2.5)


## Topo do para-brisa (ou do vidro traseiro); `k` de 0 (centro) a 1 (coluna).
func glass_top(k: float, front: bool) -> Vector3:
	if tall:
		return wall(s_of_lid(k, front), shield_y)
	var h := header if front else back_header
	var z := h.x + (h.y if front else -h.y) * pow(k, 2.2)
	var x := (roof_half.at(z) - pillar * 0.55) * k
	return Vector3(x, roof_y(x, z), z)


## Pé e topo do vidro lateral.
func window_base(z: float) -> Vector3:
	return Vector3(belt_x(z) - shelf, belt.at(z) + 0.012, z)


func window_top(z: float) -> Vector3:
	var x := roof_half.at(z)
	return Vector3(x, roof_y(x, z), z)


## Altura total, sem o que vai sobre o teto.
func height() -> float:
	var h := 0.0
	for k in 9:
		h = maxf(h, roof.at(lerpf(header.x, back_header.x, k / 8.0)))
	return h
