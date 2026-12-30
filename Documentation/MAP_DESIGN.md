# Planejamento do mapa

A planta do Rio fictício: o que está de pé, com que medidas se constrói, para onde a cidade cresce e o passo a passo de
uma região nova. O caráter de cada bairro está em [WORLD_BIBLE.md](WORLD_BIBLE.md); rua por rua, ponto por ponto, em
[docs/02_MAPA_RIO.md](../docs/02_MAPA_RIO.md).

## 1. Princípios

1. **Comprimir a distância, nunca a relação.** A cidade real cabe em um oitavo do tamanho, mas a favela continua colada
   no asfalto, a praia continua acabando na pedra e o morro continua separando dois mundos.
2. **Todo quarteirão tem um motivo para ser visitado**: alguém, uma loja, um atalho, uma vista, um caso.
3. **Três jeitos de chegar** a qualquer lugar de história: um óbvio, um quieto, um que se descobre.
4. **Marco à vista.** De qualquer ponto se enxerga algo que diz onde se está: a Pedra, os Arcos, o guindaste, o mar.
5. **O mapa é dado.** Quem desenha a cidade escreve JSON; nenhuma coordenada mora no código.
6. **Lugar fechado é lugar com dono**, não parede invisível: portão, muro, obra, água funda, placa.

## 2. O que já existe

Seis bairros em 1,6 × 1,1 km (x de −600 a 1010, z de −640 a 470), sem carregamento entre eles.

| Bairro (`id`) | Onde (x; z) | Quadra típica | Fachada | Faz o papel de |
|---|---|---|---|---|
| Praia da Princesa (`praia`) | −640…640; 196…480 | faixa contínua | 10 a 16 andares | cartão-postal, corrida, vista aberta |
| Princesa (`princesa`) | −640…640; −150…196 | 110 × 88 m | 3 a 13 andares, comércio embaixo | cidade de todo dia |
| Centro Velho (`centro`) | −640…−110; −600…−150 | 90 × 60 a 90 m | 2 a 4 andares e algumas torres | instituições: base, delegacia |
| Arcos (`arcos`) | −110…640; −600…−150 | 100 × 60 a 90 m | casario | noite, ligação com o morro |
| Morro do Sabiá (`sabia`) | encosta de −40…330; −470…−15 | escadaria e beco | 912 casas, laje sobre laje | casa de Ventura; a pé, sem carro |
| Porto Novo (`porto`) | 186…1010; −640…−290 | 100 × 60 m | armazém, casario, via elevada | trabalho, carga, segundo capítulo da história |

**Ligações:** Princesa e Centro se tocam na Avenida Central; o morro desce por escadaria para Princesa e por ladeira
para os Arcos; o Porto se liga à orla pelo Túnel da Pedra e pelo Elevado Mestre Quirino (727 m, a 7,6 m do chão), e ao
Centro por três ruas. A saída da cidade fica a **oeste**, pela Avenida Oceânica e pela Avenida Central: é por lá que ela
cresce.

**Lugares com nome** (o ID é o que missão, cena e chamado usam):

<!-- gerado: ids lugar -->
| ID | Nome |
|---|---|
| `hospital_porto` | Hospital Municipal do Porto |
| `base_porto` | Base Avançada do Porto |
| `terminal_porto` | Terminal do Porto |
| `feira_elevado` | Feira do Elevado |
| `oficina_pilha` | Oficina do Pilha |
| `pista_elevado` | Pista do Elevado |
| `largo_estiva` | Largo da Estiva |
| `mirante_estiva` | Mirante da Estiva |
| `praca_cais` | Praça do Cais |
| `armazens_cais` | Armazéns do Cais |
| `barracao_unidos` | Barracão da Unidos do Sabiá |
| `ferro_velho` | Ferro-velho do Galego |
| `vigia_feira` | Mesa da feira, de frente para o ferro-velho |
| `patio_desmanche` | Pátio do ferro-velho |
| `base_patio` | Base do Grupamento Carcará |
| `loja_conecta` | Conecta Cell |
| `area_investigacao` | Área da ocorrência |
| `entrada_sabia` | Entrada do Morro do Sabiá |
| `associacao` | Associação de Moradores |
| `casa_diego_porta` | Casa de porta azul |
| `viatura_sabia` | Viatura do Sgt. Pacheco |
| `mirante_sabia` | Mirante do Sabiá |
| `upa` | UPA 24h Princesa |
| `delegacia` | Delegacia Distrital |
| `praca_rosario` | Largo do Rosário |
| `posto5` | Posto 5 |
| `arcos` | Arcos |
| `patio_boa_mare` | Pátio da Boa Maré |
| `patio_esquina` | Esquina da Rua do Rosário |
| `portao_boa_mare` | Portão da Boa Maré |
| `porta_boa_mare` | Porta lateral da Boa Maré |
<!-- fim -->

## 3. Medidas de construção

Valem para as três versões: uma porta de 2,1 m tem 2,1 m em qualquer engine. São as que a cidade pronta usa.

| Coisa | Medida | Por quê |
|---|---|---|
| Ventura | 1,76 m de altura, 0,60 m de largura | tudo se mede por ele |
| Degrau que se sobe andando | até 0,42 m, de frente | meio-fio (0,16 m) e escada (0,20 m) nunca travam |
| Degrau solto numa passagem | até 0,20 m; acima disso, rampa | medido: mais alto que isso, Ventura só sobe de frente, e quem vem de viés trava |
| Passagem a pé | 1,2 m no mínimo; 2,4 m para duas pessoas se cruzarem | os becos têm 2,4 m, a escadaria principal 3,2 m |
| Inclinação máxima a pé | 0,92 m por metro | mais que isso vira pedra ou muro |
| Rua de bairro | 8 a 9 m de pista, calçada de 3,0 a 3,6 m | uma faixa, mão única, carro parado dos dois lados |
| Avenida | 16 m (duas faixas por sentido); 26 m com canteiro | quatro faixas; dela não se vira à esquerda |
| Via elevada | 16 m, sem calçada e sem parada | — |
| Porta de casa; de loja | 1,0 × 2,1 m; 2,0 × 2,6 m | a câmera entra junto |
| Andar: residencial; casario; morro; escritório | 2,95 m; 3,5 m; 2,75 m; 3,6 m | térreo com loja: 4,2 m |
| Poste de rua; de avenida; colonial | 7,4 m; 9,4 m; 4,1 m | — |
| Proteção baixa; alta | até 1,42 m; acima disso | decide se dá para mirar por cima |
| Sala de interior | pé-direito de 3,4 m em loja e repartição, 2,5 m em casa do morro | a câmera e duas pessoas conversando |
| Lugar de operação | 45 a 90 m de lado, três entradas, nenhuma linha de visão de ponta a ponta | a Boa Maré tem 76 × 46 m; o ferro-velho, uma quadra |

Eixos e unidades: x para leste, z para o sul, y para cima, em metros; ângulo em graus, 0 para o norte e 90 para o oeste.
A conversão para Unreal e Unity está em [CROSS_PLATFORM.md](CROSS_PLATFORM.md#5-eixos-unidades-e-ângulos).

## 4. O que faz um lugar funcionar

Um lugar só está pronto quando responde sim a todas:

- [ ] Alguém mora, trabalha ou passa por ali, com horário?
- [ ] Dá para reconhecer de olhos fechados (som) e de longe (silhueta)?
- [ ] Dá para chegar a pé, e de carro se a rua permite, sem empacar?
- [ ] À noite tem luz com motivo, e na chuva muda alguma coisa?
- [ ] O mapa mostra, com nome e ícone?
- [ ] Tem pelo menos um motivo para voltar (loja, chamado, atividade, vista, conversa)?
- [ ] Passa nas [regras de representação](WORLD_BIBLE.md#9-representação)?

## 5. Plano mestre

**Encaixe proposto**, a confirmar quando cada região entrar no roadmap. A cidade de hoje é a mancha cheia; o resto é
intenção. Coordenadas em metros, no mesmo sistema.

```
                               serra, ao norte (só paisagem)
   ┌───────────────┬──────────────────┬─────────────────────────┐
   │  ZONA OESTE   │ FLORESTA DA SERRA│       ZONA NORTE        │ 2ª comunidade
   │  Capítulo 2   │ mata, mirante    │ trem, viaduto, quintal  │ na beira da baía
   │  via expressa ├──────────────────┼────────────┬────────────┤ (Capítulo 3)
   │               │  LAGOA SERENA    │CENTRO VELHO│ PORTO NOVO │▒▒▒▒▒▒
   ├───────────────┤                  │▓▓▓ ARCOS ▓▓│▓▓▓▓▓▓▓▓▓▓▓▓│▒ baía ▒
   │  BARRA NOVA   ├──────────────────┼────────────┤  morro ▓▓▓▓│▒▒▒▒▒▒
   │  condomínio,  │ IPAÚNA           │ PRINCESA ▓▓│▓▓▓▓▓▓▓▓▓▓▓▓│▒▒▒▒▒▒
   │  praia longa  │ E ALTO LEBLON    │▓▓▓▓▓▓▓▓▓▓▓▓│▓▓▓▓▓▓▓▓▓▓▓▓│▒▒▒▒▒▒
   └───────────────┴──────────────────┴────────────┴────────────┘
        mar aberto, ao sul            x = −600                x = 1010
```

| Ordem | Região | Encaixe | Tamanho | O que traz de novo | Para quê | Requisitos |
|---|---|---|---|---|---|---|
| 1 | **Zona Oeste** | a oeste, por via expressa a partir da Avenida Central | 1,2 × 0,9 km | via expressa, comércio de bairro, conjunto, shopping pequeno | Capítulo 2 | MAP-06, MAP-08 |
| 2 | **Segunda comunidade** (nome a decidir) | ao norte do Porto, na beira da baía | 0,5 × 0,4 km | palafita e aterro, barco, ponte; plana, ao contrário do Sabiá | Capítulo 3 | MAP-09 |
| 3 | **Alto do Sabiá** | dentro do mapa atual, do topo do morro à Pedra | 0,4 × 0,4 km | mata em que se anda, trilha, segundo mirante | exploração, Capítulo 4 | MAP-07 |
| 4 | **Ipaúna e Alto Leblon**, **Lagoa Serena** | a oeste de Princesa, seguindo a orla | 1,2 × 0,9 km | zona nobre, praia com ilha à vista, volta da Lagoa | variedade, atividades | MAP-02, MAP-04 |
| 5 | **Zona Norte** | ao norte do Centro | 1,0 × 0,8 km | linha de trem, viaduto, quintal, campo | variedade | MAP-09 |
| 6 | **Barra Nova** | depois da Zona Oeste, no mar | 1,2 × 0,6 km | avenida larga, condomínio, praia longa | velocidade | MAP-04, MAP-06 |
| 7 | **Floresta da Serra** | entre a Lagoa e a Zona Norte | 0,8 × 0,8 km | estrada sinuosa, cachoeira, neblina | direção, vista | MAP-06, MAP-07 |

**Por que a história manda na ordem:** uma região sem missão é cenário caro. Cada uma entra junto com o capítulo que a
usa.

**Em qual versão construir:** a planta, os dados e a prova das mecânicas são feitos aqui, na base. O visual final, com
modelos e materiais de cada engine, é feito na versão Unreal e na Unity a partir dos mesmos dados.

## 6. Como acrescentar uma região

O Porto Novo é o modelo a seguir. Nesta ordem, testando a cada passo:

1. **Papel antes de JSON.** Escreva em [WORLD_BIBLE.md](WORLD_BIBLE.md) a ficha do bairro e desenhe as ruas numa grade
   de 10 m. Aprove o traçado antes de construir.
2. **Arquivo da região** em `data/world/<id>.json`, com `id`, `name`, `seed`, `bounds`, `area` e `districts` (nome,
   subtítulo, cor no mapa e `rumos`: para onde se diz que alguém fugiu). Acrescente o caminho em `regions`, no arquivo
   da primeira região. **Não mude `seed` nem `bounds` das que existem**: a cidade já pronta seria outra.
3. **Relevo e água**: `hills`, `cuts`, `bay` ou `coast`.
4. **Ruas**: `grids`, com largura, calçada, nomes e `flow` (a mão de cada rua); `ways` para túnel e via elevada. Rode
   `python3 tools/studio/ucs.py foto mapa` e veja a planta.
5. **Quadras com planta própria**: um arquivo por quadra em `data/world/<id>/`, em metros a partir do centro dela.
6. **Lugares** (`pois`), com ID novo, e os que atendem o jogador (`care`, `custody`).
7. **Gente**: `residents`, `npcs`, `posts` (quem trabalha ali), ofícios novos em `data/narrative/oficios.json` e falas
   do bairro em `data/narrative/barks.json`.
8. **Trânsito e ônibus**: faixas saem das ruas; uma linha nova entra em `data/world/onibus.json`.
9. **Som**: um som ou camada que só exista ali (`data/world/sons.json`).
10. **Chamados** que só acontecem ali: `lugar`, `em` e `horas` em `data/police/chamados.json`.
11. **Testes**: `python3 tools/studio/ucs.py teste dados`, depois `paths`, `vehicle`, `traffic`, `bus`, `calls` e
    `streaming`.
12. **Medir** o carregamento e o quadro no bairro novo, nos quatro perfis, e anotar em `docs/PROGRESSO.md`.
13. **Fotos** de dia, à noite e com chuva, conferidas com a ficha do passo 1.
14. **Registrar**: `systems.json`, `ids.csv` (com `ucs.py gerar`), a seção 2 deste documento e `docs/02_MAPA_RIO.md`.

## 7. Orçamento de uma região

| O quê | Limite | Hoje |
|---|---|---|
| Tempo a mais no carregamento | 1,5 s por região na máquina de referência | cidade inteira em 6,2 s |
| Memória da camada base | 15 MB por região | 26 MB na cidade inteira |
| Detalhe em volta do jogador | o mesmo de hoje, com a região cheia | 33 MB |
| Scripts e física por quadro no bairro novo | igual ou menor que na avenida cheia | [tabela](TESTING_GUIDE.md#6-medir-desempenho) |
| Quadras com planta própria | 8 a 14 por região: o resto vem do gerador | 13 no Porto |
| Interiores que se abrem | um por motivo de jogo | loja, casa, delegacia, escritórios e 155 comércios |

## 8. Ferramentas

| Para | Use |
|---|---|
| ver a planta | `python3 tools/studio/ucs.py foto mapa` |
| ver a cidade de pontos fixos, na hora e no clima que quiser | `python3 tools/studio/ucs.py foto mundo 18.5 chuva` |
| conferir o layout sem abrir janela | `tools/inspect_layout.tscn` e `tools/layout_dump.tscn` |
| medir o carregamento por etapa | `tools/build_world.tscn` |
| percorrer tudo a pé, sem empacar | `python3 tools/studio/ucs.py teste paths` |
