class_name MapIcons
extends RefCounted
## Ícones vetoriais do minimapa e do mapa (desenhados por código, sem texturas).

const STYLES := {
	"police": {"color": Color("#2F6FD6"), "glyph": "P"},
	"hospital": {"color": Color("#D93A3A"), "glyph": "+"},
	"shop": {"color": Color("#1FB5A8"), "glyph": "$"},
	"community": {"color": Color("#1FB5A8"), "glyph": "A"},
	"view": {"color": Color("#7E57C2"), "glyph": "M"},
	"plaza": {"color": Color("#4CC38A"), "glyph": "L"},
	"beach": {"color": Color("#E0A21B"), "glyph": "~"},
	"landmark": {"color": Color("#B08A5A"), "glyph": "H"},
}

const LEGEND := [
	["police", "Polícia"], ["hospital", "Saúde"], ["shop", "Comércio"], ["community", "Comunidade"],
	["view", "Mirante"], ["plaza", "Praça"], ["beach", "Praia"], ["landmark", "Marco histórico"],
]


static func draw_icon(ci: CanvasItem, p: Vector2, icon: String, radius: float, font: Font) -> void:
	var st: Dictionary = STYLES.get(icon, {"color": Color("#9AA4AF"), "glyph": "•"})
	ci.draw_circle(p, radius + 2.0, Color(0, 0, 0, 0.55))
	ci.draw_circle(p, radius, st["color"])
	var glyph := str(st["glyph"])
	var fs := int(radius * 1.45)
	var w := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(font, p + Vector2(-w * 0.5, fs * 0.36), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


static func draw_waypoint(ci: CanvasItem, p: Vector2, r: float, col: Color = UITheme.ACCENT) -> void:
	var pts := PackedVector2Array([p + Vector2(0, -r * 1.25), p + Vector2(r, 0), p + Vector2(0, r * 1.25), p + Vector2(-r, 0)])
	var outline := PackedVector2Array([p + Vector2(0, -r * 1.25 - 3), p + Vector2(r + 3, 0), p + Vector2(0, r * 1.25 + 3), p + Vector2(-r - 3, 0)])
	ci.draw_colored_polygon(outline, Color(0, 0, 0, 0.6))
	ci.draw_colored_polygon(pts, col)


static func draw_player(ci: CanvasItem, p: Vector2, heading: float, r: float) -> void:
	var tip := Vector2(0, -r * 1.3).rotated(heading)
	var left := Vector2(-r * 0.85, r * 0.9).rotated(heading)
	var right := Vector2(r * 0.85, r * 0.9).rotated(heading)
	var notch := Vector2(0, r * 0.35).rotated(heading)
	ci.draw_colored_polygon(PackedVector2Array([p + tip * 1.25, p + left * 1.25, p + notch, p + right * 1.25]), Color(0, 0, 0, 0.6))
	ci.draw_colored_polygon(PackedVector2Array([p + tip, p + left, p + notch, p + right]), Color.WHITE)
