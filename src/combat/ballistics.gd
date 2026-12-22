class_name Ballistics
extends RefCounted
## Trajetória de um disparo: uma reta até a primeira coisa sólida. Só acerta quem faz parte do
## confronto (`is_target`); quem não tem nada com isso está fora do alcance das regras — ninguém é
## ferido por engano — e Ventura nem chega a apontar para essas pessoas (ver Gunplay).

const WORLD := 1 | 8 | 32            # cenário, veículos e objetos
const PEOPLE := 2 | 4
const MAX_SKIP := 8                  # pessoas de fora do confronto atravessadas pela reta


## {"pos", "normal", "node" (pessoa atingida ou null), "dist", "kind": pessoa|veiculo|objeto|mundo|nada}
static func trace(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, reach: float,
		exclude: Array[RID], is_target: Callable) -> Dictionary:
	var to := from + dir * reach
	var q := PhysicsRayQueryParameters3D.create(from, to, WORLD | PEOPLE)
	var ex := exclude.duplicate()
	for i in MAX_SKIP:
		q.exclude = ex
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return {"pos": to, "normal": -dir, "node": null, "dist": reach, "kind": "nada"}
		var c: Variant = hit["collider"]
		var pos: Vector3 = hit["position"]
		if c is CharacterBody3D:
			if not is_target.call(c):
				ex.append(hit["rid"])
				continue
			return {"pos": pos, "normal": hit["normal"], "node": c, "dist": from.distance_to(pos), "kind": "pessoa"}
		var kind := "mundo"
		if c is CollisionObject3D and (c as CollisionObject3D).collision_layer & 8 != 0:
			kind = "veiculo"
		elif c is CollisionObject3D and (c as CollisionObject3D).collision_layer & 32 != 0:
			kind = "objeto"
		return {"pos": pos, "normal": hit["normal"], "node": null, "dist": from.distance_to(pos), "kind": kind}
	return {"pos": to, "normal": -dir, "node": null, "dist": reach, "kind": "nada"}


## Desvia a direção dentro de um cone (graus), mais denso no centro.
static func scatter(dir: Vector3, degrees: float, rng: RandomNumberGenerator) -> Vector3:
	if degrees <= 0.001:
		return dir
	var a := rng.randf() * TAU
	var r := tan(deg_to_rad(degrees)) * sqrt(rng.randf()) * rng.randf_range(0.6, 1.0)
	var right := dir.cross(Vector3.UP)
	right = right.normalized() if right.length() > 0.01 else Vector3.RIGHT
	var up := right.cross(dir).normalized()
	return (dir + right * (cos(a) * r) + up * (sin(a) * r)).normalized()


## Nada sólido entre dois pontos?
static func open(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, WORLD)).is_empty()
