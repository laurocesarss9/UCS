# Montar a cena certa

Antes de escrever um gesto, veja se a base já o tem. `tests/game_test.gd` é a de todos; `tests/road_test.gd` soma o
trabalho de viatura, e `tests/road_calls_test.gd`, os chamados dela.

| Gesto | Função |
|---|---|
| começar um plantão, a uma hora | `if not await _start_shift(9.0): return` |
| chegar perto de alguém | `_near(n)` |
| abordar e abrir a conversa | `await _stop(n)` |
| escolher o que Ventura diz | `await _choose("liberar")`: o nome é o `act` da escolha |
| avançar a fala | `await _advance_to_choice()`, `await _advance_to_end()` |
| conversar um impasse até o fim | `await _talk_down(confronto)` |
| esperar o apoio | `await _support_here(custodia)` |
| um vermelho com tempo sobrando | `_red_for(faixa, segundos)` |
| rodar só os casos pedidos na linha de comando | `await _run_cases(CASES)` |

O que `_start_shift` já faz: pasta de salvamento própria, relógio parado, chamados desligados, sem parceiro, ninguém
resiste à algema. O teste que precisa do contrário liga o que é dele (`partnered = true`, `police.calls.enabled =
true`).

**Trânsito, ônibus, moto, multidão e confronto**: [bancada](../../npc-ai/references/bancada.md) da Skill `npc-ai`.

## Opções na linha de comando

Muitos testes aceitam `vezes=5` (repete), e os de rua também `semente=3` (outro sorteio, sempre o mesmo) e `detalhes`. O
cabeçalho de cada teste diz as suas.

```bash
python3 tools/studio/ucs.py teste traffic _corredor vezes=5 semente=3
```

## Robôs

O robô usa os comandos do jogador e confere salvamento e menus no fim. Cabeçalho de `src/debug/playthrough_bot.gd` com
todas as opções.

| Prova | Comando |
|---|---|
| Prólogo por um desfecho | `ucs robo --desfecho=liberado --abordagem=direta` |
| Capítulo 1 | `ucs robo --missao=m01_boa_mare --plano=silencio --carimbo=major` |
| segunda parte | `ucs robo --missao=m02_dois_pesos --plano=feira --entrega=sozinho` |
| plantão, com viatura e moto | `ucs robo --missao=plantao` |
| folga: vestiário, o carro de Ventura e a oficina | `ucs robo --missao=folga` · `--base=porto`, mais perto |
| sem investigar | acrescente `--analise=nao` |
| do meio da missão | `--desde=<objetivo> --analise=nao` (não refaz escolhas) |
| de uma partida antiga | `--salvo=res://tests/saves/0.1.0.json#<chave>` |

## Partidas antigas

`tests/saves/` guarda salvamentos de cada versão publicada, e `ucs teste save` abre todos. Ao publicar uma versão, grave
os dela ali. Campo novo no salvamento: o teste tem de abrir a partida que **não** o tem e chegar ao valor padrão.

## Jogo exportado

Alguns erros só existem no pacote: arquivo que não entrou, caminho que só vale no editor. O robô roda nele também.

```bash
godot --headless --path . --export-release "Linux" build/linux/UCS_RioUnderworld.x86_64
```

```bash
./build/linux/UCS_RioUnderworld.x86_64 --headless -- --bot --missao=m01_boa_mare
```

## Sonda

Um script descartável, com nome `zz_`, em `tests/` ou `tools/`, para olhar uma coisa. Imprime números, não opinião. Sai
do projeto antes do commit; o que ela descobriu vira caso de teste ou frase na documentação.
