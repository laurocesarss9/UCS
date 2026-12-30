class_name Util
extends RefCounted
## Funções utilitárias sem estado (JSON, conversões, cores, matemática).


static func load_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		push_error("[Util] Arquivo JSON não encontrado: %s" % path)
		return null
	var json := JSON.new()
	var err := json.parse(FileAccess.get_file_as_string(path))
	if err != OK:
		push_error("[Util] JSON inválido em %s (linha %d): %s" % [path, json.get_error_line(), json.get_error_message()])
		return null
	return json.data


static func list_json_files(dir_path: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir_path):
		# Em builds exportados os arquivos podem aparecer com sufixo .remap/.import; JSON é copiado como está.
		if f.ends_with(".json"):
			out.append(dir_path.path_join(f))
	out.sort()
	return out


## Aceita [x, z] (y = y_default) ou [x, y, z].
static func vec3(a: Variant, y_default: float = 0.0) -> Vector3:
	if a is Vector3:
		return a
	if a is Array:
		if a.size() >= 3:
			return Vector3(float(a[0]), float(a[1]), float(a[2]))
		if a.size() == 2:
			return Vector3(float(a[0]), y_default, float(a[1]))
	return Vector3.ZERO


static func vec2(a: Variant) -> Vector2:
	if a is Vector2:
		return a
	if a is Array and a.size() >= 2:
		return Vector2(float(a[0]), float(a[1]))
	return Vector2.ZERO


static func color(value: Variant, fallback: Color = Color.WHITE) -> Color:
	if value is Color:
		return value
	if value is String and Color.html_is_valid(value):
		return Color.html(value)
	return fallback


## Faz `work(0)` … `work(count − 1)` em várias threads e espera todas. Cada chamada só lê o que é comum e só escreve no
## que é dela; nada de nós, de física nem de recursos que vão para a GPU.
static func in_parallel(count: int, work: Callable, what: String) -> void:
	if count > 0:
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(work, count, -1, true, "UCS: " + what))


## Suavização independente de taxa de quadros (equivalente exponencial do lerp).
static func damp(current: float, target: float, rate: float, delta: float) -> float:
	return lerpf(current, target, 1.0 - exp(-rate * delta))


static func damp_v3(current: Vector3, target: Vector3, rate: float, delta: float) -> Vector3:
	return current.lerp(target, 1.0 - exp(-rate * delta))


static func damp_angle(current: float, target: float, rate: float, delta: float) -> float:
	return lerp_angle(current, target, 1.0 - exp(-rate * delta))


static func format_clock(hour: float) -> String:
	var h := int(floor(hour)) % 24
	var m := int(floor((hour - floor(hour)) * 60.0))
	return "%02d:%02d" % [h, m]


## Dinheiro como se escreve aqui: "R$ 1.250", "−R$ 40". O espaço não deixa a linha quebrar ali.
static func money(value: int) -> String:
	var digits := str(absi(value))
	var groups := ""
	while digits.length() > 3:
		groups = "." + digits.right(3) + groups
		digits = digits.left(-3)
	return "%sR$\u00a0%s%s" % ["−" if value < 0 else "", digits, groups]


static func format_duration(seconds: float) -> String:
	var s := int(seconds)
	return "%02d:%02d" % [s / 60, s % 60]


## Avalia uma condição de dados: {"flag": "x"}, {"flag": "x", "equals": v}, {"not_flag": "x"}.
static func check_condition(cond: Variant, flags: Dictionary) -> bool:
	if cond == null:
		return true
	if cond is Array:
		for c in cond:
			if not check_condition(c, flags):
				return false
		return true
	if not (cond is Dictionary):
		return true
	if cond.has("flag"):
		var v: Variant = flags.get(cond["flag"], null)
		if cond.has("equals"):
			return v != null and str(v) == str(cond["equals"])
		if cond.has("differs"):
			return v == null or str(v) != str(cond["differs"])
		return truthy(v)
	if cond.has("not_flag"):
		return not truthy(flags.get(cond["not_flag"], null))
	return true


## Verdadeiro para valores "ligados": true, números ≠ 0, textos não vazios e coleções não vazias.
static func truthy(v: Variant) -> bool:
	match typeof(v):
		TYPE_NIL:
			return false
		TYPE_BOOL:
			return v
		TYPE_INT, TYPE_FLOAT:
			return v != 0
		TYPE_STRING, TYPE_STRING_NAME:
			return str(v) != "" and str(v) != "false"
		TYPE_ARRAY, TYPE_DICTIONARY:
			return not v.is_empty()
	return true


## O que sobra de um retângulo tirando dele os outros, em pedaços que não se sobrepõem.
static func rect_minus(r: Rect2, holes: Array[Rect2]) -> Array[Rect2]:
	var out: Array[Rect2] = [r]
	for h in holes:
		var left: Array[Rect2] = []
		for p in out:
			var c := p.intersection(h)
			if c.size.x < 0.01 or c.size.y < 0.01:
				left.append(p)
				continue
			for q: Rect2 in [Rect2(p.position, Vector2(p.size.x, c.position.y - p.position.y)), Rect2(p.position.x, c.end.y, p.size.x, p.end.y - c.end.y),
					Rect2(p.position.x, c.position.y, c.position.x - p.position.x, c.size.y), Rect2(c.end.x, c.position.y, p.end.x - c.end.x, c.size.y)]:
				if q.size.x > 0.01 and q.size.y > 0.01:
					left.append(q)
		out = left
	return out


## Gerador aleatório determinístico pela posição: o resultado não depende da ordem em que os
## objetos são construídos (necessário para montar células do mapa em qualquer ordem).
static func pos_rng(p: Vector3, salt: int = 0) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector3i(roundi(p.x * 8.0), roundi(p.y * 4.0), roundi(p.z * 8.0))) * 31 + salt
	return r
