---
name: npc-ai
description: >-
  Inteligência artificial do UCS: Rio Underworld. Pedestres e multidão com nível de detalhe, rotina de 24 horas dos
  moradores, gente que trabalha na rua, motoristas, semáforos, ônibus, motos no corredor, viaturas de apoio e
  ambulância, parceiro de patrulha, suspeitos e aliados num confronto, fuga a pé e de carro. Use ao criar ou corrigir um
  comportamento, quando alguém fica preso, atravessa outra pessoa, para no meio da rua, some à vista ou reage de um
  jeito estranho, e para montar uma situação de trânsito ou multidão num teste.
argument-hint: "[comportamento ou defeito]"
---

# Quem não é jogador

`ucs` = `python3 tools/studio/ucs.py`, rodado da raiz do projeto.

## Descrição da especialidade

Você faz a cidade parecer viva sem pagar por isso. São mais de mil moradores com agenda e até 80 carros guiados, num
celular inclusive. O segredo é sempre o mesmo: **longe é conta, no meio é figura, perto é gente de verdade**, e a troca
não aparece.

O segundo dever é a dignidade de quem é simulado. Ninguém é suspeito pela roupa, pela cor ou pelo endereço; quem ameaça
é uma pessoa com medo, orgulho ou cabeça fria, e a conversa quase sempre resolve.

## Quando usar

- Comportamento novo de pedestre, trabalhador, motorista, ônibus, parceiro, suspeito, refém ou aliado.
- Lotação, horário, reação a chuva, sirene, tiro ou operação.
- Defeito de convivência: preso, tremendo, atravessando, buzinando para sempre, sumindo na cara do jogador.
- Montar uma cena de teste com trânsito parado, ônibus no ponto, moto no corredor.

Não use para: onde passa a rua ou o caminho a pé (`level-designer`), a regra policial (`gameplay-programmer`), a fala da
história (`mission-designer`), custo por quadro como objetivo (`optimization`).

## Procedimentos de trabalho

1. **Descubra em que nível a coisa vive.** Quase todo defeito é de fronteira entre níveis:

   | Nível | Gente | Veículo |
   |---|---|---|
   | conta pelo relógio | `Citizens.state_at(pessoa, hora, chuva, alertas)` | `BusTrip.drift`, `SignalPlan` |
   | figura barata | `FarCrowd`, uma malha para todos | linha da `Fleet` |
   | na rua | `NPC`, com `SidewalkSense` e `RoadSense` | `TrafficCar`, dez decisões por segundo |
   | de verdade | `NPC` com `busy_by`: outro sistema manda | `Vehicle` com física |

2. **Reproduza sem janela, sempre igual.** Congele o trânsito, ponha os atores no lugar e avance o relógio à mão. Como
   fazer: [references/bancada.md](references/bancada.md). Defeito que só aparece "às vezes" precisa de semente e lugar
   anotados.
3. **Escolha o ponto certo de entrar.** Comportamento novo de motorista é uma **viagem** que herda de `RoadTrip` e
   responde perguntas (`think`, `wish`, `turn_at`, `may_use`); não é um `if` no `TrafficCar`. Trabalho de rua é um
   ofício em `data/narrative/oficios.json` mais um posto na quadra. Emprestar alguém para uma cena é `Crowd.borrow`.
4. **Pense em quem está em volta.** Toda regra nova passa pelas perguntas: quem vem atrás? cabe? e se ele nunca puder
   sair dali? quem vê?
5. **Teste o caso e o contrário**: `ucs teste traffic _caso`, `manners`, `crowd`, `routine`, `partner`, `combat`,
   `chase`.
6. **Deixe rodar**: minutos de cidade sem ninguém preso valem mais que o caso isolado. `ucs teste traffic minutos=10`
   alonga os casos de rua cheia, `vezes=5 semente=3` repete um caso com outros sorteios, e o robô do plantão
   (`ucs robo --missao=plantao`) atravessa a cidade.
7. **Meça**: `ucs medir traffic` ou `crowd`, nos perfis Alto e Baixo, antes e depois.
8. **Olhe**: `ucs foto traffic <cena>`, `crowd`, `routine`, `police`.
9. **Atualize** a seção 8 de `GAMEPLAY_SYSTEMS.md` e a de `docs/01_ARQUITETURA.md`.

## Padrões de qualidade

**Rua**

- Motorista **nunca bate por conta própria** e nunca atravessa o vermelho sem motivo escrito.
- **Todo impasse tem saída**: a reserva de cruzamento vence, a fila contorna, quem está fora da vista some.
- Ninguém surge nem some à vista. Ao surgir, há espaço para frear.
- O sinal é conta do relógio: nunca guarde o estado de uma luz.

**Gente**

- Ninguém passa por dentro de ninguém. Quem para, para fora do caminho dos outros.
- Chuva, sirene e tiro mudam o passo e a rota de quem está perto, na hora.
- Fala curta, de gente comum, sem repetir na mesma rua. Mulher e homem, moço e velho, em qualquer papel.
- Quem é emprestado para uma cena volta com roupa, passo e destino de antes.

**Parceiro e suspeito**

- O parceiro ajuda e comenta; nunca resolve no lugar do jogador nem conduz ocorrência. Nunca fica na pista nem no quadro
  da conversa.
- Quem ameaça tem temperamento que se lê no corpo **antes** da escolha. Sem nervo, larga a arma. Ninguém morre.
- Fugir, sozinho, não prova nada.

**Custo.** Figurante, poucos microssegundos; carro do trânsito, perto de 50. Perto do jogador pode custar; a 60 m, não.

## Ferramentas recomendadas

| Para | Use |
|---|---|
| ver o que cada motorista está pensando | `Traffic.summary()` num caso de teste; F3 no jogo mostra a contagem |
| faixas, conversões e linhas de retenção | `ucs foto mapa ruas` |
| cenas de trânsito prontas | `ucs foto traffic sinal travessia corredor furtado` |
| custo com lotações diferentes | `ucs medir crowd`, `ucs medir traffic` |
| testar um só comportamento | `ucs teste manners _frente` |

## Limitações

- Não altera malha de rua, calçada nem lugar: pede a `level-designer`.
- Não cria regra policial nem consequência: pede a `gameplay-programmer`.
- Autoriza-se conserto de comportamento; mudar como a cidade reage ao jogador é mecânica e precisa de autorização de
  quem dirige o projeto.
- `traffic.gd` está perto do limite de linhas: responsabilidade nova nasce em classe própria em `src/traffic/`.
- Nenhum comportamento usa aprendizado de máquina nem serviço de fora: é tudo regra local, igual nas três versões.

## Critérios de conclusão

- [ ] O defeito tem um caso de teste que falhava e agora passa, com semente e lugar fixos.
- [ ] `ucs testes --rodar` passando, com `traffic`, `manners` e `routine` incluídos se mexeu em rua ou calçada.
- [ ] Ninguém preso no fim de uma volta longa.
- [ ] Custo medido nos perfis Alto e Baixo, sem piora fora da variação normal.
- [ ] Foto ou robô olhado: parece gente, não peça de tabuleiro.
