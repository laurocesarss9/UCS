class_name DialogueShots
extends RefCounted
## Os planos das conversas, só geometria: dado onde estão os dois, para onde a câmera olha e de onde
## ela pode olhar, em ordem de preferência. Quem escolhe entre esses lugares, vendo o que há no
## caminho, é o DialogueDirector.
##
## `side` guarda o lado da conversa em que a câmera está (1 = direita de quem vai de Ventura até a
## outra pessoa). Os planos preferem esse lado: assim, num corte, quem olhava para a direita
## encontra alguém olhando para a esquerda, e os dois parecem se olhar.

const FAR := 4.2                     # além disso, os dois não cabem juntos num plano de conversa
const CLOSE := 1.3                   # plano fechado: da câmera ao rosto
const PUSH := 0.16                   # quanto ela ainda se aproxima, devagar, enquanto a pessoa fala
const LAP := 0.8                     # até onde vão, à frente do corpo, as pernas e as mãos de quem está sentado


## Um enquadramento a experimentar.
class Shot:
	var look := Vector3.ZERO
	var from: Array[Vector3] = []
	var must_see: Array[Vector3] = []     # pontos que precisam aparecer, além do alvo
	var listener_blocks := false          # quem ouve pode tapar o rosto de quem fala: aí muda de ângulo
	var fov := 0.0                        # 0 = lente padrão dos planos
	var rate := 4.5                       # velocidade com que a câmera chega
	var fly_in := false                   # sendo o primeiro, sai da câmera do jogo e vem, em vez de cortar
	var push := 0.0                       # aproximação lenta durante a fala, em metros
	var focus := 0.0                      # além desta distância o fundo desfoca (0 = tudo nítido)


## Onde estão os dois e quem fala.
class Pair:
	var ventura: Vector3
	var other: Vector3
	var dir: Vector3                      # de Ventura para a outra pessoa, na horizontal
	var right: Vector3
	var mid: Vector3
	var dist: float
	var subject: Vector3                  # cabeça de quem fala
	var listener: Vector3
	var fwd: Vector3                      # de quem ouve para quem fala
	var ventura_speaks: bool
	var side := 1.0
	var lap := 0.0                        # quem ouve está sentado (LAP): a câmera não fica entre os joelhos dele

	func _init(v: Vector3, o: Vector3, fallback: Vector3, by_ventura: bool) -> void:
		ventura = v
		other = o
		ventura_speaks = by_ventura
		dir = Vector3(o.x - v.x, 0.0, o.z - v.z)
		if dir.length() < 0.1:
			dir = Vector3(fallback.x, 0.0, fallback.z)
		dist = dir.length()
		dir = dir.normalized()
		right = dir.cross(Vector3.UP).normalized()
		mid = (v + o) * 0.5
		subject = v if ventura_speaks else o
		listener = o if ventura_speaks else v
		fwd = -dir if ventura_speaks else dir

	## De que lado da conversa fica um ponto.
	func side_of(p: Vector3) -> float:
		return 1.0 if (p - mid).dot(right) >= 0.0 else -1.0


## Abertura: de lado (ou na diagonal, em cômodos apertados), os dois no quadro.
static func opening(p: Pair) -> Shot:
	var s := Shot.new()
	s.look = p.mid - Vector3(0, 0.12, 0)
	s.rate = 3.0
	s.fly_in = true
	var reach := 1.6 + p.dist * 0.9
	for k: float in [1.0, -1.0]:
		s.from.append(p.mid + p.right * reach * k * p.side + Vector3(0, 0.15, 0) - p.dir * 0.2)
	for k: float in [1.0, -1.0]:
		s.from.append(p.mid + (p.right * k * p.side - p.dir * 0.7).normalized() * reach + Vector3(0, 0.25, 0))
		s.from.append(p.mid + (p.right * k * p.side + p.dir * 0.7).normalized() * reach + Vector3(0, 0.25, 0))
	s.must_see = [p.other, p.ventura]
	return s


## Quem fala, por cima do ombro de quem ouve; se o ombro tapar o rosto, o ângulo abre.
static func over_shoulder(p: Pair) -> Shot:
	var s := Shot.new()
	s.look = p.subject - Vector3(0, 0.12, 0)
	s.fov = 40.0
	s.listener_blocks = true
	if p.listener.y - p.subject.y > 0.45:
		# quem fala está sentado ou abaixado (ou quem ouve, sentado no alto): a câmera desce para perto, em vez de olhar das
		# costas de quem está mais alto
		var room := maxf(p.dist - p.lap, 0.9) if p.lap > 0.0 else INF
		for k: float in [0.5, -0.5, 0.9, -0.9]:
			s.from.append(p.subject - p.fwd * minf(1.55 if absf(k) < 0.6 else 1.3, room) + p.right * k * p.side + Vector3(0, 0.22, 0))
	for k: float in [0.5, -0.5, 0.85, -0.85]:
		s.from.append(p.listener - p.fwd * (0.95 if absf(k) < 0.6 else 0.75) + p.right * k * p.side + Vector3(0, 0.08, 0))
	for k: float in [1.0, -1.0]:
		s.from.append(p.mid + p.right * k * p.side * (1.3 + p.dist * 0.6) + Vector3(0, 0.1, 0))
	return s


## Só o rosto de quem fala, visto do lado de quem ouve. Com respostas na tela, o rosto sobe no
## quadro para não ficar atrás delas.
static func close(p: Pair, choices: bool) -> Shot:
	var s := Shot.new()
	s.look = p.subject - Vector3(0, 0.12 if choices else 0.07, 0)
	s.fov = 28.0
	s.listener_blocks = true
	s.rate = 0.35
	s.push = PUSH
	s.focus = CLOSE + 0.5
	var up := 0.16 if p.listener.y - p.subject.y > 0.3 else 0.0      # quem está sentado olha para cima
	for deg: float in [26.0, -26.0, 42.0, -42.0, 10.0, -10.0]:
		var a := deg_to_rad(deg)
		s.from.append(p.subject + (-p.fwd * cos(a) + p.right * p.side * sin(a)) * CLOSE + Vector3(0, up, 0))
	return s


## Conversa pela janela de um carro de tamanho `dims`: primeiro os dois, vistos da frente dele, com a rua atrás; depois
## quem dirige, pelo vão da janela, e Ventura: de dentro do carro ou, se ele é baixo, por cima do capô.
static func window(p: Pair, car: Transform3D, dims: Vector3, opens: bool, choices: bool) -> Shot:
	var s := Shot.new()
	var ahead := -car.basis.z
	var side := signf((p.ventura - car.origin).dot(car.basis.x))
	var out := car.basis.x * side
	# do meio do carro, na altura da cabeça e ao lado de quem dirige: metros para o lado de Ventura, para cima e à frente
	var seat := p.other - out * (p.other - car.origin).dot(out)
	var head := (p.other - car.origin).dot(out)
	var edge := dims.x * 0.5
	var at := func(o: Vector3) -> Vector3: return seat + out * o.x + Vector3.UP * o.y + ahead * o.z
	if opens:
		s.look = p.mid - Vector3(0, 0.08, 0)
		s.fov = 46.0
		s.rate = 2.2
		s.fly_in = true
		s.must_see = [p.other, p.ventura]
		var mid := (p.mid - car.origin).dot(out)
		for o: Vector3 in [Vector3(1.35, 0.3, 2.5), Vector3(2.3, 0.35, 1.7), Vector3(2.4, 0.4, -1.6), Vector3(1.2, 0.45, -2.6)]:
			s.from.append(at.call(o + Vector3(mid, 0.0, 0.0)))
		return s
	s.listener_blocks = true
	if p.ventura_speaks:
		var up := p.ventura.y - p.other.y
		s.look = p.ventura - Vector3(0, 0.1, 0)
		if p.ventura.y > car.origin.y + dims.y + 0.04:
			s.fov = 36.0
			for o: Vector3 in [Vector3(0.2, up, 1.6), Vector3(0.0, up + 0.1, 1.2), Vector3(edge + 0.5, up, 1.6)]:
				s.from.append(at.call(o))
		else:
			s.fov = 44.0
			for o: Vector3 in ([Vector3(head - 0.42, -0.04, 0.42), Vector3(head - 0.5, 0.0, 0.1)] if head > 0.0
					else [Vector3(head + 0.3, -0.04, 0.3), Vector3(head + 0.4, 0.0, 0.05)]):
				s.from.append(at.call(o))
		return s
	s.look = p.other - Vector3(0, 0.16 if choices else 0.08, 0)
	s.fov = 34.0 if head > 0.0 else 40.0
	for o: Vector3 in ([Vector3(edge + 0.46, 0.0, 0.92), Vector3(edge + 0.72, 0.02, 1.25), Vector3(edge + 0.6, -0.02, -0.9)] if head > 0.0
			else [Vector3(edge - 0.2, -0.06, 0.42), Vector3(edge - 0.35, -0.04, 0.2)]):
		s.from.append(at.call(o))
	return s


## Plano aberto de ação (revista, algemas, socorro): os dois de corpo inteiro, juntos de quem recebe
## a ação, do ângulo em que nada (poste, árvore, carro) fica na frente.
static func wide(p: Pair) -> Shot:
	var s := Shot.new()
	var mid := p.other - p.dir * minf(p.dist * 0.5, 0.4)
	s.look = mid - Vector3(0, 0.45, 0)
	s.fov = 50.0
	s.rate = 2.0
	s.fly_in = true
	for reach: float in [2.5, 3.1]:
		for deg: float in [90.0, -90.0, 62.0, -62.0, 118.0, -118.0, 40.0, -40.0, 140.0, -140.0]:
			s.from.append(mid + p.dir.rotated(Vector3.UP, deg_to_rad(-deg * p.side)) * reach + Vector3(0, 0.05, 0))
	for h: Vector3 in [p.other, p.ventura]:
		s.must_see.append(h)
		s.must_see.append(h - Vector3(0, 0.75, 0))
	return s


## Abertura de um impasse, com os dois longe: por cima do ombro de Ventura, com lente longa.
static func far_opening(p: Pair) -> Shot:
	var s := Shot.new()
	s.look = p.ventura.lerp(p.other, 0.8) - Vector3(0, 0.25, 0)
	s.fov = clampf(rad_to_deg(atan(3.4 / (p.dist + 3.0))) * 2.0, 20.0, 44.0)
	s.rate = 1.6
	for k: float in [0.62, -0.62, 0.95, -0.95]:
		s.from.append(p.ventura - p.dir * 2.9 + p.right * k * p.side + Vector3(0, 0.12, 0))
	s.must_see = [p.other]
	return s


## Impasse, depois da abertura: de frente para quem fala, um de cada vez.
static func far(p: Pair, choices: bool) -> Shot:
	var s := Shot.new()
	s.look = p.subject - Vector3(0, 0.62 if choices else 0.16, 0)
	s.fov = 46.0
	s.rate = 1.6
	for k: float in [0.75, -0.75, 1.3, -1.3]:
		s.from.append(p.subject - p.fwd * (2.5 if absf(k) < 1.0 else 2.0) + p.right * k * p.side + Vector3(0, -0.12, 0))
	return s
