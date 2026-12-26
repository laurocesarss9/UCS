# Inventário de recursos

Tudo o que o jogo usa e não é código: de onde veio, com que licença, em que estado está e como entra. A lista de
verdade, arquivo por arquivo, é [registry/assets.csv](registry/assets.csv). `python3 tools/studio/ucs.py conferir
recursos` reprova recurso sem ficha e ficha sem recurso.

## 1. O quadro

<!-- gerado: recursos -->
| Tipo | Quantos | Tamanho | Origem | Licença | Estado |
|---|---|---|---|---|---|
| som | 71 | 2.4 MB | tools/audio/gen_audio.py | do projeto | final |
| som | 5 | 1.4 MB | tools/audio/gen_audio.py | do projeto | provisorio |
| fonte | 4 | 87 KB | Barlow, de Jeremy Tribby | SIL OFL 1.1 (assets/fonts/OFL-Barlow.txt) | final |
| licença | 1 | 6 KB | texto da licença da fonte | — | final |
| textura | 7 | 2.4 MB | tools/vehicles/gen_liveries.py | do projeto | final |
| imagem | 1 | 1 KB | desenhado no projeto | do projeto | final |
| sombreador | 24 | 75 KB | escrito no projeto | do projeto | só na versão Godot |
<!-- fim -->

**Nada foi comprado, baixado pronto nem copiado.** Só a fonte Barlow vem de fora, com licença aberta. Geometria, pele de
prédio, asfalto, água e céu são calculados pelo jogo e não têm arquivo.

## 2. Regras de entrada

1. **Origem e licença antes do arquivo.** Sem saber de quem é, não entra. Vale para som, foto, textura, fonte, modelo,
   animação e plugin.
2. **Servem:** feito no projeto; domínio público (CC0); licença que permita uso comercial e distribuição dentro do jogo.
   Se pedir crédito, o crédito entra no jogo e aqui.
3. **Não servem:** uso não comercial, "só para fãs", conteúdo de outro jogo, foto de pessoa sem autorização, marca real,
   modelo com restrição de engine sem que isso esteja anotado.
4. **Feito com IA generativa:** só com aprovação de quem dirige, com a ferramenta e a data anotadas em `observacao`.
   Nunca imitar a voz ou o rosto de alguém real.
5. **Ficha no mesmo commit** em que o arquivo entra: `ucs.py gerar` cria a linha com medida e tamanho; origem, licença e
   estado se preenchem à mão.
6. **Estado:** `final`; `provisorio` (funciona, mas será trocado); `aprovar` (não pode ir para uma versão publicada);
   `só na versão Godot` (as outras engines têm o seu próprio).

## 3. Formatos e nomes

O arquivo guardado é o de **intercâmbio**, que as três engines leem. O formato interno de cada uma é gerado por ela.

| Tipo | Guardar como | Regras | Pasta |
|---|---|---|---|
| Efeito e ambiente | OGG Vorbis, 44,1 kHz, mono | sem silêncio na ponta; o que repete emenda sem estalo | `assets/audio/` |
| Música | OGG Vorbis, 44,1 kHz, estéreo | volta em compasso inteiro | `assets/audio/` |
| Voz | OGG Vorbis, 44,1 kHz, mono | um arquivo por fala, com o nome do campo `vo` | `assets/audio/vo/pt_BR/` |
| Adesivo e imagem de cor | PNG, potência de 2 | sRGB; textura de dados é linear | `assets/vehicles/` |
| Modelo 3D (quando houver) | glTF 2.0 (`.glb`) | metros, y para cima, frente em −z, origem no chão | `assets/models/` |
| Fonte | WOFF2, com o texto da licença ao lado | subconjunto com acentos do português | `assets/fonts/` |

Nomes em `snake_case`, sem acento, dizendo o que é: `porta_ferro_abre.ogg`. Prefixos usados: `amb_` ambiente, `music_`
música, `ui_` interface, `step_` passo, `adesivo_` pintura de veículo. Variações terminam em `_1`, `_2`.

## 4. Orçamento

| Recurso | Hoje | Vale para |
|---|---|---|
| Personagem de história | 20 a 29 mil triângulos; teto de 40 mil vértices | os quatro perfis |
| Pedestre | até 5.220 vértices; a quantidade é que muda com o perfil | os quatro perfis |
| Carro dirigível; ônibus | 18 a 26 mil triângulos; 41 mil | os quatro perfis |
| Carro no trânsito, perto; longe | 10 a 13 mil triângulos; cerca de 600 | os quatro perfis |
| Efeito sonoro; ambiente em repetição | até 100 KB; até 210 KB | todos |
| Pacote do jogo inteiro | 120 MB no Linux, 114 MB no Windows; 42 e 39 MB para baixar | PC |

São os números da base Godot. Nas versões Unreal e Unity o orçamento de arte final é de cada uma: sai de medição no
aparelho mais fraco que ela atende, antes de se encomendar o primeiro modelo. O que não muda entre elas são as medidas
em metros e os IDs.

## 5. Vozes

O sistema está pronto e **nenhuma fala foi gravada**. Cada fala tem um ID único (`m00_pac_001`), e o jogo toca
`assets/audio/vo/pt_BR/<id>.ogg` se o arquivo existir. Sem ele, mostra a legenda e mexe a boca pelo texto.

- Roteiro para gravação: os textos estão em `data/dialogues/` e `data/cinematics/`; a lista de IDs, em
  [registry/ids.csv](registry/ids.csv), tipo `fala`.
- **Elenco brasileiro**, de preferência do Rio, com contrato que cubra jogo, divulgação e as três versões.
- Alvo de volume: −23 LUFS em média, pico até −1 dB. Sem música nem ambiente por baixo.
- Fala mudou depois de gravada? O ID **não** muda: a linha volta para `provisorio` até regravar.
- Locução por síntese serve só de rascunho interno, com o estado `provisorio`, e nunca vai para uma versão publicada sem
  aprovação.

## 6. O que falta

| Falta | Para quê | Tarefa |
|---|---|---|
| 397 falas gravadas | requisito FIN-03 | [VOZ-01](DEVELOPMENT_ROADMAP.md#6-tarefas-adiadas) |
| Trilha de mais fôlego, com temas por bairro | requisito FIN-03 | VOZ-01 |
| Modelos 3D em arquivo de intercâmbio (hoje a geometria nasce no código) | Unreal e Unity | [CP-02](DEVELOPMENT_ROADMAP.md#cp-02--modelos-e-mapa-em-gltf) |
| Arte final de personagem, veículo e cidade | requisito FIN-02 | UE-02 e UN-02 |
| Ícone final e imagens de loja | publicar | ainda sem tarefa: entra quando houver data de lançamento |

## 7. Como acrescentar um recurso

1. Confirme que ele não existe: `python3 tools/studio/ucs.py buscar <palavra>`.
2. Se for som ou adesivo do projeto, acrescente a receita ao gerador (`tools/audio/gen_audio.py` ou
   `tools/vehicles/gen_liveries.py`) e gere por ele. Arquivo sem receita não se refaz.
3. Ponha na pasta certa, com o nome certo, e importe: `python3 tools/studio/ucs.py importar`.
4. `python3 tools/studio/ucs.py gerar` cria a ficha. Preencha origem, licença e estado.
5. Use por nome, através do sistema que já toca ou desenha aquele tipo de coisa (`AudioManager`, `VehicleCatalog`).
6. `python3 tools/studio/ucs.py conferir recursos` e, se for som, `python3 tools/studio/ucs.py teste sounds`.
