class_name Appearance
extends RefCounted
## Aparência de personagens: normaliza os dados de data/narrative/characters.json e gera
## variações aleatórias (mas respeitosas e diversas) para pedestres e moradores.
##
## Campos: skin, hair (short|buzz|curly|bun|long|wrap|bald), hair_color, outfit (tactical|casual|
## hoodie|beach|social|dress), top, bottom, shoes, height, build, facial_hair (|mustache|beard),
## extras (vest, backpack, cap, cap_flat, belt, radio, glasses, hood, shirt_print, bag; de serviço, com a cor em
## vest_color, helmet_color e apron_color: hi_vis, helmet, apron; moto_helmet, da cor de helmet_color). `trade`: o ofício de quem está de serviço (Trades).

const SKIN_TONES := ["#F1C9A5", "#E8BE98", "#D9A77E", "#C48A62", "#B07850", "#8D5A3B", "#7A4B2E", "#6B4229", "#4E2E1C", "#3A2216"]
const GREY_HAIR := ["#9C978F", "#BEB8B0"]
# repetidas = mais comuns: preto e castanho-escuro são maioria; loiro e tingido, exceção
const HAIR_COLORS := ["#120C08", "#17110C", "#2A1B12", "#4A3020", "#6E4A2A", "#9C978F", "#D8C08A", "#B5462E",
	"#120C08", "#17110C", "#2A1B12", "#4A3020", "#120C08", "#17110C", "#2A1B12", "#4A3020"]
const TOPS := ["#E9E3D2", "#2B2F36", "#C2577A", "#2E6FB5", "#3FA7A0", "#E0A21B", "#B3261E", "#F2F0EA", "#5B7F3A", "#7A4EA3", "#F07A1A", "#1F6E43", "#D9D4C5", "#8BB8D9"]
const BOTTOMS := ["#2E3A55", "#3B5D8C", "#454B53", "#5C5446", "#1E1F22", "#8A7A62", "#2F4F8A", "#6B6F75"]
const SHOES := ["#D9D9D9", "#1E1F22", "#3A2A1E", "#5A4636", "#B3261E", "#2E6FB5"]
const HATS := ["cap", "cap_flat", "hood", "helmet", "moto_helmet"]
const DEFAULT := {
	"skin": "#B07850", "hair": "short", "hair_color": "#17110C", "outfit": "casual",
	"top": "#E9E3D2", "bottom": "#2E3A55", "shoes": "#1E1F22", "height": 1.0, "build": 1.0,
	"facial_hair": "", "extras": [],
}

static var _characters: Dictionary = {}


static func from_dict(d: Dictionary) -> Dictionary:
	var a := DEFAULT.duplicate(true)
	for k in d:
		a[k] = d[k]
	a.height = clampf(float(a.height), 0.82, 1.12)
	a.build = clampf(float(a.build), 0.8, 1.3)
	return a


static func _load_characters() -> void:
	if _characters.is_empty():
		var data: Variant = Util.load_json("res://data/narrative/characters.json")
		if data is Dictionary:
			_characters = data.get("characters", {})


## Personagens da história com aparência própria (os que ganham rosto e roupa detalhados).
static func story_characters() -> Array[String]:
	_load_characters()
	var out: Array[String] = []
	for id: String in _characters:
		if (_characters[id] as Dictionary).has("appearance"):
			out.append(id)
	return out


static func for_character(id: String) -> Dictionary:
	_load_characters()
	var c: Dictionary = _characters.get(id, {})
	var a := from_dict(c.get("appearance", {}))
	if c.has("appearance"):
		a["hero"] = true      # personagem da história: cabeça, mãos e roupa detalhadas
	return a


## A mesma pessoa de capacete de moto, sem o que levava na cabeça. De farda, o capacete é o do grupamento.
static func helmeted(a: Dictionary, col: String = MotoHelmet.POLICE) -> Dictionary:
	var out := a.duplicate()
	out.extras = (a.get("extras", []) as Array).filter(func(x: String) -> bool: return x not in HATS) + ["moto_helmet"]
	out["helmet_color"] = col
	return out


## Pedestre aleatório coerente com o bairro (praia → roupa de praia; centro → roupa social).
static func random(rng: RandomNumberGenerator, district: String = "") -> Dictionary:
	var a := DEFAULT.duplicate(true)
	a.skin = SKIN_TONES[rng.randi() % SKIN_TONES.size()]
	var hair_roll := rng.randf()
	a.hair = "short" if hair_roll < 0.3 else ("buzz" if hair_roll < 0.45 else ("curly" if hair_roll < 0.62 else
		("long" if hair_roll < 0.78 else ("bun" if hair_roll < 0.88 else ("wrap" if hair_roll < 0.92 else "bald")))))
	a.hair_color = HAIR_COLORS[rng.randi() % HAIR_COLORS.size()]
	if rng.randf() < 0.12:
		a.hair_color = "#BEB8B0"
	a.top = TOPS[rng.randi() % TOPS.size()]
	a.bottom = BOTTOMS[rng.randi() % BOTTOMS.size()]
	a.shoes = SHOES[rng.randi() % SHOES.size()]
	a.height = rng.randf_range(0.9, 1.06)
	a.build = rng.randf_range(0.86, 1.22)
	var extras: Array = []
	match district:
		"praia":
			a.outfit = "beach" if rng.randf() < 0.65 else "casual"
		"centro", "arcos":
			a.outfit = "social" if rng.randf() < 0.45 else ("dress" if rng.randf() < 0.2 else "casual")
		"porto":
			var r := rng.randf()
			a.outfit = "casual" if r < 0.58 else ("social" if r < 0.74 else ("dress" if r < 0.86 else ("beach" if r < 0.94 else "hoodie")))
		_:
			var r := rng.randf()
			a.outfit = "casual" if r < 0.62 else ("hoodie" if r < 0.74 else ("dress" if r < 0.88 else "beach"))
	if a.outfit == "hoodie" and rng.randf() < 0.3:
		extras.append("hood")
	if rng.randf() < 0.14:
		extras.append("cap")
	if rng.randf() < 0.12:
		extras.append("glasses")
	if rng.randf() < 0.22:
		extras.append("bag")
	if rng.randf() < 0.25:
		extras.append("shirt_print")
	if rng.randf() < 0.14:
		a.facial_hair = "beard" if rng.randf() < 0.5 else "mustache"
	if a.outfit == "dress":
		a.facial_hair = ""         # (o sorteio continua o mesmo, para não mudar as outras pessoas)
	a.extras = extras
	a["face_id"] = _pick_face(a)
	return a


## Rosto da multidão (HeadBuilder.FACES) que combina com o resto da aparência. Sai da própria
## aparência, sem gastar sorteio: a mesma roupa, no mesmo corpo, tem sempre o mesmo rosto.
static func _pick_face(a: Dictionary) -> int:
	var h := absi(hash([a.skin, a.hair, a.hair_color, a.top, a.bottom, a.shoes, a.outfit, snappedf(a.height, 0.001), snappedf(a.build, 0.001)]))
	var fem := _fem_chance(a) > float(h % 1000) / 1000.0
	var grey := String(a.hair_color) in GREY_HAIR and String(a.hair) != "wrap"
	var ids: Array = [4, 7, 5] if grey else [0, 1, 2, 3, 5, 6]
	if fem:
		ids = [14, 11, 12] if grey else [8, 9, 10, 12, 13, 15]
	return int(ids[(h / 1000) % ids.size()])


## Chance de a pessoa com esta aparência ser mulher (cabelo cacheado e curto são ambíguos).
static func _fem_chance(a: Dictionary) -> float:
	if String(a.get("facial_hair", "")) != "":
		return 0.0
	if String(a.get("outfit", "")) == "dress":
		return 1.0
	match String(a.get("hair", "short")):
		"long", "bun", "wrap":
			return 0.93
		"curly":
			return 0.5
		"bald":
			return 0.02
	return 0.18


## Gênero gramatical para as falas ("f" ou "m"): o do rosto da pessoa; sem rosto definido, o que a
## aparência sugere, com o que é ambíguo decidido pela semente.
static func gender_of(a: Dictionary, person_seed: int) -> String:
	if a.has("face_id") or a.get("hero", false):
		return "f" if float(HeadBuilder.face_of(a).fem) > 0.5 else "m"
	return "f" if float(absi(hash([person_seed, "genero"])) % 1000) / 1000.0 < _fem_chance(a) else "m"


## Chave estável para cache de malhas (personagens iguais compartilham a malha).
static func key(a: Dictionary) -> String:
	var k := "%s|%s|%s|%s|%s|%s|%s|%.2f|%s|%s" % [a.skin, a.hair, a.hair_color, a.outfit, a.top, a.bottom, a.shoes,
		float(a.build), a.get("facial_hair", ""), ",".join(PackedStringArray(a.get("extras", [])))]
	for part: String in ["vest_color", "helmet_color", "apron_color"]:
		k += "|" + String(a.get(part, ""))
	if a.get("hero", false):
		return k + "|hero|" + JSON.stringify(a.get("face", {}), "", true)
	return k + "|%d" % int(a.get("face_id", 0))
