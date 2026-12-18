extends Node
## Estado persistente da campanha: flags narrativas, reputação, inventário,
## evidências, progressão profissional e estatísticas.

const ITEMS_PATH := "res://data/items.json"
const FACTIONS := {
	"comunidade": "Comunidade",
	"corporacao": "Corporação",
	"imprensa": "Imprensa",
}
const RANKS := [
	{"name": "Soldado", "xp": 0},
	{"name": "Cabo", "xp": 400},
	{"name": "3º Sargento", "xp": 1000},
	{"name": "2º Sargento", "xp": 2000},
	{"name": "1º Sargento", "xp": 3500},
	{"name": "Subtenente", "xp": 5500},
]
const STARTING_ITEMS: Array[String] = ["radio", "algemas", "lanterna", "caderno"]

var flags: Dictionary = {}
var reputation: Dictionary = {}
var inventory: Array[String] = []
var evidence: Array[String] = []
var xp := 0
var chapter := 0
var play_time := 0.0
var counting_time := false
var items_db: Dictionary = {}


func _ready() -> void:
	var data: Variant = Util.load_json(ITEMS_PATH)
	if data is Dictionary:
		items_db = data.get("items", {})
	reset()


func _process(delta: float) -> void:
	if counting_time:
		play_time += delta


func reset() -> void:
	flags = {}
	reputation = {}
	for f: String in FACTIONS.keys():
		reputation[f] = 0
	inventory = STARTING_ITEMS.duplicate()
	evidence = []
	xp = 0
	chapter = 0
	play_time = 0.0


# --- Flags ---
func set_flag(flag_name: String, value: Variant = true) -> void:
	flags[flag_name] = value


func get_flag(flag_name: String, default: Variant = null) -> Variant:
	return flags.get(flag_name, default)


# --- Reputação ---
func add_reputation(faction: String, delta: int, silent: bool = false) -> void:
	if delta == 0:
		return
	var value: int = clampi(int(reputation.get(faction, 0)) + delta, -100, 100)
	reputation[faction] = value
	EventBus.reputation_changed.emit(faction, value, delta)
	if not silent:
		var label: String = FACTIONS.get(faction, faction.capitalize())
		EventBus.notify("Reputação · %s %s%d" % [label, "+" if delta > 0 else "", delta],
			"positive" if delta > 0 else "negative")


# --- Progressão ---
func rank_name() -> String:
	var current: String = RANKS[0]["name"]
	for r: Dictionary in RANKS:
		if xp >= int(r["xp"]):
			current = r["name"]
	return current


func next_rank_xp() -> int:
	for r: Dictionary in RANKS:
		if int(r["xp"]) > xp:
			return int(r["xp"])
	return xp


func add_xp(amount: int) -> void:
	var before := rank_name()
	xp += amount
	EventBus.notify("+%d XP de carreira" % amount, "xp")
	var after := rank_name()
	if after != before:
		EventBus.rank_changed.emit(after)
		EventBus.notify("Promoção: você agora é %s" % after, "rank")


# --- Inventário e evidências ---
func item_info(item_id: String) -> Dictionary:
	return items_db.get(item_id, {"name": item_id, "description": "", "category": "item"})


func add_item(item_id: String, silent: bool = false) -> void:
	if inventory.has(item_id):
		return
	inventory.append(item_id)
	if not silent:
		EventBus.notify("Item obtido: %s" % item_info(item_id).get("name", item_id), "item")


func remove_item(item_id: String) -> void:
	inventory.erase(item_id)


func has_item(item_id: String) -> bool:
	return inventory.has(item_id)


func add_evidence(item_id: String) -> bool:
	if evidence.has(item_id):
		return false
	evidence.append(item_id)
	EventBus.evidence_card_requested.emit(item_id)
	EventBus.evidence_collected.emit(item_id)
	return true


func has_evidence(item_id: String) -> bool:
	return evidence.has(item_id)


# --- Persistência ---
func to_dict() -> Dictionary:
	return {
		"flags": flags.duplicate(true),
		"reputation": reputation.duplicate(true),
		"inventory": Array(inventory),
		"evidence": Array(evidence),
		"xp": xp,
		"chapter": chapter,
		"play_time": play_time,
	}


func from_dict(d: Dictionary) -> void:
	reset()
	flags = d.get("flags", {})
	for k: String in d.get("reputation", {}).keys():
		reputation[k] = int(d["reputation"][k])
	inventory.clear()
	for i: Variant in d.get("inventory", STARTING_ITEMS):
		inventory.append(str(i))
	evidence.clear()
	for e: Variant in d.get("evidence", []):
		evidence.append(str(e))
	xp = int(d.get("xp", 0))
	chapter = int(d.get("chapter", 0))
	play_time = float(d.get("play_time", 0.0))
