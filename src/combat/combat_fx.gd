class_name CombatFx
extends Node3D
## Efeitos curtos de um disparo: clarão na boca da arma, rastro, poeira ou faísca no impacto e o
## arco elétrico da Enguia. Peças recicladas (nada é criado durante o tiroteio) e nada gráfico:
## quem é atingido reage com o corpo, sem sangue.

const NODE := "EfeitosDeCombate"
const FLASHES := 5
const TRACERS := 7
const PUFFS := 12
const TRACER_SPEED := 170.0
const DUST := {"mundo": Color(0.78, 0.74, 0.68), "veiculo": Color(0.95, 0.85, 0.6), "objeto": Color(0.7, 0.62, 0.5)}

static var _soft: GradientTexture2D

var _flash: Array[Dictionary] = []
var _tracer: Array[Dictionary] = []
var _puff: Array[Dictionary] = []
var _arc: MeshInstance3D
var _arc_mesh: ImmediateMesh
var _arc_t := 0.0
var _arc_from := Vector3.ZERO
var _arc_to := Vector3.ZERO
var _rng := RandomNumberGenerator.new()


## Um por mundo, criado na primeira vez.
static func of(root: Node3D) -> CombatFx:
	var n := root.get_node_or_null(NODE) as CombatFx
	if n == null:
		n = CombatFx.new()
		n.name = NODE
		root.add_child(n)
	return n


func _ready() -> void:
	top_level = true
	for i in FLASHES:
		var d := _piece(_star_mesh(), true, Color(1.0, 0.82, 0.45))
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.78, 0.45)
		light.omni_range = 7.0
		light.shadow_enabled = false
		light.visible = false
		(d.node as Node3D).add_child(light)
		d["light"] = light
		_flash.append(d)
	for i in TRACERS:
		var box := BoxMesh.new()
		box.size = Vector3(0.018, 0.018, 1.0)
		_tracer.append(_piece(box, true, Color(1.0, 0.88, 0.6)))
	for i in PUFFS:
		var q := QuadMesh.new()
		q.size = Vector2(1, 1)
		var d := _piece(q, false, Color.WHITE)
		(d.mat as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		(d.mat as StandardMaterial3D).billboard_keep_scale = true
		(d.mat as StandardMaterial3D).albedo_texture = _soft_texture()
		_puff.append(d)
	_arc_mesh = ImmediateMesh.new()
	_arc = MeshInstance3D.new()
	_arc.mesh = _arc_mesh
	_arc.material_override = _material(true, Color(0.55, 0.8, 1.0))
	_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_arc)
	set_process(false)


static func _soft_texture() -> GradientTexture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_soft = GradientTexture2D.new()
		_soft.gradient = g
		_soft.width = 64
		_soft.height = 64
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
	return _soft


static func _material(additive: bool, col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = col
	return m


func _piece(mesh: Mesh, additive: bool, col: Color) -> Dictionary:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := _material(additive, col)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return {"node": mi, "mat": m, "t": 0.0, "life": 0.0}


## Três planos cruzados: um clarão que se lê de qualquer lado.
static func _star_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var a := PI * k / 3.0
		var side := Vector3(cos(a), sin(a), 0.0) * 0.075
		for tri: Array in [[Vector3(0, 0, 0.02), side - Vector3(0, 0, 0.07), Vector3(0, 0, -0.42)],
				[Vector3(0, 0, 0.02), -side - Vector3(0, 0, 0.07), Vector3(0, 0, -0.42)]]:
			for p: Vector3 in tri:
				st.add_vertex(p)
	return st.commit()


static func _free_piece(list: Array[Dictionary]) -> Dictionary:
	var best := list[0]
	for d in list:
		if float(d.life) <= 0.0:
			return d
		if float(d.life) - float(d.t) < float(best.life) - float(best.t):
			best = d
	return best


# ------------------------------------------------------------------ efeitos

func shot(muzzle: Vector3, hit: Dictionary) -> void:
	var to: Vector3 = hit.pos
	var dir := (to - muzzle).normalized()
	_start_flash(muzzle, dir)
	_start_tracer(muzzle, to)
	if String(hit.kind) in DUST:
		_start_dust(to, hit.normal, DUST[hit.kind], minf(muzzle.distance_to(to) / TRACER_SPEED, 0.12))
	set_process(true)


func arc(from: Vector3, to: Vector3) -> void:
	_arc_from = from
	_arc_to = to
	_arc_t = 0.45
	set_process(true)


func _start_flash(at: Vector3, dir: Vector3) -> void:
	var d := _free_piece(_flash)
	var n: MeshInstance3D = d.node
	d.t = 0.0
	d.life = 0.055
	n.global_transform = Transform3D(_look_basis(dir).rotated(dir, _rng.randf() * TAU), at)
	n.scale = Vector3.ONE * _rng.randf_range(0.85, 1.25)
	n.visible = true
	var light: OmniLight3D = d.light
	light.visible = int(Settings.profile.get("light_pool", 0)) > 0
	light.light_energy = 2.4


func _start_tracer(from: Vector3, to: Vector3) -> void:
	var dist := from.distance_to(to)
	if dist < 2.0:
		return
	var d := _free_piece(_tracer)
	d.t = 0.0
	d.life = dist / TRACER_SPEED
	d["from"] = from
	d["to"] = to
	d["len"] = minf(dist * 0.4, 4.5)
	(d.node as MeshInstance3D).visible = true


func _start_dust(at: Vector3, normal: Vector3, col: Color, delay: float) -> void:
	for k in 2:
		var d := _free_piece(_puff)
		d.t = -delay
		d.life = _rng.randf_range(0.35, 0.6)
		d["at"] = at + normal * 0.04
		d["vel"] = normal * _rng.randf_range(0.5, 1.4) + Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf_range(0.1, 0.7), _rng.randf_range(-0.4, 0.4))
		d["size"] = _rng.randf_range(0.22, 0.42)
		d["col"] = Color(col, 0.6)
		(d.node as MeshInstance3D).visible = false


static func _look_basis(dir: Vector3) -> Basis:
	return Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT)


func _process(delta: float) -> void:
	var busy := false
	for d in _flash:
		if float(d.life) <= 0.0:
			continue
		d.t = float(d.t) + delta
		if d.t >= d.life:
			_stop(d)
			(d.light as OmniLight3D).visible = false
			continue
		busy = true
	for d in _tracer:
		if float(d.life) <= 0.0:
			continue
		d.t = float(d.t) + delta
		if d.t >= d.life:
			_stop(d)
			continue
		busy = true
		var from: Vector3 = d.from
		var to: Vector3 = d.to
		var dir := (to - from).normalized()
		var head := minf(float(d.t) * TRACER_SPEED, from.distance_to(to))
		var tail := maxf(0.0, head - float(d.len))
		var n: MeshInstance3D = d.node
		n.global_transform = Transform3D(_look_basis(dir).scaled_local(Vector3(1, 1, maxf(head - tail, 0.05))), from + dir * (head + tail) * 0.5)
	for d in _puff:
		if float(d.life) <= 0.0:
			continue
		d.t = float(d.t) + delta
		if d.t >= d.life:
			_stop(d)
			continue
		busy = true
		if float(d.t) < 0.0:
			continue
		var k := float(d.t) / float(d.life)
		var n: MeshInstance3D = d.node
		n.visible = true
		n.global_position = (d.at as Vector3) + (d.vel as Vector3) * float(d.t) * (1.0 - 0.4 * k)
		n.scale = Vector3.ONE * float(d.size) * (0.4 + 1.1 * sqrt(k))
		(d.mat as StandardMaterial3D).albedo_color = Color(d.col, (d.col as Color).a * (1.0 - k))
	if _arc_t > 0.0:
		_arc_t -= delta
		_draw_arc()
		busy = busy or _arc_t > 0.0
	if not busy:
		set_process(false)


func _stop(d: Dictionary) -> void:
	d.life = 0.0
	(d.node as MeshInstance3D).visible = false


func _draw_arc() -> void:
	_arc_mesh.clear_surfaces()
	if _arc_t <= 0.0:
		return
	var dir := _arc_to - _arc_from
	var side := dir.cross(Vector3.UP).normalized()
	for strand in 2:
		_arc_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		for i in 13:
			var k := i / 12.0
			var loose := sin(k * PI) * 0.13
			_arc_mesh.surface_add_vertex(_arc_from + dir * k + side * _rng.randf_range(-loose, loose)
				+ Vector3.UP * _rng.randf_range(-loose, loose))
		_arc_mesh.surface_end()
