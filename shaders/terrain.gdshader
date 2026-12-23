// Terreno: areia (praia), mata atlântica, chão de comunidade e granito em encostas íngremes.
//   COLOR.r = areia | COLOR.g = vegetação | COLOR.b = chão de comunidade | COLOR.a = rocha forçada
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/common.gdshaderinc"
#include "res://shaders/lamps.gdshaderinc"

global uniform float wetness;
uniform float water_level = -1.0;

varying vec3 v_wpos;
varying vec3 v_wnormal;

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 granite(vec3 w, vec3 n) {
	vec2 side = abs(n.x) > abs(n.z) ? w.zy : w.xy;
	float streak = vnoise(vec2(side.x * 0.35, side.y * 0.025));
	float detail = fbm3(side * 0.18);
	vec3 rock = mix(vec3(0.4, 0.38, 0.35), vec3(0.55, 0.52, 0.48), detail);
	rock = mix(rock, vec3(0.16, 0.15, 0.15), smoothstep(0.55, 0.85, streak) * 0.75);
	return rock;
}

void fragment() {
	vec2 p = v_wpos.xz;
	vec4 m = COLOR;
	float slope = 1.0 - clamp(v_wnormal.y, 0.0, 1.0);

	// Base urbana (aterro / terra compactada), normalmente coberta por ruas e calçadas
	vec3 col = vec3(0.42, 0.4, 0.36) * (0.85 + 0.25 * fbm3(p * 0.2));
	float rough = 0.92;

	// Areia com ondulações; areia molhada perto da água
	float ripple = 0.5 + 0.5 * sin(p.y * 1.7 + vnoise(p * 0.3) * 4.0);
	vec3 sand = vec3(0.87, 0.79, 0.62) * (0.9 + 0.08 * ripple + 0.08 * vnoise(p * 1.3));
	float wet_sand = 1.0 - smoothstep(water_level + 0.05, water_level + 0.3, v_wpos.y);
	sand = mix(sand, vec3(0.6, 0.52, 0.39), wet_sand);
	col = mix(col, sand, m.r);
	rough = mix(rough, mix(0.95, 0.45, wet_sand), m.r);

	// Mata atlântica: verdes escuros com manchas mais claras
	float patches = fbm3(p * 0.045);
	vec3 forest = mix(vec3(0.12, 0.22, 0.09), vec3(0.27, 0.38, 0.14), patches);
	forest *= 0.85 + 0.3 * vnoise(p * 0.9);
	col = mix(col, forest, m.g);

	// Chão de comunidade: cimentado, terra e entulho
	vec3 dirt = mix(vec3(0.47, 0.38, 0.29), vec3(0.58, 0.56, 0.52), smoothstep(0.35, 0.65, fbm3(p * 0.25)));
	col = mix(col, dirt, m.b);

	// Granito exposto nas encostas íngremes (escorridos escuros verticais)
	float rock_amt = max(m.a, smoothstep(0.5, 0.68, slope));
	col = mix(col, granite(v_wpos, v_wnormal), rock_amt);
	rough = mix(rough, 0.7, rock_amt);

	float wet = wetness * (1.0 - m.r * 0.5);
	col *= 1.0 - wet * 0.3;
	rough = mix(rough, rough * 0.55, wet);

	ALBEDO = paint_out(col);
	EMISSION = ALBEDO * lamp_fill(v_wpos, length(VERTEX));
	ROUGHNESS = rough;
	SPECULAR = 0.25;
}
