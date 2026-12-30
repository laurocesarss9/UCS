#!/usr/bin/env bash
# Bateria de testes automáticos do UCS: Rio Underworld (sem janela, roda em servidor/CI).
#   1. importa o projeto (gera o cache de classes e recursos)
#   2. compila todos os scripts GDScript
#   3. testa cada sistema, cada um num processo próprio:
#      dados        integridade de missões, diálogos, cinemáticas, itens, sons e mapa
#      sair         fechar com trabalho em segundo plano não deixa o programa preso
#      salvar       salvamentos das versões anteriores abrem nesta; arquivo cortado não se perde
#      streaming    carregamento do mapa por células
#      lojas        comércio com interior (salas, portas de enrolar, horários)
#      rotina       moradores com agenda, rede de pedestres, chuva, operação policial
#      trabalho     quem trabalha na rua do Porto Novo: postos e turnos, a carga nos braços, chuva, ficha, gente de serviço
#      sons         o que se ouve em cada lugar: cais, praia, túnel, gente conversando, gaivota, apito de navio, contêiner, solda
#      caminhos     por onde se anda a pé: chão na altura certa no morro, nada no meio, Ventura nas escadarias e no pé delas
#      multidao     nível de detalhe (figurantes de fundo, troca com NPCs, perfis)
#      calcada      quem se cruza a pé: cada um chega para o lado, sem entrar em parede nem descer do meio-fio
#      personagens  gerador de personagens (malhas válidas, rosto no lugar, orçamento, cache)
#      rostos       rostos vivos (boca, piscada, olhar, expressões, leitura labial das falas)
#      telas        menus, HUD e botões de toque em cada formato de tela: nada cortado nem sobreposto
#      avaliacao    o teste de desempenho que o jogo traz: as contas do relatório, do menu à volta e ao resultado
#      evidencias   anotar, ligar, exame em cada formato de tela, caderno por todos os controles
#      veiculos_*   malha das ruas, entrar e descer, gente de todo tamanho debaixo do teto, robô ao volante, batida,
#                   estacionados, salvamento; na pista, cada modelo anda e freia como diz a ficha dele;
#                   gente que sai da frente, atropelamento com e sem socorro, carro parado na calçada
#      motos_*      malha em cada nível de detalhe, o descanso, a curva que sai da inclinação, freio, meio-fio, a queda e
#                   levantar do chão; Ventura nela: montar, descer, cair junto, ser interrompido, rodar a cidade; o
#                   trabalho de moto: gente que sai da frente, mandar encostar, perseguir; e quem cai de uma moto do
#                   trânsito: derrubado por Ventura ou por quem foge, sozinho, parado, o socorro e a volta para ela
#      transito_*   sinais, motoristas que não batem nem furam o vermelho, pedestre que espera a vez;
#                   batida com e sem fuga, corredor para a sirene, tiro por perto, Ventura na frente;
#                   quem chegou primeiro ao cruzamento passa primeiro, mesmo sendo um ônibus;
#                   preso atrás de uma batida: recua, vira tudo, pede passagem na outra faixa;
#                   as motos na mistura do trânsito e no corredor, entre as filas paradas
#      onibus_*     as linhas, os pontos, parada com portas abertas, quem sobe e desce, a saída do ponto com a viatura
#                   passando, batida com passageiros
#      parada_*     mandar um carro encostar: quem Ventura vê errar, onde o carro para (até no túnel e no elevado), a
#                   conversa e cada desfecho; com uma moto: descer, tirar o capacete, conversar de pé e montar de novo; e
#                   na rua que sai do mapa
#      fuga_*       quem não para e foge de carro ou de moto: o cerco, os trancos, o esconderijo, a desistência, a
#                   corrida a pé
#      parceiro_*   quem patrulha com Ventura: a pé, no banco do carona, esquecido na rua, em cada ocorrência,
#                   o que diz e o que repara
#      custodia_*   levar o detido no banco de trás: as portas, a viagem, o balcão da delegacia e cada registro; no Porto
#                   Novo, a entrega na base e o atendimento no hospital
#      garagem      o quadro de chaves das duas bases: o que sai dele, o que cada patente libera, a vaga ocupada, o plantão que
#                   começa com o escolhido, a missão que cuida da própria viatura, quem reconhece a polícia num carro sem
#                   marca; conserto e munição nas duas bases
#      economia     a carteira que vai com a carreira, o soldo que só depende do tempo e da patente, quando ele entra, e as
#                   compras em cada tipo de balcão; o dinheiro aceito numa parada, o que ele custa e como se devolve
#      vestiario    a porta nas duas bases, a troca de roupa, o que a folga desliga e a farda liga de volta, cabelo e barba,
#                   partida salva e a missão que chama Ventura de farda
#      oficina      o carro de Ventura: a vaga nas duas bases, quem dirige o quê, amassados, sujeira e partida salva; de folga
#                   na rua, a batida paga do bolso, o socorro pelo celular e o carro retido de quem foi embora; a oficina do
#                   Pilha: entrar de carro, o orçamento, o conserto, a lavagem, quando não há serviço e o lembrete
#      descaracterizada_*, picape_*  o trabalho de rua com cada veículo que a patente libera: o parceiro no banco, o detido
#                   atrás, mandar encostar, a perseguição e os chamados de carro
#      lugares      quem cai acorda no atendimento mais perto, o curativo, e a volta de quem cai na baía, a pé ou de carro
#      apoio_*      viatura de apoio e ambulância pelo trânsito: fila, vermelho, rua sem saída, bloqueio, batida
#      policia      ficha, reação, revista, custódia, viatura de apoio, folha de serviço
#      chamados_*   cada tipo de chamado da Central, por todos os caminhos, até o desfecho, e os que só acontecem no
#                   Porto Novo, com quem trabalha lá; de viatura, o carro com
#                   queixa de furto (procurar pela placa, parar, o que há por trás) e a batida entre dois carros
#                   (as pistas, quem errou, quem se machucou, o trânsito que dá a volta)
#      perseguicao_* rua, praia, centro e morro; rendição, esconderijo, fuga
#      confronto_*  equipamento, cobertura, impasse conversado, tiroteio com robô, socorro
#      historia_*   o que a campanha usa na rua: ir de viatura a um lugar, o parceiro na missão, a conversa da viagem; a
#                   vigia de um portão, a prensa do ferro-velho e a operação com ela ligada; a perseguição de um
#                   personagem, por todos os desfechos
#      capitulo_*   Capítulo 1: operação nos três planos, queda, desistência, jogo salvo, rejogar
#   4. joga o Prólogo inteiro com o bot, nos três desfechos, investigando ou não, e termina um que
#      foi salvo na 0.1.0
#   5. joga as duas partes do Capítulo 1 inteiras com o bot, com planos diferentes, investigando ou não: na segunda, de
#      viatura até o Porto Novo, a vigia, a operação com a prensa ligada, a perseguição e o cais, por cada escolha
#   6. no plantão, o bot assume a viatura, atravessa a cidade, para um carro furtado e entrega quem dirigia na delegacia;
#      depois pega as chaves da moto no quadro da base e vai até a orla; de folga, troca de roupa, vai no carro de Ventura
#      até a oficina e paga o conserto e a lavagem
#   7. a esteira de recursos: peças do jogo e arquivos de fora viram as versões das três engines e são conferidos por
#      outro leitor, e os scripts dos projetos da Unreal e da Unity os leem sem o editor (os da Unity, com o SDK do
#      .NET). Só onde ela está instalada (ucs instalar-pipeline); onde não está, a etapa diz PULADO
#
# Uso: tests/run_all.sh
#   JOBS=3                    quantos testes ao mesmo tempo (padrão: núcleos menos um, até 4; JOBS=1, um por vez)
#   GODOT=/caminho/do/godot   outro executável
#   LOG_DIR=/pasta            onde ficam os registros
#   LIMITE=600                segundos por etapa: programa preso reprova, em vez de segurar a bateria
# Sai com código 1 se qualquer etapa falhar.
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
LOG_DIR="${LOG_DIR:-$(mktemp -d)}"
CORES="$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)"
JOBS="${JOBS:-$((CORES > 5 ? 4 : CORES > 1 ? CORES - 1 : 1))}"
LIMITE="${LIMITE:-600}"
mkdir -p "$LOG_DIR"
rm -f "$LOG_DIR"/*.falhou

com_limite() {
	if command -v timeout >/dev/null; then timeout -k 10 "$LIMITE" "$@"; else "$@"; fi
}

# passo NOME COMANDO...: roda, guarda o registro e diz como foi
passo() {
	local name="$1"; shift
	local log="$LOG_DIR/$name.log"
	local t0=$SECONDS
	if com_limite "$@" >"$log" 2>&1; then
		if grep -q "^PULADO" "$log"; then
			printf '  [pulado] %-33s %s\n' "$name" "$(grep -m1 "^PULADO" "$log")"
		else
			printf '  [ok]    %-34s %4ds\n' "$name" $((SECONDS - t0))
		fi
	else
		touch "$LOG_DIR/$name.falhou"
		printf '  [FALHA] %-34s %4ds  (log: %s)\n%s\n' "$name" $((SECONDS - t0)) "$log" \
			"$(grep -E "FALHA|ERRO|SCRIPT ERROR|Parse Error" "$log" | head -8 | sed 's/^/          /')"
	fi
}

# junto NOME COMANDO...: o mesmo, ao lado de outros (até JOBS de uma vez)
junto() {
	while [ "$(jobs -rp | wc -l)" -ge "$JOBS" ]; do sleep 0.3; done
	passo "$@" &
}

# em tempo simulado (60 passos por segundo de jogo), sem esperar o relógio
teste() { junto "$1" "$GODOT" --headless --fixed-fps 60 --path . "res://tests/$2_test.tscn" -- "${@:3}"; }
robo() { junto "$1" "$GODOT" --headless --fixed-fps 60 --path . -- --bot "${@:2}"; }

echo "UCS: Rio Underworld — testes automáticos ($JOBS por vez, registros em $LOG_DIR)"
passo importar           "$GODOT" --headless --path . --import
passo compilar_scripts   "$GODOT" --headless --path . res://tools/check_scripts.tscn

# os mais demorados primeiro, para o fim não esperar um só
robo  bot_cap1b_inteiro      --missao=m02_dois_pesos --plano=portao
teste confronto_reacoes      combat _stun _breaks_free _worsen _pickup _walk_away _street _no_reason
teste chamados_assalto       calls assalto
teste capitulo_operacao      chapter _doors _story _talked _silent
teste chamados_ajuda         calls mal_subito ronda promessa
teste veiculos_passeio       vehicle _malha _passeio _tunel
teste veiculos_uso           vehicle _entrar _descer _tamanhos _batida _estacionados _empurrao _interrompido _salvar
teste veiculos_gente         vehicle _desvio _contorno _socorro _fuga _assalto _rota
teste motos_fisica           moto _modelos _descanso _passeio _queda _derrubada _grupo
teste motos_piloto           moto _montar _andando _tombo _interrompida _rota _guardada
teste motos_gente            vehicle moto _desvio _contorno _socorro _fuga
teste motos_parada           stop moto _encosta _conversa _desce
teste motos_fuga             chase moto _foge _a_pe
teste motos_queda            fall _derrubada _vai_embora _de_leve _encostada _na_fuga _por_quem_foge _escorrega _de_moto
teste motos_queda_volta      fall _no_chao _montando _interrompe
teste transito_reacao        traffic _quase _batida _fuga _a_caminho _imprudente _sirene _estreita _cruzamento _vez_do_onibus _fila _apertado _ziper _tiro _atropelado
teste transito_motos          traffic _motos _corredor _corredor_anda _corredor_sirene _corredor_encosta _corredor_juntas
teste transito_fluxo         traffic _sinais _fluxo _madrugada _travessia _na_frente
teste transito_porto         traffic _porto _andares
teste onibus_linhas          bus _mapa _volta _contorno _agenda
teste onibus_paradas         bus _parada _saida _regresso _escala _acidente
teste apoio_viagem           support _chega _leva _ambulancia _esquerda _sem_volta
teste apoio_imprevistos      support _vermelho _na_fila _bloqueada _abalroada _recomeca
teste parada_conversa        stop _ficha _olhar _costumes _conversa _desfechos _suborno
teste parada_calcada         stop _encosta _vermelho _desce _queixa _retem _largado _interrompe _tunel
teste parada_moto            stop _motociclista _moto_fica _moto_interrompe _borda
teste fuga_carro             chase _motivos _foge _a_pe _tranco _atropela _desiste _interrompe
teste fuga_moto              chase _moto_foge _moto_larga
teste fuga_busca             chase _esconde _sirene _vazio _escapa
teste fuga_avenidas          chase _avenidas
teste fuga_ruas              chase _ruas
teste parceiro_anda          partner _anda _morro _embarca _encostado _esquecido _carona _pedidos _tunel
teste parceiro_trabalha      partner _parada _abordagem _resiste _custodia _corrida _cercou _feridos _confronto _larga
teste parceiro_fala          partner _conversas _repara _opina _sumico _de_moto _folga _visual
teste custodia_viagem        custody _viagem _sozinho _busca _quebrada
teste custodia_balcao        custody _portas _mesa _batida _apoio _volta_atras _interrompe _noticia
teste custodia_porto         custody _base _hospital _de_moto
teste garagem                garage
teste economia               economy
teste vestiario              wardrobe
teste oficina                workshop
teste descaracterizada_parceiro partner descaracterizada _embarca _custodia
teste descaracterizada_custodia custody descaracterizada _portas _viagem
teste descaracterizada_parada stop descaracterizada _encosta _conversa
teste descaracterizada_fuga  chase descaracterizada _sirene
teste descaracterizada_chamados road_calls descaracterizada _furtado_volta _furtado_sirene _batida_celular
teste picape_parceiro        partner picape _embarca _custodia
teste picape_custodia        custody picape _portas _viagem
teste picape_parada          stop picape _encosta
teste picape_chamados        road_calls picape _furtado_volta _batida_celular
teste lugares                places
teste caminhos               paths
teste chamados_som           calls som_alto discussao central
teste chamados_furto         calls furto perdida
teste chamados_porto         calls porto
teste chamados_carro         road_calls _alcance _furtado_volta _furtado_comprado _furtado_engano _furtado_familia _furtado_calado _furtado_solto _furtado_iguais
teste chamados_batida        road_calls _batida_celular _batida_re _batida_vaga _batida_farol _batida_taxi _batida_pericia _batida_sozinhos _batida_desiste
teste chamados_batida_rua    road_calls _batida_ferida _batida_descaso _batida_de_novo _batida_transito _batida_de_carro
teste chamados_procura       road_calls _furtado_busca _furtado_foge _furtado_sirene _furtado_de_novo _furtado_tranco _furtado_some _furtado_desiste
teste confronto_tiroteio     combat _with_partner _player_falls _shootout _blowup
teste perseguicao_lugares    pursuit _princesa _centro _praia _sabia _surrender _point_blank
teste perseguicao_desfechos  pursuit _hide _escape _warrant _theft _interrupted _curb _void
teste confronto_sistemas     combat _equipment _grid_and_cover _player_cover _gunplay _sneak _seen _parley
teste policia                police
teste historia_viagem        story _viatura _viagem _parceiro _continua
teste historia_vigia         story _vigia _vigia_visto _prensa
teste historia_prensa        story _fala _botao _tarde _volta
teste historia_fuga          story _alcanca _encurrala _deixa_ir _perde _no_meio
teste capitulo_queda         chapter _rushed _falls _walks_away _saved
teste capitulo_volta         chapter _replayed _offered _stage
teste chamados_denuncia      calls denuncia
junto veiculos_pista         "$GODOT" --headless --fixed-fps 60 --path . res://tools/vehicle_bench.tscn -- conferir
junto dados                  "$GODOT" --headless --path . res://tests/validate_data.tscn
teste personagens            characters
teste multidao               crowd
teste calcada                manners
teste rotina                 routine
teste trabalho               workers
teste sons                   sounds
teste rostos                 faces
teste streaming              streaming
teste salvar                 save
LIMITE=60 teste sair         exit
teste lojas                  shops
teste evidencias             evidence
teste telas                  ui
teste avaliacao              benchmark
robo  bot_algemado_direta    --desfecho=algemado --carona=nao --conceicao=nao --abordagem=direta --analise=nao
robo  bot_liberado           --desfecho=liberado --carona=sim --conceicao=nao
robo  bot_salvo_antigo       --salvo=res://tests/saves/0.1.0.json#04
robo  bot_plantao            --missao=plantao
robo  bot_folga              --missao=folga
robo  bot_cap1_cerco         --missao=m01_boa_mare --plano=cerco
robo  bot_cap1_silencio      --missao=m01_boa_mare --plano=silencio --carimbo=major --cida=nao --analise=nao
robo  bot_cap1_frente        --missao=m01_boa_mare --plano=frente --carimbo=guardado
robo  bot_cap1b_lateral      --missao=m02_dois_pesos --desde=plano --plano=lateral --carimbo=guardado --entrega=sozinho --folha=guardada --analise=nao --cida=nao
robo  bot_cap1b_feira        --missao=m02_dois_pesos --desde=plano --plano=feira --carimbo=relatorio --entrega=sem_algema --folha=entregue
robo  bot_cap1b_nega         --missao=m02_dois_pesos --carimbo=guardado --recibo=nega --ate=viagem
wait
# este corre em tempo real e sozinho, como num computador de verdade
passo bot_conduzido          "$GODOT" --headless --path . -- --bot --desfecho=conduzido
# este abre até três programas por conta própria
passo esteira                python3 tools/pipeline/teste_esteira.py

if ls "$LOG_DIR"/*.falhou >/dev/null 2>&1; then
	echo "RESULTADO: há falhas (veja os registros acima)."
	exit 1
fi
echo "RESULTADO: todos os testes passaram."
