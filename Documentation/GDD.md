# GDD — UCS: Rio Underworld

Game Design Document: o que o jogo é, para quem é e o que ele precisa ter. Vale para as três versões (Godot, Unreal e
Unity). Como cada mecânica funciona, com números, está em [GAMEPLAY_SYSTEMS.md](GAMEPLAY_SYSTEMS.md); o que fazer
primeiro, em [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md).

**Quem pode mudar este documento:** mecânica, tom e requisito são decisão de quem dirige o projeto. O UCS Director
atualiza o estado dos requisitos (seção 12); o resto só muda com autorização.

## 1. O jogo em um parágrafo

**UCS: Rio Underworld** é um jogo de ação e aventura policial em mundo aberto, para um jogador, em terceira pessoa, numa
cidade fictícia inspirada no Rio de Janeiro. O jogador é **Davi Ventura**, soldado recém-chegado a uma unidade
especializada, que cresceu no morro que agora patrulha. Entre plantões, investigações e operações, cada ocorrência
obriga a escolher entre o que o manual pede, o que a comunidade espera e o que ele acredita. É o primeiro jogo da
franquia fictícia **Urban Crime Stories (UCS)**, feita para receber outras cidades, protagonistas e histórias.

| | |
|---|---|
| Gênero | ação, aventura e investigação em mundo aberto, com campanha por capítulos |
| Jogadores | um, sem conexão |
| Plataformas | PC com Windows 10 e 11 (Unreal Engine) e celulares, Android primeiro e iOS depois (Unity); a versão Godot é a base |
| Público | adulto: crime, violência sem espetáculo, corrupção e dilema moral. Classificação ainda não pedida |
| Idioma | português do Brasil, na escrita e na voz |
| Referências de tom | a liberdade dos mundos abertos urbanos e o drama policial brasileiro, sem copiar personagem, fala, cena ou marca |

## 2. Pilares

Toda decisão de projeto é medida por estes cinco. Uma ideia boa que contraria um pilar fica de fora.

1. **O Rio de verdade, com nomes inventados.** Relevo, luz, som, comércio e jeito de falar são reconhecíveis em qualquer
   esquina. Nada de cidade americana com palmeira.
2. **Escolha com custo.** Nenhuma opção agrada a todos, e o jogo não diz qual era a certa.
3. **Resolver sem precisar atirar.** Conversar, observar e esperar são tão jogáveis quanto a perseguição. O confronto é
   o último recurso, e ninguém morre em cena.
4. **Gente, não alvo.** Quem está na rua tem nome, rotina e motivo. Aparência e endereço nunca tornam alguém suspeito.
5. **Tudo funciona de verdade.** Um sistema entra no jogo quando se joga com ele. Nada de porta pintada nem função só na
   tela.

## 3. Como se joga

**De segundo a segundo:** andar, olhar, ouvir, abordar, dirigir, decidir o tom de uma conversa.

**De minuto a minuto:** chega um chamado ou um objetivo; Ventura vai até lá, lê a situação, escolhe como agir e responde
pelo que fez. Quem está em volta comenta, e o parceiro tem opinião.

**De hora em hora:** um caso se fecha no caderno, a reputação muda com três grupos, a patente sobe, um capítulo termina
e deixa consequências para o próximo.

```
   chamado / missão ──► chegar (a pé, de viatura, de moto) ──► observar e ouvir
          ▲                                                          │
          │                                                          ▼
   reputação, XP, registro ◄── responder pelo que fez ◄── conversar · perseguir · render · socorrer
```

## 4. Modos

| Modo | O que é | Salvamento |
|---|---|---|
| **Campanha** | capítulos em ordem, com escolhas que passam de um para o outro; dá para rejogar cada um a partir do fim do anterior | próprio, automático a cada objetivo com ponto de retorno e manual na pausa |
| **Plantão livre** | patrulha sem missão: chamados da Central, abordagens, trânsito, conversa com o parceiro, exploração | só a carreira (XP, patente, reputação, folha de serviço), separada da campanha |

Estado hoje: Prólogo e Capítulo 1 (duas partes) jogáveis do começo ao fim, e o plantão livre completo.

## 5. Mundo

Cidade fictícia e comprimida: seis bairros prontos em 1,6 × 1,1 km, sem tela de carregamento entre eles, com mar ao sul,
baía a leste e o morro no meio. Bairros, clima, instituições e regras de representação estão em
[WORLD_BIBLE.md](WORLD_BIBLE.md); a planta, o que falta e as medidas de construção, em [MAP_DESIGN.md](MAP_DESIGN.md).

## 6. História

Davi Ventura, primeiro da turma, chega ao **Grupamento Tático Carcará** e patrulha, com o **Sgt. Edson Pacheco**, o
lugar onde cresceu. Do irmão, **Caio**, ele não fala. Um furto pequeno leva a um desmanche, o desmanche leva a alguém de
dentro da própria polícia, e um nome escrito num livro de balança leva de volta à família dele.

| Parte | Título | Estado |
|---|---|---|
| Prólogo | Primeiro Plantão | jogável, três desfechos |
| Capítulo 1, partes 1 e 2 | Ferro-Velho: *Boa Maré* e *Dois Pesos* | jogável, três planos em cada operação |
| Capítulo 2 | A Firma | sinopse |
| Capítulo 3 | Maré Cheia | sinopse |
| Capítulo 4 | Asfalto e Morro | sinopse: conclusão da campanha |

Personagens, linha do tempo, consequências e pontas soltas: [STORY_BIBLE.md](STORY_BIBLE.md).

## 7. Mecânicas

O que cada grupo oferece ao jogador. A especificação, com regras e números, está em
[GAMEPLAY_SYSTEMS.md](GAMEPLAY_SYSTEMS.md).

- **Ventura a pé:** andar, correr, disparar, agachar, pular, subir degrau, encostar em cobertura, interagir, se machucar
  e se cuidar.
- **Veículos:** viatura e moto da polícia dirigíveis, com avaria, sirene e três câmeras; a rua tem carros, motos, táxis,
  furgões, SUVs e ônibus com motorista.
- **Trabalho policial:** pedir para parar, conversar, revistar, liberar ou conduzir; dez tipos de chamado; mandar
  encostar; perseguir a pé, de carro ou de moto; levar ao balcão da delegacia; socorrer quem se machucou.
- **Confronto:** chegar sem ser visto, conversar com armas apontadas ou trocar tiros com cobertura. O equipamento é
  fictício e nada ensina procedimento real.
- **Investigação:** examinar provas de perto, anotar, ligar uma anotação a outra e chegar às conversas sabendo mais.
- **Cidade viva:** cerca de 1.700 moradores com casa, trabalho e agenda; 13 ofícios com posto e turno; trânsito e ônibus
  com horário; tudo muda com a hora, o clima e o que está acontecendo.

## 8. Progressão

- **XP e patente:** de Soldado a Subtenente, por serviço feito, missão e conduta. A patente libera veículos no quadro de
  chaves das bases: o sedã descaracterizado no Cabo, a picape no 3º Sargento. E diz quanto vale o soldo (POL-09).
- **Reputação** com **comunidade**, **corporação** e **imprensa**, de −100 a 100. Muda o jeito como as pessoas recebem
  Ventura, nunca fecha a campanha.
- **Folha de serviço:** registro do que foi feito, com promessas cumpridas ou não.
- **Conhecimento:** o que o jogador ligou no caderno muda falas e abre caminhos na conversa.

O que o jogo premia é o **serviço bem feito**: ação abusiva não dá XP e custa reputação. Nenhum prêmio pode ser
proporcional ao número de prisões, multas ou disparos.

## 9. Economia e atividades

Ventura recebe **soldo por tempo de serviço e patente**, nunca pelo que prende, multa ou dispara. O dinheiro é para a
vida dele na cidade: comércio, oficina, roupa e barbearia. As regras e o que já está pronto estão em
[GAMEPLAY_SYSTEMS.md](GAMEPLAY_SYSTEMS.md#11-economia).

As **atividades fora do serviço**, que fazem a cidade valer uma volta a pé, ainda são proposta
([a lista](GAMEPLAY_SYSTEMS.md#13-planejado-atividades-fora-do-serviço)).

## 10. Interface, controles e acesso

- Moderna e discreta: branco e azul sobre fundo escuro, ícones próprios, marca UCS. Nada na tela que não ajude a
  decidir.
- Teclado e mouse, controle e toque fazem **tudo**. Uma função que só existe em um deles não está pronta.
- Legendas com tamanho ajustável, escala da interface, sensibilidade e inversão da câmera. Falta trocar os comandos,
  modo para daltonismo e outros idiomas (FIN-04).

Tabela de comandos: [README.md](../README.md#controles).

## 11. O que este jogo não faz

Limites de conteúdo. Valem para texto, arte, som, mecânica e divulgação, e nenhum agente ou pessoa da equipe pode
afrouxar:

1. **Nada real:** pessoa, facção, milícia, unidade, brasão, marca, empresa ou ocorrência. Lugar é inspiração, nunca
   cópia com nome.
2. **Nada operacional:** nenhum texto, tela ou mecânica ensina procedimento policial, uso de arma ou como cometer crime.
3. **Ninguém morre em cena** por ação do jogador: quem cai é socorrido.
4. **Nenhum sistema mede gente** por cor, roupa, bairro ou endereço. Há teste que reprova se isso mudar uma reação.
5. **Violência não é prêmio:** sem pontuação, câmera de execução ou coleção de abatidos.
6. **Sem conteúdo sexual**, e criança nunca é alvo nem ameaça.
7. **Obra original:** sem personagem, diálogo, cena, música ou marca de outras obras.

## 12. Requisitos

Tirados do pedido original do projeto. **Sistemas** aponta para
[registry/systems.json](registry/systems.json); **Estado** segue o dos sistemas: um requisito só fica `pronto` quando
todos eles estão. `python3 tools/studio/ucs.py conferir planejamento` reprova se esta tabela e o roadmap se contradizem.
"Pronto" quer dizer pronto **na versão Godot**: as outras têm requisito próprio (PLA-12 e PLA-13).

### Mapa

| ID | Requisito | Sistemas | Estado | Falta |
|---|---|---|---|---|
| MAP-01 | Favelas com vielas, escadarias, becos, casas sobrepostas e construções na encosta | `mundo.comunidade`, `mundo.relevo` | pronto | — |
| MAP-02 | Bairros residenciais de classe média e alta | `mundo.mapa`, `mundo.regioes` | parcial | Princesa pronta; faltam a zona nobre (Ipaúna e Alto Leblon) e a Lagoa. |
| MAP-03 | Centro com prédios comerciais, lojas e movimento | `mundo.mapa`, `mundo.lojas` | pronto | — |
| MAP-04 | Praias inspiradas em Copacabana, Ipanema e Barra | `mundo.mapa`, `mundo.regioes` | parcial | Só a Praia da Princesa existe; faltam as outras duas. |
| MAP-05 | Regiões portuárias e industriais | `mundo.mapa`, `arte.construcoes` | pronto | — |
| MAP-06 | Avenidas, túneis, viadutos e estradas | `mundo.ruas`, `mundo.regioes` | parcial | Avenidas, um túnel e um elevado prontos; faltam vias expressas e a estrada da serra. |
| MAP-07 | Morros, vegetação tropical, florestas e mirantes | `mundo.relevo`, `mundo.regioes` | parcial | Morros e dois mirantes prontos; falta a mata em que se anda, com trilhas. |
| MAP-08 | Delegacias, hospitais, bases, oficinas e comércio | `mundo.lojas`, `jogo.economia` | parcial | Falta a oficina que atende o jogador: hoje o conserto é só no pátio das duas bases. |
| MAP-09 | Comunidades fictícias de diferentes regiões | `mundo.comunidade`, `mundo.regioes` | parcial | Só o Morro do Sabiá; faltam a comunidade da beira da baía e as da Zona Norte. |
| MAP-10 | Identidade carioca na arquitetura, na vegetação, na sinalização e nos veículos | `arte.construcoes`, `mundo.mobiliario`, `arte.carrocerias` | pronto | — |
| MAP-11 | Mundo conectado, sem carregamento entre bairros | `mundo.streaming`, `mundo.mapa` | pronto | — |
| MAP-12 | Mapa e minimapa com bairros, ruas, pontos e jogador | `mundo.mapa2d`, `ui.hud` | pronto | — |

### História

| ID | Requisito | Sistemas | Estado | Falta |
|---|---|---|---|---|
| HIS-01 | Personagens principais e secundários bem desenvolvidos | `historia.campanha`, `arte.personagens` | parcial | Elenco do Prólogo e do Capítulo 1 pronto; o dos Capítulos 2 a 4 está por escrever. |
| HIS-02 | Diálogos naturais em português brasileiro | `historia.dialogos` | pronto | — |
| HIS-03 | Dublagem preparada: chave por fala e boca que acompanha | `historia.dialogos`, `arte.rosto` | pronto | — |
| HIS-04 | Cenas cinematográficas | `historia.cinematicas` | pronto | — |
| HIS-05 | Missões principais e atividades secundárias | `historia.missoes`, `jogo.atividades` | parcial | Missões prontas; nenhuma atividade secundária ainda. |
| HIS-06 | Investigações e coleta de evidências | `historia.investigacao`, `ui.caderno` | pronto | — |
| HIS-07 | Operações em diferentes regiões | `historia.operacao` | pronto | — |
| HIS-08 | Perseguições de veículos | `historia.fuga`, `jogo.fuga_carro` | pronto | — |
| HIS-09 | Resgate e proteção de civis | `historia.operacao`, `jogo.chamados`, `jogo.acidentes` | pronto | — |
| HIS-10 | Escolhas morais com consequências | `historia.dialogos`, `historia.missoes` | pronto | — |
| HIS-11 | Relações entre personagens | `jogo.parceiro`, `historia.dialogos` | pronto | — |
| HIS-12 | Conflitos internos nas instituições | `historia.missoes`, `historia.dialogos` | pronto | — |
| HIS-13 | Diferentes possibilidades de desenvolvimento da narrativa | `historia.missoes`, `nucleo.salvar` | pronto | — |
| HIS-14 | História original | `historia.dialogos`, `historia.missoes` | pronto | — |
| HIS-15 | Campanha com começo, desenvolvimento e conclusão, por capítulos | `historia.campanha` | parcial | Faltam os Capítulos 2, 3 e 4. |

### Personagem

| ID | Requisito | Sistemas | Estado | Falta |
|---|---|---|---|---|
| PER-01 | Terceira pessoa | `jogo.movimento`, `jogo.camera` | pronto | — |
| PER-02 | Andar, correr e disparar | `jogo.movimento` | pronto | — |
| PER-03 | Agachar | `jogo.movimento` | pronto | — |
| PER-04 | Animações naturais (geradas por código na base; as finais são FIN-02) | `arte.personagens`, `jogo.movimento` | pronto | — |
| PER-05 | Sistema de cobertura | `jogo.confronto` | pronto | — |
| PER-06 | Interação com portas e objetos | `jogo.interacao` | pronto | — |
| PER-07 | Vida e danos | `jogo.saude` | pronto | — |
| PER-08 | Inventário e equipamentos | `ui.caderno`, `jogo.confronto` | pronto | — |

### Veículos

| ID | Requisito | Sistemas | Estado | Falta |
|---|---|---|---|---|
| VEI-01 | Carros, motos, viaturas e veículos civis | `jogo.frota`, `jogo.motos`, `arte.carrocerias` | pronto | — |
| VEI-02 | Direção | `jogo.direcao`, `jogo.motos` | pronto | — |
| VEI-03 | Entrar e sair | `jogo.direcao`, `jogo.motos` | pronto | — |
| VEI-04 | Trânsito urbano | `ia.transito`, `ia.onibus` | pronto | — |
| VEI-05 | Pedestres e motoristas controlados por IA | `ia.transito`, `ia.npc` | pronto | — |
| VEI-06 | Perseguições | `jogo.fuga_carro`, `jogo.fuga_pe` | pronto | — |
| VEI-07 | Garagens e seleção de veículos | `jogo.garagem` | pronto | — |

### Trabalho policial

| ID | Requisito | Sistemas | Estado | Falta |
|---|---|---|---|---|
| POL-01 | Identificação de suspeitos, por conduta e evidência | `jogo.abordagem`, `jogo.encostar` | pronto | — |
| POL-02 | Abordagens | `jogo.abordagem` | pronto | — |
| POL-03 | Sistema de ocorrências | `jogo.chamados` | pronto | — |
| POL-04 | Investigação | `historia.investigacao` | pronto | — |
| POL-05 | Coleta de evidências | `historia.investigacao`, `ui.caderno` | pronto | — |
| POL-06 | Prisões | `jogo.custodia`, `jogo.abordagem` | pronto | — |
| POL-07 | Patrulhamento | `jogo.chamados`, `jogo.parceiro` | pronto | — |
| POL-08 | Operações fictícias | `historia.operacao` | pronto | — |
| POL-09 | Progressão profissional do protagonista | `nucleo.carreira`, `jogo.garagem` | pronto | — |

### Combate

| ID | Requisito | Sistemas | Estado | Falta |
|---|---|---|---|---|
| COM-01 | Combate em terceira pessoa | `jogo.confronto` | pronto | — |
| COM-02 | Armas e equipamentos fictícios | `jogo.confronto` | pronto | — |
| COM-03 | Animações de disparo e recarga | `jogo.confronto`, `arte.personagens` | pronto | — |
| COM-04 | Precisão e dano | `jogo.confronto` | pronto | — |
| COM-05 | Inteligência de quem enfrenta e de quem ajuda | `jogo.confronto`, `jogo.parceiro` | pronto | — |
| COM-06 | Rendição e prisão | `jogo.confronto`, `jogo.custodia` | pronto | — |
| COM-07 | Resolver sem confronto | `jogo.confronto`, `historia.operacao` | pronto | — |

### Inteligência artificial

| ID | Requisito | Sistemas | Estado | Falta |
|---|---|---|---|---|
| IA-01 | Pedestres que circulam pela cidade | `ia.multidao`, `ia.npc` | pronto | — |
| IA-02 | Motoristas que respeitam o trânsito e reagem | `ia.transito` | pronto | — |
| IA-03 | Policiais aliados | `jogo.parceiro`, `jogo.apoio` | pronto | — |
| IA-04 | Personagens suspeitos | `jogo.abordagem`, `jogo.confronto` | pronto | — |
| IA-05 | Personagens das missões | `historia.missoes`, `ia.npc` | pronto | — |
| IA-06 | Civis que reagem ao ambiente | `ia.npc` | pronto | — |
| IA-07 | Rotinas e comportamentos próprios | `ia.rotina`, `ia.trabalho` | pronto | — |
| IA-08 | Comportamento conforme a região, a hora e a situação | `ia.rotina`, `ia.trabalho`, `ia.transito` | pronto | — |
| IA-09 | Cidade viva | `ia.multidao`, `ia.transito`, `arte.som` | pronto | — |
| IA-10 | Surgimento e gestão de NPCs com memória sob controle | `ia.multidao`, `mundo.streaming` | pronto | — |

### Dia, noite e clima

| ID | Requisito | Sistemas | Estado | Falta |
|---|---|---|---|---|
| CLI-01 | Ciclo de 24 horas | `mundo.clima` | pronto | — |
| CLI-02 | Nascer e pôr do sol | `mundo.clima` | pronto | — |
| CLI-03 | Iluminação noturna | `mundo.luzes` | pronto | — |
| CLI-04 | Movimento da cidade conforme o horário | `ia.rotina`, `ia.transito` | pronto | — |
| CLI-05 | Chuva tropical | `mundo.clima` | pronto | — |
| CLI-06 | Neblina | `mundo.clima` | pronto | — |
| CLI-07 | Variações climáticas | `mundo.clima` | pronto | — |
| CLI-08 | Poças e reflexos | `mundo.clima`, `arte.materiais` | pronto | — |
| CLI-09 | Som ambiente: trânsito, conversa, comércio, praia, chuva, sirene | `arte.som` | pronto | — |

### Arte e câmera

| ID | Requisito | Sistemas | Estado | Falta |
|---|---|---|---|---|
| ART-01 | Modelos 3D detalhados (na base, gerados por código; os finais são FIN-02) | `arte.construcoes`, `arte.personagens`, `arte.carrocerias` | pronto | — |
| ART-02 | Texturas de boa qualidade (na base, por sombreador) | `arte.materiais` | pronto | — |
| ART-03 | Iluminação realista | `mundo.clima`, `mundo.luzes` | pronto | — |
| ART-04 | Vegetação tropical | `mundo.mobiliario` | pronto | — |
| ART-05 | Arquitetura brasileira | `arte.construcoes` | pronto | — |
| ART-06 | Movimento de gente e veículos sem parecer boneco | `arte.personagens`, `jogo.motos` | pronto | — |
| ART-07 | Efeitos de partículas | `mundo.clima`, `jogo.direcao` | pronto | — |
| ART-08 | Sombras e reflexos | `arte.materiais`, `nucleo.qualidade` | pronto | — |
| ART-09 | Interface moderna e minimalista | `ui.base`, `ui.hud` | pronto | — |
| ART-10 | Câmera em terceira pessoa que não atravessa parede | `jogo.camera` | pronto | — |
| ART-11 | Qualidade visual escalável | `nucleo.qualidade` | pronto | — |

### Interface

| ID | Requisito | Sistemas | Estado | Falta |
|---|---|---|---|---|
| UI-01 | Menu principal | `ui.menus` | pronto | — |
| UI-02 | Novo jogo e continuar | `ui.menus`, `nucleo.salvar` | pronto | — |
| UI-03 | Seleção de capítulos | `ui.menus` | pronto | — |
| UI-04 | Configurações | `ui.menus` | pronto | — |
| UI-05 | Menu de pausa | `ui.menus` | pronto | — |
| UI-06 | Mapa interativo | `ui.menus`, `mundo.mapa2d`, `jogo.rota` | pronto | — |
| UI-07 | Minimapa | `ui.hud`, `mundo.mapa2d` | pronto | — |
| UI-08 | Indicadores de vida e equipamento | `ui.hud` | pronto | — |
| UI-09 | Registro de missões | `ui.caderno` | pronto | — |
| UI-10 | Inventário | `ui.caderno` | pronto | — |
| UI-11 | Notificações | `ui.hud` | pronto | — |
| UI-12 | Legendas | `ui.hud` | pronto | — |
| UI-13 | Configurações de áudio e vídeo | `ui.menus`, `nucleo.qualidade` | pronto | — |
| UI-14 | Identidade visual própria, com a marca UCS | `ui.base` | pronto | — |

### Economia e atividades

| ID | Requisito | Sistemas | Estado | Falta |
|---|---|---|---|---|
| ECO-01 | Sistema de economia | `jogo.economia` | parcial | O soldo entra e se gasta no comércio, na roupa e na barbearia, e aceitar propina custa caro; falta a oficina (F4.6c). |
| ECO-02 | Estabelecimentos que funcionam | `mundo.lojas`, `jogo.economia` | parcial | Compra-se nas lojas com interior, na feira e na rua, e corta-se o cabelo; falta a oficina (F4.6c). |
| ATV-01 | Atividades secundárias | `jogo.atividades` | planejado | Tudo. |

### Plataformas

| ID | Requisito | Sistemas | Estado | Falta |
|---|---|---|---|---|
| PLA-01 | Windows 10 e 11 | `entrega.windows` | parcial | Abre e joga no Wine; nunca foi aberto num Windows de verdade. |
| PLA-02 | Teclado e mouse | `nucleo.entrada` | pronto | — |
| PLA-03 | Controle | `nucleo.entrada` | pronto | — |
| PLA-04 | Gráficos configuráveis | `nucleo.qualidade`, `ui.menus` | pronto | — |
| PLA-05 | Diferentes resoluções | `ui.base` | pronto | — |
| PLA-06 | Android | `entrega.android` | parcial | Predefinição de exportação pronta; nenhum APK gerado nem aberto em aparelho. |
| PLA-07 | Possibilidade de iOS | `entrega.ios` | planejado | Tudo: fica com a versão Unity. |
| PLA-08 | Controles virtuais na tela | `ui.toque` | parcial | Prontos e testados com toque simulado; falta um aparelho. |
| PLA-09 | Interface adaptada ao toque | `ui.toque`, `ui.base` | parcial | Conferida em seis formatos de tela; falta um aparelho. |
| PLA-10 | Configurações gráficas reduzidas | `nucleo.qualidade` | pronto | — |
| PLA-11 | Otimização de memória, processamento e bateria no celular | `nucleo.qualidade`, `entrega.android` | parcial | Perfil Baixo medido só em computador. |
| PLA-12 | Versão principal para PC, em Unreal Engine | `entrega.conteudo`, `entrega.unreal` | planejado | Tudo: começa com o pacote de conteúdo (CP-01). |
| PLA-13 | Versão para celular, em Unity | `entrega.conteudo`, `entrega.unity` | planejado | Tudo: começa com o pacote de conteúdo (CP-01). |

### Arquitetura e franquia

| ID | Requisito | Sistemas | Estado | Falta |
|---|---|---|---|---|
| ARQ-01 | Módulos independentes, com documentação | `nucleo.eventos`, `qa.estudio` | pronto | — |
| ARQ-02 | Sem script gigante, código duplicado ou dependência à toa | `qa.estudio` | pronto | — |
| ARQ-03 | Sistemas reutilizáveis de personagem, veículo, missão, IA, mapa e interface | `nucleo.eventos`, `historia.missoes`, `ui.base` | pronto | — |
| ARQ-04 | Versões controladas, com teste automático | `qa.bateria`, `qa.robos` | pronto | — |
| ARQ-05 | Conteúdo em dados, que qualquer engine lê | `entrega.conteudo` | parcial | Já está em JSON, e modelos, sons e mapa já saem para as duas; falta o pacote com versão e a conferência do outro lado. |
| ARQ-06 | Partida salva atravessa versões | `nucleo.salvar` | pronto | — |
| EXP-01 | Base para outras cidades, protagonistas e histórias | `mundo.mapa`, `historia.missoes` | parcial | Mapa, missões e personagens são dados; nunca foi provado com outra cidade ou protagonista. |

### Acabamento

| ID | Requisito | Sistemas | Estado | Falta |
|---|---|---|---|---|
| FIN-01 | Desempenho medido e ajustado em aparelhos de verdade | `qa.avaliacao`, `entrega.windows`, `entrega.android` | planejado | O teste que mede já está no menu do jogo; falta rodá-lo num PC com placa de vídeo e num celular. |
| FIN-02 | Arte final: modelos, texturas e animações | `entrega.unreal`, `entrega.unity` | planejado | A arte da base é gerada por código; a final nasce nas versões Unreal e Unity. |
| FIN-03 | Vozes gravadas e trilha final | `historia.dublagem` | planejado | 397 falas com chave de voz, nenhuma gravada. |
| FIN-04 | Acessibilidade e outros idiomas | `ui.menus`, `ui.base` | parcial | Faltam trocar os comandos, modo para daltonismo e textos em outros idiomas. |
| FIN-05 | Jogo testado em PC e em Android de verdade | `entrega.windows`, `entrega.android` | planejado | Depende de máquinas que o ambiente de desenvolvimento não tem. |
