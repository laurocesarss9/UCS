class_name CoastBuilder
extends RefCounted
## Orla: Avenida Oceânica (duas pistas e canteiro central), calçadão de ondas em pedra
## portuguesa, degrau para a areia e limites invisíveis no mar e nas bordas do mapa.

const OFFSHORE := 40.0                 # na baía, o limite do mapa fica tão mais longe da borda (m)


static func build(layout: CityLayout, batcher: CellBatcher) -> void:
	var co := layout.coast
	if co.is_empty():
		return
	var xr: Array = co.get("x_range", [-600, 600])
	var az: Array = co.get("avenue_z", [196, 220])
	var mz: Array = co.get("median_z", [205, 211])
	var cz: Array = co.get("calcadao_z", [220, 230])
	var x0 := float(xr[0])
	var x1 := float(xr[1])
	var h := layout.sidewalk_h
	var x := x0
	# Em trechos de ~64 m para distribuir pelas células
	while x < x1 - 0.01:
		var xe := minf(x + 64.0, x1)
		_carriageway(batcher, Rect2(x, float(az[0]), xe - x, float(mz[0]) - float(az[0])))
		_carriageway(batcher, Rect2(x, float(mz[1]), xe - x, float(az[1]) - float(mz[1])))
		var cal := Rect2(x, float(cz[0]), xe - x, float(cz[1]) - float(cz[0]))
		_slab(batcher, cal, h, MeshBuilder.G_WAVES, false)
		var gc := batcher.mb("ground", Vector3(cal.get_center().x, 0, cal.get_center().y))
		# face do degrau do calçadão para a areia
		gc.add_wall(Vector2(xe, cal.end.y), Vector2(x, cal.end.y), -0.9, h, 0.0, Color.WHITE, Vector2(0, MeshBuilder.G_CURB), Vector3.BACK)
		gc.add_floor(x, cal.end.y - 0.25, xe, cal.end.y, h + 0.005, Color.WHITE, Vector2(0, MeshBuilder.G_CURB))
		x = xe
	_median(layout, batcher, float(mz[0]), float(mz[1]), h)
	# Faces laterais nas pontas do calçadão e do canteiro
	for end_x: float in [x0, x1]:
		var g := batcher.mb("ground", Vector3(end_x, 0, float(cz[0])))
		var n := Vector3.LEFT if end_x == x0 else Vector3.RIGHT
		g.add_wall(Vector2(end_x, float(cz[0])), Vector2(end_x, float(cz[1])), -0.9, h, 0.0, Color.WHITE, Vector2(0, MeshBuilder.G_CURB), n)
	_boundaries(layout, batcher)


## Canteiro central: grama entre as pistas; abre (asfalto) onde uma rua cruza e no retorno.
static func _median(layout: CityLayout, batcher: CellBatcher, z0: float, z1: float, h: float) -> void:
	for run in layout.median_runs():
		var x := run.x
		while x < run.y - 0.01:
			var xe := minf(x + 64.0, run.y)
			_slab(batcher, Rect2(x, z0, xe - x, z1 - z0), h, MeshBuilder.G_CONCRETE, true)
			var g := batcher.mb("ground", Vector3((x + xe) * 0.5, 0, (z0 + z1) * 0.5))
			g.add_floor(maxf(x, run.x + 1.2), z0 + 1.2, minf(xe, run.y - 1.2), z1 - 1.2, h + 0.01, Color.WHITE, Vector2(0, MeshBuilder.G_GRASS))
			x = xe
		for end: Array in [[run.x, Vector3.LEFT], [run.y, Vector3.RIGHT]]:
			var g := batcher.mb("ground", Vector3(end[0], 0, (z0 + z1) * 0.5))
			g.add_wall(Vector2(end[0], z0), Vector2(end[0], z1), -0.2, h, 0.0, Color.WHITE, Vector2(0, MeshBuilder.G_CURB), end[1])
	for rd in layout.avenue:
		if rd.kind != "segment":
			var r: Rect2 = rd.rect
			var gap := Rect2(r.position.x, z0, r.size.x, z1 - z0)
			var c := Vector3(gap.get_center().x, 0, gap.get_center().y)
			batcher.mb("ground", c).add_floor(gap.position.x, z0, gap.end.x, z1, 0.0, Color.WHITE, Vector2(0, MeshBuilder.G_ASPHALT))
			batcher.box_shape(c - Vector3(0, 0.25, 0), Vector3(gap.size.x, 0.5, gap.size.y))


static func _carriageway(batcher: CellBatcher, r: Rect2) -> void:
	var c3 := Vector3(r.get_center().x, 0, r.get_center().y)
	var g := batcher.mb("ground", c3)
	g.add_floor(r.position.x, r.position.y, r.end.x, r.end.y, 0.0, Color.WHITE, Vector2(0, MeshBuilder.G_ASPHALT))
	var zc := r.get_center().y
	var t := r.position.x + 1.0
	while t + 3.0 < r.end.x:
		g.add_floor(t, zc - 0.06, t + 3.0, zc + 0.06, 0.012, Color(0.92, 0.92, 0.9), Vector2(0, MeshBuilder.G_PAINT))
		t += 7.0
	batcher.box_shape(Vector3(c3.x, -0.25, c3.z), Vector3(r.size.x, 0.5, r.size.y))


static func _slab(batcher: CellBatcher, r: Rect2, h: float, kind: int, curbs: bool) -> void:
	var c3 := Vector3(r.get_center().x, 0, r.get_center().y)
	var g := batcher.mb("ground", c3)
	g.add_floor(r.position.x, r.position.y, r.end.x, r.end.y, h, Color.WHITE, Vector2(0, kind))
	var uv := Vector2(0, MeshBuilder.G_CURB)
	g.add_wall(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.position.y), -0.2, h, 0.0, Color.WHITE, uv, Vector3.FORWARD)
	if curbs:
		g.add_wall(Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.end.y), -0.2, h, 0.0, Color.WHITE, uv, Vector3.BACK)
	batcher.box_shape(Vector3(c3.x, (h - 0.6) * 0.5, c3.z), Vector3(r.size.x, h + 0.6, r.size.y))


## Paredes invisíveis: bordas do mapa (abertas onde uma região encosta na outra) e linha de mergulho no mar.
static func _boundaries(layout: CityLayout, batcher: CellBatcher) -> void:
	var hgt := 60.0
	var t := layout.terrain
	for reg in layout.regions:
		for out: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
			if out.y > 0.0 and reg.index == 0:
				continue                         # ao sul da primeira é o mar
			for run in _open_runs(layout, reg, out):
				var c := reg.bounds.get_center() + out * (reg.bounds.size * 0.5 + Vector2.ONE)
				var mid := (run.x + run.y) * 0.5
				if out.x > 0.0 and t.bay_x(mid) < reg.bounds.end.x:
					c.x += OFFSHORE              # quem passa voando do cais não bate no nada: cai na água
				if out.x != 0.0:
					batcher.box_shape(Vector3(c.x, hgt * 0.5 - 5.0, mid), Vector3(2.0, hgt, run.y - run.x))
				else:
					batcher.box_shape(Vector3(mid, hgt * 0.5 - 5.0, c.y), Vector3(run.y - run.x, hgt, 2.0))
	var b := layout.regions[0].bounds
	var x := b.position.x
	while x < b.end.x:
		var xe := minf(x + 40.0, b.end.x)
		var zm := t.shore_z((x + xe) * 0.5) + 7.0
		batcher.box_shape(Vector3((x + xe) * 0.5, 0.0, zm), Vector3(xe - x + 2.0, 8.0, 1.0))
		x = xe


## Os trechos do lado `out` da região que dão para fora do mapa, como (de, até) ao longo dele. Onde o mapa acaba na ponta
## do lado, a parede passa 20 m dela; onde outra região continua, só 1 m.
static func _open_runs(layout: CityLayout, reg: CityLayout.Region, out: Vector2) -> Array[Vector2]:
	var b := reg.bounds
	var along := 1 if out.x != 0.0 else 0
	var edge := b.get_center() + out * (b.size * 0.5 + Vector2.ONE * 0.5)
	var runs: Array[Vector2] = [Vector2(b.position[along] - 20.0, b.end[along] + 20.0)]
	for other in layout.regions:
		var o := other.bounds
		if other == reg or edge[1 - along] <= o.position[1 - along] or edge[1 - along] >= o.end[1 - along]:
			continue
		var left: Array[Vector2] = []
		for r in runs:
			if o.position[along] - r.x > 1.0:
				left.append(Vector2(r.x, minf(r.y, o.position[along] + 1.0)))
			if r.y - o.end[along] > 1.0:
				left.append(Vector2(maxf(r.x, o.end[along] - 1.0), r.y))
		runs = left
	return runs
