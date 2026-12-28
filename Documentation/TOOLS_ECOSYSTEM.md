# Ecossistema de ferramentas

Que ferramentas de fora servem ao UCS, quanto custam, com que licença, o que cada uma dá e o que limita, e como entram
sem mexer no que já funciona. O registro é [registry/tools.json](registry/tools.json); as tabelas daqui saem dele.

```bash
python3 tools/studio/ucs.py ferramentas
```

diz o que há na sua máquina. `ferramentas <id>` abre a ficha de uma, com as fontes, e `ferramentas --para <assunto>` diz
qual usar para um trabalho. No Claude Code, quem escolhe, liga e testa com você é a Skill `/game-tools-integrator`.

## 1. O que existe hoje

Inspeção de 26/12/2026, na máquina de desenvolvimento (Linux na nuvem, sem placa de vídeo) e no repositório.

| O quê | Encontrado |
|---|---|
| Godot | 4.8 estável, com o jogo inteiro |
| Unreal Engine | nenhum projeto e nenhum editor. Adotada: 5.8, com um [projeto de partida](../engines/unreal/README.md) feito depois da inspeção |
| Unity | nenhum projeto e nenhum editor. Adotada: 6.7 LTS, com um [projeto de partida](../engines/unity/README.md) feito depois da inspeção |
| Plugins | nenhum, em nenhuma engine |
| Dependências do jogo | nenhuma: só a fonte Barlow vem de fora |
| Dependências do estúdio | Python 3.9 ou mais novo e git; ffmpeg para refazer os sons |
| Blender, FMOD Studio, Substance, Houdini, QGIS, Gaea | não instalados. O Blender entrou depois, sem janela, com `ucs instalar-pipeline` |
| MCPs ligados ao Claude Code nesta pasta | nenhum |

### O que já existe e fica

Nenhuma ferramenta substitui um sistema pronto. Onde há coisa parecida, o motivo de ficar com o nosso:

| O jogo já tem | Ferramenta parecida | Por que fica o nosso |
|---|---|---|
| Relevo calculado, com altura exata e testada (`src/world/layout/terrain_field.gd`) | Terrain3D | ruas, casas e escadarias nascem da mesma conta; trocar mexeria no mapa inteiro |
| Céu, seis climas e relógio de 24 horas (`src/world/environment/`) | Sky3D | além de pronto, o nome `TimeOfDay` é o mesmo nos dois, e o jogo deixa de compilar |
| Falas, escolhas e missões em JSON (`data/dialogues/`, `data/missions/`) | Dialogue Manager | o JSON serve às três engines, e o nome `DialogueManager` é o mesmo nos dois |
| Pedestre, motorista, parceiro e suspeito (`src/npc/`, `src/traffic/`, `src/combat/`) | LimboAI | lógica própria, medida e coberta por teste |
| Câmera de ombro, mira, carro, moto e cinemática (`src/player/camera_rig.gd`) | Phantom Camera | já faz tudo isso |
| Sons com receita e mistura (`src/audio/`, `tools/audio/gen_audio.py`) | FMOD | funciona, e o arquivo de som atravessa para as outras engines |
| Gerador da cidade (`src/world/`) | Houdini, PCG da Unreal | é determinístico e testado; as outras engines recebem o resultado |

### O que dá para reaproveitar nas outras versões

Conteúdo em `data/`, IDs e números do [registro](README.md#o-registro), sons, adesivos, perfis de qualidade e a forma
dos modelos. O que atravessa e o que fica: [As três versões](CROSS_PLATFORM.md#2-o-que-atravessa-e-o-que-não).

### Problemas que pesam na escolha

1. **Não havia modelo em arquivo.** Carro, gente, prédio e poste nascem no código, com o material escrito nos vértices:
   a Unreal e a Unity começariam do zero. Resolvido com a [esteira de recursos](ASSET_PIPELINE.md).
2. **Sombreador não atravessa.** O que é cor calculada na Godot vira textura ou material novo em cada engine.
3. **Dois nomes em conflito** com plugins da Godot: `TimeOfDay` e `DialogueManager`. Plugin se prova fora do jogo, no
   [laboratório](#o-laboratório-da-godot).
4. **Desempenho se vê, mas não se guarda.** O painel da tecla F3 mostra os números do instante; não havia relatório para
   comparar aparelhos nem metas escritas. Resolvido com o
   [teste de desempenho](TESTING_GUIDE.md#o-teste-de-desempenho-em-qualquer-aparelho).
5. **Nenhuma medida em placa de vídeo, Windows ou celular de verdade.** Toda conta de quadros feita aqui é de
   processador.

## 2. A matriz

**sim:** roda dentro da engine. **arquivo:** entra pelo que ela exporta. **terceiros:** ligação não oficial. **—:** não
serve. As situações são *testada* (rodou aqui), *preparada* (tudo pronto deste lado) e *avaliada* (só estudada).

### Comuns às três versões

<!-- gerado: ferramentas_matriz base -->
| Ferramenta | Godot | Unreal | Unity | Versão | Custo | Licença | Classe | Situação |
|---|---|---|---|---|---|---|---|---|
| Godot | sim | — | — | 4.8 | grátis | MIT | essencial | testada |
| glTF 2.0 e o validador da Khronos | sim | sim | sim | validador 2.0.0-dev.3.10 | grátis | Apache-2.0 | essencial | testada |
| FFmpeg | arquivo | arquivo | arquivo | 6.1 ou mais novo | grátis | LGPL ou GPL, conforme a compilação | essencial | testada |
| Git LFS | sim | sim | sim | 3.4 ou mais novo | grátis até 10 GiB guardados e 10 GiB baixados por mês no GitHub | MIT | recomendada | preparada |
<!-- fim -->

### Godot, o protótipo

<!-- gerado: ferramentas_matriz godot -->
| Ferramenta | Godot | Unreal | Unity | Versão | Custo | Licença | Classe | Situação |
|---|---|---|---|---|---|---|---|---|
| Terrain3D | sim | — | — | 1.1.0 | grátis | MIT | opcional | testada |
| LimboAI | sim | — | — | 1.9.0 | grátis | MIT | opcional | testada |
| Phantom Camera | sim | — | — | 0.12.1.1 | grátis | MIT | opcional | testada |
| Dialogue Manager | sim | — | — | 4.3.0 | grátis | MIT | opcional | testada |
| FMOD GDExtension | terceiros | — | — | 6.1.0-4.5.0 | a do FMOD Studio | MIT na ligação; FMOD é da Firelight | experimental | testada |
| Sky3D | sim | — | — | 2.1.0 | grátis | MIT | experimental | testada |
<!-- fim -->

### Unreal Engine, a versão de PC

<!-- gerado: ferramentas_matriz unreal -->
| Ferramenta | Godot | Unreal | Unity | Versão | Custo | Licença | Classe | Situação |
|---|---|---|---|---|---|---|---|---|
| Unreal Engine | — | sim | — | 5.8 | grátis até US$ 1 milhão de receita por jogo; depois, 5% (há programas que reduzem) | contrato da Epic (EULA), mudado em 10/12/2026: agente de IA pode usar a engine por você, e quem responde é você | essencial | preparada |
| Nanite | — | sim | — | da 5.8 | incluído | a da Unreal | essencial | preparada |
| Lumen | — | sim | — | da 5.8 | incluído | a da Unreal | essencial | preparada |
| PCG Framework | — | sim | — | pronto para produção desde a 5.7 | incluído | a da Unreal | essencial | preparada |
| World Partition | — | sim | — | da 5.8 | incluído | a da Unreal | essencial | preparada |
| Chaos Vehicles | — | sim | — | da 5.8 (a Epic ainda o marca como experimental) | incluído | a da Unreal | essencial | preparada |
| Sequencer | — | sim | — | da 5.8 | incluído | a da Unreal | essencial | avaliada |
| MetaHuman | — | sim | — | da 5.8 | grátis até US$ 1 milhão de receita | MetaHuman (serve em qualquer engine, conforme a página da Epic) | recomendada | avaliada |
| Motion Matching | — | sim | — | pronto para produção desde a 5.4 | incluído; o exemplo da Epic traz as animações | a da Unreal (as animações do exemplo só valem nela) | recomendada | avaliada |
| Behavior Trees e State Tree | — | sim | — | da 5.8 | incluído | a da Unreal | recomendada | avaliada |
| FMOD para Unreal | — | sim | — | 2.04, que aceita a 5.8 (a 5.9, ainda não) | a do FMOD Studio | a do FMOD Studio | recomendada | avaliada |
| Gameplay Ability System | — | sim | — | da 5.8 | incluído | a da Unreal | opcional | avaliada |
<!-- fim -->

### Unity, a versão de celular

<!-- gerado: ferramentas_matriz unity -->
| Ferramenta | Godot | Unreal | Unity | Versão | Custo | Licença | Classe | Situação |
|---|---|---|---|---|---|---|---|---|
| Unity | — | — | sim | 6.7 LTS (6000.7) | Personal grátis até US$ 200 mil por ano; Pro por volta de US$ 2.310 por pessoa ao ano | contrato da Unity | essencial | preparada |
| Universal Render Pipeline | — | — | sim | 17.7 (com a 6.7) | incluído | Unity Companion | essencial | preparada |
| Cinemachine | — | — | sim | 6.7 (linha 3, vem com o editor) | grátis | Unity Companion | essencial | preparada |
| Input System | — | — | sim | 6.7 (vem com o editor) | incluído | Unity Companion | essencial | preparada |
| Object Pooling | — | — | sim | UnityEngine.Pool, da própria engine | incluído | a da Unity | essencial | preparada |
| Shader Graph | — | — | sim | 17.7 (com a 6.7) | incluído | Unity Companion | recomendada | preparada |
| AI Navigation | — | — | sim | 2.0.17 | incluído | Unity Companion | recomendada | preparada |
| Addressables | — | — | sim | 4.2.0 | incluído | Unity Companion | recomendada | preparada |
| FMOD para Unity | — | — | sim | 2.03.16 | a do FMOD Studio | a do FMOD Studio | recomendada | avaliada |
| Unity glTFast | — | — | sim | 6.21.0 | grátis | Apache-2.0 | opcional | avaliada |
| Entities (ECS) | — | — | sim | 6.7 | incluído | Unity Companion | experimental | avaliada |
<!-- fim -->

### Programas e serviços de fora

<!-- gerado: ferramentas_matriz externa -->
| Ferramenta | Godot | Unreal | Unity | Versão | Custo | Licença | Classe | Situação |
|---|---|---|---|---|---|---|---|---|
| Blender | arquivo | arquivo | arquivo | 5.1 ou mais novo (aqui: 5.3.1) | grátis | GPL (o que você faz nele é seu) | essencial | testada |
| FMOD Studio | terceiros | sim | sim | 2.03 (a 2.04 chegou para a Unreal) | grátis com receita até US$ 200 mil por ano e orçamento até US$ 600 mil; acima, por jogo | contrato da Firelight; logotipo nos créditos | recomendada | preparada |
| Fab (com Megascans) | arquivo | sim | arquivo | — | há grátis e pago; confira cada item | Fab Standard (qualquer engine) ou só Unreal, conforme o item | recomendada | preparada |
| Mixamo | arquivo | arquivo | arquivo | serviço na internet | grátis com conta Adobe | livre no jogo; é proibido repassar o arquivo solto ou usar para treinar IA | recomendada | preparada |
| Substance 3D Painter | arquivo | arquivo | arquivo | 2026 | por volta de US$ 200 na Steam, ou assinatura | contrato da Adobe | opcional | preparada |
| Houdini | arquivo | sim | sim | — | Indie por volta de US$ 300 por ano, com receita até US$ 100 mil; Apprentice grátis não serve para vender | contrato da SideFX | opcional | preparada |
| QGIS | arquivo | — | — | 3.34 ou mais novo | grátis | GPL | opcional | testada |
| OpenStreetMap | — | — | — | — | grátis | ODbL (crédito, e a base derivada tem de ser publicada) | opcional | avaliada |
| Gaea | arquivo | arquivo | arquivo | 2.3 | Indie US$ 99, com receita até US$ 100 mil; a grátis não serve para vender | contrato da QuadSpinner | opcional | preparada |
| Cesium | — | sim | sim | — | plugin grátis; os mapas vêm do ion, grátis para avaliar e US$ 149 por mês comercial | Apache-2.0 no plugin | experimental | avaliada |
<!-- fim -->

### Integrações com o Claude Code

<!-- gerado: ferramentas_matriz mcp -->
| Ferramenta | Godot | Unreal | Unity | Versão | Custo | Licença | Classe | Situação |
|---|---|---|---|---|---|---|---|---|
| Plugin da Unity para o Claude Code | — | — | sim | oficial, 0.1 (beta) | grátis | Unity Companion | recomendada | preparada |
| Blender MCP (Blender Lab) | — | — | — | oficial; pede Blender 5.1 ou mais novo | grátis | a confirmar na página do projeto | opcional | avaliada |
| MCP para Godot | terceiros | — | — | não há oficial, só da comunidade | grátis | varia (MIT no mais usado) | opcional | avaliada |
| Unreal MCP e o plugin da Epic | — | sim | — | oficial, da 5.8 em diante (experimental); já ligado na 5.9; plugin 3.1 | incluído | a da Unreal; o plugin é MIT | experimental | preparada |
| MCP para Houdini, Substance, Cesium, QGIS e FMOD | — | — | — | só da comunidade, ou nenhum | — | varia | experimental | avaliada |
<!-- fim -->

## 3. O que cada uma dá e o que limita

### Comuns às três versões

<!-- gerado: ferramentas_proveito base -->
| Ferramenta | O que dá ao UCS | O que limita | O que já foi provado |
|---|---|---|---|
| Godot | É a base jogável: regra, missão e mapa nascem e são provados aqui. | Os arquivos dela não abrem na Unreal nem na Unity: o que atravessa é dado, imagem, som e modelo. | Bateria de testes inteira, com o binário oficial. |
| glTF 2.0 e o validador da Khronos | Um formato de modelo que as três engines leem; o validador acha o erro antes da engine. | Sombreador próprio não vai junto: vão a forma, a cor e o nome do material. | Todo modelo exportado passa por ele, com zero erro. |
| FFmpeg | Converte cada som para o formato da engine e mede volume e pico. | É ferramenta de produção: não vai dentro do jogo. | Conversão e medição dos sons do jogo. |
| Git LFS | Guarda .blend, texturas grandes e WAV sem inchar o repositório. | Passou da cota, o GitHub cobra por GiB ou bloqueia. Hoje não há arquivo que precise dele. | Regras prontas em `library/.gitattributes`; ensaiado num repositório local. |
<!-- fim -->

### Godot

<!-- gerado: ferramentas_proveito godot -->
| Ferramenta | O que dá ao UCS | O que limita | O que já foi provado |
|---|---|---|---|
| Terrain3D | Terreno enorme pintado à mão: útil para ensaiar a serra e a floresta. | O relevo do jogo já é exato e testado; trocá-lo mexeria no mapa inteiro. Fechou sozinha com Vulkan por programa: prove numa placa de verdade. | Laboratório: o relevo do jogo, com 2 km de lado, entra em menos de um segundo, com a altura certa (95% dos pontos a menos de 3 cm) e chão firme. |
| LimboAI | Árvores de comportamento e estados com editor: ensaia aqui o que vai virar Behavior Tree na Unreal. | Gente e trânsito do jogo já têm lógica própria e testada. Não entra no jogo sem motivo. | Laboratório: árvore e máquina de estados certas; 300 pessoas decidindo custam menos de 1 ms por quadro. |
| Phantom Camera | Parente da Cinemachine: bom para ensaiar enquadramentos antes de levar para a Unity. | A câmera do jogo já faz ombro, mira, carro, moto e cinemática. | Laboratório: segue o alvo, chega perto quando há parede atrás e troca de plano por prioridade. |
| Dialogue Manager | Escrever falas em texto corrido, com condições. | Usa o mesmo nome (`DialogueManager`) do nosso: não pode ser ligado no jogo. E o nosso JSON já serve às três engines. | Laboratório: conversa com escolha condicional, e o nosso ID de fala chega inteiro. |
| FMOD GDExtension | Permitiria ouvir o projeto do FMOD já no protótipo. | Feito para a Godot 4.5, com 243 MB. Trocar o som do jogo por ele não traz nada hoje. | Laboratório: abre na 4.8, lê 4 bancos de exemplo e toca o motor variando o giro, sem placa de som. |
| Sky3D | Céu com sol, lua e estrelas pronto. | Traz uma classe `TimeOfDay`, nome que o jogo já usa: na segunda vez que o projeto abre com ele, 18 scripts deixam de compilar. O jogo já tem céu, clima e relógio. | Laboratório: sol, fim de tarde e noite certos; numa cópia do jogo, quebra a compilação. |
<!-- fim -->

### Unreal Engine

<!-- gerado: ferramentas_proveito unreal -->
| Ferramenta | O que dá ao UCS | O que limita | O que já foi provado |
|---|---|---|---|
| Unreal Engine | Versão de PC: mundo aberto, luz e personagens no nível mais alto disponível. | Precisa de Windows com placa de vídeo dedicada e bastante disco. A 5.9 saiu em 10/12/2026 e ainda não teve correção: comece nela só se a 5.9.1 já existir. Depois de começar, não troque. | Projeto-modelo, importador e montador da cidade em `engines/unreal`, ensaiados por inteiro num editor simulado, com cada nome conferido na referência da Epic, da 5.8 e da 5.9; nunca abertos na Unreal. |
| Nanite | Malha detalhada sem fazer níveis de detalhe à mão. | Não serve para vidro. As malhas de hoje são leves: o ganho vem com a arte nova. | O importador liga a Nanite em tudo que é sólido e separa o vidro; falta ver na engine. |
| Lumen | Luz indireta que muda com a hora: combina com o relógio de 24 h e as luzes da sirene. | Pesado em placa simples: os perfis Baixo e Médio usam a versão reduzida ou desligam. | Ligado na configuração do projeto-modelo; falta acender as janelas e medir. |
| PCG Framework | Espalha mato, pedra e folha pelo terreno, e ajuda a encher bairro novo. | O que tem lugar certo (poste, árvore, placa) já vem no mapa: posto por ela, sairia em dobro. | Plugin ligado no projeto-modelo e camadas do terreno prontas para o grafo, que se faz no editor. |
| World Partition | Carrega o mapa por pedaços, como o nosso carregador de células de 128 m. | Pede um mapa novo já criado assim; converter depois dá trabalho. | O montador cria o mapa já com ela e separa o que fica sempre carregado do que entra perto; falta rodar na engine. |
| Chaos Vehicles | Física de carro de fábrica; recebe a massa, o motor e as marchas de `data/vehicles/modelos.json`. | Não faz moto que inclina. Se não bater com os números do jogo, o plano B é levar o nosso cálculo. | Ligado no projeto-modelo; cada veículo sai com um osso por peça e a frente certa. Falta dirigir. |
| Sequencer | Edita e grava as cinemáticas com câmera, corte e fala. | As nossas estão em JSON: um script precisa montar as sequências. | Só avaliado: as cinemáticas já são dados em JSON, com câmera, corte e fala; falta o montador. |
| MetaHuman | Rosto realista para as personagens da história. | Pesado: só para quem fala de perto. Leia a licença antes de levar para a Unity. | Só avaliado: precisa do editor. |
| Motion Matching | Ventura anda, corre e para com peso de gente. | Depende de um banco grande de animações; as da Godot são calculadas e não servem de banco. | Só avaliado: precisa do editor. |
| Behavior Trees e State Tree | Árvore para suspeito e aliado em confronto; State Tree para a rotina, que já é uma lista de estados. | São duas ferramentas: escolha uma por tipo de gente e não misture. | Só avaliado; o LimboAI permite ensaiar a árvore na Godot. |
| FMOD para Unreal | Toca na Unreal o mesmo projeto de som da Unity. | Até haver projeto de som, o MetaSounds da Unreal resolve de graça. | Só avaliado: precisa do editor. |
| Gameplay Ability System | Habilidades, efeitos e tempo de recarga prontos, bons para jogo em rede. | O UCS é de um jogador e as regras já estão em dados: hoje seria uma camada a mais. Dele, só as etiquetas (Gameplay Tags). | Só avaliado. Volta à mesa se a carreira ganhar habilidades ativas. |
<!-- fim -->

### Unity

<!-- gerado: ferramentas_proveito unity -->
| Ferramenta | O que dá ao UCS | O que limita | O que já foi provado |
|---|---|---|---|
| Unity | Versão de celular: ferramenta madura para Android, com dois anos de suporte. | A Unity 7 está em beta e sai em 2027: comece e termine o jogo na 6.7. | Projeto-modelo, importador e montador da cidade em `engines/unity`, ensaiados por inteiro numa engine simulada; nunca abertos na Unity. |
| Universal Render Pipeline | É o caminho de imagem feito para celular. | Luz e sombra são simples perto da Unreal: a cor do material e a luz da cena fazem o trabalho. | Um ajuste por perfil da base e um sombreador próprio, que compila para Direct3D e Vulkan; falta medir no aparelho. |
| Cinemachine | Câmera de ombro, de carro e de cinemática sem escrever colisão nem tremor. | A nossa câmera tem regras próprias (mira, moto que inclina): copie os números, não o código. | No manifesto do projeto-modelo; falta criar as câmeras. |
| Input System | Toque, controle e teclado na mesma lista de ações, como na Godot. | Tecla que mudar na base não muda o arquivo que já existe na Unity: ele passa a ser de quem trabalha lá. | As ações e a tela de toque da base nascem prontas no projeto-modelo, ensaiadas em cinco formatos de tela. |
| Object Pooling | Reaproveita gente, carro e efeito em vez de criar e apagar: sem engasgo de memória. | É um hábito, não um pacote: vale para tudo que aparece e some. | Pronto no projeto-modelo (`PrefabPool`), com limite por modelo e limpeza quando falta memória. |
| Shader Graph | Água, chuva, vidro e efeitos novos sem escrever código de placa. | Cada variação custa memória no celular: poucos sombreadores, com nome fixo. | Vem com a URP. O que sai da base usa um sombreador escrito à mão; falta criar os efeitos. |
| AI Navigation | Malha de caminhos para perseguição a pé e confronto. | Pedestre e trânsito já andam por linhas e faixas próprias, que vão como dado: não precisam dela. | No manifesto do projeto-modelo; falta gerar a malha. |
| Addressables | Tira do aplicativo o que não cabe na loja e deixa baixar um bairro depois. | Pede servidor e controle de versão do que se baixa. O carregamento por quadrado já funciona sem ele. | No manifesto e no código do carregador, desligado. Chamadas conferidas com a referência da 4.2, e ensaiadas só numa engine simulada. |
| FMOD para Unity | Toca na Unity o mesmo projeto de som da Unreal. | Liga na memória do celular: use bancos por bairro. | Só avaliado: precisa do editor. |
| Unity glTFast | Abre .glb dentro da Unity, até com o jogo rodando. | O caminho do UCS é FBX, que já chega com os níveis de detalhe montados. Só compensa para carregar modelo de fora em tempo de jogo. | Só avaliado; fica fora do projeto-modelo. |
| Entities (ECS) | Milhares de objetos iguais por quadro. | Muda o jeito de escrever o jogo inteiro. O perfil de celular tem dezenas de pessoas e carros, não milhares. | Sem necessidade comprovada. Só entra se, com reaproveitamento e Jobs, multidão e trânsito passarem de 4 ms no aparelho. |
<!-- fim -->

### Programas e serviços

<!-- gerado: ferramentas_proveito externa -->
| Ferramenta | O que dá ao UCS | O que limita | O que já foi provado |
|---|---|---|---|
| Blender | O centro do pipeline: abre a fonte, confere, faz níveis de detalhe e colisão e exporta para cada engine. | Sem janela aqui na nuvem: modelagem à mão é no seu computador. | Módulo oficial `bpy`: converte todos os modelos, esqueletos e movimentos e monta um pedaço da cidade igual ao do jogo. |
| FMOD Studio | Um projeto de som só para Unreal e Unity, com mistura feita por quem entende de som. | O jogo já tem som funcionando: só compensa com alguém cuidando disso. | Os sons já saem em WAV com a tabela de eventos; o programa não roda aqui. |
| Fab (com Megascans) | Pedra, asfalto e vegetação escaneados, de qualidade para a Unreal. | Item marcado só para Unreal não pode ir para a Unity. Não publique o arquivo-fonte. Baixar pela conversa é experimental, só na 5.9, e a licença quem aceita é você. | FBX, glTF e a regra da licença já entram na esteira; nenhum item da loja passou por ela, porque precisa da sua conta. |
| Mixamo | Animações de gente em FBX, prontas para a versão de celular. | O arquivo não pode ficar em repositório público. Sem animação policial: complemente à mão. | O conversor troca os ossos dele pelos nossos, provado com um esqueleto de mesmo formato; nenhum arquivo do Mixamo foi baixado. |
| Substance 3D Painter | Pintura de textura realista em cima do modelo. | Pago. Material Maker (grátis) ou o próprio Blender cobrem o começo. | O conversor de texturas aceita os nomes que ele exporta; o programa não foi aberto. |
| Houdini | Construção e destruição procedurais de alto nível. | Curva longa, e o jogo já tem gerador de cidade próprio. | Malha e relevo entram pelo caminho dos outros programas; nenhum arquivo do Houdini passou por ele. |
| QGIS | Ver, medir e planejar o mapa do jogo em camadas, com régua de verdade. | Planeja, não gera: a mudança volta à mão para o JSON do mapa. | Relevo e camadas do mapa abertos no QGIS 3.34, no lugar e em metros; ponto, rua e quadra desenhados nele voltam em coordenadas do jogo. |
| OpenStreetMap | Entender como uma rua, um morro ou um porto do Rio se organiza. | Só como referência: a cidade é fictícia, e dado copiado traria obrigação de licença para o mapa. | Só avaliado. A conferência recusa recurso com licença ODbL no jogo. |
| Gaea | Montanha e erosão bonitas para o horizonte. | Só Windows. Vale para o fundo do mapa, não para a rua. | Relevo de fora, em 16 bits, já entra na esteira e se costura com a cidade; provado com relevo de exemplo, não com arquivo da Gaea. |
| Cesium | O planeta real dentro da engine. | O UCS é uma cidade fictícia e tem de rodar sem internet: não há uso no jogo. | Só avaliado, e sem uso previsto. |
<!-- fim -->

### Claude Code

<!-- gerado: ferramentas_proveito mcp -->
| Ferramenta | O que dá ao UCS | O que limita | O que já foi provado |
|---|---|---|---|
| Plugin da Unity para o Claude Code | Os guias da própria Unity e o comando `unity`, que abre, testa e monta o projeto e mexe no editor aberto. | Instale só no projeto da Unity: em toda conversa ele manda ler os guias dela. O MCP antigo, do *AI Assistant*, foi aposentado. | Plugin lido por inteiro e instalado numa pasta vazia, pelo catálogo oficial. O comando `unity` não foi rodado aqui. |
| Blender MCP (Blender Lab) | O Claude mexe na cena aberta no Blender. | Roda código no seu Blender: use numa cópia do arquivo. O pipeline não depende dele. | Só avaliado: aqui o Claude já usa o Blender por script, que é mais repetível. |
| MCP para Godot | Abrir cena e rodar o projeto pelo Claude. | Tudo que eles fazem o `ucs` já faz, com fila, testes e registro. | Sem necessidade: não instalado. |
| Unreal MCP e o plugin da Epic | O Claude cria e muda coisas no editor aberto. | Só com o editor aberto na mesma máquina do Claude, e sem senha: não exponha a porta. Ele roda qualquer Python dentro do editor: grave no Git antes e não desligue as perguntas de permissão. Chamada que passa de uns dois minutos fica sem resposta. | O plugin instala pelo catálogo oficial. O Claude Code leu o `.mcp.json` do projeto-modelo, usou um servidor de mentira na porta dele e foi barrado na ferramenta sem permissão; nenhum editor aqui para responder. |
| MCP para Houdini, Substance, Cesium, QGIS e FMOD | Nenhum que justifique o risco. | Não achei oficial para nenhum dos cinco. Há feitos por terceiros, como um para FMOD Studio: rodam código na sua máquina, e não foram baixados nem avaliados. | Não instalados. O caminho aqui é por arquivo. |
<!-- fim -->

## 4. A classificação

<!-- gerado: ferramentas_classes -->
| Classe | Quer dizer | Quais |
|---|---|---|
| **essencial** (16) | sem ela a versão não existe, ou o conteúdo não chega às três engines | Godot, glTF 2.0 e o validador da Khronos, FFmpeg, Unreal Engine, Nanite, Lumen, PCG Framework, World Partition, Chaos Vehicles, Sequencer, Unity, Universal Render Pipeline, Cinemachine, Input System, Object Pooling, Blender |
| **recomendada** (13) | vale o custo quando a versão dela começar | Git LFS, MetaHuman, Motion Matching, Behavior Trees e State Tree, FMOD para Unreal, Shader Graph, AI Navigation, Addressables, FMOD para Unity, FMOD Studio, Fab (com Megascans), Mixamo, Plugin da Unity para o Claude Code |
| **opcional** (13) | boa, mas o UCS vive sem ela; entra com um motivo escrito | Terrain3D, LimboAI, Phantom Camera, Dialogue Manager, Gameplay Ability System, Unity glTFast, Substance 3D Painter, Houdini, QGIS, OpenStreetMap, Gaea, Blender MCP (Blender Lab), MCP para Godot |
| **experimental** (6) | instável, sem uso comprovado ou em conflito com o que existe: só fora do jogo | FMOD GDExtension, Sky3D, Entities (ECS), Cesium, Unreal MCP e o plugin da Epic, MCP para Houdini, Substance, Cesium, QGIS e FMOD |
<!-- fim -->

**Para começar, o custo é zero.** Todas as essenciais são grátis no tamanho atual do projeto. Dinheiro só entra com
receita (Unreal, Unity, FMOD) ou por escolha (Substance, Houdini, Gaea).

### Qual usar para cada trabalho

<!-- gerado: ferramentas_assuntos -->
| Assunto | O que é | Comece por |
|---|---|---|
| `animacao` | andar, correr, gesto, captura de movimento | Blender, Mixamo, Motion Matching |
| `automacao` | o Claude mexendo num editor | Plugin da Unity para o Claude Code, Blender MCP (Blender Lab) |
| `camera` | enquadramento e movimento de câmera | Cinemachine, Phantom Camera |
| `celular` | a versão de Android | Unity, Plugin da Unity para o Claude Code |
| `cidade` | prédios, ruas e mobiliário em quantidade | Nanite, Lumen, PCG Framework, Houdini |
| `cinematica` | cenas gravadas | Cinemachine, Sequencer, Phantom Camera |
| `comandos` | teclado, controle e toque | Input System |
| `conferencia` | achar erro num recurso antes da engine | glTF 2.0 e o validador da Khronos |
| `conversao` | levar um recurso de um formato para outro | glTF 2.0 e o validador da Khronos, FFmpeg, Blender |
| `desempenho` | quadros por segundo e custo de cada coisa | Nanite, World Partition, Universal Render Pipeline, Object Pooling, Addressables |
| `dialogo` | falas e escolhas | Dialogue Manager |
| `efeito` | fumaça, faísca, destruição | Houdini |
| `ia` | comportamento de pessoas | AI Navigation, Behavior Trees e State Tree, LimboAI |
| `interface` | telas e botões | Input System |
| `jogabilidade` | regras e mecânicas | Godot |
| `luz` | sol, noite, clima e lâmpadas | Lumen, Universal Render Pipeline |
| `mapa` | bairros, relevo e carregamento por pedaços | Godot, World Partition, Addressables, Terrain3D, QGIS, OpenStreetMap |
| `material` | como a superfície reage à luz | Shader Graph, Substance 3D Painter |
| `memoria` | caber no aparelho | Object Pooling, Addressables |
| `missao` | história e objetivos | Godot, Dialogue Manager |
| `modelo` | malha 3D | glTF 2.0 e o validador da Khronos, Blender, Nanite, Fab (com Megascans), Blender MCP (Blender Lab) |
| `organizacao` | guardar arquivos grandes | Git LFS |
| `pc` | a versão de Windows | Unreal Engine |
| `personagem` | gente: corpo, rosto e roupa | Blender, Mixamo, MetaHuman |
| `prototipo` | provar uma ideia depressa | Godot |
| `som` | efeitos, música, voz e mistura | FFmpeg, FMOD Studio, FMOD para Unreal, FMOD para Unity |
| `terreno` | relevo | Terrain3D, Houdini, Gaea |
| `textura` | imagens que cobrem o modelo | Fab (com Megascans), Substance 3D Painter |
| `vegetacao` | árvores, mato e jardim | PCG Framework, Fab (com Megascans) |
| `veiculo` | carros, motos e ônibus | Blender, Chaos Vehicles |
<!-- fim -->

### Como usar cada uma

`ucs` quer dizer `python3 tools/studio/ucs.py`, rodado da raiz do projeto. Os guias citados são o `README.md` que vem
dentro de cada projeto: [Unreal](../engines/unreal/README.md) e [Unity](../engines/unity/README.md). O que vem de fora
tem o passo a passo na [esteira](ASSET_PIPELINE.md#5-o-que-vem-de-fora).

**Comuns às três versões**

<!-- gerado: ferramentas_uso base -->
| Ferramenta | Como se usa no UCS |
|---|---|
| **Godot** | Abra a pasta do projeto no editor. Pelo terminal: `ucs importar`, `ucs compilar`, `ucs teste <nome>`, `ucs foto <nome>` e `ucs bateria`. |
| **glTF 2.0 e o validador da Khronos** | `ucs recursos-exportar <id> --base` grava só o glTF. O validador roda sozinho em toda exportação. |
| **FFmpeg** | Basta estar no PATH: `ucs recursos-exportar --categorias audio` o chama, e `tools/audio/gen_audio.py` também. |
| **Git LFS** | `git lfs install`, uma vez por máquina. O que for posto em `library/<categoria>/fontes/` vai para ele sozinho. |
<!-- fim -->

**Godot, o protótipo**

<!-- gerado: ferramentas_uso godot -->
| Ferramenta | Como se usa no UCS |
|---|---|
| **Terrain3D** | `ucs laboratorio terrain3d` e abra `build/laboratorio/terrain3d` no editor da Godot: o relevo do jogo já está lá, para pintar por cima. |
| **LimboAI** | `ucs laboratorio limboai` e abra `build/laboratorio/limboai`: desenhe a árvore no editor do plugin. O que der certo vira especificação para a Unreal. |
| **Phantom Camera** | `ucs laboratorio phantom_camera` e abra o projeto: ajuste as câmeras vendo, e anote distância, altura e tempo para a Cinemachine. |
| **Dialogue Manager** | `ucs laboratorio dialogue_manager` e abra o projeto: escreva a conversa, jogue-a e passe o texto para o JSON de `data/dialogues/`. |
| **FMOD GDExtension** | `ucs laboratorio fmod_godot` e troque os bancos de exemplo, na pasta `Banks` do projeto, pelos seus. |
| **Sky3D** | `ucs laboratorio sky3d --foto`: só para escolher a cor do céu e da luz em cada hora. |
<!-- fim -->

**Unreal, a versão de PC**

<!-- gerado: ferramentas_uso unreal -->
| Ferramenta | Como se usa no UCS |
|---|---|
| **Unreal Engine** | `ucs recursos-exportar --engines unreal`, `ucs recursos-mapa --engines unreal` e `ucs projeto unreal <pasta>`. Depois, o guia que vem no projeto, da calibração à cidade. |
| **Nanite** | Nada a fazer com o que vem da base: o importador liga. Em arte nova, modele detalhado e não faça níveis de detalhe. |
| **Lumen** | Já vem ligado. Acenda `Janelas` nos materiais conforme a hora e olhe sombra e interior em cada classe de computador. |
| **PCG Framework** | No editor, um grafo com *Surface Sampler* por camada do terreno: mato, pedra, folha. O que tem lugar certo vem do mapa, não dele. |
| **World Partition** | `py ucs_mapa.py` cria o mapa com ela. Ajuste *Cell Size* e *Loading Range* como na seção 5 do guia e, depois, faça o *HLOD* do morro. |
| **Chaos Vehicles** | Um Blueprint por veículo, sobre o `SK_<id>`: ossos `roda_…`, raio do `pacote.json`; massa, torque e marchas de `data/vehicles/modelos.json`. |
| **Sequencer** | Uma sequência por cinemática de `data/cinematics`: cada plano diz de onde para onde a câmera vai, para o que olha e quanto dura. |
| **MetaHuman** | Crie o personagem no editor, com o ID que ele tem no jogo e a altura do campo `escala` do pacote. |
| **Motion Matching** | Ligue *Pose Search* e *Chooser*, traga as animações do *Game Animation Sample* e passe-as ao nosso esqueleto pelo IK Retargeter, com a coluna `cadeia` de `ossos`. |
| **Behavior Trees e State Tree** | Árvore para suspeito e aliado em confronto; State Tree para a rotina. Ensaie a árvore antes: `ucs laboratorio limboai`. |
| **FMOD para Unreal** | Instale a versão do seu editor, aponte para a pasta dos bancos e chame cada evento pelo nome que está em `ucs recursos-fmod`. |
| **Gameplay Ability System** | Não se usa. As regras do jogo já são dados; volta à mesa se a carreira ganhar habilidades. |
<!-- fim -->

**Unity, a versão de celular**

<!-- gerado: ferramentas_uso unity -->
| Ferramenta | Como se usa no UCS |
|---|---|
| **Unity** | `ucs recursos-exportar --engines unity`, `ucs recursos-mapa --engines unity` e `ucs projeto unity <pasta>`. Depois, o menu **UCS**, do passo 1 ao 4. |
| **Universal Render Pipeline** | O passo 1 do menu cria um ajuste por nível de qualidade, com os números da base. Mude um de cada vez, medindo no aparelho. |
| **Cinemachine** | Câmera do jogador com *Third Person Follow* e *Deoccluder*, nas medidas de `src/player`. Para as cinemáticas, acrescente o pacote *Timeline*. |
| **Input System** | O passo 1 do menu cria `UCS.inputactions` e a tela de toque. A mecânica lê a ação pelo nome, e `TouchControls` troca os botões: seção 6 do guia. |
| **Object Pooling** | `PrefabPool`: `Get` no lugar de criar, `Release` no lugar de destruir, `Prewarm` antes da cena cheia. Limites em `perfis`, no `mapa.json`. |
| **Shader Graph** | Água, vidro e efeitos, em materiais seus. Comece por `materiais/agua`, que a montagem da cidade não refaz. |
| **AI Navigation** | Um *NavMeshSurface* só, em `Cidade`, assado com os quadrados abertos. O trânsito não usa: segue as faixas. |
| **Addressables** | Desligado. Quando o jogo passar do tamanho que a loja aceita: a definição `UCS_ADDRESSABLES` e os passos da seção 7 do guia. |
| **FMOD para Unity** | Instale o pacote da FMOD, aponte para a pasta dos bancos e chame cada evento pelo nome que está em `ucs recursos-fmod`. |
| **Unity glTFast** | Não se usa: o pacote da Unity já vem em FBX. Serviria para abrir `.glb` com o jogo rodando. |
| **Entities (ECS)** | Não se usa. Só entra se a medição no aparelho passar do limite escrito em "Provado". |
<!-- fim -->

**Programas e serviços de fora**

<!-- gerado: ferramentas_uso externa -->
| Ferramenta | Como se usa no UCS |
|---|---|
| **Blender** | `ucs instalar-pipeline`, uma vez. Para melhorar uma peça: `ucs recursos-blend <id>`, salve em `library/<categoria>/fontes/` e `ucs recursos-exportar <id>`. |
| **FMOD Studio** | `ucs recursos-fmod` separa os sons e escreve `eventos.csv`: um evento por linha, com o nome da coluna `evento`. No programa, *Build*, e a engine lê os bancos. |
| **Fab (com Megascans)** | Baixe em FBX ou glTF, com licença *Standard*, guarde em `library/privado/` e faça a ficha com `ucs recursos-novo`. Na Unreal 5.9 dá também para pedir ao Claude, com o editor aberto. |
| **Mixamo** | FBX com *With Skin* em `library/privado/`, ficha em `animacoes` com `"esqueleto": "mixamo"` e `ucs recursos-exportar <id>`. |
| **Substance 3D Painter** | Abra o glTF de `ucs recursos-exportar <id> --base`, pinte e exporte `<material>_cor`, `_normal` (OpenGL) e `_acabamento` para `texturas/`, ao lado do arquivo do modelo. |
| **Houdini** | Exporte FBX ou glTF com os nomes da esteira e faça a ficha. Ferramenta procedural (HDA) fica no projeto da engine que a usa. |
| **QGIS** | `ucs recursos-mapa relevo camadas`, abra tudo em EPSG:3857, desenhe, exporte em GeoJSON e leia de volta com `ucs recursos-mapa --ler <arquivo>`. |
| **OpenStreetMap** | Só para olhar, no navegador: largura de rua, tamanho de quadra. Nada dele é copiado. |
| **Gaea** | `ucs recursos-mapa relevo`, trabalhe fora do branco de `fixo.png`, guarde em `library/texturas/fontes/` e rode o mesmo comando de novo. |
| **Cesium** | Não se usa: a cidade é inventada, e o jogo roda sem internet. |
<!-- fim -->

**Claude Code**

<!-- gerado: ferramentas_uso mcp -->
| Ferramenta | Como se usa no UCS |
|---|---|
| **Plugin da Unity para o Claude Code** | Na pasta do projeto da Unity, `claude plugin install unity@claude-plugins-official --scope project`. Para mexer no editor aberto, o comando `unity`: seção 8 do guia de `engines/unity`. |
| **Blender MCP (Blender Lab)** | Pela página da ficha, com uma cópia do arquivo aberta no Blender. Para o que se repete, a esteira. |
| **MCP para Godot** | Não se usa: os comandos `ucs` fazem o mesmo. |
| **Unreal MCP e o plugin da Epic** | Na pasta do projeto, `claude plugin install unreal-engine-skills-for-claude-code@claude-plugins-official --scope project`. No editor, o plugin *All Toolsets*; na 5.8, também *Unreal MCP* e `ModelContextProtocol.StartServer` no console. Abra o Claude Code naquela pasta e confira com `ucs ferramentas --mcp --pasta <projeto>`. |
| **MCP para Houdini, Substance, Cesium, QGIS e FMOD** | Não se usam: a troca com esses programas é por arquivo. |
<!-- fim -->

## 5. Regras de adoção

1. **Um motivo escrito.** Ferramenta nova entra em `tools.json` com o que dá, o que limita e a fonte, antes de ser
   instalada.
2. **Prova fora do jogo.** Plugin da Godot se testa no [laboratório](#o-laboratório-da-godot). Na Unreal e na Unity, num
   projeto vazio.
3. **Uma de cada vez.** Instalar, testar, anotar o resultado. Só depois a próxima.
4. **Nada que já funciona sai** sem justificativa técnica e sem autorização de quem dirige o projeto.
5. **Versão fixa.** O registro diz qual versão foi provada. Atualizar é repetir a prova.
6. **Licença antes do arquivo.** Vale a regra do [inventário de recursos](ASSET_DATABASE.md#2-regras-de-entrada).
7. **Conta e pagamento são de quem dirige o projeto.** Nenhum agente cria conta, aceita contrato nem compra.

### O laboratório da Godot

Aqui uma ideia se prova em horas, antes de virar trabalho na Unreal ou na Unity. Cada plugin avaliado tem um projeto só
dele, que um comando refaz, fora do jogo:

```bash
python3 tools/studio/ucs.py laboratorio phantom_camera
```

baixa a versão avaliada, confere que é o mesmo código, monta o projeto em `build/laboratorio/phantom_camera` e roda o
teste de uso. Sem nome, lista os seis; `todos` roda todos; `--foto` desenha e grava imagens; `--no-jogo` põe o plugin
numa cópia provisória do jogo e diz se os scripts ainda compilam.

| Plugin | Serve para ensaiar | Quem faz isso nas versões finais |
|---|---|---|
| Terrain3D | relevo pintado à mão, em cima do relevo do jogo, que já abre nele | Landscape da Unreal, Terrain da Unity |
| LimboAI | árvore de comportamento e máquina de estados | Behavior Trees e State Tree na Unreal |
| Phantom Camera | enquadramento, transição e câmera que não atravessa parede | Cinemachine na Unity, câmera e Sequencer na Unreal |
| Dialogue Manager | ritmo de uma conversa escrita em texto corrido | nenhum: o que vale é o JSON de `data/dialogues/` |
| Sky3D | cor do céu e da luz ao longo do dia | céu e Lumen na Unreal, URP na Unity |
| FMOD GDExtension | ouvir bancos do FMOD Studio com parâmetro mudando ao vivo | FMOD para Unreal e para Unity |

- **Experimentar:** abra a pasta do projeto no editor da Godot. O que você criar ali fica; só o plugin, o `teste.gd` e a
  configuração são refeitos quando mudam aqui.
- **Provar uma ideia:** escreva-a em `engines/godot/<id>/teste.gd`, com `_check(certo, "o que se esperava")`. O teste
  passa a valer para todo mundo.
- **Atualizar um plugin:** troque `versao`, `url` e `resumo` em `engines/godot/plugins.json` e a versão no registro. O
  comando recusa código diferente do anotado e mostra a soma nova. Rode com `--no-jogo` antes de confiar.
- **Levar para o jogo:** não se leva. O que deu certo vira especificação em
  [GAMEPLAY_SYSTEMS](GAMEPLAY_SYSTEMS.md) ou tarefa no [roteiro](DEVELOPMENT_ROADMAP.md).

### Os projetos da Unreal e da Unity

Os modelos moram em `engines/unreal/` e `engines/unity/`; os projetos de verdade, fora desta pasta, no computador que
tem o editor:

```bash
python3 tools/studio/ucs.py projeto unreal D:/UCS_PC
```

```bash
python3 tools/studio/ucs.py projeto unity D:/UCS_Celular
```

Isso cria o projeto e leva o pacote de recursos. Lá dentro, o `README.md` diz a ordem: a peça de calibração, a
importação, a cidade, a medição, e como cada tecnologia da engine se liga aos nossos dados.

| | Unreal | Unity |
|---|---|---|
| Traz pronto | configuração, importador, montador da cidade | o mesmo, mais o que roda no jogo: carregamento da cidade, tela de toque, níveis de qualidade, estoque de objetos e teste de desempenho |
| Linguagem | Python do editor | C# |
| Scripts nossos | `Content/Python/` | `Packages/com.ucs.recursos/` |

- **Atualizar:** o mesmo comando, na mesma pasta. Refaz os scripts e o pacote; configuração, mapas e materiais são de
  quem trabalha lá, e nada é apagado. Script nosso que saiu do modelo é apontado, para a pessoa apagar.
- **Mudar um script:** aqui, no modelo, e `ucs projeto-ensaiar unreal` ou `unity` antes de levar.
- **O que o ensaio prova:** que os scripts vão até o fim com o pacote inteiro, com medida, material, osso, som, posição
  e placa conferidos, e que defeito plantado aparece no relatório. Na Unity, também a tela de toque em cinco formatos e
  a cidade carregando em volta da câmera. Não prova que a engine se comporta como a imitação.

## 6. O Claude Code e os editores

MCP é o que deixa o Claude mexer num programa aberto. Só três fabricantes do nosso caminho têm um oficial: Epic, Unity e
Blender. Os três exigem o editor aberto **na mesma máquina** em que o Claude roda; na nuvem não há editor, e por isso
nenhum foi testado aqui com o programa de verdade.

```bash
python3 tools/studio/ucs.py ferramentas --mcp --pasta D:/UCS_PC
```

mostra, naquela pasta, cada servidor, se ele responde, o que falta para usar e o que o Claude pode fazer com ele sem
perguntar. Sem `--pasta`, é esta aqui, onde não deve haver nenhum: MCP se liga no projeto da engine.

- **Aprovação.** O servidor que vem no `.mcp.json` só liga depois que a pessoa abre o `claude` naquela pasta e aceita.
- **Permissão.** Sem regra, o Claude pergunta antes de cada uso. Dá para liberar as que só leem, no
  `.claude/settings.json` do projeto da engine. Na Unreal são a que lista e as que descrevem, com nomes diferentes na 5.8
  e na 5.9 (seção 8 do [guia](../engines/unreal/README.md)). O resto, até apagar e rodar Python, passa pela `call_tool`,
  que não se libera.
- **Volta.** Tudo gravado no Git antes: o servidor muda o projeto de verdade.

O que cada um pede:

- **Unreal (oficial, experimental, da 5.8 em diante).** No editor: *Edit > Plugins*, ligue *All Toolsets*. Na 5.9 basta
  isso; na 5.8, ligue também *Unreal MCP* e, no console, `ModelContextProtocol.StartServer`. O projeto-modelo já tem o
  `.mcp.json`; mudou a porta, `ModelContextProtocol.GenerateClientConfig ClaudeCode` escreve outro. Ele não pede senha:
  não exponha a porta para fora da máquina.
- **Fab pela conversa (oficial, experimental, 5.9).** Vem com o servidor da Unreal: o Claude procura na loja, baixa o que
  é grátis e instala o que você já comprou. A licença de cada item continua sendo decisão sua.
- **Unity (oficial, beta).** Quem mexe no editor aberto é o comando `unity`, que a própria Unity recomenda no lugar do
  MCP. O servidor antigo, do *AI Assistant*, foi aposentado: não instale.
- **Os plugins da Epic e da Unity para o Claude Code** trazem os guias delas e entram pelo catálogo oficial. Instale
  cada um **só na pasta do projeto da engine**, com `--scope project`: em toda conversa eles mandam ler os guias.
- **Blender (oficial, do Blender Lab).** Bom para modelar conversando, com o arquivo aberto numa cópia. Para converter
  em lote, o caminho é por script, que se repete igual.
- **Godot, Houdini, Substance, Cesium, QGIS e FMOD Studio:** não achei MCP oficial. Os da comunidade rodam código de
  terceiros na sua máquina e ficam de fora.

**O que já foi provado:** o Claude Code leu o `.mcp.json` do projeto-modelo da Unreal, achou um servidor de mentira na
porta dele, usou a ferramenta liberada e foi barrado na que não estava. O estado e a permissão que o comando mostra saem
do Claude Code de verdade.

## 7. De onde vem cada informação

Preço, versão e licença são de 26/12/2026, das páginas listadas na ficha de cada ferramenta (`ucs ferramentas <id>`).
Refaça esta conferência ao começar cada versão. O que foi lido direto na fonte e o que não:

- **Epic e Unity:** em 28/12/2026 a documentação das duas foi lida página a página. Cada nome que os projetos de partida
  usam existe na Unreal 5.8 e na 5.9, e na Unity 6000.7. As versões dos pacotes da Unity são as do repositório dela.
- **Contrato da Unreal, FMOD, Blender e Fab:** essas páginas não abrem na máquina de nuvem. O que é delas veio de busca:
  leia a página antes de comprar ou de aceitar uma licença.
