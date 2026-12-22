extends "res://tools/shot_stage.gd"
## Mede quanto as cenas do trabalho policial custam por quadro na CPU (scripts e física; o desenho não
## entra): a rua, uma abordagem, uma conversa com os rostos de perto, uma perseguição e um tiroteio com
## quatro suspeitos e um parceiro.
## Uso: PERFIL=alto godot --headless --fixed-fps 60 --path . res://tools/police_bench.tscn

const FRAMES := 240
const STREET := Vector3(-20, 0, 110)


func _ready() -> void:
	await _start_shift(12.0)
	var g := world.layout.ped
	var here := g.position(g.nearest(STREET, 40.0))
	player.teleport(here, 0.0)
	await _seconds(8.0)          # a multidão enche a rua aos poucos
	await _measure("rua movimentada")
	var n := _passerby()
	_stand(n.global_position + Vector3(0, 0, 1.8), n.global_position)
	var e := police.start_encounter(n)
	e.forced_reaction = "coopera"
	await _until(func() -> bool: return e.phase == Encounter.Phase.HELD, 4.0)
	await _measure("abordagem, com plateia")
	n._on_interacted(player)
	await _to_choice()
	await _measure("conversa, rostos de perto")
	police.reset()
	await _seconds(1.0)
	await _chase()
	await _fight(here)
	get_tree().quit(0)


func _chase() -> void:
	var n := _passerby()
	var dir := (player.global_position - n.global_position).normalized()
	_stand(n.global_position + dir * 9.0, n.global_position)
	var e := police.start_encounter(n, true)
	e.forced_reaction = "foge"
	await _until(func() -> bool: return police.pursuit != null, 3.0)
	var bot := ChaseBot.new(player, n)
	await _measure("perseguição", func() -> void:
		if police.pursuit != null and is_instance_valid(n):
			bot.tick(get_physics_process_delta_time()))
	police.reset()
	player.use_input_override = false
	await _seconds(1.0)


func _fight(here: Vector3) -> void:
	var g := world.layout.ped
	var ahead := g.position(g.nearest(here + Vector3(14, 0, 0), 20.0))
	_stand(here, ahead)
	await _seconds(1.0)
	var foes: Array = []
	for i in 4:
		foes.append(_foe(["assaltante", "seguranca", "encarregado", "seguranca"][i], ahead + Vector3(i % 2, 0, i * 1.6), here))
	var partner := police.crowd.borrow(Appearance.for_character("pacheco"), "centro")
	partner.place(here + Vector3(-3, 0, 0), 0.0)
	partner.take_over(self)
	var c := police.start_confrontation({"id": "medida", "center": here.lerp(ahead, 0.5), "half": Vector2(18, 18),
		"phase": Confrontation.Phase.STANDOFF, "tension": 0.5, "foes": foes, "exits": [ahead + Vector3(14, 0, 0)],
		"allies": [{"npc": partner, "name": "Pacheco"}]})
	player.health = 100000.0
	c.open_fire(false)
	var bot := FightBot.new(c, 5)
	await _measure("tiroteio, quatro suspeitos", func() -> void:
		if is_instance_valid(c):
			bot.tick(get_physics_process_delta_time()))
	bot.stop()


func _measure(label: String, act: Callable = Callable()) -> void:
	var cost: Dictionary = await FrameCost.measure(get_tree(), FRAMES, act)
	print("[bench] %-28s quadro %.2f ms, pior %.1f ms · %d NPCs, %d figurantes" % [label, cost.medio, cost.pior,
		police.crowd.active.size() + police.crowd.routine_count(), police.crowd.far.count])
