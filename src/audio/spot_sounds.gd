class_name SpotSounds
extends Node
## Sons que vêm de um lugar de tempos em tempos: gaivota na beira do cais, apito de navio ao largo, contêiner no terminal,
## solda no barracão. O que toca, de onde e quando está em data/world/sons.json. Usa o barramento "Ambience".
## A espera de cada som só corre com quem ouve ao alcance dele, na hora certa e fora do túnel.

signal played(id: String, at: Vector3)

const FILE := "res://data/world/sons.json"
const UPDATE := 0.25
const TRIES := 10                        # pontos sorteados à procura de água em volta de quem ouve
const OFFING := 420.0                    # a que distância do cais fica o "largo" (m)
const WET := 0.35                        # chuva que cala quem não gosta dela


## Um dos sons do arquivo.
class Spot:
	var id := ""
	var sounds: Array = []
	var from := ""
	var kind := ""                         # o tipo da peça ou o ofício do posto
	var every := Vector2(10, 30)
	var hours := Vector2(0, 24)
	var reach := Vector2(0, 60)
	var height := Vector2.ZERO
	var db := 0.0
	var unit := 4.0
	var pitch := Vector2.ONE
	var in_rain := true
	var district := ""                     # só para quem está neste bairro (vazio: em qualquer um)
	var wait := 0.0


var world: World
var crowd: Crowd
var listener: Node3D
var spots: Array[Spot] = []

var _accum := 0.0
var _pieces: Dictionary = {}             # tipo de peça → PackedVector3Array


func setup(w: World, c: Crowd, who: Node3D) -> void:
	name = "SonsDoLugar"
	world = w
	crowd = c
	listener = who
	for d: Dictionary in Util.load_json(FILE).sons:
		var s := Spot.new()
		s.id = String(d.id)
		s.sounds = d.som
		var from := String(d.de).split(":")
		s.from = from[0]
		s.kind = from[1] if from.size() > 1 else ""
		s.every = Util.vec2(d.cada)
		s.hours = Util.vec2(d.get("horas", [0, 24]))
		s.reach = Util.vec2(d.entre)
		s.height = Util.vec2(d.get("altura", [0, 0]))
		s.db = float(d.get("db", 0.0))
		s.unit = float(d.get("unidade", 4.0))
		s.pitch = Util.vec2(d.get("tom", [1, 1]))
		s.in_rain = bool(d.get("chuva", true))
		s.district = String(d.get("bairro", ""))
		s.wait = randf_range(0.2, 0.7) * s.every.x
		spots.append(s)
		if s.from == "peca":
			_pieces[s.kind] = PackedVector3Array(world.layout.pieces.filter(func(p: Dictionary) -> bool: return p.type == s.kind
				).map(func(p: Dictionary) -> Vector3: return p.pos))


func _process(delta: float) -> void:
	_accum += delta
	if _accum < UPDATE or world == null or not is_instance_valid(listener):
		return
	var pos := listener.global_position
	if world.layout.cover_at(pos) < 0.4:
		for s in spots:
			_tick(s, pos, _accum)
	_accum = 0.0


func _tick(s: Spot, pos: Vector3, delta: float) -> void:
	var h := world.time_of_day.hour
	var open := h >= s.hours.x and h < s.hours.y if s.hours.x <= s.hours.y else h >= s.hours.x or h < s.hours.y
	if not open or (not s.in_rain and world.weather.rain > WET) or (s.district != "" and world.district_at(pos) != s.district):
		return
	var at := _source(s, pos)
	if not at.is_finite():
		return
	s.wait -= delta
	if s.wait > 0.0:
		return
	s.wait = randf_range(s.every.x, s.every.y)
	_play(s, at + Vector3(0, randf_range(s.height.x, s.height.y), 0))


## De onde ele vem agora, para quem ouve em `pos` (INF: de lugar nenhum).
func _source(s: Spot, pos: Vector3) -> Vector3:
	var found := PackedVector3Array()
	match s.from:
		"largo":
			found.append(_offing(pos))
		"agua":
			for i in TRIES:
				var p := pos + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(s.reach.x, s.reach.y)
				if world.layout.terrain.is_water(p.x, p.z):
					found.append(Vector3(p.x, world.layout.terrain.water_level, p.z))
					break
		"peca":
			found = _pieces[s.kind]
		"posto":
			for a: Dictionary in crowd.routine.agents.values():
				var post := int(crowd.routine.citizens.places[int(a.goal)].post)
				if a.arrived and post >= 0 and String(world.layout.work_posts[post].trade) == s.kind:
					found.append(world.layout.work_posts[post].pos)
	var near := PackedVector3Array()
	for p in found:
		var d := Vector2(p.x - pos.x, p.z - pos.z).length()
		if d >= s.reach.x and d <= s.reach.y:
			near.append(p)
	return near[randi() % near.size()] if not near.is_empty() else Vector3.INF


## Um ponto do mar aberto, lá fora da baía (INF num mapa sem ela).
func _offing(pos: Vector3) -> Vector3:
	var t := world.layout.terrain
	if t.bay.is_empty():
		return Vector3.INF
	var z := clampf(pos.z, t.quay.x, t.quay.y) + randf_range(-160.0, 160.0)
	return Vector3(t.bay_x(clampf(z, t.quay.x, t.quay.y)) + OFFING, t.water_level, z)


func _play(s: Spot, at: Vector3) -> void:
	var stream := AudioManager.get_stream(String(s.sounds[randi() % s.sounds.size()]))
	if stream != null:
		var p := AudioStreamPlayer3D.new()
		p.stream = stream
		p.bus = "Ambience"
		p.volume_db = s.db
		p.pitch_scale = randf_range(s.pitch.x, s.pitch.y)
		p.unit_size = s.unit
		p.max_distance = s.reach.y * 1.3
		add_child(p)
		p.global_position = at
		p.finished.connect(p.queue_free)
		p.play()
	played.emit(s.id, at)
