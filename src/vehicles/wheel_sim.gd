class_name WheelSim
extends RefCounted
## Uma roda da simulação: onde ela toca o chão (varredura de um cilindro fino para baixo, que sobe meio-fio
## sem tranco), quanto a mola está comprimida e quanto o pneu desliza. As forças são somadas no Vehicle.

const BUMP := 0.13               # curso para cima a partir do repouso (m)
const DROOP := 0.17              # e para baixo
const START := 0.42              # a varredura parte mais do alto: o que já encosta na roda no começo é ignorado

var at := Vector3.ZERO           # centro da roda em repouso, no carro
var radius := 0.32
var front := false
var driven := false
var rest_load := 4000.0          # peso que ela segura com o carro parado (N)
var stiffness := 51000.0
var damping := 3600.0

var grounded := false
var compression := 0.0           # m, para cima a partir do repouso
var normal := Vector3.UP
var contact := Vector3.ZERO
var ground_velocity := Vector3.ZERO
var load := 0.0                  # força da mola agora (N)
var steer := 0.0
var spin := 0.0                  # ângulo da roda
var turning := 0.0               # velocidade da banda de rodagem (m/s)
var slip := 0.0                  # 0 a 1: quanto o pneu está arrastando


## Procura o chão embaixo da roda. `query` é reaproveitada entre as rodas (a forma já é a do cilindro).
func probe(space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D, car: Transform3D) -> void:
	var up := car.basis.y
	var top := car * (at + Vector3(0, START, 0))
	var motion := -up * (START + DROOP)
	query.transform = Transform3D(car.basis * Basis(Vector3.UP, steer) * Basis(Vector3.BACK, PI * 0.5), top)
	query.motion = motion
	var hit := space.cast_motion(query)
	if hit.is_empty() or hit[1] >= 1.0:
		grounded = false
		compression = move_toward(compression, -DROOP, 0.03)
		load = 0.0
		return
	grounded = true
	compression = minf(START - hit[0] * (START + DROOP), BUMP)
	query.transform.origin = top + motion * hit[1]
	query.motion = Vector3.ZERO
	var info := space.get_rest_info(query)
	if info.is_empty():
		normal = up
		contact = top + motion * hit[0] - up * radius
		ground_velocity = Vector3.ZERO
	else:
		normal = info.normal
		contact = info.point
		ground_velocity = info.linear_velocity
		if normal.dot(up) < 0.35:          # encostou de lado numa parede: ela não segura o carro
			normal = up
		# o apoio é no meio da largura do pneu, não na ponta do cilindro
		var axis := query.transform.basis.y
		contact -= axis * (contact - query.transform.origin).dot(axis)


## Força da mola e do amortecedor. `rise`: velocidade do carro para cima no ponto da roda.
func spring(rise: float) -> float:
	if not grounded:
		return 0.0
	var f := rest_load + stiffness * compression - damping * rise
	if compression > BUMP * 0.75:          # batente
		f += stiffness * 2.5 * (compression - BUMP * 0.75)
	load = clampf(f, 0.0, rest_load * 4.5)
	return load
