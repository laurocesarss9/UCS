extends "res://lab.gd"
## LimboAI: a mesma ronda que viraria State Tree ou Behavior Tree na Unreal. Quem está perto reage, quem está longe espera.

const AGENTS := 300
const BUDGET := 1.0                  # ms por quadro para todos: a multidão do jogo cabe nisso


class Notice extends BTAction:
	func _tick(_delta: float) -> Status:
		blackboard.set_var(&"vistos", int(blackboard.get_var(&"vistos", 0, false)) + 1)
		return SUCCESS


class IsNear extends BTCondition:
	func _tick(_delta: float) -> Status:
		return SUCCESS if agent.position.length() < 5.0 else FAILURE


func _tree() -> BehaviorTree:
	var choose := BTSelector.new()
	var react := BTSequence.new()
	react.add_child(IsNear.new())
	react.add_child(Notice.new())
	var rest := BTWait.new()
	rest.duration = 0.05
	choose.add_child(react)
	choose.add_child(rest)
	var tree := BehaviorTree.new()
	tree.set_root_task(choose)
	return tree


func _run() -> void:
	var tree := _tree()
	var players: Array[BTPlayer] = []
	for i in AGENTS:
		var who := Node3D.new()
		who.position = Vector3(i * 0.1, 0, 0)
		add_child(who)
		var player := BTPlayer.new()
		player.update_mode = BTPlayer.MANUAL
		player.behavior_tree = tree
		player.set_scene_root_hint(self)
		who.add_child(player)
		players.append(player)
	await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	for frame in 120:
		for player in players:
			player.update(1.0 / 60.0)
	var ms := (Time.get_ticks_usec() - t0) / 120000.0
	var near := int(players[0].blackboard.get_var(&"vistos", 0, false))
	var far := int(players[-1].blackboard.get_var(&"vistos", 0, false))
	_check(near == 120 and far == 0, "quem está perto reagiu em %d quadros de 120; quem está longe, em %d" % [near, far])
	_check(ms < BUDGET, "%d pessoas pensando custam %.2f ms por quadro" % [AGENTS, ms])

	var machine := LimboHSM.new()
	var patrol := LimboState.new()
	var approach := LimboState.new()
	patrol.name = "Ronda"
	approach.name = "Abordagem"
	machine.add_child(patrol)
	machine.add_child(approach)
	add_child(machine)
	machine.add_transition(patrol, approach, &"viu_alguem")
	machine.initial_state = patrol
	machine.initialize(self)
	machine.set_active(true)
	var before := machine.get_active_state()
	machine.dispatch(&"viu_alguem")
	_check(before == patrol and machine.get_active_state() == approach, "máquina de estados: %s → %s" % [before.name, machine.get_active_state().name])
