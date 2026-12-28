# UCS na Unreal

Projeto de partida da versão de PC. Traz a configuração e três scripts que leem o pacote feito pela base do jogo: um
importa e confere os recursos, outro monta a cidade. Não tem jogo dentro: jogador, missões e trânsito são a etapa UE-01.

**Nunca foi aberto na Unreal.** Os scripts rodam inteiros num editor simulado (`ensaio/`), com o pacote de verdade, e
cada nome da engine que eles usam foi conferido com a referência oficial da Epic, na 5.8 e na 5.9. A primeira importação
é o teste que falta, e por isso começa pela peça de calibração.

## 1. Preparar

Precisa de Windows 10 ou 11, placa de vídeo dedicada, Unreal Engine 5.8 (Epic Games Launcher) e Git LFS.

**5.8 ou 5.9?** A 5.9 saiu em 10/12/2026 e ainda não teve correção: fique na 5.8. Se na sua vez a 5.9.1 já existir,
comece direto nela: clique com o botão direito em `UCS.uproject`, *Switch Unreal Engine version*. Os scripts servem para
as duas. Depois de começar o jogo, não troque.

Na pasta da base do jogo:

```bash
python3 tools/studio/ucs.py recursos-exportar --engines unreal
```

```bash
python3 tools/studio/ucs.py recursos-mapa --engines unreal
```

```bash
python3 tools/studio/ucs.py projeto unreal D:/UCS_PC
```

O último cria o projeto e copia o pacote para `D:/UCS_PC/Recursos`. Rodar de novo atualiza o pacote e os scripts, e não
toca em mais nada: configuração, mapas e materiais são seus.

Abra `UCS.uproject`. A primeira abertura demora: a engine prepara os sombreadores.

## 2. Primeiro, a calibração

No editor: **Window > Output Log**, troque a caixa de comando para **Cmd** e digite:

```
py ucs_importar.py calibracao
```

Arraste `Content/UCS/calibracao/SM_calibracao` para um nível vazio e confira:

| Olhe | Tem de ser |
|---|---|
| o cubo | 100 × 100 × 100 unidades |
| seta azul | aponta para +X, a frente |
| seta vermelha | aponta para +Y, a direita |
| seta verde | aponta para cima |
| os dois quadrados em cima do cubo | do mesmo laranja |

Quadrados diferentes: a cor do vértice chegou em outra curva. Mude o expoente do nó *Power* em
`Content/UCS/materiais/M_UCS_Superficie` de 2,2 para 1. Qualquer outra diferença: pare e conserte antes de seguir.

## 3. Importar

| Quero | Comando |
|---|---|
| uma peça, para ver o caminho inteiro | `py ucs_importar.py banca_jornal viatura` |
| uma categoria | `py ucs_importar.py veiculos` · `personagens` · `objetos_urbanos` … |
| os sons | `py ucs_importar.py audio` |
| tudo | `py ucs_importar.py` |

- O relatório fica em `Saved/UCS/importacao.txt`: o que entrou, e, com o ID, medida que não bate, material que falta e
  colisão perdida. Recurso com erro não é dado como pronto.
- Rodar de novo só refaz o que mudou no pacote.
- Rode **dentro do editor**. Por linha de comando (`-run=pythonscript`) há relato de o importador travar.
- `M_UCS_Superficie` e `M_UCS_Vidro` nascem na primeira vez e passam a ser seus: melhore-os, e a cidade inteira muda.
  Cada `MI_` é refeito a partir do pacote.

## 4. O terreno

A Unreal não cria Landscape por script. É uma vez só, à mão:

1. `py ucs_mapa.py relevo` cria o material `M_UCS_Chao` e escreve no Output Log os números a digitar.
2. Monte a cidade (seção 5) para o mapa `L_Cidade` existir, e abra-o.
3. Modo **Landscape > Manage > New**, *Import from File*: o arquivo, a posição, a escala, o tamanho da seção e o número
   de componentes são os que o script escreveu.
4. Em *Layers*, crie uma camada *Weight-Blended* para cada nome e aponte a imagem dela.
5. Em **Sculpt > Visibility**, pinte os quadrados que o script lista como `Boca`: é por ali que a via entra no morro. O
   resto do paredão já vem na malha da célula. Sem isso, o Túnel da Pedra fica tampado nas duas pontas.

Se o terreno encaixou, a rua não afunda nem flutua. Confira na orla, no alto do morro e atravessando o túnel.

## 5. A cidade

```
py ucs_mapa.py --perto=-252,-205 --raio=150
```

monta um pedaço em volta de um ponto (x e z em metros, como na base). Sem os números, monta tudo.

- O mapa nasce com **World Partition**. A camada `base` (rua, morro, prédio de longe) e as peças do tamanho de um prédio
  (guindaste, navio, armazém) ficam sempre carregadas; o `detalhe` entra perto do jogador. Em **World Settings > World
  Partition Setup > Runtime Settings**, use *Cell Size* 12800 (128 m, a célula da base) e comece com *Loading Range*
  25600.
- O que se repete vira instância; o que tem nome vira ator, com a marca `ucs:<nome>`: é por ela que a missão acha a
  balança (`ucs:desmanche:balanca`) ou a viatura.
- Montar de novo refaz só os atores com a marca `ucs_mapa`. O que você pôs, a luz e o terreno ficam.
- `medir_<cena>` são as câmeras do teste de desempenho, no mesmo lugar que na base.

## 6. Medir

Com o mapa aberto e a câmera `medir_<cena>` na tela, em **Standalone Game**, nunca na janela do editor:

| Quero saber | Comando no console |
|---|---|
| quadro, jogo, desenho, placa | `stat unit` |
| o que pesa na placa | `stat gpu` |
| memória de textura | `stat streaming` |
| uma gravação para comparar | `csvprofile start` … `csvprofile stop` (sai em `Saved/Profiling/CSV`) |
| quem travou o quadro | Unreal Insights, com `-trace=default` |

A meta de cada computador está em `data/performance/aparelhos.json` da base. Comece por esta correspondência e ajuste
medindo:

| Classe | Perfil da base | `sg.` (Scalability) |
|---|---|---|
| `pc_minimo` | médio | 1 |
| `pc_recomendado` | alto | 2 |
| `pc_forte` | ultra | 3 |

No nível 1 a Epic mira o PC simples: ali o Lumen entra reduzido ou nem entra, conforme a versão. Olhe a sombra debaixo
dos carros e o interior das lojas antes de aceitar.

## 7. Cada tecnologia e os nossos dados

| Tecnologia | O que já está ligado | O que falta fazer |
|---|---|---|
| **Nanite** | o importador liga em tudo que é sólido; vidro fica de fora | arte nova pode vir detalhada: não faça níveis à mão |
| **Lumen** | luz indireta e reflexo, sombra virtual e TSR em `DefaultEngine.ini` | acender `Janelas` nos materiais conforme a hora |
| **World Partition** | o mapa nasce com ela | as duas medidas da seção 5 e, depois, *HLOD* para o morro |
| **PCG** | o plugin | grafo com *Surface Sampler* por camada do terreno: mato, pedra, folha. O que tem lugar certo vem do mapa, não daqui |
| **Chaos Vehicles** | o plugin; cada `SK_` tem um osso por peça e a frente em +X | um Blueprint por carro: ossos `roda_de`, `roda_dd`, `roda_te`, `roda_td`; `raio_da_roda` do `pacote.json`; massa, torque e marchas de `data/vehicles/modelos.json` |
| **Sequencer** | faz parte da engine | montar os planos de `data/cinematics`: cada um diz de onde para onde a câmera vai e quanto dura |
| **Behavior Tree** e **StateTree** | fazem parte da engine | árvore para suspeito e aliado em confronto; StateTree (plugin `GameplayStateTree`) para a rotina, quando a agenda dos moradores e as calçadas saírem da base (tarefa CP-01) |
| **Motion Matching** | nada | plugins `PoseSearch` e `Chooser`; animações do *Game Animation Sample*, da Epic, passadas para o nosso esqueleto pelo IK Retargeter (a coluna `cadeia` de `ossos` diz a cadeia de cada osso) |
| **MetaHuman** | nada | só para quem fala de perto; a altura é o campo `escala` do pacote |
| **Gameplay Ability System** | nada, de propósito | as regras do jogo já são dados. Volta à mesa se a carreira ganhar habilidades |
| **FMOD** | nada | *FMOD for Unreal* 2.04; eventos com os nomes de `ucs recursos-fmod`. Até lá, os sons entram pelo importador |

A Chaos Vehicles ainda é experimental na 5.8, e não inclina moto. Se o carro não bater com a tabela de comportamento da
base, o plano B é levar para C++ o cálculo de `src/vehicles`.

**Plugin só entra quando a tarefa que precisa dele começa.** No `UCS.uproject` estão os da importação, a PCG e a Chaos
Vehicles.

**Camadas de física.** O que a base separa por número, aqui é canal de colisão:

| Base | Unreal |
|---|---|
| 1 mundo | `WorldStatic` |
| 2 jogador, 4 gente | `Pawn` |
| 8 veículos | `Vehicle` |
| 16 interação | canal de traço `Interacao`, criado em `DefaultEngine.ini` |
| 32 objetos soltos | `PhysicsBody` |
| 64 trânsito andando | canal de objeto `Transito`, criado em `DefaultEngine.ini` |

## 8. Claude dentro do editor

A Unreal traz um servidor MCP da própria Epic, experimental, e a Epic publica um plugin que ensina o Claude a usá-lo.

1. Num terminal, na pasta do projeto, o plugin (vale só para este projeto):

   ```bash
   claude plugin install unreal-engine-skills-for-claude-code@claude-plugins-official --scope project
   ```

2. No editor, **Edit > Plugins**: ligue *All Toolsets*, à mão nas duas versões, e reinicie. O *Unreal MCP* já vem
   ligado na 5.9; na 5.8, ligue também.
3. Na 5.9 o servidor sobe junto com o editor. Na 5.8, no console, com o projeto aberto:
   `ModelContextProtocol.StartServer`. Quem manda nisso é *Auto Start Server*, em *Editor Preferences*: grupo *Agentic
   Workflows* na 5.9, *General* na 5.8, item *Model Context Protocol*.
4. Abra o Claude Code na pasta do projeto. O `.mcp.json` daqui já aponta para `http://127.0.0.1:8000/mcp`; na primeira
   vez ele pergunta se pode usar. Mudou a porta? `ModelContextProtocol.GenerateClientConfig ClaudeCode`, no console,
   refaz o arquivo.
5. Confira, na base do jogo, se está ligado e com que permissão:

   ```bash
   python3 tools/studio/ucs.py ferramentas --mcp --pasta D:/UCS_PC
   ```

Só funciona com o editor aberto **no mesmo computador** do Claude Code, e o servidor não tem senha: não abra essa porta
na rede. Trabalhe com tudo gravado no Git antes: ele muda o projeto de verdade. Comece por uma ordem que só lê, como
listar o que há no nível. Peça uma coisa por vez: com cinco minutos sem resposta o Claude Code desiste da ordem, e o
editor pode seguir nela. Importar tudo e montar a cidade continuam sendo pelos scripts.

O Claude pergunta antes de cada uso. Pode liberar as que só mostram o que existe, em `.claude/settings.json`, na pasta
do projeto. A última é da 5.8; as duas do meio, da 5.9:

```json
{
  "permissions": {
    "allow": [
      "mcp__unreal-mcp__list_toolsets",
      "mcp__unreal-mcp__describe_toolsets",
      "mcp__unreal-mcp__describe_tools",
      "mcp__unreal-mcp__describe_toolset"
    ]
  }
}
```

**Não libere `call_tool`.** Todo o resto passa por ela, inclusive apagar e rodar código Python dentro do editor.

**Fab pela conversa (experimental, 5.9).** O Claude pode procurar na loja, baixar item grátis e instalar o que você já
comprou, sem sair do editor. Aceitar uma licença é decisão sua: peça para ver a licença e o preço antes de cada item. O
que for só da Unreal fica no projeto dela. O que também for à Unity tem de ser *Standard* e entra pela base, com ficha.

## 9. Se der errado

| Sintoma | Veja |
|---|---|
| `py` não existe | *Edit > Plugins*, *Python Editor Script Plugin* |
| nenhum `SK_` nem `A_` entra | o FBX precisa passar pelo Interchange: `Interchange.FeatureFlags.Import.FBX 1` no console |
| "esta versão da engine recusou a opção" | a opção mudou de nome; o relatório diz qual, e a pergunta à referência da Epic (seção 10) diz o que há no lugar. O recurso pode ter entrado certo: quem decide é a conferência |
| peça com material cinza | o relatório diz o lugar sem material; `py ucs_importar.py materiais` refaz todos |
| peça que se atravessa | *Show > Simple Collision*; o relatório diz quando a colisão não veio |

## 10. Os arquivos

| Arquivo | Papel |
|---|---|
| `UCS.uproject`, `Config/` | versão da engine, plugins, renderização e canais de colisão |
| `Content/Python/ucs_pacote.py` | lê o pacote e planeja o mapa; não usa nada da Unreal |
| `Content/Python/ucs_importar.py` | importa, monta os materiais e confere |
| `Content/Python/ucs_mapa.py` | monta a cidade |
| `ensaio/` | o editor simulado e a pergunta à referência da Epic. Fica na base do jogo: `ucs projeto` não o copia |

Mudou um script? Na base:

```bash
python3 tools/studio/ucs.py projeto-ensaiar unreal
```

Vai trocar a versão da engine? Antes, pergunte à referência oficial se tudo o que os scripts, os plugins e o
`DefaultEngine.ini` usam existe na nova. Ele lê o site da Epic e lista o que mudou de nome ou foi aposentado:

```bash
python3 tools/studio/ucs.py projeto-ensaiar unreal --documentacao 5.9
```
