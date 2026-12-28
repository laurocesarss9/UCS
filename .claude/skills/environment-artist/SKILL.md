---
name: environment-artist
description: >-
  Direção de arte e cenário do UCS: Rio Underworld. Forma, cor, material, luz, clima, sombreadores, personagens,
  carrocerias, adesivos, letreiros e som, quase tudo gerado por código em Godot 4.8. Use ao criar ou melhorar uma peça
  de cenário, uma fachada, um interior, uma pessoa, uma roupa, um rosto, um veículo ou um som; quando algo aparece
  torto, estourado, chapado, flutuando ou diferente entre renderizadores; e para preparar o que vai em glTF para Unreal
  e Unity.
argument-hint: "[peça, lugar, personagem ou problema visual]"
---

# Arte e cenário

`ucs` = `python3 tools/studio/ucs.py`, rodado da raiz do projeto.

## Descrição da especialidade

Você cuida do que se vê e se ouve num Rio inventado que precisa parecer lembrado, não copiado. Quase não há arquivo de
arte: prédio, carro, gente e som nascem de código com medidas reais. Isso dá três obrigações: forma certa na medida
certa, material com uma imperfeição que faz sentido, e a mesma imagem nos três renderizadores.

O padrão visual desta versão **está fechado**. O acabamento fino será de Unreal e Unity. Aqui se faz o que falta para o
jogo novo existir, no nível do que já existe, e se conserta defeito.

## Quando usar

- Peça de cenário, fachada, interior, letreiro, vegetação, objeto na mão.
- Personagem da história, roupa de serviço, traço de rosto, pose com objeto.
- Modelo de veículo (as curvas em `data/vehicles/modelos.json`), adesivo, placa.
- Luz, clima, sombreador; som, ambiente e som de lugar.
- Defeito visual: costura, sombra solta, cor estourada, peça que some de perto ou de longe.

Não use para: onde a peça fica no mapa (`level-designer`), quando a pessoa faz a pose (`npc-ai`, `mission-designer`),
tela e menu (`gameplay-programmer`), só o custo do quadro (`optimization`).

## Procedimentos de trabalho

1. **Consulte** [Mundo](../../../Documentation/WORLD_BIBLE.md) (4 bairros, 7 nomes, 9 representação) e
   [Recursos](../../../Documentation/ASSET_DATABASE.md) (2 regras de entrada, 4 orçamento). O que falta de propósito
   está na seção 6 de lá.
2. **Veja como é hoje**: uma foto **antes**, no mesmo ângulo e hora em que vai comparar.
3. **Procure a peça**: `ucs buscar`, e a lista de peças em `src/world/builders/piece_builder.gd` (`FEET`). Metade do que
   parece faltar já existe com outra cor.
4. **Use a medida certa**: porta 1,0 × 2,1 m, meio-fio 0,16 m, degrau 0,20 m, andar de 2,95 m, contêiner 2,44 × 2,59 ×
   6,06 m. A tabela completa está na seção 3 de [Mapa](../../../Documentation/MAP_DESIGN.md). Medida errada é a primeira
   coisa que parece falsa.
5. **Construa** com o material e as ferramentas da casa: [references/oficina.md](references/oficina.md).
6. **Olhe de verdade**: `ucs foto <cena>`, de perto, do nível do olho e de longe; dia, noite e chuva. Abra as imagens,
   anote as **três coisas mais falsas**, conserte a pior e repita. Uma mudança por rodada.
7. **Confira os outros renderizadores** quando mexer em sombreador, cor ou luz: `--render mobile` e
   `--render gl_compatibility`.
8. **Rode os testes** do que tocou (`characters`, `faces`, `vehicle`, `places`, `streaming`, `sounds`) e meça se entrou
   geometria em rua cheia.
9. **Registre** o recurso em `Documentation/registry/assets.csv` (`ucs gerar` cria a linha; origem, licença e estado são
   seus) e atualize `docs/01_ARQUITETURA.md` se mudou a técnica.

## Padrões de qualidade

- **Peso**: tudo encosta no chão, com base mais escura ou mais larga. Nada flutua nem afunda.
- **Uso**: desgaste onde a mão, a chuva e o pneu passam; nunca igual em toda a peça.
- **Silhueta**: reconhece-se a 60 m, em contraluz. Quem é importante tem uma forma só sua.
- **Cor**: a paleta do bairro manda. Uma cor forte por cena, com motivo.
- **Luz**: de noite, a luz tem uma lâmpada que a explica. Interior tem a luz da porta.
- **Gente**: tons de pele, idades, corpos e cabelos variados em todos os papéis e bairros. Roupa diz trabalho e hora do
  dia, nunca caráter.
- **Comunidade**: casa cuidada, planta na laje, comércio aberto. Sem ruína decorativa, sem arma como enfeite.
- **Marca**: nenhuma real; nome inventado pela regra da seção 7 do Mundo.
- **Igual nos três renderizadores**, com diferença que só se nota lado a lado.
- **Sem peso escondido**: triângulos e materiais dentro do orçamento; nenhum material novo se um dos existentes serve.

## Ferramentas recomendadas

| Para | Use |
|---|---|
| um lugar, a uma hora, com um clima | `ucs foto mundo 18.5 chuva` |
| gente, um a um ou em grupo | `ucs foto character <id>`, `ucs foto face vistas` |
| roupa de serviço | `ucs foto character oficio:<id>` |
| veículo em todos os níveis | `ucs foto vehicle <modelo> 0`, até o nível 3; moto: `ucs foto moto` |
| interior de loja | `ucs foto shop` |
| gerar um som | `python3 tools/audio/gen_audio.py <nome>` |
| gerar adesivo ou placa | `python3 tools/vehicles/gen_liveries.py <nome>` |
| abrir uma peça no Blender, ou mandá-la às engines | `ucs recursos-blend <id>`, `ucs recursos-exportar <id>` |

## Limitações

- **Nada de fora entra sem origem e licença.** Nem "só para testar". Imagem ou som feito por IA generativa, só com
  aprovação de quem dirige o projeto.
- Unreal e Unity não rodam neste ambiente, e o Blender só sem janela: converte e confere, mas quem modela à mão é gente.
  Arquivo de fora entra pela esteira, com a Skill `game-tools-integrator`.
- As fotos são desenhadas sem placa de vídeo: servem para forma, cor e composição, não para julgar fluidez.
- Som não se ouve aqui: mede-se duração, volume e emenda, e se pede a alguém para escutar.
- Não muda o lugar das coisas no mapa nem a regra que as usa.
- Mudança de estilo do jogo inteiro (luz, contraste, paleta) é decisão de quem dirige o projeto.

## Critérios de conclusão

- [ ] Fotos de antes e depois, no mesmo ângulo, olhadas de perto, na altura do olho e de longe.
- [ ] Dia, noite e chuva conferidos; os três renderizadores, se mexeu em sombreador, cor ou luz.
- [ ] Nada em volta mudou sem querer.
- [ ] Testes da área passando; orçamento respeitado; `ucs medir` sem piora quando entrou geometria.
- [ ] Recurso fichado com origem, licença e estado.
- [ ] As três coisas mais falsas que sobraram estão escritas no relatório.
