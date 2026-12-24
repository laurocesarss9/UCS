class_name Descriptor
extends RefCounted
## O que se vê de uma pessoa de longe, em palavras: roupa, cores e acessórios. A Central descreve
## quem procura com estas palavras ("camisa vermelha, bermuda azul, boné") e o jogador compara com
## quem está na rua. Decisão do projeto: descrição é de roupa e de direção, nunca de cor da pele.

## hex → [feminino, masculino]
const NAMES := {
	"#E9E3D2": ["creme", "creme"], "#2B2F36": ["preta", "preto"], "#C2577A": ["rosa", "rosa"],
	"#2E6FB5": ["azul", "azul"], "#3FA7A0": ["verde-água", "verde-água"], "#E0A21B": ["amarela", "amarelo"],
	"#B3261E": ["vermelha", "vermelho"], "#F2F0EA": ["branca", "branco"], "#5B7F3A": ["verde-clara", "verde-claro"],
	"#7A4EA3": ["roxa", "roxo"], "#F07A1A": ["laranja", "laranja"], "#1F6E43": ["verde-escura", "verde-escuro"],
	"#D9D4C5": ["bege", "bege"], "#8BB8D9": ["azul-clara", "azul-claro"],
	"#2E3A55": ["azul-marinho", "azul-marinho"], "#3B5D8C": ["jeans", "jeans"], "#454B53": ["cinza-escura", "cinza-escuro"],
	"#5C5446": ["marrom", "marrom"], "#1E1F22": ["preta", "preto"], "#8A7A62": ["cáqui", "cáqui"],
	"#2F4F8A": ["azul", "azul"], "#6B6F75": ["cinza", "cinza"],
}


static func color_name(hex: String, masculine: bool = false) -> String:
	var k := 1 if masculine else 0
	if NAMES.has(hex.to_upper()):
		return NAMES[hex.to_upper()][k]
	var c := Util.color(hex)
	var best := "cinza"
	var best_d := INF
	for h: String in NAMES:
		var q := Color.html(h)
		var d := Vector3(q.r - c.r, q.g - c.g, q.b - c.b).length_squared()
		if d < best_d:
			best_d = d
			best = NAMES[h][k]
	return best


## Peças de roupa à vista, da mais para a menos marcante: ["camisa vermelha", "calça jeans"].
static func clothes(a: Dictionary) -> Array[String]:
	var top := String(a.get("top", "#E9E3D2"))
	var bottom := String(a.get("bottom", "#2E3A55"))
	match String(a.get("outfit", "casual")):
		"hoodie":
			return ["moletom " + color_name(top, true), "calça " + color_name(bottom)]
		"beach":
			return ["camisa " + color_name(top), "bermuda " + color_name(bottom)]
		"social":
			return ["camisa social " + color_name(top), "calça " + color_name(bottom)]
		"dress":
			return ["blusa " + color_name(top), "saia " + color_name(bottom)]
		"tactical":
			return ["farda do Grupamento Carcará"]
	return ["camisa " + color_name(top), "calça " + color_name(bottom)]


static func accessories(a: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var ex: Array = a.get("extras", [])
	if "hood" in ex:
		out.append("capuz na cabeça")
	if "helmet" in ex:
		out.append("capacete")
	if "hi_vis" in ex:
		out.append("colete refletivo")
	if "apron" in ex:
		out.append("avental")
	if "cap" in ex:
		out.append("boné")
	if "cap_flat" in ex:
		out.append("boina")
	if "glasses" in ex:
		out.append("óculos")
	if "bag" in ex:
		out.append("bolsa a tiracolo")
	if "backpack" in ex:
		out.append("mochila")
	if String(a.get("hair", "")) == "wrap":
		out.append("lenço na cabeça")
	match String(a.get("facial_hair", "")):
		"beard":
			out.append("barba")
		"mustache":
			out.append("bigode")
	return out


## Frase da Central: "homem, camisa vermelha, calça jeans e boné".
static func radio_text(a: Dictionary, gender: String) -> String:
	var items: Array = []
	items.append_array(clothes(a))
	items.append_array(accessories(a))
	return "%s, %s" % ["mulher" if gender == "f" else "homem", PersonFile.join_list(items)]


## Como uma testemunha descreve: "um homem de camisa vermelha e calça jeans, com boné".
static func person_text(a: Dictionary, gender: String) -> String:
	var t := "%s de %s" % ["uma mulher" if gender == "f" else "um homem", PersonFile.join_list(clothes(a))]
	var extra := accessories(a)
	return t if extra.is_empty() else "%s, com %s" % [t, PersonFile.join_list(extra)]


## Resumo de uma linha para quem está sendo observado.
static func short_text(a: Dictionary) -> String:
	var items: Array = []
	items.append_array(clothes(a))
	items.append_array(accessories(a))
	return PersonFile.join_list(items)


## Quantas peças e acessórios da descrição `wanted` batem com a aparência `a` (0..1).
static func match_score(wanted: Dictionary, a: Dictionary) -> float:
	var w: Array = []
	w.append_array(clothes(wanted))
	w.append_array(accessories(wanted))
	if w.is_empty():
		return 0.0
	var have: Array = []
	have.append_array(clothes(a))
	have.append_array(accessories(a))
	var hit := 0
	for x: String in w:
		if have.has(x):
			hit += 1
	return float(hit) / w.size()
