# Uma missão inteira, pequena e testada

"O envelope": cinco objetivos, uma escolha, um caminho que só existe para quem escolheu procurar, e uma conversa que
lembra o Capítulo 1. Passa no `validate_data` sem erro nem aviso e o robô a joga do começo ao fim sem ajuda. Não faz
parte do jogo: copie a forma, não a história.

Para experimentar: ponha os três arquivos nas pastas com um nome começado por `zz_`, rode `ucs teste dados` e
`ucs robo --missao=m90_envelope`, e tire-os depois.

## `data/missions/`

```json
{
	"id": "m90_envelope", "title": "Atividade — O envelope", "chapter": 1,
	"after": "m02_dois_pesos",
	"assume": {"cap1_parte2": true},
	"description": "Alguém esqueceu dinheiro na barraca da Marlene e foi embora com pressa.",
	"start": {"hour": 9.5, "weather": "limpo"},
	"offer": {
		"target": "feira_elevado", "radius": 12.0, "label": "Marlene", "text": "A Marlene está te chamando na feira.",
		"if": [{"flag": "cap1_parte2"}, {"not_flag": "envelope_resolvido"}]
	},
	"setups": {
		"feira": {
			"enter": [
				{"action": "npc", "id": "npc_marlene", "visible": true, "place": [729.6, -513.45], "yaw": 0, "pose": "idle", "mood": ""},
				{"action": "teleport_player", "pos": [729.6, -510.4], "face": [729.6, -513.45], "ao_continuar": true}
			],
			"leave": []
		}
	},
	"objectives": [
		{"id": "abertura", "type": "cinematic", "cinematic": "cin_m90_abertura", "setup": "feira", "checkpoint": false},
		{
			"id": "marlene", "type": "talk", "target": "npc_marlene", "dialogue": "dlg_m90_marlene", "setup": "feira",
			"text": "Fale com a Marlene, na feira"
		},
		{
			"id": "terminal", "type": "goto", "target": "terminal_porto", "radius": 12.0, "setup": "feira",
			"requires": {"flag": "envelope", "equals": "procurou"},
			"text": "Procure no Terminal do Porto quem perdeu o envelope",
			"on_complete": [{"action": "notify", "text": "O ônibus já saiu. O motorista guardou um nome.", "kind": "info"}]
		},
		{
			"id": "volta", "type": "talk", "target": "npc_marlene", "dialogue": "dlg_m90_volta", "setup": "feira",
			"requires": {"flag": "envelope", "equals": "procurou"},
			"text": "Conte à Marlene o que descobriu"
		},
		{
			"id": "fim", "type": "wait", "seconds": 1.0, "setup": "feira", "announce": false, "checkpoint": false,
			"on_complete": [
				{"action": "xp", "amount": 20},
				{"action": "set_flag", "flag": "envelope_resolvido"},
				{"action": "save"}
			]
		}
	],
	"summary_flags": [
		{"flag": "envelope", "labels": {
			"procurou": "Você foi atrás de quem perdeu o dinheiro.",
			"deixou": "Você deixou o envelope com a Marlene."
		}}
	]
}
```

O que reparar:

- **`offer` tem condição de começo e de fim**: aparece depois do Capítulo 1 e some quando a missão se resolve.
- **`setup` em todo objetivo.** Quem abre um jogo salvo em `volta` encontra a Marlene no lugar e Ventura na frente dela.
  O `teleport_player` tem `ao_continuar`: jogando direto, ninguém é puxado de volta.
- **`requires` pula o trecho** de quem deixou o envelope com ela. As duas escolhas chegam ao mesmo `fim`.
- **A abertura tem `checkpoint: false`**: ninguém quer cair num salvamento dentro de uma cinemática.
- **`assume`** deixa começar a missão direto, sem jogar o capítulo antes.
- **`summary_flags`** conta a escolha no resumo.

## `data/dialogues/`

```json
{
	"dialogues": {
		"dlg_m90_marlene": {
			"start": "a1",
			"lines": {
				"a1": {
					"speaker": "marlene", "moods": {"marlene": "preocupado", "ventura": "neutro"}, "vo": "m90_mar_001",
					"text": "Moço, esqueceram isso aqui na mesa. É dinheiro. É muito dinheiro pra quem come pastel de pé.", "next": "a2"
				},
				"a2": {
					"speaker": "ventura", "moods": {"ventura": "pensando"}, "vo": "m90_ven_001",
					"text": "A senhora viu quem foi?", "next": "a3"
				},
				"a3": {
					"speaker": "marlene", "moods": {"marlene": "pensando"}, "vo": "m90_mar_002",
					"text": "Um senhor de boné, com uma pasta de exame debaixo do braço. Saiu correndo pro terminal.",
					"choices": [
						{"text": "Eu vou atrás dele.", "set": {"envelope": "procurou"}, "rep": {"comunidade": 2}, "next": "b1"},
						{"text": "Guarda com a senhora. Quem perde, volta.", "set": {"envelope": "deixou"}, "next": "c1"}
					]
				},
				"b1": {
					"speaker": "marlene", "moods": {"marlene": "alivio"}, "vo": "m90_mar_003",
					"text": "Então corre, que o ônibus não espera ninguém."
				},
				"c1": {
					"speaker": "marlene", "moods": {"marlene": "firme"}, "vo": "m90_mar_004",
					"text": "Fica no pote do troco, com um papel em cima. Aqui ninguém mexe."
				}
			}
		},
		"dlg_m90_volta": {
			"start": "d0",
			"lines": {
				"d0": {"branch": [
					{"if": {"flag": "prometeu_marlene"}, "next": "d1"},
					{"next": "d2"}
				]},
				"d1": {
					"speaker": "marlene", "moods": {"marlene": "sorriso", "ventura": "neutro"}, "vo": "m90_mar_005",
					"text": "Voltou. O senhor é de voltar, já vi.", "next": "d3"
				},
				"d2": {
					"speaker": "marlene", "moods": {"marlene": "surpresa", "ventura": "neutro"}, "vo": "m90_mar_006",
					"text": "Voltou! E eu achando que farda só ia.", "next": "d3"
				},
				"d3": {
					"speaker": "ventura", "moods": {"ventura": "alivio"}, "vo": "m90_ven_002",
					"text": "O motorista conhece. Seu Anselmo, da Boa Maré. Volta amanhã, pro resultado do exame."
				}
			}
		}
	}
}
```

- A escolha grava **uma marca com dois valores** (`envelope`), não duas marcas.
- `d0` é um desvio que lê `prometeu_marlene`, do Capítulo 1. O último caminho não tem `if`.
- Quem escuta também tem rosto: `moods` traz os dois na primeira fala.

## `data/cinematics/`

```json
{
	"cinematics": {
		"cin_m90_abertura": {
			"letterbox": true, "skippable": true,
			"on_start": [{"action": "player_control", "enabled": false}],
			"shots": [
				{
					"duration": 4.5, "fade_in": 0.8, "from": [724.0, 2.6, -505.0], "to": [726.0, 2.0, -507.5],
					"look": [729.6, 1.4, -513.4], "look_to": [729.6, 1.5, -513.4],
					"title": {"title": "O ENVELOPE", "subtitle": "Feira do Elevado", "duration": 3.5}
				},
				{
					"duration": 4.0, "from": {"entity": "npc_marlene", "offset": [0.7, 1.6, -1.5]}, "to": {"entity": "npc_marlene", "offset": [0.4, 1.6, -1.2]},
					"look": {"entity": "npc_marlene", "head": true, "offset": [0, -0.05, 0]},
					"actions": [{"action": "teleport_player", "pos": [729.6, -510.4], "face": [729.6, -513.45]}],
					"subtitle": {"speaker": "marlene", "text": "Moço! Ô, moço da farda! Chega aqui um instante."}
				}
			],
			"on_end": [{"action": "player_control", "enabled": true}]
		}
	}
}
```

- Dois planos, oito segundos e meio. O primeiro diz onde; o segundo, quem.
- Ventura é posto no lugar **durante** o corte, e o `setup` repete isso para quem pulou.
- `on_start` tira o controle e `on_end` devolve.
