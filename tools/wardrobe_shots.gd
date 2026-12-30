extends "res://tools/shot_stage.gd"
## Fotos do vestiário (validação visual): a porta nas duas bases, Ventura com cada roupa e de volta à farda na cidade, a
## tela do armário em monitor, celular e 4:3, e as lojas: o convite, a conversa, a tela e Ventura depois da compra.
##   xvfb-run -s "-screen 0 2400x1200x24" godot --fixed-fps 20 --path . res://tools/wardrobe_shots.tscn -- <pasta> porta roupa tela loja
## HORA (variável de ambiente) muda a cena.

const STREET := Vector3(-4, 0, 197)

var cam: Camera3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_open_dir(args)
	await _start_shift(float(OS.get_environment("HORA")) if OS.has_environment("HORA") else 10.0)
	cam = Camera3D.new()
	cam.fov = 45.0
	add_child(cam)
	ui.hud_hidden = true
	ui.hud.visible = false
	for a in args.slice(1):
		await call("_" + a)
	get_tree().quit(0)


func _frame(at: Transform3D, from: Vector3, look: Vector3) -> void:
	cam.global_position = at * from
	cam.look_at(at * look)
	cam.make_current()


## A porta e quem chega a ela; depois, a parede inteira, com o que há ao lado.
func _porta() -> void:
	for base: Dictionary in Garage.bases():
		var door: Transform3D = world.layout.anchors[base.vestiario]
		_stand(door * Vector3(0.0, 0, -1.7), door * Vector3(0, 0, 0))
		await _seconds(1.5)
		_frame(door, Vector3(2.6, 1.9, -4.2), Vector3(0, 1.4, 0))
		await _shot("porta_%s" % base.id)
		_frame(door, Vector3(-3.0, 3.0, -13.0), Vector3(1.0, 1.6, 0))
		await _shot("porta_%s_parede" % base.id)


func _set_look(clothes: String, hair: String = "curto", beard: String = "feita") -> void:
	GameState.off_duty = clothes != Wardrobe.UNIFORM
	GameState.look = {"roupas": clothes, "cabelos": hair, "barbas": beard, "armario": Wardrobe.data().roupas.map(func(it: Dictionary) -> String: return it.id)}
	session.wardrobe.dress()


## Ventura na calçada com cada roupa, de frente, e de costas com a primeira e com a farda.
func _roupa() -> void:
	_stand(STREET, STREET + Vector3(0, 0, 10))
	await _seconds(1.5)
	for it: Dictionary in Wardrobe.data().roupas:
		_set_look(it.id)
		await _seconds(0.5)
		_frame(player.global_transform, Vector3(0.9, 1.4, -2.7), Vector3(0, 0.95, 0))
		await _shot("roupa_%s" % it.id)
	for id: String in ["camiseta_jeans", Wardrobe.UNIFORM]:
		_set_look(id, "crespo", "cheia")
		await _seconds(0.5)
		_frame(player.global_transform, Vector3(1.2, 1.5, 2.6), Vector3(0, 0.95, 0))
		await _shot("costas_%s" % ("farda" if id == "" else id))


## A tela do armário cheio, no começo e com uma roupa em uso.
func _tela() -> void:
	ui.hud_hidden = false
	_set_look("moletom_cinza")
	for s: String in ["1600x900", "2400x1080", "1200x900"]:
		get_window().size = Vector2i(s.get_slice("x", 0).to_int(), s.get_slice("x", 1).to_int())
		await _seconds(0.4)
		await _closet(s, ["roupas/", "roupas/moletom_cinza", "roupas/bermuda_bone"] if s == "1600x900" else ["roupas/camisa_azul"])
	get_window().size = Vector2i(1600, 900)
	GameState.reset()
	session.wardrobe.dress()
	await _closet("comeco", ["roupas/camiseta_jeans"])


## Nas quatro lojas: quem atende e o convite, a conversa, a tela com a última coisa da lista e Ventura com ela.
func _loja() -> void:
	ui.hud_hidden = false
	ui.hud.visible = true
	for key in ShopLayout.STYLE:
		GameState.reset()
		GameState.money = 900
		session.wardrobe.dress()
		player.camera_rig.camera.make_current()
		var n: NPC = await StallFinder.open(session, key)
		if n == null:
			print("[fotos] ninguém atendendo em ", key)
			continue
		await _shot("loja_%s_convite" % key)
		session.shopping.npc_interacted(n, player)
		await _to_choice()
		await _seconds(0.6)
		await _shot("loja_%s_conversa" % key)
		DialogueManager.stop()
		for show: Dictionary in PoliceText.node("comercio/balcoes/%s/mostra" % key):
			var shop := session.shopping._shop_of(n)
			var place := {"title": shop.title, "where": world.district_info(shop.district).name, "shop": key, "kind": show.o_que}
			ui.look.show_place(place, session.wardrobe.sheets(place))
			ui.push(ui.look)
			await _seconds(0.3)
			var row: String = ui.look._rows.keys().back()
			(ui.look._rows[row] as Button).grab_focus()
			await _seconds(0.8)
			await _shot("loja_%s_tela_%s" % [key, show.o_que])
			ui.clear_menus()
			await session.wardrobe.take(show.o_que, row.get_slice("/", 1), place)
		await _seconds(1.0)
		await _shot("loja_%s_depois" % key)
		await _seconds(1.0)


func _closet(id: String, rows: Array) -> void:
	var place := {"title": "Vestiário", "where": Garage.bases()[0].nome, "hint": session.wardrobe.where_to_buy()}
	ui.look.show_place(place, session.wardrobe.sheets(place))
	ui.push(ui.look)
	await _seconds(0.3)
	for row: String in rows:
		(ui.look._rows[row] as Button).grab_focus()
		await _seconds(0.8)
		await _shot("tela_%s_%s" % [id, row.replace("/", "_")])
	ui.clear_menus()
	await _seconds(0.1)
