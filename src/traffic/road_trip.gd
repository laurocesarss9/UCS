class_name RoadTrip
extends RefCounted
## O que um carro do trânsito com destino tem a fazer: por onde segue, em que faixa fica e onde para. Quem dirige é o
## TrafficCar, como os outros; ele pergunta e a viagem responde. Há uma para cada serviço: a linha de um ônibus
## (BusTrip), a viatura e a ambulância que vêm atender (ServiceTrip), quem foi mandado encostar (PullOver), quem alguém
## procura (Roam), quem foge da polícia (Getaway), quem bateu e está parado na rua (Stranded).

const Lane := RoadNetwork.Lane
const PULL_FROM := 19.0                # a esta distância começa a encostar, e mais cedo quanto mais tiver de ir para o lado
const PULL_MORE := 3.6
const PULL_END := 6.0                  # perto assim já está junto do meio-fio, só endireitando
const THERE := 0.6                     # folga para considerar que chegou
const LET_PASS := 7.0                  # quanto espera uma brecha para sair de onde encostou (s)
const HEADWAY := 3.0                   # e brecha é ninguém a menos disto dele (s)
const BESIDE := 0.4                    # folga para quem passa ao lado enquanto ele volta para o meio da faixa (m)
const RUSH := 1.4                      # com pressa: quanto do limite da rua faz
const RUSH_TURN := 6.4                 # nas conversões (m/s)
const RUSH_CROSS := 7.5                # e ao atravessar um cruzamento em que não tem a preferência
const SQUEEZE := 9.0                   # e a que velocidade passa rente a alguém

var car: TrafficCar = null
var blinker := 0
var urgent := false                    # com pressa e com direito a ela: passa entre os carros e avança o sinal com cuidado
var real := false                      # é um Vehicle desde que surge: tem portas, giroflex, sirene
var needed := false                    # não some da rua enquanto a viagem não acabar
var deaf := false                      # não abre caminho para sirenes: já está às voltas com a polícia
var signals := true                    # dá seta
var stays := false                     # não pega rua que sai do mapa
var stoppable := false                 # a polícia pode mandar encostar no meio desta viagem
var late := false                      # muda de faixa mesmo já perto da esquina, com menos folga que os outros
var blocks := false                    # parado no meio da rua: quem vem atrás guarda distância para dar a volta
var squeeze := SQUEEZE


func enter_street(c: TrafficCar) -> void:
	car = c


func leave_street() -> void:
	car = null


## O motorista pergunta: quantos metros faltam até onde tem de parar? INF: nada o segura; 0: fica onde está.
func think() -> float:
	return INF


## Com pressa: onde quer ficar, em metros à direita do meio da faixa (o Weaver acha a brecha mais perto disso).
func wish() -> float:
	return 0.0


## E quantos metros de rua ainda vai usar: quem está parado depois disso não o tira do lugar em que quer ficar.
func span() -> float:
	return INF


## Por que conversão sair da faixa `l` (nulo: tanto faz).
func turn_at(_l: Lane) -> Lane:
	return null


## Anda pela faixa `l` mesmo que ela seja estreita demais para este carro?
func may_use(_l: Lane) -> bool:
	return false


## Em que faixa precisa estar (nulo: tanto faz).
func lane_wanted() -> Lane:
	return null


## Vai parar antes do fim da faixa em que está? (não pede a vez no cruzamento seguinte)
func stops_here() -> bool:
	return false


## Parado onde queria?
func is_docked() -> bool:
	return false


## Mandaram ir em frente, mesmo no vermelho? Vai com cuidado, cedendo a quem já atravessa.
func is_waved_on() -> bool:
	return false


## A cada passo de física, enquanto está na rua.
func step(_dt: float) -> void:
	pass


## Solto na física depois de um tranco: continua dirigindo? Quem responde que sim cuida de voltar para a faixa
## (Traffic.rejoin); os outros param, ou o trânsito os põe de volta.
func wrestle(_dt: float) -> bool:
	return false


## Com pressa: até quanto anda em `l` (m/s).
func rush(l: Lane) -> float:
	if l.junction == null:
		return l.speed * RUSH
	if l.turn != RoadNetwork.Turn.STRAIGHT:
		return RUSH_TURN
	return l.speed * RUSH if car.traffic.is_clear_way(l) else RUSH_CROSS


## Número da placa; negativo: sorteada.
func plate() -> int:
	return -1


## E da cor (VehicleCatalog.PAINTS).
func paint() -> int:
	return -1


# ------------------------------------------------------------------ encostar e sair

## Vai encostando enquanto chega: faltam `left` metros, e o lugar fica `pull` metros à direita do meio da faixa
## (negativo: à esquerda, em rua de mão única).
func _ease_in(left: float, pull: float) -> void:
	car.side_to = _pulling(left, pull)
	if left < PULL_FROM + PULL_MORE * absf(pull) + 10.0:
		blinker = 1 if pull >= 0.0 else -1


func _pulling(left: float, pull: float) -> float:
	return pull * (1.0 - smoothstep(PULL_END, PULL_FROM + PULL_MORE * absf(pull), left))


## Chegou e parou?
func _is_there(left: float) -> bool:
	return left < THERE and car.v < 0.12


## Dá para voltar para a pista: ninguém vem na faixa a ponto de ter de frear por causa dele, nem está passando ao lado.
func _way_out() -> bool:
	if car.traffic.others.any(_is_passing):
		return false
	if absf(car.side) < 1.0:
		return true
	for c: TrafficCar in car.traffic.on_lane(car.lane):
		var behind := car.s - car.half.y - c.s - c.half.y
		if c != car and behind > -car.half.y * 2.0 and c.v > 1.5 and behind < c.v * HEADWAY:
			return false
	return true


## Um veículo que não é do trânsito (a viatura de quem joga) vem no mesmo rumo, por onde ele vai passar ao voltar para o
## meio da faixa?
func _is_passing(m: RoadMover) -> bool:
	var me := car.mover
	if m == me or m.speed < 1.5 or m.fwd.dot(me.fwd) < 0.5 or not m.on_level(me.pos):
		return false
	var at := me.local(m.pos)
	var behind := -at.y - me.half.y - m.half.y
	var beside := -at.x * signf(car.side)
	return behind > -me.half.y * 2.0 and behind < m.speed * HEADWAY and beside > 0.0 \
			and beside - m.half.x < absf(car.side) + me.half.x + BESIDE
