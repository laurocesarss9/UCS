extends "res://lab.gd"
## Dialogue Manager: uma conversa escrita em texto corrido, com escolha que depende de confiança e o ID da fala preservado.

const TALK := """~ inicio
Ventura: Boa noite. [ID:m99_ven_001]
- Pedir o documento
	Ventura: Posso ver o documento?
- Deixar ir [if trust /]
	Ventura: Vá com calma.
=> END
"""

var trust := true


func _run() -> void:
	var talk: Node = get_node("/root/DialogueManager")
	var text: Resource = talk.create_resource_from_text(TALK)
	var line: Object = await talk.get_next_dialogue_line(text, "inicio", [self])
	_check(line != null and line.character == "Ventura" and line.text == "Boa noite.", "primeira fala lida: %s" % (line.text if line != null else "nenhuma"))
	_check("m99_ven_001" in [line.get("static_id"), line.get("translation_key")], "o ID da fala chega inteiro: %s" % [line.get("static_id")])
	_check(line.responses.size() == 2 and line.responses[1].is_allowed, "com confiança, as duas escolhas valem")
	var after: Object = await talk.get_next_dialogue_line(text, line.responses[1].next_id, [self])
	_check(after != null and after.text == "Vá com calma.", "a escolha leva à fala certa")
	trust = false
	line = await talk.get_next_dialogue_line(text, "inicio", [self])
	_check(not line.responses[1].is_allowed, "sem confiança, a segunda escolha fica vedada")
