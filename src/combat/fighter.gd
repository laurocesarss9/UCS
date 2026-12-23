class_name Fighter
extends RefCounted
## O que suspeitos (Opponent) e policiais (Ally) têm em comum num confronto: andar pela malha local,
## ir para uma cobertura, espiar, apontar e disparar. As decisões são de cada um.

const RUN := 3.7
const WALK := 1.6

var fight: Confrontation
var npc: NPC
var gun: Firearm = null            # null = desarmado
var stance := "aim"                # aim | aim_one (camada de braços ao apontar)
var spot: Dictionary = {}          # cobertura escolhida {pos, out, low}
var aim_error := 1.0               # multiplica a abertura da arma

var _path := PackedVector3Array()
var _i := 0
var _low := false


func attach(p_fight: Confrontation, p_npc: NPC, gun_id: String) -> void:
	fight = p_fight
	npc = p_npc
	npc.busy_by = fight
	npc.hold()
	npc.rig.look_target = null
	if gun_id != "" and Arsenal.has(gun_id):
		gun = Firearm.create(gun_id)


func position() -> Vector3:
	return npc.global_position


func eye(low: bool = false) -> Vector3:
	return npc.global_position + Vector3(0, 0.85 if low else 1.45, 0)


## Abaixado: o corpo físico também encolhe, para a cobertura baixa proteger de verdade.
func set_low(on: bool) -> void:
	if on == _low:
		return
	_low = on
	npc.set_low(on)


func is_low() -> bool:
	return _low


func show_gun(on: bool) -> void:
	if gun != null:
		npc.rig.set_prop(String(gun.def.modelo), on)


func has_gun_out() -> bool:
	return gun != null and npc.rig.has_prop(String(gun.def.modelo))


## Traça o caminho; falso se não houver.
func go(to: Vector3) -> bool:
	_path = fight.grid.path(npc.global_position, to)
	if _path.is_empty() and not fight.grid.contains(npc.global_position):
		_path = fight.way_in(npc.global_position, to)
	_i = 0
	return not _path.is_empty()


## Anda pelo caminho traçado. Com `face`, vai olhando para um ponto (de lado, de costas).
## Verdadeiro quando chegou.
func walk(delta: float, speed: float, face: Variant = null) -> bool:
	if _i >= _path.size():
		return true
	var target := _path[_i]
	if npc.drive(target, speed, delta, face == null) < 0.14:
		_i += 1
	if face != null:
		npc.face_point(face)
		var d := target - npc.global_position
		d.y = 0.0
		if d.length() > 0.05:
			var local := npc.global_transform.basis.inverse() * d.normalized()
			npc.rig.strafe = Vector2(local.x, -local.z)
	else:
		npc.rig.strafe = Vector2(0, 1)
	return _i >= _path.size()


## Passo curto e direto (sair e voltar da quina).
func step_to(p: Vector3, speed: float, delta: float) -> bool:
	var left := npc.drive(p, speed, delta, false)
	var d := p - npc.global_position
	d.y = 0.0
	if d.length() > 0.05:
		var local := npc.global_transform.basis.inverse() * d.normalized()
		npc.rig.strafe = Vector2(local.x, -local.z)
	return left < 0.08


func find_cover(threats: Array[Vector3], opts: Dictionary) -> bool:
	opts["taken"] = fight.taken_spots(self)
	var s := CoverFinder.search(fight.space(), fight.grid, npc.global_position, threats, opts, fight.rng)
	if s.is_empty():
		return false
	spot = s
	return go(s.pos)


## Vai para onde dê para enxergar alguém que se escondeu bem.
func go_look(target: Vector3) -> bool:
	var s := CoverFinder.sight(fight.space(), fight.grid, npc.global_position, target, {"taken": fight.taken_spots(self)}, fight.rng)
	if s.is_empty():
		return false
	spot = s
	return go(s.pos)


## A cobertura atual ainda protege deste ponto?
func is_protected_from(p: Vector3) -> bool:
	return not Ballistics.open(fight.space(), p + Vector3(0, CoverFinder.EYE, 0), npc.global_position + Vector3(0, CoverFinder.BODY, 0))


func can_see(node: Node3D, low: bool = false) -> bool:
	return Ballistics.open(fight.space(), eye(), node.global_position + Vector3(0, 0.75 if low else 1.3, 0))


## Aponta (ou abaixa) a arma para um ponto.
func aim_at(p: Variant) -> void:
	if p == null:
		npc.rig.arms = "armed" if has_gun_out() and stance == "aim" else ""
		npc.rig.aim_pitch = 0.0
		return
	var to: Vector3 = p
	npc.face_point(to)
	npc.rig.arms = stance
	var d := to - eye()
	npc.rig.aim_pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.7, 0.7)


## Dispara contra um ponto; `error` multiplica a abertura. Devolve o que acertou.
func shoot(at: Vector3, error: float, is_target: Callable) -> Dictionary:
	gun.fire()
	var from := eye(_low)
	var dir := Ballistics.scatter((at - from).normalized(), gun.spread(0.0, false) * error * aim_error, fight.rng)
	var hit := Ballistics.trace(fight.space(), from, dir, float(gun.def.alcance), [npc.get_rid()], is_target)
	var kind := String(gun.def.modelo)
	var tip := npc.rig.prop(kind).muzzle() if npc.rig.has_prop(kind) else from
	fight.fx.shot(tip, hit)
	AudioManager.play_sfx_3d(String(gun.def.som), tip, 1.0, fight.rng.randf_range(0.94, 1.06), 160.0)
	hit["from"] = from
	hit["dir"] = dir
	return hit


## Volta a ser uma pessoa comum (fim do confronto).
func release() -> void:
	if not is_instance_valid(npc):
		return
	set_low(false)
	npc.rig.disarm()
	if gun != null:
		npc.rig.set_prop(String(gun.def.modelo), false)
