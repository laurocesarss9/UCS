# Onde o tempo vai, e o que já funcionou

## Quanto custa cada coisa

Medido neste projeto, na máquina de 4 núcleos em que ele é feito. Serve para saber a ordem de grandeza antes de propor.

| Coisa | Custo |
|---|---|
| figurante ao longe | poucos microssegundos por quadro |
| pedestre completo | dezenas de microssegundos |
| rosto vivo, a menos de 14 m | cerca de 20 µs |
| desvio na calçada, a rua toda | 0,02 ms (Baixo) a 0,15 ms (Ultra) por passo de física |
| carro do trânsito | cerca de 0,05 ms |
| carro que acorda para a física | cerca de 7 ms, uma vez |
| detalhe do mapa entrando | teto de 3 ms por quadro |
| malha de um pedestre novo | cerca de 5 ms, fora do quadro |
| cidade inteira carregando | 6,2 s; camada base com 26 MB, detalhe em volta com 33 MB |

## Achar o culpado

1. **Por subtração.** `ucs medir crowd 0,1` mede sem gente e com gente. No trânsito, a primeira linha é a avenida vazia:
   a diferença para as outras é o que os carros custam.
2. **Pelo relógio.** Numa sonda `zz_`, `Time.get_ticks_usec()` em volta de uma chamada, somando por cem quadros. Uma vez
   só não diz nada: o primeiro quadro monta tudo.
3. **Pelo pior quadro.** Anote em que quadro ele cai e o que nasceu ali: malha nova, física que acorda, célula que
   chega, arquivo lido do disco.
4. **Pela contagem.** Antes de acelerar uma função, conte quantas vezes ela roda. Quase sempre é ali.

Medição só vale com `--fixed-fps 60`, que o `ucs medir` já usa. Sem ele, o jogo corre atrás do relógio e o número é
ruído. Os monitores de tempo da engine guardam só o pior quadro do último segundo: use `FrameCost`.

## De onde vêm os triângulos no celular

Contado no perfil Baixo, com o renderizador do celular, desligando uma camada por vez. O teto do aparelho mínimo é de 500
mil por quadro, e cinco dos sete lugares do teste passam dele: a orla e a travessia, por pouco; a avenida, o morro e a
feira, por um terço.

| | Avenida na hora do pico | Feira do Elevado |
|---|---|---|
| total num quadro | 629 mil | 624 mil |
| segunda passada, da sombra do sol | 13% | 29% |
| **do que se vê**: chão, prédios e morros (camada base) | 69% | 19% |
| carros estacionados, no nível mais simples | 14% | 31% |
| peças da rua (camada de detalhe) | 5% | 28%, quase tudo barraca |
| gente | 7% | 16% |
| mar | 3% | 4% |

- **O chão não tem nível de detalhe:** cada ladrilho tem uns 8 mil triângulos a qualquer distância, e a avenida mostra
  pelo menos 17. O terreno da Unity e o da Unreal já resolvem isso sozinhos.
- **Carro parado ao longe** custa de 500 a 670 triângulos cada, na cidade inteira: na versão de celular, vira cartão ou
  some.
- **Barraca de feira** só existe inteira: pede um nível simples.
- **Gente não é o problema.** Cortar pedestre tiraria vida da rua e quase nada da conta.

A base não muda por causa disto: o visual dela já está no padrão combinado. Serve de lista para as versões finais.

## Comparar duas versões

Máquina muda de humor durante o dia. Só vale lado a lado, alternando:

```bash
git worktree add /tmp/ucs_antes HEAD        # a versão gravada, sem as suas mudanças
python3 /tmp/ucs_antes/tools/studio/ucs.py medir traffic
python3 tools/studio/ucs.py medir traffic   # a de agora; repita as duas, três vezes
git worktree remove /tmp/ucs_antes          # o Git recusa se houver algo não gravado lá: olhe antes de forçar
```

## Técnicas da casa

Use estas antes de inventar outra.

| Problema | O que se faz aqui | Onde ver |
|---|---|---|
| gente e carros demais | conta pelo relógio longe, malha única no meio, nó só perto | `src/npc/far_crowd.gd`, `src/vehicles/fleet.gd` |
| decisão a cada quadro | pensar 10 vezes por segundo, cada um no seu momento; interpolar o resto | `src/traffic/traffic_car.gd` |
| todo mundo olhando todo mundo | uma lista só de quem se move, com conta barata de distância antes da cara | `src/vehicles/road_mover.gd` |
| montar malha | `WorkerThreadPool`, guardar, pedir um pouco antes de precisar | `HumanoidMesh.prebuild`, `HumanoidMesh.request` |
| entregar muita coisa de uma vez | fila com teto de microssegundos por quadro | `src/world/streaming/cell_streamer.gd` |
| animação de quem está longe | conta no sombreador, com os dados da instância | `shaders/far_figure.gdshader` |
| muitas chamadas de desenho | poucos materiais; geometria agrupada por célula de 128 m | `src/world/builders/cell_batcher.gd` |
| muitas lâmpadas | mancha de luz num mapa visto de cima; lâmpada de verdade só perto | `src/world/lamp_map.gd` |
| colisão da cidade | formas no servidor de física, sem nó | `src/world/builders/static_colliders.gd` |
| criar e destruir | reaproveitar o corpo que saiu de cena | `src/npc/crowd.gd` |

## O que já custou caro aqui

- **Seis carros acordando para a física no mesmo instante: um quadro de 39 ms.** Com um ou dois, o normal numa batida,
  são 7 ms cada. Quem acorda muita coisa de uma vez reparte em quadros.
- **Boneco montado no instante em que a pessoa cai: 12 a 25 ms.** Pedido antes, em segundo plano: 3 ms.
- **Célula montada em outra ordem saía diferente.** O sorteio é por posição (`Util.pos_rng`), nunca por ordem de
  chamada.
- **Material por objeto vira uma chamada de desenho por objeto.** Um material por tipo de superfície, sempre.
- **Medição com outro jogo aberto não vale.** Repita sozinho antes de acreditar numa piora ou num ganho.

## Perfis

`src/core/quality_profiles.gd`, quatro perfis. Campo novo existe nos quatro, com comentário e unidade, é lido na hora em
que se usa (trocar o perfil no meio do jogo vale na hora) e entra em `ucs gerar` se for número de jogo. Valores de hoje
em [Desenho técnico](../../../../Documentation/TECHNICAL_DESIGN.md#7-tempo-real).
