class_name CarBody
extends RefCounted
## Monta a carroceria de um modelo (CarForm) num nível de detalhe: casco com para-lamas, capô, tampa,
## cabine, teto, caixas de roda, assoalho. Faróis, frisos, espelhos e o resto dos acabamentos são do
## CarTrim; bancos e painel, do CarCabin. Não usa nós nem recursos compartilhados: pode rodar numa thread.

const Mat := CarShell.Mat
const Part := CarShell.Part

enum Detail { HERO, NEAR, MID, FAR }

## Finura de cada nível. `lid`: colunas do meio até a quina do capô; `corner`: faixas até a lateral;
## `arch`: faixas por para-lama; `rows`: alturas da lateral; `span`: largura máxima de uma faixa da lateral;
## `glass`/`tint`: colunas e alturas dos vidros; `box`: faixas por canto das caixas arredondadas (0 = quinas
## vivas); `patch`: quanto dividir a finura dos remendos do CarTrim.
const LEVELS := [
	{"lid": [0.0, 0.2, 0.4, 0.55, 0.62, 0.8, 0.94, 0.952, 1.0], "corner": 5, "arch": 14, "span": 0.3, "gaps": true, "box": 2, "patch": 1,
		"rows": [0.0, 0.05, 0.088, 0.1, 0.18, 0.27, 0.38, 0.5, 0.61, 0.7, 0.76, 0.86, 0.95, 1.0],
		"glass": [0.0, 0.3, 0.6, 0.85, 0.965, 1.0], "tint": [0.0, 0.03, 0.2, 0.4, 0.6, 0.78, 0.895, 0.92, 0.97, 1.0]},
	{"lid": [0.0, 0.3, 0.62, 0.94, 0.952, 1.0], "corner": 3, "arch": 10, "span": 0.6, "gaps": true, "box": 1, "patch": 2,
		"rows": [0.0, 0.088, 0.1, 0.27, 0.5, 0.72, 0.88, 1.0],
		"glass": [0.0, 0.45, 0.8, 0.965, 1.0], "tint": [0.0, 0.03, 0.35, 0.65, 0.895, 0.92, 1.0]},
	{"lid": [0.0, 0.5, 1.0], "corner": 2, "arch": 6, "span": 0.8, "gaps": false, "box": 0, "patch": 4,
		"rows": [0.0, 0.1, 0.27, 0.5, 0.76, 1.0], "glass": [0.0, 0.6, 1.0], "tint": [0.0, 0.5, 0.9, 1.0]},
	{"lid": [0.0, 1.0], "corner": 1, "arch": 0, "span": 9.0, "gaps": false, "box": 0, "patch": 4,
		"rows": [0.0, 0.27, 0.6, 1.0], "glass": [0.0, 1.0], "tint": [0.0, 0.9, 1.0]},
]
const GAP := 0.009               # folga das portas e do capô
const BUMPER_WALL := 0.92        # altura da parede do para-choque, na física (m)

var model: Dictionary
var form: CarForm
var shell := CarShell.new()
var detail := Detail.HERO
var level: Dictionary
var cladding := 0.0              # plástico preto na parte de baixo, até esta altura da lateral
var bumper := 0.0                # para-choque preto até esta altura, na frente e atrás
var blind := PackedInt32Array()  # vãos laterais fechados com chapa em vez de vidro (furgões)
var cols: Array = []             # [s, z na cintura, y de baixo]
var canopy_top := PackedVector3Array()   # borda do teto, da coluna da frente à de trás
var canopy_foot := PackedVector3Array()  # pé das colunas e dos vidros laterais, no mesmo sentido

var _group := 1                  # grupos de solda usados (0 = lataria)


func _init(m: Dictionary, p_detail: int) -> void:
	model = m
	detail = p_detail as Detail
	level = LEVELS[detail]
	form = CarForm.new(m.form)
	cladding = float(m.get("cladding", 0.0))
	bumper = 0.27 if bool(m.get("bumper", false)) else 0.0
	blind = PackedInt32Array(m.get("blind", []))
	shell.clear_glass = detail <= Detail.NEAR


## Malha completa: lataria, acabamentos e, de perto, o interior.
static func build(m: Dictionary, p_detail: int) -> CarBody:
	var b := CarBody.new(m, p_detail)
	b._hull()
	if b.form.tall:
		TallBody.fit(b)
	else:
		b._lid(true)
		if bool(m.get("open_bed", false)):
			b._bed()
		else:
			b._lid(false)
		b._canopy()
		b._roof()
	b._underside()
	CarTrim.fit(b)
	if b.form.tall:
		TallBody.trim(b, m.get("trim", {}))
	if p_detail <= Detail.NEAR:
		if b.form.tall:
			BusCabin.fit(b)
		else:
			CarCabin.fit(b)
	b.shell.finish()
	return b


## Um grupo de solda novo (peça com brilho próprio, sem continuar na lataria).
func new_group() -> int:
	_group += 1
	return _group


# ------------------------------------------------------------------ casco

func _columns() -> void:
	for k: float in level.lid:
		_col(form.s_of_lid(k, true))
	var s1 := form.s_of_lid(1.0, true)
	var steps := int(level.corner)
	if level.gaps:
		_col(s1 + 0.045)           # folga entre a frente e o capô
		_col(s1 + 0.052)
		s1 += 0.052
	for i in range(1, steps + 1):
		_col(lerpf(s1, 1.0, float(i) / steps))
	for e: Array in _side_columns():
		cols.append([form.s_at_z(e[0]), e[0], e[1]])
	var s2 := form.s_of_lid(1.0, false)
	for i in steps + 1:
		_col(lerpf(2.0, s2, float(i) / steps))
	var lid: Array = level.lid
	for i in range(lid.size() - 2, -1, -1):
		_col(form.s_of_lid(lid[i], false))


func _col(s: float) -> void:
	var z := form.z_at(s)
	cols.append([s, z, form.sill.at(z)])


## Colunas da lateral: para-lamas, folgas das portas, quinas da cabine e o preenchimento.
func _side_columns() -> Array:
	var z0 := form.z_side0
	var z1 := form.z_side1
	var out: Array = []
	var arches := int(level.arch)
	for a in form.axles:
		if arches == 0:
			out.append([a, form.sill.at(a)])
			continue
		var r := form.arch_r
		out.append([a - r - 0.0006, form.sill.at(a - r)])
		for k in arches + 1:
			var f := PI - PI * k / arches
			out.append([a + r * cos(f), form.wheel_r + r * sin(f)])
		out.append([a + r + 0.0006, form.sill.at(a + r)])
	var marks: Array = [form.cowl.y, form.back.y]
	if form.tall:
		marks = _pane_marks()
	if level.gaps:
		for d in form.doors:
			marks.append_array([d - GAP * 0.5, d + GAP * 0.5])
	else:
		marks.append_array(Array(form.doors))
	for z: float in marks:
		if z > z0 + 0.001 and z < z1 - 0.001:
			out.append([z, form.bottom_y(z) if arches > 0 else form.sill.at(z)])
	out.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	# colunas de para-lama e de janela que quase coincidem viram uma só
	for i in range(out.size() - 1, 0, -1):
		if form.tall and float(out[i][0]) - float(out[i - 1][0]) < 0.0004:
			out.remove_at(i)
	# preenche os vãos largos
	var full: Array = []
	var prev := z0
	for e: Array in out + [[z1, 0.0]]:
		var n := ceili((float(e[0]) - prev) / float(level.span)) - 1
		for k in range(1, n + 1):
			var z := lerpf(prev, e[0], float(k) / (n + 1))
			full.append([z, form.bottom_y(z) if arches > 0 else form.sill.at(z)])
		if float(e[0]) < z1 - 0.0005:
			full.append(e)
		prev = e[0]
	return full


## Bordas das janelas e dos vãos de porta da carroceria alta (com a borracha, de perto; de longe, uma janela só).
func _pane_marks() -> Array:
	var out: Array = []
	if detail == Detail.FAR:
		return [form.panes[0].x, form.panes[form.panes.size() - 1].y]
	for p in form.panes:
		out.append_array([p.x, p.y])
		if level.gaps:
			out.append_array([p.x + TallBody.RUBBER, p.y - TallBody.RUBBER])
	return out


func _hull() -> void:
	_columns()
	var vs: Array = level.rows
	var rows: Array = []
	for v: float in vs:
		var line := PackedVector3Array()
		for c: Array in cols:
			line.append(form.hull(c[0], lerpf(c[2], form.belt.at(c[1]), v)))
		rows.append(line)
	var probe := Vector2i(vs.size() - 2, _col_near(0.0))
	shell.grid(rows, func(i: int, j: int) -> int:
		var vm := (float(vs[i]) + float(vs[i + 1])) * 0.5
		var part := part_at(j)
		var mat := Mat.TRIM if vm < (cladding if _side_col(j) else maxf(cladding, bumper)) else Mat.PAINT
		if level.gaps and _side_col(j):
			var zm := (float(cols[j][1]) + float(cols[j + 1][1])) * 0.5
			if form.tall and form.in_gate(zm):
				return CarShell.code(mat) + CarShell.LEFT_ONLY
			if vm > 0.09 and _is_gap(zm):
				return CarShell.code(Mat.GAP)
			if part != Part.BODY:
				if vm < 0.088:
					return CarShell.code(mat)
				if vm < 0.1:
					return CarShell.code(Mat.GAP)
		return CarShell.code(mat, part if vm > 0.1 else Part.BODY), 0, Vector3.RIGHT, probe)


func _side_col(j: int) -> bool:
	return float(cols[j][0]) >= 0.999 and float(cols[j + 1][0]) <= 2.001


func _col_near(z: float) -> int:
	var best := 0
	for j in cols.size() - 1:
		if _side_col(j) and float(cols[j + 1][1]) - float(cols[j][1]) > 0.02 \
				and absf(float(cols[j][1]) - z) < absf(float(cols[best][1]) - z):
			best = j
	return best


func _is_gap(z: float) -> bool:
	for d in form.doors:
		if absf(z - d) < GAP * 0.5:
			return true
	return false


## Peça a que pertence a faixa j da lateral (só o nível HERO tem portas soltas).
func part_at(j: int) -> int:
	if detail != Detail.HERO or not _side_col(j):
		return Part.BODY
	return door_at((float(cols[j][1]) + float(cols[j + 1][1])) * 0.5)


func door_at(z: float) -> int:
	if detail != Detail.HERO or form.doors.size() < 2:
		return Part.BODY
	if z > form.doors[0] and z < form.doors[1]:
		return Part.DOOR_FR
	if form.doors.size() > 2 and z > form.doors[1] and z < form.doors[2]:
		return Part.DOOR_RR
	return Part.BODY


## Tampa: o capô (da frente até o para-brisa) ou o porta-malas (do vidro traseiro até a traseira). As bordas são
## as do casco; o meio é interpolado entre elas e ganha o abaulado.
func _lid(front: bool) -> void:
	var lid: Array = level.lid
	var n := lid.size()
	var edge := PackedVector3Array()         # quina do casco, da ponta até a cabine
	var gap_row := -1
	if front:
		for j in range(n - 1, cols.size()):
			edge.append(_top(j))
			if float(cols[j][0]) >= 1.0 and float(cols[j][1]) >= form.cowl.y - 0.0005:
				break
		gap_row = 1 if level.gaps else -1
	else:
		for j in range(cols.size() - n, -1, -1):
			edge.append(_top(j))
			if float(cols[j][0]) <= 2.0 and float(cols[j][1]) <= form.back.y + 0.0005:
				break
	var tip := PackedVector3Array()          # borda de fora (a frente ou a traseira)
	var seat := PackedVector3Array()         # borda do vidro
	var bx := form.belt_x(form.cowl.y if front else form.back.y)
	for k: float in lid:
		var s := form.s_of_lid(k, front)
		tip.append(form.hull(s, form.belt.at(form.z_at(s))))
		seat.append(form.glass_base(k * bx, front))
	var last := edge.size() - 1
	var crown := form.hood_crown if front else form.deck_crown
	var rise := 0.4 if front else 0.55
	var dome := 0.009 if front and detail <= Detail.NEAR else 0.0
	var reach := absf(edge[last].z - edge[0].z)
	var rows: Array = []
	for i in last + 1:
		var a := absf(edge[i].z - edge[0].z) / maxf(reach, 0.001)
		var line := PackedVector3Array()
		var mid := tip[0].lerp(seat[0], a)
		for j in n:
			var b := float(lid[j])
			var p := tip[j].lerp(seat[j], a) + mid.lerp(edge[i], b) \
				- (tip[0].lerp(tip[n - 1], b)).lerp(seat[0].lerp(seat[n - 1], b), a)
			var up := crown * (1.0 - pow(b, 2.4)) * smoothstep(0.0, rise, a)
			up += dome * smoothstep(0.62, 0.55, b) * smoothstep(0.05, 0.35, a) * (1.0 - smoothstep(0.7, 0.95, a))
			p.y = form.belt.at(p.z) + up
			line.append(p)
		rows.append(line)
	var is_lid := reach > 0.3
	shell.grid(rows, func(i: int, j: int) -> int:
		if level.gaps and is_lid:
			var bm := (float(lid[j]) + float(lid[j + 1])) * 0.5
			if front and i == gap_row and bm < 0.95:
				return CarShell.code(Mat.GAP)
			if i >= maxi(gap_row, 1) and bm > 0.94 and bm < 0.952:
				return CarShell.code(Mat.GAP)
		return CarShell.code(Mat.PAINT), 0, Vector3.UP, Vector2i(maxi(last - 1, 0) / 2, 0))


func _top(j: int) -> Vector3:
	return form.hull(cols[j][0], form.belt.at(cols[j][1]))


# ------------------------------------------------------------------ cabine

## Vidros e colunas: uma faixa que dá a volta na cabine, do centro do para-brisa ao centro do vidro traseiro.
func _canopy() -> void:
	var bases := PackedVector3Array()
	var tops := PackedVector3Array()
	var outs := PackedVector3Array()
	var kinds := PackedInt32Array()          # material da faixa que começa em cada coluna
	var parts := PackedInt32Array()
	var gb: Array = level.glass
	var fine: bool = level.gaps
	var fx := form.belt_x(form.cowl.y) - form.shelf - form.pillar
	var rx := form.belt_x(form.back.y) - form.shelf - form.pillar
	var add := func(base: Vector3, top: Vector3, out: Vector3, kind: int, part: int) -> void:
		bases.append(base)
		tops.append(top)
		outs.append(out)
		kinds.append(kind)
		parts.append(part)
	for i in gb.size():
		var k := float(gb[i])
		var kind := Mat.PAINT if i == gb.size() - 1 else (Mat.TRIM if fine and i == gb.size() - 2 else Mat.GLASS)
		add.call(form.glass_base(k * fx, true), form.glass_top(k, true), Vector3(0, 0.5, -1), kind, Part.BODY)
	var first_side := bases.size()
	var side_out := Vector3(1, 0.3, 0)
	var w := form.windows
	for q in range(0, w.size() - 1, 2):
		var z0 := Util.vec2(w[q])
		var z1 := Util.vec2(w[q + 1])
		var part := door_at((z0.x + z1.x) * 0.5)
		var n := 3 if fine else 1
		if blind.has(q / 2):
			for i in n + 1:
				var z := z0.lerp(z1, float(i) / n)
				add.call(form.window_base(z.x), form.window_top(z.y), side_out, Mat.PAINT, part)
			continue
		for i in n + 1:
			var z := z0.lerp(z1, float(i) / n)
			# borracha de um dedo dos dois lados do vidro
			if fine and (i == 0 or i == n):
				var e := z.lerp(z1 if i == 0 else z0, 0.014 / maxf(absf(z1.x - z0.x), 0.05))
				var pair := [z, e] if i == 0 else [e, z]
				add.call(form.window_base(pair[0].x), form.window_top(pair[0].y), side_out, Mat.TRIM, part)
				add.call(form.window_base(pair[1].x), form.window_top(pair[1].y), side_out, Mat.GLASS if i == 0 else _post(q, w), part if i == 0 else Part.BODY)
			else:
				add.call(form.window_base(z.x), form.window_top(z.y), side_out, Mat.GLASS if i < n else _post(q, w), part if i < n else Part.BODY)
	for i in range(gb.size() - 1, -1, -1):
		var k := float(gb[i])
		var kind := Mat.TRIM if fine and i == gb.size() - 1 else Mat.GLASS
		add.call(form.glass_base(k * rx, false), form.glass_top(k, false), Vector3(0, 0.5, 1), kind, Part.BODY)
	var ts: Array = level.tint
	var back_lo := float((model.get("back_glass", [0.0, 1.0]) as Array)[0])       # vidro só numa parte das portas de trás
	var back_hi := float((model.get("back_glass", [0.0, 1.0]) as Array)[1])
	var back_from := bases.size() - gb.size()
	var rows: Array = []
	var skirt := PackedVector3Array()
	for b in bases:
		skirt.append(b - Vector3(0, 0.03, 0))
	rows.append(skirt)
	for t: float in ts:
		var line := PackedVector3Array()
		for j in bases.size():
			var bulge := 0.022 * 4.0 * t * (1.0 - t)
			line.append(bases[j].lerp(tops[j], t) + outs[j] * bulge)
		rows.append(line)
	var rail: float = 0.92 if fine else 0.9
	shell.grid(rows, func(i: int, j: int) -> int:
		var kind := kinds[j]
		var t0 := float(ts[i - 1]) if i > 0 else -0.05
		if t0 >= rail - 0.001:
			return CarShell.code(Mat.PAINT)
		if kind == Mat.PAINT:
			return CarShell.code(Mat.PAINT)
		if j >= back_from and back_lo > 0.0:
			var tm := (t0 + float(ts[i])) * 0.5
			if tm < back_lo or tm > back_hi:
				return CarShell.code(Mat.PAINT)
			return CarShell.code(kind, parts[j])
		if i == 0 or (fine and (t0 < 0.02 or t0 > 0.89)):
			return CarShell.code(Mat.TRIM, parts[j])
		return CarShell.code(kind, parts[j]), 0, Vector3.RIGHT, Vector2i(rows.size() / 2, first_side + 1))
	canopy_top.clear()
	canopy_foot.clear()
	for j in range(gb.size() - 1, bases.size() - gb.size() + 1):
		canopy_top.append(tops[j])
		canopy_foot.append(bases[j])
	_shelf()


## O que vem depois de um vidro lateral: coluna preta entre dois vidros, ou a coluna pintada no fim.
func _post(q: int, w: Array) -> int:
	return Mat.PAINT if q + 2 >= w.size() - 1 or blind.has(q / 2 + 1) else Mat.TRIM


## Friso entre a cintura e o pé dos vidros e das colunas.
func _shelf() -> void:
	var first := canopy_foot[0]
	var end := canopy_foot[canopy_foot.size() - 1]
	var rows: Array = [PackedVector3Array([first]), PackedVector3Array([first])]     # começa e acaba em bico
	var k := 0
	var js := PackedInt32Array([-1])
	for j in cols.size():
		var z := float(cols[j][1])
		if float(cols[j][0]) >= 1.0 and float(cols[j][0]) <= 2.0 and z >= form.cowl.y - 0.001 and z <= form.back.y + 0.001:
			var p := _top(j)
			while k < canopy_foot.size() - 2 and canopy_foot[k + 1].z < p.z:
				k += 1
			var a := canopy_foot[k]
			var c := canopy_foot[k + 1]
			var foot := a.lerp(c, clampf((p.z - a.z) / maxf(c.z - a.z, 0.0001), 0.0, 1.0))
			rows[0].append(p)
			rows[1].append(Vector3(minf(foot.x, p.x) - 0.012, foot.y + 0.002, p.z))
			js.append(j)
	rows[0].append(end)
	rows[1].append(end)
	js[js.size() - 1] = -1
	shell.grid(rows, func(_i: int, n: int) -> int:
		return CarShell.code(Mat.PAINT, part_at(js[n]) if js[n] >= 0 else Part.BODY), 0, Vector3.UP, Vector2i(0, js.size() / 2))


func _roof() -> void:
	var gb: Array = level.glass
	var last := canopy_top.size() - 1
	var n := gb.size()
	var a0 := PackedVector3Array()
	var a1 := PackedVector3Array()
	for k: float in gb:
		a0.append(form.glass_top(k, true))
		a1.append(form.glass_top(k, false))
	var rows: Array = []
	var z0 := canopy_top[0].z
	var z1 := canopy_top[last].z
	for i in last + 1:
		var a := (canopy_top[i].z - z0) / maxf(z1 - z0, 0.001)
		var mid := a0[0].lerp(a1[0], a)
		var line := PackedVector3Array()
		for j in n:
			var b := float(gb[j])
			var p := a0[j].lerp(a1[j], a) + mid.lerp(canopy_top[i], b) - (a0[0].lerp(a0[n - 1], b)).lerp(a1[0].lerp(a1[n - 1], b), a)
			p.y = form.roof_y(p.x, p.z)
			line.append(p)
		rows.append(line)
	shell.grid(rows, func(_i: int, _j: int) -> int: return CarShell.code(Mat.PAINT), 0, Vector3.UP, Vector2i(last / 2, 0))


# ------------------------------------------------------------------ por baixo

## Caixas de roda, assoalho escuro e a borda dos para-lamas.
func _underside() -> void:
	var inner := form.track * 0.5 - form.wheel_w * 0.5 - 0.05
	var arches := int(level.arch)
	if arches > 0:
		for a in form.axles:
			var edge := PackedVector3Array()
			var lip := PackedVector3Array()
			var deep := PackedVector3Array()
			var foot := PackedVector3Array()
			for k in arches + 1:
				var f := PI - PI * k / arches
				var z := a + form.arch_r * cos(f)
				var y := form.wheel_r + form.arch_r * sin(f)
				var x := form.side_x(y, z)
				edge.append(Vector3(x, y, z))
				lip.append(Vector3(x - 0.03, y, z))
				deep.append(Vector3(inner, y, z))
				foot.append(Vector3(inner, form.sill.at(z), z))
			var g := new_group()
			var lip_mat := Mat.TRIM if cladding > 0.0 else Mat.PAINT_IN
			shell.grid([edge, lip, deep, foot], func(i: int, _j: int) -> int:
				return CarShell.code(lip_mat if i == 0 else Mat.DARK), g, Vector3.DOWN, Vector2i(1, arches / 2))
			if cladding > 0.0 and detail <= Detail.NEAR:
				_arch_trim(edge, a)
	var bottom := PackedVector3Array()
	var center := PackedVector3Array()
	for c: Array in cols:
		var y := form.sill.at(c[1])
		var p := form.hull(c[0], y)
		for a in form.axles:
			if absf(p.z - a) < form.arch_r + 0.001:
				p.x = minf(p.x, inner)
		bottom.append(p)
		center.append(Vector3(0, y, p.z))
	shell.grid([bottom, center], func(_i: int, _j: int) -> int: return CarShell.code(Mat.DARK), new_group(), Vector3.DOWN,
		Vector2i(0, _col_near(0.0)))


## Moldura preta em volta da caixa de roda dos utilitários.
func _arch_trim(edge: PackedVector3Array, a: float) -> void:
	var rows: Array = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	for p in edge:
		var d := Vector3(0, p.y - form.wheel_r, p.z - a).normalized()
		rows[0].append(p + Vector3(-0.004, 0, 0))
		rows[1].append(p + d * 0.012 + Vector3(0.012, 0, 0))
		var q := p + d * 0.062
		q.x = form.side_x(q.y, q.z) + 0.002
		rows[2].append(q)
	shell.grid(rows, func(_i: int, _j: int) -> int: return CarShell.code(Mat.TRIM), new_group(), Vector3.RIGHT, Vector2i(1, edge.size() / 2))


# ------------------------------------------------------------------ medidas

## Centro das rodas: dianteira direita, dianteira esquerda, traseira direita, traseira esquerda.
func hubs() -> PackedVector3Array:
	var out := PackedVector3Array()
	for a in form.axles:
		for s: float in [1.0, -1.0]:
			out.append(Vector3(form.track * 0.5 * s, form.wheel_r, a))
	return out


## Caixa do carro: largura, altura e comprimento.
func dims() -> Vector3:
	return Vector3(form.width, form.height(), form.length)


# ------------------------------------------------------------------ caçamba

## Caçamba aberta das picapes: borda, paredes por dentro, fundo e a parede de trás da cabine.
func _bed() -> void:
	var z0 := form.back.x + 0.015
	var z1 := form.z_rear - form.tail.at(1.0) - 0.075
	var floor_y := form.wheel_r + form.arch_r - 0.06
	var zs := PackedFloat32Array([z0])
	for c: Array in cols:
		if float(c[1]) > z0 + 0.05 and float(c[1]) < z1 - 0.05:
			zs.append(c[1])
	zs.append(z1)
	var lip := PackedVector3Array()
	var rim := PackedVector3Array()
	var low := PackedVector3Array()
	var mid := PackedVector3Array()
	for z in zs:
		var x := form.belt_x(minf(z, form.z_side1))
		var y := form.belt.at(z)
		lip.append(Vector3(x, y, z))
		rim.append(Vector3(x - 0.075, y + 0.004, z))
		low.append(Vector3(x - 0.085, floor_y, z))
		mid.append(Vector3(0, floor_y, z))
	shell.grid([lip, rim], func(_i: int, _j: int) -> int: return CarShell.code(Mat.TRIM), 0, Vector3.UP)
	shell.grid([rim, low, mid], func(_i: int, _j: int) -> int: return CarShell.code(Mat.PANEL), new_group(), Vector3.LEFT)
	# tampa traseira: borda de cima e o lado de dentro
	var s1 := form.s_of_lid(1.0, false)
	var outer := PackedVector3Array()
	var top := PackedVector3Array()
	var foot := PackedVector3Array()
	var n := 3 if detail <= Detail.NEAR else 1
	for i in n + 1:
		var k := float(i) / n
		var s := lerpf(3.0, 2.0, k) if s1 < 2.0 else lerpf(3.0, minf(s1, 2.2), k)
		var p := form.hull(s, form.belt.at(form.z_at(s)))
		outer.append(p)
		top.append(Vector3(minf(p.x, form.belt_x(form.z_side1) - 0.075), p.y + 0.004, z1))
		foot.append(Vector3(minf(p.x, form.belt_x(form.z_side1) - 0.085), floor_y, z1))
	shell.grid([outer, top], func(_i: int, _j: int) -> int: return CarShell.code(Mat.TRIM), 0, Vector3.UP)
	shell.grid([top, foot], func(_i: int, _j: int) -> int: return CarShell.code(Mat.PANEL), new_group(), Vector3.FORWARD)
	# parede de trás da cabine, da cintura ao fundo da caçamba; com adesivo, de plástico: a arte da tampa apareceria nela
	var w := form.belt_x(z0) - 0.07
	shell.grid([PackedVector3Array([Vector3(0, form.belt.at(z0) + 0.02, z0 - 0.02), Vector3(w, form.belt.at(z0) + 0.02, z0 - 0.02)]),
		PackedVector3Array([Vector3(0, floor_y, z0), Vector3(w, floor_y, z0)])],
		func(_i: int, _j: int) -> int: return CarShell.code(Mat.PANEL if model.has("livery") else Mat.PAINT), new_group(), Vector3.BACK)


## Eixo das dobradiças de cada porta (a borda da frente).
func hinges() -> Dictionary:
	var out := {}
	if form.doors.size() < 2:
		return out
	for pair: Array in [[Part.DOOR_FR, Part.DOOR_FL, form.doors[0]], [Part.DOOR_RR, Part.DOOR_RL, form.doors[1]]]:
		var z: float = pair[2]
		var x := form.side_x(lerpf(form.sill.at(z), form.belt.at(z), 0.5), z) - 0.03
		out[pair[0]] = Vector3(x, 0, z)
		out[pair[1]] = Vector3(-x, 0, z)
	return out


## Dois volumes convexos para a física: a carroceria (com a parte de baixo recuada nas pontas, para subir
## rampas e meios-fios) e a cabine. Na frente e atrás, a parede do para-choque é mais alta que a lataria: num
## empurrão, um carro encosta no outro em vez de subir pelo capô.
func collision_hulls() -> Array[PackedVector3Array]:
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	var foot := maxf(form.sill.at(0.0), 0.3)
	for s: float in [0.0, 0.45, 0.85, 1.35, 1.7, 2.15, 2.55, 3.0]:
		var z := form.z_at(s)
		var top := form.belt.at(z)
		var end := s < 0.9 or s > 2.1
		var a := form.hull(s, minf(foot + (0.07 if end else 0.24), top - 0.1))
		var brow := form.hull(s, top - 0.03)
		low.append(a)
		low.append(Vector3(brow.x, maxf(brow.y, BUMPER_WALL) if end else brow.y, brow.z))
		low.append(Vector3(maxf(a.x - 0.1, 0.0), foot, a.z - signf(a.z) * (0.42 if end else 0.0)))
	if form.tall:
		for s: float in [0.0, 0.5, 0.8, 1.02, 1.98, 2.2, 2.5, 3.0]:
			high.append(form.wall(s, form.belt.at(form.z_at(s)) - 0.05))
			high.append(form.wall(s, form.cove_y))
			high.append(form.wall(s, form.eaves()))
	for front: bool in [true, false] if not form.tall else []:
		var edge := form.belt_x(form.cowl.y if front else form.back.y) - form.shelf - 0.04
		var base := form.glass_base(edge, front)
		high.append(base - Vector3(0, 0.12, 0))
		high.append(form.glass_top(1.0, front) - Vector3(0, 0.02, 0))
		high.append(form.glass_top(0.0, front))
	for list: PackedVector3Array in [low, high]:
		for i in list.size():
			var p := list[i]
			if p.x > 0.001:
				list.append(Vector3(-p.x, p.y, p.z))
	return [low, high]
