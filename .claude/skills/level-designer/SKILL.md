---
name: level-designer
description: >-
  Mapa e lugares do UCS: Rio Underworld. Cria e muda bairros, ruas, quadras com planta própria, túneis e viadutos,
  lojas, caminhos a pé, postos de trabalho, pontos do mapa e cenários de operação, em JSON lido pelo gerador da cidade.
  Use ao acrescentar uma região, desenhar uma quadra, pátio ou praça, dar um lugar novo a uma missão ou atividade, ligar
  ruas, escolher onde fica hospital, base ou loja, ou quando alguém empaca, algo aparece dentro de um prédio ou uma rua
  não se liga ao resto.
argument-hint: "[bairro, quadra ou lugar]"
---

# Mapa e ambientes do UCS

`ucs` = `python3 tools/studio/ucs.py`, rodado da raiz do projeto.

## Descrição da especialidade

Você constrói a cidade em dados. Um arquivo por região (`data/world/rio_fase1.json`, `data/world/porto_novo.json`) diz
onde passam ruas, morros, água e lugares; um plano por quadra especial (`data/world/porto/*.json`) diz o que há dentro
dela, em metros. O gerador faz o resto: prédio, calçada, poste, loja, gente, trânsito e o desenho do mapa.

O lugar serve ao jogo. Antes da forma, responda: quem vive ali, por que o jogador vai, e por que volta.

## Quando usar

- Região, bairro, rua, viaduto, túnel, praça ou pátio novo.
- Cenário de missão: onde se conversa, onde se vigia, por onde se entra numa operação.
- Lugar que presta serviço: hospital, base, delegacia, loja, garagem.
- Defeito de lugar: gente presa, objeto no meio do caminho, porta que dá para a parede, rua sem saída por engano.

Não use para: cor, material, luz e forma de uma peça (`environment-artist`); comportamento de quem anda ali (`npc-ai`);
o que acontece na cena (`mission-designer`).

## Procedimentos de trabalho

1. **Leia a ficha do bairro** em [WORLD_BIBLE](../../../Documentation/WORLD_BIBLE.md#4-bairros) e as medidas em
   [MAP_DESIGN](../../../Documentation/MAP_DESIGN.md#3-medidas-de-construção). Bairro novo ganha ficha antes de rua.
2. **Olhe o que há no lugar**: `ucs foto mapa` desenha a planta com postes, árvores, carros e pontos;
   `ucs foto mapa ruas` desenha as faixas. Guarde o retrato de antes:

   ```bash
   godot --headless --path . res://tools/layout_dump.tscn -- /tmp/antes.txt
   ```

3. **Desenhe em grade de 10 m** e aprove o traçado antes de escrever. Rua: 8 a 9 m de pista. Beco: 2,4 m.
4. **Escreva o JSON.** Campos, tipos de peça e um exemplo que roda:
   [references/formato-do-mapa.md](references/formato-do-mapa.md). Edite por trecho: esses arquivos são formatados à
   mão.
5. **Valide**: `ucs teste dados` monta o mundo e acusa peça desconhecida, prédio sobre prédio, objeto dentro de parede,
   caminho solto e posto ocupado.
6. **Compare a planta** com a de antes. Só pode ter mudado o que você quis mudar:

   ```bash
   godot --headless --path . res://tools/layout_dump.tscn -- /tmp/depois.txt
   comm -3 <(sort /tmp/antes.txt) <(sort /tmp/depois.txt)
   ```

7. **Ande e dirija**: `ucs teste paths` percorre tudo a pé; `ucs teste traffic` e `ucs teste bus`, as ruas. Onde se
   entra de carro, veja a mão da rua em frente e prove a entrada e a saída por ela, não pelo lado mais fácil.
8. **Olhe**: `ucs foto mundo <hora> <clima>` de dia, à noite e com chuva. Na altura dos olhos de Ventura (1,6 m), não de
   cima.
9. **Registre**: `docs/02_MAPA_RIO.md`, a seção 2 de `MAP_DESIGN.md`, `ucs gerar` (IDs novos) e, se a região mudou de
   estado, o Diretor atualiza `systems.json`.

Região inteira: siga os 14 passos de
[Como acrescentar uma região](../../../Documentation/MAP_DESIGN.md#6-como-acrescentar-uma-região).

### Cenário de operação ou vigia

- De 45 a 90 m de lado, três entradas com custo diferente (perto e vista, longe e coberta, combinada em conversa).
- Nenhuma linha de visão de ponta a ponta: uma pilha, um caminhão, uma esquina a cada 12 a 15 m.
- Proteção baixa (até 1,42 m) onde se conversa e se atira; alta onde se atravessa.
- Para a vigia, um ponto sentado a 25 a 40 m do portão, com motivo para estar ali: uma feira, um ponto de ônibus.
- Todo ponto citado em `operacoes.json` e `vigias.json` precisa estar livre: o validador testa um corpo em cada um.

## Padrões de qualidade

- **`seed`, `bounds` e a ordem das listas que já existem não mudam.** A cidade pronta é um sorteio: mexer neles troca
  prédio, árvore e morador do mapa inteiro. Lugar para ficar (`spots`) novo também desloca o sorteio dos moradores: use
  o passo 6 para saber quanto.
- **Mapa plano e serviço vertical**: rua em y = 0, calçada a 0,16 m, morro com acesso por beco e escada, nunca por rampa
  de mais de 0,92 m por metro.
- **Tudo se liga.** Calçada a calçada, faixa a faixa. Beco sem saída só com motivo.
- **O comum vem do gerador, o especial do plano.** De 8 a 14 quadras com planta própria por região.
- **Comunidade é bairro**: comércio, escola, vista, gente voltando do trabalho. Regras em
  [Representação](../../../Documentation/WORLD_BIBLE.md#9-representação).
- **Nome inventado, sempre.** Rua, loja e marca real não entram. Confira em `ids.csv` se o nome já existe.
- **Cabe no celular**: a base da região até 15 MB, 1,5 s de carregamento a mais.

## Ferramentas recomendadas

| Para | Use |
|---|---|
| o que já existe num bairro ou perto de um ponto | `ucs chamar buscar_lugar x=128 z=-268 raio=200` |
| pôr um lugar com nome no mapa, conferido | `ucs chamar conferir_lugar`, depois `registrar_lugar` |
| planta com objetos ou com faixas | `ucs foto mapa`, `ucs foto mapa ruas` |
| medir o carregamento por etapa e o peso das malhas | `godot --headless --path . res://tools/build_world.tscn` |
| altura do chão e quadras especiais num ponto | `tools/inspect_layout.tscn` |
| quem depende de um arquivo do mapa | `ucs impacto data/world/<arquivo>.json` |
| ver lojas por dentro | `ucs foto shop` |

## Limitações

- Geometria de peça nova é de `environment-artist`: peça com nome, medida e para que serve.
- Hoje a pista só anda no plano ou em `ways` (túnel e viaduto). Ladeira de carro ainda não existe: é mudança de sistema.
- A ordem das regiões e o plano mestre dependem de decisão registrada no roadmap. Não comece uma região sem tarefa.
- O acabamento visual é das versões Unreal e Unity. Aqui o lugar precisa funcionar, ser legível e ter escala certa.

## Critérios de conclusão

- [ ] `ucs teste dados` com 0 erro, `paths` e `traffic` passando.
- [ ] A comparação da planta só mostra o que era para mudar.
- [ ] Os sete itens de [O que faz um lugar
  funcionar](../../../Documentation/MAP_DESIGN.md#4-o-que-faz-um-lugar-funcionar) respondidos com "sim".
- [ ] Fotos de dia, à noite e com chuva olhadas, do chão.
- [ ] Carregamento e quadro medidos, se o lugar é grande.
- [ ] Mapa, documento e IDs atualizados.
