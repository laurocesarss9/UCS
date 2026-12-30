# Guia de testes e validação

Uma funcionalidade só está pronta depois de testada. Este guia diz o que rodar, como escrever teste, o que olhar com os
próprios olhos e quando se pode dizer "pronto".

Atalho usado aqui: `ucs` quer dizer `python3 tools/studio/ucs.py`.

## 1. O caminho de toda mudança

| Quando | Rode | Tempo |
|---|---|---|
| antes de mexer | `ucs impacto <arquivo>`: o que pode quebrar e o que testar | segundos |
| a cada edição de script | `ucs compilar` | 5 s |
| mexeu em `data/` | `ucs teste dados` | 5 s |
| terminou um pedaço | `ucs teste <nome> _caso` do que mudou | segundos a 2 min |
| terminou a mudança | `ucs testes` (o que cobre o que mudou) e `ucs testes --rodar` | minutos |
| antes de entregar | `ucs portao` | minutos |
| antes de juntar ou fechar etapa | `ucs portao --completo` (a bateria inteira) | cerca de 50 minutos |

Teste que falha se conserta **antes** de seguir. Se a falha já existia, prove rodando a versão anterior e registre.

**Máquina:** no máximo três jogos ao mesmo tempo. As ferramentas `ucs` guardam vaga sozinhas, até entre agentes; quem
abre o Godot na mão fura a fila.

## 2. A bateria

`tests/run_all.sh` roda tudo sem janela, cada etapa num processo, com limite de tempo: importar, compilar, dados, cada
sistema e, no fim, o robô jogando a campanha inteira por vários caminhos.

- `ucs bateria` roda tudo. `ucs etapa 'motos_.*' dados` roda só as etapas de nome parecido.
- Registros em `build/estudio/registros/`. O cabeçalho do próprio `tests/run_all.sh` diz o que cada família cobre.
- Todo teste e todo caso **precisa** estar na lista de `tests/run_all.sh`. O validador de dados reprova o que ficou de
  fora.
- Etapa que passa do limite reprova: programa preso é falha, não demora.

## 3. Escrever um teste

Modelo mínimo. Copie o jeito de um teste parecido em `tests/`:

```gdscript
extends "res://tests/game_test.gd"
## Garagem: escolher um veículo no quadro de chaves e encontrá-lo na vaga de saída.

const CASES := ["_escolher", "_patente", "_salvar"]


func _ready() -> void:
	tag = "garagem"
	var only := OS.get_cmdline_user_args()
	if not await _start_shift(9.0):
		return
	for test: String in CASES:
		if only.is_empty() or only.has(test):
			await call(test)
	_finish()


func _escolher() -> void:
	# arruma a situação, faz o gesto do jogador, espera a condição e confere o que mudou
	await _until(func() -> bool: return player.ride != null, 6.0)
	_check(player.ride != null, "Ventura não está no veículo que escolheu")
```

**Regras:**

1. **Teste o que o jogador vê**, não a variável de dentro: chegou, abriu, ouviu, salvou, voltou.
2. **Espere condição, não tempo:** `_until(condição, limite)`. Tempo fixo quebra em máquina cheia.
3. **Mensagem de falha que diga o que aconteceu**, com número: "parou a 7,2 m da faixa (limite 4)".
4. **Sorteio preso:** semente fixa ou resultado forçado. Teste que às vezes falha não é teste.
5. **Casos separados e curtos.** Cada um arruma o que precisa e funciona sozinho.
6. **O defeito primeiro:** conserto de problema começa por um caso que falha por causa dele.
7. Trânsito parado (`traffic.set_physics_process(false)`), relógio parado e chamados desligados, quando não são o
   assunto.

**Armadilhas já pagas** (a lista completa, com o porquê, está na Skill `qa-testing`):

- Erro de script trava a cena até o limite: compile antes de rodar.
- A compilação não pega método inexistente em valor sem tipo, nem erro de sombreador.
- Nome de caso errado dá zero verificações, e zero verificações não é sucesso.
- `player.teleport()` encerra ocorrências. Para mover dentro de uma cena, mude `global_position`.
- A multidão reaproveita corpos: compare `person_seed`, não o nó.
- Depois de `await get_tree().physics_frame`, a física daquele quadro ainda não rodou.

## 4. Robôs que jogam

O robô termina capítulos sozinho e confere cada passo. É o teste que mais se parece com um jogador.

```bash
python3 tools/studio/ucs.py robo --missao=m01_boa_mare
```

- Um capítulo novo só está pronto quando o robô chega a **todos** os desfechos, investigando e não investigando.
- `--bot` também roda no jogo exportado: é assim que se prova um pacote.
- O robô não substitui gente: ele não sabe se foi divertido, claro ou bonito.

## 5. Fotos de conferência

`ucs foto <nome>` desenha o jogo sem placa de vídeo e grava as imagens em `build/estudio/fotos/<nome>/`.

| Mexeu em | Fotos |
|---|---|
| interface | `ui` |
| personagem, rosto | `character`, `face` |
| veículo, moto, direção | `vehicle`, `moto`, `drive` |
| trânsito, multidão, rotina | `traffic`, `crowd`, `routine` |
| trabalho policial | `police`, `call`, `custody`, `chase`, `combat` |
| história e conversa | `story`, `talk`, `evidence` |
| mapa e ambiente | `mundo`, `mapa`, `shop` |

**Abra as imagens.** Procure: coisa cortada, atravessada, flutuando ou afundada; costura; cor estourada; texto que não
cabe; gente olhando para o nada; igual ao que era antes onde nada devia mudar. Efeito visual novo se confere também com
`--render mobile` e `--render gl_compatibility`. No de celular, abra pelo `ucs foto`: ele desliga a otimização da placa
simulada (`GALLIVM_PERF=nopt`), que tira o sol de parte dos objetos e parece defeito do jogo.

As fotos do README usam a mesma ferramenta, com o jogo em 1920 × 1080 e o perfil Alto.

## 6. Medir desempenho

`ucs medir <nome> [--perfil baixo]`, com `traffic`, `crowd`, `police` ou `vehicle`. Mede o custo de **scripts e física**
por quadro, sem desenho: este ambiente não tem placa de vídeo. Nada mais pode estar rodando.

**Tabela de referência** (milissegundos por quadro, `ucs medir traffic`, 4 núcleos):

| Perfil (carros na rua) | Avenida vazia | Hora do pico | Patrulha | Seis carros soltos | Feira do Porto | Patrulha no Porto |
|---|---|---|---|---|---|---|
| Baixo (18) | 2,3 | 3,0 | 3,9 | 3,8 | 2,8 | 3,7 |
| Médio (34) | 2,9 | 3,9 | 4,7 | 4,5 | 3,7 | 4,7 |
| Alto (56) | 3,7 | 5,4 | 6,4 | 6,0 | 4,7 | 5,6 |
| Ultra (80) | 4,1 | 7,0 | 8,0 | 6,6 | 5,3 | 6,7 |

- **Orçamento:** 8 ms no pior caso do Ultra, 4 ms no do Baixo. Carregar a cidade: 6,2 s.
- **Diferença até 0,3 ms é ruído.** Acima disso, compare a versão de antes e a de agora **na mesma hora**, na mesma
  máquina.
- Piorou mais que isso? Ou se conserta, ou se justifica em `docs/PROGRESSO.md` com o que se ganhou.
- Comportamento dos veículos: `ucs medir vehicle` contra o [catálogo](GAMEPLAY_SYSTEMS.md#catálogo), com 10% de
  tolerância.
- **O desenho nunca foi medido** numa placa de vídeo de verdade nem num celular (tarefas AP-01 e AP-02). É para isso o
  teste a seguir.

### O teste de desempenho, em qualquer aparelho

O próprio jogo mede. A câmera faz sempre a mesma volta, por sete lugares escolhidos pelo que pesam
(`data/performance/cenas.json`), com a rua viva em volta, e sai um relatório.

| De onde | Como |
|---|---|
| no jogo, em qualquer aparelho | no menu principal, **Configurações → Vídeo → Teste de desempenho**. Leva uns dois minutos. No fim, **Copiar relatório** leva tudo para a área de transferência |
| versão exportada, sem menu | `UCS_RioUnderworld.exe -- --avaliar` grava o relatório em `desempenho/`, na pasta de dados do jogo, e fecha. `--avaliar=<pasta>` escolhe outra |
| aqui, como se fosse um aparelho | `ucs avaliar --aparelho android_minimo`: abre com o perfil, a tela e o renderizador da [classe](CROSS_PLATFORM.md#11-perfis-e-classes-de-aparelho). `--cenas orla feira` faz só essas |
| entender um relatório | `ucs desempenho <arquivo>`: lugar por lugar, contra a meta da classe, quem segura e por onde começar. Dois arquivos: o que mudou entre eles |

| O que se quer saber | No relatório |
|---|---|
| quadros por segundo | `fps`, `fps_piores_1` (o 1% mais lento), `quadro_ms`, `acima_de_34_ms` e `acima_de_50_ms` |
| processador | `jogo_ms` (scripts e física), `desenho_ms` (preparo do desenho) e `nucleos` (quantos trabalharam, em média; Linux e Android) |
| placa de vídeo | `placa_ms`; 0 quando o aparelho não informa |
| memória | `memoria_mb`, do sistema; `video_mb`, da engine |
| carregamento | `abrir_s` (do começo até a cidade pronta) e `montar_ms` (chegar de uma vez a um lugar) |
| gente e carros | `gente` (completa), `figurantes`, `carros` |
| tamanho da cena | `objetos`, `desenhos`, `triangulos`, `celulas` |

- **O relatório não identifica ninguém:** diz o aparelho e a engine, nunca nome, pasta ou número de série.
- **Sem placa de vídeo só valem as contagens.** O relatório sabe disso (`por_software`) e a conferência ignora o resto.
- **O que anda na rua é sorteado:** compare médias, não quadros.
- No celular, comece pelo botão do menu. Trocar de aplicativo no meio encerra o teste.

**As contagens de hoje**, no lugar mais pesado de cada classe (`ucs avaliar`, sem placa de vídeo):

| Classe (perfil) | Desenhos | Triângulos | Memória de vídeo | Gente | Carros | Acima do teto |
|---|---|---|---|---|---|---|
| Android mínimo (baixo) | 369, na avenida | 678 mil, na feira | 272 MB | 68 | 21 | triângulos, em 5 dos 7 lugares |
| Android recomendado (médio) | 418, na avenida | 1,50 milhão, na feira | 339 MB | 140 | 37 | triângulos, em 2 |
| Android forte (alto) | 553, na avenida | 4,36 milhões, na feira | 390 MB | 261 | 59 | triângulos, em 4 |
| PC mínimo (médio) | 422, na avenida | 1,44 milhão, na feira | 385 MB | 140 | 37 | — |
| PC recomendado (alto) | 743, na avenida | 4,34 milhões, na feira | 484 MB | 261 | 59 | — |
| PC forte (ultra) | 888, na avenida | 5,29 milhões, na feira | 649 MB | 344 | 82 | — |

O PC não tem teto de desenhos nem de triângulos: lá, o tempo de cada quadro decide. No celular, o excesso vem do chão,
dos carros parados e das barracas ([de onde vêm os
triângulos](../.claude/skills/optimization/references/onde-vai-o-tempo.md#de-onde-vêm-os-triângulos-no-celular)); fica para
a versão Unity resolver.

## 7. Os sete critérios de qualidade

`ucs portao` avalia a mudança por estes critérios e grava o resultado em `build/estudio/portao.md`. O que a máquina não
vê sai marcado `[olhar]`, e quem entrega diz o que viu.

| Critério | Passa quando | Quem confere |
|---|---|---|
| **1. Qualidade do código** | compila; tipado; uma responsabilidade por script, até 1.200 linhas; nenhuma camada furada; nada copiado; comentário diz o porquê | `ucs conferir codigo`, revisão |
| **2. Desempenho** | dentro da tabela da seção 6, no perfil mais baixo e no mais alto; nenhum quadro perdido novo | `ucs medir` |
| **3. Estabilidade** | testes do sistema e de quem o usa passam; nenhum erro no registro; funciona interrompido no meio | bateria |
| **4. Compatibilidade** | partida antiga abre; teclado, controle e toque; seis telas; três renderizadores; IDs e números registrados | `salvar`, `telas`, `ucs conferir ids numeros recursos` |
| **5. Consistência visual** | fotos conferidas de dia, de noite e na chuva; medida, cor e textura no estilo do UCS | `ucs foto` e os olhos |
| **6. Experiência do jogador** | se entende sem manual; cada ação responde na hora; falhar ensina e não trava; dá para desistir | robô e alguém jogando |
| **7. Integração** | quem usa o sistema continua funcionando; missão, chamado, som, mapa e salvamento sabem que ele existe; registro e documentos em dia | `ucs portao --completo` |

## 8. Pronto quer dizer

- [ ] faz o que a especificação e o requisito do GDD pedem, e nada além;
- [ ] tem teste automático, na lista de `tests/run_all.sh`, e ele falha quando a funcionalidade é desligada;
- [ ] `ucs portao` sem falha, e cada `[olhar]` olhado de verdade;
- [ ] nenhuma funcionalidade anterior mudou sem ter sido pedido;
- [ ] documentação, `systems.json`, IDs e números em dia: `ucs conferir` sem erro;
- [ ] progresso anotado em `docs/PROGRESSO.md`;
- [ ] gravado no ramo de trabalho, com mensagem que explica o porquê.

**Código escrito e não testado é trabalho em andamento.** Diga o que falta em vez de arredondar para "pronto".

## 9. Encontrou um problema

Registre: peça ao Claude ou use `ucs.py chamar registrar_defeito`. Ele ganha um número, como `BUG-001`, e fica em
[registry/bugs.json](registry/bugs.json) até o conserto, que cita o número no commit. O que escrever:

```
O quê:        o carona atravessa a porta quando a viatura para em ladeira
Como repetir: plantão, Rua da Bica, descer com Pacheco  (3 de 3 vezes)
Esperado:     Pacheco abre a porta e desce
Desde quando: não acontecia em <commit>
Gravidade:    trava o jogo | perde progresso | atrapalha | feio
Causa:        (depois de achar, em uma frase)
Teste:        partner_test _ladeira
```

1. **Repita** antes de mexer. Sem repetir, não há conserto, há palpite.
2. **Ache a causa**, não o sintoma. Conserto que só esconde volta.
3. **Escreva o teste que falha**, conserte com a menor mudança possível e rode também quem usa aquele sistema.
4. **Procure o mesmo erro em outros lugares**: `ucs buscar` e uma busca pelo trecho.

## 10. Preparar a máquina

| Precisa de | Como |
|---|---|
| Godot 4.8 | `python3 tools/studio/ucs.py instalar-godot` (Linux) ou godotengine.org, com a variável `GODOT` apontando para ele |
| Python 3.9 ou mais novo | só a biblioteca padrão |
| Desenhar fotos em servidor Linux | os pacotes abaixo |
| Gerar som ou adesivo de novo | `ffmpeg`, e os pacotes `numpy` e `pillow` do Python |
| Levar recursos para a Unreal e a Unity | `python3 tools/studio/ucs.py instalar-pipeline`, cerca de 1 GB ([esteira](ASSET_PIPELINE.md)) |
| Ensaiar os scripts da Unity | o SDK do .NET 8: `sudo apt-get install -y dotnet-sdk-8.0`, ou dotnet.microsoft.com |

```bash
sudo apt-get install -y xvfb mesa-vulkan-drivers libgl1-mesa-dri libegl1 libvulkan1 libxcursor1 libxinerama1 libxrandr2 libxi6 libasound2t64 libpulse0 fonts-dejavu-core
```

Primeira vez numa cópia nova: `ucs importar`, depois `ucs compilar` e `ucs teste dados`. Se os três passam, está tudo no
lugar.

**Sessão do Claude Code na nuvem:** ao abrir, escolha o ambiente **UCS**, que quem dirige o projeto já tem na conta. Ele
vem com tudo o que está na tabela e com o jogo importado, e deixa abrir a documentação da Epic e da Unity. Aberta num
ramo que ainda não tem `tools/studio/`, falta o Blender: `ucs instalar-pipeline`.

**Mensagens sem importância no registro:** as do ALSA (não há placa de som), `resources still in use at exit` e
`Condition "status < 0"`. Qualquer outro `ERROR` ou `SCRIPT ERROR` é problema.
