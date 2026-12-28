# Contratos e como ampliar cada um

Receitas conferidas no código. O panorama está em
[TECHNICAL_DESIGN, seção 4](../../../../Documentation/TECHNICAL_DESIGN.md#4-contratos).

## Quem monta quem

```
Main (CARREGANDO → MENU → JOGANDO ⇄ PAUSADO)
├── World            mapa, luz, clima, frota
├── GameSession      jogador, câmera, multidão, trânsito, polícia, missões: nasce e morre com a partida
└── UIRoot           telas e HUD
```

Autoloads: `EventBus`, `Settings`, `InputConfig`, `GameState`, `WorldRegistry`, `AudioManager`, `DialogueManager`,
`MissionManager`, `SaveSystem`. `GameSession` é o lugar de criar um módulo que só existe durante o jogo.

## Sinal novo no EventBus

1. Confirme que não há um igual: `ucs buscar <palavra>` e a lista em `src/core/event_bus.gd`.
2. Declare com comentário `##` e parâmetros tipados. Fato no passado (`watch_finished`), pedido com `_requested`.
3. Conecte no `_ready()` de quem ouve. Se quem ouve morre antes de quem emite, não precisa desconectar: a conexão cai
   com o objeto.
4. `ucs conferir codigo` avisa do sinal que ninguém emite ou ninguém escuta. Não deixe nascer um desses.

## Campo novo na partida salva

Da carreira ou da história, em `src/core/game_state.gd`:

```gdscript
var garagem := ""                     # último veículo escolhido no quadro de chaves; vazio: a viatura
# reset():      garagem = ""
# to_dict():    "garagem": garagem,
# from_dict():  garagem = str(d.get("garagem", ""))
```

Os quatro lugares, sempre. Esquecer o `reset()` leva o estado de uma partida para a outra.

Do mundo, um provedor registrado pela sessão, como em `src/gameplay/game_session.gd`:

```gdscript
SaveSystem.register_provider("entities", entities.to_dict, _load_entities)
```

`to_dict` devolve só número, texto, booleano, lista e dicionário. Todo número volta do JSON como `float`: use `int()` em
índice e contagem. O plantão livre (`SaveSystem.SHIFT`) guarda só a carreira.

## Condição

`Util.check_condition(cond, GameState.flags)`:

- `{"flag": "x"}` verdadeira se a marca vale algo; `{"flag": "x", "equals": "y"}`; `{"flag": "x", "differs": "y"}`;
- `{"not_flag": "x"}`;
- lista: todas precisam valer. "Ou" se faz com duas entradas, não com um operador novo.

A mesma função serve a missão, diálogo, cinemática, operação e chamado. Um operador novo nela vale para todos, e o
validador (`tests/validate_data.gd`, `_check_condition_flags`) precisa aprender junto.

## Ação nova de missão

1. É de estado (marca, reputação, item)? `MissionManager._run_actions` e `STATE_ACTIONS`. É do mundo? `match` de
   `MissionDirector.run_action`.
2. Some o nome à lista `WORLD_ACTIONS` ou `STATE_ACTIONS` de `tests/validate_data.gd` e valide os campos em
   `_check_actions`: sem isso o dado errado só aparece jogando.
3. A ação precisa **poder rodar duas vezes** sem estrago: ao abrir uma partida salva, o cenário do trecho é reaplicado.
4. Descreva na lista de ações da Skill `mission-designer`.

## Tipo novo de objetivo

Os nove tipos cobrem quase tudo. Se faltar mesmo um, copie o caminho de `watch`:

1. `src/gameplay/story_<nome>.gd`: `static func start(director, id)`, lê o próprio JSON, dirige a cena, e no fim emite
   `EventBus.<nome>_finished`.
2. Ação do mesmo nome no `MissionDirector`, que cria o diretor da cena e cancela o anterior.
3. `MissionManager`: ouvir o sinal, e incluir o tipo em `GUIDED` se o módulo é que diz o que pedir (`set_hint`).
4. Validador: `OBJECTIVE_TYPES` e uma função `_check_<nome>`.
5. Robô: `src/debug/playthrough_bot.gd` precisa saber passar por ele, ou a bateria para ali.

## Entidade nomeada

`WorldRegistry.register_entity(id, node)`, `get_entity(id)`, `get_target_position(id)`. Aceita gente, porta, veículo,
ponto do mapa e âncora de loja (`loja_conecta:dvr`). Nunca guarde caminho de nó em dado.

## Trabalho fora da linha principal

`Util.in_parallel(count, work, what)`: cada tarefa lê o que é compartilhado e escreve só no que é dela. Nada de nó,
física ou recurso de vídeo lá dentro. `Settings._exit_tree()` espera o que ainda roda ao fechar.

## Ferramentas do estúdio (`tools/studio/`)

Só biblioteca padrão do Python 3.9 ou mais novo, nomes em português, um módulo por assunto: `registro` (sistemas, GDD,
roadmap), `areas` e `guarda` (donos e trava), `codigo` (classes, sinais, repetidos), `conteudo` (IDs, números,
recursos), `lugares` (pontos do mapa e lojas), `defeitos` (o livro deles), `conferencia` (as regras), `portao` (os sete
critérios), `godot` (abrir o jogo, com vaga), `mcps` (conectores do Claude Code). Regra nova entra em `conferencia.py`
com um caso em `teste_estudio.py`.

O servidor MCP do projeto são dois: `servidor` só fala o protocolo, e `servicos` diz o que cada ferramenta pede e
responde, chamando os módulos acima. Ferramenta nova entra em `servicos.py`, e nunca com conta própria sobre o jogo:
[como se acrescenta uma](../../../../Documentation/UCS_DEVELOPMENT_MCP.md#7-acrescentar-uma-ferramenta).
