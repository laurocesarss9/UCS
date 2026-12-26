# Receitas

Cada uma diz os lugares certos, na ordem. Antes: `ucs buscar <palavras>`.

## Algo com que se interage

```gdscript
var it := Interactable.create("quadro_chaves", "Pegar as chaves", 0.9)
it.available_provider = func() -> bool: return player.ride == null
it.interacted.connect(_on_keys)
board.add_child(it)
```

- `prompt_provider` dá texto que muda; `interact_priority` desempata; `max_angle_deg` é o cone à frente de Ventura.
- `interact_id` vai em `EventBus.interacted`: missão com objetivo `interact` ouve por ele. Se não é para missão,
  `broadcast = false`.
- Corpo do próprio objeto na frente do ponto? `ignore_body`.

## Comando novo

1. `InputConfig.register_actions`: `_keys`, `_mouse`, `_buttons` ou `_axis`. **Teclado e controle, os dois.**
2. `InputConfig.GLYPHS`: `[teclado, controle, toque]`. Texto de tela usa `InputConfig.glyph("acao")`, nunca a letra.
3. `TouchControls._ready`: `_add_button`, com o modo certo (a pé ou `"volante"`) e `set_shown` se só aparece às vezes.
4. A tabela de controles do `README.md`.
5. `ucs teste ui`: confere que nenhum botão cai em cima de outro nos seis tamanhos de tela.

O controle já usa quase todos os botões. Prefira o verbo que muda conforme a situação (`order` é um só: pedir para
parar, mandar largar) a um botão novo.

## Tela de menu

Classe em `src/ui/menus/` que herda de `MenuScreen`: `build()` monta uma vez, `refresh()` atualiza ao abrir, `header()`
e `content_column()` dão a forma. `set_first_focus` é obrigatório: sem foco, quem joga de controle fica preso. Cores,
letras e botões vêm de `UITheme`. A tela pede as coisas por `ui.request("acao", dado)`; nunca chama o mundo.

## Painel da HUD

`UITheme.anchor(painel, preset, margem)` e registro em `UIRoot.place_hud()`, que desvia do recorte da tela do celular e
dos botões de toque. O painel lê; não guarda regra. Aviso passageiro é `EventBus.notify(texto, tipo)`, com tipo `info`,
`positive`, `negative`, `objective`, `xp`, `rank` ou `item`.

## Veículo novo

1. Um item em `data/vehicles/modelos.json`. `mechanics` (massa, torque, marchas, tração, aderência, arrasto, giro) é
   regra; `form`, `trim` e `cabin` são a carroceria, de `environment-artist`.
2. Dirigir: `Vehicle.drivable`, vindo de `drive` na entidade do mapa. Motivo para não deixar agora: `Vehicle.locked`,
   com a frase que o jogador lê.
3. No trânsito: peso em `mistura`, em `data/world/transito.json`.
4. `ucs medir vehicle` e comparar com os parecidos; `ucs foto vehicle <id>`.

Moto (`"type": "moto"`) não tem porta, assento de trás nem compartimento: partes de `src/police/` que supõem isso estão
em [Dívida conhecida](../../../../Documentation/TECHNICAL_DESIGN.md#10-dívida-conhecida).

## Tipo novo de chamado

1. Classe em `src/police/calls/` que herda de `CallScene`: `compose()` cria fichas e palavras antes do rádio;
   `is_there()` diz quando começa; `enter()` põe as pessoas; `tick(delta)` conduz; `finish("desfecho")` encerra e
   devolve cada um à rua.
2. Textos em `data/police/chamados.json`, em `tipos/<id>`: `titulo`, `papeis`, `peso`, `horas`, `central`, `objetivo`,
   `dialogos` e desfechos com reputação, XP e registro.
3. Uma linha no `match` de `CallDirector` que cria a classe pelo id.
4. Um caso em `tests/calls_test.gd` (a pé) ou `tests/road_calls_test.gd` (de viatura), e o nome dele em
   `tests/run_all.sh`.
5. Foto: `ucs foto call <id>`.

Recusar um chamado não pune. Desistir depois de aceitar tira 1 da corporação. Pelo menos dois desfechos bons e um
caminho em que ninguém é preso.

## Gente emprestada

`crowd.borrow(aparencia, bairro)` cria alguém para a cena; `crowd.dismiss(npc)` devolve. Quem está ocupado tem
`busy_by`: não mexa em quem é de outro sistema. No `abort()`, devolva todo mundo.

## Consequência

```gdscript
GameState.add_reputation("comunidade", -3)
GameState.add_xp(20)
GameState.service_count("paradas")
GameState.service_note("Orientou um motorista", "Porto Novo", hora, "positivo")   # ou "negativo", "neutro" (o padrão)
```

Reputação vai de −100 a 100, em `comunidade`, `corporacao` e `imprensa`. O valor vem do JSON do sistema, não do código.

## Ação interrompida

O jogador pode cair, ser teletransportado por uma missão, entrar no carro, abrir o menu ou sair do jogo no meio de tudo.
Toda mecânica com duração tem um jeito de se desfazer que devolve controle, câmera, gente e som. O que mora no
`PoliceDirector` entra no `reset()` dele, que já ouve `EventBus.player_teleported`; o que mora em outro lugar se liga ao
mesmo sinal e à queda de Ventura (`player.died`). Teste isso: é onde mais apareceu defeito.
