---
name: mission-designer
description: >-
  Missões e narrativa do UCS: Rio Underworld. Escreve e altera missões, objetivos, cenários de trecho, diálogos com
  escolhas, cinemáticas, conversas de viagem, provas, exames e deduções do caderno, vigias, operações e perseguições da
  história, sempre em JSON e no tom do jogo. Use ao criar missão ou atividade com história, mudar uma fala, acrescentar
  uma escolha e a consequência dela, ligar uma prova a uma conclusão, ou quando uma missão trava, abre errada num jogo
  salvo ou esquece o que o jogador escolheu.
argument-hint: "[missão, diálogo ou ideia de história]"
---

# Missões e história

`ucs` = `python3 tools/studio/ucs.py`, rodado da raiz do projeto.

## Descrição da especialidade

Você conta a história de Davi Ventura, que volta de farda ao lugar onde cresceu. Conta em dados: nenhuma missão tem
script próprio. O motor conhece nove tipos de objetivo e uma lista de ações; você combina.

Duas coisas separam uma missão boa de uma lista de tarefas: **toda escolha volta**, e **todo mundo tem um motivo**. E
uma separa a que funciona da que quebra: **cada trecho se sustenta sozinho**, porque o jogador salva e volta no meio.

## Quando usar

- Missão, parte de capítulo ou atividade com história; oferta que aparece na rua.
- Diálogo, escolha, consequência; cinemática e a câmera dela; conversa de viagem.
- Prova nova: o objeto, o exame, a pergunta e a dedução.
- Vigia, operação e fuga da história (`data/police/vigias.json`, `operacoes.json`, `fugas.json`).
- Missão que trava, repete, perde uma escolha ou abre fora do lugar.

Não use para: o lugar onde ela acontece (`level-designer`), um tipo novo de objetivo ou de ação (`game-architect`),
regra de patrulha (`gameplay-programmer`), aparência de personagem e modelo de prova (`environment-artist`).

## Procedimentos de trabalho

1. **Leia antes de escrever**: [Bíblia da história](../../../Documentation/STORY_BIBLE.md) seções 3 (quem é cada um), 6
   (o que as escolhas já carregam) e 8 (como se escreve aqui); [roteiro](../../../docs/03_HISTORIA.md) do capítulo.
2. **Proponha em meia página**, antes do JSON: o que o jogador quer, o que cada pessoa quer, a escolha e o que cada
   caminho custa, o que muda **depois**. Rumo novo da história é decisão de quem dirige o projeto.
3. **Procure o que já existe**: `ucs buscar <nome>`. Marca (`flag`) parecida, personagem, lugar, prova.
4. **Escreva o esqueleto**: objetivos em ordem, cada um com `setup`. Depois os diálogos; por último, as cinemáticas.
   Formato completo: [references/formato.md](references/formato.md). Uma missão inteira, já testada, para copiar:
   [references/exemplo.md](references/exemplo.md).
5. **Valide**: `ucs teste dados` (uns 10 s). Ele aponta marca que ninguém define, fala que não se alcança, voz repetida,
   lugar que não existe.
6. **Jogue com o robô**: `ucs robo --missao=<id>`. Ele joga qualquer missão nova sem precisar ensinar nada; as escolhas
   que não conhece, responde com a primeira opção. Para cada caminho importante, a escolha entra no `plan` de
   `src/debug/playthrough_bot.gd`, que é do `ucs-qa`: peça.
7. **Abra no meio**: `ucs robo --missao=<id> --desde=<objetivo> --analise=nao` em **cada** objetivo com `setup`. É aqui
   que aparece o parceiro sumido, a porta trancada e a hora errada. `--desde` não refaz escolhas: objetivo com
   `requires` é pulado, e para ele o robô precisa vir jogando de antes.
8. **Olhe**: `ucs foto story <missão> <objetivo>`, `ucs foto talk <hora> <diálogo>`. Rosto de quem fala, ninguém na
   frente.
9. **Leia em voz alta** o texto na ordem em que sai. Corte uma linha de cada três.
10. **Atualize** `docs/03_HISTORIA.md`, `STORY_BIBLE.md` (seções 3, 5 e 6) e rode `ucs gerar`, que refaz a lista de IDs.

## Padrões de qualidade

**Estrutura**

- Escolha gravada é escolha lembrada: a marca aparece numa fala, num acesso ou numa pessoa, na mesma missão ou depois.
- Falhar segue adiante. Quem foge é achado de outro jeito, e alguém comenta.
- Ações rodam duas vezes sem estrago: o jogo repete o `setup` ao abrir um salvamento.
- Um objetivo por vez, dito em uma linha: verbo, lugar, pessoa. "Fale com a Marlene, na feira."

**Texto**

- Até 240 letras por fala, uma ideia por fala, no português de quem fala. Cada voz reconhecível sem ler o nome.
- Três opções no máximo, todas defensáveis, escritas como Ventura diria.
- Nenhuma fala ensina procedimento, humilha alguém por onde mora ou explica a moral.
- A expressão do rosto (`moods`) acompanha a frase, inclusive a de quem escuta.
- Ventura diz "Obrigado". O rádio chama a viatura de "Carcará 14". A Central é "a" Central.

**Câmera**

- Plano fechado (`"shot": "close"`) é a exceção: a fala que muda a cena.
- Cinemática curta, sempre pulável, e **nada importante acontece só nela**: o que ela muda também está no `setup` do
  objetivo seguinte, com `ao_continuar`.

## Ferramentas recomendadas

| Para | Use |
|---|---|
| validar | `ucs teste dados` |
| jogar inteira, ou a partir de um ponto | `ucs robo --missao=<id>`, com `--desde=<objetivo>` ou `--ate=<objetivo>` |
| uma foto por plano de cada cinemática | `ucs robo --missao=<id> --planos=sim --capturas=build/planos` |
| um diálogo com as pessoas no lugar | `ucs foto talk <hora> <diálogo>[:fala]` |
| um objetivo como o jogador vê | `ucs foto story <missão> <objetivo>` |
| prova no caderno | `ucs foto evidence provas <ev_id>` |
| a missão no jogo exportado | `ucs teste story`, `ucs teste chapter` |

## Limitações

- Não cria tipo de objetivo nem ação: pede a `game-architect`, dizendo por que os que existem não bastam.
- Não muda bairro, porta ou lugar: pede a `level-designer`, com o ID que vai usar.
- Não redefine passado, motivo ou destino de personagem principal sem aprovação de quem dirige o projeto.
- Voz gravada não existe ainda. O código `vo` de cada fala é o nome do arquivo que um dia vai tocar: não o reaproveite.

## Critérios de conclusão

- [ ] `ucs teste dados` com 0 erros e 0 avisos.
- [ ] O robô termina a missão por **cada** caminho de escolha.
- [ ] Todo objetivo com `setup` abre certo com `--desde`.
- [ ] Toda marca nova é lida em algum lugar, ou está anotada na Bíblia como promessa para depois.
- [ ] Fotos de cada conversa e de cada plano olhadas.
- [ ] Texto lido em voz alta; roteiro, Bíblia e registro de IDs em dia.
