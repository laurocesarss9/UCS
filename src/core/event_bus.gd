extends Node
## Barramento global de eventos. Os módulos se comunicam por estes sinais
## em vez de referenciarem uns aos outros diretamente.

# --- Interface / feedback ---
signal notification_requested(text: String, kind: String)
signal evidence_card_requested(item_id: String)
signal interaction_prompt_changed(text: String, visible: bool)
signal district_entered(district_id: String, title: String, subtitle: String)
signal fade_requested(to_black: bool, duration: float)
signal subtitle_bark(speaker: String, text: String, duration: float)
signal title_card_requested(title: String, subtitle: String, duration: float)
signal letterbox_requested(enabled: bool)
signal skip_progress(fraction: float)
signal mission_summary_requested(summary: Dictionary)

# --- Jogador ---
signal player_spawned(player: Node3D)
signal player_damaged(amount: float, health: float)
signal player_died()
## O jogador foi movido de uma vez (início, renascimento, missão): o mundo carrega o entorno na hora.
signal player_teleported(position: Vector3)
## O jogador assumiu o volante ou desceu ("" = veículo sem nome próprio).
signal vehicle_entered(vehicle_id: String)
signal vehicle_left(vehicle_id: String)

# --- Mundo / jogabilidade ---
signal interacted(target_id: String)
signal evidence_collected(item_id: String)
## Análise no caderno (CaseFiles): um detalhe anotado; uma pergunta do caso respondida.
signal note_taken(key: String)
signal deduction_made(question_id: String)
signal mission_action(action: Dictionary)
signal time_changed(hour: float)
signal weather_changed(weather_id: String)
## Operação policial num bairro: moradores vão para casa, o comércio de lá baixa as portas.
signal district_alert(district: String, active: bool)
## Operação de missão (StoryFight) encerrada: `how` é o desfecho do confronto, ou "" se ela foi desfeita
## sem chegar ao fim.
signal operation_finished(operation_id: String, how: String)
## Vigia de missão (StoryWatch) encerrada: o que havia para ver já aconteceu.
signal watch_finished(watch_id: String)
## Perseguição de missão (StoryChase) encerrada: "alcancado", "escapou" ou "desistiu".
signal chase_finished(chase_id: String, outcome: String)

# --- Estado do jogo ---
signal game_state_changed(state: String)
signal settings_changed()
signal cinematic_started(cinematic_id: String)
signal cinematic_finished(cinematic_id: String)
signal reputation_changed(faction: String, value: int, delta: int)
signal rank_changed(rank_name: String)


func notify(text: String, kind: String = "info") -> void:
	notification_requested.emit(text, kind)
