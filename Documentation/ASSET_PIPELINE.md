# Esteira de recursos: de onde vem, como sai para cada engine

Um recurso nasce uma vez e vira três versões, uma para cada engine, sem ninguém repetir trabalho. Este documento é o
padrão de importação e exportação de modelos, animações, texturas e áudio, e diz como cada ferramenta de fora entra no
caminho. O catálogo do que existe é a [biblioteca](../library/README.md); regras de licença, orçamento e nome de arquivo
estão no [Inventário de recursos](ASSET_DATABASE.md).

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
   níveis de detalhe, as cores da frota, o texto dos letreiros, os sons em ciclo.

Tudo que sai fica em `build/recursos/`, fora do Git, e se refaz com um comando. **A fonte é a ficha, o código e o
arquivo-fonte; nunca edite um arquivo gerado.**

## 2. Preparar a máquina

```bash
python3 tools/studio/ucs.py instalar-pipeline
```

Põe em `build/pipeline/` o Blender como módulo do Python (cerca de 1 GB) e o validador de glTF. Nada vai para o sistema
nem para o jogo. O módulo pede o Python 3.13; com outra versão, instale o [Blender](https://www.blender.org) e, se ele
não estiver no PATH, aponte a variável `BLENDER` para o programa. O FFmpeg precisa estar instalado.

`ucs recursos-testar` prova a esteira inteira nesta máquina, em cerca de um minuto.

## 3. Os comandos

| Quero | Comando |
|---|---|
| gerar e conferir tudo | `ucs recursos-exportar` |
| só um recurso, uma categoria, uma engine | `ucs recursos-exportar viatura` · `--categorias veiculos` · `--engines unity` |
| só o glTF, para mandar a alguém | `ucs recursos-exportar viatura --base` |
| abrir no Blender o que já existe | `ucs recursos-blend banca_jornal` |
| pôr na biblioteca um arquivo de fora | `ucs recursos-novo <categoria> <id> --arquivo … --fonte … --licenca …` |
| ver as versões lado a lado | `ucs foto resource build/recursos/unity/veiculos frente34` |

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
  escorrega está na ficha (`velocidade`, em m/s).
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
`library/privado/`.

### Houdini

Exporte FBX ou glTF com os nomes da seção 4.1. Ferramenta procedural (HDA) roda dentro da Unreal e da Unity pelo Houdini
Engine e fica no repositório da versão que a usa: o que entra na biblioteca é o resultado.

### MetaHuman

É da Unreal e fica nela. Serve para o elenco na versão de PC; o ID do personagem é o mesmo, e a altura vem do campo
`escala` do pacote. Antes de levar um para a Unity, leia o contrato: ver `metahuman` em `library/licencas.json`.

## 6. O que já foi provado, e o que não

Provado aqui, com o leitor da Godot e o validador da Khronos: medidas, eixos, nomes, materiais, ossos, juntas em cada
quadro, canais das texturas e emenda dos sons, nas três versões de toda a biblioteca; peça de artista em `.blend` e
`.fbx`; ida e volta de uma peça e de uma pessoa pelo Blender; movimento de um esqueleto com nomes do Mixamo.

**Ainda não foi aberto na Unreal nem na Unity**: nenhuma das duas roda nesta máquina. Os arquivos seguem a documentação
de cada uma, e a peça de calibração existe para mostrar logo se algo está diferente do escrito. Arquivos de verdade do
Substance, do Mixamo, da Fab e do Houdini também não passaram: o teste usa arquivos feitos como os deles.

## 7. Onde mexer

| Quero | Arquivo |
|---|---|
| mudar o que uma engine recebe (tamanho de textura, giro, nome de colisão) | `tools/pipeline/perfis.json` |
| mudar como o Blender prepara uma peça | `tools/pipeline/converter.py` |
| exportar uma coisa nova que o jogo constrói | `tools/export/`, a receita correspondente e a ficha |
| mudar o que a conferência exige | `tools/export/check_resources.gd` |
| acrescentar um campo ao índice | `tools/studio/pacote.py` |

Mudou qualquer um deles: `ucs recursos-testar`.
