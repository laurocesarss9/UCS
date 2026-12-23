// Morros de granito ao fundo (pães de açúcar): rocha nua nos paredões, mata nas encostas suaves.
shader_type spatial;
render_mode cull_back, diffuse_burley;

#include "res://shaders/common.gdshaderinc"

uniform float vegetation_bias = 0.0;

varying vec3 v_wpos;
varying vec3 v_wnormal;

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = v_wnormal;
	float slope = 1.0 - clamp(n.y, 0.0, 1.0);
	vec2 side = abs(n.x) > abs(n.z) ? v_wpos.zy : v_wpos.xy;
	float streak = vnoise(vec2(side.x * 0.05, side.y * 0.004));
	float detail = fbm3(side * 0.02);
	vec3 rock = mix(vec3(0.36, 0.34, 0.32), vec3(0.52, 0.49, 0.45), detail);
	rock = mix(rock, vec3(0.13, 0.12, 0.12), smoothstep(0.5, 0.85, streak) * 0.8);

	float veg_noise = fbm3(v_wpos.xz * 0.008);
	float veg = 1.0 - smoothstep(0.38 + vegetation_bias, 0.55 + vegetation_bias, slope + (veg_noise - 0.5) * 0.25);
	vec3 forest = mix(vec3(0.1, 0.19, 0.08), vec3(0.22, 0.32, 0.12), fbm3(v_wpos.xz * 0.02));
	vec3 col = mix(rock, forest, veg);

	ALBEDO = paint_out(col);
	ROUGHNESS = mix(0.75, 0.95, veg);
	SPECULAR = 0.2;
}
