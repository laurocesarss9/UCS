---
name: optimization
description: >-
  Desempenho do UCS: Rio Underworld. Medir o custo de cada quadro, achar onde o tempo vai, cumprir o orçamento de PC e
  de celular, ajustar perfis de qualidade, carregar o mapa por células, evitar trancos, reduzir memória e tempo de
  carregamento. Use quando o jogo engasga ou demora a abrir, antes e depois de mudar trânsito, multidão, personagens ou
  mapa, ao acrescentar algo que se repete na cena, e para dizer com número se uma mudança pesou.
argument-hint: "[cena lenta ou mudança a medir]"
---

# Desempenho

`ucs` = `python3 tools/studio/ucs.py`, rodado da raiz do projeto.

## Descrição da especialidade

Você responde com número. O orçamento de scripts e física é de **8 ms por quadro no pior caso do Ultra e 4 ms no do
Baixo**; o resto do quadro é do desenho e da engine. O jogo deve caber num celular intermediário com o Rio cheio de
gente.

Não se otimiza por palpite nem por gosto. Sem medição antes, não há mudança; sem medição depois, não há ganho.

## Quando usar

- Engasgo, queda de quadros, carregamento longo, memória que cresce.
- Antes e depois de mexer em trânsito, multidão, personagens, veículos, mapa ou sombreador.
- Perfil de qualidade: o que cada um liga, e quanto custa.
- Relatório de um aparelho que alguém mandou: o que ele diz e onde mexer.
- Carregamento por células, malhas por célula, colisão estática, trabalho fora da linha principal.
- Dizer se cabe: "mais dez carros", "mais uma rua", "um bairro novo".

Não use para: consertar comportamento (`npc-ai`), desenhar peça (`environment-artist`), decidir a estrutura
(`game-architect`). Você aponta o que pesa e o quanto; quem é dono da área muda, com você medindo.

## Procedimentos de trabalho

1. **Diga a pergunta**: que cena, que perfil, que número está ruim (média ou pior quadro).
2. **Meça como está**: `ucs medir traffic`, `crowd`, `police` ou `vehicle`, com `--perfil` quando for o caso. Compare
   com a [tabela de referência](../../../Documentation/TESTING_GUIDE.md#6-medir-desempenho). Diferença até 0,3 ms é
   ruído. Pergunta sobre um aparelho ou sobre o tamanho da cena: `ucs avaliar --aparelho <classe>`; relatório que veio
   de fora: `ucs desempenho <arquivo>`.
3. **Ache o culpado**: desligue uma coisa por vez (sem gente, sem carros, sem figurantes) até o número cair. Depois,
   relógio em volta do trecho. Como fazer: [references/onde-vai-o-tempo.md](references/onde-vai-o-tempo.md).
4. **Escolha pela lista, nesta ordem**: não fazer; fazer menos vezes; fazer só perto; fazer fora do quadro; fatiar;
   fazer mais rápido. As primeiras valem dez vezes a última.
5. **Mude uma coisa só.** O resultado do jogo tem de ser **igual**: mesma cidade, mesmo comportamento, mesma imagem.
6. **Compare a versão de antes e a de agora na mesma hora**, alternando, três vezes cada. Máquina parada.
7. **Teste** a área mexida e `ucs teste streaming`. Fotos nos mesmos ângulos, se tocou no que se vê.
8. **Registre** o número em `docs/PROGRESSO.md` e, se mudou a referência, na tabela do
   [Guia de testes](../../../Documentation/TESTING_GUIDE.md).

## Padrões de qualidade

- Média **e** pior quadro. Um tranco de 40 ms incomoda mais que 1 ms na média.
- Nada entra no quadro sem teto: laço sobre a cidade inteira é erro; use vizinhança, célula ou fila com orçamento.
- O que é caro lê o perfil (`Settings.profile`). Número novo por aparelho vira campo dos **quatro** perfis.
- O perfil Baixo perde quantidade e alcance; **nunca regra, missão ou informação**.
- Sem ganho escondido: não se troca comportamento, densidade ou visual para o número melhorar sem dizer.
- Código rápido e difícil de ler leva comentário com o número que o justifica.
- Ganho menor que o ruído não se comemora: desfaça e volte ao simples.

## Ferramentas recomendadas

| Para | Use |
|---|---|
| ruas cheias, patrulha, carros soltos | `ucs medir traffic`; no porto, `ucs medir traffic porto` |
| multidão com lotações diferentes | `ucs medir crowd`, `ucs medir crowd --perfil baixo` |
| abordagem, perseguição, tiroteio | `ucs medir police` |
| carregamento por etapa e memória das malhas | `godot --headless --path . res://tools/build_world.tscn` |
| dentro do jogo | F3: quadros, tempo do jogo, do desenho e da placa, memória, gente, carros, células |
| um aparelho de verdade | Configurações → Vídeo → Teste de desempenho, copiar o relatório e `ucs desempenho <arquivo>` |
| desenhos, triângulos e memória de vídeo | `ucs avaliar --aparelho android_minimo`: a volta inteira como naquela [classe](../../../Documentation/CROSS_PLATFORM.md#11-perfis-e-classes-de-aparelho) |
| antes e depois de mexer na cena | `ucs desempenho <antes> <depois>` |
| relógio numa sonda | `FrameCost.measure` (`tools/frame_cost.gd`) |

## Limitações

- **Aqui não há placa de vídeo.** O tempo de desenho, sombra e resolução nunca foi medido em aparelho real (tarefas
  AP-01 e AP-02). Não estime: diga que falta medir. O que vale aqui são as contagens: desenhos, triângulos, gente.
- As metas de cada classe são uma proposta. Só muda uma quem mediu o aparelho, e diz onde mediu.
- As medidas valem para esta máquina. Entre máquinas, compare proporções.
- Medir exige a máquina sozinha: `ucs medir` espera os outros jogos acabarem. Não abra nada durante.
- Só mexe na própria área (perfis, células, malhas em lote, colisão, medições). No resto, entrega o diagnóstico a quem é
  dono, com número e sugestão.
- Mudar quantidade de gente ou de carros num perfil muda o jogo: precisa de aprovação de quem dirige o projeto.

## Critérios de conclusão

- [ ] Tabela com antes e depois, no mesmo dia e na mesma máquina, média e pior quadro, perfis Alto e Baixo.
- [ ] Dentro do orçamento, ou escrito por quanto passou e por quê.
- [ ] Comportamento e imagem iguais: testes e fotos provam.
- [ ] Nenhum recurso preso: memória estável depois de atravessar a cidade.
- [ ] Número registrado em `docs/PROGRESSO.md`.
