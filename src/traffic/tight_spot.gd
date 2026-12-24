class_name TightSpot
extends Object
## Parou perto demais de um carro que não vai sair dali (uma batida, CallCrash). Para dar a volta, o motorista vira o
## volante até o batente e, se nem assim couber, dá um pouco de ré, desde que haja espaço e ninguém a pé atrás.

const STEER := 0.55                      # volante no batente: quanto vai para o lado por metro que anda
const BACK := 0.9                        # de ré (m/s)
const AFTER := 1.0                       # parado há tanto (s)
const MARGIN := 0.4                      # um pouco mais do que o justo (m)
const BEHIND := 0.9                      # até onde chega perto de quem está atrás (m)
const RETURN := 26.0                     # rua que sobra adiante para voltar à faixa de antes (m)
const ASK := 4.0                         # e, sem brecha na outra faixa por tanto tempo (s), pede passagem
const OPENING := 4.4                     # quem deixa entrar fica a tanto da traseira de quem pede (m)...
const ENOUGH := 8.0                      # ... e desiste da gentileza depois de tanto tempo parado (s)
const STROLL := 2.2                      # gente a esta distância da traseira: espera (m)
const YIELD := 6.5                       # quem está atrás dele recua também, até abrir tanto (m)


## `c` tem de recuar, e pode? Para sair de trás de `lead`, que bateu e está a `gap` metros, se precisa de `need`; ou para
## dar espaço a `lead`, que está preso assim.
static func backs(c: TrafficCar, lead: TrafficCar, gap: float, need: float) -> bool:
	c.cramped = c.v < 0.05 and c.waiting > AFTER and (c.trip == null or not c.trip.is_docked()) \
		and gap < (need + MARGIN if lead.is_blocking() else YIELD)
	return c.cramped and room_behind(c) > BEHIND


## Metros livres atrás de `c`: até o cruzamento de onde veio, o carro seguinte, a viatura, alguém a pé.
static func room_behind(c: TrafficCar) -> float:
	var out := c.s - c.half.y
	for l: RoadNetwork.Lane in [c.lane, c.also]:
		if l == null:
			continue
		for o: TrafficCar in c.traffic.on_lane(l):
			if o != c and o.s < c.s:
				out = minf(out, c.s - o.s - c.half.y - o.half.y)
	for m in c.traffic.others:
		var p := c.mover.local(m.pos)
		if m != c.mover and c.mover.on_level(m.pos) and p.y < 0.0 and absf(p.x) < c.half.x + m.half.y:
			out = minf(out, -p.y - c.half.y - m.half.y)
	for w in c.traffic.walkers:
		var p := c.mover.local(w.pos)
		if c.mover.on_level(w.pos) and p.y < 0.0 and -p.y < c.half.y + STROLL and absf(p.x) < c.half.x + 0.6:
			return 0.0
	return out
