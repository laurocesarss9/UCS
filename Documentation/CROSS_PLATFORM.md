# As três versões: o que se compartilha e como

| Versão | Papel | Estado |
|---|---|---|
| **Godot 4.8** (este repositório) | base: prototipar, validar mecânicas, produzir conteúdo | jogável, 0.4.0-dev |
| **Unreal Engine 5** | versão principal, para PC | começa depois de concluída a versão Godot |
| **Unity 6** | versão para celular, Android primeiro e iOS depois | começa depois de concluída a versão Godot |

## 1. O princípio

**Um conteúdo, três jogos.** O que é do UCS (história, IDs, números, medidas, mapa, sons) nasce uma vez, aqui. O que é
da engine (código, cena, sombreador, material, animação final, interface) nasce em cada uma, do jeito dela.

- **Código não atravessa.** Nem se traduz linha a linha: cada versão implementa a
  [especificação](GAMEPLAY_SYSTEMS.md), e o resultado é que se compara ([seção 9](#9-o-que-tem-de-dar-igual)).
- **Mão única.** Conteúdo sai daqui para lá. Quem achar um erro de conteúdo na Unreal conserta aqui e gera de novo.
- **Mecânica nova se prova aqui primeiro**, onde testar é barato. Só depois vai para as finais.
- **Repositórios separados** (proposta, a aprovar): um para cada versão final. Cada engine tem o próprio tamanho de
  arquivo, equipe e ritmo, e a base continua leve para testar em servidor.

## 2. O que atravessa e o que não

| | Atravessa | Fica em cada versão |
|---|---|---|
| História | missões, diálogos, provas, cenas em JSON | como a cena é filmada e animada |
| Números | velocidades, tempos, distâncias, custos | ajuste fino dentro da tolerância |
| Mapa | ruas, relevo, quadras, lugares, medidas | malha final, luz, vegetação, carregamento |
| Personagens | ID, nome, papel, voz, altura, ficha de aparência | modelo, roupa, rosto e animação finais |
| Veículos | ID, massa, motor, marchas, aderência, medidas | modelo final e física própria da engine |
| Som | todos os arquivos, com nome igual | mixagem, espaço e efeito |
| Interface | textos, o que aparece e quando | desenho das telas, fontes, navegação |
| Salvamento | o significado das chaves | o formato do arquivo: **partida não passa de uma versão para outra** |

**O que cada arquivo de `data/` vale fora daqui** está em [registry/content_files.csv](registry/content_files.csv):

- `total`: qualquer engine lê como está.
- `converter`: vale nas três, com posição, ângulo ou cor convertidos.
- `parcial`: uma parte vale; o resto é receita do gerador do Godot.
- `godot`: só a base usa. As outras recebem o resultado pronto.

## 3. Identificadores

O ID é a única coisa que as três versões têm em comum em tempo de execução. A lista completa é
[registry/ids.csv](registry/ids.csv).

<!-- gerado: contagem_ids -->
| Tipo | O que é | Quantos |
|---|---|---|
| `capitulo` | Capítulo da campanha | 6 |
| `missao` | Missão | 3 |
| `objetivo` | Objetivo de missão (missao/objetivo) | 54 |
| `dialogo` | Diálogo | 28 |
| `fala` | Fala com voz (nome do arquivo de áudio) | 406 |
| `cinematica` | Cinemática | 19 |
| `personagem` | Personagem com nome | 30 |
| `flag` | Escolha ou fato guardado na partida | 40 |
| `item` | Item de inventário | 8 |
| `evidencia` | Prova de um caso | 15 |
| `caso` | Caso do caderno | 3 |
| `deducao` | Pergunta de um caso | 13 |
| `operacao` | Operação da história | 2 |
| `vigia` | Vigia da história | 1 |
| `fuga` | Perseguição da história | 1 |
| `chamado` | Tipo de chamado da Central | 10 |
| `equipamento` | Equipamento de mão | 5 |
| `veiculo` | Modelo de veículo | 13 |
| `frota` | Veículo do quadro de chaves (fica na partida salva) | 4 |
| `oficio` | Ofício de quem trabalha na rua | 13 |
| `mercadoria` | O que se compra no comércio | 24 |
| `balcao` | Quem vende: tipo de loja, ofício de rua ou gente da história | 11 |
| `roupa` | Roupa à paisana de Ventura (fica na partida salva) | 10 |
| `cabelo` | Corte de cabelo (fica na partida salva) | 4 |
| `barba` | Barba (fica na partida salva) | 3 |
| `lugar` | Lugar no mapa | 30 |
| `bairro` | Bairro | 6 |
| `linha_onibus` | Linha de ônibus | 4 |
<!-- fim -->

1. **ID publicado não muda e não se reaproveita.** Saiu do jogo? A linha vira `aposentado` e continua lá.
2. `snake_case`, minúsculas, sem acento, em português, dizendo o que é: `delegacia`, `ev_dvr`, `m02_dois_pesos`.
3. Formatos fixos: missão `m<número>_<nome>`; diálogo `dlg_<nome>`; cena `cin_<nome>`; prova `ev_<nome>`; fala
   `m<número>_<personagem>_<número>`.
4. **Nunca comparar por nome exibido.** O nome muda de idioma; o ID, não.
5. ID novo entra no arquivo de dados, e `python3 tools/studio/ucs.py gerar` o acrescenta ao registro.

## 4. O pacote de conteúdo

Metade já existe: modelos, movimentos, texturas, sons, terreno e a cidade montada saem pela
[esteira de recursos](ASSET_PIPELINE.md), uma pasta por engine em `build/recursos/`, com `pacote.json` e `mapa.json`. O
que falta é juntar a isso os dados de história, polícia e mundo, com versão e somas.

*Planejado: tarefa CP-01, à espera de aprovação.* Um arquivo `ucs_conteudo_<versão>.zip`, gerado por um comando a partir
de um commit, com tudo o que as outras versões leem:

```
manifesto.json          versão do conteúdo, commit, eixos, lista de arquivos com soma SHA-256
ids.csv                 todos os IDs ativos e aposentados
valores.csv             os números das mecânicas, com unidade
historia/               missões, diálogos, cenas, provas, personagens, capítulos
policia/                abordagem, chamados, trânsito, custódia, confronto, operações
mundo/                  regiões, ruas, lugares, ônibus, sons do lugar, trânsito por hora
veiculos/               mecânica e medidas
recursos/unreal/        o que a esteira gera para a Unreal: malhas, texturas, sons, terreno, pacote.json, mapa.json
recursos/unity/         o mesmo, para a Unity
```

**O que hoje nasce no código também precisa ir**, já sorteado: a agenda de cada morador (`citizens.gd`), os postos de
trabalho, a malha das calçadas (`PedGraph`), as faixas do trânsito e os semáforos. Sem isso, cada engine sortearia uma
cidade diferente.

**Versão do conteúdo** (`maior.menor.correção`): a maior muda quando alguém que lê o pacote antigo quebraria (campo que
saiu, ID aposentado, formato novo); a menor, quando entra conteúdo; a correção, em texto e número. Cada versão final
declara com qual versão de conteúdo foi feita e recusa abrir uma `maior` diferente.

**O pacote só vale se:** sai idêntico duas vezes do mesmo commit; todo ID citado existe; e um leitor independente, sem
Godot, abre e confere posições e números.

**Sombreador não vai.** Vão a cor, os números e as texturas de cada material, com o nome dele, e cada engine monta o
seu. O que já foi provado, e o que ainda não, está na [seção 6 da
esteira](ASSET_PIPELINE.md#6-o-que-já-foi-provado-e-o-que-não).

## 5. Eixos, unidades e ângulos

Os dados usam o sistema da base: **metros; x para leste, y para cima, z para o sul**; frente do objeto em −z; ângulo em
graus, 0 para o norte e positivo para a esquerda (90 é oeste).

| | Godot (dados) | Unity | Unreal |
|---|---|---|---|
| Unidade | metro | metro | centímetro |
| Para cima | +y | +y | +z |
| Frente | −z | +z | +x |
| Mão | direita | esquerda | esquerda |
| Posição `(x, y, z)` | `(x, y, z)` | `(x, y, −z)` | `(−100·z, 100·x, 100·y)` |
| Giro `θ` em torno do eixo vertical | `θ` | `−θ` | `−θ` |
| Cor nos JSON | sRGB, `#rrggbb` | converter para linear | converter para linear |
| Mapa de normais | verde para cima | verde para cima | verde para baixo: inverter na importação |

**Exemplo:** a Base do Grupamento Carcará (`base_patio`) está em x = −245, z = −200, com chão em y = 0.

- Unity: `(−245, 0, 200)`. Unreal: `(20000, −24500, 0)`.

**Modelos.** Os daqui olham para −z; a especificação do glTF manda +z. A esteira faz essa volta uma vez, na base, e
depois entrega a cada engine o arquivo já virado para a frente dela: na Unreal, +x; na Unity, +z, com o eixo resolvido
dentro da malha. Ninguém gira nada na importação.

**Peça de calibração** (`ucs recursos-exportar calibracao`): um cubo de 1 m com uma seta para a frente, uma para cima e
uma para a direita, cada uma de uma cor. É a primeira coisa que se importa em cada engine. Se ela sair torta, nada mais
entra até acertar.

## 6. A versão para PC: Unreal Engine

**Para quê:** o visual que o pedido original descreve para PC: luz global, sombras, reflexos, cidade cheia.

| Sistema da base | Caminho na Unreal |
|---|---|
| Dados em JSON e CSV | um módulo de importação que gera Data Assets e Data Tables com o ID como chave. Ninguém digita número à mão |
| Mapa por células | World Partition, com a mesma grade de 128 m |
| Prédios e mobiliário | malhas modulares com Nanite, no lugar indicado pelos dados |
| Luz e clima | Lumen, com a mesma hora do dia e os mesmos seis climas |
| Personagens | modelos finais com o esqueleto da engine; altura e proporção da ficha |
| Veículos | Chaos Vehicles, ajustado até bater a tabela de comportamento |
| Multidão | sistema próprio para volume; a rotina vem do pacote de conteúdo (CP-01), que ainda não existe |
| Missões e diálogos | um leitor do mesmo formato, em C++; cenas em Sequencer a partir das posições dos dados |
| Regras policiais | C++, uma máquina de estados por sistema, com os nomes de estado da especificação |

**Por onde começar:** `ucs projeto unreal <pasta>` cria o projeto a partir de `engines/unreal/`, com a configuração, o
importador e o montador da cidade. Falta o que é jogo: jogador, missões, trânsito, polícia.

**Convenções:** `UCS` como prefixo dos módulos; uma pasta por sistema, com o nome do sistema em
[systems.json](registry/systems.json); valores sempre lidos dos dados.

**A confirmar na primeira vez que ele abrir**, com a peça de calibração e um veículo: a orientação na chegada, a colisão
`UCX_` que vem dentro do glTF e o encaixe do terreno com a cidade.

## 7. A versão para celular: Unity

**Para quê:** Android em aparelho intermediário, com iOS em seguida.

| Sistema da base | Caminho na Unity |
|---|---|
| Dados em JSON e CSV | importador no editor que gera ScriptableObjects com o ID como chave |
| Mapa por células | uma cena aditiva por quadrado, na mesma grade de 128 m; Addressables quando o jogo não couber na loja |
| Renderização | URP, com um ajuste para cada perfil da base; o Baixo é o de fábrica no celular |
| Prédios e mobiliário | malhas combinadas por célula e níveis de detalhe |
| Personagens | modelos leves; figurantes com animação em textura |
| Veículos | física própria ou WheelCollider, ajustada até bater a tabela |
| Interface | toque primeiro: os botões, rótulos e regras da base, já provados em seis telas |
| Missões e diálogos | um leitor do mesmo formato, em C# |

**Por onde começar:** `ucs projeto unity <pasta>` cria o projeto a partir de `engines/unity/`, com o importador, o
montador da cidade, o carregamento por quadrado, as ações, a tela de toque e o teste de desempenho. Falta o que é jogo:
jogador, missões, trânsito, polícia.

**A confirmar na primeira vez que ele abrir**, com a peça de calibração: a orientação, a cor do vértice e a escala do
FBX. No aparelho: a memória com a cidade montada e o dedo na tela.

**Limites do celular**, para decidir desde o primeiro dia: 30 quadros por segundo no aparelho mínimo, 60 no recomendado
([classes de aparelho](#11-perfis-e-classes-de-aparelho)); sem download obrigatório depois de instalar; sessão curta, com
salvamento ao perder o foco; bateria e calor medidos em 30 minutos de jogo.

**iOS** (PLA-07) sai do mesmo projeto. Exige computador da Apple para gerar o pacote.

## 8. Pacotes da versão Godot

A base também se distribui, para testar e mostrar.

| Plataforma | Estado | Como gerar |
|---|---|---|
| Linux | funciona | `godot --headless --path . --export-release "Linux" build/linux/UCS_RioUnderworld.x86_64` |
| Windows 10 e 11 | gerado; aberto só no Wine | `godot --headless --path . --export-release "Windows Desktop" build/windows/UCS_RioUnderworld.exe` |
| Android | predefinição pronta; **nenhum pacote gerado** | precisa de Android SDK, JDK e chave de assinatura |

- **Nada de desenvolvimento entra no pacote:** `tools/`, `tests/` e `build/` ficam fora pelo filtro; `docs/`,
  `Documentation/`, `library/`, `engines/` e `.claude/`, porque o Godot não os lê.
- **JSON entra pelo filtro `*.json`.** Um JSON novo fora de `data/` iria junto sem querer: só `data/` guarda dados do
  jogo.
- **Versão** em um lugar só por plataforma: `project.godot` e `export_presets.cfg`. As duas mudam juntas.
- **Renderizador:** Forward+ no computador, Mobile no Android, Compatibilidade como saída para placa antiga. Todo efeito
  novo é conferido nos três, porque a mesma cor sai diferente.

**Regras para o código da base servir a PC e celular:**

1. Todo comando existe em teclado, controle e toque, com rótulo certo em cada um.
2. Limite de quantidade (gente, carro, luz, chuva) sai do perfil de qualidade, nunca do código.
3. Nada de caminho do Windows ou do Linux: `res://` e `user://`.
4. Tela nova passa nas seis telas de `ui_test`.
5. Nada depende de 60 quadros por segundo: tudo usa o tempo decorrido.

## 9. O que tem de dar igual

Como se confere que as três versões são o mesmo jogo. Vale para o que já foi portado.

| O quê | Tolerância | Como medir |
|---|---|---|
| Velocidades, tempos e alcances de Ventura | 5% | pista de 100 m e cronômetro, com os [valores](registry/gameplay_values.csv) |
| Aceleração, velocidade máxima e freada | 10% | a [tabela de veículos](GAMEPLAY_SYSTEMS.md#catálogo) |
| Medidas do mapa | 0,1 m | posição de dez lugares sorteados do registro |
| Missões | mesma ordem, escolhas, provas e desfechos | o mesmo roteiro de escolhas dá o mesmo estado final |
| Regras policiais | idênticas | a lista de princípios de [Trabalho policial](GAMEPLAY_SYSTEMS.md#5-trabalho-policial) |
| Textos | idênticos | comparação com o pacote |
| Visual, animação e som | livre | cada versão no melhor que a plataforma dá |

## 10. Mudou alguma coisa? Quem precisa saber

| Mudança aqui | O que fazer |
|---|---|
| Texto, número ou lugar | `ucs.py gerar`; entra na próxima versão do pacote |
| Campo novo num JSON | descrever em `content_files.csv`; é mudança **menor** |
| Campo que sai ou muda de sentido | justificar em [TECHNICAL_DESIGN](TECHNICAL_DESIGN.md#9-decisões-registradas); é mudança **maior** |
| Mecânica nova | primeiro a especificação, depois o código; com critérios de "deu igual" |
| Mudança só visual do Godot | nada: não atravessa |

## 11. Perfis e classes de aparelho

Os quatro **perfis** (baixo, médio, alto, ultra) dizem quanto o jogo mostra; ficam em `src/core/quality_profiles.gd`, com
os valores no [Desenho técnico](TECHNICAL_DESIGN.md#7-tempo-real). As **classes** dizem com que perfil cada aparelho
começa e o que se espera dele. Ficam em `data/performance/aparelhos.json` e valem nas três engines.

<!-- gerado: aparelhos -->
| Classe | Referência | Perfil | Tela | Quadros por segundo | Memória do jogo | Memória de vídeo | Desenhos por quadro | Triângulos por quadro | Abrir |
|---|---|---|---|---|---|---|---|---|---|
| Android mínimo (`android_minimo`) | 4 GB de memória, placa da classe Adreno 610 ou Mali-G52, Android 10 | baixo | 1600 × 720 | 30 | 1.000 MB | 400 MB | 500 | 500.000 | 40 s |
| Android recomendado (`android_recomendado`) | 8 GB de memória, placa da classe Adreno 710 ou Mali-G610 | medio | 2400 × 1080 | 60 | 2.000 MB | 700 MB | 700 | 1.000.000 | 25 s |
| Android forte (`android_forte`) | 12 GB de memória, placa da classe Adreno 740 ou Immortalis-G715 | alto | 2400 × 1080 | 60 | 3.000 MB | 1.200 MB | 1.000 | 2.000.000 | 15 s |
| PC mínimo (`pc_minimo`) | 6 núcleos, 16 GB de memória, placa de 6 GB da classe GTX 1660 ou RX 5500 XT | medio | 1920 × 1080 | 60 | 8.000 MB | 5.000 MB | — | — | 45 s |
| PC recomendado (`pc_recomendado`) | 8 núcleos, 16 GB de memória, placa de 8 GB ou mais da classe RTX 3060 ou RX 6600 XT | alto | 1920 × 1080 | 60 | 10.000 MB | 7.000 MB | — | — | 30 s |
| PC forte (`pc_forte`) | 8 núcleos, 32 GB de memória, placa de 12 GB ou mais da classe RTX 5070 | ultra | 2560 × 1440 | 60 | 14.000 MB | 10.500 MB | — | — | 20 s |
<!-- fim -->

- **É um ponto de partida, não uma medida.** Nenhuma classe foi provada num aparelho de verdade (tarefas AP-01 e AP-02).
  Quem mede um aparelho corrige a linha dele e anota onde mediu.
- **Folga.** No celular, processador e placa podem usar 65% do quadro cada um; no PC, 85%. O resto é o que segura o calor
  e os picos.
- **Memória do jogo** é o que o sistema conta para o processo inteiro. Quanto maior, mais cedo o Android fecha o jogo
  quando a pessoa troca de tela.
- **Desenhos e triângulos** só têm teto no celular: na Unreal, o Nanite muda o sentido da conta.
- **O perfil perde quantidade e alcance, nunca regra, missão ou informação.**

**A mesma volta nas três.** O teste de desempenho passeia por sete lugares do mapa, descritos em
`data/performance/cenas.json` com posição, hora e clima. As versões Unreal e Unity fazem a mesma volta e gravam os mesmos
campos (`formato` 1): assim `ucs desempenho` confere e compara os relatórios de qualquer uma. O que há nele e como ler:
[Guia de testes](TESTING_GUIDE.md#o-teste-de-desempenho-em-qualquer-aparelho).

**De onde saíram as metas:**

| Meta | Referência |
|---|---|
| quadros lentos | o Google considera lenta a sessão de jogo com mais de um quarto dos quadros acima de 50 ms ([Android vitals](https://developer.android.com/games/optimize/vitals/slow-session)) |
| folga de 65% no celular | recomendação da Unity contra o calor ([guia](https://unity.com/how-to/best-practices-for-profiling-game-performance)) |
| triângulos | a demonstração do Google fica estável a 30 quadros com 210 mil ([geometria](https://developer.android.com/games/optimize/geometry)); um projeto da Unity com a Arm usa 500 mil vértices como orçamento ([exemplo](https://unity.com/blog/games/tackling-profiling-for-mobile-games-with-unity-and-arm)) |
| desenhos | a Epic fala em menos de 500 nos aparelhos fracos e 700 num tablet Galaxy Tab S6 ([celular na Unreal](https://dev.epicgames.com/documentation/en-us/unreal-engine/optimization-and-development-best-practices-for-mobile-projects-in-unreal-engine)) |
| memória no Android | jogos costumam ocupar de um quarto a metade da memória do aparelho ([memória](https://developer.android.com/games/optimize/memory-allocation)) |
| PC | placas e memória mais comuns na pesquisa da Steam do fim de 2026 |
