class_name Campaign
extends RefCounted
## A campanha capítulo a capítulo (data/narrative/chapters.json): o que já foi concluído, o que está
## liberado e de onde parte quem joga, ou rejoga, um capítulo. Tudo sai do salvamento da campanha.

const PATH := "res://data/narrative/chapters.json"


static func chapters() -> Array:
	var d: Variant = Util.load_json(PATH)
	return d.get("chapters", []) if d is Dictionary else []


## Capítulo que começa com esta missão ({} se não houver).
static func chapter_of(mission_id: String) -> Dictionary:
	for ch: Dictionary in chapters():
		if mission_id != "" and str(ch.get("mission", "")) == mission_id:
			return ch
	return {}


static func completed() -> Array[String]:
	var out: Array[String] = []
	var m: Dictionary = SaveSystem.read_save(SaveSystem.CAMPAIGN).get("mission", {})
	for id: Variant in m.get("completed", []):
		out.append(str(id))
	return out


static func is_playable(ch: Dictionary) -> bool:
	return MissionManager.missions.has(str(ch.get("mission", "")))


static func is_unlocked(ch: Dictionary) -> bool:
	var need := str(ch.get("requires", ""))
	return need == "" or completed().has(need)


## De onde parte uma missão: {state (GameState), milestones, completed}. O estado é o do fim da missão
## anterior ("after"), para que rejogar um capítulo não carregue o que veio depois dele.
static func before(mission_id: String) -> Dictionary:
	var save := SaveSystem.read_save(SaveSystem.CAMPAIGN)
	var now: Dictionary = save.get("game_state", {})
	var past: Dictionary = now.get("milestones", {})
	var done := completed()
	var last := str(MissionManager.missions.get(mission_id, {}).get("after", ""))
	var state := {}
	if past.has(last):
		state = past[last]
	elif done.has(last):
		state = now              # salvamento anterior à 0.3.0: não guardava o fim de cada missão
	return {"state": state, "milestones": past, "completed": done}
