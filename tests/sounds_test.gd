extends "res://tests/game_test.gd"
## Teste do que se ouve em cada lugar (Ambience e SpotSounds): a camada certa no cais, na praia, no túnel e no meio da feira,
## e os sons que vêm de um lugar (gaivota, apito, contêiner, solda) na hora deles, de onde devem vir.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/sounds_test.tscn [-- _camadas _burburinho _gaivotas ...]

const CASES := ["_camadas", "_burburinho", "_gaivotas", "_apito", "_terminal", "_solda"]
const QUAY := Vector3(992, 0.3, -401.6)
const FAIR := Vector3(750, 0.3, -511.0)
const TUNNEL := Vector3(485, 3.85, -290)       # ele sobe até o elevado
const BEACH := Vector3(60, 0.3, 262)
const SHED := Vector3(648, 0.3, -554)          # diante do barracão, a mais de 14 m de quem solda

var heard: Array[Dictionary] = []            # {id, at, dist} de cada som que veio de um lugar


func _ready() -> void:
	tag = "sons"
	var only: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("_"):
			only.append(a)
	if not await _start_shift(10.0):
		return
	session.traffic.enabled = false
	session.traffic.restart()
	session.spots.played.connect(func(id: String, at: Vector3) -> void:
		heard.append({"id": id, "at": at, "dist": at.distance_to(player.global_position)}))
	for test: String in CASES:
		if not only.is_empty() and not only.has(test):
			continue
		var t0 := Time.get_ticks_msec()
		await call(test)
		print("· %s: %.1f s" % [test, (Time.get_ticks_msec() - t0) / 1000.0])
	_finish()


## Leva Ventura até `p`, de costas para o norte: quem trabalha por perto não surge à vista dele.
func _go(p: Vector3, hour: float, weather: String = "limpo", seconds: float = 2.2) -> void:
	world.weather.set_weather(weather, 0.0)
	world.time_of_day.set_hour(hour)
	session.crowd.clear()
	player.teleport(p, PI)
	await _seconds(seconds)
	heard.clear()


## O que se ouve agora, da camada mais alta para a mais baixa.
func _mix() -> String:
	var out := []
	for layer in Ambience.LAYERS:
		if session.ambience.level(layer) > 0.01:
			out.append([session.ambience.level(layer), layer.trim_prefix("amb_")])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	return " ".join(out.map(func(e: Array) -> String: return "%s %.2f" % [e[1], e[0]]))


## Os próximos `n` sons de um lugar, sem esperar o sorteio inteiro. Devolve só os do tipo `id`.
func _hear(id: String, n: int, limit: float = 40.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var spot: SpotSounds.Spot = session.spots.spots.filter(func(s: SpotSounds.Spot) -> bool: return s.id == id)[0]
	for i in n:
		heard.clear()
		spot.wait = minf(spot.wait, 0.3)
		await _until(func() -> bool: return heard.any(func(h: Dictionary) -> bool: return h.id == id), limit / n)
		out.append_array(heard.filter(func(h: Dictionary) -> bool: return h.id == id))
	return out


func _camadas() -> void:
	var amb := session.ambience
	await _go(QUAY, 10.0)
	print("  cais, 10 h: ", _mix())
	_check(amb.level("amb_porto") > 0.8 and amb.level("amb_praia") < 0.05, "no cais não se ouve a água do porto (%s)" % _mix())
	_check(amb.level("amb_cidade") > 0.2 and amb.level("amb_cidade") < amb.level("amb_porto"), "a cidade cobre o cais (%s)" % _mix())
	await _go(BEACH, 10.0)
	print("  praia, 10 h: ", _mix())
	_check(amb.level("amb_praia") > 0.5 and amb.level("amb_porto") < 0.01, "som de cais na praia (%s)" % _mix())
	await _go(TUNNEL, 10.0)
	print("  túnel, 10 h: ", _mix())
	_check(amb.level("amb_tunel") > 0.6 and amb.level("amb_porto") < 0.05, "o túnel não abafa o resto (%s)" % _mix())
	await _go(Vector3(20, 0.3, -141), 10.0)
	_check(amb.level("amb_porto") < 0.01 and amb.level("amb_cidade") > 0.5, "som de cais na cidade velha (%s)" % _mix())


func _burburinho() -> void:
	var amb := session.ambience
	await _go(FAIR, 10.0, "limpo", 6.0)
	print("  feira, 10 h: ", _mix())
	_check(amb.level("amb_gente") > 0.4, "a feira cheia não tem burburinho (%s)" % _mix())
	session.crowd.enabled = false                 # vazia de verdade: de madrugada, o sorteio ainda deixa até oito pessoas ali
	await _go(FAIR, 3.0, "limpo", 5.0)
	print("  feira, 3 h: ", _mix())
	_check(amb.level("amb_gente") < 0.001, "burburinho na feira vazia (%s)" % _mix())
	session.crowd.enabled = true


func _gaivotas() -> void:
	await _go(QUAY, 10.0)
	var birds := await _hear("gaivota", 4)
	_check(birds.size() == 4, "em 40 s no cais só %d gaivotas" % birds.size())
	for b in birds:
		_check(world.layout.terrain.is_water(b.at.x, b.at.z) and b.at.y > 4.0, "gaivota fora da água, em %s" % b.at)
		_check(b.dist > 12.0 and b.dist < 65.0, "gaivota a %.0f m" % b.dist)
	await _go(QUAY, 23.0)
	_check((await _hear("gaivota", 1, 5.0)).is_empty(), "gaivota às 23 h")
	await _go(QUAY, 10.0, "chuva")
	_check((await _hear("gaivota", 1, 5.0)).is_empty(), "gaivota debaixo de chuva")
	await _go(Vector3(20, 0.3, -141), 10.0)
	_check((await _hear("gaivota", 1, 5.0)).is_empty(), "gaivota longe da água")


func _apito() -> void:
	await _go(QUAY, 10.0)
	var ship := await _hear("apito", 1, 10.0)
	_check(ship.size() == 1 and ship[0].at.x > 1300.0, "o apito não veio do largo (%s)" % [ship])
	# dentro do túnel não se ouve nada lá de fora, e a espera não corre
	await _go(TUNNEL, 10.0)
	var spot: SpotSounds.Spot = session.spots.spots.filter(func(s: SpotSounds.Spot) -> bool: return s.id == "apito")[0]
	spot.wait = 30.0
	await _seconds(2.0)
	_check(spot.wait == 30.0 and heard.is_empty(), "som de fora dentro do túnel")


func _terminal() -> void:
	await _go(Vector3(930, 0.3, -500), 10.0)
	for h in await _hear("conteiner", 3, 20.0):
		_check(h.dist > 44.0 and h.dist < 285.0, "contêiner batendo a %.0f m de quem não vê nada se mexer" % h.dist)
	_check(not heard.is_empty(), "o terminal está mudo")
	await _go(Vector3(930, 0.3, -500), 2.0)
	_check((await _hear("conteiner", 1, 5.0)).is_empty(), "contêiner batendo às 2 h")


func _solda() -> void:
	await _go(SHED, 11.0, "limpo", 6.0)
	var post := -1
	for i in world.layout.work_posts.size():
		if world.layout.work_posts[i].trade == "soldador":
			post = i
	var arcs := await _hear("solda", 2, 20.0)
	_check(arcs.size() == 2, "quem solda no barracão trabalha em silêncio")
	for h in arcs:
		_check(h.at.distance_to(world.layout.work_posts[post].pos) < 1.5, "a solda não vem de quem solda")
	await _go(SHED, 20.0, "limpo", 6.0)
	_check((await _hear("solda", 1, 6.0)).is_empty(), "solda sem ninguém no posto")
