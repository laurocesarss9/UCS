class_name StallFinder
extends RefCounted
## Leva Ventura a um ponto de venda para os testes e as fotos: sabe onde fica cada balcão do mapa, a que horas alguém o
## atende, e chega de fora, como no jogo (a rotina não põe ninguém na rua a poucos metros nem à vista dele).

const FAR := 34.0            # de onde ele chega (m)
const WAIT := 6.0            # quanto espera alguém assumir o posto (s)
const SIDES: Array[float] = [0.0, 1.2, -1.2, 2.4]     # por onde tenta chegar, a partir da frente do balcão (rad)


## Todos os pontos de venda: {key, at (onde fica quem atende), to (de onde se compra), front (para onde ele olha), hour}.
static func all(session: GameSession) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var layout := session.world.layout
	var cit: Citizens = session.crowd.routine.citizens
	var sold: Dictionary = PoliceText.node("comercio/balcoes")
	for s: Dictionary in layout.shops:
		out.append({"key": s.kind, "at": s.work[0], "to": s.spots[0][0], "front": Vector3(s.out.x, 0.0, s.out.y),
			"hour": 11.0 if s.get("always", false) else fposmod(float(s.open_h) + 1.5, 24.0)})
	for p: Dictionary in layout.work_posts:
		if sold.has(p.trade):
			out.append(_on_street(p.trade, p.pos, p.yaw, p.shifts[0].x + 1.5))
	for p: Dictionary in cit.people:
		if p.profile == "biroscas":
			out.append(_on_street("birosca", cit.places[int(p.job)].pos, cit.places[int(p.job)].yaw, 12.0))
	for key: String in sold:
		if sold[key].has("npc"):
			var n := WorldRegistry.get_entity(sold[key].npc) as NPC
			out.append(_on_street(key, n.global_position, n.rotation.y, 10.0))
	return out


static func _on_street(key: String, at: Vector3, yaw: float, hour: float) -> Dictionary:
	var front := Vector3(-sin(yaw), 0.0, -cos(yaw))
	return {"key": key, "at": at, "to": at + front * 1.6, "front": front, "hour": hour}


## Quem atende o primeiro ponto de venda deste tipo, com Ventura já diante dele. Null: ninguém em nenhum.
static func open(session: GameSession, key: String) -> NPC:
	for s in all(session):
		if s.key == key:
			var n: NPC = await visit(session, s)
			if n != null:
				return n
	return null


## Põe Ventura onde a clientela fica, de frente para quem atende, na hora em que há alguém. Null se ninguém apareceu.
static func visit(session: GameSession, stall: Dictionary) -> NPC:
	var tree := session.get_tree()
	var layout := session.world.layout
	session.world.time_of_day.set_hour(stall.hour)
	for turn in SIDES:
		var way := (stall.front as Vector3).rotated(Vector3.UP, turn)
		var away: Vector3 = stall.at + way * FAR
		var node := layout.ped.nearest(away, 60.0)
		session.player.teleport(layout.ped.position(node) if node >= 0 else away, CityLayout.yaw_from_dir(way))
		var t := 0.0
		while t < WAIT:
			await tree.physics_frame
			t += session.get_physics_process_delta_time()
			var n := keeper_at(session, stall.at)
			if n != null:
				var to: Vector3 = stall.to
				to.y = maxf(layout.surface_height(to.x, to.z), stall.at.y - 0.3)
				session.player.put(to, CityLayout.yaw_from_dir(n.global_position - to))
				await tree.create_timer(0.5, true, true).timeout
				return n
	return null


static func keeper_at(session: GameSession, at: Vector3) -> NPC:
	var near := session.crowd.people_near(at, 1.2)
	for id: String in WorldRegistry.entities:
		var n := WorldRegistry.entities[id] as NPC
		if n != null and n.visible and n.global_position.distance_to(at) < 0.5:
			near.append(n)
	for n in near:
		if session.shopping.stall_of(n) != "":
			return n
	return null
