# UCS: Rio Underworld — Progresso

## Versão 0.2.0 — Fase 2 (Primeiro bairro): concluída

Meta da fase: *carregamento do mapa por células (streaming), interiores extras, rotinas de NPC
(trabalho, casa, comércio), trânsito de pedestres mais denso e arte final dos personagens principais.*

| Item do plano | Situação |
|---|---|
| Carregamento do mapa por células | pronto: a camada de detalhe (postes, árvores, objetos, carros parados, fios, letreiros, mobília) em células de 128 m, montada em segundo plano em volta do jogador e da câmera, com orçamento de 3 ms por quadro |
| Interiores extras | pronto: 86 lojas com interior (padaria, botequim, farmácia), com porta de enrolar, horário e luz; fecham em operação policial |
| Rotinas de NPC | pronto: cerca de 1.080 moradores com casa, trabalho e agenda de 24 h, funcionários das lojas em turnos, chuva e operação policial mudando a rua |
| Trânsito de pedestres mais denso | pronto: multidão com nível de detalhe. No perfil Alto, até 30 NPCs completos perto e 220 figurantes até 170 m; no Baixo, 11 e 50 até 110 m. Os dois tipos se trocam sem emenda |
| Arte final dos personagens principais | pronto: os sete personagens da história têm rosto esculpido (olhos com íris e pálpebras, nariz, lábios, orelhas, sobrancelhas), traços próprios de cada um em `characters.json`, mãos com dedos, cabelo com linha de cabelo, boné, boina, capuz e turbante, e roupa com gola, cinto, bolsos, solado e emblema |

Além do pedido, a etapa entrega: ombros novos para todos os personagens, vitrines que mostram
prateleiras quando a loja está aberta, sirene que faz as pessoas pararem e olharem, painel de
desempenho (F3) com células, agendas e figurantes, cinco baterias de teste novas e cinco
ferramentas de captura e medição.

A montagem do mundo leva cerca de 4 s sem janela nesta máquina (3,1 s na 0.1.0): o streaming
economizou uns 0,4 s, e as agendas dos moradores e os personagens principais acrescentaram cerca de
0,3 s e 0,5 s.

### Desempenho da multidão

Medido sem janela nesta máquina (4 núcleos, sem placa de vídeo), com `tools/crowd_bench`: tempo de
CPU por quadro com o mundo montado e o jogador no calçadão ao meio-dia. O desenho não entra na
conta; na placa de vídeo, todos os figurantes são uma chamada de desenho só.

| Configuração | NPCs completos | Figurantes | Quadro |
|---|---|---|---|
| sem multidão | 0 | 0 | 0,39 ms |
| perfil Alto sem figuração | 30 | 0 | 0,98 ms |
| só figuração (perfil Alto) | 3 | 220 | 0,92 ms |
| perfil Alto completo | 30 | 221 | 1,54 ms |
| perfil Baixo completo | 13 | 50 | 0,86 ms |

Cada figurante custa cerca de 2–3 µs por quadro; cada NPC completo, cerca de 20 µs. Os 220
figurantes custam como uns 25 NPCs, e enchem a rua até 170 m.

### Personagens principais

| Personagem | Vértices | Triângulos |
|---|---|---|
| Ventura | 11.488 | 16.696 |
| Sgt. Pacheco | 12.805 | 14.272 |
| Major Duarte | 9.862 | 14.428 |
| Dona Rosa | 10.541 | 15.998 |
| Seu Nonato | 11.354 | 17.106 |
| Dona Conceição | 10.040 | 15.830 |
| Diego | 13.445 | 18.868 |

Um pedestre tem no máximo 2.809 vértices. Os sete são montados na tela de carregamento, em cerca de
0,5 s no total, e ficam guardados para não travar o jogo quando entram em cena.

### Como executar

```bash
godot --path .
```

Detalhes, opções de linha de comando, controles e builds: [`README.md`](../README.md).

### Testes desta etapa

| Teste | Resultado |
|---|---|
| Compilação dos 107 scripts | 0 erros |
| Validação de dados (`tests/validate_data.tscn`) | 949 verificações, 0 erros |
| Streaming por células (`tests/streaming_test.tscn`) | 17 verificações, 0 falhas |
| Comércio com interior (`tests/shops_test.tscn`) | 361 verificações, 0 falhas |
| Rotina da cidade (`tests/routine_test.tscn`) | 162 verificações, 0 falhas |
| Multidão com nível de detalhe (`tests/crowd_test.tscn`) | 64 verificações, 0 falhas |
| Gerador de personagens (`tests/characters_test.tscn`) | 558 verificações, 0 falhas |
| Bot, desfechos "conduzido", "algemado" e "liberado" | sucesso nos três, 0 erros de engine |
| Build Linux exportado jogando o Prólogo pelo bot | sucesso |
| Build Windows exportado jogando o Prólogo pelo bot no Wine 9.0, sem janela | sucesso; a cópia de teste recebeu o mesmo ajuste da 0.1.0 que contorna uma falha do Wine, o arquivo publicado é o original |

Tudo roda com `tests/run_all.sh` (cerca de 4 minutos, sem janela). Capturas de conferência foram
geradas e revisadas com as ferramentas `shop_shots`, `routine_shots`, `crowd_shots` e
`character_shots`.

### Problemas encontrados e corrigidos nesta etapa

- Árvores, lixeiras e orelhões na frente das portas das lojas: o comércio agora limpa a entrada.
- Vitrines acesas eram painéis brancos: passaram a mostrar prateleiras e produtos.
- Os pisos das lojas e da casa do Diego ficavam molhados na chuva e azulados pela luz do céu.
- A porta de enrolar podia fechar com o jogador dentro: agora espera ele sair.
- Os NPCs perto do jogador demoravam a aparecer: os sorteios de lugar perdiam tentativas em pontos
  longe demais, e uma falha num tipo de lugar cancelava a vez inteira.
- Depois de um teleporte ou de uma cena cortada, a rua ficava vazia na frente da câmera por vários
  segundos: agora ela é preenchida na hora.
- Rostos: boca borrada e larga demais, sombra do nariz parecendo bigode, mandíbula em V, linha do
  cabelo em degraus (com blocos brancos sob a boina do Seu Nonato), boné e capuz parecendo
  capacete e o turbante com listras que pareciam chamas.
- Corpos: ombros como "ombreiras", mãos de luva sem dedos, solado sobrando atrás do calcanhar e
  pulso de pele aparecendo entre a manga e a luva tática.

### Limitações conhecidas

- **Hardware**: continua sem medição em placa de vídeo e celular reais; os testes visuais usaram
  renderização por software.
- **Android**: o APK ainda não foi gerado nem testado em aparelho.
- **Personagens**: rosto sem expressões nem boca mexendo na fala, e cabelo e roupa sem textura
  (cor por vértice). Pedestres continuam com o modelo simples.
- **Cidade**: além dos lugares da missão, só padarias, botequins e farmácias têm interior; os
  moradores somem ao entrar em casa e voltam ao sair. Não há trânsito de veículos (é da Fase 4).
- **Arte**: prédios e objetos continuam procedurais e estilizados.

## Versão 0.1.0 — Fase 1 (Fundação): concluída

Meta da etapa: *um personagem controlável em terceira pessoa, um ambiente urbano 3D inspirado no Rio de
Janeiro, uma câmera funcional, movimentação, interação básica e uma primeira missão demonstrativa.*

| Item pedido | Situação |
|---|---|
| Personagem controlável em 3ª pessoa | pronto: andar, correr, andar devagar, agachar, pular, degraus, fôlego, vida, dano de queda |
| Ambiente urbano 3D inspirado no Rio | pronto: 5 bairros em ~1,2 × 1,0 km (orla, Zona Sul, Centro, Arcos, comunidade) |
| Câmera funcional | pronto: sobre o ombro, desvia de paredes, zoom, controle por mouse/analógico/toque, planos de cinema e de diálogo |
| Movimentação | pronto, com teclado e mouse, controle e toque |
| Interação básica | pronto: conversar, examinar, coletar evidência, bater, abrir porta |
| Primeira missão demonstrativa | pronto: Prólogo com 18 objetivos (15 ou 16 por partida, conforme as escolhas), 8 diálogos (73 falas), 5 cinemáticas, 3 pistas e 3 desfechos |

Além do pedido, a etapa já entrega: ciclo de 24 h, seis climas, ambiente sonoro, música, menu principal,
pausa, mapa, minimapa, caderno, configurações, controles de toque, salvamento, resumo da missão,
reputação, XP e patente.

### Como executar

```bash
godot --path .
```

Detalhes, opções de linha de comando, controles e builds: [`README.md`](../README.md).

### Testes desta etapa

| Teste | Resultado |
|---|---|
| Compilação dos 83 scripts | 0 erros |
| Validação de dados (`tests/validate_data.tscn`) | 949 verificações, 0 erros, 0 avisos |
| Teste de mutação do validador (3 erros injetados nos dados) | os 3 detectados |
| Bot, desfecho "conduzido" (associação, carona, Conceição junto) | sucesso, 0 erros de engine |
| Bot, desfecho "algemado" (abordagem direta, a pé, sem Conceição) | sucesso, 0 erros de engine |
| Bot, desfecho "liberado" (carona, sem Conceição) | sucesso, 0 erros de engine |
| Salvar → voltar ao menu → continuar | posição, flags e evidências restauradas |
| Partida renderizada com capturas (Vulkan por software) | sucesso; 30 capturas geradas, as de cada tipo de tela revisadas |
| Build Linux exportado jogando o Prólogo pelo bot | sucesso |
| Build Windows exportado | gerado (executável PE de 64 bits); não executado, não há Windows no ambiente |

Tudo roda com `tests/run_all.sh` (cerca de 3 minutos, sem janela).

### Problemas encontrados e corrigidos nesta etapa

- Câmera ficava dentro da cabeça do personagem (o braço era zerado a cada quadro), deixando Ventura
  invisível: a câmera foi reescrita com varreduras de colisão próprias.
- Câmera "atrasava" atravessando o mapa depois de teletransportes: o seguimento agora detecta saltos.
- Caixa de diálogo fora da tela e cartela de título que não sumia ao pular a cinemática: a interface
  passou a usar âncoras (`UITheme.anchor`) e o pulo limpa título e legenda.
- Escolhas de diálogo cobertas pela faixa de cinema: a caixa agora fica sempre acima dela.
- Em cômodos apertados o ombro de Ventura tapava quem falava: os planos de diálogo agora testam vários
  ângulos e escolhem o primeiro com visão livre.
- Condição de flag comparando texto com verdadeiro/falso fazia a cinemática da carona ser pulada.
- A sirene da viatura gerava um erro por quadro (quase 2 mil por partida) ao ler um parâmetro global do shader.
- O cartão de "nova pista" aparecia por cima das cenas; agora espera a cena acabar e é descartado
  quando a missão termina (não aparece mais atrás do resumo).
- Avisos de progresso duplicados empilhavam na tela; agora são no máximo três, sem repetir o objetivo.
- A configuração "Escala da interface" existia no arquivo mas não fazia nada: agora funciona.
- No celular, o toque não funcionaria nos menus (faltava a emulação de mouse por toque); ligado, com
  cuidado para não pular a fala duas vezes nem arrastar o mapa em dobro.

### Limitações conhecidas

- **Hardware**: o ambiente de desenvolvimento não tem placa de vídeo. Os testes visuais usaram
  renderização Vulkan por software; o desempenho em PC e celular reais ainda não foi medido.
- **Android**: o perfil de exportação existe, mas o APK não foi gerado (exige SDK, JDK e chave) e os
  controles de toque não foram testados em aparelho.
- **Arte**: personagens, prédios e objetos são procedurais e estilizados (low-poly). Servem para
  jogar e testar, não são a arte final.
- **Áudio**: sons e músicas sintetizados; não há dublagem gravada (as falas aparecem como texto).
- Ao fechar o jogo, a engine imprime "resources still in use at exit": inofensivo, vem de caches estáticos.

## O que ainda falta (por fase do plano)

| Fase | Conteúdo | Situação |
|---|---|---|
| F1 Fundação | personagem, câmera, mapa inicial, interação, missão demonstrativa, UI base | **concluída** |
| F2 Primeiro bairro | carregamento do mapa por células (streaming), interiores extras, rotinas de NPC (trabalho, casa, comércio), trânsito de pedestres mais denso, arte final dos personagens principais | **concluída** (versão 0.2.0) |
| F3 Gameplay policial | abordagem e rendição, algemas e condução, rádio e chamados aleatórios, perseguição a pé, combate cinematográfico não operacional, ferimentos e socorro, evidências com análise | não iniciada (só o necessário para o Prólogo) |
| F4 Mundo aberto | veículos dirigíveis, viatura, trânsito com IA, túneis e avenidas, Porto Novo, Zona Oeste, mata, hospitais e bases | não iniciada |
| F5 Modo história | Capítulos 1 a 4, cinemáticas, escolhas com efeito entre capítulos, imprensa, dublagem | Prólogo pronto; capítulos escritos só como sinopse |
| F6 Polimento | otimização medida em aparelhos, acessibilidade, localização, arte e áudio finais, lojas | não iniciada |

## Próximos passos (Fase 3)

1. **Medir desempenho em hardware real** (PC médio e um Android intermediário) com o painel F3 e
   ajustar os perfis de qualidade, agora com multidão, rotina e personagens detalhados.
2. **Gerar e testar o APK Android** e ajustar os controles de toque em aparelho.
3. **Abordagem e rendição**: ordem de parada, mãos na cabeça, revista e algemas, com a reação de
   cada NPC dependendo da rotina dele e de quem está olhando.
4. **Rádio e chamados**: a Central despacha ocorrências pequenas pela cidade (som alto, briga,
   furto), usando a rotina e as lojas da Fase 2.
5. **Perseguição a pé** pelos becos e escadarias do Morro do Sabiá, com a multidão abrindo caminho.
6. **Rostos vivos**: piscar, olhar e boca acompanhando as falas nos diálogos e cinemáticas.
