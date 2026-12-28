# UCS na Unity

Projeto de partida da versão de celular. Traz os pacotes da Unity escolhidos e um nosso, `com.ucs.recursos`, com duas
metades: a do editor importa e confere o que a base do jogo exportou e monta a cidade; a do jogo carrega a cidade em
volta de quem joga, traz a tela de toque e mede o desempenho. Não tem jogo dentro: jogador, missões e trânsito são a
etapa UN-01.

**Nunca foi aberto na Unity.** Os scripts compilam com o C# da 6.7 e rodam inteiros numa engine simulada (`ensaio/`),
com o pacote de verdade; cada nome da engine que eles usam foi conferido com o código e com a referência da 6000.7, e o
sombreador compila para Direct3D e Vulkan. A primeira importação é o teste que falta, e por isso começa pela peça de
calibração.

## 1. Preparar

Precisa do Unity Hub, da Unity 6.7 LTS (6000.7) com o módulo *Android Build Support* e de Git LFS. Fique na 6.7: a
Unity 7 ainda é beta e tira do ajuste da URP o alcance e as divisões da sombra (`shadowDistance`, `shadowCascadeCount`),
que viram um *override* de *Volume*. Nela, `Editor/Projeto.cs` não compila sem trocar essas duas linhas.

Na pasta da base do jogo:

```bash
python3 tools/studio/ucs.py recursos-exportar --engines unity
```

```bash
python3 tools/studio/ucs.py recursos-mapa --engines unity
```

```bash
python3 tools/studio/ucs.py projeto unity D:/UCS_Celular
```

O último cria o projeto e copia o pacote para `D:/UCS_Celular/Recursos`. Rodar de novo atualiza o pacote e o nosso
`com.ucs.recursos`, e não toca em mais nada: cenas, ajustes e o que está em `Assets` são seus.

1. No Unity Hub: **Add > Add project from disk**, a pasta inteira. A primeira abertura demora: ele baixa os pacotes.
2. No menu do editor: **UCS > 1. Preparar o projeto**. Cria os quatro níveis de qualidade com um ajuste da URP cada, o
   que o Android pede, as ações de teclado, controle e toque e a tela de toque.
3. Feche e abra a Unity, quando o aviso pedir: é assim que o Input System passa a valer.

Os relatórios dos quatro passos do menu ficam em `Logs/UCS`.

## 2. Primeiro, a calibração

**UCS > 2. Importar a calibração**, arraste `Assets/UCS/calibracao/calibracao` para uma cena vazia e confira:

| Olhe | Tem de ser |
|---|---|
| o cubo | 1 × 1 × 1 metro |
| seta azul | aponta para +Z, a frente |
| seta vermelha | aponta para +X, a direita |
| seta verde | aponta para cima |
| os dois quadrados em cima do cubo | do mesmo laranja |

Quadrados diferentes: a cor do vértice chegou em outra curva. Tire a conversão `FastSRGBToLinear` de
`Runtime/Shaders/SurfaceForward.hlsl`. Qualquer outra diferença: pare e conserte antes de seguir.

## 3. Importar

| Quero | Como |
|---|---|
| tudo | **UCS > 3. Importar tudo** |
| uma peça ou uma categoria | **UCS > Escolher o que importar e montar…**: `viatura banca_jornal`, `veiculos` |
| só materiais, ou só sons | na mesma janela: `materiais`, `audio` |
| sem abrir o editor | a linha abaixo, na pasta do projeto |

```bash
Unity -batchmode -quit -projectPath . -executeMethod UCS.Ferramentas.Menu.ImportarTudo
```

- O relatório diz o que entrou e, com o ID, medida que não bate, nível de detalhe, colisão, osso ou material que falta.
  Recurso com erro não é dado como pronto: na próxima vez, ele é tentado de novo.
- Rodar de novo só refaz o que mudou no pacote.
- Cada material do pacote é refeito em `Assets/UCS/materiais`. Para mudar o visual de tudo, mude o sombreador. Para
  mudar uma coisa só, ponha um material seu na aba *Materials* do modelo: dura até a base mudar aquele modelo.

## 4. A cidade

**UCS > 4. Montar a cidade**. Para um pedaço só, a mesma janela de escolher: um ponto da base (x e z) e um raio.

- `Cenas/Cidade` tem o que se vê de longe: relevo, água, ruas, morro, prédios e as peças do tamanho de um. Cada quadrado
  de 128 m com o detalhe é uma cena em `Cenas/Celulas`, que o `CellStreamer` traz e devolve conforme a câmera anda.
- As distâncias são as da base, por nível de qualidade. Dois quadrados por vez, no máximo. Quando o Android avisa que a
  memória acabou, o alcance encolhe sozinho.
- Montar de novo refaz só o objeto `Gerado` de cada cena. O que você puser fora dele fica, e o relevo que você esculpir
  também: ele só é refeito quando muda na base.
- O que tem nome na base se acha pelo nome: `MapPlace.Find("desmanche:balanca")`. Só responde com o quadrado dele perto.
- Aperte Play: a câmera solta anda com teclado e mouse, controle ou toque.

## 5. No celular

1. **File > Build Profiles > Android > Switch Platform**.
2. **Project Settings > Player**: escreva a empresa e o nome do pacote (`com.suaempresa.ucs`). O nome do pacote é
   permanente na loja: escolha uma vez.
3. Aparelho com depuração USB ligada, cabo no computador, **Build And Run**.

Nada daqui precisa da Unity Cloud. Se ligar o projeto a ela, a 6.7 passa a mandar diagnósticos do jogo para a Unity, e
isso se declara na ficha da loja.

Para medir, com o jogo instalado:

```bash
adb shell am start -n com.suaempresa.ucs/com.unity3d.player.UnityPlayerGameActivity -e unity -teste-desempenho
```

São os sete lugares da base, com a mesma câmera. No fim o jogo fecha; traga o relatório e abra na base:

```bash
adb pull /sdcard/Android/data/com.suaempresa.ucs/files/desempenho
```

```bash
python3 tools/studio/ucs.py desempenho desempenho/<arquivo>.json
```

A meta de cada aparelho está em `data/performance/aparelhos.json`. O nível `Baixo (celular)` é o de fábrica no Android;
os outros são **Project Settings > Quality**. Meça sempre a versão instalada, nunca o editor. Para achar quem pesa:
*Development Build* com *Autoconnect Profiler*, e a janela **Profiler**; para memória, o pacote *Memory Profiler*.

## 6. Comandos e tela de toque

`Assets/UCS/UCS.inputactions` tem as ações da base, em cinco mapas. `geral` fica sempre ligado; dos outros, um por vez,
porque repetem teclas:

| Mapa | Quando |
|---|---|
| `a_pe` | andando |
| `volante` | dirigindo |
| `conversa` | fala e cinemática; o toque em qualquer lugar avança |
| `menu` | mapa, caderno e pausa |

```csharp
acoes.FindActionMap("geral").Enable();
acoes.FindActionMap("a_pe").Enable();
Vector2 andar = acoes["geral/move"].ReadValue<Vector2>();
bool pulou = acoes["a_pe/jump"].WasPressedThisFrame();
```

A tela de toque aperta essas mesmas ações: quem escreve a mecânica não precisa saber de onde veio o comando. Ela aparece
sozinha em aparelho com tela de toque; no computador, marque `always` no objeto `Toque`. O que o jogo diz a ela:

| Quero | Código |
|---|---|
| trocar os botões ao entrar no carro | `TouchControls.Current.SetMode("volante")` |
| mostrar o de atirar com a arma na mão | `TouchControls.Current.SetShown("fire", true)` |
| mudar o que está escrito | `TouchControls.Current.SetLabel("order", "ENCOSTAR")` |
| esconder numa cinemática | `TouchControls.Current.SetHidden(true)` |
| girar a câmera com o dedo | some `TouchControls.Current.TakeLook()` a cada quadro, em pontos, como o mouse |

- Lugar, tamanho e cor de cada botão vêm da base e, depois, são seus: edite `Assets/UCS/Toque/Toque.prefab`.
- Preparar de novo só acrescenta ação que a base ganhou. Tecla trocada na base não muda a sua: para voltar ao de
  fábrica, apague o arquivo e prepare de novo. Ação apagada volta.
- `PlayerInput` não é necessário. Se usar um, os três jeitos de jogar já estão no arquivo: `Teclado`, `Controle` e
  `Toque`.

## 7. Cada tecnologia e os nossos dados

| Tecnologia | O que já está pronto | O que falta fazer |
|---|---|---|
| **URP** | um ajuste por nível de qualidade; o sombreador `UCS/Surface`, com uma versão barata para o aparelho fraco | céu, chuva e pós-processamento, um *Volume* por nível |
| **Shader Graph** | nada: vem com a URP | água, vidro e efeitos, em materiais seus; comece por `materiais/agua`, que a montagem não refaz |
| **Cinemachine** | no manifesto | câmera do jogador (*Third Person Follow* e *Deoccluder*, com as medidas de `src/player`) e, com o pacote *Timeline*, os planos de `data/cinematics` |
| **Input System** | as ações e a tela de toque da seção 6 | ligar cada ação à mecânica; tela de trocar teclas |
| **AI Navigation** | no manifesto | um *NavMeshSurface* só, em `Cidade`, assado com os quadrados abertos: navmesh separada não emenda com a vizinha. Trânsito não usa: segue as faixas |
| **Addressables** | no manifesto e em `CellSources.cs`, desligado | os passos abaixo, quando o jogo passar do tamanho que a loja aceita ou um bairro for baixado depois |
| **Object pooling** | `PrefabPool`: guarda e devolve por modelo, e esvazia quando falta memória | usar em gente, carro e efeito, com os números de `perfis` |
| **Entities (ECS)** | nada, de propósito | só se a medição no aparelho mostrar que a gente em cena não cabe no quadro |
| **FMOD** | nada | *FMOD for Unity* 2.03; eventos com os nomes de `ucs recursos-fmod`. Até lá, os sons entram pelo importador |

**Addressables.** Hoje os quadrados vão dentro do aplicativo. Para irem em pacotes separados, que se possam baixar:

1. **Project Settings > Player > Scripting Define Symbols**: acrescente `UCS_ADDRESSABLES`.
2. **UCS > 4. Montar a cidade**: os quadrados saem da lista do jogo final.
3. **Window > Asset Management > Addressables > Groups**: crie um grupo *Packed Asset*, com *Bundle Packing Mode* em
   *Pack Separately*, e arraste para ele as cenas de `Cenas/Celulas`. As cenas, e não a pasta: pasta vira um pacote só.
   Não mude os endereços. O outro tipo, *Content Directory*, não serve: só guarda o que vai dentro do aplicativo.
4. Num segundo grupo do mesmo tipo, ponha o que as cenas usam: os modelos, as texturas e `materiais`, de `Assets/UCS`.
   Fora de um grupo, cada quadrado levaria a própria cópia, no aparelho e na memória. A janela *Addressables Report* diz
   o que ficou em dobro.
5. Para baixar de fora: *Build & Load Paths* em *Remote*, nos grupos e no catálogo, com *Build Remote Catalog* ligado.
6. Meça de novo. Quadrado que não vem é pedido outra vez a cada 10 s, e o Console diz qual.

As chamadas e os nomes foram conferidos com a referência da 4.2. Montar os pacotes, só com o editor.

**GPU Resident Drawer.** Junta sozinho as peças repetidas, e a cidade é feita delas; em troca, gasta memória. O
sombreador já aceita. Para experimentar em aparelho forte: *Instanced Drawing* no ajuste `URP_alto`, e
*BatchRendererGroup Variants* em *Keep All*, em **Project Settings > Graphics**. Meça antes e depois.

## 8. Claude trabalhando no projeto

A Unity tem um plugin oficial para o Claude Code, em beta, com os guias dela sobre cada parte da engine. Num terminal,
**na pasta deste projeto**:

```bash
claude plugin install unity@claude-plugins-official --scope project
```

Não instale na base do jogo: lá ele não ajuda, e pesa em toda conversa.

**Com o editor aberto**, quem deixa o Claude mexer nele é o comando `unity`, também da Unity, grátis e em beta.
Instale-o pela [página dele](https://docs.unity.com/en-us/unity-cli/use-unity-cli) e, na pasta deste projeto:

```bash
unity pipeline install
```

```bash
unity status --until-ready
```

O primeiro põe no projeto o pacote que faz a ligação; o segundo espera o editor responder. Daí em diante é só pedir ao
Claude. O MCP antigo da Unity, o do *AI Assistant*, foi aposentado: não instale.

**Com o editor fechado**, sem nada disso, o Claude já importa, monta e lê os relatórios pela linha da seção 3. Nos dois
casos, trabalhe com tudo gravado no Git antes.

## 9. Se der errado

| Sintoma | Veja |
|---|---|
| a Unity não acha um pacote ao abrir | **Package Manager**: instale a versão que ele oferece no lugar da que está em `Packages/manifest.json` |
| o menu **UCS** não aparece | o primeiro erro vermelho do Console: algum script não compilou |
| tudo cor-de-rosa | falta o passo 1 do menu, ou a URP não está em **Project Settings > Graphics** |
| placas e botões sem letra | **Window > TextMeshPro > Import TMP Essential Resources**, e monte de novo |
| nada responde ao teclado | **Player > Active Input Handling** em *Input System Package*, e reabra a Unity |
| a cidade para no meio, com um nome de cena no Console | a cena não está no Build Profile: monte de novo |
| o jogo fecha ao abrir e diz que uma cena está corrompida, mas no editor funciona | dois componentes no mesmo `.cs`. Cada `MonoBehaviour` mora sozinho, num arquivo com o nome dele |
| o jogo fecha sozinho no aparelho | `adb logcat -s Unity`; quase sempre é memória: compare com a meta do aparelho |

## 10. Os arquivos

| Arquivo | Papel |
|---|---|
| `Packages/manifest.json` | os pacotes da Unity e os módulos do motor que o nosso código usa |
| `Packages/com.ucs.recursos/Editor/` | o menu UCS: prepara o projeto, importa, confere e monta |
| `Packages/com.ucs.recursos/Runtime/` | o que vai no jogo: carregamento, toque, qualidade, estoque de objetos, medição |
| `Packages/com.ucs.recursos/Runtime/Shaders/` | o sombreador de tudo o que vem do pacote |
| `ensaio/` | a engine simulada. Fica na base do jogo: `ucs projeto` não a copia |

Grave no Git também os `.meta` que a Unity cria, inclusive os de `Packages/com.ucs.recursos`: é por eles que as cenas
acham os scripts.

Mudou um script? Na base: `python3 tools/studio/ucs.py projeto-ensaiar unity`.
