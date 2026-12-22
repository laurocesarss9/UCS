class_name Minimap
extends Control
## Minimapa circular que gira com a câmera: mapa 2D do World (MapRenderer), ícones de pontos
## de interesse, marcador de objetivo (preso à borda quando está longe) e seta do jogador.

const RADIUS_M := 95.0

var map_texture: Texture2D
var map_origin := Vector2.ZERO      # mundo (x, z) do pixel (0, 0)
var px_per_m := 1.0
var radius_m := RADIUS_M

var _mask: Control
var _layer: Control
var _overlay: Control


func setup(image: Image, origin: Vector2, scale_px: float = 1.0) -> void:
	map_texture = ImageTexture.create_from_image(image)
	map_origin = origin
	px_per_m = scale_px


func _ready() -> void:
	custom_minimum_size = Vector2(250, 250)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mask = Control.new()
	_mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UITheme.fill(_mask)
	_mask.draw.connect(func() -> void:
		_mask.draw_circle(_mask.size * 0.5, minf(_mask.size.x, _mask.size.y) * 0.5, Color.WHITE))
	add_child(_mask)
	_layer = Control.new()
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UITheme.fill(_layer)
	_layer.draw.connect(_draw_map)
	_mask.add_child(_layer)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UITheme.fill(_overlay)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	_layer.queue_redraw()
	_overlay.queue_redraw()


func _view() -> Dictionary:
	var player := WorldRegistry.player
	var cam := WorldRegistry.camera
	var pos := player.global_position if player != null else Vector3.ZERO
	var yaw := 0.0
	if cam != null:
		var f := -cam.global_transform.basis.z
		yaw = atan2(-f.x, -f.z)
	var r := minf(size.x, size.y) * 0.5
	return {"pos": pos, "yaw": yaw, "r": r, "s": r / radius_m, "c": size * 0.5}


## Mundo (x, z) → tela, relativo ao jogador, girado pela câmera.
func _to_screen(v: Dictionary, x: float, z: float) -> Vector2:
	var d := Vector2(x - (v["pos"] as Vector3).x, z - (v["pos"] as Vector3).z) * float(v["s"])
	return (v["c"] as Vector2) + d.rotated(float(v["yaw"]))


func _draw_map() -> void:
	var v := _view()
	_layer.draw_rect(Rect2(Vector2.ZERO, _layer.size), Color("#10151B"))
	if map_texture != null:
		var p: Vector3 = v["pos"]
		var s := float(v["s"]) / px_per_m
		_layer.draw_set_transform(v["c"], float(v["yaw"]), Vector2(s, s))
		var origin_px := (Vector2(p.x, p.z) - map_origin) * px_per_m
		_layer.draw_texture(map_texture, -origin_px, Color(1, 1, 1, 0.92))
		_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Pontos de interesse
	var f := UITheme.font(UITheme.FONT_TITLE)
	for id: String in WorldRegistry.pois:
		var poi: Dictionary = WorldRegistry.pois[id]
		if not poi.get("show_on_map", true) or str(poi.get("icon", "")) == "":
			continue
		var wp: Vector3 = poi["position"]
		var sp := _to_screen(v, wp.x, wp.z)
		if sp.distance_to(v["c"]) > float(v["r"]) - 8.0:
			continue
		MapIcons.draw_icon(_layer, sp, str(poi["icon"]), 11.0, f)
	# Áreas: objetivo da missão e marcadores do trabalho policial
	for wpt: Dictionary in _waypoints():
		if str(wpt.get("kind", "")) != "area":
			continue
		var q: Vector3 = wpt["position"]
		var sp := _to_screen(v, q.x, q.z)
		var col: Color = wpt.get("color", UITheme.ACCENT)
		var ar := float(wpt.get("radius", 20.0)) * float(v["s"])
		_layer.draw_circle(sp, ar, Color(col, 0.18))
		_layer.draw_arc(sp, ar, 0, TAU, 48, Color(col, 0.7), 2.0, true)


## Marcadores da missão e do trabalho policial (WorldRegistry.markers).
func _waypoints() -> Array:
	var out: Array = MissionManager.get_waypoints().duplicate()
	out.append_array(WorldRegistry.markers.values())
	return out


func _draw_overlay() -> void:
	var v := _view()
	var c: Vector2 = v["c"]
	var r := float(v["r"])
	_overlay.draw_arc(c, r - 1.5, 0, TAU, 72, Color(0, 0, 0, 0.6), 3.0, true)
	_overlay.draw_arc(c, r - 4.0, 0, TAU, 72, Color(1, 1, 1, 0.18), 1.5, true)
	# Norte na borda
	var north := c + Vector2(0, -1).rotated(float(v["yaw"])) * (r - 13.0)
	_overlay.draw_circle(north, 11.0, Color(0.06, 0.07, 0.09, 0.95))
	var f := UITheme.font(UITheme.FONT_TITLE)
	_overlay.draw_string(f, north + Vector2(-5.5, 6.5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UITheme.ACCENT)
	# Objetivo: ponto (ou seta na borda, quando fora do alcance)
	for wpt: Dictionary in _waypoints():
		var q: Vector3 = wpt["position"]
		var sp := _to_screen(v, q.x, q.z)
		var d := sp - c
		if str(wpt.get("kind", "")) == "area" and d.length() < r + float(wpt.get("radius", 20.0)) * float(v["s"]) - 20.0:
			continue
		if d.length() > r - 14.0:
			sp = c + d.normalized() * (r - 14.0)
		MapIcons.draw_waypoint(_overlay, sp, 9.0, wpt.get("color", UITheme.ACCENT))
	# Jogador: seta no centro apontando para a direção do personagem (relativa à câmera)
	var player := WorldRegistry.player
	var heading := 0.0
	if player != null:
		heading = float(v["yaw"]) - player.global_rotation.y
	MapIcons.draw_player(_overlay, c, heading, 11.0)
