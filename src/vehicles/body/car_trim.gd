class_name CarTrim
extends RefCounted
## Acabamentos da carroceria: faróis, lanternas, grade, para-choques, placas, espelhos, maçanetas,
## limpadores, barras de teto, giroflex. As peças que acompanham a lataria são remendos em grade sobre o
## casco (coordenadas s, y do CarForm), um pouco saltados; as soltas são caixas arredondadas e tornos.

const Mat := CarShell.Mat
const Part := CarShell.Part
const Detail := CarBody.Detail

## Quanto cada nível de detalhe afasta os remendos da lataria (de longe a profundidade tem menos precisão).
const LIFT := [0.0035, 0.006, 0.012, 0.024]


static func fit(b: CarBody) -> void:
	var t: Dictionary = b.model.get("trim", {})
	_front(b, t)
	_rear(b, t)
	_sides(b, t)
	_top(b, t)


# ------------------------------------------------------------------ remendos sobre o casco

## Remendo de quatro cantos [s, y] na ordem: baixo-dentro, baixo-fora, cima-fora, cima-dentro.
## opts: nu, nv, lift, round (0 a 1), bevel, half (encosta no meio do carro), part.
static func patch(b: CarBody, q: Array, mat: int, opts: Dictionary = {}) -> void:
	var fine := b.detail <= Detail.NEAR
	var share := int(b.level.patch)
	var nu := maxi(ceili(float(opts.get("nu", 8)) / share), 1)
	var nv := maxi(ceili(float(opts.get("nv", 3)) / share), 1) if fine else 1
	var lift := float(opts.get("lift", 0.0)) + float(LIFT[b.detail])
	var rnd := float(opts.get("round", 0.0)) if fine else 0.0
	var bevel := bool(opts.get("bevel", false)) and fine
	var half := bool(opts.get("half", false))
	var us := PackedFloat32Array()
	var ups := PackedFloat32Array()
	var vs := PackedFloat32Array()
	var vps := PackedFloat32Array()
	if bevel and not half:
		us.append(-0.02)
		ups.append(0.0)
	for i in nu + 1:
		us.append(float(i) / nu)
		ups.append(1.0)
	if bevel:
		us.append(1.02)
		ups.append(0.0)
		vs.append(-0.05)
		vps.append(0.0)
	for i in nv + 1:
		vs.append(float(i) / nv)
		vps.append(1.0)
	if bevel:
		vs.append(1.05)
		vps.append(0.0)
	var c := [Util.vec2(q[0]), Util.vec2(q[1]), Util.vec2(q[2]), Util.vec2(q[3])]
	var rows: Array = []
	for j in vs.size():
		var line := PackedVector3Array()
		for i in us.size():
			var e := _corner(us[i], vs[j], rnd, half)
			var p: Vector2 = (c[0] as Vector2).lerp(c[1], e.x).lerp((c[3] as Vector2).lerp(c[2], e.x), e.y)
			var up := lift if ups[i] * vps[j] > 0.0 else -0.002
			line.append(on_hull(b, p, up))
		rows.append(line)
	var code := CarShell.code(mat, int(opts.get("part", Part.BODY)))
	var mid := on_normal(b, ((c[0] as Vector2) + (c[2] as Vector2)) * 0.5)
	b.shell.grid(rows, func(_i: int, _j: int) -> int: return code, b.new_group(), mid,
		Vector2i(rows.size() / 2 - (1 if rows.size() > 2 else 0), us.size() / 2 - (1 if us.size() > 2 else 0)))


## Arredonda os cantos do quadrado unitário (entre o quadrado e a elipse).
static func _corner(u: float, v: float, k: float, half: bool) -> Vector2:
	if k <= 0.0:
		return Vector2(u, v)
	var a := u if half else u * 2.0 - 1.0
	var b := v * 2.0 - 1.0
	var x := a * sqrt(maxf(1.0 - k * b * b * 0.5, 0.0))
	var y := b * sqrt(maxf(1.0 - k * a * a * 0.5, 0.0))
	return Vector2(x if half else (x + 1.0) * 0.5, (y + 1.0) * 0.5)


static func on_hull(b: CarBody, p: Vector2, lift: float) -> Vector3:
	var s := maxf(p.x, 0.0)
	var at := b.form.hull(s, p.y) + b.form.hull_normal(s, p.y) * lift
	if s <= 0.0001 or s >= 2.9999:
		at.x = 0.0
	return at


static func on_normal(b: CarBody, p: Vector2) -> Vector3:
	return b.form.hull_normal(maxf(p.x, 0.0), p.y)


## Pedaço de um remendo, em frações do remendo inteiro.
static func sub(q: Array, u0: float, v0: float, u1: float, v1: float) -> Array:
	var c := [Util.vec2(q[0]), Util.vec2(q[1]), Util.vec2(q[2]), Util.vec2(q[3])]
	var at := func(u: float, v: float) -> Array:
		var p: Vector2 = (c[0] as Vector2).lerp(c[1], u).lerp((c[3] as Vector2).lerp(c[2], u), v)
		return [p.x, p.y]
	return [at.call(u0, v0), at.call(u1, v0), at.call(u1, v1), at.call(u0, v1)]


## Peça redonda sobre o casco (projetor do farol, farol de neblina, ré): aro e miolo.
static func round_lamp(b: CarBody, q: Array, u: float, v: float, r: float, mat: int, ring: int, lift: float) -> void:
	var p: Array = sub(q, u, v, u, v)[0]
	var at := Vector2(p[0], p[1])
	var seg: int = [16, 10, 6, 6][b.detail]
	for side: float in [1.0, -1.0]:
		var c := on_hull(b, at, lift + float(LIFT[b.detail]))
		var n := on_normal(b, at)
		n = (n + Vector3(0, 0, -1.6 if at.x < 1.5 else 1.6)).normalized()     # o facho aponta para a frente
		c.x *= side
		n.x *= side
		var m := mat
		if side < 0.0:
			m = int(CarShell.MIRROR_MAT.get(mat, mat))
		var xf := Transform3D(_basis_y(n), c)
		var mb := b.shell.builder(Part.BODY)
		if b.detail <= Detail.NEAR:
			mb.add_lathe(xf, [Vector2(r * 1.22, -0.012), Vector2(r * 1.2, 0.002), Vector2(r, 0.003), Vector2(r * 0.96, -0.002)], seg, CarShell.look(ring), CarShell.channel(ring))
		mb.add_lathe(xf, [Vector2(r * 0.97, -0.001), Vector2(r * 0.6, 0.004), Vector2(0.0, 0.006)], seg, CarShell.look(m), CarShell.channel(m))


## Base ortonormal com o eixo Y ao longo de `n`.
static func _basis_y(n: Vector3) -> Basis:
	var side := Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT
	var x := n.cross(side).normalized()
	return Basis(x, n, x.cross(n))


## Caixa arredondada nos dois lados do carro (x > 0 e o espelho), na peça da porta quando houver.
static func pair_box(b: CarBody, at: Vector3, size: Vector3, radius: float, mat: int, part: int = Part.BODY, turn: Vector3 = Vector3.ZERO, extra: int = 0) -> void:
	for side: float in [1.0, -1.0]:
		var bs := Basis.from_euler(Vector3(turn.x, turn.y * side, turn.z * side))
		var m := int(CarShell.MIRROR_MAT.get(mat, mat)) if side < 0.0 else mat
		var pt := part if side > 0.0 else int(CarShell.MIRROR_PART[part])
		box(b, Transform3D(bs, Vector3(at.x * side, at.y, at.z)), size, radius, m, pt, extra)


## `extra`: faixas a mais nos cantos das peças grandes.
static func box(b: CarBody, xf: Transform3D, size: Vector3, radius: float, mat: int, part: int = Part.BODY, extra: int = 0) -> void:
	var mb := b.shell.builder(part)
	var seg := int(b.level.box)
	if seg > 0 and radius > 0.0:
		mb.add_rounded_box(xf, size, radius, CarShell.look(mat), seg + extra, CarShell.channel(mat))
	else:
		mb.add_box_xf(xf, size, CarShell.look(mat), CarShell.channel(mat))


# ------------------------------------------------------------------ frente

static func _front(b: CarBody, t: Dictionary) -> void:
	var fine := b.detail <= Detail.NEAR
	var f := b.form
	if t.has("intake"):
		patch(b, t.intake, Mat.DARK, {"nu": 10, "nv": 2, "half": true, "round": 0.25, "lift": 0.008})
		if fine:
			_slats(b, t.intake, 3, 0.012, Mat.TRIM)
	if t.has("grille"):
		patch(b, t.grille, Mat.DARK, {"nu": 10, "nv": 3, "half": true, "round": 0.2, "lift": 0.002})
		if fine:
			_frame(b, t.grille, 0.02, 0.008, CarShell.mat_named(t.get("frame", "TRIM")))
			_slats(b, t.grille, int(t.get("slats", 4)), 0.007, CarShell.mat_named(t.get("slat_mat", "PANEL")))
	if t.has("badge"):
		_badge(b, float(t.badge[0]), float(t.badge[1]), -1.0)
	var q: Array = t.get("head", [])
	if not q.is_empty():
		if fine:
			patch(b, q, Mat.LENS, {"nu": 12, "nv": 4, "round": 0.3, "bevel": true, "lift": 0.003})
			for l: Array in t.get("head_lamps", []):       # [u, v, raio, material, aro]
				round_lamp(b, q, l[0], l[1], l[2], CarShell.mat_named(l[3]), Mat.CHROME, 0.006)
			for l: Array in t.get("head_strips", []):      # [u0, v0, u1, v1, material]
				patch(b, sub(q, l[0], l[1], l[2], l[3]), CarShell.mat_named(l[4]), {"nu": 8, "nv": 1, "lift": 0.007})
		else:
			patch(b, q, Mat.HEAD if b.detail == Detail.FAR else Mat.LENS, {"nu": 8, "nv": 1})
			if b.detail == Detail.MID:
				patch(b, sub(q, 0.12, 0.2, 0.62, 0.85), Mat.HEAD, {"nu": 4, "nv": 1, "lift": 0.006})
				patch(b, sub(q, 0.7, 0.2, 0.95, 0.8), Mat.TURN_R, {"nu": 4, "nv": 1, "lift": 0.006})
	if fine and t.has("fog"):
		var fq: Array = t.fog
		patch(b, fq, Mat.DARK, {"nu": 5, "nv": 2, "round": 0.4, "lift": 0.008})
		round_lamp(b, fq, 0.5, 0.5, float(t.get("fog_r", 0.04)), Mat.LENS, Mat.CHROME, 0.012)
	if t.has("plate_front"):
		_plate(b, Vector3(0, float(t.plate_front), 0), true)
	if fine:
		_wipers(b)


## Lâminas horizontais dentro de uma grade.
static func _slats(b: CarBody, q: Array, count: int, lift: float, mat: int) -> void:
	for i in count:
		var v := (i + 0.5) / count
		var h := 0.16 / count
		patch(b, sub(q, 0.0, v - h, 0.97, v + h), mat, {"nu": 8, "nv": 1, "half": true, "bevel": true, "lift": lift})


## Moldura em volta de uma grade (meia volta: o lado de dentro encosta no meio do carro).
static func _frame(b: CarBody, q: Array, wide: float, lift: float, mat: int) -> void:
	var h := wide / maxf(float(q[3][1]) - float(q[0][1]), 0.05)
	patch(b, sub(q, 0.0, -h, 1.02, 0.0), mat, {"nu": 10, "nv": 1, "half": true, "bevel": true, "lift": lift})
	patch(b, sub(q, 0.0, 1.0, 1.02, 1.0 + h), mat, {"nu": 10, "nv": 1, "half": true, "bevel": true, "lift": lift})
	patch(b, sub(q, 0.98, 0.0, 1.05, 1.0), mat, {"nu": 1, "nv": 3, "bevel": true, "lift": lift})


## Emblema da marca (fictícia): um losango de cantos vivos dentro de um aro.
static func _badge(b: CarBody, y: float, r: float, dir: float) -> void:
	if b.detail > Detail.NEAR:
		return
	var s := 0.0 if dir < 0.0 else 3.0
	var at := b.form.hull(s, y)
	var n := b.form.hull_normal(s, y)
	n.x = 0.0
	n = n.normalized()
	var xf := Transform3D(_basis_y(n), at + n * 0.016)
	var mb := b.shell.builder(Part.BODY)
	mb.add_lathe(xf, [Vector2(r, -0.014), Vector2(r, 0.0), Vector2(r * 0.84, 0.002), Vector2(r * 0.8, -0.004), Vector2(0.0, -0.004)], 20, CarShell.look(Mat.CHROME))
	var up := Vector3.UP - n * n.y
	up = up.normalized()
	var side := Vector3.RIGHT
	mb.add_quad(at + n * 0.018 + up * r * 0.74, at + n * 0.018 + side * r * 0.42, at + n * 0.018 - up * r * 0.74, at + n * 0.018 - side * r * 0.42, n,
		CarShell.look(Mat.SILVER), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)


## Placa: suporte e chapa. UV2.x = canal SIGN; UV = posição na chapa (o sombreador desenha o texto).
static func _plate(b: CarBody, at: Vector3, front: bool) -> void:
	var s := 0.0 if front else 3.0
	var h := b.form.hull(s, at.y)
	var n := b.form.hull_normal(s, at.y)
	n = Vector3(0, n.y * 0.4, n.z).normalized()
	var up := n.cross(Vector3.RIGHT).normalized()
	if up.y < 0.0:
		up = -up
	var right := up.cross(n).normalized()       # direita de quem olha a placa
	var c := h + n * (0.018 + float(LIFT[b.detail]))
	var mb := b.shell.builder(Part.BODY)
	var hw := 0.2
	var hh := 0.065
	if b.detail <= Detail.NEAR:
		mb.add_box_xf(Transform3D(Basis(right, up, n), c - n * 0.01), Vector3(hw * 2.0 + 0.03, hh * 2.0 + 0.03, 0.02), CarShell.look(Mat.TRIM))
	var col := Color(0.93, 0.93, 0.92, 0.7)
	mb.add_quad(c - right * hw - up * hh + n * 0.003, c + right * hw - up * hh + n * 0.003, c + right * hw + up * hh + n * 0.003, c - right * hw + up * hh + n * 0.003,
		n, col, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), Vector2(CarShell.Lamp.SIGN, 0.0))


## Limpadores repousados na base do para-brisa.
static func _wipers(b: CarBody) -> void:
	var f := b.form
	var mb := b.shell.builder(Part.BODY)
	var col := CarShell.look(Mat.TRIM)
	var edge := f.belt_x(f.cowl.y)
	for w: Array in [[-0.6, -0.03], [0.02, 0.5]]:
		var last := Vector3.ZERO
		for i in 7:
			var x := lerpf(w[0], w[1], i / 6.0) * edge
			var p := f.glass_base(absf(x), true)
			p.x = x
			var top := f.glass_top(clampf(absf(x) / edge, 0.0, 1.0), true)
			top.x = signf(x) * absf(top.x)
			p = p.lerp(top, 0.06) + Vector3(0, 0.012, -0.012)
			if i > 0:
				mb.add_tube(last, p, 0.007, 0.007, 4, col)
			last = p
		var root := f.glass_base(absf(float(w[0]) * edge), true)
		root.x = float(w[0]) * edge
		mb.add_tube(root + Vector3(0, 0.0, -0.03), last.lerp(root, 0.45) + Vector3(0, 0.02, -0.01), 0.009, 0.006, 4, col)


# ------------------------------------------------------------------ traseira

static func _rear(b: CarBody, t: Dictionary) -> void:
	var fine := b.detail <= Detail.NEAR
	if fine and t.has("hatch"):          # folga da tampa traseira: dois lados e a base
		var h: Array = t.hatch           # [s do lado, y de baixo, y de cima]
		var w := 0.007
		patch(b, [[h[0], h[1]], [float(h[0]) + w, h[1]], [float(h[0]) + w, h[2]], [h[0], h[2]]], Mat.GAP, {"nu": 1, "nv": 6, "lift": -0.002})
		patch(b, [[3.0, h[1]], [h[0], h[1]], [h[0], float(h[1]) + 0.008], [3.0, float(h[1]) + 0.008]], Mat.GAP, {"nu": 12, "nv": 1, "half": true, "lift": -0.002})
	var q: Array = t.get("tail", [])
	if not q.is_empty():
		patch(b, q, Mat.TAIL_LENS if b.detail != Detail.FAR else Mat.TAIL, {"nu": 10, "nv": 5, "round": 0.25, "bevel": true, "lift": 0.005})
		if b.detail != Detail.FAR:
			for l: Array in t.get("tail_strips", []):
				patch(b, sub(q, l[0], l[1], l[2], l[3]), CarShell.mat_named(l[4]), {"nu": 6, "nv": 2, "round": 0.2, "lift": 0.01})
	if t.has("high_stop") and b.detail != Detail.FAR:
		var f := b.form
		var p := f.glass_top(0.0, false)
		box(b, Transform3D(Basis.IDENTITY, p + Vector3(0, -0.02, 0.035)), Vector3(0.34, 0.018, 0.03), 0.006, Mat.STOP)
	if t.has("spoiler") and b.detail != Detail.FAR:
		_spoiler(b, float(t.spoiler))
	if fine and t.has("bar"):            # friso que liga as lanternas
		patch(b, t.bar, CarShell.mat_named(t.get("bar_mat", "CHROME")), {"nu": 12, "nv": 1, "half": true, "bevel": true, "lift": 0.01})
	if t.has("plate_rear"):
		if fine and t.has("plate_well"):
			patch(b, t.plate_well, Mat.TRIM, {"nu": 6, "nv": 2, "half": true, "round": 0.2, "lift": 0.002})
		_plate(b, Vector3(0, float(t.plate_rear), 0), false)
	if t.has("badge_rear"):
		_badge(b, float(t.badge_rear[0]), float(t.badge_rear[1]), 1.0)
	if fine:
		var f := b.form
		if t.has("exhaust"):
			var e: Array = t.exhaust     # [x, y, raio]
			var c := Vector3(float(e[0]), float(e[1]) + 0.045, f.z_rear - f.tail.at(0.0) - 0.09)
			b.shell.builder(Part.BODY).add_lathe(Transform3D(_basis_y(Vector3.BACK), c), [Vector2(float(e[2]), -0.25), Vector2(float(e[2]), 0.03),
				Vector2(float(e[2]) * 0.86, 0.03), Vector2(float(e[2]) * 0.84, -0.12), Vector2(0.0, -0.12)], 12, CarShell.look(Mat.METAL))
		if t.has("reflector"):
			patch(b, t.reflector, Mat.TAIL_LENS, {"nu": 4, "nv": 1, "bevel": true, "lift": 0.006})


## Aba no fim do teto, sobre o vidro traseiro.
static func _spoiler(b: CarBody, reach: float) -> void:
	var f := b.form
	var rows: Array = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	var n := 8 if b.detail <= Detail.NEAR else 2
	for i in n + 1:
		var k := float(i) / n
		var p := f.glass_top(k, false)
		p.x = f.roof_half.at(p.z) * k * 0.98
		var fall := reach * (1.0 - 0.35 * pow(k, 4.0))
		rows[0].append(p + Vector3(0, 0.004, -0.1))
		rows[1].append(p + Vector3(0, 0.0, fall))
		rows[2].append(p + Vector3(0, -0.028, fall - 0.012))
		rows[3].append(p + Vector3(0, -0.03, -0.02))
	b.shell.grid(rows, func(i: int, _j: int) -> int: return CarShell.code(Mat.PAINT if i < 2 else Mat.TRIM), b.new_group(), Vector3.UP)


# ------------------------------------------------------------------ lados e teto

static func _sides(b: CarBody, t: Dictionary) -> void:
	var f := b.form
	var fine := b.detail <= Detail.NEAR
	if fine and t.has("handles"):
		for h: Array in t.handles:                       # [z, y]
			var z := float(h[0])
			var y := float(h[1])
			var s := f.s_at_z(z)
			var part := b.door_at(z)
			patch(b, [[f.s_at_z(z - 0.1), y - 0.025], [f.s_at_z(z + 0.1), y - 0.025], [f.s_at_z(z + 0.1), y + 0.028], [f.s_at_z(z - 0.1), y + 0.028]],
				Mat.DARK, {"nu": 6, "nv": 2, "round": 0.7, "part": part, "lift": -0.001})
			var n := f.hull_normal(s, y)
			pair_box(b, f.hull(s, y) + n * 0.022, Vector3(0.018, 0.026, 0.2), 0.008, CarShell.mat_named(t.get("handle_mat", "PAINT")), part, Vector3(0, 0, -asin(clampf(n.y, -1.0, 1.0))))
	if fine and t.has("side_trim"):                      # friso baixo das portas
		for r: Array in t.side_trim:                     # [z0, z1, y0, y1]
			patch(b, [[f.s_at_z(r[0]), r[2]], [f.s_at_z(r[1]), r[2]], [f.s_at_z(r[1]), r[3]], [f.s_at_z(r[0]), r[3]]], Mat.TRIM,
				{"nu": 8, "nv": 1, "bevel": true, "lift": 0.011, "part": b.door_at((float(r[0]) + float(r[1])) * 0.5)})
	if b.detail <= Detail.MID and t.has("mirror"):
		_mirror(b, t.mirror, String(t.get("mirror_mat", "PAINT")))


## Espelho: braço, concha e o vidro voltado para trás. `m` = [z, altura sobre a cintura, distância da porta].
static func _mirror(b: CarBody, m: Array, mat: String) -> void:
	var f := b.form
	var z := float(m[0])
	var base := f.window_base(z)
	var c := Vector3(f.belt_x(z) + float(m[2]), f.belt.at(z) + float(m[1]), z)
	var part := b.door_at(z + 0.05)
	pair_box(b, c, Vector3(0.21, 0.145, 0.1), 0.042, CarShell.mat_named(mat), part, Vector3(0, -0.12, 0), 1)
	if b.detail > Detail.NEAR:
		return
	pair_box(b, c + Vector3(0.006, 0.0, 0.05), Vector3(0.165, 0.1, 0.012), 0.005, Mat.CHROME, part, Vector3(0, -0.12, 0))
	for side: float in [1.0, -1.0]:
		var pt := part if side > 0.0 else int(CarShell.MIRROR_PART[part])
		var a := base + Vector3(0.0, 0.01, 0.0)
		var e := c + Vector3(-0.08, -0.05, 0.0)
		a.x *= side
		e.x *= side
		b.shell.builder(pt).add_tube(a, e, 0.028, 0.02, 6, CarShell.look(Mat.TRIM))


static func _top(b: CarBody, t: Dictionary) -> void:
	var f := b.form
	var fine := b.detail <= Detail.NEAR
	if t.has("rails") and b.detail <= Detail.MID:         # barras de teto [z0, z1]
		var z0 := float(t.rails[0])
		var z1 := float(t.rails[1])
		var n := 5 if fine else 1
		for side: float in [1.0, -1.0]:
			var last := Vector3.ZERO
			for i in n + 1:
				var z := lerpf(z0, z1, float(i) / n)
				var x := f.roof_half.at(z) - 0.07
				var p := Vector3(x * side, f.roof_y(x, z) + (0.055 if i > 0 and i < n else (0.03 if fine else 0.05)), z)
				if i > 0:
					b.shell.builder(Part.BODY).add_tube(last, p, 0.017, 0.017, 6 if fine else 3, CarShell.look(Mat.TRIM))
				last = p
			for z: float in [z0 + 0.03, (z0 + z1) * 0.5, z1 - 0.03] if fine else []:
				var x := f.roof_half.at(z) - 0.07
				box(b, Transform3D(Basis.IDENTITY, Vector3(x * side, f.roof_y(x, z) + 0.02, z)), Vector3(0.035, 0.06, 0.09), 0.012, Mat.TRIM)
	if fine and t.has("antenna"):
		var z := float(t.antenna)
		var y := f.roof_y(0.0, z)
		b.shell.builder(Part.BODY).add_tube(Vector3(0, y - 0.01, z), Vector3(0, y + 0.02, z + 0.02), 0.022, 0.014, 6, CarShell.look(Mat.TRIM))
		b.shell.builder(Part.BODY).add_tube(Vector3(0, y + 0.02, z + 0.02), Vector3(0, y + 0.42, z + 0.24), 0.004, 0.002, 4, CarShell.look(Mat.TRIM))
	match String(t.get("beacon", "")):
		"viatura": _light_bar(b, float(t.beacon_z), 1.24, true)
		"ambulancia": _light_bar(b, float(t.beacon_z), 1.4, false)
		"taxi": _taxi_sign(b, float(t.beacon_z))
		"oculta": _hidden_siren(b, t.grille)


## Giroflex: base preta, módulos de luz dos dois lados e o miolo com luzes de cena.
static func _light_bar(b: CarBody, z: float, wide: float, two_colors: bool) -> void:
	var f := b.form
	var y := f.roof_y(0.0, z) + 0.026
	var fine := b.detail <= Detail.NEAR
	var red := Mat.SIREN_A
	var blue := Mat.SIREN_B if two_colors else Mat.SIREN_A
	if b.detail == Detail.FAR:
		box(b, Transform3D(Basis.IDENTITY, Vector3(-wide * 0.25, y + 0.05, z)), Vector3(wide * 0.5, 0.1, 0.28), 0.0, red)
		box(b, Transform3D(Basis.IDENTITY, Vector3(wide * 0.25, y + 0.05, z)), Vector3(wide * 0.5, 0.1, 0.28), 0.0, blue)
		return
	box(b, Transform3D(Basis.IDENTITY, Vector3(0, y + 0.012, z)), Vector3(wide, 0.034, 0.3), 0.014, Mat.TRIM)
	for side: float in [-1.0, 1.0]:
		var m := red if side < 0.0 else blue
		box(b, Transform3D(Basis.IDENTITY, Vector3(side * wide * 0.32, y + 0.07, z)), Vector3(wide * 0.35, 0.085, 0.275), 0.03, m, Part.BODY, 1)
		if fine:
			box(b, Transform3D(Basis.IDENTITY, Vector3(side * wide * 0.32, y + 0.116, z)), Vector3(wide * 0.32, 0.012, 0.19), 0.004, Mat.TRIM)
			# pés da barra, na calha do teto
			var x := minf(f.roof_half.at(z) - 0.02, wide * 0.5 - 0.02)
			var foot := f.roof_y(x, z) - 0.01
			box(b, Transform3D(Basis.IDENTITY, Vector3(side * x, (foot + y + 0.02) * 0.5, z)), Vector3(0.05, y + 0.02 - foot, 0.1), 0.012, Mat.TRIM)
	box(b, Transform3D(Basis.IDENTITY, Vector3(0, y + 0.066, z)), Vector3(wide * 0.27, 0.072, 0.24), 0.02, Mat.TRIM)
	if fine:
		for x: float in [-0.09, 0.0, 0.09]:
			box(b, Transform3D(Basis.IDENTITY, Vector3(x, y + 0.07, z - 0.121)), Vector3(0.075, 0.04, 0.006), 0.0, Mat.WHITE)


## Sirene escondida: um módulo de cada lado da grade, atrás das lâminas, e outros por dentro dos vidros: no alto do
## para-brisa e no de trás.
static func _hidden_siren(b: CarBody, grille: Array) -> void:
	var fine := b.detail <= Detail.NEAR
	patch(b, sub(grille, 0.36, 0.2, 0.84, 0.8), Mat.STROBE_B, {"nu": 6, "nv": 1, "lift": 0.0045 if fine else 0.012})
	if not fine:
		return
	var f := b.form
	for front: bool in [true, false]:
		var at := f.glass_top(0.3, true) + Vector3(0, -0.055, 0.045) if front else f.glass_base(0.3, false) + Vector3(0, 0.035, -0.12)
		pair_box(b, Vector3(0.24, at.y, at.z), Vector3(0.27, 0.05, 0.04), 0.012, Mat.TRIM)
		pair_box(b, Vector3(0.24, at.y, at.z + (-0.021 if front else 0.021)), Vector3(0.23, 0.028, 0.006), 0.002, Mat.STROBE_B)


## Letreiro de táxi, aceso à noite (canal SIGN sem placa: classe LAMP).
static func _taxi_sign(b: CarBody, z: float) -> void:
	var y := b.form.roof_y(0.0, z)
	var col := Color(0.98, 0.95, 0.82, CarShell.LAMP)
	var xf := Transform3D(Basis.IDENTITY, Vector3(0, y + 0.085, z))
	if b.detail <= Detail.NEAR:
		b.shell.builder(Part.BODY).add_rounded_box(xf, Vector3(0.44, 0.13, 0.14), 0.03, col, int(b.level.box), Vector2(CarShell.Lamp.SIGN, 0.0))
		box(b, Transform3D(Basis.IDENTITY, Vector3(0, y + 0.012, z)), Vector3(0.5, 0.025, 0.18), 0.01, Mat.TRIM)
	else:
		b.shell.builder(Part.BODY).add_box_xf(xf, Vector3(0.44, 0.13, 0.14), col, Vector2(CarShell.Lamp.SIGN, 0.0))
