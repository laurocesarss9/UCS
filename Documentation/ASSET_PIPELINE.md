# Esteira de recursos: de onde vem, como sai para cada engine

Um recurso nasce uma vez e vira três versões, uma para cada engine, sem ninguém repetir trabalho. Este documento é o
padrão de importação e exportação de modelos, animações, texturas, terreno e áudio, e diz como cada ferramenta de fora
entra no caminho. O catálogo do que existe é a [biblioteca](../library/README.md); regras de licença, orçamento e nome
de arquivo estão no [Inventário de recursos](ASSET_DATABASE.md).

`ucs` quer dizer `python3 tools/studio/ucs.py`, rodado da raiz do projeto.

## 1. O caminho

```
código do jogo  → tools/export (Godot) ─┐
                                        ├→ base/ (glTF) → Blender e FFmpeg → godot/ unreal/ unity/ → conferência
arquivo de fora → tools/pipeline ───────┘
```

1. **Base.** O que o jogo constrói por código (veículos, gente, prédios, postes) sai em glTF pelo próprio Godot. O que
   vem de fora é aberto no Blender, arrumado e gravado na mesma forma.
2. **Versão da engine.** O Blender gira, junta, separa ou renomeia, conforme `tools/pipeline/perfis.json`; o FFmpeg
   converte textura e som.
3. **Conferência.** Outro programa abre cada arquivo e refaz a conta: medidas, triângulos, nomes, materiais, ossos e,
   nos movimentos, a posição de cada junta. Os glTF passam também pelo validador da Khronos.
4. **Índice.** `pacote.json` diz à engine o que há na pasta: que material cada peça usa, a caixa que ela deve ter, os
   níveis de detalhe, as cores da frota, o texto dos letreiros, os sons em ciclo. `mapa.json` diz onde cada coisa fica
   na cidade.

Tudo que sai fica em `build/recursos/`, fora do Git, e se refaz com um comando. **A fonte é a ficha, o código e o
arquivo-fonte; nunca edite um arquivo gerado.**

## 2. Preparar a máquina

```bash
python3 tools/studio/ucs.py instalar-pipeline
```

Põe em `build/pipeline/` o Blender como módulo do Python (cerca de 1 GB) e o validador de glTF. Nada vai para o sistema
nem para o jogo. O módulo pede o Python 3.13; com outra versão, instale o [Blender](https://www.blender.org) e, se ele
não estiver no PATH, aponte a variável `BLENDER` para o programa. O FFmpeg precisa estar instalado.

`ucs recursos-testar` prova a esteira inteira nesta máquina, em cerca de um minuto e meio.

## 3. Os comandos

| Quero | Comando |
|---|---|
| gerar e conferir tudo | `ucs recursos-exportar` |
| só um recurso, uma categoria, uma engine | `ucs recursos-exportar viatura` · `--categorias veiculos` · `--engines unity` |
| só o glTF, para mandar a alguém | `ucs recursos-exportar viatura --base` |
| abrir no Blender o que já existe | `ucs recursos-blend banca_jornal` |
| pôr na biblioteca um arquivo de fora | `ucs recursos-novo <categoria> <id> --arquivo … --fonte … --licenca …` |
| ver as versões lado a lado | `ucs foto resource build/recursos/unity/veiculos frente34` |
| a cidade montada: relevo, células, lugar de cada peça e camadas | `ucs recursos-mapa` · `ucs recursos-mapa relevo` |
| um pedaço da cidade no Blender | `ucs recursos-mapa --blend=-245,-200 --raio 60` |
| trazer do QGIS o que foi desenhado | `ucs recursos-mapa --ler desenho.geojson` |
| os sons para o FMOD Studio | `ucs recursos-fmod` |

A primeira coisa que se importa numa engine é a peça de calibração (`ucs recursos-exportar calibracao`): cubo de 1 m com
seta azul para a frente, verde para cima e vermelha para a direita. Se ela sair torta, nada mais entra até acertar.

## 4. O padrão de cada tipo

### 4.1 Modelos

Valem para todos, na base:

- **Metros, y para cima, frente em +z**, origem no chão, no meio da peça. Nada de giro ou escala sobrando no objeto.
- **Nomes:** `<id>_<peça>_LOD<n>` para o que se vê (`viatura_porta_de_LOD0`), `<id>_col_<n>` para colisão convexa e
  `<id>_col_malha_<n>` para a côncava. Peça única é `<id>_LOD0`.
- **Material:** o nome é um da biblioteca (`cenario_opaco`, `pele`) ou começa pelo ID do recurso (`placa_rua_chapa`).
  A engine monta o material dela a partir do nome; sombreador não atravessa.
- **Até quatro níveis de detalhe.** Veículos têm quatro, gente tem dois, o resto tem um.

| | Godot | Unreal | Unity |
|---|---|---|---|
| Arquivo | `<id>.glb` | `SM_<id>.glb`; veículo também em `SK_<id>.fbx` | `<id>.fbx` |
| Frente | −z | +x | +z |
| Unidade do arquivo | metro | metro no glTF, centímetro no FBX | metro |
| Peças | separadas, cada uma no próprio eixo | uma malha só, com o vidro à parte por causa da Nanite; no `SK_`, um osso por peça, que é o que a Chaos Vehicles pede | separadas, cada uma no próprio eixo |
| Níveis de detalhe | só o completo: o jogo já faz os seus | só o completo: a Nanite e o gerador da engine fazem o resto | todos, com `_LOD0`…`_LOD3`, que viram um LOD Group na importação |
| Colisão | `-convcolonly`, `-colonly` | `UCX_SM_<id>_<nn>`; a côncava fica de fora | `<id>_col_<n>`, que o importador transforma em colisor |

### 4.2 Gente e movimento

- **Esqueleto do jogo**, com 30 ossos (17 do corpo e 13 do rosto), em **pose T**, no máximo 4 ossos por vértice.
  `tools/pipeline/ossos.json` diz o nome de cada osso no manequim da Unreal, no avatar Humanoid da Unity e no Mixamo.
- **Um movimento por arquivo**, 30 quadros por segundo, no lugar: quem anda é o jogo. A velocidade em que o pé não
  escorrega está na ficha (`velocidade`, em m/s), e `ciclo` diz se o fim emenda com o começo.
- Unreal: `SK_<id>.fbx` e `A_<id>.fbx`, com um osso `root` no chão, frente em +y como o manequim da Epic. Unity:
  `<id>.fbx`, com o avatar tirado de `manequim`. Godot: `<id>.glb`.
- O corpo que acompanha os movimentos é o `manequim`. Unity e Unreal recebem o movimento sem malha.

### 4.3 Texturas

| | Base | Godot | Unreal | Unity |
|---|---|---|---|---|
| Arquivo | `<material>_<tipo>.png` | igual | `T_<material>_<tipo>.png` | igual, menos o acabamento |
| Lado máximo | o da fonte | 1024 | 2048 | 1024 |
| `cor`, `luz` | sRGB | sRGB | sRGB | sRGB |
| `acabamento` | R oclusão, G aspereza, B metal | igual | igual | `<material>_metal_liso`: R metal, G oclusão, A o contrário da aspereza |
| `mascara` | R: onde entra a cor do prédio; G: vidro | igual | igual | igual |
| `normal` | verde para cima | igual | verde para baixo | igual |

Lado em potência de 2. `acabamento`, `mascara` e `normal` são números, não cor: na engine, sem sRGB. Superfície que se
repete (fachada, piso, telhado) diz no pacote quantos metros cobre, em `metros`.

### 4.4 Áudio

| | Fonte | Unreal e Unity |
|---|---|---|
| Formato | OGG Vorbis, 44,1 kHz | WAV de 16 bits, 48 kHz |
| Canais | mono; música em estéreo | iguais |
| Som em ciclo | emenda sem estalo | convertido no meio de três voltas, para continuar emendando |
| Volume | o da fonte | igual; o medido vai em `volume` (LUFS) e `pico` (dB) |

A Godot usa o OGG de `assets/audio/` como está.

### 4.5 Materiais e efeitos

Vão como **dados**, não como arquivo da engine: cor, aspereza, metal, transparência, dois lados e texturas de cada
material, e os números de cada efeito (quantidade, vida, cor, tamanho, velocidade). A Unreal monta em material e
Niagara; a Unity, em URP e Shuriken.

### 4.6 Terreno e cidade montada

`ucs recursos-mapa` leva o mapa de `data/world` em quatro partes. Cada uma também sai sozinha, pelo nome:

| Parte | O que é | Unreal | Unity |
|---|---|---|---|
| `relevo` | uma altura por metro e o que cobre o chão | um Landscape: `relevo.png`, de 16 bits, e uma `camada_<nome>.png` por cobertura | ladrilhos de Terrain: `relevo_<coluna>_<linha>.raw`, de 16 bits, com `cobertura_<coluna>_<linha>.png` |
| `celulas` | o que só existe num lugar: ruas, calçadas, prédios, casas do morro, marcos | `SM_<célula>.glb`, e a colisão em `SMC_<célula>.glb` | `<célula>.fbx`, com a colisão dentro |
| `colocacoes` | onde vai cada peça da biblioteca, com giro, escala, cor e textos | lista por ID em `mapa.json` | igual |
| `camadas` | ruas, faixas, quadras, lotes, lugares, árvores: o desenho do mapa | não vai para a engine | não vai para a engine |

- **Célula** é o mesmo quadrado que o jogo usa para carregar. `base_<x>_<z>` se vê de longe e fica sempre; o
  `detalhe_<x>_<z>` só entra perto do jogador. Na Unreal, a grade da World Partition; na Unity, uma cena por célula.
- **O que se repete não está na célula.** Poste, árvore, banca e carro estacionado vêm da biblioteca, uma malha só para
  todos os lugares. Peça de medida própria vai na malha da célula.
- **`sempre_carregado`** marca a peça do tamanho de um prédio (guindaste, navio, armazém): fica com a camada `base`, e
  não some quando o detalhe em volta dela descarrega.
- **`bocas`** são os quadrados do relevo em que o chão sobe da pista ao alto do morro num passo só, nas duas bocas do
  Túnel da Pedra. A engine deixa esses quadrados abertos; a malha da célula fecha o morro por cima deles.
- **Nome de peça** (`id`) é o que a missão usa, com o lugar na frente: `desmanche:balanca`. Não se repete no mapa.
- **`inicio`** é onde o jogador começa, e **`cenas`**, as câmeras do teste de desempenho: as mesmas nas três versões.
- **`perfis`** são os quatro ajustes de qualidade da base (`src/core/quality_profiles.gd`) em números que servem fora
  dela: escala, sombra, até onde o detalhe carrega, gente e carros.
- **`controles`** são as ações do jogador, com as teclas e os botões de cada uma, e o desenho da tela de toque: lugar,
  tamanho, texto e cor de cada botão, e quando ele aparece. A Unity já os lê; a Unreal ainda não.
- **Placa e letreiro** não vão na malha: `letreiros` diz onde escrever, o tamanho e a cor. Com `campo`, o texto é o que a
  colocação traz ali (a placa de esquina tem `name_x` e `name_z`).
- **Posição, escala e tamanho do terreno** estão em `mapa.json`, já nos eixos e na unidade da engine. O giro também: nas
  duas ele cresce para a direita, visto de cima.
- **`"escondido": true`** é carro da história: só aparece quando a missão pede.
- **`SMC_` é colisão, não se vê.** Na Unreal, entra no campo *Complex Collision Mesh* da malha `SM_` da mesma célula.
- **Colisão solta vale dos dois lados.** Na física da Unity, triângulo visto por trás não segura ninguém: por isso cada
  face sai duas vezes, uma virada para cada lado, como a base já faz com `backface_collision`.
- Os números da grade (lado do Landscape, ladrilhos, faixa de altura) ficam em `tools/pipeline/perfis.json`, `relevo`.
  Morro mais alto que a faixa é recusado, com a medida que faltou.

O relevo é lido de volta com a conta de cada engine e comparado com a altura exata do jogo em alguns milhares de pontos.
Passa quando 95% ficam a menos de 5 cm; o que sobra é degrau e meio-fio, que uma grade de metro em metro arredonda e a
malha da célula cobre.

## 5. O que vem de fora

Todo arquivo de fora entra pela mesma porta: **licença primeiro** ([regras](ASSET_DATABASE.md#2-regras-de-entrada)),
ficha com `ucs recursos-novo`, `ucs recursos-exportar <id>`, e as três versões saem conferidas. A esteira arruma sozinha
o que dá (modificador, giro, escala negativa, colisão com nome da Unreal) e recusa o resto, dizendo o que falta.

| Situação | O que a esteira diz |
|---|---|
| nome fora do padrão | quais objetos, e como devem se chamar |
| sem UV, sem material ou com `Material.002` | qual peça |
| movimento cujo repouso não é a pose T | que membro está fora, e como baixar de novo |
| gente com osso faltando, mais de 4 ossos por vértice ou escala solta | o que corrigir no Blender |

### Blender

Para melhorar o que existe: `ucs recursos-blend banca_jornal` grava um `.blend` com as texturas dentro. Trabalhe nele
com a frente para −Y, salve em `library/<categoria>/fontes/<id>.blend` e troque a receita da ficha, como o comando
mostra. O ID continua o mesmo: quem usa o recurso não percebe.

Para um recurso novo: metros, frente para −Y, nomes da seção 4.1, um material por superfície, UV em tudo.

Para ver um pedaço da cidade: `ucs recursos-mapa --blend=X,Z`, com x e z do jogo. O `.blend` traz relevo, células e
peças no lugar, em coleções separadas, com x para o leste e y para o norte. Serve para estudar luz, volume e câmera; o
que se muda nele não volta para o jogo.

### Substance 3D Painter

1. Leve a malha: `ucs recursos-exportar <id> --base` e abra o glTF de `build/recursos/base/`.
2. Na exportação, use mapas separados: cor, normal em **OpenGL** (verde para cima) e um mapa com oclusão, aspereza e
   metal em R, G e B, que o programa chama de ORM.
3. Salve como `<material>_cor.png`, `<material>_normal.png` e `<material>_acabamento.png` em `fontes/texturas/`, ao lado
   do arquivo do modelo. A esteira as encontra pelo nome e faz a versão de cada engine.

### Mixamo

1. Baixe em FBX, **With Skin**, 30 quadros por segundo, com *In Place* ligado quando houver.
2. Guarde em `library/privado/`: a licença permite usar dentro do jogo, não redistribuir o arquivo solto.
3. Ficha em `animacoes` com `"receita": {"de": "arquivo", "arquivo": "library/privado/<id>.fbx", "esqueleto":
   "mixamo"}`. O movimento passa para o esqueleto do jogo osso a osso, com o quadril na proporção das pernas.

### Fab e outras lojas

Prefira o formato FBX ou glTF, que serve às três. Confira no item se a licença é a **Standard**; o que é marcado
*UE-Only* só pode entrar com `"engines": ["unreal"]`, e a conferência reprova o resto. Arquivo-fonte em
`library/privado/`. Na Unreal 5.9 o Claude também procura e baixa na Fab de dentro do editor: serve para o que é só dela
([seção 8 do guia](../engines/unreal/README.md)).

### Houdini

Exporte FBX ou glTF com os nomes da seção 4.1. Ferramenta procedural (HDA) roda dentro da Unreal e da Unity pelo Houdini
Engine e fica no repositório da versão que a usa: o que entra na biblioteca é o resultado.

### Gaea, Houdini e outros programas de relevo

Servem para o morro e o horizonte das versões finais. O relevo da base continua sendo o que o jogo calcula.

1. `ucs recursos-mapa relevo` e abra `build/recursos/base/mapa/relevo.png`: uma amostra por metro, norte em cima, preto
   no `minimo` e branco no `maximo` de `perfis.json`. `fixo.png` mostra em branco o chão que a cidade usa.
2. Trabalhe fora do branco e exporte do mesmo tamanho e na mesma faixa de altura, em PNG ou TIFF de 16 bits, `.raw` ou
   `.r16`.
3. Guarde em `library/texturas/fontes/`, com o arquivo do programa ao lado, e faça a ficha `relevo_do_mapa`:

   ```bash
   python3 tools/studio/ucs.py recursos-novo texturas relevo_do_mapa --nome "Relevo do mapa" \
     --descricao "Morros e horizonte." --origem autoral --licenca projeto \
     --fonte library/texturas/fontes/relevo_do_mapa.png --arquivo library/texturas/fontes/relevo_do_mapa.png
   ```

4. `ucs recursos-mapa relevo` de novo. A esteira usa o seu relevo onde ele é livre, mantém o chão da cidade e faz uma
   transição em volta. Relevo espelhado, girado, em 8 bits ou em outra faixa de altura é recusado, com o motivo.

Gaea na edição *Community* não permite uso comercial: para o jogo, é a *Indie* ou superior.

### QGIS

Para ver, medir e planejar o mapa com régua. A cidade é inventada: ela fica em volta do ponto (0, 0) de **EPSG:3857**,
no mar, onde um metro na tela vale um metro.

1. `ucs recursos-mapa relevo camadas`. Arraste para o QGIS os arquivos de `build/recursos/base/mapa/camadas/` e o
   `relevo.png`, que abre no lugar e em metros. Projeto em EPSG:3857.
2. Desenhe numa camada nova: ponto para um lugar, linha para uma rua, polígono para uma quadra. Exporte em GeoJSON.
3. `ucs recursos-mapa --ler desenho.geojson` mostra o desenho em coordenadas do jogo, com os campos que `data/world`
   usa: `pos`, `plan` e `rect`. Quem escreve no JSON é a pessoa ou o `ucs-level`, com os testes do mapa.

### OpenStreetMap

Só para olhar: largura de rua, tamanho de quadra, como um morro encontra a orla. **Não copie traçado nem dado.** A
licença (ODbL) pode obrigar a publicar a malha feita deles, e a cidade do UCS é inventada. A conferência da biblioteca
recusa ficha com essa licença.

### Cesium

Traz o planeta real para dentro da engine, pela internet. Não há uso para ele numa cidade fictícia que roda sem conexão:
fica só avaliado. Relevo e foto de satélite dele têm licença própria e não se extraem para o jogo.

### FMOD Studio

A base usa o som da Godot e continua assim. O FMOD entra, se entrar, nas versões finais, com um projeto só para as duas:

1. `ucs recursos-fmod` grava em `build/recursos/fmod/` os sons em WAV, separados por uso, e `eventos.csv`.
2. No FMOD Studio, um projeto em `library/audio/fontes/fmod/`; arraste a pasta `audio/` para a lista de áudio.
3. Um evento por linha da planilha, com **o nome da coluna `evento`**: é por ele que o jogo chama. `barramento` é o
   grupo da mesa de som; `repete` pede uma região de repetição; `posicionado`, o espacializador 3D.
4. Ponha cada evento num banco: o que não está em banco nenhum não vai para o jogo. Depois, *Build*.
5. Na Unreal e na Unity, o plugin do FMOD lê a pasta dos bancos. Som novo nasce na biblioteca, e a planilha se refaz.

### MetaHuman

É da Unreal e fica nela. Serve para o elenco na versão de PC; o ID do personagem é o mesmo, e a altura vem do campo
`escala` do pacote. Antes de levar um para a Unity, leia o contrato: ver `metahuman` em `library/licencas.json`.

## 6. O que já foi provado, e o que não

Provado aqui, com o leitor da Godot e o validador da Khronos: medidas, eixos, nomes, materiais, ossos, juntas em cada
quadro, canais das texturas e emenda dos sons, nas três versões de toda a biblioteca; peça de artista em `.blend` e
`.fbx`; ida e volta de uma peça e de uma pessoa pelo Blender; movimento de um esqueleto com nomes do Mixamo.

Do mapa: todas as células, com medida e colisão; o relevo, lido de volta com a conta de cada engine; a cidade montada no
Blender, fotografada do mesmo ponto que o jogo e igual a ele; as camadas e o relevo abertos no QGIS 3.34, com desenho de
volta; relevo de fora costurado, e recusado quando espelhado, girado ou fora da faixa.

**Ainda não foi aberto na Unreal nem na Unity**: nenhuma das duas roda nesta máquina. Os arquivos seguem a documentação
de cada uma, e a peça de calibração existe para mostrar logo se algo está diferente do escrito. Os dois importadores
leram o pacote inteiro numa engine simulada (`ucs projeto-ensaiar`), que imita a de verdade mas não é ela. Arquivos de
verdade do Substance, do Mixamo, da Fab, do Houdini e da Gaea também não passaram, e o FMOD Studio não foi aberto: o
teste usa arquivos feitos como os deles.

## 7. Onde mexer

| Quero | Arquivo |
|---|---|
| mudar o que uma engine recebe (tamanho de textura, giro, nome de colisão) | `tools/pipeline/perfis.json` |
| mudar como o Blender prepara uma peça | `tools/pipeline/converter.py` |
| exportar uma coisa nova que o jogo constrói | `tools/export/`, a receita correspondente e a ficha |
| mudar o que a conferência exige | `tools/export/check_resources.gd` |
| acrescentar um campo ao índice | `tools/studio/pacote.py` |
| mudar o que sai do mapa, ou o que é peça e o que é célula | `tools/export/map_source.gd`, `map_layers.gd`, `relief_source.gd` |
| mudar o terreno de uma engine, a costura ou o `mapa.json` | `tools/studio/mapa.py` |
| mudar que ações e botões de toque vão para as engines | `tools/export/controls_source.gd` |
| mudar como a Unreal importa ou monta | `engines/unreal/Content/Python/`, e `ucs projeto-ensaiar unreal` |
| mudar como a Unity importa, monta, carrega ou recebe o toque | `engines/unity/Packages/com.ucs.recursos/`, e `ucs projeto-ensaiar unity` |

Mudou qualquer um deles: `ucs recursos-testar`.
