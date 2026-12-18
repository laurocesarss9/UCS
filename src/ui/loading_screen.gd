class_name LoadingScreen
extends Control
## Tela de carregamento: logotipo UCS, etapa atual da construção do mundo, barra de progresso
## e dicas de jogo.

const TIPS := [
	"Converse com moradores e comerciantes: testemunhas mudam o rumo de uma investigação.",
	"Segure Shift para correr. O fôlego se recupera quando você desacelera.",
	"Pressione M para abrir o mapa da cidade e J para o caderno de ocorrências.",
	"Suas escolhas mudam a reputação com a Comunidade, a Corporação e a Imprensa.",
	"No celular, a qualidade gráfica \"Baixo\" economiza bateria e memória.",
	"A cidade muda ao longo do dia: horários e clima alteram quem está na rua.",
]

var _progress: ProgressBar
var _step: Label
var _tip: Label


func _ready() -> void:
	UITheme.fill(self)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.color = UITheme.BG
	UITheme.fill(bg)
	add_child(bg)
	var stripe := ColorRect.new()
	stripe.color = Color(UITheme.ACCENT, 0.06)
	stripe.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	stripe.offset_right = 420
	add_child(stripe)
	var root := UITheme.vbox(26)
	UITheme.anchor(root, Control.PRESET_BOTTOM_LEFT, Vector2(110, -90))
	add_child(root)
	root.add_child(UITheme.logo(1.0))
	var box := UITheme.vbox(10)
	_step = UITheme.label("Preparando a cidade…", 22, UITheme.MUTED, UITheme.FONT_SEMIBOLD)
	box.add_child(_step)
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.custom_minimum_size = Vector2(620, 8)
	_progress.max_value = 1.0
	box.add_child(_progress)
	root.add_child(box)
	_tip = UITheme.label("", 21, UITheme.TEXT)
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.custom_minimum_size.x = 760
	root.add_child(_tip)
	_tip.text = "Dica: " + str(TIPS[randi() % TIPS.size()])


func set_progress(fraction: float, label: String) -> void:
	_progress.value = fraction
	if label != "":
		_step.text = label
