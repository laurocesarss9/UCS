class_name PoliceReaction
extends RefCounted
## Como alguém reage a uma ordem de parada. Função pura: temperamento da pessoa + situação + sorteio.
##
##   coopera  para e atende            duvida   para, sem saber se é com ela (espera confirmação)
##   reclama  para, contrariada        congela  assusta-se: para de mãos para cima
##   ignora   segue andando            foge     sai correndo
##
## Correr não prova culpa: gente inocente e assustada também foge. A reputação com a comunidade
## muda a conta para todo mundo: onde a polícia é respeitosa, mais gente para e conversa. Bairro,
## roupa e cor da pele não são parâmetros (e o teste cobra isso).

const OUTCOMES: Array[String] = ["coopera", "duvida", "reclama", "congela", "ignora", "foge"]


## Peso de cada reação. `ctx`:
##   firme (bool)     grito de "Parado!" em vez de "um instante, por favor"
##   ordem (int)      1ª, 2ª, 3ª vez que a ordem é dada
##   distancia (m)    longe, a dúvida cresce (e a chance de correr também)
##   apressado (bool) já ia com pressa (chuva, atraso)
##   reputacao (int)  com a comunidade, −100..100
##   vezes (int)      quantas vezes já foi parada; gentil (bool): se da última vez foi bem tratada
##   motivo (String)  "" | chamado | flagrante | atitude
##   fuga (bool)      pode fugir (há por onde e o sistema de perseguição está ativo)
static func weights(f: PersonFile, ctx: Dictionary) -> Dictionary:
	var firm := bool(ctx.get("firme", false))
	var order := maxi(1, int(ctx.get("ordem", 1)))
	var dist := float(ctx.get("distancia", 4.0))
	var hurry := bool(ctx.get("apressado", false))
	var rep := clampf(float(ctx.get("reputacao", 0)) / 100.0, -1.0, 1.0)
	var times := int(ctx.get("vezes", 0))
	var polite := bool(ctx.get("gentil", true))
	var reason := String(ctx.get("motivo", ""))
	var w := {}
	w["coopera"] = maxf(0.1, 0.9 + 1.5 * f.calm + 1.1 * rep + (0.5 if times > 0 and polite else 0.0))
	w["duvida"] = (0.5 if dist > 6.0 else 0.22) * (1.0 if order == 1 else 0.15)
	w["reclama"] = 0.1 + 1.1 * f.pride * f.pride + (0.3 if hurry else 0.0) + maxf(0.0, -rep) * 0.9 \
		+ (0.45 * times if not polite else 0.12 * times)
	w["congela"] = 0.85 * f.fear * f.fear * f.fear + (0.3 * f.fear if firm else 0.0)
	w["ignora"] = (0.05 + 0.4 * f.pride + (0.3 if hurry else 0.0) + maxf(0.0, -rep) * 0.4 \
		+ (0.25 if dist > 9.0 else 0.0)) * (0.45 if firm else 1.0) * pow(0.4, order - 1)
	var flee := 0.0
	if bool(ctx.get("fuga", false)):
		if not f.issue.is_empty():
			flee += 0.5 + 0.6 * f.fear
		if reason == "flagrante":
			flee += 1.4
		elif reason == "chamado" and bool(ctx.get("envolvido", false)):
			flee += 1.0
		# medo sem culpa: poucos, mas existem
		flee += maxf(0.0, f.fear - 0.82) * 2.2 * (1.0 - 0.5 * rep)
		flee *= (1.35 if dist > 8.0 else 1.0) * (1.2 if firm else 1.0)
	w["foge"] = flee
	return w


## Sorteia a reação; `r` de 0 a 1.
static func decide(f: PersonFile, ctx: Dictionary, r: float) -> String:
	var w := weights(f, ctx)
	var total := 0.0
	for k: String in OUTCOMES:
		total += float(w[k])
	var x := clampf(r, 0.0, 0.999999) * total
	for k: String in OUTCOMES:
		x -= float(w[k])
		if x < 0.0:
			return k
	return "coopera"
