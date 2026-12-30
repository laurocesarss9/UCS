class_name MapIcons
extends RefCounted
## Ícones vetoriais do minimapa e do mapa (desenhados por código, sem texturas).

const STYLES := {
	"police": {"color": Color("#2F6FD6"), "glyph": "P"},
	"hospital": {"color": Color("#D93A3A"), "glyph": "+"},
	"shop": {"color": Color("#1FB5A8"), "glyph": "$"},
	"workshop": {"color": Color("#E07B2B"), "glyph": "O"},
	"community": {"color": Color("#1FB5A8"), "glyph": "A"},
	"view": {"color": Color("#7E57C2"), "glyph": "M"},
	"plaza": {"color": Color("#4CC38A"), "glyph": "L"},
	"beach": {"color": Color("#E0A21B"), "glyph": "~"},
	"landmark": {"color": Color("#B08A5A"), "glyph": "H"},
	"bus": {"color": Color("#1E57A8"), "glyph": ""},
}

const LEGEND := [
	["police", "Polícia"], ["hospital", "Saúde"], ["shop", "Comércio"], ["workshop", "Oficina"], ["community", "Comunidade"],
	["view", "Mirante"], ["plaza", "Praça"], ["beach", "Praia"], ["landmark", "Marco histórico"],
	["bus", "Ponto de ônibus"],
]


static func draw_icon(ci: CanvasItem, p: Vector2, icon: String, radius: float, font: Font) -> void:
	if icon == "bus":
		draw_bus(ci, p, radius * 0.8)
		return
	var st: Dictionary = STYLES.get(icon, {"color": Color("#9AA4AF"), "glyph": "•"})
	ci.draw_circle(p, radius + 2.0, Color(0, 0, 0, 0.55))
	ci.draw_circle(p, radius, st["color"])
	var glyph := str(st["glyph"])
	var fs := int(radius * 1.45)
	var w := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(font, p + Vector2(-w * 0.5, fs * 0.36), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


## Plaquinha azul com um ônibus de frente.
static func draw_bus(ci: CanvasItem, p: Vector2, r: float) -> void:
	ci.draw_rect(Rect2(p - Vector2(r, r) * 1.16, Vector2(r, r) * 2.32), Color(0, 0, 0, 0.55))
	ci.draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), STYLES.bus.color)
	ci.draw_rect(Rect2(p + Vector2(-0.6, -0.66) * r, Vector2(1.2, 1.14) * r), Color.WHITE)
	ci.draw_rect(Rect2(p + Vector2(-0.44, -0.46) * r, Vector2(0.88, 0.42) * r), STYLES.bus.color)
	for s: float in [-1.0, 1.0]:
		ci.draw_rect(Rect2(p + Vector2(0.36 * s - 0.14, 0.48) * r, Vector2(0.28, 0.22) * r), Color.WHITE)


## A linha da rota, com contorno para aparecer sobre qualquer rua. `pts` já em coordenadas da tela.
static func draw_route(ci: CanvasItem, pts: PackedVector2Array, col: Color, width: float) -> void:
	if pts.size() < 2:
		return
	ci.draw_polyline(pts, Color(0, 0, 0, 0.5), width + 3.0, true)
	ci.draw_polyline(pts, col, width, true)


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
