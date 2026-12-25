class_name WorldEntities
extends Node3D
## Entidades interativas do mapa: personagens da história, portas, evidências, máquinas e veículos com nome próprio
## (os de missão e as viaturas que Ventura pode dirigir). Tudo é criado a partir do CityLayout (dados do mapa), registrado no WorldRegistry
## (as missões localizam alvos por ID) e persistido no salvamento.

var npcs: Dictionary = {}       # id -> NPC
var doors: Dictionary = {}      # id -> Door
var evidence: Dictionary = {}   # id -> EvidencePickup
var vehicles: Dictionary = {}   # id -> Vehicle
var machines: Dictionary = {}   # id -> PressLine

var _door_markers: Dictionary = {}
var _hours: Dictionary = {}     # id do personagem → [chega, sai]: fora de missão, só está lá nesse horário
var _accum := 0.0


func spawn(layout: CityLayout) -> void:
	name = "Entidades"
	MissionManager.mission_started.connect(_on_mission_started)
	for def: Dictionary in layout.npcs:
		var n := NPC.new()
		n.setup_story(def)
		add_child(n)
		n.place(def["position"], float(def.get("yaw_rad", 0.0)))
		n.set_present(not bool(def.get("hidden", false)))
		if str(def.get("seat", "")) != "":
			n.add_child(_seat(str(def["seat"])))
		npcs[n.npc_id] = n
		if def.has("hours"):
			_hours[n.npc_id] = def.hours
		WorldRegistry.register_entity(n.npc_id, n)
	for key: String in layout.anchors.keys():
		if not key.ends_with(":door_info"):
			continue
		var info: Variant = layout.anchors[key]
		if not (info is Dictionary) or str(info.get("id", "")) == "":
			continue
		var d := Door.new()
		add_child(d)
		d.setup(info)
		doors[d.door_id] = d
		WorldRegistry.register_entity(d.door_id, d)
		var m := ObjectiveMarker.new()
		m.base_height = d.height + 0.35
		m.position = Vector3(d.width * 0.5, 0, 0)
		d.add_child(m)
		_door_markers[d.door_id] = m
	for ev: Dictionary in layout.evidence:
		var p := EvidencePickup.new()
		p.setup(ev)
		add_child(p)
		var xf := Transform3D(Basis(Vector3.UP, float(ev.get("yaw_rad", 0.0))), ev.get("position", Vector3.ZERO))
		var anchor := str(ev.get("anchor", ""))
		if anchor != "":
			if layout.anchors.get(anchor) is Transform3D:
				xf = layout.anchors[anchor]
			else:
				push_warning("[WorldEntities] Âncora inexistente para %s: %s" % [p.item_id, anchor])
			xf.origin += xf.basis * Util.vec3(ev.get("offset", [0, 0, 0]))
		p.global_transform = xf
		evidence[p.item_id] = p
		WorldRegistry.register_entity(p.item_id, p)
	for car: Dictionary in layout.cars:
		if str(car.get("id", "")) == "":
			continue
		var v := Vehicle.create(String(car.get("kind", "sedan")))
		v.setup(car)
		add_child(v)
		v.set_present(not bool(car.get("hidden", false)))
		vehicles[v.vehicle_id] = v
		WorldRegistry.register_entity(v.vehicle_id, v)
	for piece in layout.pieces:
		if piece.has("line"):
			var m := PressLine.new()
			add_child(m)
			m.setup(piece)
			machines[m.line_id] = m


func npc(id: String) -> NPC:
	return npcs.get(id, null)


func door(id: String) -> Door:
	return doors.get(id, null)


func vehicle(id: String) -> Vehicle:
	return vehicles.get(id, null)


func machine(id: String) -> PressLine:
	return machines.get(id, null)


func _process(delta: float) -> void:
	_accum += delta
	if _accum < 0.25:
		return
	_accum = 0.0
	# Marcadores de objetivo sobre quem/que a missão está pedindo agora
	for id: String in npcs:
		var n: NPC = npcs[id]
		n.set_mission_marker(n.visible and MissionManager.get_dialogue_for(id) != "" and not DialogueManager.is_active())
	for id: String in _door_markers:
		var on := MissionManager.is_target_active(id)
		var m: ObjectiveMarker = _door_markers[id]
		if m.active != on:
			m.active = on
	if not MissionManager.is_active() and WorldRegistry.world_clock.is_valid():
		var h: float = WorldRegistry.world_clock.call()
		for id: String in _hours:
			(npcs[id] as NPC).set_present_unseen(h >= float(_hours[id][0]) and h < float(_hours[id][1]))


## A missão conta com todos, mesmo que comece com alguém fora do horário.
func _on_mission_started(_id: String) -> void:
	if not MissionManager.is_resuming():
		for id: String in _hours:
			(npcs[id] as NPC).set_present(true)


## Banquinho de madeira (jornaleiro sentado na banca).
func _seat(kind: String) -> MeshInstance3D:
	var mb := MeshBuilder.new()
	var wood := Color(0.45, 0.3, 0.18, Materials.K_MATTE)
	if kind == "stool":
		mb.add_cylinder(Vector3(0, 0.4, 0.12), 0.19, 0.19, 0.045, 10, wood)
		for k in 3:
			var a := TAU * k / 3.0 + 0.4
			var foot := Vector3(cos(a) * 0.17, 0.0, 0.12 + sin(a) * 0.17)
			mb.add_tube(foot, Vector3(cos(a) * 0.1, 0.4, 0.12 + sin(a) * 0.1), 0.018, 0.018, 5, wood.darkened(0.15))
	var mi := mb.to_instance(Materials.get_material("prop"), "Banquinho")
	return mi


# ------------------------------------------------------------------ persistência
func to_dict() -> Dictionary:
	var out := {"npcs": {}, "doors": {}, "vehicles": {}}
	for id: String in npcs:
		out["npcs"][id] = (npcs[id] as NPC).to_dict()
	for id: String in doors:
		out["doors"][id] = (doors[id] as Door).to_dict()
	for id: String in vehicles:
		out["vehicles"][id] = (vehicles[id] as Vehicle).to_dict()
	return out


func from_dict(d: Dictionary) -> void:
	for id: String in (d.get("npcs", {}) as Dictionary):
		if npcs.has(id):
			(npcs[id] as NPC).from_dict(d["npcs"][id])
	for id: String in (d.get("doors", {}) as Dictionary):
		if doors.has(id):
			(doors[id] as Door).from_dict(d["doors"][id])
	for id: String in (d.get("vehicles", {}) as Dictionary):
		if vehicles.has(id):
			(vehicles[id] as Vehicle).from_dict(d["vehicles"][id])
	sync_collected()


## Evidências já registradas no caderno não voltam a aparecer.
func sync_collected() -> void:
	for id: String in evidence:
		var p: EvidencePickup = evidence[id]
		p.set_collected(GameState.has_evidence(id) or GameState.has_item(id))


## Volta tudo ao estado inicial do mapa (novo jogo).
func reset_to_layout(layout: CityLayout) -> void:
	for def: Dictionary in layout.npcs:
		var n := npc(str(def.get("id", "")))
		if n == null:
			continue
		n.stop_walking()
		n.busy_by = null
		n.rig.clear_props()
		n.rig.mood = ""
		n.set_present(not bool(def.get("hidden", false)))
		n.talk_enabled = true
		n.place(def["position"], float(def.get("yaw_rad", 0.0)))
		n.set_pose(str(def.get("pose", "idle")))
	for key: String in layout.anchors.keys():
		if key.ends_with(":door_info"):
			var info: Variant = layout.anchors[key]
			if info is Dictionary and doors.has(str(info.get("id", ""))):
				var dd: Door = doors[str(info["id"])]
				dd.locked = bool(info.get("locked", false))
				dd.set_open(false, true)
	for id: String in vehicles:
		(vehicles[id] as Vehicle).reset()
	for id: String in machines:
		(machines[id] as PressLine).reset()
	sync_collected()
