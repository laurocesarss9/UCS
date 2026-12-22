extends "res://tools/shot_stage.gd"
## Fotos da perseguição a pé (validação visual): um robô corre atrás e a câmera do jogo registra.
##   xvfb-run godot --fixed-fps 20 --path . res://tools/chase_shots.tscn -- <pasta> princesa|praia|centro|sabia ...
## De cada lugar: a fuga, a corrida (no meio do povo ou nos becos), a captura e a conversa sem ar.
## "busca" fotografa quem sumiu no meio dos outros; "rende", quem para de mãos à vista.

const PLACES := {
	"princesa": Vector3(-20, 0, 110), "centro": Vector3(-60, 0, -150), "praia": Vector3(60, 0, 205), "sabia": Vector3(238, 0, -60),
}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_open_dir(args)
	await _start_shift(16.5)
	for a in args.slice(1):
		if PLACES.has(a):
			await _run(a)
		else:
			await call("_" + a)
		police.reset()
		await _seconds(0.5)
	get_tree().quit(0)


func _runner_at(at: Vector3) -> NPC:
	var g := world.layout.ped
	var p := g.position(g.nearest(at, 80.0))
	world.streamer.ensure_loaded(p)
	player.teleport(p, 0.0)
	await _seconds(2.4)
	var best: NPC = null
	for n in police.crowd.people_near(player.global_position, 40.0):
		if n.busy_by == null and n.scene == null and not n.is_seated() and not police.person_for(n).behind_counter \
				and (best == null or n.global_position.distance_to(player.global_position) < best.global_position.distance_to(player.global_position)):
			best = n
	if best == null:
		print("[fotos] ninguém na rua")
		return null
	best.person.issue = {}
	var dir := player.global_position - best.global_position
	dir.y = 0.0
	_stand(best.global_position + dir.normalized() * 6.0, best.global_position)
	await _seconds(0.3)
	return best


func _run(id: String) -> void:
	var n := await _runner_at(PLACES[id])
	if n == null:
		return
	var e := police.start_encounter(n, true)
	e.forced_reaction = "foge"
	await _until(func() -> bool: return police.pursuit != null, 3.0)
	await _seconds(0.5)
	await _shot(id + "_1_fuga")
	var p := police.pursuit
	var bot := ChaseBot.new(player, n)
	var t := 0.0
	var best := 0
	var taken := 0
	while p != null and is_instance_valid(p) and p.phase == Pursuit.Phase.RUN and t < 70.0:
		bot.tick(get_physics_process_delta_time())
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if not is_instance_valid(p):
			break
		# no meio do povo, ou de tempos em tempos
		var aside: int = p.parter._aside.size()
		if taken < 3 and t > 1.5 and (aside > best or t > 5.0 + taken * 6.0):
			best = maxi(best, aside)
			taken += 1
			await _shot("%s_2_corrida_%d" % [id, taken])
	if is_instance_valid(p) and p.phase == Pursuit.Phase.CATCH:
		await _seconds(0.25)
		await _shot(id + "_3_captura")
	bot.stop()
	await _until(func() -> bool: return police.pursuit == null, 4.0)
	await _seconds(0.6)
	if police.encounter != null and police.encounter.phase == Encounter.Phase.HELD:
		_stand(n.global_position + (player.global_position - n.global_position).normalized() * 1.6, n.global_position)
		await _seconds(0.4)
		n._on_interacted(player)
	await _seconds(1.6)
	await _shot(id + "_4_sem_ar")
	await _to_choice()
	await _seconds(0.6)
	await _shot(id + "_5_conversa")


func _busca() -> void:
	var n := await _runner_at(PLACES.praia)
	if n == null:
		return
	var p := police.start_pursuit(n)
	var bot := ChaseBot.new(player, n)
	for i in 40:
		bot.tick(get_physics_process_delta_time())
		await get_tree().physics_frame
	bot.stop()
	await _until(func() -> bool: return p.phase == Pursuit.Phase.SEARCH, 40.0)
	await _seconds(6.0)
	_stand(n.global_position + n.global_transform.basis.z * 7.0, n.global_position)
	Input.action_press("aim")
	await _seconds(0.8)
	await _shot("busca_1_observando")
	Input.action_release("aim")


func _rende() -> void:
	var n := await _runner_at(PLACES.princesa)
	if n == null:
		return
	var p := police.start_pursuit(n)
	var bot := ChaseBot.new(player, n)
	for i in 50:
		bot.tick(get_physics_process_delta_time())
		await get_tree().physics_frame
	p.forced_answer = 1
	p._shout_cd = 0.0
	police.give_order()
	bot.stop()
	await _seconds(1.3)
	_stand(n.global_position + (player.global_position - n.global_position).normalized() * 3.5, n.global_position)
	await _seconds(0.4)
	await _shot("rende_1")
