class_name CoastBuilder
extends RefCounted
## Orla: Avenida Oceânica (duas pistas e canteiro central), calçadão de ondas em pedra
## portuguesa, degrau para a areia e limites invisíveis no mar e nas bordas do mapa.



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
		var med := Rect2(x, float(mz[0]), xe - x, float(mz[1]) - float(mz[0]))
		_slab(batcher, med, h, MeshBuilder.G_CONCRETE, true)
		var g := batcher.mb("ground", Vector3(med.get_center().x, 0, med.get_center().y))
		g.add_floor(x, float(mz[0]) + 1.2, xe, float(mz[1]) - 1.2, h + 0.01, Color.WHITE, Vector2(0, MeshBuilder.G_GRASS))
		var cal := Rect2(x, float(cz[0]), xe - x, float(cz[1]) - float(cz[0]))
		_slab(batcher, cal, h, MeshBuilder.G_WAVES, false)
		var gc := batcher.mb("ground", Vector3(cal.get_center().x, 0, cal.get_center().y))
		# face do degrau do calçadão para a areia
		gc.add_wall(Vector2(xe, cal.end.y), Vector2(x, cal.end.y), -0.9, h, 0.0, Color.WHITE, Vector2(0, MeshBuilder.G_CURB), Vector3.BACK)
		gc.add_floor(x, cal.end.y - 0.25, xe, cal.end.y, h + 0.005, Color.WHITE, Vector2(0, MeshBuilder.G_CURB))
		x = xe
	# Faces laterais nas pontas do calçadão e do canteiro
	for end_x: float in [x0, x1]:
		var g := batcher.mb("ground", Vector3(end_x, 0, float(cz[0])))
		var n := Vector3.LEFT if end_x == x0 else Vector3.RIGHT
		g.add_wall(Vector2(end_x, float(cz[0])), Vector2(end_x, float(cz[1])), -0.9, h, 0.0, Color.WHITE, Vector2(0, MeshBuilder.G_CURB), n)
	_boundaries(layout, batcher)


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


## Paredes invisíveis: bordas do mapa e linha de mergulho no mar.
static func _boundaries(layout: CityLayout, batcher: CellBatcher) -> void:
	var b := layout.bounds
	var hgt := 60.0
	batcher.box_shape(Vector3(b.position.x - 1.0, hgt * 0.5 - 5.0, b.get_center().y), Vector3(2.0, hgt, b.size.y + 40.0))
	batcher.box_shape(Vector3(b.end.x + 1.0, hgt * 0.5 - 5.0, b.get_center().y), Vector3(2.0, hgt, b.size.y + 40.0))
	batcher.box_shape(Vector3(b.get_center().x, hgt * 0.5 - 5.0, b.position.y - 1.0), Vector3(b.size.x + 40.0, hgt, 2.0))
	var t := layout.terrain
	var x := b.position.x
	while x < b.end.x:
		var xe := minf(x + 40.0, b.end.x)
		var zm := t.shore_z((x + xe) * 0.5) + 7.0
		batcher.box_shape(Vector3((x + xe) * 0.5, 0.0, zm), Vector3(xe - x + 2.0, 8.0, 1.0))
		x = xe
