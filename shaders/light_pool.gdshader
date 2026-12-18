// Mancha de luz falsa no chão sob os postes (barata, funciona em qualquer celular).
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://shaders/common.gdshaderinc"

global uniform float night_factor;
global uniform float wetness;

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r = length(c);
	float fall = pow(clamp(1.0 - r, 0.0, 1.0), 2.2);
	ALBEDO = to_linear(COLOR.rgb) * fall * night_factor * (0.55 + wetness * 0.6);
	ALPHA = 1.0;
}
