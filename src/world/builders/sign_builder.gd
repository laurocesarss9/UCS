class_name SignBuilder
extends RefCounted
## Letreiros e placas: texto em Label3D (Barlow Condensed) sobre um painel opcional que é mesclado
## na malha de props e acende à noite. Cada registro de layout.signs tem:
##   text, pos (na superfície), yaw (direção para onde a face aponta), width, height, color, bg, kind.

const FONT_PATH := "res://assets/fonts/BarlowCondensed-Bold.woff2"
const FONT_SIZE := 64
const RANGES := {"shop": 70.0, "street": 32.0, "special": 160.0}

static var _font: Font = null


static func font() -> Font:
	if _font == null and ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH)
	return _font


static func build(layout: CityLayout, batcher: CellBatcher, parent: Node3D) -> int:
	var root := Node3D.new()
	root.name = "Letreiros"
	parent.add_child(root)
	var f := font()
	var count := 0
	for s: Dictionary in layout.signs:
		var text := String(s.get("text", "")).strip_edges()
		if text == "":
			continue
		var pos: Vector3 = s.pos
		var yaw := float(s.get("yaw", 0.0))
		var facing := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var w := float(s.get("width", 2.0))
		var h := float(s.get("height", 0.5))
		var kind: String = s.get("kind", "shop")
		var bg: Color = s.get("bg", Color(0, 0, 0, 0))
		var depth := 0.0
		if bg.a > 0.01:
			depth = 0.1
			var xf := Transform3D(Basis(Vector3.UP, yaw), pos + facing * (depth * 0.5))
			var lit := 0.9 if kind == "shop" else 0.45
			batcher.mb("prop", pos).add_box_xf(xf, Vector3(w, h, depth), Color(bg.r, bg.g, bg.b, Materials.K_EMISSIVE), Vector2(lit, 0.0))
		var label := Label3D.new()
		label.text = text
		if f != null:
			label.font = f
		label.font_size = FONT_SIZE
		label.outline_size = 0
		label.modulate = s.get("color", Color.WHITE)
		label.shaded = kind == "street"
		label.double_sided = false
		label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		label.visibility_range_end = RANGES.get(kind, 70.0)
		label.visibility_range_end_margin = 4.0
		# Ajusta a escala para o texto caber no painel
		var text_h := h * 0.62
		var px := text_h / float(FONT_SIZE)
		if f != null:
			var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x * px
			if tw > w * 0.92:
				px *= w * 0.92 / tw
		label.pixel_size = px
		label.position = pos + facing * (depth + 0.012)
		label.rotation.y = yaw + PI
		root.add_child(label)
		count += 1
	return count
