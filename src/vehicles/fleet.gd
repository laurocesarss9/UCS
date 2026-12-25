class_name Fleet
extends Node3D
## A frota: todos os carros que o jogador não dirige, estacionados e do trânsito. Cada modelo é uma MultiMesh
## por nível de detalhe; nenhum carro tem nó próprio. Os estacionados são corpos parados e os do trânsito,
## corpos levados pelo Traffic.
##
## Um carro prestes a ser atingido por um Vehicle solto acorda: vira ele também um Vehicle, com física,
## amassados e tudo (`MAX_AWAKE`, ou um pouco mais se todos estão à vista). Enquanto está acordado, o trânsito e os
## pedestres o contornam. Parado e fora da vista, volta para a frota e para a vaga dele. Os do trânsito têm dono
## (`FleetCar.owner`), que decide quando voltam a andar (`resume`).

signal crowded_out(car: FleetCar)        # carros soltos demais: o dono deste precisa desistir dele

const Detail := CarBody.Detail
const GRID := 32.0                       # malha de busca (m)
const NEAR := 26.0                       # alcance de cada nível, vezes a escala do perfil
const MID := 85.0
const FAR := 320.0
const REDRAW := 0.25                     # estacionados: de quanto em quanto tempo refaz os níveis (s)
const REDRAW_MOVE := 3.0                 # ou quando a câmera anda isto (m)
const MAX_AWAKE := 6                     # soltos ao mesmo tempo, fora os que estão em serviço...
const MOST_AWAKE := 12                   # ... ou até estes, para não apagar um que está à vista
const LOOKAHEAD := 0.45                  # segundos à frente em que um choque é previsto
const REST_AFTER := 4.0                  # parado há este tempo e longe da vista, volta a dormir
const REST_FAR := 45.0


## Carros de um modelo num nível.
class Batch:
	const ROW := FleetCar.ROW

	var mm := MultiMesh.new()
	var node := MultiMeshInstance3D.new()
	var buf := PackedFloat32Array()
	var room := 0

	func _init(mesh: Mesh, parent: Node3D, title: String, shadows: bool, reach: AABB) -> void:
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true                 # sempre branca: ver FleetCar.write
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.custom_aabb = reach
		node.name = title
		node.multimesh = mm
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		parent.add_child(node)

	func flush() -> void:
		@warning_ignore("integer_division")
		var n := buf.size() / ROW
		node.visible = n > 0
		if n == 0:
			return
		if n > room:
			room = nearest_po2(n)
			mm.instance_count = room
		mm.visible_instance_count = n
		buf.resize(room * ROW)
		RenderingServer.multimesh_set_buffer(mm.get_rid(), buf)
		buf.clear()


var layout: CityLayout
var parked: Array[FleetCar] = []
var moving: Array[FleetCar] = []
var awake: Array[FleetCar] = []

var _grid: Dictionary = {}               # Vector2i → Array[FleetCar] (só os estacionados)
var _batches: Dictionary = {}            # "modelo/nível/movimento" → Batch
var _shapes: Dictionary = {}             # modelo → [ConvexPolygonShape3D]
var _rest: Dictionary = {}               # FleetCar → segundos parado
var _leaving: Array[FleetCar] = []       # carros de uma cena que acabou: somem fora da vista
var _astray: Array[FleetCar] = []        # dormem fora da vaga: voltam para ela quando ninguém vê
var _t := 0.0
var _last_eye := Vector3.INF
var _scale := 1.0
var _reach := AABB()
var _lights := FleetLights.new()


# ------------------------------------------------------------------ montagem

## Modelos e níveis de que a cidade precisa, esculpidos em segundo plano (World chama no começo da carga).
static func warm_up(kinds: Array) -> void:
	var want := {}
	for k: String in kinds:
		want[k] = [Detail.HERO, Detail.NEAR, Detail.MID, Detail.FAR]
	VehicleCatalog.warm_up(want)


func setup(l: CityLayout) -> void:
	name = "Frota"
	layout = l
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_reach = AABB(Vector3(l.bounds.position.x, -5.0, l.bounds.position.y), Vector3(l.bounds.size.x, 60.0, l.bounds.size.y))
	add_child(_lights)
	_lights.setup(_reach)
	for car: Dictionary in l.cars:
		if String(car.get("id", "")) == "":
			park(car)
	EventBus.settings_changed.connect(_on_settings)
	_on_settings()


func _on_settings() -> void:
	_scale = clampf(float(Settings.profile.get("detail_distance", 160.0)) / 160.0, 0.5, 1.4)
	_last_eye = Vector3.INF
	_lights.apply_profile()
	var on := bool(Settings.profile.get("shadows", true))
	for k: String in _batches:
		(_batches[k] as Batch).node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on and not k.contains("/%d/" % Detail.FAR) \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _exit_tree() -> void:
	VehicleCatalog.drop_jobs()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for c in parked + moving:
			_drop_body(c)


## Estaciona um carro: {kind, pos, yaw, color, seed}, como em CityLayout.cars.
func park(car: Dictionary) -> FleetCar:
	var c := FleetCar.new()
	c.kind = String(car.get("kind", "sedan"))
	if not VehicleCatalog.has_model(c.kind):
		c.kind = "sedan"
	c.paint = VehicleCatalog.paint_index(car.get("color", Color.WHITE))
	var pos: Vector3 = car.get("pos", Vector3.ZERO)
	var h := hash(Vector2i(roundi(pos.x * 10.0), roundi(pos.z * 10.0)))
	c.plate = h % VehicleCatalog.PLATES
	c.spin = float(h % 97) * 0.07
	c.steer = [0.0, 0.0, 0.0, 0.32, -0.28, 0.12][(h >> 8) % 6]
	c.measure()
	c.home = Transform3D(Basis(Vector3.UP, float(car.get("yaw", 0.0))), pos)
	c.parks = true
	_go_home(c)
	return c


func _go_home(c: FleetCar) -> void:
	c.at = c.home
	if c.tread > 0.0:                        # no descanso, com o guidão virado para o lado dele
		c.bank = Motorcycle.REST
		c.steer = 0.42
	_settle_in(c)


func _settle_in(c: FleetCar) -> void:
	c.moving = false
	c.before = c.at
	c.lights = 0
	c.row.clear()
	c.write(c.row, c.at)
	c.cell = _cell(c.at.origin)
	if not _grid.has(c.cell):
		_grid[c.cell] = []
	(_grid[c.cell] as Array).append(c)
	parked.append(c)
	_add_body(c, false)
	_last_eye = Vector3.INF


## Carro novo no trânsito (quem o leva é o Traffic, com carry()).
func add_moving(kind: String, paint: int, plate: int, at: Transform3D) -> FleetCar:
	var c := FleetCar.new()
	c.kind = kind
	c.paint = paint
	c.plate = plate
	c.measure()
	c.at = at
	c.before = at
	c.moving = true
	moving.append(c)
	_add_body(c, true)
	return c


func remove(c: FleetCar) -> void:
	if c.awake != null and is_instance_valid(c.awake):
		c.awake.queue_free()
		c.awake = null
	awake.erase(c)
	_astray.erase(c)
	_rest.erase(c)
	_forget(c)


## Some assim que ninguém estiver olhando.
func send_away(c: FleetCar) -> void:
	_leaving.append(c)


func _forget(c: FleetCar) -> void:
	_drop_body(c)
	if c.moving:
		moving.erase(c)
	else:
		parked.erase(c)
		if _grid.has(c.cell):
			(_grid[c.cell] as Array).erase(c)
		_last_eye = Vector3.INF


# ------------------------------------------------------------------ corpos

func _add_body(c: FleetCar, kinematic: bool) -> void:
	if not is_inside_tree():
		return
	var b := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(b, PhysicsServer3D.BODY_MODE_KINEMATIC if kinematic else PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_collision_layer(b, Vehicle.TRAFFIC if kinematic else Vehicle.LAYER)
	PhysicsServer3D.body_set_collision_mask(b, 0)
	for s: Shape3D in VehicleCatalog.hull_shapes(c.kind):
		PhysicsServer3D.body_add_shape(b, s.get_rid())
	PhysicsServer3D.body_set_state(b, PhysicsServer3D.BODY_STATE_TRANSFORM, c.at)
	PhysicsServer3D.body_set_space(b, get_world_3d().space)
	c.body = b


## Carro do trânsito parado há um tempo: passa a segurar também a câmera e quem procura lugar para ficar.
func set_solid(c: FleetCar, on: bool) -> void:
	if on != c.solid and c.body.is_valid():
		c.solid = on
		PhysicsServer3D.body_set_collision_layer(c.body, Vehicle.TRAFFIC | (Vehicle.LAYER if on else 0))


func _drop_body(c: FleetCar) -> void:
	if c.body.is_valid():
		PhysicsServer3D.free_rid(c.body)
	c.body = RID()


## Próximo lugar de um carro do trânsito (chamado no passo de física).
func carry(c: FleetCar, to: Transform3D) -> void:
	c.before = c.at
	c.at = to
	if c.body.is_valid():
		PhysicsServer3D.body_set_state(c.body, PhysicsServer3D.BODY_STATE_TRANSFORM, to)


# ------------------------------------------------------------------ busca

static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / GRID), floori(p.z / GRID))


## Estacionados a até `r` metros de `p` (pelo centro do carro).
func parked_near(p: Vector3, r: float) -> Array[FleetCar]:
	var out: Array[FleetCar] = []
	var a := _cell(p - Vector3(r, 0, r))
	var b := _cell(p + Vector3(r, 0, r))
	for x in range(a.x, b.x + 1):
		for z in range(a.y, b.y + 1):
			for c: FleetCar in _grid.get(Vector2i(x, z), []):
				if c.at.origin.distance_squared_to(p) <= r * r:
					out.append(c)
	return out


## Todos (parados e em movimento) a até `r` metros.
func near(p: Vector3, r: float) -> Array[FleetCar]:
	var out := parked_near(p, r)
	for c in moving:
		if c.at.origin.distance_squared_to(p) <= r * r:
			out.append(c)
	return out


## Dois carros vistos de cima se encostam? (retângulos girados, com folga)
static func touching(a: Transform3D, ha: Vector3, b: Transform3D, hb: Vector3, gap: float) -> bool:
	var d := Vector2(b.origin.x - a.origin.x, b.origin.z - a.origin.z)
	var ax := Vector2(a.basis.x.x, a.basis.x.z).normalized()
	var az := Vector2(a.basis.z.x, a.basis.z.z).normalized()
	var bx := Vector2(b.basis.x.x, b.basis.x.z).normalized()
	var bz := Vector2(b.basis.z.x, b.basis.z.z).normalized()
	for axis: Vector2 in [ax, az, bx, bz]:
		var ra := absf(axis.dot(ax)) * ha.x + absf(axis.dot(az)) * ha.z
		var rb := absf(axis.dot(bx)) * hb.x + absf(axis.dot(bz)) * hb.z
		if absf(axis.dot(d)) > ra + rb + gap:
			return false
	return absf(b.origin.y - a.origin.y) < 2.5


# ------------------------------------------------------------------ acordar e dormir

func _physics_process(delta: float) -> void:
	for v: Vehicle in Vehicle.loose:
		if is_instance_valid(v):
			_foresee(v)
	for i in range(awake.size() - 1, -1, -1):
		_watch_awake(awake[i], delta)


## Quem está no caminho deste veículo nos próximos instantes acorda antes do choque.
func _foresee(v: Vehicle) -> void:
	var speed := v.linear_velocity.length()
	var h := v.footprint_half()
	var here := v.footprint()
	for c in awake:
		# já acordou e parou: o corpo congelado seria uma parede
		if c.awake != v and is_instance_valid(c.awake) and c.awake.is_parked() and speed > 0.5 \
				and touching(here.translated(v.linear_velocity * 0.1), h, c.awake.footprint(), c.awake.footprint_half(), 0.15 + minf(speed * 0.03, 0.4)):
			var push := c.awake.mover.velocity() if c.owner == null else c.awake.speed * -c.awake.global_transform.basis.z
			c.awake.release()
			c.awake.start_moving(push)
	for c in near(here.origin, 7.5 + speed * LOOKAHEAD + (6.0 if not moving.is_empty() else 0.0)):
		var drift := c.velocity(get_physics_process_delta_time())
		var closing := (v.linear_velocity - drift).length()
		if closing < 0.55 or c.at.origin.distance_to(here.origin) > 7.5 + closing * LOOKAHEAD:
			continue
		if speed < 0.3 and drift.dot(c.at.origin - here.origin) > 0.0:
			continue                         # parado ao lado de quem está indo embora
		var steps := 1 + ceili(closing * LOOKAHEAD / 2.0)
		for k in steps + 1:
			var t := LOOKAHEAD * k / steps
			var to := Transform3D(here.basis, here.origin + (v.linear_velocity - drift) * t)
			if touching(to, h, c.at, c.half, 0.12 + minf(speed * 0.02, 0.3)):
				wake(c)
				break


## Vira um Vehicle completo, com a velocidade que tinha.
func wake(c: FleetCar) -> Vehicle:
	if c.awake != null:
		return c.awake
	var loose: int = awake.reduce(func(n: int, o: FleetCar) -> int: return n + int(not o.pinned), 0)
	if loose >= MAX_AWAKE:
		var o := _calmest()
		if loose >= MOST_AWAKE or not _in_view(o.awake.global_position):
			_sleep(o)
	var speed := c.velocity(get_physics_process_delta_time())
	var v := _become_vehicle(c)
	v.manned = c.lights & FleetCar.DRIVER != 0
	v.visual.open_leaves(c.open > 0.0, c.open)
	v.release()
	v.start_moving(speed)
	return v


func _become_vehicle(c: FleetCar) -> Vehicle:
	var v := Vehicle.create(c.kind)
	v.setup({"kind": c.kind, "pos": c.at.origin, "yaw": 0.0, "color": c.color(), "plate": c.plate})
	v.name = "Acordado"
	v.dead_lamp = c.lights & FleetCar.DEAD_LAMP != 0
	_forget(c)
	add_child(v)
	v.global_transform = c.at
	v.reset_physics_interpolation()
	for w in v.wheels:
		w.spin = c.spin
		w.steer = c.steer if w.front else 0.0
	if v is Motorcycle:
		(v as Motorcycle).bank = c.bank
		(v as Motorcycle).stand = 0.0 if c.lights & FleetCar.DRIVER else 1.0
	c.awake = v
	awake.append(c)
	_rest[c] = 0.0
	return v


## Vira um Vehicle parado, para um dono que o leva pela rua (viatura em serviço). Fica assim até unpin().
func embody(c: FleetCar) -> Vehicle:
	c.pinned = true
	return c.awake if c.awake != null else _become_vehicle(c)


func unpin(c: FleetCar) -> void:
	c.pinned = false


## O carro do trânsito que tinha acordado volta a ser levado pelo dono, de onde está.
func resume(c: FleetCar) -> void:
	var v := c.awake
	c.at = v.global_transform.orthonormalized()
	c.before = c.at
	c.awake = null
	awake.erase(c)
	_rest.erase(c)
	v.queue_free()
	c.moving = true
	c.solid = false
	moving.append(c)
	_add_body(c, true)


## O que está parado há mais tempo, ou o mais longe do jogador: um que ninguém vê, se houver; de preferência, sem dono e com
## a vaga livre.
func _calmest() -> FleetCar:
	var best := awake[0]
	var score := -INF
	var eye := _eye()
	for c in awake:
		if c.pinned:
			continue
		var s := float(_rest[c]) * 10.0 + c.awake.global_position.distance_to(eye) - (60.0 if c.owner != null else 0.0) \
			- (1e6 if _in_view(c.awake.global_position) else 0.0) - (300.0 if c.parks and not _is_free(c) else 0.0)
		if s > score:
			score = s
			best = c
	return best


func _watch_awake(c: FleetCar, delta: float) -> void:
	var v := c.awake
	if v == null or not is_instance_valid(v):
		awake.erase(c)
		_rest.erase(c)
		return
	if not v.is_parked():
		_rest[c] = 0.0
		return
	_rest[c] = float(_rest[c]) + delta
	if c.owner != null or float(_rest[c]) < REST_AFTER or not _is_unseen(v.global_position):
		return
	if c.parks and not (_is_unseen(c.home.origin) and _is_free(c)):
		_rest[c] = REST_AFTER - 1.0          # a vaga está ocupada: segue acordado, para o trânsito o ver, e tenta de novo daqui a pouco
	else:
		_sleep(c)


## De volta à frota, onde parou; daí, sem ninguém olhando, vai para a vaga (ver _tidy_up).
func _sleep(c: FleetCar) -> void:
	if c.owner != null:
		crowded_out.emit(c)
		return
	var v := c.awake
	c.at = v.global_transform.orthonormalized()
	c.spin = v.wheels[2].spin
	c.steer = v.wheels[0].steer
	c.bank = (v as Motorcycle).bank if v is Motorcycle else 0.0
	c.foot = 0.0
	c.awake = null
	awake.erase(c)
	_rest.erase(c)
	v.queue_free()
	_settle_in(c)
	if c.parks:
		_astray.append(c)


## Põe na vaga os que dormem fora dela, longe e sem ninguém ver, se ela está livre.
func _tidy_up() -> void:
	for i in range(_astray.size() - 1, -1, -1):
		var c := _astray[i]
		if c.awake != null:
			_astray.remove_at(i)             # bateram nele de novo
		elif _is_unseen(c.at.origin) and _is_unseen(c.home.origin) and _is_free(c):
			_astray.remove_at(i)
			_forget(c)
			_go_home(c)


func _is_unseen(p: Vector3) -> bool:
	return p.distance_to(_eye()) > REST_FAR and not _in_view(p)


## Não há nenhum veículo na vaga de `c`?
func _is_free(c: FleetCar) -> bool:
	for o in parked_near(c.home.origin, 8.0):
		if o != c and touching(c.home, c.half, o.at, o.half, 0.0):
			return false
	return not RoadMover.near(c.home.origin, 3.0).any(func(m: RoadMover) -> bool:
		return touching(c.home, c.half, Transform3D(Basis(m.right, Vector3.UP, -m.fwd), m.pos), Vector3(m.half.x, 1.0, m.half.y), 0.0))


## Tudo de volta ao lugar do mapa (novo jogo).
func reset() -> void:
	for c in awake.duplicate():
		remove(c)
	for c in parked.duplicate():
		_drop_body(c)
	parked.clear()
	_astray.clear()
	_grid.clear()
	for car: Dictionary in layout.cars:
		if String(car.get("id", "")) == "":
			park(car)


# ------------------------------------------------------------------ desenho

func _eye() -> Vector3:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		return cam.global_position
	return WorldRegistry.player.global_position if WorldRegistry.player != null else Vector3.ZERO


func _in_view(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(p + Vector3(0, 0.8, 0))


func _batch(kind: String, level: int, mobile: bool) -> Batch:
	var key := "%s/%d/%s" % [kind, level, "anda" if mobile else "parado"]
	if not _batches.has(key):
		_batches[key] = Batch.new(VehicleCatalog.kit(kind, level).body, self, key.replace("/", "_"),
			level != Detail.FAR and bool(Settings.profile.get("shadows", true)), _reach)
	return _batches[key]


func _level_for(d: float) -> int:
	if d < NEAR * _scale:
		return Detail.NEAR
	return Detail.MID if d < MID * _scale else (Detail.FAR if d < FAR * _scale else -1)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	var zoom := tan(deg_to_rad(cam.fov) * 0.5) / 0.7
	_t -= delta
	if _t <= 0.0 or _last_eye.distance_squared_to(eye) > REDRAW_MOVE * REDRAW_MOVE:
		_t = REDRAW
		_last_eye = eye
		for i in range(_leaving.size() - 1, -1, -1):
			var c := _leaving[i]
			if c.awake == null and (not _in_view(c.at.origin) or c.at.origin.distance_to(eye) > 120.0):
				_leaving.remove_at(i)
				remove(c)
		_tidy_up()
		_draw_parked(eye, zoom)
	if not moving.is_empty() or _drew_moving:
		_draw_moving(eye, zoom, delta)


var _drew_moving := false


func _draw_parked(eye: Vector3, zoom: float) -> void:
	var r := FAR * _scale / maxf(zoom, 0.35)
	var a := _cell(eye - Vector3(r, 0, r))
	var b := _cell(eye + Vector3(r, 0, r))
	for x in range(a.x, b.x + 1):
		for z in range(a.y, b.y + 1):
			var list: Array = _grid.get(Vector2i(x, z), [])
			for c: FleetCar in list:
				var level := _level_for(c.at.origin.distance_to(eye) * zoom / c.bulk)
				if level >= 0:
					_batch(c.kind, level, false).buf.append_array(c.row)
	for k: String in _batches:
		if k.ends_with("parado"):
			(_batches[k] as Batch).flush()


func _draw_moving(eye: Vector3, zoom: float, delta: float) -> void:
	var f := Engine.get_physics_interpolation_fraction()
	for c in moving:
		var d := c.at.origin.distance_to(eye) * zoom
		var level := _level_for(d / c.bulk)
		if level < 0:
			continue
		var xf := c.before.interpolate_with(c.at, f)
		c.write(_batch(c.kind, level, true).buf, xf)
		if c.lights & Vehicle.Light.HEAD:
			_lights.add(c, xf, d)
	_lights.add_vehicles(eye)
	_lights.flush(delta)
	_drew_moving = not moving.is_empty()
	for k: String in _batches:
		if k.ends_with("anda"):
			(_batches[k] as Batch).flush()


func summary() -> String:
	return "Frota: %d parados, %d no trânsito, %d soltos" % [parked.size(), moving.size(), awake.size()]
