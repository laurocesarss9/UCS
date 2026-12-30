class_name VehicleCatalog
extends RefCounted
## Modelos de veículos: dados (data/vehicles/modelos.json), malhas por nível de detalhe e materiais.
## Cada carroceria é esculpida uma vez (CarBody), de preferência em segundo plano (warm_up), e fica guardada.
##
## Um "kit" é o que se precisa para desenhar um modelo num nível:
##   HERO (carro dirigível): malhas separadas do corpo, portas, vidros, roda e volante, mais os volumes de colisão;
##   NEAR, MID e FAR (frota): uma malha só, com as rodas dentro dela, para MultiMesh ou de longe.

const PATH := "res://data/vehicles/modelos.json"
const TEXTURES := "res://assets/vehicles/"
const PAINT_SHADER := "res://shaders/vehicle.gdshader"
const FLEET_SHADER := "res://shaders/vehicle_fleet.gdshader"
const GLASS_SHADER := "res://shaders/vehicle_glass.gdshader"
const Detail := CarBody.Detail

## Cores de fábrica da frota. O índice viaja no INSTANCE_CUSTOM de cada carro (vehicle_fleet.gdshader).
const PAINTS := ["#F2F2F0", "#C9CCCF", "#8E9399", "#1E2226", "#7A1E22", "#24415F", "#5E6B5C", "#B9B1A3", "#F2C230", "#F0F0EE",
	"#4A3B33", "#A8551E", "#D9D3C2", "#2F3E36", "#9FB4C4", "#5A1B2C"]
const PAINT_NAMES := ["branc{o}", "prata", "cinza", "pret{o}", "vinho", "azul-marinho", "verde-oliva", "bege", "amarel{o}", "branc{o}",
	"marrom", "cor de cobre", "creme", "verde-escur{o}", "azul-clar{o}", "bordô"]
const PAINT_SLOTS := 16                     # quantas cores cabem no número que vai para o sombreador
const PLATES := 128                         # placas desenhadas (tools/vehicles/gen_liveries.py)
const PLATE_TEXTS := "res://data/vehicles/placas.json"

static var _models: Dictionary = {}
static var _kits: Dictionary = {}           # "modelo/nível" → kit pronto
static var _raw: Dictionary = {}            # "modelo/nível" → geometria esperando virar malha
static var _tasks: Dictionary = {}          # "modelo/nível" → tarefa em segundo plano
static var _lock := Mutex.new()
static var _fleet_materials: Dictionary = {}
static var _fleet_glass: ShaderMaterial
static var _crowding := 0.6
static var _palette: ImageTexture
static var _plate_texts: Array = []
static var _hulls: Dictionary = {}          # modelo → volumes de colisão, os mesmos para todos os carros
static var _forms: Dictionary = {}          # modelo → curvas da carroceria (CarForm), para medir


static func models() -> Dictionary:
	if _models.is_empty():
		_models = Util.load_json(PATH)
	return _models


static func has_model(id: String) -> bool:
	return models().has(id)


static func model(id: String) -> Dictionary:
	if not has_model(id):
		push_warning("[Veículos] modelo desconhecido: %s" % id)
		return models().sedan
	return models()[id]


## O que está escrito na placa `i`.
static func plate_text(i: int) -> String:
	if _plate_texts.is_empty():
		_plate_texts = Util.load_json(PLATE_TEXTS)
	return String(_plate_texts[i % _plate_texts.size()])


## A placa em que está escrito `text` (−1: nenhuma).
static func plate_index(text: String) -> int:
	plate_text(0)
	return _plate_texts.find(text)


## Como se diz qual é o carro: "sedã prata", "picape branca".
static func describe(id: String, paint: int) -> String:
	var m := model(id)
	return "%s %s" % [m.type, String(PAINT_NAMES[paint]).format({"o": m.ending}, "{_}")]


## É moto? (MotoBody no lugar de CarBody; Motorcycle no de Vehicle)
static func is_moto(id: String) -> bool:
	return (model(id).form as Dictionary).has("moto")


static func dims(id: String) -> Vector3:
	return kit(id, Detail.MID).dims


static func half_size(id: String) -> Vector3:
	var f: Dictionary = model(id).form
	var d: Vector3 = _kits[id + "/%d" % Detail.HERO].dims if _kits.has(id + "/%d" % Detail.HERO) else Vector3(float(f.width), 1.5, float(f.length))
	return d * 0.5


## Volumes de colisão do modelo.
static func hull_shapes(id: String) -> Array:
	if not _hulls.has(id):
		var list := []
		for points: PackedVector3Array in kit(id, Detail.HERO).hulls:
			var s := ConvexPolygonShape3D.new()
			s.points = points
			list.append(s)
		_hulls[id] = list
	return _hulls[id]


## Altura da chapa do teto em (x, z), no espaço do carro.
static func roof_over(id: String, x: float, z: float) -> float:
	if not _forms.has(id):
		_forms[id] = CarForm.new(model(id).form)
	return (_forms[id] as CarForm).roof_y(x, z)


## Cor da frota mais próxima de `c`.
static func paint_index(c: Color) -> int:
	var best := 0
	var near := INF
	for i in PAINTS.size():
		var p := Color(PAINTS[i])
		var d := (p.r - c.r) ** 2 + (p.g - c.g) ** 2 + (p.b - c.b) ** 2
		if d < near:
			near = d
			best = i
	return best


# ------------------------------------------------------------------ malhas

## Esculpe em segundo plano os modelos e níveis pedidos ({modelo: [níveis]}).
static func warm_up(want: Dictionary) -> void:
	models()
	for id: String in want:
		for d: int in want[id]:
			var key := "%s/%d" % [id, d]
			if _kits.has(key) or _tasks.has(key):
				continue
			_tasks[key] = WorkerThreadPool.add_task(func() -> void:
				var raw := _sculpt(id, d)
				_lock.lock()
				_raw[key] = raw
				_lock.unlock(), false, "veículo " + key)


static func ready(id: String, detail: int) -> bool:
	var key := "%s/%d" % [id, detail]
	return _kits.has(key) or (_tasks.has(key) and WorkerThreadPool.is_task_completed(_tasks[key]))


static func kit(id: String, detail: int) -> Dictionary:
	var key := "%s/%d" % [id, detail]
	if _kits.has(key):
		return _kits[key]
	var raw: Dictionary = {}
	if _tasks.has(key):
		WorkerThreadPool.wait_for_task_completion(_tasks[key])
		_tasks.erase(key)
		_lock.lock()
		raw = _raw.get(key, {})
		_raw.erase(key)
		_lock.unlock()
	if raw.is_empty():
		raw = _sculpt(id, detail)
	var out := {}
	for k: String in raw:
		if raw[k] is Dictionary and k in ["solid", "glass"]:
			out[k] = {}
			for part: int in raw[k]:
				out[k][part] = (raw[k][part] as MeshBuilder).commit()
		elif raw[k] is MeshBuilder:
			out[k] = (raw[k] as MeshBuilder).commit()
		else:
			out[k] = raw[k]
	if raw.has("body"):               # frota: a lataria e, de perto, os vidros são duas superfícies da mesma malha
		var mesh: ArrayMesh = out.body
		mesh.surface_set_material(0, fleet_material(id))
		if raw.has("panes"):
			(raw.panes as MeshBuilder).commit(fleet_glass(), mesh)
			out.erase("panes")
	_kits[key] = out
	return out


## Geometria de um modelo num nível (roda em qualquer thread).
static func _sculpt(id: String, detail: int) -> Dictionary:
	var m := model(id)
	if is_moto(id):
		return _sculpt_moto(m, detail)
	var b := CarBody.build(m, detail)
	var f := b.form
	var out := {"dims": b.dims(), "hubs": b.hubs(), "wheel_r": f.wheel_r}
	var rim := String(m.get("rim", "liga"))
	if detail == Detail.HERO:
		out.hinges = b.hinges()
		for list: Dictionary in [b.shell.solid, b.shell.glass]:
			for part: int in list:
				if part != CarShell.Part.BODY:
					var mb: MeshBuilder = list[part]
					mb.verts = Transform3D(Basis.IDENTITY, -(out.hinges[part] as Vector3)) * mb.verts
		out.solid = b.shell.solid
		out.glass = b.shell.glass
		var wheel := MeshBuilder.new()
		CarWheel.build(wheel, Transform3D.IDENTITY, f.wheel_r, f.wheel_w, rim, 0)
		out.wheel = wheel
		if m.has("cabin"):
			var ring := MeshBuilder.new()
			CarCabin.wheel_ring(ring, Transform3D.IDENTITY, float(m.cabin.get("wheel_r", 0.18)))
			out.steering = ring
			out.steering_xf = CarCabin.wheel_xf(b)
		out.hulls = b.collision_hulls()
		return out
	var mb := b.shell.builder(CarShell.Part.BODY)
	for hub: Vector3 in out.hubs:
		var w := MeshBuilder.new()
		var xf := Transform3D(Basis(Vector3.UP, PI if hub.x < 0.0 else 0.0), hub)
		CarWheel.build(w, xf, f.wheel_r, f.wheel_w, rim, 2 if detail == Detail.FAR else 1, Vector2(0.0, 2.0 if hub.z < 0.0 else 1.0))
		w.uvs.fill(Vector2(hub.z, hub.y))
		mb.append_builder(w)
	out.body = mb
	if b.shell.glass.has(CarShell.Part.BODY):
		out.panes = b.shell.glass[CarShell.Part.BODY]
	return out


## O mesmo para uma moto. HERO: `joints` diz onde as peças que se mexem estão presas (MotoVisual), e a geometria delas já
## vem medida a partir dali. Quem dirige vai na malha, de capacete, em todos os níveis.
static func _sculpt_moto(m: Dictionary, detail: int) -> Dictionary:
	var b := MotoBody.build(m, detail)
	var out := {"dims": b.dims(), "hubs": b.hubs(), "wheel_r": b.wheel_r}
	b.crew(b.shell.builder(CarShell.Part.BODY))
	if detail == Detail.HERO:
		out.hinges = {}
		out.joints = b.joints()
		for list: Dictionary in [b.shell.solid, b.shell.glass]:
			for part: int in list:
				if out.joints.has(part):
					var mb: MeshBuilder = list[part]
					mb.verts = Transform3D(Basis.IDENTITY, -(out.joints[part][0] as Vector3)) * mb.verts
		out.solid = b.shell.solid
		out.glass = b.shell.glass
		var wheel := MeshBuilder.new()
		MotoWheel.build(wheel, Vector3.ZERO, b.wheel_r, b.wheel_w, String(m.rim), 0)
		out.wheel = wheel
		out.grips = [b.grip(-1.0), b.grip(1.0)]
		out.hulls = b.collision_hulls()
		return out
	var mb := b.shell.builder(CarShell.Part.BODY)
	for hub: Vector3 in out.hubs:
		var w := MeshBuilder.new()
		MotoWheel.build(w, hub, b.wheel_r, b.wheel_w, String(m.rim), detail, Vector2(0.0, 2.0 if hub.z < 0.0 else 1.0))
		w.uvs.fill(Vector2(hub.z, hub.y))
		mb.append_builder(w)
	out.body = mb
	if b.shell.glass.has(CarShell.Part.BODY):
		out.panes = b.shell.glass[CarShell.Part.BODY]
	return out


## O modelo completo parado, para olhar de perto numa tela: sem física, portas que abram nem luz de verdade. A moto fica no
## descanso.
static func display(id: String, color: Color, plate: int) -> Node3D:
	var k := kit(id, Detail.HERO)
	var out := Node3D.new()
	var paint := paint_material(id, color, plate)
	for pair: Array in [[k.solid, paint], [k.glass, glass_material()]]:
		for part: int in pair[0]:
			var at: Vector3 = k.joints[part][0] if k.has("joints") and k.joints.has(part) else k.hinges.get(part, Vector3.ZERO)
			_stand(out, pair[0][part], pair[1], Transform3D(Basis.IDENTITY, at)).set_instance_shader_parameter("part_offset", at)
	var plain := ShaderMaterial.new()
	plain.shader = paint.shader
	for hub: Vector3 in k.hubs:
		_stand(out, k.wheel, plain, Transform3D(Basis(Vector3.UP, PI if hub.x < 0.0 else 0.0), hub))
	if k.has("steering"):
		_stand(out, k.steering, plain, k.steering_xf)
	if is_moto(id):
		out.transform = Motorcycle.leaned(Motorcycle.REST, float(model(id).form.wheel[1]) * 0.5)
	return out


static func _stand(into: Node3D, mesh: Mesh, material: Material, xf: Transform3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.transform = xf
	into.add_child(mi)
	return mi


# ------------------------------------------------------------------ materiais

## Pintura de um carro dirigível: cópia própria (cor, luzes e amassados são só dele).
static func paint_material(id: String, color: Color, plate: int) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = load(PAINT_SHADER)
	sm.set_shader_parameter("paint", color)
	sm.set_shader_parameter("plate", float(plate % PLATES))
	_dress(sm, id)
	return sm


static func glass_material() -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = load(GLASS_SHADER)
	return sm


static func fleet_glass() -> ShaderMaterial:
	if _fleet_glass == null:
		_fleet_glass = glass_material()
	return _fleet_glass


static func fleet_material(id: String) -> ShaderMaterial:
	if not _fleet_materials.has(id):
		var sm := ShaderMaterial.new()
		sm.shader = load(FLEET_SHADER)
		_dress(sm, id)
		sm.set_shader_parameter("palette", palette())
		_fleet_materials[id] = sm
	return _fleet_materials[id]


## Quanto dos lugares dos ônibus vai ocupado (0 a 1): muda com a hora.
static func set_crowding(id: String, k: float) -> void:
	_crowding = k
	fleet_material(id).set_shader_parameter("crowding", k)


## Placas, adesivos e medidas do modelo.
static func _dress(sm: ShaderMaterial, id: String) -> void:
	var m := model(id)
	var f: Dictionary = m.form
	var l := float(f.length)
	sm.set_shader_parameter("plates", load(TEXTURES + "placas.png"))
	sm.set_shader_parameter("people", Motorist.people())
	sm.set_shader_parameter("crew", Motorist.crew_columns(id))
	sm.set_shader_parameter("half_track", float(f.track) * 0.5)
	if f.has("moto"):
		var rake := deg_to_rad(float(f.moto.fork.rake))
		sm.set_shader_parameter("fork", Vector4(f.moto.fork.head[0], f.moto.fork.head[1], sin(rake), cos(rake)))
		var leg := CarPeople.foot_down(Util.vec3(f.moto.hip), Util.vec3(f.moto.pegs[0]))
		sm.set_shader_parameter("thigh_down", leg[0])
		sm.set_shader_parameter("shin_down", leg[1])
		sm.set_shader_parameter("boot_down", leg[2])
	if m.has("livery"):
		sm.set_shader_parameter("livery", load(TEXTURES + String(m.livery.file) + ".png"))
		sm.set_shader_parameter("livery_box", Vector4(-l * 0.5, l, float(m.livery.y), l * 0.34))
		sm.set_shader_parameter("livery_top", Vector2(float(f.width) * 0.5, float(f.width)))
		if bool(m.livery.get("front", false)):
			sm.set_shader_parameter("livery_split", 0.36)
	if f.has("tall"):
		sm.set_shader_parameter("signs", load(TEXTURES + "letreiros.png"))
		sm.set_shader_parameter("crowding", _crowding)


static func palette() -> ImageTexture:
	if _palette == null:
		var img := Image.create_empty(PAINTS.size(), 1, false, Image.FORMAT_RGB8)
		for i in PAINTS.size():
			img.set_pixel(i, 0, Color(PAINTS[i]))
		_palette = ImageTexture.create_from_image(img)
	return _palette


## Espera as tarefas que ainda estão em segundo plano.
static func drop_jobs() -> void:
	for key: String in _tasks:
		WorkerThreadPool.wait_for_task_completion(_tasks[key])
	_tasks.clear()


## Solta malhas e materiais (fim do programa, testes).
static func clear_cache() -> void:
	drop_jobs()
	_raw.clear()
	_kits.clear()
	_hulls.clear()
	_forms.clear()
	_fleet_materials.clear()
	_fleet_glass = null
	_palette = null
	Motorist.clear_cache()
