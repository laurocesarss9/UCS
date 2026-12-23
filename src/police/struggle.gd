class_name Struggle
extends Node
## Alguém resiste à algema: uma disputa curta, de tempo e de calma.
##
## Um marcador corre a barra de um lado para o outro. Segurar com o marcador dentro da faixa
## ("interact") firma o braço da pessoa; fora da hora, ela dá um tranco. Falar com calma ("order")
## alarga a faixa e desacelera o marcador. NEED acertos fecham a algema; MISSES trancos, e ela se
## solta.
##
## Quem resiste sai da ficha da pessoa (orgulho, medo, calma) e da prisão ter motivo ou não — sem
## motivo, muito mais gente resiste —, nunca da aparência. Com o parceiro por perto, menos gente tenta, e segurar é mais
## fácil. É um jogo de ritmo, não uma técnica.

signal touched(hit: bool)
signal ended(held: bool)

const NEED := 3
const MISSES := 2
const CALM_EVERY := 1.5
const IDLE_LIMIT := 5.0            # sem fazer nada, a pessoa se debate: conta como erro
const WIDTH := 0.2
const WIDTH_MAX := 0.42
const SPEED := 0.62                # idas e voltas por segundo
const SPEED_MIN := 0.3
const HELPED := 0.55               # vezes isto a chance de resistir, com o parceiro ao lado...
const HELP_WIDTH := 1.4            # ... e a faixa e o marcador, se resistir mesmo assim
const HELP_SPEED := 0.78
const STAGGER := 1.1               # segundos que Ventura leva para se reequilibrar quando a pessoa se solta

static var forced := -1            # testes: 0 = ninguém resiste, 1 = todo mundo resiste

var director: PoliceDirector
var npc: NPC
var person: PersonFile
var player: Player
var hits := 0
var misses := 0
var marker := 0.0                  # 0..1
var zone := 0.5                    # centro da faixa
var width := WIDTH
var speed := SPEED
var calm_wait := 0.0
var flash := 0.0                   # 1 → 0 depois de cada tentativa (HUD)
var last_hit := false
var talk_rect := Rect2()           # botão "Falar" na tela de toque (a HUD informa)
var over := false

var _t := 0.0
var _idle := 0.0
var _rng := RandomNumberGenerator.new()


## Chance de alguém resistir à algema, de 0 a 1. `helped`: o parceiro está junto.
static func chance(p: PersonFile, justified: bool, mood: String = "", helped: bool = false) -> float:
	if p.broke_free or mood == "congela":
		return 0.0                 # já tentou, ou está paralisado de medo
	var c := 0.04 + p.pride * 0.24 + (1.0 - p.calm) * 0.1 - p.fear * 0.08
	if not justified:
		c += 0.24
	if mood == "reclama":
		c += 0.08
	if p.fled:
		c -= 0.08                  # está sem fôlego
	return clampf(c, 0.0, 0.6) * (HELPED if helped else 1.0)


static func resists(p: PersonFile, justified: bool, mood: String = "", helped: bool = false) -> bool:
	if forced >= 0:
		return forced == 1 and not p.broke_free
	return randf() < chance(p, justified, mood, helped)


func begin(p_director: PoliceDirector, p_npc: NPC, p_person: PersonFile) -> void:
	name = "Disputa"
	director = p_director
	npc = p_npc
	person = p_person
	player = director.player
	_rng.randomize()
	zone = _rng.randf_range(0.35, 0.65)
	if director.partner.covers(npc):
		width *= HELP_WIDTH
		speed *= HELP_SPEED
	npc.rig.look_target = null
	npc.rig.pose = "resist"
	player.rig.pose = "cuffing"
	npc.comment(PoliceText.line("disputa/resiste", person))
	AudioManager.play_sfx_3d("roupa", npc.global_position, -2.0, 0.9)


func _process(delta: float) -> void:
	if over:
		return
	_t += delta * speed
	marker = pingpong(_t * 2.0, 1.0)
	calm_wait = maxf(0.0, calm_wait - delta)
	flash = maxf(0.0, flash - delta * 2.6)
	_idle += delta
	if _idle >= IDLE_LIMIT:
		_miss()


func _input(event: InputEvent) -> void:
	if over or get_tree().paused or event.is_echo():
		return
	if event.is_action_pressed("order"):
		calm()
	elif event is InputEventScreenTouch:
		if not event.is_pressed():
			return
		if talk_rect.has_point((event as InputEventScreenTouch).position):
			calm()
		else:
			attempt()
	elif event.is_action_pressed("interact") or event.is_action_pressed("dialogue_advance"):
		attempt()
	else:
		return
	get_viewport().set_input_as_handled()


## O marcador está dentro da faixa agora?
func in_zone() -> bool:
	return absf(marker - zone) <= width * 0.5


## Segurar agora.
func attempt() -> void:
	if over:
		return
	if not in_zone():
		_miss()
		return
	_idle = 0.0
	hits += 1
	_mark(true)
	AudioManager.play_sfx_3d("roupa", npc.global_position, -5.0, 1.1)
	director.camera_rig.shake(0.1)
	if hits >= NEED:
		_finish(true)
		return
	# a pessoa ainda se mexe: a faixa muda de lugar e aperta um pouco
	zone = clampf(zone + _rng.randf_range(0.22, 0.4) * (1.0 if zone < 0.5 else -1.0), 0.16, 0.84)
	width = maxf(width * 0.92, 0.13)
	speed *= 1.1


## Falar com calma: a pessoa ouve, a faixa cresce e tudo fica mais lento.
func calm() -> void:
	if over or calm_wait > 0.0:
		return
	calm_wait = CALM_EVERY
	_idle = 0.0
	width = minf(width + 0.06, WIDTH_MAX)
	speed = maxf(speed * 0.82, SPEED_MIN)
	DialogueManager.bark("ventura", PoliceText.line("disputa/calma", person))


func _miss() -> void:
	_idle = 0.0
	misses += 1
	_mark(false)
	var dir := player.global_position - npc.global_position
	player.rig.flinch(dir, 0.5)
	npc.rig.flinch(-dir, 0.4)
	director.camera_rig.shake(0.35)
	AudioManager.play_sfx_3d("roupa", npc.global_position, 0.0, 0.8)
	if misses >= MISSES:
		_finish(false)
	else:
		npc.comment(PoliceText.line("disputa/tranco", person))


func _mark(hit: bool) -> void:
	last_hit = hit
	flash = 1.0
	touched.emit(hit)


func _finish(held: bool) -> void:
	over = true
	if held:
		npc.comment(PoliceText.line("disputa/cedeu", person))
	else:
		person.broke_free = true
		npc.rig.pose = "idle"
		player.rig.pose = "idle"
		player.stagger(STAGGER)
		npc.comment(PoliceText.line("disputa/soltou", person))
	ended.emit(held)


## Interrompe sem resultado (teletransporte, fim da partida).
func cancel() -> void:
	over = true
