class_name LipSync
extends RefCounted
## Texto em português → movimento da boca. Cada som vira uma forma (quanto abre, estica ou arredonda,
## se os lábios se fecham) com a sua duração; vírgulas e pontos viram pausas. A mesma fala dá sempre
## o mesmo movimento. Com dublagem, `fit` estica a sequência até a duração do áudio.
##
## Não é fonética de verdade: é o que a gente lê nos lábios. M, P e B fecham a boca; F e V encostam o
## lábio nos dentes; A abre; E e I esticam; O e U arredondam.

# formas: x = abre (0..1), y = estica (+) ou arredonda (−), z = lábios fechados, w = lábio nos dentes
const SHAPES := {
	"a": Vector4(0.80, 0.12, 0, 0), "e": Vector4(0.48, 0.45, 0, 0), "i": Vector4(0.22, 0.75, 0, 0),
	"o": Vector4(0.52, -0.70, 0, 0), "u": Vector4(0.22, -1.0, 0, 0),
	"m": Vector4(0, 0, 1, 0), "f": Vector4(0.08, 0.1, 0, 1), "s": Vector4(0.13, 0.35, 0, 0),
	"x": Vector4(0.20, -0.45, 0, 0), "l": Vector4(0.32, 0.1, 0, 0), "k": Vector4(0.30, 0.0, 0, 0),
	"_": Vector4(0, 0, 0.12, 0),
}
const VOWELS := {"a": "a", "á": "a", "à": "a", "â": "a", "ã": "a", "e": "e", "é": "e", "ê": "e", "i": "i", "í": "i",
	"y": "i", "o": "o", "ó": "o", "ô": "o", "õ": "o", "u": "u", "ú": "u", "ü": "u", "w": "u"}
const CONSONANTS := {"m": "m", "b": "m", "p": "m", "f": "f", "v": "f", "s": "s", "z": "s", "ç": "s", "x": "x", "j": "x",
	"l": "l", "n": "l", "d": "l", "t": "l", "r": "l", "c": "k", "g": "k", "q": "k", "k": "k"}
const VOWEL_TIME := 0.098
const CONSONANT_TIME := 0.058
const PAUSES := {",": 0.18, ";": 0.24, ":": 0.24, ".": 0.36, "!": 0.36, "?": 0.38, "…": 0.55, "—": 0.24, "–": 0.24}

const MIN_PAUSE := 0.4        # com pressa, as pausas encolhem até isto antes de a fala acelerar

## Sequência: instante em que cada forma começa e a forma (sílabas fortes abrem mais).
var times := PackedFloat32Array()
var shapes := PackedVector4Array()
var length := 0.0
## Instantes das sílabas fortes (a cabeça acompanha) e do fim de cada pergunta (a sobrancelha sobe).
var beats := PackedFloat32Array()
var asks := PackedFloat32Array()
## Fala com exclamação: boca, cabeça e olhos com mais força.
var energy := 1.0

var _spans := PackedFloat32Array()        # duração de cada forma
var _rests := PackedInt32Array()          # quais são pausas
var _beat_at := PackedInt32Array()
var _ask_at := PackedInt32Array()


static func from_text(text: String) -> LipSync:
	var s := LipSync.new()
	s._read(text)
	s._lay()
	return s


## Fala sem texto conhecido (conversa de rua ao longe): sílabas quaisquer por `seconds`.
static func babble(seconds: float, rng_seed: int) -> LipSync:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var words := ["mas", "isso", "aqui", "nao", "voce", "olha", "tava", "ali", "ontem", "falou", "depois", "outro", "lado", "gente"]
	var t := ""
	while t.length() < int(seconds * 15.0):
		t += str(words[rng.randi() % words.size()]) + (", " if rng.randf() < 0.18 else " ")
	return from_text(t).fit(seconds)


func _read(text: String) -> void:
	var low := text.to_lower().replace("...", "…").replace("qu", "k").replace("gu", "g").replace("ch", "x") \
		.replace("nh", "n").replace("lh", "l").replace("rr", "r").replace("ss", "s")
	energy = 1.25 if "!" in low else 1.0
	var last := ""
	var vowels_in_word := 0
	var since_beat := 1.0
	for i in low.length():
		var c := low[i]
		var spent := 0.0
		if VOWELS.has(c):
			var v: String = VOWELS[c]
			# vogal com acento, ou a primeira da palavra, abre mais
			var strong := c in "áéíóúâêô" or vowels_in_word == 0
			vowels_in_word += 1
			if last == v:
				spent = _hold(VOWEL_TIME * 0.5)
			else:
				var shape: Vector4 = SHAPES[v]
				shape.x *= 1.0 if strong else 0.72
				if strong and since_beat > 0.34:
					_beat_at.append(shapes.size())
					since_beat = 0.0
				spent = _add(shape, VOWEL_TIME * (1.12 if strong else 0.92))
				last = v
		elif CONSONANTS.has(c):
			var k: String = CONSONANTS[c]
			var next := low[i + 1] if i + 1 < low.length() else " "
			if c == "m" and not VOWELS.has(next):
				spent = _hold(CONSONANT_TIME * 0.6)        # no fim da sílaba, M só nasala a vogal
			else:
				if (c == "c" or c == "g") and next in "eiéêí":
					k = "s" if c == "c" else "x"
				spent = _hold(CONSONANT_TIME) if last == k else _add(SHAPES[k], CONSONANT_TIME)
				last = k
		else:
			vowels_in_word = 0
			if PAUSES.has(c):
				if c == "?":
					_ask_at.append(shapes.size())
				if last == "_":
					spent = _hold(float(PAUSES[c]))
				else:
					_rests.append(shapes.size())
					spent = _add(SHAPES["_"], float(PAUSES[c]))
				last = "_"
		since_beat += spent


func _add(shape: Vector4, span: float) -> float:
	shapes.append(shape)
	_spans.append(span)
	return span


## A forma atual dura mais um pouco (vogal repetida, som que não muda a boca).
func _hold(span: float) -> float:
	if _spans.is_empty():
		return _add(SHAPES["_"], span)
	_spans[_spans.size() - 1] += span
	return span


## Recalcula os instantes a partir das durações.
func _lay() -> void:
	times.resize(_spans.size())
	length = 0.0
	for i in _spans.size():
		times[i] = length
		length += _spans[i]
	beats.clear()
	for i in _beat_at:
		beats.append(times[i])
	asks.clear()
	for i in _ask_at:
		asks.append(times[mini(i, times.size() - 1)])


## Ajusta a sequência para durar `seconds`. Com pressa, primeiro encolhem as pausas.
func fit(seconds: float) -> LipSync:
	if length <= 0.01:
		return self
	if seconds < length:
		var rests := 0.0
		for i in _rests:
			rests += _spans[i]
		if rests > 0.0:
			var k := clampf((seconds - (length - rests)) / rests, MIN_PAUSE, 1.0)
			for i in _rests:
				_spans[i] *= k
			_lay()
	var k := seconds / length
	for i in _spans.size():
		_spans[i] *= k
	_lay()
	return self


## Quantas vezes mais rápido que o natural a boca teria de ir para a fala caber em `seconds`.
func rush(seconds: float) -> float:
	var rests := 0.0
	for i in _rests:
		rests += _spans[i]
	return (length - rests * (1.0 - MIN_PAUSE)) / maxf(seconds, 0.01)


## Forma da boca no instante t (sem suavizar: quem anima é que mistura uma na outra).
func at(t: float) -> Vector4:
	if t < 0.0 or t >= length or times.is_empty():
		return Vector4.ZERO
	return shapes[clampi(times.bsearch(t, false) - 1, 0, shapes.size() - 1)]


## Quanto a sílaba forte mais próxima pesa neste instante (0..1), para o aceno de cabeça.
func beat(t: float) -> float:
	if beats.is_empty():
		return 0.0
	var i := beats.bsearch(t, false) - 1
	if i < 0:
		return 0.0
	return exp(-pow((t - beats[i] - 0.09) / 0.10, 2.0))


## Quanto este instante é o fim de uma pergunta (0..1).
func ask(t: float) -> float:
	var out := 0.0
	for q in asks:
		out = maxf(out, smoothstep(q - 0.75, q - 0.25, t) * (1.0 - smoothstep(q + 0.15, q + 0.6, t)))
	return out
