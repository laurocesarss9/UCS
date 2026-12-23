// Vegetação (coqueiros, palmeiras, amendoeiras, mata): balanço com o vento e variação de cor.
//   COLOR.rgb = cor | COLOR.a = flexibilidade (0 tronco, 1 ponta da folha)
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

#include "res://shaders/common.gdshaderinc"
#include "res://shaders/lamps.gdshaderinc"

global uniform float wind_strength;
global uniform float wetness;

varying float v_flex;

void vertex() {
	v_flex = COLOR.a;
	// UV2.x = semente da árvore (fase própria mesmo com várias árvores na mesma malha)
	float phase = UV2.x * 6.2831;
	float sway = sin(TIME * (1.1 + wind_strength * 0.8) + phase) * 0.5 + sin(TIME * 2.7 + phase * 1.7) * 0.2;
	float bend = v_flex * v_flex * (0.06 + wind_strength * 0.16);
	VERTEX.x += sway * bend * 1.4;
	VERTEX.z += sway * bend * 0.6;
	VERTEX.y -= abs(sway) * bend * 0.3;
}

void fragment() {
	vec3 col = COLOR.rgb;
	float n = hash12(floor(UV * 7.0));
	col *= 0.88 + 0.24 * n;
	col *= 1.0 - wetness * 0.18;
	ALBEDO = paint_out(col);
	EMISSION = ALBEDO * lamp_fill((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, length(VERTEX)) * 0.6;
	ROUGHNESS = mix(0.85, 0.5, wetness);
	SPECULAR = 0.25;
	BACKLIGHT = vec3(0.18, 0.24, 0.08) * v_flex;
}
