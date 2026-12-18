# UCS: Rio Underworld — Progresso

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
| F2 Primeiro bairro | carregamento do mapa por células (streaming), interiores extras, rotinas de NPC (trabalho, casa, comércio), trânsito de pedestres mais denso, arte final dos personagens principais | não iniciada |
| F3 Gameplay policial | abordagem e rendição, algemas e condução, rádio e chamados aleatórios, perseguição a pé, combate cinematográfico não operacional, ferimentos e socorro, evidências com análise | não iniciada (só o necessário para o Prólogo) |
| F4 Mundo aberto | veículos dirigíveis, viatura, trânsito com IA, túneis e avenidas, Porto Novo, Zona Oeste, mata, hospitais e bases | não iniciada |
| F5 Modo história | Capítulos 1 a 4, cinemáticas, escolhas com efeito entre capítulos, imprensa, dublagem | Prólogo pronto; capítulos escritos só como sinopse |
| F6 Polimento | otimização medida em aparelhos, acessibilidade, localização, arte e áudio finais, lojas | não iniciada |

## Próximos passos (Fase 2)

1. **Medir desempenho em hardware real** (PC médio e um Android intermediário) com o painel F3 e
   ajustar os perfis de qualidade.
2. **Streaming por células**: carregar e descarregar as células de 128 m em segundo plano para o mapa
   poder crescer.
3. **Rotinas de NPC**: agenda diária (sair de casa, trabalhar no comércio, voltar), reação à chuva, à
   noite e à presença da polícia.
4. **Gerar e testar o APK Android** e ajustar os controles de toque em aparelho.
5. **Primeiros sistemas policiais** (base da F3): ordem de parada, rendição e condução, usados já num
   chamado aleatório pequeno pela cidade.
6. **Capítulo 1 — Ferro-Velho**: roteiro detalhado, Porto Novo no mapa, primeira perseguição a pé.
