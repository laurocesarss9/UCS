#!/usr/bin/env bash
# Bateria de testes automáticos do UCS: Rio Underworld (sem janela, roda em servidor/CI).
#   1. importa o projeto (gera o cache de classes e recursos)
#   2. compila todos os scripts GDScript
#   3. valida a integridade dos dados (missões, diálogos, cinemáticas, itens, mapa)
#   3b. testa o carregamento do mapa por células (streaming)
#   3c. testa o comércio com interior (salas, portas de enrolar, horários)
#   3d. testa a rotina da cidade (moradores com agenda, rede de pedestres, chuva, operação policial)
#   3e. testa a multidão com nível de detalhe (figurantes de fundo, troca com NPCs, perfis)
#   3f. testa o gerador de personagens (malhas válidas, rosto no lugar, orçamento, cache)
#   3f2. testa a análise de evidências (anotar, ligar, exame em cada formato de tela, caderno por todos os controles)
#   3g. testa o trabalho policial (ficha, reação, revista, custódia, viatura de apoio, folha de serviço)
#   3h. testa os chamados da Central (cada tipo, por todos os caminhos, até o desfecho)
#   3i. testa a perseguição a pé (rua, praia, centro e morro; rendição, esconderijo, fuga)
#   3j. testa o confronto (equipamento, cobertura, impasse conversado, tiroteio com robô, socorro)
#   3k. testa o Capítulo 1 (operação nos três planos, queda, desistência, jogo salvo, capítulo rejogado)
#   4. joga o Prólogo inteiro com o bot, nos três desfechos, investigando ou não
#   5. joga o Capítulo 1 inteiro com o bot, com planos diferentes, investigando ou não
#
# Uso: tests/run_all.sh            (GODOT=/caminho/do/godot para usar outro executável)
# Sai com código 1 se qualquer etapa falhar.
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
LOG_DIR="${LOG_DIR:-$(mktemp -d)}"
mkdir -p "$LOG_DIR"
failed=0

run() {
	local name="$1"; shift
	local log="$LOG_DIR/$name.log"
	local t0=$SECONDS
	if "$@" >"$log" 2>&1; then
		printf '  [ok]    %-34s %4ds\n' "$name" $((SECONDS - t0))
	else
		printf '  [FALHA] %-34s %4ds  (log: %s)\n' "$name" $((SECONDS - t0)) "$log"
		grep -E "FALHA|ERRO|SCRIPT ERROR|Parse Error" "$log" | head -8 | sed 's/^/          /'
		failed=1
	fi
}

echo "UCS: Rio Underworld — testes automáticos (logs em $LOG_DIR)"
run importar             "$GODOT" --headless --path . --import
run compilar_scripts     "$GODOT" --headless --path . res://tools/check_scripts.tscn
run validar_dados        "$GODOT" --headless --path . res://tests/validate_data.tscn
run streaming            "$GODOT" --headless --path . res://tests/streaming_test.tscn
run lojas                "$GODOT" --headless --path . res://tests/shops_test.tscn
run rotina               "$GODOT" --headless --path . res://tests/routine_test.tscn
run multidao             "$GODOT" --headless --path . res://tests/crowd_test.tscn
run personagens          "$GODOT" --headless --path . res://tests/characters_test.tscn
run evidencias           "$GODOT" --headless --fixed-fps 60 --path . res://tests/evidence_test.tscn
run policia              "$GODOT" --headless --fixed-fps 60 --path . res://tests/police_test.tscn
run chamados             "$GODOT" --headless --fixed-fps 60 --path . res://tests/calls_test.tscn
run perseguicao          "$GODOT" --headless --fixed-fps 60 --path . res://tests/pursuit_test.tscn
run confronto            "$GODOT" --headless --fixed-fps 60 --path . res://tests/combat_test.tscn
run capitulo             "$GODOT" --headless --fixed-fps 60 --path . res://tests/chapter_test.tscn
# o primeiro bot corre em tempo real, como num computador de verdade; os outros, em tempo simulado
run bot_conduzido        "$GODOT" --headless --path . -- --bot --desfecho=conduzido
run bot_algemado_direta  "$GODOT" --headless --fixed-fps 60 --path . -- --bot --desfecho=algemado --carona=nao --conceicao=nao --abordagem=direta --analise=nao
run bot_liberado         "$GODOT" --headless --fixed-fps 60 --path . -- --bot --desfecho=liberado --carona=sim --conceicao=nao
run bot_cap1_cerco       "$GODOT" --headless --fixed-fps 60 --path . -- --bot --missao=m01_boa_mare --plano=cerco
run bot_cap1_silencio    "$GODOT" --headless --fixed-fps 60 --path . -- --bot --missao=m01_boa_mare --plano=silencio --carimbo=major --cida=nao --analise=nao
run bot_cap1_frente      "$GODOT" --headless --fixed-fps 60 --path . -- --bot --missao=m01_boa_mare --plano=frente --carimbo=guardado

if [ "$failed" -eq 0 ]; then
	echo "RESULTADO: todos os testes passaram."
else
	echo "RESULTADO: há falhas (veja os logs acima)."
fi
exit "$failed"
