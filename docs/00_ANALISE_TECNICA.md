# UCS: Rio Underworld — Análise Técnica (Fase 0)

> Documento de decisão técnica. Versão 0.1 — dezembro de 2026.
> Escopo: escolha de engine, arquitetura, construção do mapa, compatibilidade PC/celular,
> ferramentas e assets, organização da produção e riscos.

---

## 0. Análise do ambiente de desenvolvimento

| Item | Situação encontrada |
|---|---|
| Arquivos existentes | Nenhum (projeto do zero) |
| Sistema | Ubuntu 24.04 (contêiner Linux na nuvem), 4 núcleos, 15 GB RAM, **sem GPU** |
| Ferramentas | git, Python 3.13, Node 22, Java, GCC 13, CMake, FFmpeg, Xvfb |
| Unity | **Indisponível**: servidores de download bloqueados e, mesmo liberados, o editor exige ativação de licença com conta Unity ID (login interativo) |
| Unreal Engine 5 | **Indisponível**: o código exige conta Epic vinculada ao GitHub; o binário Linux exige login no site da Epic |
| Godot | **Disponível**: código-fonte oficial (MIT) acessível via git → compilado aqui (versão **4.8-stable**, lançada em 10/12/2026) |

Consequência prática: só é possível **implementar e testar de verdade** (compilar, rodar, capturar telas,
gerar builds) com uma engine que eu consiga obter e executar aqui. Isso pesa na decisão abaixo.

---

## 1. Qual engine é mais adequada

### 1.1 Unity × Unreal Engine 5 (a comparação pedida)

| Critério (PC + Android, mundo aberto) | Unity 6 (URP) | Unreal Engine 5 |
|---|---|---|
| Android (prioridade) | **Excelente**: pipeline mobile maduro, roda bem em aparelhos intermediários | Funciona, mas Nanite/Lumen não chegam ao celular; o visual do PC não se repete no Android |
| Tamanho do build / memória | Pequeno/médio | Grande (APK mínimo pesado, alto consumo de RAM) |
| Teto visual no PC | Bom (URP); alto só com HDRP, que não roda em celular | **O melhor do mercado** (Nanite, Lumen, MetaHuman) |
| Ferramentas de mundo aberto | Boas via Addressables, streaming de cenas, DOTS para multidões | **World Partition**, HLOD e One File Per Actor prontos |
| Linguagem / iteração | C# (rápida) | C++/Blueprints (compilações longas) |
| Custo | Grátis até o limite de receita do plano Personal; Pro por assento acima disso | 5% de royalties sobre receita bruta acima de US$ 1 milhão |
| Máquina de desenvolvimento | Modesta | Estação de trabalho forte |

**Veredito entre as duas:** para PC **e** Android, com o Android como prioridade no celular, **Unity 6 com URP**
é a melhor opção. A UE5 só vence se o alvo principal for PC e console de ponta e o celular ficar em segundo plano.

### 1.2 A terceira opção: Godot 4.8 (escolhida para este projeto)

| Critério | Godot 4.8 |
|---|---|
| Android/iOS | Renderizador **Mobile** (Vulkan/Metal) e **Compatibilidade** (GLES3) para aparelhos antigos; export base de ~30–40 MB |
| PC | Renderizador **Forward+** (Vulkan/D3D12): SSAO, SSR, SDFGI, névoa volumétrica, sombras PSSM |
| Um projeto, vários perfis | O renderizador é escolhido **por plataforma no mesmo projeto** (`rendering_method.mobile`) |
| Física | **Jolt Physics** integrada (padrão nesta versão) |
| Licença | **MIT**: sem royalties, sem taxa de instalação, código aberto e modificável |
| Automação | Roda *headless*: testes automatizados, CI e builds em servidores Linux sem GPU |
| Pontos fracos | Ecossistema de assets menor; **sem World Partition nativo** (o streaming é nosso); poucos mundos abertos AAA lançados nela |

### 1.3 Decisão

**Engine adotada: Godot 4.8 (GDScript tipado, com C++/GDExtension para trechos críticos no futuro).**

Justificativa técnica:
1. **Cobre os dois alvos com um só projeto**: Forward+ no PC, Mobile/Compatibilidade no Android, escolhidos
   automaticamente por plataforma, com perfis de qualidade em tempo de execução.
2. **Custo zero e sem risco de licença**: importante para uma franquia que deve durar anos (UCS).
3. **Viabilidade real de execução**: neste ambiente, é a única engine que posso compilar, rodar, testar e exportar.
   Um projeto Unity ou Unreal escrito "às cegas", sem compilar nem rodar, contrariaria o pedido de entregar algo funcional e testado.
4. **Mitigação de dependência**: todo o conteúdo de design (missões, diálogos, layout do mapa, elenco) fica em
   **JSON independente de engine**. Uma eventual migração para Unity ou UE5 leva a narrativa e o level design intactos.

> Recomendação honesta: se o estúdio contratar uma equipe experiente em Unity, ou se o foco mudar para
> fidelidade máxima no PC e console, a decisão deve ser reavaliada no fim da Fase 2, quando já houver dados de desempenho
> em aparelhos reais.

---

## 2. Arquitetura

### 2.1 Princípios
- **Módulos independentes** que conversam por **sinais** (EventBus) e por interfaces pequenas, sem referências cruzadas.
- **Composição em vez de herança**: componentes reutilizáveis (`HealthComponent`, `Interactable`).
- **Data-driven**: conteúdo em `data/` (JSON). Código não contém texto de missão nem coordenadas soltas.
- **Escalável por perfil**: todo sistema caro consulta o perfil de qualidade (densidade, distância, efeitos).
- **Testável**: lógica de missão, diálogo e layout testada sem renderização; *playthrough* automatizado.

### 2.2 Camadas

```
┌──────────────────────────── UI (src/ui) ─────────────────────────────┐
│ Menu · HUD · Minimapa · Mapa · Diálogos · Notificações · Toque       │
├────────────────────────── Gameplay ──────────────────────────────────┤
│ player/ (controle, câmera)  interaction/ (portas, evidências)        │
│ missions/ (objetivos)  dialogue/ (falas, escolhas)  cinematics/      │
│ npc/ (pedestres, IA)  [Fase 2+: vehicles/, police/, combat/]         │
├──────────────────────────── Mundo ───────────────────────────────────┤
│ world/: CityLayout (dados→2D) → Builders (terreno, prédios, favela,  │
│ orla, props, vegetação) → Células streamáveis · Tempo · Clima · Luz  │
├──────────────────────────── Núcleo (autoloads) ──────────────────────┤
│ EventBus · GameState · Settings/Quality · InputConfig · SaveSystem   │
│ WorldRegistry · MissionManager · DialogueManager · Audio             │
└──────────────────────────────────────────────────────────────────────┘
```

### 2.3 Decisões importantes
- **Personagens**: `Skeleton3D` + malha com *skinning* gerada proceduralmente (1 *draw call* por personagem).
  A animação procedural usa a mesma API de ossos que um modelo importado do Blender usará.
  Trocar o visual não muda o controlador.
- **Prédios**: geometria mesclada por célula (128 m) com **um único shader de fachada** (janelas, sacadas,
  tijolo, ornamentos, luzes noturnas). Poucas *draw calls* mesmo com milhares de construções.
- **Missões**: máquina de objetivos (`goto`, `talk`, `collect`, `interact`, `cinematic`, `wait`) com
  condições por *flags*, permitindo ramificações narrativas sem código novo.
- **Diálogos**: grafo de falas com escolhas, efeitos (flags, reputação) e chave de dublagem (`vo`) por linha.

---

## 3. Como será construído o mapa inspirado no Rio

### 3.1 Princípio: geografia comprimida, identidade preservada
Como em grandes mundos abertos, a cidade real é **comprimida** (≈1:8 nas distâncias) mantendo as relações
que fazem o Rio ser reconhecível:
- **Mar ao sul**, praias em arco com calçadão de **pedra portuguesa em ondas**.
- **Morros de granito** (pães de açúcar) separando bairros, com **mata atlântica** e paredões com escorridos escuros.
- **Comunidades nas encostas**, coladas aos bairros formais: contraste vertical que define a paisagem carioca.
- **Centro histórico** eclético (amarelos, azuis, cúpulas, palmeiras imperiais), **aqueduto em arcos**.
- Skyline de fundo: domo tipo Pão de Açúcar, picos gêmeos tipo Dois Irmãos, rocha de topo plano tipo Pedra da Gávea,
  serra florestada ao norte e ilhas costeiras.

### 3.2 Regiões planejadas (nomes fictícios, inspiração real)

| Região do jogo | Inspiração real | Fase |
|---|---|---|
| **Praia da Princesa** / Av. Oceânica | Copacabana / Av. Atlântica (Leme ao Posto 6) | **1** |
| **Princesa** (bairro) | Grade de prédios brancos de Copacabana | **1** |
| **Centro Velho** e Largo do Rosário | Centro, Praça Tiradentes, Cinelândia | **1** |
| **Arcos** | Arcos da Lapa, Lapa boêmia | **1** (aqueduto) / 4 |
| **Morro do Sabiá** (comunidade fictícia) | Arquitetura de encosta da Zona Sul | **1** |
| Ipaúna e Alto Leblon | Ipanema, Leblon, Arpoador | 4 |
| Lagoa Serena | Lagoa Rodrigo de Freitas | 4 |
| Porto Novo | Zona Portuária, Gamboa, Saúde | 4 |
| Barra Nova | Barra da Tijuca (avenidas largas, condomínios) | 4 |
| Floresta da Serra | Floresta da Tijuca, mirantes | 4 |
| Zona Norte (vários bairros e comunidades fictícias) | Subúrbios, linha de trem, viadutos | 4 |

Comunidades, facções, empresas, unidades policiais e personagens são **100% fictícios**, para não estigmatizar
lugares e moradores reais.

### 3.3 Pipeline técnico
- **Fase 1 (atual)**: `data/world/rio_fase1.json` descreve distritos, ruas, morros, caminhos da comunidade e
  pontos de interesse. Construtores procedurais e determinísticos geram a cidade (mesma semente, mesma cidade).
  O mesmo dado alimenta o **minimapa e o mapa**.
- **Fase 4**: topologia de ruas derivada do OpenStreetMap (licença ODbL, com atribuição) e relevo de modelos
  digitais de elevação (Copernicus DEM/SRTM), estilizados no Blender ou Houdini. Kits modulares feitos por artistas
  substituem o *blockout*. Células de 256 m carregadas em *thread* (`ResourceLoader.load_threaded_request`),
  HLOD/impostores para distância, `OccluderInstance3D` e MultiMesh para vegetação.
- **Mundo grande**: *origin shifting* ou build de precisão dupla da Godot para mapas acima de ~8 km.

---

## 4. Compatibilidade entre PC e celular

| Aspecto | PC (Windows 10/11) | Android (prioridade) / iOS |
|---|---|---|
| Renderizador | Forward+ (Vulkan/D3D12) | Mobile (Vulkan/Metal); Compatibilidade em GPUs antigas e na Web |
| Perfil padrão | Alto/Ultra | Baixo/Médio, 30 FPS |
| Escala de render | 100% (configurável) | 70–85% |
| Sombras | 4 cascatas, até 200 m | 1 cascata ou desligadas |
| Pós-processo | SSAO, SSR, glow, névoa volumétrica | Glow leve; reflexos falsos (céu) |
| Luzes de rua | *Pool* de luzes reais + emissivas | Só emissivas + manchas de luz falsas |
| NPCs | Densidade 100–130% | 35–60%, animação em frequência reduzida à distância |
| Controles | Teclado e mouse, controle (XInput/SDL) | Joystick virtual, arrastar câmera, botões contextuais |

- **Entrada unificada**: tudo vira *actions* do InputMap. O joystick virtual emite as mesmas *actions* que o teclado,
  então a jogabilidade não tem caminho especial para toque.
- **Interface**: âncoras e containers, escala por DPI e alvos de toque de no mínimo 48 dp.
- **Bateria**: limite de FPS, renderização reduzida quando o jogo está pausado ou em segundo plano.
- O perfil de qualidade é detectado automaticamente e pode ser ajustado pelo jogador.

---

## 5. Ferramentas e assets necessários

**Ferramentas**: Godot 4.8 · Blender 4.x (modelagem, rig, animação) · Material Maker ou Substance (texturas) ·
Krita/GIMP · Cascadeur ou captura de movimento (animações) · Audacity/Reaper (áudio) ·
QGIS/BlenderGIS (dados geográficos) · Git + Git LFS · CI com Godot *headless* · Terrain3D (plugin MIT, Fase 4).

**Assets a produzir ou licenciar** (lista mínima para sair do *blockout*):
- **Personagens**: protagonista, unidade tática, PM de patrulha, civis diversos (idades, tons de pele, roupas de praia,
  trabalho, escola), rig humanoide comum e biblioteca de animações (locomoção, cobertura, interação, rendição).
- **Veículos**: táxi amarelo de faixa azul, viaturas fictícias, ônibus, Kombi, motos (mototáxi), carros civis.
- **Kits modulares**: prédio residencial da Zona Sul, sobrado eclético do Centro, casa de comunidade (tijolo,
  laje, caixa d'água, puxadinho, gato de energia), comércio de rua.
- **Props cariocas**: orelhão, banca de jornal, quiosque de praia, lixeira laranja, posto de salva-vidas,
  cadeira e mesa de plástico de bar, engradado, poste com fiação, placas azuis de rua, placas verdes de trânsito.
- **Vegetação**: coqueiro, palmeira imperial, amendoeira, mata atlântica, bananeira, epífitas.
- **Áudio**: ondas, trânsito, comércio, chuva tropical, cigarras, sirenes fictícias, vozes ambiente em PT-BR, trilha original.

**Fase 1**: toda a arte é **procedural** (gerada por código e shaders) e as fontes são OFL. Nenhum asset de terceiros
com licença restritiva.

---

## 6. Organização da produção
- **Fases** conforme o plano do projeto (1 Fundação → 6 Polimento), cada uma com **critérios de aceite** verificáveis.
- **Fatia vertical primeiro**: um bairro completo e bem acabado antes de expandir o mapa.
- **Sprints de 2 semanas**; *Definition of Done*: testes passando, nenhum erro no log, orçamento de desempenho
  respeitado, documentação atualizada em `docs/PROGRESSO.md`.
- **Git**: `main` estável, *branches* por funcionalidade, commits descritivos e Git LFS para binários de arte.
- **Testes automáticos** (`tools/run_tests.sh`): unitários, validação de dados (missões/diálogos) e *playthrough*
  da missão demonstrativa; capturas de tela automatizadas para revisão visual.

---

## 7. Principais riscos técnicos

| Risco | Impacto | Mitigação |
|---|---|---|
| Escopo de mundo aberto "AAA" | Muito alto | Fatia vertical, fases com critérios de aceite, conteúdo procedural antes de arte final |
| Desempenho no Android | Alto | Perfis de qualidade desde o dia 1, orçamento por plataforma, testes cedo em aparelhos reais |
| Streaming de mundo na Godot (sem World Partition) | Alto | Arquitetura em células desde a Fase 1; carregamento em *thread* na Fase 4 |
| Precisão numérica em mapas grandes | Médio | *Origin shifting* ou build de precisão dupla |
| Custo de produção de arte | Alto | Kits modulares, ferramentas procedurais, reutilização entre distritos |
| Temas sensíveis (violência, polícia, comunidades) | Alto | Diretrizes narrativas, consultoria, personagens complexos, sem glorificar violência, classificação indicativa |
| Propriedade intelectual | Médio | Nada copiado de Tropa de Elite; marcas, facções e unidades fictícias; cuidado com monumentos de imagem protegida |
| Ambiente sem GPU nesta fase | Médio | Renderização por software para capturas; validação final em PC e Android reais pela equipe |
| Atualizações da engine | Baixo | Versão fixada (4.8), atualização só entre fases |
