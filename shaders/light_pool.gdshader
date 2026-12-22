// Mancha de luz no chão sob os postes, somada ao que está embaixo (barata, funciona em qualquer celular).
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/common.gdshaderinc"

global uniform float night_factor;
global uniform float wetness;
uniform float near_dim = 1.0;      // perto da câmera quem ilumina são as lâmpadas de verdade (StreetLights)

varying float v_far;

void vertex() {
	v_far = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r = length(c);
	float fall = pow(clamp(1.0 - r, 0.0, 1.0), 1.7);
	float k = mix(near_dim, 1.0, smoothstep(24.0, 62.0, v_far)) * (1.0 - smoothstep(118.0, 148.0, v_far));
	ALBEDO = to_linear(COLOR.rgb) * fall * night_factor * k * (0.55 + wetness * 0.45);
}
